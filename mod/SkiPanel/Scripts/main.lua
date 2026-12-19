-- SkiPanel entry point. A failure here must never break the game or other mods:
-- every startup step runs in its own pcall.
local function log(message) print("[SkiPanel] " .. tostring(message) .. "\n") end

local okCfg, cfg = pcall(require, "skipanel.config")
if not okCfg then
    log("Config failed to load, using defaults: " .. tostring(cfg))
    cfg = {}
end

-- Folder of this mod (…/Mods/SkiPanel), from this script's own path.
local source = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/")
local MOD_DIR = source:match("^(.*)/Scripts/[^/]+$")

-- Registers a key bind from a { key = "INS", modifiers = { "CONTROL" } } spec. Returns its label.
local function bindKey(spec, callback)
    local key = Key[spec.key or ""]
    if key == nil then error("unknown key " .. tostring(spec.key)) end
    local mods, label = {}, {}
    for _, name in ipairs(spec.modifiers or {}) do
        local mod = ModifierKey[name]
        if mod == nil then error("unknown modifier " .. tostring(name)) end
        mods[#mods + 1] = mod
        label[#label + 1] = name
    end
    label[#label + 1] = spec.key
    if #mods > 0 then RegisterKeyBind(key, mods, callback) else RegisterKeyBind(key, callback) end
    return table.concat(label, "+")
end

-- Commands (shared by hotkeys and the console: "sp help").
local okCmd, errCmd = pcall(function()
    local commands = require("skipanel.commands")
    local money = require("skipanel.features.money")

    commands.add("status", "show balance and loans", function() return money.status() end)
    commands.add("money", "add money: sp money [amount]", function(args)
        return money.addMoney(tonumber(args[1]) or cfg.add_money_amount or 100000)
    end)
    commands.add("payloans", "pay off every loan (SkiPanel covers the cost)", function(_, reply)
        return money.payOffLoans(reply)
    end)

    commands.installConsole(log)

    -- Hotkeys run on the game thread, like the console.
    for name, spec in pairs(cfg.hotkeys or {}) do
        local label = bindKey(spec, function()
            ExecuteInGameThread(function() commands.run(name, spec.args) end)
        end)
        log("Hotkey " .. label .. " -> sp " .. name)
    end
end)
if not okCmd then log("Commands failed to start: " .. tostring(errCmd)) end

-- Panel key (the panel itself comes in phase 3).
local ok, err = pcall(function()
    local label = bindKey({ key = cfg.panel_key or "INS", modifiers = cfg.panel_modifiers },
        function() log("Panel key pressed (panel not built yet).") end)
    log("Loaded. Panel key " .. label .. ". Console: sp help")
end)
if not ok then log("Failed to start: " .. tostring(err)) end

if cfg.dev_bridge == true then
    local okBridge, errBridge = pcall(function()
        if MOD_DIR == nil then error("could not work out the mod folder from " .. source) end
        require("skipanel.devbridge").start(MOD_DIR, cfg.dev_bridge_interval_ms, log)
    end)
    if not okBridge then log("Dev bridge failed to start: " .. tostring(errBridge)) end
end
