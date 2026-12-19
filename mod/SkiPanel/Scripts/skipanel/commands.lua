-- Command registry shared by hotkeys, the Unreal console and the Stream Deck link.
-- Console: "sp <command> [args]" or "skipanel <command> [args]", e.g. "sp money 100000".
local M = {}

local commands = {}
local order = {}
local log = function(message) print("[SkiPanel] " .. tostring(message) .. "\n") end

-- run(args, reply) returns a message string; reply(message) can be called later for async results.
function M.add(name, help, run)
    if commands[name] == nil then order[#order + 1] = name end
    commands[name] = { help = help, run = run }
end

-- Runs a command and returns true when it ran without an error.
function M.run(name, args, reply)
    reply = reply or log
    local cmd = commands[name]
    if cmd == nil then
        reply("Unknown command '" .. tostring(name) .. "'. Try: sp help")
        return false
    end
    local ok, result = pcall(cmd.run, args or {}, reply)
    if not ok then
        reply(name .. " failed: " .. tostring(result))
        return false
    elseif result ~= nil then
        reply(result)
    end
    return true
end

function M.exists(name) return commands[name] ~= nil end

function M.helpText()
    local lines = { "SkiPanel commands:" }
    for _, name in ipairs(order) do lines[#lines + 1] = "  sp " .. name .. " - " .. commands[name].help end
    return table.concat(lines, "\n")
end

function M.installConsole(setLog)
    if setLog then log = setLog end
    local function handler(_, params, outputDevice)
        local function reply(message)
            log(message)
            pcall(function() outputDevice:Log("[SkiPanel] " .. tostring(message)) end)
        end
        local name = params[1] or "help"
        local args = {}
        for i = 2, #params do args[#args + 1] = params[i] end
        M.run(name, args, reply)
        return true
    end
    RegisterConsoleCommandHandler("sp", handler)
    RegisterConsoleCommandHandler("skipanel", handler)
end

M.add("help", "list commands", function() return M.helpText() end)

return M
