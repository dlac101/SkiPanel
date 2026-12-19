-- SkiPanel entry point. A failure here must never break the game or other mods:
-- every startup step runs in its own pcall.
local function log(message) print("[SkiPanel] " .. tostring(message) .. "\n") end

local okCfg, cfg = pcall(require, "skipanel.config")
if not okCfg then
    log("Config failed to load, using defaults: " .. tostring(cfg))
    cfg = {}
end

-- Phase 0 placeholder: prove the mod loads and the hotkey works.
local ok, err = pcall(function()
    local keyName = cfg.panel_key or "INS"
    local key = Key[keyName]
    if key == nil then error("unknown panel_key " .. tostring(keyName)) end

    local mods, label = {}, {}
    for _, name in ipairs(cfg.panel_modifiers or {}) do
        local mod = ModifierKey[name]
        if mod == nil then error("unknown panel_modifiers entry " .. tostring(name)) end
        table.insert(mods, mod)
        table.insert(label, name)
    end
    table.insert(label, keyName)

    local function onPanelKey() log("Panel key pressed (panel not built yet).") end
    if #mods > 0 then RegisterKeyBind(key, mods, onPanelKey) else RegisterKeyBind(key, onPanelKey) end
    log("Loaded. Press " .. table.concat(label, "+") .. " in game.")
end)
if not ok then log("Failed to start: " .. tostring(err)) end
