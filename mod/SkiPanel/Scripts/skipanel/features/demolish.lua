-- sp demolish <trail> [confirm]: demolishes a trail and the Tower Lights and snowblowers that served only it.
--
-- Verified live on CL9963 (2026-12-19, 13 back-country trails and 5 Tower Lights):
--   UTrailMapSubsystem:UnregisterTrail(id) demolishes a trail. Its broadcast reaches the game's own handlers: the
--   trail line leaves TrailVisualizationSubsystem.SpawnedTrailLines and no TrailNode links to it any more.
--   AActor:K2_DestroyActor() on a Tower Light takes it out of PlaceableRegistrySubsystem.Buildings and both its
--   area effects out of AoESources at once, with no dangling entries.
--   Neither charges or refunds anything. This doesn't refund either: SkiPanel places its lights and blowers free,
--   and a bought one can't be told apart from them.
--
-- What "served only it" means: the thing covers some part of this trail (a Tower Light within its measured 37 m
-- fan, see lights.lua; a snowblower within its full cone) and no part of any other trail. A light or blower that
-- also reaches another trail stays, so no other trail goes darker or drier. Lamp posts, barrier lights and
-- buildings are left alone and only counted.
--
-- Without "confirm" it only says what it would do. "confirm" works within CONFIRM_SECONDS of that preview, for the
-- same trail, so a typo or a stray key press can't demolish anything.
local game = require("skipanel.game")
local lights = require("skipanel.features.lights")

local M = {}

M.CONFIRM_SECONDS = 120
M.STEP_CM = 500      -- trail samples every 5 m, across five lines
M.BLOWER_CLASS = "BP_Snowblower_C"
M.NEAR_CM = 6000     -- lamp posts and other lights this close to the trail are counted in the report

-- Pure helpers (no game calls), so the decision can be tested offline ------------------------------------------

local function point(c, t)
    local u = 1 - t
    return u * u * c.a[1] + 2 * u * t * c.b[1] + t * t * c.d[1], u * u * c.a[2] + 2 * u * t * c.b[2] + t * t * c.d[2]
end

local function tangent(c, t)
    local x = 2 * (1 - t) * (c.b[1] - c.a[1]) + 2 * t * (c.d[1] - c.b[1])
    local y = 2 * (1 - t) * (c.b[2] - c.a[2]) + 2 * t * (c.d[2] - c.b[2])
    local len = math.sqrt(x * x + y * y)
    if len < 1e-6 then return 1, 0 end
    return x / len, y / len
end

-- Points over a trail's surface: centre, both edges and halfway to each, every STEP_CM. `curves` as lights.curves
-- gives them ({ a, b, d = {x, y}, w = width cm, len = cm }).
function M.samples(curves)
    local list = {}
    for _, c in ipairs(curves) do
        local steps = math.max(2, math.ceil((c.len or 0) / M.STEP_CM))
        for i = 0, steps do
            local t = i / steps
            local x, y = point(c, t)
            local tx, ty = tangent(c, t)
            for _, side in ipairs({ 0, -0.5, 0.5, -1, 1 }) do
                list[#list + 1] = { x - ty * c.w / 2 * side, y + tx * c.w / 2 * side }
            end
        end
    end
    return list
end

-- A box round a trail (a quadratic Bezier stays inside its three points), widened by half its width.
function M.box(curves)
    local b = { math.huge, math.huge, -math.huge, -math.huge }
    for _, c in ipairs(curves) do
        for _, p in ipairs({ c.a, c.b, c.d }) do
            b[1] = math.min(b[1], p[1] - c.w / 2); b[2] = math.min(b[2], p[2] - c.w / 2)
            b[3] = math.max(b[3], p[1] + c.w / 2); b[4] = math.max(b[4], p[2] + c.w / 2)
        end
    end
    return b
end

-- Does `g` ({ x, y, fx, fy, r, cos }; cos nil = all round) cover the point?
function M.covers(g, x, y)
    local dx, dy = x - g.x, y - g.y
    local d2 = dx * dx + dy * dy
    if d2 > g.r * g.r then return false end
    if g.cos == nil or d2 < 1 then return true end
    return (dx * g.fx + dy * g.fy) / math.sqrt(d2) >= g.cos
end

local function coversAny(g, samples)
    for _, s in ipairs(samples) do
        if M.covers(g, s[1], s[2]) then return true end
    end
    return false
end

local function boxNear(g, box)
    return g.x + g.r >= box[1] and g.x - g.r <= box[3] and g.y + g.r >= box[2] and g.y - g.r <= box[4]
end

-- Splits `gear` into what to remove (covers the target trail and no other) and what stays (covers the target and
-- some other trail; `also` names the first such trail). Gear that doesn't reach the target is left out of both.
-- target = { curves }; others = { { name, curves }, ... }.
function M.decide(target, others, gear)
    local tSamples = M.samples(target.curves)
    local remove, keep = {}, {}
    local boxes, samplesOf = {}, {}
    for i, o in ipairs(others) do boxes[i] = M.box(o.curves) end
    for _, g in ipairs(gear) do
        if coversAny(g, tSamples) then
            local also = nil
            for i, o in ipairs(others) do
                if boxNear(g, boxes[i]) then
                    samplesOf[i] = samplesOf[i] or M.samples(o.curves)
                    if coversAny(g, samplesOf[i]) then also = o.name; break end
                end
            end
            if also == nil then remove[#remove + 1] = g else g.also = also; keep[#keep + 1] = g end
        end
    end
    return remove, keep
end

-- Reading the resort --------------------------------------------------------------------------------------------

-- Tower Lights and snowblowers: { { kind = "light"|"blower", x, y, fx, fy, r, cos, actor }, ... }; also how many
-- other lights (lamp posts, barrier lights) stand within NEAR_CM of `box`.
local function gearNear(box)
    -- FindAllOf rather than PlaceableRegistrySubsystem's Buildings / AoESources arrays: see lights.components.
    game.require("PlaceableRegistrySubsystem") -- a resort is loaded
    local list, others, seen = {}, 0, {}
    local towerCos = math.cos(math.rad(lights.TOWER_HALF_DEG))
    for _, b in ipairs(FindAllOf(lights.TOWER_NAME) or {}) do
        if b:IsValid() and not b:GetFullName():find("Default__", 1, true) and not b.bIsPreview then
            local p, yaw = b:K2_GetActorLocation(), math.rad(b:K2_GetActorRotation().Yaw)
            list[#list + 1] = { kind = "light", x = p.X, y = p.Y, fx = math.cos(yaw), fy = math.sin(yaw),
                r = lights.TOWER_LIT_CM, cos = towerCos, actor = b }
            seen[b:GetFullName()] = true
        end
    end
    for _, b in ipairs(FindAllOf("SnowblowerActor") or {}) do
        if b:IsValid() and not b:GetFullName():find("Default__", 1, true) and not b.bIsPreview then
            local p, yaw = b:K2_GetActorLocation(), math.rad(b:K2_GetActorRotation().Yaw)
            list[#list + 1] = { kind = "blower", x = p.X, y = p.Y, fx = math.cos(yaw), fy = math.sin(yaw),
                r = b.ConeLength, cos = math.cos(math.rad(b.ConeHalfAngleDeg)), actor = b }
        end
    end
    for _, c in ipairs(lights.components()) do
        if c.EffectKind == lights.KIND_LIGHT then
            local o = c:GetOwner()
            if o ~= nil and o:IsValid() and not seen[o:GetFullName()] then
                seen[o:GetFullName()] = true
                local p = o:K2_GetActorLocation()
                if p.X >= box[1] - M.NEAR_CM and p.X <= box[3] + M.NEAR_CM and p.Y >= box[2] - M.NEAR_CM and p.Y <= box[4] + M.NEAR_CM then
                    others = others + 1
                end
            end
        end
    end
    return list, others
end

-- The trail by exact name, id or "selected". A part of a name is not enough here: "home" must not demolish
-- Home Free.
local function findExact(query)
    if query == nil or query == "" then error("which trail? e.g. sp demolish Upper Fang (the full name, an id or selected)", 0) end
    local t = lights.findTrail(query)
    if query:lower() ~= "selected" and t.name:lower() ~= query:lower() and tostring(t.id) ~= query then
        error(string.format("'%s' isn't a trail's full name (did you mean %s?). Give the full name, an id or selected.", query, t.name), 0)
    end
    return t
end

local function skiersOn(id)
    local n = 0
    local gss = game.get("GuestSimulationSubsystem")
    if gss == nil then return 0 end
    gss.GuestsHot:ForEach(function(_, e)
        local g = e:get()
        if g.ActivityState == 4 and g.CurrentTrailId == id then n = n + 1 end
    end)
    return n
end

local function count(list, kind)
    local n = 0
    for _, g in ipairs(list) do if g.kind == kind then n = n + 1 end end
    return n
end

local function s_(n) return n == 1 and "s" or "" end -- "serve" / "serves"

local function things(lightsN, blowersN)
    local parts = {}
    if lightsN > 0 then parts[#parts + 1] = string.format("%d Tower Light%s", lightsN, lightsN == 1 and "" or "s") end
    if blowersN > 0 then parts[#parts + 1] = string.format("%d snowblower%s", blowersN, blowersN == 1 and "" or "s") end
    if #parts == 0 then return "no Tower Lights or snowblowers" end
    return table.concat(parts, " and ")
end

-- Everything the preview and the demolition need.
local function survey(query)
    local trail = findExact(query)
    local tm = game.require("TrailMapSubsystem")
    local others = {}
    tm.RegisteredTrails:ForEach(function(k, v)
        local id = k:get()
        if id ~= trail.id then
            local info = v:get()
            others[#others + 1] = { name = info.DisplayName:ToString(), curves = lights.curves(info) }
        end
    end)
    local target = { curves = lights.curves(trail.info) }
    local gear, otherLights = gearNear(M.box(target.curves))
    local remove, keep = M.decide(target, others, gear)
    local alsoNames, seen = {}, {}
    for _, g in ipairs(keep) do
        if not seen[g.also] then seen[g.also] = true; alsoNames[#alsoNames + 1] = g.also end
    end
    return {
        trail = trail, remove = remove, keep = keep, also = alsoNames, otherLights = otherLights,
        lengthM = (trail.info.Length or 0) / 100, runs = trail.info.RunsThisMonth or 0, skiers = skiersOn(trail.id),
    }
end

local pending = nil -- { id, name, at, lights, blowers } of the last preview

local function preview(s)
    pending = { id = s.trail.id, name = s.trail.name, at = os.time(),
        lights = count(s.remove, "light"), blowers = count(s.remove, "blower") }
    local lines = {
        string.format("Would demolish %s (%.0f m, %d runs this month, %d skiing it now) and remove %s that serve%s only it.",
            s.trail.name, s.lengthM, s.runs, s.skiers, things(count(s.remove, "light"), count(s.remove, "blower")), s_(#s.remove)),
    }
    if #s.keep > 0 then
        lines[#lines + 1] = string.format("Keeping %s that also reach%s %s.",
            things(count(s.keep, "light"), count(s.keep, "blower")), #s.keep == 1 and "es" or "", table.concat(s.also, ", "))
    end
    if s.otherLights > 0 then
        lines[#lines + 1] = string.format("Leaving %d other light(s) nearby (lamp posts, barrier lights) alone.", s.otherLights)
    end
    lines[#lines + 1] = string.format("No refund. To go ahead: sp demolish %s confirm (within %d s).", s.trail.name, M.CONFIRM_SECONDS)
    return table.concat(lines, "\n")
end

-- Closes the game's trail panel if it shows this trail, as the game's own bulldoze would.
local function closePanel(name)
    for _, w in ipairs(FindAllOf("TrailEditWidget") or {}) do
        if w:IsValid() and not w:GetFullName():find("Default__", 1, true) then
            pcall(function()
                if w:IsInViewport() and w.NameEditBox:GetText():ToString() == name then w:OnCloseClicked() end
            end)
        end
    end
end

local function demolishNow(s)
    local removed = { light = 0, blower = 0 }
    for _, g in ipairs(s.remove) do
        if g.actor:IsValid() then
            g.actor:K2_DestroyActor()
            removed[g.kind] = removed[g.kind] + 1
        end
    end
    closePanel(s.trail.name)
    local tm = game.require("TrailMapSubsystem")
    tm:UnregisterTrail(s.trail.id)
    local still = false
    tm.RegisteredTrails:ForEach(function(k) if k:get() == s.trail.id then still = true end end)
    if still then error(s.trail.name .. " is still registered after UnregisterTrail", 0) end
    return string.format("Demolished %s and removed %s%s.", s.trail.name, things(removed.light, removed.blower),
        #s.keep > 0 and string.format(" (kept %d that also reach%s %s)", #s.keep, #s.keep == 1 and "es" or "", table.concat(s.also, ", ")) or "")
end

-- sp demolish <trail> [confirm]
function M.run(query, confirm)
    local s = survey(query)
    if not confirm then return preview(s) end
    if pending == nil or pending.id ~= s.trail.id or pending.name ~= s.trail.name or os.time() - pending.at > M.CONFIRM_SECONDS then
        pending = nil
        return "Not demolished: look first. " .. preview(s)
    end
    pending = nil
    return demolishNow(s)
end

-- sp demolish press (the Stream Deck key): the trail open in the game's trail panel. The first press looks (as
-- sp demolish selected); a second press within KEY_SECONDS, with the same trail still open, demolishes it. The
-- window is short so a press much later only looks again.
M.KEY_SECONDS = 10
function M.press()
    if lights.selectedTrailName() == nil then error("no trail selected: open a trail in the game's trail panel first", 0) end
    local s = survey("selected")
    if pending ~= nil and pending.id == s.trail.id and pending.name == s.trail.name and os.time() - pending.at <= M.KEY_SECONDS then
        pending = nil
        return demolishNow(s)
    end
    return preview(s)
end

-- Live values for the Stream Deck key: the selected trail, and while a key press waits for the second one, the
-- seconds left and what would go. Cheap: no survey here.
function M.state()
    local name = lights.selectedTrailName()
    if name == nil then return {} end
    local same = 0
    game.require("TrailMapSubsystem").RegisteredTrails:ForEach(function(_, v)
        if v:get().DisplayName:ToString() == name then same = same + 1 end
    end)
    if same > 1 then return { selected = name, same = same } end
    local result = { selected = name }
    if pending ~= nil and pending.name == name then
        local left = M.KEY_SECONDS - (os.time() - pending.at)
        if left >= 0 then
            result.armed, result.lights, result.blowers = left, pending.lights, pending.blowers
        end
    end
    return result
end

return M
