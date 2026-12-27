-- Guests. UGuestSimulationSubsystem.Guests is a reflected TArray<FGuestState> (Happiness, Budget, Needs, ...).
-- Read live on CL9963 (2026-12-19): GetGuestCount, GuestCap, MaxGuests. Writing Happiness/Budget is untested:
-- the guest sim runs on a worker thread and may overwrite values on its next step.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads: demand = the season's guest demand per month before SkiPanel scaled it,
-- factor = the scale now on. (The biome asset keeps the scaled values through a reload.) cap = GuestCap
-- before an older SkiPanel raised it, put back on "more off".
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
    return {
        count = g:GetGuestCount(),
        happiness = lastHappiness,
        more = S.factor,
    }
end

-- The game's own console variables for guests, SkiResortSimulator.Guests.PowderDayStrengthOverride (0-1,
-- today's powder-day rush) and .TargetOverride (concurrent guest target), are locked in the release build:
-- checked live 2026-12-19, ExecuteConsoleCommand changes engine CVars (t.MaxFPS) but these stay at -1. So
-- SkiPanel can't force a powder day; powderDay says so instead of pretending.
local CVAR_POWDER = "SkiResortSimulator.Guests.PowderDayStrengthOverride"

function M.powderDay(strength)
    if strength == "off" then return "Powder day is the game's own forecast (SkiPanel can't change it)." end
    strength = tonumber(strength or 1)
    if strength == nil or strength < 0 or strength > 1 then error("strength must be between 0 and 1 (or off)") end
    local now = game.setCVar(CVAR_POWDER, strength)
    if math.abs(now - strength) > 0.001 then
        error("the game ignores its powder day setting in this build (it still reads " .. now .. "), so SkiPanel can't force a powder day")
    end
    return string.format("Powder day forced at %.0f%% strength.", strength * 100)
end

-- More guests: scales the season's guest demand, the per-month GuestDemandMultiplier in the map's biome
-- asset (Tahoe: 0.1 in summer up to 1.0 at peak), which the game multiplies into each day's guest target.
-- Every month is scaled, so it keeps working when the month changes. Session-only (the asset isn't saved);
-- "off" puts the original values back. The target still has the game's other limits (lift capacity, guest cap).
local function climate()
    local biome = game.require("TimeSubsystem").CachedBiomeSettings
    if biome == nil or not biome:IsValid() then error("the map's biome settings aren't loaded") end
    return biome.MonthlyClimate
end

-- Two features write the same multipliers: More guests (S.factor, every month) and the snow report
-- (S.override[i], the demand its conditions give for month i, replacing the game's value for that month).
-- apply() writes (override or the game's own) x factor; with neither on, the game's own values go back and
-- are forgotten. S.demand holds the game's own values while anything is on.
local function apply()
    local active = S.factor ~= nil or (S.override ~= nil and next(S.override) ~= nil)
    if not active then
        if S.demand ~= nil then
            climate():ForEach(function(i, e)
                if S.demand[i] ~= nil then e:get().GuestDemandMultiplier = S.demand[i] end
            end)
        end
        S.demand, S.override = nil, nil
        return
    end
    if S.demand == nil then
        local demand = {}
        climate():ForEach(function(i, e) demand[i] = e:get().GuestDemandMultiplier end)
        S.demand = demand
    end
    local factor = S.factor or 1
    local override = S.override or {}
    climate():ForEach(function(i, e)
        local base = override[i] or S.demand[i]
        if base ~= nil then e:get().GuestDemandMultiplier = base * factor end
    end)
end

-- The game's own demand for month index i (1 = July, as MonthlyClimate is walked).
function M.gameDemand(i)
    if S.demand ~= nil and S.demand[i] ~= nil then return S.demand[i] end
    local v = nil
    climate():ForEach(function(j, e) if j == i then v = e:get().GuestDemandMultiplier end end)
    return v
end

-- Sets (or with nil clears) the demand the snow report gives month index i.
function M.setDemandOverride(i, value)
    S.override = S.override or {}
    S.override[i] = value
    apply()
    saved.save()
end

function M.more(factor)
    if factor == "off" then
        local cap = ""
        if S.cap ~= nil then
            game.require("GuestSimulationSubsystem").GuestCap = S.cap
            cap = string.format(" Guest cap back to %d.", S.cap)
            S.cap = nil
        end
        S.factor = nil
        apply()
        saved.save()
        if S.override ~= nil then return "More guests off; the snow report still sets this month's demand." .. cap end
        return "Guest demand back to the game's own season." .. cap
    end
    factor = tonumber(factor or 2)
    if factor == nil or factor <= 0 or factor > 10 then error("factor must be above 0 and at most 10 (or off)") end
    S.factor = factor
    apply()
    saved.save()
    return string.format("Guest demand x%g. The game sets each day's guest target from it, so arrivals grow from "
        .. "the next arrival wave on.", factor)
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
