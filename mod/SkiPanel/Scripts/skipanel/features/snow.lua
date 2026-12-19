-- Snowmaking. Snow depth itself lives in the snow sim's GPU textures (no Lua access), so more snow comes from
-- the weather (sp weather snow) or from the resort's snowblowers. Read live on CL9963 (2026-12-19):
--   ASnowblowerActor, one per placed snowblower: OperatingCostPerMinute 10, SnowDepthPerGameHour 1.6 (cm),
--   BlowDurationGameHours 1, TargetDepthCm 30.5, StartBelowTempC -2.2, bAutomationEnabled, SetBlowing(bool),
--   IsBlowing(), GetCurrentEfficiency01() (0 when it's too warm).
-- Cost and snow rate are not in FSnowblowerSaveData, so "free" and "boost" last for this game session only.
-- The originals and the settings are remembered across SkiPanel reloads (skipanel/saved.lua); resume() starts
-- the keeper again after a reload.
-- While either is on, snowblowers placed later get it too (checked every 5 seconds).
-- Untested: whether SetBlowing(true) makes snow when it's too warm, and whether the sim reads cost and rate
-- every tick (rather than caching them when a snowblower starts).
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

-- Remembered across reloads: original = full name -> { cost = n, rate = n }, free, boost.
local S = saved.get("snow")
S.original = S.original or {}
local original = S.original
local free, boost = S.free == true, tonumber(S.boost) or 1
local keeper = nil -- loop that applies free/boost to new snowblowers

local function blowers()
    local list = {}
    for _, b in ipairs(FindAllOf("SnowblowerActor") or {}) do
        if game.valid(b) then list[#list + 1] = b end
    end
    return list
end

local function remember(b)
    local key = b:GetFullName()
    local o = original[key]
    if o == nil then
        o = { cost = b.OperatingCostPerMinute, rate = b.SnowDepthPerGameHour }
        original[key] = o
        saved.save()
    end
    return o
end

-- Applies the current free/boost settings to one snowblower.
local function apply(b)
    local o = remember(b)
    local cost = free and 0 or o.cost
    local rate = o.rate * boost
    if b.OperatingCostPerMinute ~= cost then b.OperatingCostPerMinute = cost end
    if b.SnowDepthPerGameHour ~= rate then b.SnowDepthPerGameHour = rate end
end

local function applyAll()
    S.free, S.boost = free or nil, boost ~= 1 and boost or nil
    saved.save()
    local list = blowers()
    for _, b in ipairs(list) do apply(b) end
    if (free or boost ~= 1) and keeper == nil then
        keeper = LoopInGameThreadWithDelay(5000, function()
            pcall(function() for _, b in ipairs(blowers()) do apply(b) end end)
        end)
    elseif not free and boost == 1 and keeper ~= nil then
        pcall(CancelDelayedAction, keeper)
        keeper = nil
    end
    return #list
end

function M.status()
    local list = blowers()
    local blowing = 0
    for _, b in ipairs(list) do if b:IsBlowing() then blowing = blowing + 1 end end
    local extras = {}
    if free then extras[#extras + 1] = "free" end
    if boost ~= 1 then extras[#extras + 1] = string.format("%gx snow", boost) end
    return string.format("%d snowblower(s), %d making snow%s", #list, blowing,
        #extras > 0 and (" (" .. table.concat(extras, ", ") .. ")") or "")
end

-- Live values for the Stream Deck link. FindAllOf walks every object, so the counts are refreshed every
-- 5 seconds at most.
local cached, cachedAt = nil, -math.huge
function M.state()
    local now = os.time()
    if cached == nil or now - cachedAt >= 5 then
        local list = blowers()
        local blowing = 0
        for _, b in ipairs(list) do if b:IsBlowing() then blowing = blowing + 1 end end
        cached, cachedAt = { count = #list, blowing = blowing }, now
    end
    return { count = cached.count, blowing = cached.blowing, free = free, boost = boost }
end

-- Starts (or stops) every snowblower now. They still need cold weather to make much snow.
function M.setBlowing(on)
    local list = blowers()
    if #list == 0 then return "No snowblowers in this resort." end
    for _, b in ipairs(list) do b:SetBlowing(on) end
    cachedAt = -math.huge
    if not on then return string.format("Stopped %d snowblower(s).", #list) end
    local cold = 0
    for _, b in ipairs(list) do if b:GetCurrentEfficiency01() > 0 then cold = cold + 1 end end
    return string.format("Started %d snowblower(s)%s.", #list,
        cold < #list and string.format("; %d can't make snow at this temperature (try sp temp 10F hold)", #list - cold) or "")
end

-- After a reload: applies remembered free/boost settings again and restarts the keeper. Nil when none.
function M.resume()
    if not free and boost == 1 then return nil end
    local n = applyAll()
    local parts = {}
    if free then parts[#parts + 1] = "free" end
    if boost ~= 1 then parts[#parts + 1] = string.format("%gx", boost) end
    return string.format("snowmaking %s (%d snowblower(s))", table.concat(parts, ", "), n)
end

-- Snowmaking costs nothing.
function M.setFree(on)
    free = on
    local n = applyAll()
    return string.format("Snowmaking is %s (%d snowblower(s)).", on and "free" or "back to its normal cost", n)
end

-- Snowblowers make `factor` times as much snow per hour (1 or "off" = normal).
function M.setBoost(factor)
    if factor == nil or factor == "off" then factor = 1 end
    factor = tonumber(factor)
    if factor == nil or factor <= 0 or factor > 100 then error("factor must be between 0 and 100") end
    boost = factor
    local n = applyAll()
    return string.format("Snowblowers make %gx the normal snow (%d snowblower(s)).", factor, n)
end

return M
