-- Trail lighting: how much of each trail lies inside a light zone. Read live on CL9963 (2026-12-19):
--   UPlaceableRegistrySubsystem.AoESources lists every area effect in the resort (UAoEEffectComponent:
--   EffectKind, EffectRadius in cm, bEffectActive). EffectKind 3 = Light. Radii: Tower Light (BP_TowerLight_C,
--   $820) 5000 cm, lamp post 3000, rope/barrier light anchors (ABarrierLightAnchorActor) 1000.
--   FTrailInfo.Curve and AdditionalCurves are quadratic Beziers (StartPoint, ControlPoint, Endpoint) with
--   CorridorWidth (EndCorridorWidth reads 0 = same width).
--   FTrailInfo.bNightSkiing stayed false on trails that are fully lit, so the game doesn't set it from lights.
-- Coverage samples each trail every ~10 m across five lines (centre, both edges, halfway to each), in 2D.
--
-- EffectRadius is NOT how far a light really lights (measured 2026-12-19, at night, from the game's own per-guest
-- flag FGuestHotState.bLitByFixture in GuestSimulationSubsystem.GuestsHot, 1470 samples near Tower Lights):
-- a Tower Light lights about 37 m from its base (all lit to 30 m, ~75% at 30-35, ~40% at 35-40, ~none past 40),
-- and only in front of it (half-angle 75-90 deg fit equally; nothing behind). That fan agreed with the game for
-- 89% of guests; the 50 m circle for 50%, calling every guest lit. Guests complained Home Free was too dark
-- while this file said 94% lit; with the fan it is 65%. Lamp posts and barrier lights weren't measured: they
-- are taken as round, at the same share (LIT_RANGE_RATIO) of their EffectRadius.
local game = require("skipanel.game")

local M = {}

M.KIND_LIGHT = 3
M.TOWER_NAME = "BP_TowerLight_C"
M.TOWER_LIT_CM = 3700   -- a Tower Light's real reach (its EffectRadius is 5000)
M.TOWER_HALF_DEG = 80   -- ... in a fan this many degrees either side of its facing
M.LIT_RANGE_RATIO = M.TOWER_LIT_CM / 5000 -- other lights: this share of EffectRadius, all round
M.LIT_ENOUGH = 0.8 -- a trail at least this lit counts as lit (daylight hours leave it alone). Was 0.9; lowered
-- 2026-12-19 for Shorty's Escape, 82% lit with its dark spots on ground too steep for any Tower Light.

-- Where a placed light stands: this far outside the trail edge, scaled by the trail's width. Set by eye with the
-- user on Frosty Lane (25 m wide): 2 m and 5 m looked too close, 7 m (0.28 x width) looked right. Never under
-- MIN_EDGE_GAP_CM, so the Tower Light's 5 m footprint (BuildingRadius 500) stays off narrow trails. Never over
-- MAX_EDGE_GAP_CM: on 69 m Home Free 0.28 x width put the lights 19.4 m back, too far for the user (2026-12-19).
M.EDGE_GAP_RATIO = 0.28
M.MIN_EDGE_GAP_CM = 300
M.MAX_EDGE_GAP_CM = 1000

-- Gap in cm between the trail edge and a light's centre, for a corridor `widthCm` wide.
function M.edgeGap(widthCm)
    return math.min(M.MAX_EDGE_GAP_CM, math.max(M.MIN_EDGE_GAP_CM, M.EDGE_GAP_RATIO * widthCm))
end
local STEP_CM = 1000

-- Lights in the resort: { { x, y, r, fx, fy, cos, zone }, ... }: lit within r cm of (x, y), where the direction
-- from the light is within acos(cos) of its facing (fx, fy) (cos nil = all round); zone = the game's EffectRadius.
--
-- Found with FindAllOf, not by walking PlaceableRegistrySubsystem.AoESources: two game crashes on CL10036
-- (2026-12-20, same signature) were an access violation inside UE4SS's TArray ForEach while pushing an element of
-- that array (UE4SS.pdb: push_objectproperty -> RemoteUnrealParam::construct -> FFieldClassVariant::GetFName),
-- reached through this function from the daylight check and the Stream Deck state. FindAllOf returned the same 700
-- components (331 lights) as the array, so coverage is unchanged.
local function components()
    local list = {}
    for _, c in ipairs(FindAllOf("AoEEffectComponent") or {}) do
        if c:IsValid() and not c:GetFullName():find("Default__", 1, true) then list[#list + 1] = c end
    end
    return list
end
M.components = components

function M.sources()
    game.require("PlaceableRegistrySubsystem") -- a resort is loaded
    local list = {}
    for _, c in ipairs(components()) do
        if c.EffectKind == M.KIND_LIGHT then
            local owner = c:GetOwner()
            if owner ~= nil and owner:IsValid() then
                local p = owner:K2_GetActorLocation()
                local s = { x = p.X, y = p.Y, r = c.EffectRadius * M.LIT_RANGE_RATIO, zone = c.EffectRadius }
                if owner:GetClass():GetFName():ToString() == M.TOWER_NAME then
                    local yaw = math.rad(owner:K2_GetActorRotation().Yaw)
                    s.r, s.fx, s.fy, s.cos = M.TOWER_LIT_CM, math.cos(yaw), math.sin(yaw), math.cos(math.rad(M.TOWER_HALF_DEG))
                end
                list[#list + 1] = s
            end
        end
    end
    return list
end

local function point(c, t)
    local a, b, d = c.a, c.b, c.d
    local u = 1 - t
    return u * u * a[1] + 2 * u * t * b[1] + t * t * d[1], u * u * a[2] + 2 * u * t * b[2] + t * t * d[2]
end

local function tangent(c, t)
    local a, b, d = c.a, c.b, c.d
    local x = 2 * (1 - t) * (b[1] - a[1]) + 2 * t * (d[1] - b[1])
    local y = 2 * (1 - t) * (b[2] - a[2]) + 2 * t * (d[2] - b[2])
    local len = math.sqrt(x * x + y * y)
    if len < 1e-6 then return 1, 0 end
    return x / len, y / len
end

local function curveLength(c)
    local len, px, py = 0, point(c, 0)
    for i = 1, 8 do
        local x, y = point(c, i / 8)
        len = len + math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
        px, py = x, y
    end
    return len
end

-- Plain copies of a trail's curves: { { a = {x, y}, b = {x, y}, d = {x, y}, w = width cm, len = cm }, ... }.
function M.curves(info)
    local raw = { info.Curve }
    info.AdditionalCurves:ForEach(function(_, e) raw[#raw + 1] = e:get() end)
    local list = {}
    for _, c in ipairs(raw) do
        local w = c.CorridorWidth
        if c.EndCorridorWidth ~= nil and c.EndCorridorWidth > 0 then w = (w + c.EndCorridorWidth) / 2 end
        local curve = {
            a = { c.StartPoint.X, c.StartPoint.Y }, b = { c.ControlPoint.X, c.ControlPoint.Y },
            d = { c.Endpoint.X, c.Endpoint.Y }, w = w,
        }
        curve.len = curveLength(curve)
        list[#list + 1] = curve
    end
    return list
end

local function inFan(s, r, cos, x, y)
    local dx, dy = x - s.x, y - s.y
    local d2 = dx * dx + dy * dy
    if d2 > r * r then return false end
    if cos == nil or d2 < 1 then return true end
    return (dx * s.fx + dy * s.fy) / math.sqrt(d2) >= cos
end

local function lit(sources, x, y)
    for _, s in ipairs(sources) do
        if inFan(s, s.r, s.cos, x, y) then return true end
    end
    return false
end

-- The old measure: inside a light's EffectRadius, all round. Only Daylight trails still uses it (see trails.lua).
local function inZone(sources, x, y)
    for _, s in ipairs(sources) do
        local dx, dy, r = x - s.x, y - s.y, s.zone or s.r
        if dx * dx + dy * dy <= r * r then return true end
    end
    return false
end

-- Fraction (0-1) of a trail's samples lit (`test` defaults to really lit).
function M.coverage(curves, sources, test)
    test = test or lit
    local n, ok = 0, 0
    for _, c in ipairs(curves) do
        local steps = math.max(2, math.ceil(c.len / STEP_CM))
        for i = 0, steps do
            local t = i / steps
            local x, y = point(c, t)
            local tx, ty = tangent(c, t)
            local half = c.w / 2
            for _, side in ipairs({ 0, -1, -0.5, 0.5, 1 }) do
                n = n + 1
                if test(sources, x - ty * half * side, y + tx * half * side) then ok = ok + 1 end
            end
        end
    end
    return n > 0 and ok / n or 0
end

-- Coverage of every trail: { [trail id] = { name, coverage, zone, nightSkiing } } (zone = the old measure). Cached until the number of light
-- zones or trails changes, or for 60 seconds at most.
local cache, cacheKey, cacheAt = nil, nil, -math.huge
function M.trailCoverage()
    local tm = game.require("TrailMapSubsystem")
    local sources = M.sources()
    local trails, count = {}, 0
    tm.RegisteredTrails:ForEach(function(k, v)
        count = count + 1
        trails[#trails + 1] = { id = k:get(), info = v:get() }
    end)
    local key = #sources .. "/" .. count .. "/" .. tm:GetFullName()
    if cache ~= nil and key == cacheKey and os.time() - cacheAt < 60 then return cache end
    local result = {}
    for _, t in ipairs(trails) do
        result[t.id] = {
            name = t.info.DisplayName:ToString(),
            coverage = M.coverage(M.curves(t.info), sources),
            zone = M.coverage(M.curves(t.info), sources, inZone),
            nightSkiing = t.info.bNightSkiing,
        }
    end
    cache, cacheKey, cacheAt = result, key, os.time()
    return result
end

-- True when the trail counts as lit: night skiing set, or at least LIT_ENOUGH of it in light.
function M.isLit(id)
    local t = M.trailCoverage()[id]
    return t ~= nil and (t.nightSkiing or t.coverage >= M.LIT_ENOUGH)
end

-- Placement planning ----------------------------------------------------------------------------------------
-- Pure: no game calls, so it can be tested offline. Samples the trail every PLAN_STEP_CM across five lines
-- (centre, both edges, and halfway to each edge); candidate sites stand edgeGap(width) outside either edge,
-- square to the trail, one per PLAN_STEP_CM. Greedy: take the first sample not yet lit, try every candidate that
-- would light it, best first, and keep the first that `siteOk` accepts. Best = pushes the first unlit sample
-- furthest along the trail (then lights the most new samples): picking by new samples alone left slivers at
-- the far edge that each cost another light (21 per km instead of 14). A sample no acceptable site can light is
-- skipped and counted.
M.TOWER_RADIUS_CM = 5000 -- EffectRadius; planning uses TOWER_LIT_CM
M.PLAN_REACH = 0.95 -- plan to this share of a Tower Light's reach and fan, so planned spots aren't at the edge
M.PLAN_ANGLE = 0.9
M.PLAN_STEP_CM = 500
M.MAX_PLACE = 60
M.NEAR_GAP = 0.9 -- a site may come no closer than this share of the planned gap to any part of the trail
-- When no site at the planned gap can be used for a dark spot (steep ground, buildings), these further distances
-- out are tried before giving up on it. Shorty's Escape was left 82% lit with 44 spots refused for slope at the
-- planned gap (2026-12-19), short of LIT_ENOUGH, so its hours weren't extended.
M.FALLBACK_EXTRA_CM = { 500, 1000, 1500 }

-- What a placed thing covers. A Tower Light (towerShape): its fan, standing edgeGap(width) out, facing the trail.
-- circleShape: a round light of `radius` (tests).
-- A shape has: gap(widthCm) -> cm outside the edge; aims = degrees added to the square-to-trail facing (each
-- is tried); reach = the farthest it covers (cm); covers(site, x, y) for a site { x, y, fx, fy } (fx, fy = unit
-- facing); covered(sources, x, y) for what already stands.
function M.circleShape(radius)
    local r2 = radius * radius
    return {
        gap = M.edgeGap,
        aims = { 0 },
        reach = radius,
        covers = function(site, x, y)
            local dx, dy = x - site.x, y - site.y
            return dx * dx + dy * dy <= r2
        end,
        covered = lit,
    }
end

function M.towerShape()
    local reach = M.TOWER_LIT_CM * M.PLAN_REACH
    local cos = math.cos(math.rad(M.TOWER_HALF_DEG * M.PLAN_ANGLE))
    return {
        gap = M.edgeGap,
        aims = { 0, -25, 25 },
        reach = reach,
        covers = function(site, x, y) return inFan(site, reach, cos, x, y) end,
        covered = lit,
    }
end

-- `curves` from M.curves; `sources` from M.sources (or the shape's own kind); `siteOk(x, y)` -> true/false
-- (slope, obstacles...); `shape` defaults to a Tower Light, or a round light of `radius` if one is given.
-- Returns { sites = { { x, y, yaw (deg, facing the trail), along (cm), gap }, ... }, before, after (0-1),
-- skipped (samples no site could cover), samples }.
function M.plan(curves, sources, siteOk, radius, shape)
    shape = shape or (radius and M.circleShape(radius)) or M.towerShape()
    local covers, reach = shape.covers, shape.reach
    local samples, stations, along = {}, {}, 0
    for _, c in ipairs(curves) do
        local steps = math.max(1, math.ceil(c.len / M.PLAN_STEP_CM))
        local first = (#stations == 0) and 0 or 1 -- a curve's start is the previous curve's end
        for i = first, steps do
            local t = i / steps
            local x, y = point(c, t)
            local tx, ty = tangent(c, t)
            local half = c.w / 2
            local s = along + c.len * t
            stations[#stations + 1] = { x = x, y = y, nx = -ty, ny = tx, half = half, w = c.w, s = s,
                first = #samples + 1 }
            for _, f in ipairs({ 0, -1, -0.5, 0.5, 1 }) do
                samples[#samples + 1] = { x = x - ty * half * f, y = y + tx * half * f, s = s }
            end
        end
        along = along + c.len
    end
    local lit0 = 0
    for _, p in ipairs(samples) do
        p.lit = shape.covered(sources, p.x, p.y)
        if p.lit then lit0 = lit0 + 1 end
    end
    local sites, skipped = {}, 0
    -- With `site` placed: how far along the first sample still uncovered would be (samples run in order along
    -- the trail, and everything before `from` is covered or skipped), and how many samples between samples
    -- lo and hi it newly covers.
    local function score(site, from, lo, hi)
        local frontier = math.huge
        for i = from, #samples do
            local p = samples[i]
            if not p.lit and not p.skip and not covers(site, p.x, p.y) then
                frontier = p.s
                break
            end
        end
        local n = 0
        for i = lo, hi do
            local p = samples[i]
            if not p.lit and covers(site, p.x, p.y) then n = n + 1 end
        end
        return frontier, n
    end
    -- On a bend a site can sit its gap outside its own stretch yet close to another part of the same trail
    -- (seen live: 5.2 m on Frosty Lane). Keep every site at least NEAR_GAP of the gap outside every stretch.
    local function clearOfTrail(x, y)
        for _, st in ipairs(stations) do
            local lim = st.half + shape.gap(st.w) * M.NEAR_GAP
            local dx, dy = st.x - x, st.y - y
            if dx * dx + dy * dy < lim * lim then return false end
        end
        return true
    end
    local okCache = {}
    local function siteAccepted(x, y)
        if siteOk == nil then return true end
        local key = x .. "," .. y
        if okCache[key] == nil then okCache[key] = siteOk(x, y) and true or false end
        return okCache[key]
    end
    while #sites < M.MAX_PLACE do
        local target, targetIndex = nil, nil
        for i, p in ipairs(samples) do
            if not p.lit and not p.skip then target, targetIndex = p, i; break end
        end
        if target == nil then break end
        local function candidatesAt(extra)
        local candidates = {}
        for si, st in ipairs(stations) do
            if math.abs(st.s - target.s) <= reach then
                -- samples within reach along the trail, for counting what a site here adds
                local lo, hi = si, si
                while lo > 1 and st.s - stations[lo - 1].s <= reach do lo = lo - 1 end
                while hi < #stations and stations[hi + 1].s - st.s <= reach do hi = hi + 1 end
                local loS = stations[lo].first
                local hiS = (hi < #stations) and (stations[hi + 1].first - 1) or #samples
                local off = st.half + shape.gap(st.w) + extra
                for _, side in ipairs({ -1, 1 }) do
                    local x, y = st.x + st.nx * off * side, st.y + st.ny * off * side
                    if clearOfTrail(x, y) then
                        local square = math.deg(math.atan(-st.ny * side, -st.nx * side))
                        for _, aim in ipairs(shape.aims) do
                            local yaw = square + aim
                            local site = { x = x, y = y, fx = math.cos(math.rad(yaw)), fy = math.sin(math.rad(yaw)) }
                            if covers(site, target.x, target.y) then
                                local frontier, n = score(site, targetIndex, loS, hiS)
                                candidates[#candidates + 1] = { site = site, s = st.s, n = n, frontier = frontier,
                                    gap = off - st.half, yaw = yaw, aim = aim }
                            end
                        end
                    end
                end
            end
        end
        table.sort(candidates, function(a, b)
            if a.frontier ~= b.frontier then return a.frontier > b.frontier end
            if a.n ~= b.n then return a.n > b.n end
            if a.s ~= b.s then return a.s > b.s end
            return math.abs(a.aim) < math.abs(b.aim)
        end)
        return candidates
        end
        local chosen = nil
        for _, extra in ipairs({ 0, table.unpack(shape.fallbacks or M.FALLBACK_EXTRA_CM) }) do
            for _, cand in ipairs(candidatesAt(extra)) do
                if siteAccepted(cand.site.x, cand.site.y) then chosen = cand; break end
            end
            if chosen ~= nil then break end
        end
        if chosen == nil then
            target.skip = true
            skipped = skipped + 1
        else
            sites[#sites + 1] = { x = chosen.site.x, y = chosen.site.y, yaw = chosen.yaw, along = chosen.s,
                gap = chosen.gap, aim = chosen.aim }
            for _, p in ipairs(samples) do
                if not p.lit and covers(chosen.site, p.x, p.y) then p.lit = true end
            end
        end
    end
    local litN = 0
    for _, p in ipairs(samples) do if p.lit then litN = litN + 1 end end
    return { sites = sites, before = lit0 / #samples, after = litN / #samples, skipped = skipped,
        samples = #samples }
end

-- Placement in the game ---------------------------------------------------------------------------------------
-- Verified live 2026-12-19 with one light on Frosty Lane: UGameplayStatics BeginDeferredActorSpawnFromClass +
-- FinishSpawningActor + the actor's FinalizePlacement() builds a working Tower Light (registered, light zone
-- on, survives save + load), at no cost. The lamps point along the actor's yaw. Placed buildings are Static.
-- UPlacementValidationComponent:ValidatePlacement said Valid even at 40°, so sites are checked here instead:
-- GetSlopeAngleAt (<= MAX_SLOPE), TraceToTerrain for the ground, and distance from trails, buildings and lifts.
M.TOWER_CLASS = "/Game/Blueprints/Decorations/BP_TowerLight.BP_TowerLight_C"
M.MAX_SLOPE = 20         -- degrees; the game's own limit for the tower is 22
M.CLEAR_TRAIL_CM = 250   -- a site stays this far outside every trail's edge (the planned gap is at least 300)
M.CLEAR_BUILDING_CM = 1000
M.CLEAR_LIFT_CM = 800    -- from a lift's line between its terminals
M.GROUND_OFFSET_CM = 9   -- placed towers settle about this far above the traced ground

-- The trail open in the game's trail panel. Read live 2026-12-19: UTrailMapSubsystem:GetCurrentTrailId() stayed
-- 81 (not a registered trail) with Frosty Lane selected, but the visible UTrailEditWidget's NameEditBox held
-- "Frosty Lane". A second, hidden instance (not in the viewport) also held the name, so only a widget that is
-- in the viewport and not collapsed/hidden (ESlateVisibility 1/2) counts. Returns its name or nil.
function M.selectedTrailName()
    for _, w in ipairs(FindAllOf("TrailEditWidget") or {}) do
        if w:IsValid() and not w:GetFullName():find("Default__", 1, true) then
            local ok, name = pcall(function()
                local vis = w:GetVisibility()
                if not w:IsInViewport() or vis == 1 or vis == 2 then return nil end
                return w.NameEditBox:GetText():ToString()
            end)
            if ok and name ~= nil and name ~= "" then return name end
        end
    end
    return nil
end

-- A trail by id, exact name, or part of its name; "selected" = the one open in the trail panel.
local function findTrail(query)
    local tm = game.require("TrailMapSubsystem")
    local exact = false
    if query:lower() == "selected" then
        query = M.selectedTrailName()
        if query == nil then error("no trail selected: click a trail in the game first") end
        exact = true
    end
    local found, partial, same = nil, nil, 0
    tm.RegisteredTrails:ForEach(function(k, v)
        local id, info = k:get(), v:get()
        local name = info.DisplayName:ToString()
        local t = { id = id, name = name, info = info }
        if name:lower() == query:lower() then same = same + 1 end
        if found == nil and (tostring(id) == query or name:lower() == query:lower()) then found = t end
        if partial == nil and not exact and name:lower():find(query:lower(), 1, true) then partial = t end
    end)
    -- The trail panel only shows a name, and names can repeat (a second "Easy Street" was taken for the first,
    -- 2026-12-19): refuse rather than guess.
    if same > 1 then
        error(string.format("%d trails are called '%s': rename one, then try again", same, query), 0)
    end
    found = found or partial
    if found == nil then error("no trail matches '" .. tostring(query) .. "'") end
    return found
end
M.findTrail = findTrail

-- Something with a validation component to ask for slope and ground: a placed Tower Light, else any placed
-- building. Checked live 2026-12-20 in a new game with no lights: six building types (base lodge, cabin, patrol
-- hut, ...) gave the same ground height and slope at the same points, so the owner doesn't matter.
local function validator()
    local reg = game.require("PlaceableRegistrySubsystem")
    local tower, any
    reg.Buildings:ForEach(function(_, e)
        local b = e:get()
        if tower == nil and b ~= nil and b:IsValid() then
            local ok, v = pcall(function() return b.ValidationComponent end)
            if ok and v ~= nil and v:IsValid() then
                if b:GetClass():GetFName():ToString() == "BP_TowerLight_C" then tower = v elseif any == nil then any = v end
            end
        end
    end)
    local v = tower or any
    if v == nil then error("build any building first (SkiPanel borrows its placement checks)") end
    return v
end

local function segDist2(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
    local qx, qy = ax + dx * t - px, ay + dy * t - py
    return qx * qx + qy * qy
end

-- A site checker for the resort as it is now; also returns the ground height for a site.
local function siteChecker()
    local v = validator()
    local cell = 5000
    local grid = {}
    local function add(x, y, half)
        local key = math.floor(x / cell) .. "," .. math.floor(y / cell)
        local list = grid[key]
        if list == nil then list = {}; grid[key] = list end
        list[#list + 1] = { x, y, half }
    end
    game.require("TrailMapSubsystem").RegisteredTrails:ForEach(function(_, e)
        for _, c in ipairs(M.curves(e:get())) do
            local steps = math.max(1, math.ceil(c.len / 200))
            for i = 0, steps do
                local x, y = point(c, i / steps)
                add(x, y, c.w / 2)
            end
        end
    end)
    local buildings = {}
    game.require("PlaceableRegistrySubsystem").Buildings:ForEach(function(_, e)
        local b = e:get()
        if b ~= nil and b:IsValid() then
            local p = b:K2_GetActorLocation()
            buildings[#buildings + 1] = { p.X, p.Y }
        end
    end)
    local lifts = {}
    for _, lift in ipairs(FindAllOf("LiftActor") or {}) do
        if lift:IsValid() and not lift:GetFullName():find("Default__", 1, true) then
            local ok, a, b = pcall(function() return lift:GetBottomTerminalLocation(), lift:GetTopTerminalLocation() end)
            if ok and a ~= nil and b ~= nil then lifts[#lifts + 1] = { a.X, a.Y, b.X, b.Y } end
        end
    end
    local ground = {}
    local reasons = { slope = 0, trail = 0, building = 0, lift = 0, ground = 0 }
    local function ok(x, y)
        local cx, cy = math.floor(x / cell), math.floor(y / cell)
        for i = cx - 1, cx + 1 do
            for j = cy - 1, cy + 1 do
                for _, p in ipairs(grid[i .. "," .. j] or {}) do
                    local lim = p[3] + M.CLEAR_TRAIL_CM
                    if (p[1] - x) ^ 2 + (p[2] - y) ^ 2 < lim * lim then reasons.trail = reasons.trail + 1; return false end
                end
            end
        end
        for _, b in ipairs(buildings) do
            if (b[1] - x) ^ 2 + (b[2] - y) ^ 2 < M.CLEAR_BUILDING_CM ^ 2 then reasons.building = reasons.building + 1; return false end
        end
        for _, l in ipairs(lifts) do
            if segDist2(x, y, l[1], l[2], l[3], l[4]) < M.CLEAR_LIFT_CM ^ 2 then reasons.lift = reasons.lift + 1; return false end
        end
        local hit = {}
        v:TraceToTerrain({ X = x, Y = y, Z = 1000000 }, hit)
        if hit.ImpactPoint == nil then reasons.ground = reasons.ground + 1; return false end
        local z = hit.ImpactPoint.Z
        if v:GetSlopeAngleAt({ X = x, Y = y, Z = z }) > M.MAX_SLOPE then reasons.slope = reasons.slope + 1; return false end
        ground[x .. "," .. y] = z
        return true
    end
    return ok, function(x, y) return ground[x .. "," .. y] end, reasons
end
M.siteChecker = siteChecker
M.point, M.tangent = point, tangent

-- Trees between a light and its trail. Verified live 2026-12-19 on the 15 Frosty Lane lights: trees blocked
-- every light's line to the trail (34 in all); UObstacleDataManager:ClearObstaclesAlongCorridor(path,
-- halfWidths, bRecordExpense, bClearTreeCanopies) over a strip from 3 m behind each light to 3 m past the trail
-- edge, 6 m either side, removed them all (DoesSegmentIntersectTrees then false). The game's estimate was $580
-- for the 34; no charge showed in the balance. Felled trees can't be put back, only new ones planted.
-- Now each tree in that strip and inside the wedge is cleared on its own with ClearObstaclesInBox (not yet
-- tried in game; the corridor call above was).
M.CLEAR_BEHIND_CM = 300
M.CLEAR_PAST_EDGE_CM = 300
M.CLEAR_HALF_CM = 600
-- Only trees within this angle centred on the light's aim are felled. The user found the strip above too keen
-- behind the lights: "only the 180° in front ... maybe 225° since we're set back a bit" (2026-12-19).
M.CLEAR_WEDGE_DEG = 225
M.CLEAR_TREE_HALF_CM = 150 -- box cleared around each chosen trunk (the game clears by area, not by tree)

-- Trees in the strip from CLEAR_BEHIND behind (x, y) to `reach` ahead along (fx, fy), CLEAR_HALF either side,
-- and inside the wedge: { { x, y, z }, ... }.
local function treesInFront(om, x, y, z, fx, fy, reach)
    local list = {}
    local mid = (reach - M.CLEAR_BEHIND_CM) / 2
    local radius = math.sqrt(((reach + M.CLEAR_BEHIND_CM) / 2) ^ 2 + M.CLEAR_HALF_CM ^ 2) + 100
    local cosLimit = math.cos(math.rad(M.CLEAR_WEDGE_DEG / 2))
    for _, item in ipairs(om:GetObstaclesInRadius({ X = x + fx * mid, Y = y + fy * mid, Z = z }, radius) or {}) do
        local o = item.get and item:get() or item
        local dx, dy = o.Location.X - x, o.Location.Y - y
        local along, across = dx * fx + dy * fy, -dx * fy + dy * fx
        local dist = math.sqrt(dx * dx + dy * dy)
        local inWedge = dist < 1 or along / dist >= cosLimit
        if inWedge and along >= -M.CLEAR_BEHIND_CM and along <= reach and math.abs(across) <= M.CLEAR_HALF_CM then
            list[#list + 1] = { o.Location.X, o.Location.Y, o.Location.Z }
        end
    end
    return list
end

-- Clears the trees (and canopies) in front of a light at (x, y, z) facing yawDeg, out to `reach` cm.
-- Returns the number of trees removed.
local function clearInFront(om, x, y, z, yawDeg, reach)
    local fx, fy = math.cos(math.rad(yawDeg)), math.sin(math.rad(yawDeg))
    local trees = treesInFront(om, x, y, z, fx, fy, reach)
    if #trees == 0 then return 0 end
    for _, t in ipairs(trees) do
        om:ClearObstaclesInBox({ X = t[1], Y = t[2], Z = t[3] }, { X = M.CLEAR_TREE_HALF_CM, Y = M.CLEAR_TREE_HALF_CM }, true, true)
    end
    return #trees - #treesInFront(om, x, y, z, fx, fy, reach)
end
M.clearInFront = clearInFront -- for tests

local function planFor(query)
    local trail = findTrail(query)
    local ok, groundAt, reasons = siteChecker()
    local plan = M.plan(M.curves(trail.info), M.sources(), ok)
    plan.trail, plan.groundAt, plan.reasons = trail, groundAt, reasons
    return plan
end

local function describe(plan)
    local r = plan.reasons
    local blocked = {}
    for _, k in ipairs({ "slope", "trail", "building", "lift", "ground" }) do
        if r[k] > 0 then blocked[#blocked + 1] = k .. " " .. r[k] end
    end
    return string.format("%s (%d): %d Tower Light(s), lit %.0f%% -> %.0f%%%s%s",
        plan.trail.name, plan.trail.id, #plan.sites, plan.before * 100, plan.after * 100,
        plan.skipped > 0 and string.format("; %d spot(s) no site could reach", plan.skipped) or "",
        #blocked > 0 and (" (sites turned down: " .. table.concat(blocked, ", ") .. ")") or "")
end

-- sp lights plan <trail>: what placing would do, without placing anything.
function M.planStatus(query)
    if query == nil or query == "" then error("which trail? e.g. sp lights plan frosty") end
    local plan = planFor(query)
    local lines = { "Plan, nothing placed: " .. describe(plan) }
    for i, s in ipairs(plan.sites) do
        lines[#lines + 1] = string.format("  %d. %.0f m along, at %.0f %.0f, facing %.0f°", i, s.along / 100, s.x, s.y, s.yaw)
    end
    return table.concat(lines, "\n")
end

-- Night hours. Once a trail is lit (LIT_ENOUGH), placing lights also moves its close to the resort's standard
-- night close: the most common close among the other lit trails (the later one on a tie), DEFAULT_NIGHT_CLOSE
-- if none is lit. Only ever later, never earlier; the open hour stays the player's. The user asked for this
-- 2026-12-19 ("extend to our standard night hours"); their lit trails all ran 7:30-21:00 then. Daylight trails
-- reads the new hours as the player's own (the trail is lit, so it leaves them alone). bNightSkiing can't be set.
M.DEFAULT_NIGHT_CLOSE = 21.0

-- `trails` = { { close = hour, lit = bool }, ... }: the standard night close among the lit ones.
function M.nightClose(trails)
    local counts, best, bestN = {}, nil, 0
    for _, t in ipairs(trails) do
        if t.lit then
            local h = math.floor(t.close * 2 + 0.5) / 2
            counts[h] = (counts[h] or 0) + 1
            if counts[h] > bestN or (counts[h] == bestN and h > best) then best, bestN = h, counts[h] end
        end
    end
    return best or M.DEFAULT_NIGHT_CLOSE
end

-- Extends a lit trail's close to the standard night close. Returns a note for the reply, or "".
local function extendHours(trailId)
    cache = nil
    local cov = M.trailCoverage()
    local mine = cov[trailId]
    if mine == nil or mine.coverage < M.LIT_ENOUGH then return "" end
    local tm = game.require("TrailMapSubsystem")
    local others, open, close, name = {}, nil, nil, mine.name
    tm.RegisteredTrails:ForEach(function(k, v)
        local id, info = k:get(), v:get()
        if id == trailId then
            open, close = info.OpenHour, info.CloseHour
        else
            local c = cov[id]
            others[#others + 1] = { close = info.CloseHour, lit = c ~= nil and (c.nightSkiing or c.coverage >= M.LIT_ENOUGH) }
        end
    end)
    if open == nil then return "" end
    local night = M.nightClose(others)
    if close >= night - 0.01 then return "" end
    tm:SetTrailHours(trailId, open, night)
    local function hhmm(h) return string.format("%d:%02d", math.floor(h), math.floor((h % 1) * 60 + 0.5)) end
    return string.format(" Hours now %s-%s (was until %s).", hhmm(open), hhmm(night), hhmm(close))
end
M._extendHours = extendHours -- for tests

-- sp lights place <trail>: places the planned Tower Lights, free, and extends a lit trail's hours.
function M.place(query)
    if query == nil or query == "" then error("which trail? e.g. sp lights place frosty") end
    local plan = planFor(query)
    if #plan.sites == 0 then return "Nothing to place: " .. describe(plan) .. extendHours(plan.trail.id) end
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local cls = game.class(M.TOWER_CLASS)
    local pc = FindFirstOf("PlayerController")
    if cls == nil then error("Tower Light class not found") end
    local om = game.get("ObstacleDataManager")
    local placed, failed, felled = 0, 0, 0
    for _, s in ipairs(plan.sites) do
        local ok = pcall(function()
            local half = math.rad(s.yaw) / 2
            local xf = { Rotation = { X = 0, Y = 0, Z = math.sin(half), W = math.cos(half) },
                Translation = { X = s.x, Y = s.y, Z = plan.groundAt(s.x, s.y) + M.GROUND_OFFSET_CM },
                Scale3D = { X = 1, Y = 1, Z = 1 } }
            local actor = gs:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 1)
            gs:FinishSpawningActor(actor, xf, 1)
            actor:FinalizePlacement() -- returns nothing; check the result instead
            if not actor:IsValid() or actor.bIsPreview then error("not finalized") end
        end)
        if ok then
            placed = placed + 1
            if om ~= nil then
                local okClear, n = pcall(clearInFront, om, s.x, s.y, plan.groundAt(s.x, s.y), s.yaw,
                    (s.gap or 700) + M.CLEAR_PAST_EDGE_CM)
                if okClear then felled = felled + n end
            end
        else
            failed = failed + 1
        end
    end
    cache = nil
    local after = M.coverage(M.curves(plan.trail.info), M.sources())
    return string.format("Placed %d free Tower Light(s) along %s%s and cleared %d tree(s) in front of them. Lit now %.0f%%.%s",
        placed, plan.trail.name, failed > 0 and string.format(" (%d failed)", failed) or "", felled, after * 100,
        extendHours(plan.trail.id))
end

-- sp lights clear <trail>: clears trees between the trail and every Tower Light standing within CLEAR_NEAR_CM of
-- its edge (yours too), toward the nearest point of the trail.
M.CLEAR_NEAR_CM = 1500
function M.clear(query)
    if query == nil or query == "" then error("which trail? e.g. sp lights clear frosty") end
    local trail = findTrail(query)
    local om = game.require("ObstacleDataManager")
    local pts = {}
    for _, c in ipairs(M.curves(trail.info)) do
        local steps = math.max(1, math.ceil(c.len / 200))
        for i = 0, steps do
            local x, y = point(c, i / steps)
            pts[#pts + 1] = { x, y, c.w / 2 }
        end
    end
    local lightsN, felled = 0, 0
    game.require("PlaceableRegistrySubsystem").Buildings:ForEach(function(_, e)
        local b = e:get()
        if b ~= nil and b:IsValid() and b:GetClass():GetFName():ToString() == "BP_TowerLight_C" then
            local p = b:K2_GetActorLocation()
            local best, bx, by, bh = math.huge
            for _, q in ipairs(pts) do
                local d = (q[1] - p.X) ^ 2 + (q[2] - p.Y) ^ 2
                if d < best then best, bx, by, bh = d, q[1], q[2], q[3] end
            end
            local gap = math.sqrt(best) - bh
            if gap >= 0 and gap <= M.CLEAR_NEAR_CM then
                lightsN = lightsN + 1
                local yaw = math.deg(math.atan(by - p.Y, bx - p.X))
                felled = felled + clearInFront(om, p.X, p.Y, p.Z, yaw, gap + M.CLEAR_PAST_EDGE_CM)
            end
        end
    end)
    return string.format("%s: cleared %d tree(s) in front of %d Tower Light(s) by the trail.", trail.name, felled, lightsN)
end

-- Live values for the Stream Deck link: the selected trail and how much of it is lit.
function M.state()
    local name = M.selectedTrailName()
    if name == nil then return {} end
    local lit
    local tm = game.require("TrailMapSubsystem")
    local id, same = nil, 0
    tm.RegisteredTrails:ForEach(function(k, v)
        if v:get().DisplayName:ToString() == name then
            same = same + 1
            if id == nil then id = k:get() end
        end
    end)
    if same > 1 then return { selected = name, same = same } end
    if id ~= nil then
        local t = M.trailCoverage()[id]
        if t ~= nil then lit = math.floor(t.coverage * 100 + 0.5) end
    end
    return { selected = name, lit = lit }
end

-- sp lights: every trail's lit share, least lit first; with a name or id, just that trail.
function M.status(query)
    local all = M.trailCoverage()
    local list = {}
    for id, t in pairs(all) do
        if query == nil or tostring(id) == query or t.name:lower():find(query:lower(), 1, true) then
            list[#list + 1] = { id = id, name = t.name, coverage = t.coverage }
        end
    end
    if #list == 0 then return "No trail matches '" .. tostring(query) .. "'." end
    table.sort(list, function(a, b) return a.coverage < b.coverage end)
    local parts = {}
    for _, t in ipairs(list) do
        parts[#parts + 1] = string.format("%s (%d) %.0f%%", t.name, t.id, t.coverage * 100)
    end
    return string.format("Lit share (%d light zones): %s", #M.sources(), table.concat(parts, ", "))
end

return M
