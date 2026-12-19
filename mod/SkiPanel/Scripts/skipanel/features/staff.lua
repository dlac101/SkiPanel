-- Staff tuning through UStaffSubsystem.Settings (DA_StaffSettings). Values read live on CL9963 (2026-12-19).
-- Changes apply to the data asset for this game session only: they are not saved and reset when the game
-- restarts. Originals are remembered (also across SkiPanel reloads, in skipanel/saved.lua) so every tweak can
-- be undone. Whether the staff sim picks up a changed
-- value at once (rather than caching it) is not verified yet.
-- The staff roster itself is only reachable through UFunctions returning arrays (GetRoster), which crashed
-- UE4SS 3 in Manor Lords, so per-member edits (refill stamina, promotions, existing wages) are not done here
-- yet; fastRest is the stand-in for a refill.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads (skipanel/saved.lua): originals = field name -> original value,
-- wages / max = role index -> base wage / MaxPerBuilding, rest / perBuilding = the factors in use.
local S = saved.get("staff")
S.originals = S.originals or {}
local originals = S.originals

local function settings()
    local s = game.require("StaffSubsystem").Settings
    if not game.valid(s) then error("staff settings not found") end
    return s
end

local function setField(s, name, value)
    if originals[name] == nil then originals[name] = s[name] end
    s[name] = value
end

-- Staff never tire: no stamina loss from work, events, hurrying or shovelling.
function M.tireless(on)
    local s = settings()
    if on then
        setField(s, "BaseStaminaDecayPerHour", 0.0)
        setField(s, "EventHandlingExtraDecayPerHour", 0.0)
        setField(s, "HurryingExtraDecayPerHour", 0.0)
        setField(s, "ShovelingStaminaMultiplier", 0.0)
        saved.save()
        return "Staff no longer lose stamina (until the game restarts or 'sp staff tireless off')."
    end
    for _, name in ipairs({ "BaseStaminaDecayPerHour", "EventHandlingExtraDecayPerHour",
        "HurryingExtraDecayPerHour", "ShovelingStaminaMultiplier" }) do
        if originals[name] ~= nil then s[name] = originals[name] end
    end
    return "Staff stamina loss is back to normal."
end

-- Snowcats never break down.
function M.noBreakdowns(on)
    local s = settings()
    if on then
        setField(s, "GroomerBreakdownBaseChance", 0.0)
        setField(s, "GroomerBreakdownSnowingBonus", 0.0)
        saved.save()
        return "Snowcats no longer break down."
    end
    for _, name in ipairs({ "GroomerBreakdownBaseChance", "GroomerBreakdownSnowingBonus" }) do
        if originals[name] ~= nil then s[name] = originals[name] end
    end
    return "Snowcat breakdowns are back to normal."
end

-- Staff earn XP `factor` times faster, so promotions come sooner.
function M.fastPromotions(factor)
    factor = tonumber(factor) or 10
    if factor <= 0 then error("factor must be positive") end
    local s = settings()
    if originals.XPPerWorkingHour == nil then originals.XPPerWorkingHour = s.XPPerWorkingHour; saved.save() end
    s.XPPerWorkingHour = originals.XPPerWorkingHour * factor
    return string.format("Staff earn XP %gx as fast (%.1f XP per working hour).", factor, s.XPPerWorkingHour)
end

-- Multiplies every role's base wage (affects new hires; current staff keep their own DailyWage).
function M.wageMultiplier(factor)
    factor = tonumber(factor)
    if factor == nil or factor < 0 then error("factor must be a number >= 0") end
    local s = settings()
    if S.wages == nil then
        S.wages = {}
        s.RoleConfigs:ForEach(function(i, e) S.wages[i] = e:get().BaseWage end)
        saved.save()
    end
    local parts = {}
    s.RoleConfigs:ForEach(function(i, e)
        local role = e:get()
        role.BaseWage = math.floor(S.wages[i] * factor + 0.5)
        parts[#parts + 1] = role.DisplayName:ToString() .. " $" .. role.BaseWage
    end)
    return "Base wages for new hires: " .. table.concat(parts, ", ")
end

-- Staff recover stamina `factor` times faster, on breaks and while idle (read live: 30 and 10 per hour).
-- This stands in for "refill stamina": the roster can only be read through UFunction arrays (see above).
function M.fastRest(factor)
    if factor == nil or factor == "off" then factor = 1 end
    factor = tonumber(factor)
    if factor == nil or factor <= 0 then error("factor must be positive (or off)") end
    local s = settings()
    for _, name in ipairs({ "StaminaRecoveryPerBreakHour", "IdleStaminaRecoveryPerHour" }) do
        if originals[name] == nil then originals[name] = s[name] end
        s[name] = originals[name] * factor
    end
    S.rest = factor ~= 1 and factor or nil
    saved.save()
    return string.format("Staff recover stamina %gx as fast (%.0f per hour on a break, %.0f idle).", factor,
        s.StaminaRecoveryPerBreakHour, s.IdleStaminaRecoveryPerHour)
end

-- Allows `factor` times as many staff per building for every role (read live: 5, 4, 5, 5). Session-only, like
-- every setting here. Untested: whether the game re-checks the limit on load and unassigns the extra staff
-- after a restart.
function M.perBuilding(factor)
    if factor == nil or factor == "off" then factor = 1 end
    factor = tonumber(factor)
    if factor == nil or factor < 1 or factor > 10 then error("factor must be between 1 and 10 (or off)") end
    local s = settings()
    if S.max == nil then
        S.max = {}
        s.RoleConfigs:ForEach(function(i, e) S.max[i] = e:get().MaxPerBuilding end)
    end
    local parts = {}
    s.RoleConfigs:ForEach(function(i, e)
        local role = e:get()
        role.MaxPerBuilding = math.floor(S.max[i] * factor + 0.5)
        parts[#parts + 1] = role.DisplayName:ToString() .. " " .. role.MaxPerBuilding
    end)
    S.perBuilding = factor ~= 1 and factor or nil
    saved.save()
    return "Staff per building: " .. table.concat(parts, ", ")
end

-- Live values for the Stream Deck link: which SkiPanel staff tweaks are on.
function M.state()
    local s = settings()
    local factor = 1
    if originals.XPPerWorkingHour ~= nil and originals.XPPerWorkingHour > 0 then
        factor = s.XPPerWorkingHour / originals.XPPerWorkingHour
    end
    return {
        tireless = s.BaseStaminaDecayPerHour == 0,
        noBreakdowns = s.GroomerBreakdownBaseChance == 0 and s.GroomerBreakdownSnowingBonus == 0,
        xpFactor = factor,
        restFactor = S.rest or 1,
        perBuilding = S.perBuilding or 1,
    }
end

function M.status()
    local s = settings()
    local wages = {}
    s.RoleConfigs:ForEach(function(_, e)
        local role = e:get()
        wages[#wages + 1] = role.DisplayName:ToString() .. " $" .. role.BaseWage
    end)
    return string.format("Stamina loss %.2f/h, breakdown chance %.0f%%, XP %.1f/h. Base wages: %s",
        s.BaseStaminaDecayPerHour, s.GroomerBreakdownBaseChance * 100, s.XPPerWorkingHour, table.concat(wages, ", "))
end

return M
