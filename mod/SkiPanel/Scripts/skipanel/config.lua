-- SkiPanel settings. Edit, then press Ctrl+R in game to reload mods.
return {
    -- Key that opens and closes the panel: a UE4SS Key name ("INS", "HOME", "F10", ...).
    -- The game still sees the key too, so pick one the game doesn't use.
    -- F8 is the game's "Report a bug".
    panel_key = "INS",

    -- Optional modifiers held with panel_key: any of "CONTROL", "SHIFT", "ALT".
    -- Example: { "CONTROL" } makes it Ctrl+Insert.
    panel_modifiers = {},

    -- Hotkeys for commands until the panel exists. Each runs "sp <name>".
    -- key: a UE4SS Key name; modifiers: any of "CONTROL", "SHIFT", "ALT"; args: command arguments.
    hotkeys = {
        money = { key = "INS", modifiers = { "CONTROL" } },     -- Ctrl+Insert: add add_money_amount
        payloans = { key = "INS", modifiers = { "SHIFT" } },    -- Shift+Insert: pay off every loan
    },

    -- Amount "sp money" adds when no amount is given.
    add_money_amount = 100000,

    -- Ask once before the first cheat in a resort that can still earn achievements.
    confirm_before_cheats = true,

    -- Extra log lines in ue4ss\UE4SS.log.
    debug = false,

    -- Development only: run Lua from <mod>\bridge\in.lua (see tools\run-in-game.ps1).
    -- Anything that can write that file can run code in the game, so keep this off in normal play.
    dev_bridge = true,
    dev_bridge_interval_ms = 500,
}
