-- Snow report: guest demand from conditions, not the calendar. The game multiplies each day's guest target by
-- the month's GuestDemandMultiplier (Tahoe: 1.0 Dec-Feb, 0.6 Apr, 0.25 May, 0.1 summer), whatever the snow.
-- With the report on, a loop scores the conditions like a resort's snow report and writes that as the
-- current month's demand (through guests.setDemandOverride, so More guests still multiplies on top).
--
-- What it can read (2026-12-20): snow depth and surface quality live only in native code (FSnowCellData, no
-- reflected getter), so the report uses what the game shows through Lua:
--   terrain: lifts not closed for snow (status text mentioning snow), and trails not switched off;
--   fresh snow: game hours of snowing weather (cold enough to be snow) in the last 48 game hours, counted by
--     this loop itself, so it starts at zero after a reload or game start;
--   today's weather and temperature (rain and slush lower it).
-- Only real lift actors are touched (the class default object is skipped, as in lifts.lua).
local game = require("skipanel.game")
local saved = require("skipanel.saved")
local guests = require("skipanel.features.guests")

local M = {}

M.PEAK = 1.0          -- demand for a full report: the game's midwinter value
M.FLOOR = 0.1         -- demand with nothing open
M.MAX = 1.2           -- a full report with fresh snow beats midwinter by up to 20%
M.STEP = 0.05         -- demand is rounded to this, and only rewritten when it moves
M.FRESH_WINDOW_H = 48 -- game hours of snowfall that count as fresh
M.FRESH_FULL_H = 6    -- this many hours of snowfall in the window = a full powder bonus
M.RAIN_ABOVE_C = 1    -- snowing weather above this falls as rain
M.SLUSH_ABOVE_C = 15  -- warmer than this the snow turns to slush

local L = saved.lasting("snowreport") -- on = true while switched on (kept across game restarts)
local snowLog = {}                    -- { { t = game hour, h = hours of snow } }, this run only
local lastT = nil
local lastMonth = nil                 -- month index whose demand the report set

local WEATHER = { [0] = "Sunny", [1] = "Cloudy", [2] = "Snowing", [3] = "Blizzard" }

-- Pure scoring, kept apart for the offline test. r = { lifts, liftsOpen, freshHours, weather, tempC, game? }.
-- Skewed upward (user, 2026-12-20: never reduce demand unrealistically): a fully open mountain on an ordinary
-- day is the full midwinter 1.0, fresh snow adds up to +20%, weather only trims it, and the result is never
-- below the game's own value for the month (r.game) times the share of terrain open. So only lifts closed
-- for snow can take demand under what the game would give.
function M.score(r)
    local terrain = r.lifts > 0 and r.liftsOpen / r.lifts or 0
    local snowing = r.weather == 2 or r.weather == 3
    local w
    if snowing and r.tempC > M.RAIN_ABOVE_C then w = 0.75     -- rain
    elseif r.weather == 3 then w = 0.75                        -- blizzard: lifts on hold, fewer come
    elseif r.weather == 2 then w = 1.0                         -- snowing: a good day
    elseif r.weather == 1 then w = 0.95
    else w = 1.0 end
    if r.tempC > M.SLUSH_ABOVE_C then w = w * 0.9 end
    local fresh = math.min(1, (r.freshHours or 0) / M.FRESH_FULL_H)
    local d = M.PEAK * terrain * w * (1.0 + 0.2 * fresh)
    d = math.max(M.FLOOR, (r.game or 0) * terrain, math.min(M.MAX, d))
    return math.floor(d / M.STEP + 0.5) * M.STEP, { terrain = terrain, weather = w, fresh = fresh }
end

local function text(t)
    local ok, s = pcall(function() return t:ToString() end)
    return ok and s or ""
end

-- Lift statuses about the clock, seen in the usage log (April-May Y2): never a sign of conditions.
M.HOURS_STATUSES = { "closed for the night", "opening soon", "running after hours", "winding down" }

-- Whether a lift's status says it is closed for snow conditions. Closed for hours, broken down, stopped or
-- slowed for wind is not about the snow, so it counts as open terrain.
function M.closedForSnow(label, reason)
    local l = (label or ""):lower()
    for _, h in ipairs(M.HOURS_STATUSES) do
        if l:find(h, 1, true) then return false end
    end
    return (l .. " " .. (reason or ""):lower()):find("snow", 1, true) ~= nil
end

-- Reads the report from the game.
function M.read()
    local lifts, open = 0, 0
    for _, l in ipairs(FindAllOf("LiftActor") or {}) do
        if game.valid(l) and not l:GetFullName():find("Default__", 1, true) then
            lifts = lifts + 1
            if not M.closedForSnow(text(l:GetStatusLabelText()), text(l:GetStatusReasonText())) then open = open + 1 end
        end
    end
    local trails, trailsOn = 0, 0
    game.require("TrailMapSubsystem").RegisteredTrails:ForEach(function(_, v)
        trails = trails + 1
        if not v:get().bManuallyDisabled then trailsOn = trailsOn + 1 end
    end)
    local w = game.require("WeatherSubsystem")
    local ts = game.require("TimeSubsystem")
    local now = ts:GetTotalGameHoursElapsed()
    local fresh = 0
    for _, s in ipairs(snowLog) do
        if now - s.t <= M.FRESH_WINDOW_H then fresh = fresh + s.h end
    end
    local month = ts:GetCurrentMonth() + 1
    return {
        lifts = lifts, liftsOpen = open, trails = trails, trailsOpen = trailsOn,
        freshHours = fresh, weather = w:GetWeatherType(), tempC = w:GetBaseTemperature(),
        month = month, now = now, game = guests.gameDemand(month),
    }
end

-- Counts snowfall hours since the last tick (at most an hour at a time, so a pause or load doesn't count).
local function logSnow(r)
    if lastT ~= nil and r.now > lastT then
        local dt = math.min(1, r.now - lastT)
        if (r.weather == 2 or r.weather == 3) and r.tempC <= M.RAIN_ABOVE_C then
            snowLog[#snowLog + 1] = { t = r.now, h = dt }
        end
    end
    lastT = r.now
    while #snowLog > 0 and r.now - snowLog[1].t > M.FRESH_WINDOW_H do table.remove(snowLog, 1) end
end

local current = nil -- last report and demand, for state() and status()

function M.tick()
    if not L.on then return end
    local r = M.read()
    logSnow(r)
    r.freshHours = 0
    for _, s in ipairs(snowLog) do r.freshHours = r.freshHours + s.h end
    local demand, parts = M.score(r)
    if lastMonth ~= nil and lastMonth ~= r.month then guests.setDemandOverride(lastMonth, nil) end
    local prev = current and current.month == r.month and current.demand or nil
    if prev == nil or math.abs(prev - demand) >= M.STEP / 2 then guests.setDemandOverride(r.month, demand) end
    lastMonth = r.month
    r.demand, r.parts = demand, parts
    current = r
end

local loop = nil
function M.start()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(10000, function()
        local ok, err = pcall(M.tick)
        if not ok then print("[SkiPanel] Snow report failed: " .. tostring(err) .. "\n") end
    end)
end

function M.set(on)
    if on then
        L.on = true
        saved.save()
        M.tick()
        return "Snow report on: guest demand now follows conditions. " .. M.status()
    end
    L.on = nil
    saved.save()
    if lastMonth ~= nil then guests.setDemandOverride(lastMonth, nil) end
    lastMonth, current = nil, nil
    return "Snow report off: guest demand follows the game's months again."
end

function M.status()
    local r = current or M.read()
    local demand = current and current.demand or M.score(r)
    local game = guests.gameDemand(r.month)
    return string.format("%d/%d lifts open, %d/%d trails, fresh snow %.1f h in 48 h, %s %.0f F -> demand %.2f (game's month: %s)%s",
        r.liftsOpen, r.lifts, r.trailsOpen, r.trails, r.freshHours, WEATHER[r.weather] or tostring(r.weather),
        r.tempC * 9 / 5 + 32, demand, game and string.format("%.2f", game) or "?", L.on and "" or " [off]")
end

-- Live values for the Stream Deck link (cheap: only the last tick's numbers).
function M.state()
    if current == nil then return { on = L.on == true } end
    return {
        on = L.on == true, demand = current.demand, month = guests.gameDemand(current.month),
        lifts = current.lifts, liftsOpen = current.liftsOpen, fresh = current.freshHours,
    }
end

return M
