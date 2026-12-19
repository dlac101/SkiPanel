-- Guests. UGuestSimulationSubsystem.Guests is a reflected TArray<FGuestState> (Happiness, Budget, Needs, ...).
-- Read live on CL9963 (2026-12-19): GetGuestCount, GuestCap, MaxGuests. Writing Happiness/Budget is untested:
-- the guest sim runs on a worker thread and may overwrite values on its next step.
local game = require("skipanel.game")

local M = {}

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
    return { count = g:GetGuestCount(), happiness = lastHappiness }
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
