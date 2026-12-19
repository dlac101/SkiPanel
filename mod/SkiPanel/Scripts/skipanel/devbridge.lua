-- Development bridge: runs Lua dropped into <mod>/bridge/in.lua on the game thread and
-- writes the result to <mod>/bridge/out.txt. Used by tools/run-in-game.ps1.
-- Only starts when config.dev_bridge is true. Never ship it turned on.
local M = {}

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local function writeAll(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

local function runChunk(code)
    local lines = {}
    local function out(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        lines[#lines + 1] = table.concat(parts, "\t")
    end
    local env = setmetatable({ out = out }, { __index = _G })
    local fn, err = load(code, "=bridge", "t", env)
    local ok, res
    local started = os.clock()
    if fn then ok, res = pcall(fn) else ok, res = false, err end
    if res ~= nil then lines[#lines + 1] = (ok and "return: " or "error: ") .. tostring(res) end
    return ok, lines, os.clock() - started
end

function M.start(modDir, intervalMs, log)
    local dir = modDir .. "/bridge"
    local inPath, outPath, tmpPath = dir .. "/in.lua", dir .. "/out.txt", dir .. "/out.tmp"
    LoopInGameThreadWithDelay(intervalMs or 500, function()
        local code = readAll(inPath)
        if code == nil or code == "" then return end
        os.remove(inPath)
        local id = code:match("^%-%-%s*id:%s*(%S+)") or "?"
        local ok, lines, seconds = runChunk(code)
        local head = string.format("id: %s\nok: %s\nseconds: %.3f\n", id, tostring(ok), seconds)
        writeAll(tmpPath, head .. table.concat(lines, "\n") .. "\n")
        os.remove(outPath)
        os.rename(tmpPath, outPath)
    end)
    log("Dev bridge watching " .. dir)
end

return M
