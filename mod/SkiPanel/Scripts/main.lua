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
    local keyName = cfg.panel_key or "F8"
    local key = Key[keyName]
    if key == nil then error("unknown panel_key " .. tostring(keyName)) end
    RegisterKeyBind(key, function()
        log("Panel key pressed (panel not built yet).")
    end)
    log("Loaded. Press " .. keyName .. " in game.")
end)
if not ok then log("Failed to start: " .. tostring(err)) end
