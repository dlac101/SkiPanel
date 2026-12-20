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

-- Lifts matching `query`: "all" = every chairlift; else a name (exact, then part of one). A name that two
-- lifts share is refused, as for trails.
local function find(query)
    local q = plain(query)
    if q == "" then error("which lift? a name or all, e.g. sp lifts fast nova") end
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

-- The fastest interval set on any chairlift of this map, or nil.
local function currentStep()
    local best = nil
    for _, l in ipairs(allLifts()) do
        local entry = F[l.map] and F[l.map][l.key]
        if entry ~= nil and (best == nil or entry.interval < best) then best = entry.interval end
    end
    return best
end

-- sp lifts faster / slower: every chairlift one step along M.STEPS; slower from the first step is normal.
function M.faster()
    local now = currentStep()
    -- Chairlifts still slower than the current step (left out, or added since) catch up first.
    if now ~= nil then
        for _, l in ipairs(allLifts()) do
            if M.CHAIRLIFTS[l.type] then
                local entry = F[l.map] and F[l.map][l.key]
                local at = entry and entry.interval or ownInterval(l.type) or l.actor:GetDispatchIntervalSeconds()
                if at > now + 0.01 then return M.fast("all", now) end
            end
        end
    end
    local nextStep = nil
    for _, s in ipairs(M.STEPS) do
        if now == nil or s < now - 0.01 then nextStep = s; break end
    end
    if nextStep == nil then return string.format("Chairs are at the fastest step already (one every %.1f s).", now) end
    return M.fast("all", nextStep)
end

function M.slower()
    local now = currentStep()
    if now == nil then return "Chairs are normal already." end
    local prev = nil
    for _, s in ipairs(M.STEPS) do
        if s > now + 0.01 then prev = s end
    end
    if prev == nil then return M.normal("all") end
    local parts = {}
    for _, l in ipairs(allLifts()) do
        local entry = F[l.map] and F[l.map][l.key]
        if entry ~= nil and entry.interval < prev - 0.01 then
            local before = chairs(l.actor)
            if prev >= entry.orig - 0.01 then
                apply(l.actor, entry.orig) -- the step reached its own interval: normal again
                F[l.map][l.key] = nil
            else
                apply(l.actor, prev)
                entry.interval = prev
            end
            parts[#parts + 1] = string.format("%s %d -> %d chairs", l.name, before, chairs(l.actor))
        end
    end
    saved.save()
    stateCache = nil
    return string.format("Chairs one every %.1f s: %s.", prev, table.concat(parts, ", "))
end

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

-- Live values for the Stream Deck link: { faster = lifts with faster chairs, slower = chairlifts that could
-- still get them, step = the fastest interval set (nil = none), wait = the longest estimated lift wait in seconds, waitLift = its name }. Counting queues
-- walks every guest, so it is cached for STATE_CACHE_S.
M.STATE_CACHE_S = 10
function M.state()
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
    local s = { faster = 0, slower = 0, wait = 0, step = currentStep() }
    for _, l in ipairs(allLifts()) do
        if M.CHAIRLIFTS[l.type] then
            if F[l.map] and F[l.map][l.key] then
                s.faster = s.faster + 1
            elseif (ownInterval(l.type) or l.actor:GetDispatchIntervalSeconds()) > M.FAST_INTERVAL_S + 0.01 then
                s.slower = s.slower + 1
            end
        end
        local q = queued[l.key] or 0
        if q > 0 then
            local ok, w = pcall(function() return l.actor:GetEstimatedQueueWaitSeconds(q) end)
            if ok and w > s.wait then s.wait, s.waitLift = math.floor(w + 0.5), l.name end
        end
    end
    stateCache, stateAt = s, os.clock()
    return s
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
