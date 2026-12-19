-- Reputation XP and levels. Verified live on CL9963 (2026-12-19):
--   RequestAddXP(amount, source) adds XP at once; crossing a level threshold is applied a moment later.
--   GetXPForNextLevel() is the absolute XP threshold of the next level, not the XP still needed.
local game = require("skipanel.game")

local M = {}

local SOURCE_OTHER = 4 -- EReputationSource.Other

local function levelName(rep)
    local ok, name = pcall(function() return rep:GetLevelDisplayName():ToString() end)
    return ok and name or tostring(rep:GetCurrentLevel())
end

function M.status()
    local rep = game.require("ReputationSubsystem")
    if rep:IsAtMaxReachableLevel() then
        return string.format("Level %d (%s), %d XP, at the highest level", rep:GetCurrentLevel(), levelName(rep), rep:GetCurrentXP())
    end
    return string.format("Level %d (%s), %d / %d XP", rep:GetCurrentLevel(), levelName(rep),
        rep:GetCurrentXP(), rep:GetXPForNextLevel())
end

-- Live values for the Stream Deck link.
function M.state()
    local rep = game.require("ReputationSubsystem")
    return {
        level = rep:GetCurrentLevel(),
        name = levelName(rep),
        xp = rep:GetCurrentXP(),
        next = rep:GetXPForNextLevel(),
        max = rep:IsAtMaxReachableLevel(),
    }
end

function M.addXP(amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then error("amount must be a positive number") end
    game.require("ReputationSubsystem"):RequestAddXP(amount, SOURCE_OTHER)
    return "Added " .. amount .. " XP. " .. M.status()
end

-- Adds the XP still needed for the next level, minus `short` (1 = stop one XP before it).
local function toNextLevel(short, onDone)
    local rep = game.require("ReputationSubsystem")
    if rep:IsAtMaxReachableLevel() then return "Already at the highest level." end
    local need = rep:GetXPForNextLevel() - rep:GetCurrentXP() - short
    if need <= 0 then return "Already within " .. short .. " XP of the next level." end
    rep:RequestAddXP(need, SOURCE_OTHER)
    if onDone then
        ExecuteInGameThreadWithDelay(2000, function()
            local ok, msg = pcall(M.status)
            onDone(ok and msg or ("XP check failed: " .. tostring(msg)))
        end)
    end
    return "Added " .. need .. " XP."
end

function M.levelUp(onDone) return toNextLevel(0, onDone) end

-- Leaves the resort one XP short of the next level, so it levels up through normal play.
function M.almostLevel(onDone) return toNextLevel(1, onDone) end

return M
