-- Snowblowers along a trail (sp blowers). Read live on CL9963 (2026-12-19):
--   ASnowblowerActor (BP_Snowblower_C) sprays a cone: ConeLength 9000 cm, ConeHalfAngleDeg 50, pointing along
--   the actor's yaw (checked by the player on a test blower by Home Free). SnowDepthPerGameHour 1.6,
--   OperatingCostPerMinute 10 while blowing; TargetDepthCm / StartBelowTempC / bAutomationEnabled are the
--   panel's settings (SetTargetDepthCm, SetStartBelowTempC, SetAutomationEnabled).
--   Spawned like the Tower Light (BeginDeferredActorSpawnFromClass + FinishSpawningActor + FinalizePlacement):
--   valid, not a preview, automation on, free. Snow depth itself is simulated on the GPU and can't be read, so
--   "covered" means inside some blower's cone.
-- The player's blowers stand mostly 7-14 m off the trail edge; SkiPanel places them GAP_CM out, aimed into the
-- trail (square or leaning along it), and fells the trees between each blower and the trail, inside its cone.
local game = require("skipanel.game")
local lights = require("skipanel.features.lights")

local M = {}

M.CLASS = "/Game/Blueprints/Buildings/BP_Snowblower.BP_Snowblower_C"
M.GAP_CM = 1000           -- from the trail edge; the test blower at 10 m was right
M.CONE_CM = 9000          -- used when no blower stands to read it from
M.HALF_ANGLE_DEG = 50
M.PLAN_REACH = 0.9        -- plan with this share of the cone: snow likely thins toward its end
M.PLAN_ANGLE = 0.9        -- and of its half-angle
M.AIMS = { 0, -20, 20, -40, 40 } -- degrees off square to the trail, all tried
M.ENOUGH = 0.9            -- a trail at least this much inside cones counts as covered
M.GROUND_OFFSET_CM = 9
M.CLEAR_PAST_EDGE_CM = 300
M.CLEAR_TREE_HALF_CM = 150

-- Placed snowblowers: { { x, y, fx, fy, len, cos, actor }, ... }.
function M.sources()
    local list = {}
    for _, b in ipairs(FindAllOf("SnowblowerActor") or {}) do
        if b:IsValid() and not b:GetFullName():find("Default__", 1, true) and not b.bIsPreview then
            local p, r = b:K2_GetActorLocation(), b:K2_GetActorRotation()
            list[#list + 1] = {
                x = p.X, y = p.Y, fx = math.cos(math.rad(r.Yaw)), fy = math.sin(math.rad(r.Yaw)),
                len = b.ConeLength * M.PLAN_REACH, cos = math.cos(math.rad(b.ConeHalfAngleDeg * M.PLAN_ANGLE)),
                actor = b,
            }
        end
    end
    return list
end

local function inCone(s, len, cosLimit, x, y)
    local dx, dy = x - s.x, y - s.y
    local d2 = dx * dx + dy * dy
    if d2 > len * len then return false end
    if d2 < 1 then return true end
    return (dx * s.fx + dy * s.fy) / math.sqrt(d2) >= cosLimit
end

local function covered(sources, x, y)
    for _, s in ipairs(sources) do
        if inCone(s, s.len, s.cos, x, y) then return true end
    end
    return false
end

-- The planner's shape for a blower with a cone of `len` cm and `halfDeg` degrees.
function M.shape(len, halfDeg)
    len = (len or M.CONE_CM) * M.PLAN_REACH
    local cosLimit = math.cos(math.rad((halfDeg or M.HALF_ANGLE_DEG) * M.PLAN_ANGLE))
    return {
        gap = function() return M.GAP_CM end,
        aims = M.AIMS,
        reach = len,
        covers = function(site, x, y) return inCone(site, len, cosLimit, x, y) end,
        covered = covered,
    }
end

-- Share (0-1) of a trail inside some blower's cone: centre and both edges, every 5 m.
function M.coverage(curves, sources)
    local n, ok = 0, 0
    for _, c in ipairs(curves) do
        local steps = math.max(2, math.ceil(c.len / 500))
        for i = 0, steps do
            local x, y = lights.point(c, i / steps)
            local tx, ty = lights.tangent(c, i / steps)
            local half = c.w / 2
            for _, side in ipairs({ 0, -1, 1 }) do
                n = n + 1
                if covered(sources, x - ty * half * side, y + tx * half * side) then ok = ok + 1 end
            end
        end
    end
    return n > 0 and ok / n or 0
end

-- Trees (any obstacle, as for the lights) between a blower at (x, y) and the trail: inside its cone (yaw), and
-- no further toward the trail (along `square`, the facing square to it) than `reach`.
function M.treesInCone(om, x, y, z, yawDeg, squareDeg, reach, len, halfDeg)
    local fx, fy = math.cos(math.rad(yawDeg)), math.sin(math.rad(yawDeg))
    local sx, sy = math.cos(math.rad(squareDeg)), math.sin(math.rad(squareDeg))
    local cosLimit = math.cos(math.rad(halfDeg or M.HALF_ANGLE_DEG))
    local list = {}
    local site = { x = x, y = y, fx = fx, fy = fy }
    for _, item in ipairs(om:GetObstaclesInRadius({ X = x, Y = y, Z = z }, len or M.CONE_CM) or {}) do
        local o = item.get and item:get() or item
        local ox, oy = o.Location.X, o.Location.Y
        local toward = (ox - x) * sx + (oy - y) * sy
        if toward <= reach and inCone(site, len or M.CONE_CM, cosLimit, ox, oy) then
            list[#list + 1] = { ox, oy, o.Location.Z }
        end
    end
    return list
end

function M.clearInCone(om, x, y, z, yawDeg, squareDeg, reach, len, halfDeg)
    local trees = M.treesInCone(om, x, y, z, yawDeg, squareDeg, reach, len, halfDeg)
    if #trees == 0 then return 0 end
    for _, t in ipairs(trees) do
        om:ClearObstaclesInBox({ X = t[1], Y = t[2], Z = t[3] }, { X = M.CLEAR_TREE_HALF_CM, Y = M.CLEAR_TREE_HALF_CM }, true, true)
    end
    return #trees - #M.treesInCone(om, x, y, z, yawDeg, squareDeg, reach, len, halfDeg)
end

-- The cone of the blowers in this resort (all the same so far), or the defaults.
local function coneOf(sources)
    for _, s in ipairs(sources) do
        return s.actor.ConeLength, s.actor.ConeHalfAngleDeg
    end
    return M.CONE_CM, M.HALF_ANGLE_DEG
end

local function planFor(query)
    local trail = lights.findTrail(query)
    local curves = lights.curves(trail.info)
    local sources = M.sources()
    local len, half = coneOf(sources)
    local ok, groundAt, reasons = lights.siteChecker()
    local plan = lights.plan(curves, sources, ok, nil, M.shape(len, half))
    plan.trail, plan.groundAt, plan.reasons, plan.sources, plan.len, plan.half = trail, groundAt, reasons, sources, len, half
    return plan
end

local function describe(plan)
    local r = plan.reasons
    local why = {}
    for _, k in ipairs({ "slope", "trail", "building", "lift", "ground" }) do
        if r[k] > 0 then why[#why + 1] = k .. " " .. r[k] end
    end
    return string.format("%s: %.0f%% covered now, %d snowblower(s) would make it %.0f%%%s.", plan.trail.name,
        plan.before * 100, #plan.sites, plan.after * 100,
        plan.skipped > 0 and string.format(" (%d spot(s) unreachable; sites refused: %s)", plan.skipped,
            #why > 0 and table.concat(why, ", ") or "none") or "")
end

function M.planStatus(query)
    if query == nil or query == "" then error("which trail? e.g. sp blowers plan home free") end
    return describe(planFor(query))
end

local cache, cacheAt = nil, -math.huge -- M.state's

-- The settings of the blower nearest the trail that already covers part of it, to copy to new ones.
local function settingsFrom(plan)
    local curves = lights.curves(plan.trail.info)
    for _, s in ipairs(plan.sources) do
        if M.coverage(curves, { s }) > 0 then
            local b = s.actor
            return { depth = b.TargetDepthCm, temp = b.StartBelowTempC, auto = b.bAutomationEnabled }
        end
    end
    return nil
end

-- sp blowers place <trail>: places the planned snowblowers, free, aimed into the trail, with the trail's
-- existing blowers' settings, and fells the trees between each and the trail inside its cone.
function M.place(query)
    if query == nil or query == "" then error("which trail? e.g. sp blowers place home free") end
    local plan = planFor(query)
    if #plan.sites == 0 then return "Nothing to place: " .. describe(plan) end
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local cls = StaticFindObject(M.CLASS)
    local pc = FindFirstOf("PlayerController")
    if cls == nil or not cls:IsValid() then error("snowblower class not found") end
    local copy = settingsFrom(plan)
    local om = game.get("ObstacleDataManager")
    local placed, failed, felled = 0, 0, 0
    for _, s in ipairs(plan.sites) do
        local z = plan.groundAt(s.x, s.y)
        local ok = pcall(function()
            local half = math.rad(s.yaw) / 2
            local xf = { Rotation = { X = 0, Y = 0, Z = math.sin(half), W = math.cos(half) },
                Translation = { X = s.x, Y = s.y, Z = z + M.GROUND_OFFSET_CM }, Scale3D = { X = 1, Y = 1, Z = 1 } }
            local actor = gs:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 1)
            gs:FinishSpawningActor(actor, xf, 1)
            actor:FinalizePlacement()
            if not actor:IsValid() or actor.bIsPreview then error("not finalized") end
            if copy ~= nil then
                pcall(function()
                    actor:SetTargetDepthCm(copy.depth)
                    actor:SetStartBelowTempC(copy.temp)
                    actor:SetAutomationEnabled(copy.auto)
                end)
            end
        end)
        if ok then
            placed = placed + 1
            if om ~= nil then
                local square = s.yaw - (s.aim or 0)
                local okClear, n = pcall(M.clearInCone, om, s.x, s.y, z, s.yaw, square,
                    (s.gap or M.GAP_CM) + M.CLEAR_PAST_EDGE_CM, plan.len, plan.half)
                if okClear then felled = felled + n end
            end
        else
            failed = failed + 1
        end
    end
    cache = nil
    local after = M.coverage(lights.curves(plan.trail.info), M.sources())
    return string.format("Placed %d free snowblower(s) along %s%s%s and cleared %d tree(s) in front of them. Covered now %.0f%%.",
        placed, plan.trail.name, failed > 0 and string.format(" (%d failed)", failed) or "",
        copy ~= nil and string.format(" (settings copied: %.0f cm below %.1f C)", copy.depth, copy.temp) or "",
        felled, after * 100)
end

-- Coverage of the selected trail for the Stream Deck, cached briefly: FindAllOf walks every object.
function M.state()
    local name = lights.selectedTrailName()
    if name == nil then return {} end
    if cache ~= nil and cache.selected == name and os.time() - cacheAt < 10 then return cache end
    local ok, trail = pcall(lights.findTrail, name)
    if not ok then
        local same = tostring(trail):match("^(%d+) trails are called")
        return { selected = name, same = same and tonumber(same) or nil }
    end
    cache = { selected = name, covered = math.floor(M.coverage(lights.curves(trail.info), M.sources()) * 100 + 0.5) }
    cacheAt = os.time()
    return cache
end

function M.status(query)
    local sources = M.sources()
    if query ~= nil and query ~= "" then
        local trail = lights.findTrail(query)
        return string.format("%s: %.0f%% inside snowblower cones (%d snowblowers in the resort).", trail.name,
            M.coverage(lights.curves(trail.info), sources) * 100, #sources)
    end
    return string.format("%d snowblower(s). sp blowers plan|place <trail or selected>", #sources)
end

return M
