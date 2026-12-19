-- Guests. UGuestSimulationSubsystem.Guests is a reflected TArray<FGuestState> (Happiness, Budget, Needs, ...).
-- Read live on CL9963 (2026-12-19): GetGuestCount, GuestCap, MaxGuests. Writing Happiness/Budget is untested:
-- the guest sim runs on a worker thread and may overwrite values on its next step.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads: cap = GuestCap before SkiPanel raised it. (The CVars themselves survive a reload.)
local S = saved.get("guests")

function M.status()
    local g = game.require("GuestSimulationSubsystem")
    local total, sum, budget = 0, 0, 0
    g.Guests:ForEach(function(_, e)
        local guest = e:get()
        total = total + 1
        sum = sum + guest.Happiness
        budget = budget + guest.Budget
    end)
    if total == 0 then return "No guests on the mountain." end
    return string.format("%d guests, average happiness %.2f, average budget $%d", total, sum / total, math.floor(budget / total))
end

-- Live values for the Stream Deck link. The average happiness walks every guest, so it is only
-- recomputed every `happinessEvery` seconds.
local lastHappiness, lastHappinessAt = nil, -math.huge
function M.state(happinessEvery)
    local g = game.require("GuestSimulationSubsystem")
    local now = os.time()
    if now - lastHappinessAt >= (happinessEvery or 10) then
        local total, sum = 0, 0
        g.Guests:ForEach(function(_, e)
            total = total + 1
            sum = sum + e:get().Happiness
        end)
        lastHappiness = total > 0 and sum / total or nil
        lastHappinessAt = now
    end
    local okT, target = pcall(game.getCVar, "SkiResortSimulator.Guests.TargetOverride")
    local okP, powder = pcall(game.getCVar, "SkiResortSimulator.Guests.PowderDayStrengthOverride")
    return {
        count = g:GetGuestCount(),
        happiness = lastHappiness,
        target = okT and target >= 0 and math.floor(target) or nil,
        powder = okP and powder >= 0 and powder or nil,
    }
end

-- The game's own console variables for guests (found in the exe; both read -1 = off on CL9963):
--   SkiResortSimulator.Guests.PowderDayStrengthOverride (0-1) forces today's powder-day rush.
--   SkiResortSimulator.Guests.TargetOverride forces the concurrent guest target.
-- Setting them is untested. CVars aren't saved; they reset when the game restarts.
local CVAR_POWDER = "SkiResortSimulator.Guests.PowderDayStrengthOverride"
local CVAR_TARGET = "SkiResortSimulator.Guests.TargetOverride"

-- Powder day: strength 0-1 (default 1, a full rush); "off" hands it back to the game.
function M.powderDay(strength)
    if strength == nil then strength = 1 end
    if strength == "off" then
        game.setCVar(CVAR_POWDER, -1)
        return "Powder day back to the game's own forecast."
    end
    strength = tonumber(strength)
    if strength == nil or strength < 0 or strength > 1 then error("strength must be between 0 and 1 (or off)") end
    local now = game.setCVar(CVAR_POWDER, strength)
    return string.format("Powder day forced at %.0f%% strength (the game reads %g).", strength * 100, now)
end

-- More guests: forces the number of guests the resort aims for at once. Without a number it uses twice
-- the reputation level's base population. Raises GuestCap too when the target is above it (put back on off).
function M.target(count)
    local g = game.require("GuestSimulationSubsystem")
    if count == "off" then
        game.setCVar(CVAR_TARGET, -1)
        if S.cap ~= nil then g.GuestCap = S.cap; S.cap = nil; saved.save() end
        return "Guest numbers back to normal."
    end
    count = count and math.floor(tonumber(count) or -1)
        or 2 * game.require("ReputationSubsystem"):GetBaseGuestPopulation()
    if count < 1 or count > g.MaxGuests then error("count must be between 1 and " .. g.MaxGuests .. " (or off)") end
    local raised = ""
    if count > g.GuestCap then
        if S.cap == nil then S.cap = g.GuestCap; saved.save() end
        g.GuestCap = count
        raised = string.format(" Guest cap raised from %d.", S.cap)
    end
    game.setCVar(CVAR_TARGET, count)
    return string.format("Aiming for %d guests at once (now %d).%s", count, g:GetGuestCount(), raised)
end

-- Gives every guest on the mountain at least `factor` times the budget they arrived with (InitialBudget),
-- so they can spend more today. One-off: guests who arrive later are normal. Untested, like cheerUp.
function M.rich(factor)
    factor = tonumber(factor) or 3
    if factor <= 0 or factor > 100 then error("factor must be between 0 and 100") end
    local g = game.require("GuestSimulationSubsystem")
    local n, added = 0, 0
    g.Guests:ForEach(function(_, e)
        local guest = e:get()
        local target = math.floor(guest.InitialBudget * factor)
        if guest.Budget < target then
            added = added + (target - guest.Budget)
            guest.Budget = target
        end
        n = n + 1
    end)
    if n == 0 then return "No guests on the mountain." end
    return string.format("%d guest(s) now have at least %gx their starting budget (%s added in total).", n, factor,
        game.formatMoney(added))
end

-- Sets every current guest's happiness (and optionally adds budget). Untested; see the note above.
function M.cheerUp(happiness, extraBudget)
    happiness = tonumber(happiness) or 1.0
    extraBudget = math.floor(tonumber(extraBudget) or 0)
    local g = game.require("GuestSimulationSubsystem")
    local n = 0
    g.Guests:ForEach(function(_, e)
        local guest = e:get()
        guest.Happiness = happiness
        if extraBudget > 0 then guest.Budget = guest.Budget + extraBudget end
        n = n + 1
    end)
    return string.format("Set happiness to %g for %d guest(s)%s.", happiness, n,
        extraBudget > 0 and string.format(" and gave each $%d", extraBudget) or "")
end

return M
