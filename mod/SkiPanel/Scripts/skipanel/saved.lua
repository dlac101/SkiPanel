-- Remembers, across SkiPanel reloads, the game's own values that SkiPanel changed (staff settings, snowblower
-- cost and rate, the guest cap) and what SkiPanel has switched on (temperature hold, money freeze, snowmaking).
-- Without it a reload forgets the originals, so "off" can't put them back and a boost pressed again stacks.
--
-- File: <mod folder>/saved.lua, a Lua table rewritten after every change. It is tagged with this game run's
-- id, the GameEngine object's address, which is new every time the game starts. A reload in the same run uses
-- the file; after a game restart SkiPanel's changes are gone from the game anyway, so an old file is ignored
-- and replaced. Each feature module keeps its remembered values in its own section: saved.get("staff").
-- saved.lasting(name) is for values that belong to the player's save rather than to this game run (trail
-- hours SkiPanel wrote with SetTrailHours): those sections are kept across game restarts.
-- Game speed holds are not kept: SkiPanel only changes speed when the player asks.
local M = {}

local path, tmpPath = nil, nil
local sections = {}
local lastingSections = {}
local runId = nil

-- This game run's id, or nil before the engine exists.
local function currentRun()
    local ok, engine = pcall(FindFirstOf, "GameEngine")
    if ok and engine ~= nil and engine:IsValid() then return tostring(engine:GetAddress()) end
    return nil
end

-- Lua source for a value: numbers, strings, booleans and tables of them. Floats keep a decimal point so they
-- come back as floats.
local function serialize(value, out)
    local t = type(value)
    if t == "number" then
        if math.type(value) == "integer" then
            out[#out + 1] = tostring(value)
        elseif value ~= value or value == math.huge or value == -math.huge then
            out[#out + 1] = "nil"
        else
            local s = string.format("%.17g", value)
            if not s:find("[%.eE]") then s = s .. ".0" end
            out[#out + 1] = s
        end
    elseif t == "string" then
        out[#out + 1] = string.format("%q", value)
    elseif t == "boolean" then
        out[#out + 1] = tostring(value)
    elseif t == "table" then
        local keys = {}
        for k in pairs(value) do
            if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            out[#out + 1] = "["
            serialize(k, out)
            out[#out + 1] = "]="
            serialize(value[k], out)
            out[#out + 1] = ","
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "nil"
    end
end

function M.encode(value)
    local out = {}
    serialize(value, out)
    return table.concat(out)
end

-- Reads <dir>/saved.lua. Returns true when it belongs to this game run (a reload), false otherwise.
-- Call before any feature module asks for its section.
function M.open(dir)
    path, tmpPath = dir .. "/saved.lua", dir .. "/saved.lua.tmp"
    sections, lastingSections, runId = {}, {}, currentRun()
    local f = io.open(path, "rb")
    if not f then return false end
    local text = f:read("a")
    f:close()
    local chunk = load(text, "saved.lua", "t", {})
    if chunk == nil then return false end
    local ok, data = pcall(chunk)
    if not ok or type(data) ~= "table" then return false end
    if type(data.lasting) == "table" then lastingSections = data.lasting end
    if type(data.sections) ~= "table" then return false end
    if runId == nil or data.run ~= runId then return false end
    sections = data.sections
    return true
end

-- The remembered values of one feature (a table the feature changes and then calls save()).
function M.get(name)
    local section = sections[name]
    if type(section) ~= "table" then
        section = {}
        sections[name] = section
    end
    return section
end

-- Remembered values that survive game restarts too (see the top of this file).
function M.lasting(name)
    local section = lastingSections[name]
    if type(section) ~= "table" then
        section = {}
        lastingSections[name] = section
    end
    return section
end

-- Names of the sections that hold something, for the log.
function M.names()
    local list = {}
    for name, section in pairs(sections) do
        if type(section) == "table" and next(section) ~= nil then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

-- Writes every section to the file (through a temporary file and a rename). Never raises.
function M.save()
    if path == nil then return false end
    runId = runId or currentRun()
    local ok = pcall(function()
        local f = assert(io.open(tmpPath, "wb"))
        f:write("-- SkiPanel: remembered across reloads (see Scripts/skipanel/saved.lua). Safe to delete.\nreturn ")
        -- Without a run id (no engine yet) the run sections can't be matched later, so only lasting ones count.
        f:write(M.encode({ run = runId, sections = runId and sections or {}, lasting = lastingSections }))
        f:write("\n")
        f:close()
        os.remove(path)
        assert(os.rename(tmpPath, path))
    end)
    return ok
end

return M
