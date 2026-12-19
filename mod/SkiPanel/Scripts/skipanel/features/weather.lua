-- Weather and temperature. Verified live on CL9963 (2026-12-19):
--   The weather follows UWeatherSubsystem.ForecastTimeline: when a slot's StartGameHour passes, the weather
--   becomes that slot's Weather. Editing upcoming slots changes the weather when they start, and pulling the
--   next slot's StartGameHour to just after now makes the change happen at once.
--   CurrentBaseTemperature can be written; the game then drifts it back toward its own target
--   (about 0.35 C per 0.05 game hours), so holding a temperature means re-applying it.
local game = require("skipanel.game")

local M = {}

M.TYPES = { sunny = 0, cloudy = 1, snow = 2, snowing = 2, blizzard = 3 }
M.NAMES = { [0] = "Sunny", [1] = "Cloudy", [2] = "Snowing", [3] = "Blizzard" }

local function now()
    return game.require("TimeSubsystem"):GetTotalGameHoursElapsed()
end

function M.status()
    local w = game.require("WeatherSubsystem")
    local c = w:GetBaseTemperature()
    return string.format("%s, %.1f C / %.1f F, next change in %.1f h%s",
        M.NAMES[w:GetWeatherType()] or tostring(w:GetWeatherType()), c, c * 9 / 5 + 32,
        w:GetHoursUntilNextWeatherChange(), M.holdingTemperature() and " (temperature held)" or "")
end

-- Sets the weather to `weatherType` now and keeps it for `hours` game hours by rewriting the forecast.
-- After that the normal forecast resumes.
function M.setWeather(weatherType, hours)
    if M.NAMES[weatherType] == nil then error("unknown weather type " .. tostring(weatherType)) end
    hours = tonumber(hours) or 6
    local w = game.require("WeatherSubsystem")
    local t = now()
    local pulled, covered = false, 0
    w.ForecastTimeline:ForEach(function(_, element)
        local slot = element:get()
        if slot.StartGameHour > t and slot.StartGameHour <= t + hours then
            if not pulled then
                slot.StartGameHour = t + 0.02 -- the change happens at once
                pulled = true
            end
            slot.Weather = weatherType
            covered = covered + 1
        end
    end)
    if not pulled then
        -- No slot inside the window: pull the first future slot forward instead.
        w.ForecastTimeline:ForEach(function(_, element)
            local slot = element:get()
            if not pulled and slot.StartGameHour > t then
                slot.StartGameHour = t + 0.02
                slot.Weather = weatherType
                pulled = true
                covered = 1
            end
        end)
    end
    if not pulled then error("the forecast has no upcoming slot to change") end
    return string.format("%s now, for about %g game hours (%d forecast slot(s)).", M.NAMES[weatherType], hours, covered)
end

-- Temperature --------------------------------------------------------------

local holdHandle = nil
local heldCelsius = nil

function M.holdingTemperature() return holdHandle ~= nil end

function M.releaseTemperature()
    if holdHandle ~= nil then
        pcall(CancelDelayedAction, holdHandle)
        holdHandle = nil
        heldCelsius = nil
        return "Temperature released; the game's own weather takes over again."
    end
    return "No temperature was being held."
end

-- Sets the base temperature (Celsius). With hold = true it is re-applied every 2 real seconds until released.
function M.setTemperature(celsius, hold)
    celsius = tonumber(celsius)
    if celsius == nil then error("temperature must be a number (Celsius)") end
    game.require("WeatherSubsystem").CurrentBaseTemperature = celsius
    if hold then
        M.releaseTemperature()
        heldCelsius = celsius
        holdHandle = LoopInGameThreadWithDelay(2000, function()
            local w = game.get("WeatherSubsystem")
            if w ~= nil then w.CurrentBaseTemperature = heldCelsius end
        end)
    end
    return string.format("Base temperature set to %.1f C / %.1f F%s.", celsius, celsius * 9 / 5 + 32,
        hold and " and held" or " (it drifts back over time)")
end

return M
