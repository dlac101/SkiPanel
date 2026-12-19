-- Stream Deck link: a narrow file channel between SkiPanel and the SkiPanel Stream Deck plugin
-- (streamdeck/plugin). UE4SS Lua has no sockets, so the two sides exchange two small files in one folder
-- (default %LOCALAPPDATA%\SkiPanel\link, which the plugin creates):
--
--   state.json    SkiPanel writes the resort's live values about once a second (to state.tmp, then renamed),
--                 plus the id of the last command it ran and the replies to recent commands.
--   commands.txt  The plugin rewrites this file with queued commands, one per line: "<id>\t<command> [args]".
--                 Ids only grow. SkiPanel runs each new id once, in order; the plugin drops lines SkiPanel has run.
--
-- Only registered "sp" commands can run this way, never Lua, so it is safe to leave on in normal play (unlike the
-- dev bridge). Lines already in the file when SkiPanel starts are skipped, so nothing old runs after a reload or
-- when the game starts. Anything that can write the file can press any SkiPanel button, as keystrokes can.
local commands = require("skipanel.commands")
local game = require("skipanel.game")

local M = {}

local VERSION = 1
local MAX_FILE_BYTES = 64 * 1024
local MAX_PER_TICK = 20
local MAX_RESULTS = 10

-- JSON ----------------------------------------------------------------------

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function encode(value)
    local kind = type(value)
    if kind == "nil" then return "null" end
    if kind == "boolean" then return tostring(value) end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return "null" end
        if math.type(value) == "integer" then return tostring(value) end
        return string.format("%.14g", value)
    end
    if kind == "string" then
        return '"' .. value:gsub('[%c"\\]', function(c)
            return escapes[c] or string.format("\\u%04x", c:byte())
        end) .. '"'
    end
    if kind == "table" then
        local parts = {}
        if #value > 0 then
            for i = 1, #value do parts[i] = encode(value[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for k in pairs(value) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        for _, k in ipairs(keys) do parts[#parts + 1] = encode(k) .. ":" .. encode(value[k]) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return encode(tostring(value))
end
M.encode = encode

-- Files ---------------------------------------------------------------------

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(MAX_FILE_BYTES)
    f:close()
    return s
end

-- Writes through a temporary file and a rename, so the plugin never reads half a file.
local function writeAtomic(path, tmpPath, text)
    local f = io.open(tmpPath, "wb")
    if not f then return false end
    f:write(text)
    f:close()
    os.remove(path)
    return os.rename(tmpPath, path) ~= nil
end

-- Commands --------------------------------------------------------------------

-- Parses commands.txt into { { id = n, name = "money", args = { "100000" } }, ... } sorted by id.
local function parse(text)
    local list = {}
    -- A file written by another tool (PowerShell 5.1's -Encoding utf8, Notepad) may start with a UTF-8 BOM.
    text = (text or ""):gsub("^\239\187\191", "")
    for line in text:gmatch("[^\r\n]+") do
        local id, command = line:match("^(%d+)\t(.+)$")
        id = math.tointeger(tonumber(id))
        if id ~= nil then
            local words = {}
            for word in command:gmatch("%S+") do words[#words + 1] = word end
            if words[1] == "sp" or words[1] == "skipanel" then table.remove(words, 1) end
            if #words > 0 then
                local name = table.remove(words, 1):lower()
                list[#list + 1] = { id = id, name = name, args = words, text = command }
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Live state --------------------------------------------------------------------

local function collect(features, results, lastId, startedAt)
    local state = {
        v = VERSION,
        time = os.time(),
        started = startedAt,
        lastId = lastId,
        results = results,
        loaded = game.get("EconomySubsystem") ~= nil,
    }
    if state.loaded then
        for name, read in pairs(features) do
            local ok, value = pcall(read)
            if ok then state[name] = value end
        end
    end
    return state
end

-- Start -----------------------------------------------------------------------------

-- features: { money = fn, ... } returning tables for state.json. options: dir, interval_ms, state_every.
function M.start(features, options, log)
    local base = options.dir
    if base == nil or base == "" then
        local appData = os.getenv("LOCALAPPDATA")
        if appData == nil then error("LOCALAPPDATA is not set; set stream_deck_link_dir in config.lua") end
        base = appData .. "/SkiPanel/link"
    end
    local statePath, tmpPath = base .. "/state.json", base .. "/state.tmp"
    local commandsPath = base .. "/commands.txt"
    local interval = options.interval_ms or 200
    local stateEvery = math.max(1, math.floor((options.state_every_ms or 1000) / interval + 0.5))

    -- Skip whatever is queued already.
    local lastId = 0
    for _, entry in ipairs(parse(readAll(commandsPath))) do lastId = math.max(lastId, entry.id) end
    local startedAt = os.time()
    local results = {}
    local tick, dirty, warned = 0, true, false

    -- The result record of a command, created on first use. Keeps the latest reply (some commands reply again
    -- later, e.g. payloans).
    local function record(entry)
        for _, r in ipairs(results) do
            if r.id == entry.id then return r end
        end
        local r = { id = entry.id, cmd = entry.text, text = "" }
        table.insert(results, r)
        while #results > MAX_RESULTS do table.remove(results, 1) end
        return r
    end

    LoopInGameThreadWithDelay(interval, function()
        tick = tick + 1
        local text = readAll(commandsPath)
        if text ~= nil then
            local ran = 0
            for _, entry in ipairs(parse(text)) do
                if entry.id > lastId and ran < MAX_PER_TICK then
                    lastId = entry.id
                    ran = ran + 1
                    local ok = commands.run(entry.name, entry.args, function(message)
                        log(message)
                        record(entry).text = tostring(message)
                        dirty = true
                    end)
                    record(entry).ok = ok
                    dirty = true
                end
            end
        end
        if dirty or tick % stateEvery == 0 then
            dirty = false
            local ok, err = pcall(function()
                local wrote = writeAtomic(statePath, tmpPath, encode(collect(features, results, lastId, startedAt)))
                if not wrote and not warned then
                    warned = true
                    log("Stream Deck link: can't write " .. statePath .. " (the plugin creates this folder; is it installed?)")
                elseif wrote and warned then
                    warned = false
                    log("Stream Deck link: writing " .. statePath)
                end
            end)
            if not ok then log("Stream Deck link state failed: " .. tostring(err)) end
        end
    end)
    log("Stream Deck link on: " .. base)
end

return M
