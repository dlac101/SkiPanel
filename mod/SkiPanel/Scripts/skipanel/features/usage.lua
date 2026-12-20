-- Usage log: how guests use each trail and lift, by time of day and through the season.
--
-- The game itself keeps only totals (per trail: runs this month and lifetime runs by skill; per lift: riders this
-- hour, today, this month and all time; per month: busiest lift and top trail). Nothing per trail per hour. So
-- every quarter game hour SkiPanel appends one JSON line to %LOCALAPPDATA%\SkiPanel\usage-<map>.jsonl with:
--   t      total game hours elapsed (GetTotalGameHoursElapsed), y year, m fiscal month (0 = July), h hour of day
--   dark   the game's own IsDark
--   g      guests: { total, skiing, walking, queuing, onLift, inside }
--   tr     trails: { id, name, difficulty, runsThisMonth, skiersNow, litSkiersNow, open, close, disabled,
--          lengthM, widthM }  (lifetime runs by skill is a C array that UE4SS shows as its first item only)
--   li     lifts: { name, type, seats, ridersAllTime, ridersThisHour, queueNow, waitSec, status, open, close }
-- Runs and riders are counters, so the runs between two lines are their difference (nothing is lost when a
-- sample is skipped, e.g. at high speed). Skiers and queues are head counts at that moment.
-- One pass over the guests takes about 10 ms at 900 guests (measured 2026-12-19), so this stays cheap.
-- On unless switched off with "sp usage off" (remembered across restarts).
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

M.STEP_HOURS = 0.25 -- one line per quarter game hour
M.CHECK_MS = 2000   -- how often the clock is looked at

local SKIING, WALKING, QUEUING, ON_LIFT, IN_BUILDING = 4, 1, 2, 3, 5

local L = saved.lasting("usage")
local loop = nil
local lastBucket = nil
local written, lastError, lastPath, lastAt = 0, nil, nil, nil

local function log(msg) print("[SkiPanel] " .. tostring(msg) .. "\n") end

local function guidKey(g)
    return string.format("%08x%08x%08x%08x", g.A & 0xffffffff, g.B & 0xffffffff, g.C & 0xffffffff, g.D & 0xffffffff)
end

local function round(x, step) return math.floor(x / step + 0.5) * step end

-- Short map name from an object path, e.g. "Map_sugar_bowl_real".
function M.mapName(fullName)
    return fullName:match("/([%w_%-]+)%.[%w_%-]+:") or "resort"
end

-- Head counts from the guest arrays: per trail { skiers, lit }, per lift queue length, and state totals.
-- GuestsHot and Guests are parallel arrays (same index = same guest); queues count guests waiting
-- (hot state 2) by their QueueLiftId.
function M.countGuests(gss)
    local trails, states, stateAt = {}, {}, {}
    local n = 0
    gss.GuestsHot:ForEach(function(i, e)
        local g = e:get()
        local st = g.ActivityState
        n = n + 1
        stateAt[n] = st
        states[st] = (states[st] or 0) + 1
        if st == SKIING then
            local id = g.CurrentTrailId
            local t = trails[id]
            if t == nil then t = { 0, 0 }; trails[id] = t end
            t[1] = t[1] + 1
            if g.bLitByFixture then t[2] = t[2] + 1 end
        end
    end)
    local queues = {}
    local k = 0
    gss.Guests:ForEach(function(_, e)
        k = k + 1
        if stateAt[k] == QUEUING then
            local key = guidKey(e:get().QueueLiftId)
            queues[key] = (queues[key] or 0) + 1
        end
    end)
    return trails, queues, states, n
end

local function text(v)
    if v == nil then return "" end
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or ""
end

local function trailWidthM(info)
    local w = info.Curve.CorridorWidth
    return round(w / 100, 0.1)
end

-- Builds one sample (a plain table). Raises when no resort is loaded.
function M.sample()
    local ts = game.require("TimeSubsystem")
    local tm = game.require("TrailMapSubsystem")
    local gss = game.require("GuestSimulationSubsystem")
    local cal = game.get("CalendarSubsystem")

    local onTrail, queues, states, total = M.countGuests(gss)

    local trails = {}
    tm.RegisteredTrails:ForEach(function(k, v)
        local id, info = k:get(), v:get()
        local here = onTrail[id] or { 0, 0 }
        trails[#trails + 1] = {
            id, text(info.DisplayName), info.PlayerRatedDifficulty, info.RunsThisMonth,
            here[1], here[2], info.OpenHour, info.CloseHour, info.bManuallyDisabled and 1 or 0,
            round(info.Length / 100, 1), trailWidthM(info),
        }
    end)
    table.sort(trails, function(a, b) return a[1] < b[1] end)

    local lifts = {}
    for _, l in ipairs(FindAllOf("LiftActor") or {}) do
        if game.valid(l) then
            local name = text(l.InstanceName)
            if name == "" then name = text(l.DisplayName) end
            local q = queues[guidKey(l:GetLiftId())] or 0
            lifts[#lifts + 1] = {
                name, l:GetLiftType(), l:GetCapacity(), l:GetTotalGuestRidersAllTime(), l:GetRidersThisHour(), q,
                round(l:GetEstimatedQueueWaitSeconds(q), 1), text(l:GetStatusLabelText()), l:GetOpenHour(), l:GetCloseHour(),
            }
        end
    end
    table.sort(lifts, function(a, b) return a[1] < b[1] end)

    return {
        v = 1,
        t = round(ts:GetTotalGameHoursElapsed(), 0.001),
        y = cal and cal:GetYearNumber() or nil,
        m = cal and cal:GetCurrentMonth() or nil,
        h = round(ts:GetTimeOfDayHours(), 0.01),
        dark = ts:IsDark(),
        map = M.mapName(tm:GetFullName()),
        g = { total, states[SKIING] or 0, states[WALKING] or 0, states[QUEUING] or 0, states[ON_LIFT] or 0,
            states[IN_BUILDING] or 0 },
        tr = trails,
        li = lifts,
    }
end

-- File for a map's log.
function M.path(map)
    local dir = os.getenv("LOCALAPPDATA")
    if dir == nil then error("LOCALAPPDATA is not set") end
    return dir .. "/SkiPanel/usage-" .. map .. ".jsonl"
end

local function append(path, line)
    local f = io.open(path, "ab")
    if f == nil then
        -- First use on a PC without the Stream Deck plugin: make the folder.
        os.execute('mkdir "' .. path:match("^(.*)[/\\][^/\\]*$"):gsub("/", "\\") .. '" 2>nul')
        f = io.open(path, "ab")
        if f == nil then error("can't write " .. path) end
    end
    f:write(line, "\n")
    f:close()
end

-- Takes one sample and appends it. Returns the sample.
function M.write()
    local s = M.sample()
    local path = M.path(s.map)
    append(path, require("skipanel.link").encode(s))
    written, lastPath, lastAt = written + 1, path, s.t
    return s
end

-- Called every CHECK_MS: samples once per STEP_HOURS of game time (never while paused: the clock stands still).
function M.tick()
    if L.off then return end
    local ts = game.get("TimeSubsystem")
    if ts == nil then return end
    local bucket = math.floor(ts:GetTotalGameHoursElapsed() / M.STEP_HOURS)
    if bucket == lastBucket then return end
    lastBucket = bucket
    M.write()
end

function M.start()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(M.CHECK_MS, function()
        local ok, err = pcall(M.tick)
        if not ok then
            err = tostring(err)
            if err ~= lastError then log("Usage log: " .. err) end
            lastError = err
        else
            lastError = nil
        end
    end)
end

function M.setOn(on)
    L.off = (not on) or nil
    saved.save()
    if on then
        lastBucket = nil
        return "Usage log on: one line every " .. math.floor(M.STEP_HOURS * 60) .. " game minutes."
    end
    return "Usage log off."
end

function M.status()
    local state = L.off and "off" or "on"
    local where = lastPath
    if where == nil then
        local tm = game.get("TrailMapSubsystem")
        where = tm and M.path(M.mapName(tm:GetFullName())) or "?"
    end
    local size = ""
    local f = io.open(where, "rb")
    if f then
        size = string.format(", file %.0f KB", f:seek("end") / 1024)
        f:close()
    end
    local last = lastAt and string.format(", last at game hour %.2f", lastAt) or ""
    local err = lastError and (", last error: " .. lastError) or ""
    return string.format("Usage log %s: %d line(s) this session%s%s%s. %s", state, written, last, size, err, where)
end

-- One sample now, summarised (handy to check it works).
function M.now()
    local s = M.write()
    local busiest = {}
    for _, t in ipairs(s.tr) do busiest[#busiest + 1] = t end
    table.sort(busiest, function(a, b) return a[5] > b[5] end)
    local parts = {}
    for i = 1, math.min(3, #busiest) do
        if busiest[i][5] > 0 then parts[#parts + 1] = busiest[i][2] .. " " .. busiest[i][5] end
    end
    local queue, at = 0, ""
    for _, l in ipairs(s.li) do
        if l[6] > queue then queue, at = l[6], l[1] end
    end
    return string.format("Logged %d guests, %d skiing (%s); longest queue %d at %s. %s", s.g[1], s.g[2],
        #parts > 0 and table.concat(parts, ", ") or "nobody on a trail", queue, at ~= "" and at or "-", lastPath)
end

return M
