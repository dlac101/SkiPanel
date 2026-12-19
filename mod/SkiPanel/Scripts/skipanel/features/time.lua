-- Game speed. Verified live on CL9963 (2026-12-19):
--   UTimeSubsystem:SetTimeRate(rate) changes the speed at once (GetAchievedRate follows), but the game drops back
--   to 1x on its own after a while (seen around weather changes). A held speed is re-applied every second until
--   released, and is never forced while the game is paused.
-- Only ever changes speed when the player asks for it.
local game = require("skipanel.game")

local M = {}

local holdHandle = nil
local heldRate = nil

function M.status()
    -- GetTimeRate/GetAchievedRate read 0 at times while the game runs normally, so only report what's certain.
    local t = game.require("TimeSubsystem")
    local state = t:IsTimePaused() and "Game paused" or "Game running"
    if holdHandle then return string.format("%s, SkiPanel holding %gx", state, heldRate) end
    return state .. ", SkiPanel isn't changing the speed"
end

-- Live values for the Stream Deck link. heldRate is set while SkiPanel holds a speed.
function M.state()
    local t = game.require("TimeSubsystem")
    return { paused = t:IsTimePaused(), heldRate = holdHandle ~= nil and heldRate or nil }
end

function M.release()
    if holdHandle == nil then return "SkiPanel isn't holding a speed." end
    pcall(CancelDelayedAction, holdHandle)
    holdHandle, heldRate = nil, nil
    local t = game.get("TimeSubsystem")
    if t ~= nil then t:SetTimeRate(1.0) end
    return "Speed released and set back to 1x; the game's own speed controls work normally."
end

-- Sets the speed. With hold = true SkiPanel keeps re-applying it (except while paused) until released.
function M.setSpeed(rate, hold)
    rate = tonumber(rate)
    if rate == nil or rate <= 0 or rate > 100 then error("speed must be between 0 and 100") end
    if holdHandle ~= nil then pcall(CancelDelayedAction, holdHandle); holdHandle = nil end
    game.require("TimeSubsystem"):SetTimeRate(rate)
    if hold then
        heldRate = rate
        holdHandle = LoopInGameThreadWithDelay(1000, function()
            local t = game.get("TimeSubsystem")
            if t ~= nil and not t:IsTimePaused() and math.abs(t:GetTimeRate() - heldRate) > 0.01 then
                t:SetTimeRate(heldRate)
            end
        end)
    end
    return string.format("Speed set to %gx%s.", rate, hold and " and held (sp speed off to release)" or "")
end

return M
