-- Calm winds. Verified live on CL9963 (2026-12-19):
--   The wind follows UWeatherSubsystem.ForecastTimeline: each slot (FForecastEntry) has a WindSpeedMph, and the
--   live wind (GetWindSpeedMph) eases toward the current slot's speed, about 8 mph per game hour when far off and
--   slower as it gets close. Capping the current and later slots at 10 mph took the wind from 24.6 to 11.9 mph in
--   under two game hours while a 40 mph slot was current, and lifts "Slowed for wind" went from 3 to 0 once the
--   wind at the top fell under about 20 mph. The live speed and each lift's own wind-hold limit are not reachable.
--   The forecast is part of the player's save, so the slots' original speeds are remembered (lasting, per map and
--   slot start hour) and put back when calm winds is switched off.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

M.DEFAULT_CAP = 10 -- mph; lifts here stopped slowing at about 20 mph at the top, which runs windier than the base

-- on = calm winds on; cap = mph; slots = "<map>#<start hour>" -> { mph = the slot's own speed, set = what we set }
local L = saved.lasting("wind")
L.slots = L.slots or {}

local function differs(a, b) return math.abs(a - b) > 0.01 end
local function cap() return L.cap or M.DEFAULT_CAP end

-- The map's path from the weather subsystem's full name (its own object name changes on every load).
local function mapKey(w)
    local full = w:GetFullName()
    return full:match("^%S+%s+([^:]+):") or full
end

local function slotKey(map, slot) return string.format("%s#%.3f", map, slot.StartGameHour) end

-- Brings every current and upcoming slot in line: capped while on, its own speed otherwise.
-- Returns the number of slots changed and the number held below their own speed, or nil without a resort.
local function sync()
    local w = game.get("WeatherSubsystem")
    local t = game.get("TimeSubsystem")
    if w == nil or t == nil then return nil end
    local now = t:GetTotalGameHoursElapsed()
    local map = mapKey(w)
    local slots, current = {}, 1
    w.ForecastTimeline:ForEach(function(_, element)
        local slot = element:get()
        slots[#slots + 1] = slot
        if slot.StartGameHour <= now then current = #slots end
    end)

    local changed, held, seen, dirty = 0, 0, {}, false
    for i = current, #slots do
        local slot = slots[i]
        local key = slotKey(map, slot)
        seen[key] = true
        local record = L.slots[key]
        if record ~= nil and differs(slot.WindSpeedMph, record.set) then
            record = nil -- the game or the player changed this slot since: its speed is its own now
            L.slots[key] = nil
            dirty = true
        end
        local own = record and record.mph or slot.WindSpeedMph
        local want = L.on and math.min(own, cap()) or own
        if differs(slot.WindSpeedMph, want) then
            slot.WindSpeedMph = want
            changed = changed + 1
        end
        if want < own then
            if record == nil or differs(record.set, want) then
                L.slots[key] = { mph = own, set = want }
                dirty = true
            end
            held = held + 1
        elseif record ~= nil then
            L.slots[key] = nil
            dirty = true
        end
    end
    -- Slots of this map that have passed or left the forecast need no record.
    local prefix = map .. "#"
    for key in pairs(L.slots) do
        if key:sub(1, #prefix) == prefix and not seen[key] then
            L.slots[key] = nil
            dirty = true
        end
    end
    if dirty then saved.save() end
    return changed, held
end
M.sync = sync

-- Lifts currently slowed or held by wind (their status reason mentions wind).
local function liftsSlowed()
    local n = 0
    for _, lift in ipairs(FindAllOf("LiftActor") or {}) do
        if lift:IsValid() and not lift:GetFullName():find("Default__", 1, true) then
            local ok, reason = pcall(function() return lift:GetStatusReasonText():ToString() end)
            if ok and reason:lower():find("wind", 1, true) then n = n + 1 end
        end
    end
    return n
end

local loop = nil
function M.start()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(10000, function()
        local ok, err = pcall(function()
            if L.on or next(L.slots) ~= nil then sync() end
        end)
        if not ok then print("[SkiPanel] Calm winds check failed: " .. tostring(err) .. "\n") end
    end)
end

function M.setCalm(on)
    L.on = on or nil
    saved.save()
    local changed, held = sync()
    if changed == nil then error("WeatherSubsystem not found (is a resort loaded?)") end
    local w = game.require("WeatherSubsystem")
    if not on then
        return string.format("Calm winds off: %d forecast slot(s) back to their own wind. Wind now %.0f mph.",
            changed, w:GetWindSpeedMph())
    end
    return string.format("Calm winds on: forecast wind capped at %d mph (%d slot(s) held down). Wind now %.0f mph; it eases down over a game hour or two.",
        cap(), held, w:GetWindSpeedMph())
end

function M.setCap(mph)
    mph = tonumber(mph)
    if mph == nil or mph < 0 or mph > 60 then error("cap must be 0-60 mph") end
    L.cap = math.floor(mph + 0.5)
    saved.save()
    local changed, held = sync()
    return string.format("Calm winds cap %d mph%s.", L.cap,
        L.on and string.format(" (%d slot(s) held down)", held or 0) or " (switch it on with: sp wind calm on)")
end

function M.status()
    local w = game.require("WeatherSubsystem")
    local slowed = liftsSlowed()
    return string.format("Wind %.0f mph; calm winds %s; %d lift(s) slowed by wind",
        w:GetWindSpeedMph(), L.on and ("on, cap " .. cap() .. " mph") or "off", slowed)
end

-- Live values for the Stream Deck link.
function M.state()
    local w = game.require("WeatherSubsystem")
    return { calm = L.on == true, cap = cap(), mph = math.floor(w:GetWindSpeedMph() + 0.5), slowed = liftsSlowed() }
end

return M
