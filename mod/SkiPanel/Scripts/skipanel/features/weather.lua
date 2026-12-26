-- Weather and temperature. Verified live on CL9963 (2026-12-19):
--   The weather follows UWeatherSubsystem.ForecastTimeline: when a slot's StartGameHour passes, the weather
--   becomes that slot's Weather. Editing upcoming slots changes the weather when they start, and pulling the
--   next slot's StartGameHour to just after now makes the change happen at once.
--   CurrentBaseTemperature can be written; the game then drifts it back toward its own target
--   (about 0.35 C per 0.05 game hours), so holding a temperature means re-applying it.
--   Snowing/Blizzard fall as rain when it's warm (seen at 42 F), so snow weather also holds the temperature
--   below freezing until the snow ends.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads: hold = { c = Celsius, untilHour = game hour or nil } while a temperature is held.
local S = saved.get("weather")

M.TYPES = { sunny = 0, cloudy = 1, snow = 2, snowing = 2, blizzard = 3 }
M.NAMES = { [0] = "Sunny", [1] = "Cloudy", [2] = "Snowing", [3] = "Blizzard" }

M.SNOW_CELSIUS = -8 -- 17.6 F: the warmest temperature held during forced snow
M.SNOW_ABOVE_CELSIUS = -2 -- a manual hold at or below this is cold enough and is left alone

-- Temperature hold state (used by setWeather and the temperature functions below).
local holdHandle = nil
local heldCelsius = nil
local holdUntil = nil -- game hour at which an automatic hold ends by itself
local holdAuto = false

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

-- Live values for the Stream Deck link. heldF is set while SkiPanel holds a temperature; auto marks the
-- automatic hold that keeps forced snow cold.
function M.state()
    local w = game.require("WeatherSubsystem")
    local c = w:GetBaseTemperature()
    return {
        type = w:GetWeatherType(),
        name = M.NAMES[w:GetWeatherType()] or tostring(w:GetWeatherType()),
        tempC = c,
        tempF = c * 9 / 5 + 32,
        nextChange = w:GetHoursUntilNextWeatherChange(),
        heldF = holdHandle ~= nil and (heldCelsius * 9 / 5 + 32) or nil,
        auto = holdHandle ~= nil and holdAuto or nil,
    }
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

    -- The forced weather lasts until the first slot we didn't change starts.
    local endsAt = nil
    w.ForecastTimeline:ForEach(function(_, element)
        local start = element:get().StartGameHour
        if start > t + hours and (endsAt == nil or start < endsAt) then endsAt = start end
    end)
    endsAt = endsAt or (t + hours)

    local extra = ""
    local snowy = weatherType == M.TYPES.snow or weatherType == M.TYPES.blizzard
    local coldManualHold = holdHandle ~= nil and not holdAuto and heldCelsius <= M.SNOW_ABOVE_CELSIUS
    if snowy and not coldManualHold then
        local celsius = math.min(w:GetBaseTemperature(), M.SNOW_CELSIUS)
        M.setTemperature(celsius, true, endsAt)
        extra = string.format(" Holding %.0f F until it ends so it falls as snow.", celsius * 9 / 5 + 32)
    elseif not snowy and holdAuto then
        M.releaseTemperature()
        extra = " Snow temperature hold released."
    end
    return string.format("%s now, for about %g game hours (%d forecast slot(s)).%s", M.NAMES[weatherType], hours, covered, extra)
end

-- Temperature --------------------------------------------------------------

function M.holdingTemperature() return holdHandle ~= nil end

function M.releaseTemperature()
    if holdHandle ~= nil then
        pcall(CancelDelayedAction, holdHandle)
        holdHandle, heldCelsius, holdUntil, holdAuto = nil, nil, nil, false
        S.hold = nil
        saved.save()
        return "Temperature released; the game's own weather takes over again."
    end
    return "No temperature was being held."
end

-- Sets the base temperature (Celsius). With hold = true it is re-applied every 2 real seconds until released,
-- or, when untilHour is given (an automatic hold for snow), until that game hour.
function M.setTemperature(celsius, hold, untilHour)
    celsius = tonumber(celsius)
    if celsius == nil then error("temperature must be a number (Celsius)") end
    game.require("WeatherSubsystem").CurrentBaseTemperature = celsius
    if hold then
        M.releaseTemperature()
        heldCelsius, holdUntil, holdAuto = celsius, untilHour, untilHour ~= nil
        S.hold = { c = celsius, untilHour = untilHour }
        saved.save()
        holdHandle = LoopInGameThreadWithDelay(2000, function()
            local w = game.get("WeatherSubsystem")
            if w == nil then return end
            if holdUntil ~= nil then
                local ok, h = pcall(now)
                if ok and h >= holdUntil then
                    M.releaseTemperature()
                    print("[SkiPanel] Snow ended; temperature released.\n")
                    return
                end
            end
            w.CurrentBaseTemperature = heldCelsius
        end)
    end
    return string.format("Base temperature set to %.1f C / %.1f F%s.", celsius, celsius * 9 / 5 + 32,
        hold and " and held" or " (it drifts back over time)")
end

M.STEP_F = 5 -- the Temp up / down keys move along a 5 F grid
M.MIN_F, M.MAX_F = -20, 60

-- One step warmer (dir > 0) or colder on the grid, and holds it. Starts from the held temperature when one is
-- held (an automatic snow hold becomes a plain one), else from the current temperature: 23 F goes up to 25 F or
-- down to 20 F, then on in whole steps.
function M.stepTemperature(dir, stepF)
    stepF = tonumber(stepF) or M.STEP_F
    if stepF <= 0 then error("the step must be above 0") end
    local baseC = holdHandle ~= nil and heldCelsius or game.require("WeatherSubsystem"):GetBaseTemperature()
    local f = baseC * 9 / 5 + 32
    local target
    if dir > 0 then
        target = (math.floor(f / stepF + 1e-6) + 1) * stepF
    else
        target = (math.ceil(f / stepF - 1e-6) - 1) * stepF
    end
    target = math.max(M.MIN_F, math.min(M.MAX_F, target))
    return M.setTemperature((target - 32) * 5 / 9, true)
end

-- After a reload: holds the remembered temperature again. Nil when none was held.
function M.resume()
    local hold = S.hold
    if type(hold) ~= "table" or tonumber(hold.c) == nil then return nil end
    M.setTemperature(hold.c, true, tonumber(hold.untilHour))
    return string.format("temperature held at %.0f F%s", hold.c * 9 / 5 + 32, hold.untilHour and " (until the snow ends)" or "")
end

return M
