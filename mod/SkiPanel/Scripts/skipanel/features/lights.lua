-- Trail lighting: how much of each trail lies inside a light zone. Read live on CL9963 (2026-12-19):
--   UPlaceableRegistrySubsystem.AoESources lists every area effect in the resort (UAoEEffectComponent:
--   EffectKind, EffectRadius in cm, bEffectActive). EffectKind 3 = Light. Radii: Tower Light (BP_TowerLight_C,
--   $820) 5000 cm, lamp post 3000, rope/barrier light anchors (ABarrierLightAnchorActor) 1000.
--   FTrailInfo.Curve and AdditionalCurves are quadratic Beziers (StartPoint, ControlPoint, Endpoint) with
--   CorridorWidth (EndCorridorWidth reads 0 = same width).
--   FTrailInfo.bNightSkiing stayed false on trails that are fully lit, so the game doesn't set it from lights.
-- Coverage samples each trail every ~10 m across its centre line and both edges, in 2D (lights are on poles,
-- so height is ignored).
local game = require("skipanel.game")

local M = {}

M.KIND_LIGHT = 3
M.LIT_ENOUGH = 0.9 -- a trail at least this lit counts as lit (daylight hours leave it alone)

-- Where a placed light stands: this far outside the trail edge, scaled by the trail's width. Set by eye with the
-- user on Frosty Lane (25 m wide): 2 m and 5 m looked too close, 7 m (0.28 x width) looked right. Never under
-- MIN_EDGE_GAP_CM, so the Tower Light's 5 m footprint (BuildingRadius 500) stays off narrow trails.
M.EDGE_GAP_RATIO = 0.28
M.MIN_EDGE_GAP_CM = 300

-- Gap in cm between the trail edge and a light's centre, for a corridor `widthCm` wide.
function M.edgeGap(widthCm)
    return math.max(M.MIN_EDGE_GAP_CM, M.EDGE_GAP_RATIO * widthCm)
end
local STEP_CM = 1000

-- Light zones in the resort: { { x, y, r }, ... }.
function M.sources()
    local reg = game.require("PlaceableRegistrySubsystem")
    local list = {}
    reg.AoESources:ForEach(function(_, e)
        local c = e:get()
        if c ~= nil and c:IsValid() and c.EffectKind == M.KIND_LIGHT then
            local owner = c:GetOwner()
            if owner ~= nil and owner:IsValid() then
                local p = owner:K2_GetActorLocation()
                list[#list + 1] = { x = p.X, y = p.Y, r = c.EffectRadius }
            end
        end
    end)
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

local function lit(sources, x, y)
    for _, s in ipairs(sources) do
        local dx, dy = x - s.x, y - s.y
        if dx * dx + dy * dy <= s.r * s.r then return true end
    end
    return false
end

-- Fraction (0-1) of a trail's samples inside a light zone.
function M.coverage(curves, sources)
    local n, ok = 0, 0
    for _, c in ipairs(curves) do
        local steps = math.max(2, math.ceil(c.len / STEP_CM))
        for i = 0, steps do
            local t = i / steps
            local x, y = point(c, t)
            local tx, ty = tangent(c, t)
            local half = c.w / 2
            for _, side in ipairs({ 0, -1, 1 }) do
                n = n + 1
                if lit(sources, x - ty * half * side, y + tx * half * side) then ok = ok + 1 end
            end
        end
    end
    return n > 0 and ok / n or 0
end

-- Coverage of every trail: { [trail id] = { name, coverage, nightSkiing } }. Cached until the number of light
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
