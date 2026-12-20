-- Trails. Verified live on CL9963 (2026-12-19):
--   UTrailMapSubsystem:SetTrailDisabled(id, bool) closes/opens a trail at once (IsTrailDisabled agrees).
--   SetTrailGroomed(id, bool) flips FTrailInfo.bIsGroomed at once. Whether that grooms the snow surface is
--   unconfirmed: real grooming is done by snowcats and stored in the snow sim's textures, which Lua can't reach.
--   Bowls can't be groomed (ETrailShape.Bowl = 1), so they are skipped.
-- Daylight hours: FTrailInfo has OpenHour, CloseHour and bNightSkiing, and guests on a trail without night
-- skiing after dark complain it's too dark (FGuestState.bOnDarkTrail, DarkExposure; complaint TooDark = 49).
-- bNightSkiing stays false even on fully lit trails, so "unlit" means: no night skiing and less than 80% of the
-- trail inside light zones (lights.lua). With daylight on, SkiPanel keeps every unlit trail's hours inside today's sunrise-sunset (rounded inward to
-- the half hour, the game's step) through UTrailMapSubsystem:SetTrailHours, the call the game's trail panel uses, so the hours
-- are part of the player's save. The player's own hours are remembered (lasting, per map and trail) and come
-- back when daylight is switched off, when a trail gets night skiing, or when sunset moves past them.
local game = require("skipanel.game")
local saved = require("skipanel.saved")
local lights = require("skipanel.features.lights")

local M = {}

-- on = daylight switched on; hours = "<resort>#<trail id>" -> { open, close (the player's), setOpen, setClose }
-- for trails whose hours SkiPanel changed.
local L = saved.lasting("trails")
L.hours = L.hours or {}

local SHAPE_BOWL = 1

local function eachTrail(fn)
    local tm = game.require("TrailMapSubsystem")
    local list = {}
    tm.RegisteredTrails:ForEach(function(key, value)
        local info = value:get()
        list[#list + 1] = {
            id = key:get(),
            name = info.DisplayName:ToString(),
            shape = info.Shape,
            groomed = info.bIsGroomed,
            disabled = info.bManuallyDisabled,
        }
    end)
    -- Change after reading, so the map isn't modified while it is being walked.
    for _, trail in ipairs(list) do fn(tm, trail) end
    return #list
end

-- Daylight hours ---------------------------------------------------------------

-- Trail hours go in half-hour steps: SetTrailHours rounds to the nearest 0:30 (16.75 -> 17.0, 16.6 -> 16.5;
-- tested 2026-12-19). Asking for a quarter hour stored something else, which looked like a player edit and was
-- adopted as the player's own hours (Snow Angel's 18:00 became 17:00). So daylight uses whole half hours.
local STEP = 0.5
local function floorQ(h) return math.floor(h / STEP + 1e-6) * STEP end
local function ceilQ(h) return math.ceil(h / STEP - 1e-6) * STEP end
local function differs(a, b) return math.abs(a - b) > 0.01 end
local function hhmm(h) return string.format("%d:%02d", math.floor(h), math.floor((h % 1) * 60 + 0.5)) end

-- The resort's key: the map's path from the trail map subsystem's full name, e.g.
-- "/Game/Maps/Generated/Map_sugar_bowl_real.Map_sugar_bowl_real". The subsystem's own object name changes every
-- time a save is loaded (TrailMapSubsystem_2147481519 -> _2147241161, seen 2026-12-19), so it can't be part of
-- the key. Two saves on the same map share a key; a record whose hours don't match is dropped (player's edit).
local function resortKey(tm)
    local full = tm:GetFullName()
    return full:match("^%S+%s+([^:]+):") or full
end

-- Records filed under the old key (the subsystem's full name) move to the map key.
local function migrate(tm)
    local key = resortKey(tm)
    local moved = false
    for old, entry in pairs(L.hours) do
        local path, id = old:match("^TrailMapSubsystem ([^:]+):[^#]*#(%d+)$")
        if path == key then
            local new = key .. "#" .. id
            if L.hours[new] == nil then L.hours[new] = entry end
            L.hours[old] = nil
            moved = true
        end
    end
    if moved then saved.save() end
end

-- Number of trails in this resort whose hours SkiPanel has changed.
local function limitedHere(tm)
    migrate(tm)
    local prefix, n = resortKey(tm) .. "#", 0
    for key in pairs(L.hours) do
        if key:sub(1, #prefix) == prefix then n = n + 1 end
    end
    return n
end

-- Brings every trail's hours in line: inside daylight when daylight is on and the trail has no night skiing,
-- otherwise the player's own hours. Returns changed, limited, skipped (trails entirely in the dark), or nil
-- when no resort is loaded.
local function sync()
    local tm, t = game.get("TrailMapSubsystem"), game.get("TimeSubsystem")
    if tm == nil or t == nil then return nil end
    migrate(tm)
    local sunrise, sunset = ceilQ(t:GetSunriseHour()), floorQ(t:GetSunsetHour())
    local prefix = resortKey(tm) .. "#"
    local list = {}
    tm.RegisteredTrails:ForEach(function(key, value)
        local info = value:get()
        list[#list + 1] = { id = key:get(), open = info.OpenHour, close = info.CloseHour, lit = info.bNightSkiing }
    end)
    -- Light coverage; if it can't be read, fall back to the night skiing flag alone.
    local okCov, coverage = pcall(lights.trailCoverage)
    if not okCov then coverage = {} end
    local changed, limited, skipped, dirty = 0, 0, 0, false
    for _, trail in ipairs(list) do
        local cov = coverage[trail.id]
        -- Held on the old measure (inside a light's EffectRadius) since 2026-12-19: on the real reach most trails
        -- read 40-78% lit and would be cut back to daylight. Switch to cov.coverage once they are re-lit.
        if cov ~= nil and (cov.zone or cov.coverage) >= lights.LIT_ENOUGH then trail.lit = true end
        local key = prefix .. trail.id
        local r = L.hours[key]
        if r ~= nil and (differs(trail.open, r.setOpen) or differs(trail.close, r.setClose)) then
            r = nil -- the player changed the hours since: theirs now
        end
        local own = r or { open = trail.open, close = trail.close }
        local wantOpen, wantClose = own.open, own.close
        if L.on and not trail.lit then
            local o, c = math.max(own.open, sunrise), math.min(own.close, sunset)
            if c - o >= STEP then wantOpen, wantClose = o, c else skipped = skipped + 1 end
        end
        if differs(trail.open, wantOpen) or differs(trail.close, wantClose) then
            tm:SetTrailHours(trail.id, wantOpen, wantClose)
            changed = changed + 1
        end
        if differs(wantOpen, own.open) or differs(wantClose, own.close) then
            local entry = { open = own.open, close = own.close, setOpen = wantOpen, setClose = wantClose }
            if L.hours[key] == nil or differs(L.hours[key].setOpen, wantOpen) or differs(L.hours[key].setClose, wantClose) then
                dirty = true
            end
            L.hours[key] = entry
            limited = limited + 1
        elseif L.hours[key] ~= nil then
            L.hours[key] = nil
            dirty = true
        end
    end
    -- Trails that no longer exist in this resort.
    local ids = {}
    for _, trail in ipairs(list) do ids[prefix .. trail.id] = true end
    for key in pairs(L.hours) do
        if key:sub(1, #prefix) == prefix and not ids[key] then L.hours[key] = nil; dirty = true end
    end
    if dirty then saved.save() end
    return changed, limited, skipped, sunrise, sunset
end

-- Keeps checking every 15 seconds (sunset moves through the season, trails get built or lit, resorts load).
-- Runs whenever daylight is on or this resort still has hours to put back. Started once by main.lua.
local loop = nil
function M.startDaylight()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(15000, function()
        local ok, err = pcall(function()
            local tm = game.get("TrailMapSubsystem")
            if tm ~= nil and (L.on or limitedHere(tm) > 0) then sync() end
        end)
        if not ok then print("[SkiPanel] Daylight hours check failed: " .. tostring(err) .. "\n") end
    end)
end

function M.setDaylight(on)
    L.on = on or nil
    saved.save()
    local changed, limited, skipped, sunrise, sunset = sync()
    if changed == nil then error("TrailMapSubsystem not found (is a resort loaded?)") end
    if not on then
        return string.format("Daylight hours off: %d trail(s) back to your own hours.", changed)
    end
    return string.format("Unlit trails now keep to daylight (%s-%s today): %d trail(s) limited, %d changed now%s.",
        hhmm(sunrise), hhmm(sunset), limited, changed,
        skipped > 0 and string.format(", %d left alone (their hours are all after dark)", skipped) or "")
end

-- Opening time for every trail ------------------------------------------------------------------------------

-- Parses "8", "8:30", "8.5", "830", "8am", "8:30am", "1pm" into game hours. nil when it isn't a time.
function M.parseHour(text)
    text = (text or ""):lower():gsub("%s", "")
    local body, ampm = text:match("^(.-)([ap]m?)$")
    if body == nil then body = text end
    local h, m = body:match("^(%d%d?):(%d%d)$")
    if h == nil then h, m = body:match("^(%d%d?)(%d%d)$") end
    local hour
    if h ~= nil then
        hour = tonumber(h) + tonumber(m) / 60
        if tonumber(m) >= 60 then return nil end
    else
        hour = tonumber(body:match("^%d+%.?%d*$") or "")
    end
    if hour == nil then return nil end
    if ampm ~= nil then
        if hour < 1 or hour >= 13 then return nil end
        if hour >= 12 then hour = hour - 12 end
        if ampm:sub(1, 1) == "p" then hour = hour + 12 end
    end
    if hour < 0 or hour >= 24 then return nil end
    return hour
end

-- Sets every trail's opening hour and leaves each trail's closing hour alone. Works with daylight hours: the
-- new opening becomes the player's own, so daylight starts from it at once, and switching daylight off later
-- gives it back rather than the old one. Trails that close at or before the new opening are left alone.
function M.setAllOpenHour(hour)
    local tm = game.require("TrailMapSubsystem")
    migrate(tm)
    local want = math.floor(hour / STEP + 0.5) * STEP -- the game's half-hour step
    local prefix = resortKey(tm) .. "#"
    local list = {}
    tm.RegisteredTrails:ForEach(function(key, value)
        local info = value:get()
        list[#list + 1] = { id = key:get(), name = info.DisplayName:ToString(), open = info.OpenHour, close = info.CloseHour }
    end)
    local set, same, tooLate, dirty = 0, 0, {}, false
    for _, trail in ipairs(list) do
        local key = prefix .. trail.id
        local r = L.hours[key]
        if r ~= nil and (differs(trail.open, r.setOpen) or differs(trail.close, r.setClose)) then r = nil end
        -- The trail's own closing hour (before any daylight limit).
        local close = r and r.close or trail.close
        if close - want < STEP then
            tooLate[#tooLate + 1] = string.format("%s (closes %s)", trail.name, hhmm(close))
        elseif r == nil and not differs(trail.open, want) then
            same = same + 1
        else
            tm:SetTrailHours(trail.id, want, close)
            if r ~= nil then
                -- Keep the record in step with what is on the trail now, so sync() sees no player edit.
                r.open, r.setOpen, r.setClose = want, want, close
                dirty = true
            end
            set = set + 1
        end
    end
    if dirty then saved.save() end
    -- Daylight puts unlit trails' openings back after sunrise (and its own closings back) right away.
    local laterByDaylight = 0
    if L.on then
        sync()
        tm.RegisteredTrails:ForEach(function(_, value)
            local info = value:get()
            if info.OpenHour > want + 0.01 then laterByDaylight = laterByDaylight + 1 end
        end)
    end
    local msg = string.format("Trails open at %s: %d changed, %d already did", hhmm(want), set, same)
    if differs(want, hour) then msg = msg .. string.format(" (%s rounded to the half hour)", hhmm(hour)) end
    if laterByDaylight > 0 then
        msg = msg .. string.format("; %d unlit trail(s) open at sunrise instead (daylight hours on)", laterByDaylight)
    end
    if #tooLate > 0 then
        local shown = { table.unpack(tooLate, 1, math.min(#tooLate, 4)) }
        if #tooLate > #shown then shown[#shown + 1] = (#tooLate - #shown) .. " more" end
        msg = msg .. string.format("; %d left alone, they close by then: %s", #tooLate, table.concat(shown, ", "))
    end
    return msg .. "."
end

function M.status()
    local open, closed, groomed = 0, 0, 0
    local total = eachTrail(function(_, t)
        if t.disabled then closed = closed + 1 else open = open + 1 end
        if t.groomed then groomed = groomed + 1 end
    end)
    local daylight = ""
    if L.on then
        daylight = string.format("; daylight hours on (%d limited)", limitedHere(game.require("TrailMapSubsystem")))
    end
    return string.format("%d trails: %d open, %d closed, %d marked groomed%s", total, open, closed, groomed, daylight)
end

-- Live values for the Stream Deck link.
function M.state()
    local s = { open = 0, closed = 0, groomed = 0, daylight = L.on == true }
    s.total = eachTrail(function(_, t)
        if t.disabled then s.closed = s.closed + 1 else s.open = s.open + 1 end
        if t.groomed then s.groomed = s.groomed + 1 end
    end)
    s.limited = limitedHere(game.require("TrailMapSubsystem"))
    return s
end

function M.setAllOpen(open)
    local changed = 0
    eachTrail(function(tm, t)
        if t.disabled == open then
            tm:SetTrailDisabled(t.id, not open)
            changed = changed + 1
        end
    end)
    return string.format("%s %d trail(s). %s", open and "Opened" or "Closed", changed, M.status())
end

function M.setAllGroomed(groomed)
    local changed, bowls = 0, 0
    eachTrail(function(tm, t)
        if t.shape == SHAPE_BOWL then
            bowls = bowls + 1
        elseif t.groomed ~= groomed then
            tm:SetTrailGroomed(t.id, groomed)
            changed = changed + 1
        end
    end)
    return string.format("Marked %d trail(s) %s%s. %s", changed, groomed and "groomed" or "ungroomed",
        bowls > 0 and (" (" .. bowls .. " bowl(s) skipped)") or "", M.status())
end

return M
