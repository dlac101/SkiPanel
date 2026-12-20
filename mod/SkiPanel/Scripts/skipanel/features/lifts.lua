-- Faster chairs: more chairs on a chairlift's cable, so it carries more skiers.
--
-- Measured live 2026-12-20 on basecamp's two fixed-grip quads (both Fast, 1021 m cable, long morning queues):
-- a chair reaches the loading point only as the cable brings it, and the chairs were laid out when the lift was
-- built OperatingSpeed x DispatchIntervalSeconds apart (7 m/s x 8 s = 56 m: 36 chairs). Writing
-- ALiftActor.DispatchIntervalSeconds alone changed only the game's wait estimate (riders 64/game h, the other
-- quad 77). Writing it and then calling ALiftActor:RebuildChairMeshes(0) re-laid them: 55 chairs at 5.3 s, still
-- operating, riders 101/game h against the unchanged quad's 78 (+58%, chairs x1.53).
-- 5.3 s is the High-Speed Quad's and Six's own interval (DT_BuildingEconomy). The interval comes from the
-- economy row, so a loaded save is back to 8 s: the lifts set here are kept in a lasting section (per map, by
-- lift id) and re-applied by a 10 s check.
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

M.FAST_INTERVAL_S = 5.3
M.MIN_INTERVAL_S = 3.0
M.CHAIRLIFTS = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true } -- ELiftType: fixed 1/2/4, detachable 4/6

local F = saved.lasting("fastchairs") -- [map] = { [lift id] = { interval, orig, name } }

-- The Chairs keys step every chairlift through these intervals (seconds), fastest last. Only 5.3 was tried
-- live; tighter ones may bunch chairs at the terminals or outrun loading.
M.STEPS = { 5.3, 4.5, 4.0, 3.5, 3.0 }

local stateCache, stateAt = nil, -math.huge -- M.state's cache; cleared by every change

local function text(v)
    if v == nil then return "" end
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or tostring(v)
end

local function idKey(g)
    return string.format("%08x%08x%08x%08x", g.A, g.B, g.C, g.D)
end

local function mapOf(actor)
    local full = actor:GetFullName()
    return full:match("^%S+%s+([^:]+):") or "?"
end

local function liftName(l)
    local name = text(l.InstanceName)
    if name == "" then name = text(l.DisplayName) end
    return name
end

-- Every lift in the world: { { actor, key, name, type, map }, ... }.
local function allLifts()
    local list = {}
    for _, l in ipairs(FindAllOf("LiftActor") or {}) do
        if l:IsValid() and not l:GetFullName():find("Default__", 1, true) then
            local ok, key = pcall(function() return idKey(l:GetLiftId()) end)
            if ok then
                list[#list + 1] = { actor = l, key = key, name = liftName(l), type = l.LiftType, map = mapOf(l) }
            end
        end
    end
    return list
end

local function plain(s) return (s or ""):lower():gsub("[^%w]", "") end

-- The building open in the game's building panel (lifts open there too), as the Lights and Snow keys read the
-- trail panel: UBuildingManagementWidget.NameEditBox of an instance that is in the viewport and not
-- collapsed/hidden (ESlateVisibility 1/2). Returns its name or nil.
function M.selectedName()
    for _, w in ipairs(FindAllOf("BuildingManagementWidget") or {}) do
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

-- Lifts matching `query`: "all" = every chairlift; else a name (exact, then part of one). A name that two
-- lifts share is refused, as for trails.
local function find(query)
    if plain(query) == "selected" then
        local name = M.selectedName()
        if name == nil then error("no lift selected: click one in the game first", 0) end
        local same = {}
        for _, l in ipairs(allLifts()) do if l.name == name then same[#same + 1] = l end end
        if #same == 0 then error("'" .. name .. "' isn't a lift", 0) end
        if #same > 1 then error(string.format("%d lifts are called '%s': rename one, then try again", #same, name), 0) end
        return same
    end
    local q = plain(query)
    if q == "" then error("which lift? a name, selected or all, e.g. sp lifts fast nova") end
    local list = allLifts()
    if q == "all" then
        local out = {}
        for _, l in ipairs(list) do if M.CHAIRLIFTS[l.type] then out[#out + 1] = l end end
        return out
    end
    local exact, part = {}, {}
    for _, l in ipairs(list) do
        local n = plain(l.name)
        if n == q then exact[#exact + 1] = l elseif n:find(q, 1, true) then part[#part + 1] = l end
    end
    local pick = #exact > 0 and exact or part
    if #pick == 0 then error("no lift called '" .. tostring(query) .. "'") end
    if #pick > 1 then
        local names = {}
        for _, l in ipairs(pick) do names[#names + 1] = l.name end
        error(string.format("%d lifts match '%s' (%s): use the full name", #pick, query, table.concat(names, ", ")), 0)
    end
    return pick
end

-- A lift type's own chair interval, from the building catalogue (DT_BuildingEconomy rows have LiftType and
-- LiftDispatchIntervalSeconds); nil if it can't be read.
local ownByType = nil
local function ownInterval(liftType)
    if ownByType == nil then
        ownByType = {}
        for _, dt in ipairs(FindAllOf("DataTable") or {}) do
            local name = dt:GetFullName()
            if name:find("BuildingEconomy", 1, true) and not name:find("Default__", 1, true) then
                pcall(function()
                    dt:ForEachRow(function(_, row)
                        if row.LiftType ~= nil and row.LiftType ~= 0 then ownByType[row.LiftType] = row.LiftDispatchIntervalSeconds end
                    end)
                end)
            end
        end
    end
    return ownByType[liftType]
end

-- Sets a lift's chair interval and re-lays its chairs for it.
local function apply(l, interval)
    l.DispatchIntervalSeconds = interval
    l:RebuildChairMeshes(0)
end

local function chairs(l)
    local ok, n = pcall(function() return l.ChairISM:GetInstanceCount() end)
    return ok and n or 0
end

-- sp lifts fast <name|all> [seconds]: more chairs on those chairlifts.
function M.fast(query, seconds)
    local interval = tonumber(seconds) or M.FAST_INTERVAL_S
    if interval < M.MIN_INTERVAL_S then error(string.format("%g s is too tight; %g s at least", interval, M.MIN_INTERVAL_S)) end
    local parts = {}
    for _, l in ipairs(find(query)) do
        if not M.CHAIRLIFTS[l.type] then
            parts[#parts + 1] = l.name .. " (not a chairlift, left alone)"
        else
            F[l.map] = F[l.map] or {}
            local entry = F[l.map][l.key]
            local current = l.actor:GetDispatchIntervalSeconds()
            local orig = entry and entry.orig or ownInterval(l.type) or current
            if interval >= orig - 0.01 then
                parts[#parts + 1] = string.format("%s (already a chair every %.1f s)", l.name, orig)
            elseif entry ~= nil and math.abs(entry.interval - interval) < 0.01 and math.abs(current - interval) < 0.05 then
                parts[#parts + 1] = string.format("%s (already faster, %d chairs)", l.name, chairs(l.actor))
            else
                local before = chairs(l.actor)
                apply(l.actor, interval)
                F[l.map][l.key] = { interval = interval, orig = orig, name = l.name }
                parts[#parts + 1] = string.format("%s %d -> %d chairs", l.name, before, chairs(l.actor))
            end
        end
    end
    saved.save()
    stateCache = nil
    return string.format("Faster chairs (one every %.1f s, kept across loads): %s.", interval, table.concat(parts, ", "))
end

-- sp lifts normal <name|all>: back to the lift's own interval and chairs.
function M.normal(query)
    local parts = {}
    for _, l in ipairs(find(query)) do
        local entry = F[l.map] and F[l.map][l.key]
        if entry ~= nil then
            local before = chairs(l.actor)
            apply(l.actor, entry.orig)
            F[l.map][l.key] = nil
            parts[#parts + 1] = string.format("%s %d -> %d chairs", l.name, before, chairs(l.actor))
        end
    end
    saved.save()
    stateCache = nil
    if #parts == 0 then return "No faster chairs there to undo." end
    return "Chairs back to normal: " .. table.concat(parts, ", ") .. "."
end

-- A lift's interval now (set by SkiPanel, or its own) and its own.
local function intervals(l)
    local entry = F[l.map] and F[l.map][l.key]
    local own = entry and entry.orig or ownInterval(l.type) or l.actor:GetDispatchIntervalSeconds()
    return entry and entry.interval or own, own
end

-- Puts a lift at `interval` (its own interval or slower = normal again). Returns "name a -> b chairs".
local function setInterval(l, interval)
    local _, own = intervals(l)
    local before = chairs(l.actor)
    F[l.map] = F[l.map] or {}
    if interval >= own - 0.01 then
        apply(l.actor, own)
        F[l.map][l.key] = nil
    else
        apply(l.actor, interval)
        F[l.map][l.key] = { interval = interval, orig = own, name = l.name }
    end
    return string.format("%s %d -> %d chairs, one every %.1f s", l.name, before, chairs(l.actor), math.min(interval, own))
end

-- sp lifts faster|slower [lift|selected|all]: each lift one step along M.STEPS from where it is (default the
-- selected lift); slower from the first step is the lift's own interval.
local function step(query, dir)
    local parts = {}
    for _, l in ipairs(find(query or "selected")) do
        if M.CHAIRLIFTS[l.type] then
            local now, own = intervals(l)
            local target = nil
            if dir > 0 then
                for _, s in ipairs(M.STEPS) do
                    if s < now - 0.01 then target = s; break end
                end
                if target == nil then parts[#parts + 1] = string.format("%s (fastest step already, %.1f s)", l.name, now) end
            elseif now >= own - 0.01 then
                parts[#parts + 1] = l.name .. " (normal already)"
            else
                target = own
                for _, s in ipairs(M.STEPS) do
                    if s > now + 0.01 and s < target then target = s end
                end
            end
            if target ~= nil then parts[#parts + 1] = setInterval(l, target) end
        else
            parts[#parts + 1] = l.name .. " (not a chairlift)"
        end
    end
    saved.save()
    stateCache = nil
    return "Chairs: " .. table.concat(parts, ", ") .. "."
end
function M.faster(query) return step(query, 1) end
function M.slower(query) return step(query, -1) end

-- Re-applies remembered intervals the game has reset (a loaded save, a rebuilt lift). Returns how many.
function M.check()
    local n = 0
    for _, l in ipairs(allLifts()) do
        local entry = F[l.map] and F[l.map][l.key]
        if entry ~= nil and math.abs(l.actor:GetDispatchIntervalSeconds() - entry.interval) > 0.05 then
            apply(l.actor, entry.interval)
            n = n + 1
        end
    end
    return n
end

-- sp lifts: every chairlift, its chairs and interval, faster ones marked.
function M.status()
    local rows = {}
    for _, l in ipairs(allLifts()) do
        if M.CHAIRLIFTS[l.type] then
            local entry = F[l.map] and F[l.map][l.key]
            rows[#rows + 1] = string.format("%s %d chairs, every %.1f s%s, %d riders this hour", l.name, chairs(l.actor),
                l.actor:GetDispatchIntervalSeconds(), entry and string.format(" (faster; own %.1f s)", entry.orig) or "",
                l.actor:GetRidersThisHour())
        end
    end
    table.sort(rows)
    if #rows == 0 then return "No chairlifts." end
    return "Chairlifts: " .. table.concat(rows, "; ")
end

-- Live values for the Stream Deck link, for the lift open in the building panel: { selected = name, interval
-- (s per chair now), own (its own), wait (estimated seconds for its queue) }; { selected, same = n } when the
-- name is shared; {} when nothing, or not a chairlift, is open. Queues walk every guest, so they are counted
-- at most every STATE_CACHE_S.
M.STATE_CACHE_S = 10
local function queues()
    if stateCache ~= nil and os.clock() - stateAt < M.STATE_CACHE_S then return stateCache end
    local queued = {}
    local gs = FindFirstOf("GuestSimulationSubsystem")
    if gs ~= nil and gs:IsValid() then
        gs.Guests:ForEach(function(_, e)
            local q = e:get().QueueLiftId
            if q ~= nil and (q.A ~= 0 or q.B ~= 0 or q.C ~= 0 or q.D ~= 0) then
                local k = idKey(q)
                queued[k] = (queued[k] or 0) + 1
            end
        end)
    end
    stateCache, stateAt = queued, os.clock()
    return queued
end

function M.state()
    local name = M.selectedName()
    if name == nil then return {} end
    local same = {}
    for _, l in ipairs(allLifts()) do if l.name == name then same[#same + 1] = l end end
    if #same == 0 then return {} end
    if #same > 1 then return { selected = name, same = #same } end
    local l = same[1]
    if not M.CHAIRLIFTS[l.type] then return {} end
    local now, own = intervals(l)
    local q = queues()[l.key] or 0
    local ok, w = pcall(function() return l.actor:GetEstimatedQueueWaitSeconds(q) end)
    return { selected = name, interval = now, own = own, wait = (ok and q > 0) and math.floor(w + 0.5) or 0 }
end

local loop = nil
function M.start()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(10000, function()
        local ok, n = pcall(M.check)
        if not ok then
            print("[SkiPanel] Faster chairs check failed: " .. tostring(n) .. "\n")
        elseif n > 0 then
            print(string.format("[SkiPanel] Faster chairs put back on %d lift(s)\n", n))
        end
    end)
end

M._find = find -- for tests

return M
