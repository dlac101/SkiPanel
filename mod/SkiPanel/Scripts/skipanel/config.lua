-- SkiPanel settings. Edit, then press Ctrl+Home in game to reload mods.
return {
    -- Stream Deck plugin link (streamdeck/plugin): SkiPanel writes live values to state.json and runs the sp
    -- commands the plugin queues in commands.txt. Only sp commands, never Lua, so it is safe to leave on.
    -- The folder defaults to %LOCALAPPDATA%\SkiPanel\link (the plugin creates it); set a path to change it.
    stream_deck_link = true,
    stream_deck_link_dir = nil,
    stream_deck_link_interval_ms = 200, -- how often queued commands are picked up
    stream_deck_link_state_ms = 1000, -- how often live values are written

    -- In-game panel: a drawer on the right with every function. panel_key is an Unreal key name ("F9", "F7",
    -- "Insert"); avoid F8 (the game's "Report a bug") and F10 (the console). panel_screen_tab is the small
    -- "SkiPanel" tab on screen that opens it with a click.
    panel = true,
    panel_key = "F9",
    panel_screen_tab = true,
    -- Text size in the panel when you have not used its Smaller / Larger buttons yet: 1 is normal, 0.6 the
    -- smallest, 1.6 the largest. The drawer grows with it. The buttons' choice is remembered and wins.
    panel_text_size = 1,

    -- Key bindings. Each entry runs "sp <cmd> <args...>", the same as typing it in the console (~).
    -- key: a UE4SS Key name; modifiers: any of "CONTROL", "SHIFT", "ALT".
    -- Fallback for the Stream Deck plugin: the keyboard-only Hotkey version of the "Ski-E-O" profile sent these
    -- keys, and they still work while the game has focus. F13-F24 don't exist on normal keyboards and the game
    -- doesn't use them; every bind has a modifier so a plain F-key never triggers two commands.
    hotkeys = {
        -- Keyboard shortcuts
        { key = "INS", modifiers = { "CONTROL" }, cmd = "money" },                     -- Ctrl+Insert
        { key = "INS", modifiers = { "SHIFT" }, cmd = "payloans" },                    -- Shift+Insert

        -- Stream Deck row 1: money and reputation
        { key = "F13", modifiers = { "CONTROL" }, cmd = "money", args = { "100000" } },
        { key = "F14", modifiers = { "CONTROL" }, cmd = "money", args = { "1000000" } },
        { key = "F15", modifiers = { "CONTROL" }, cmd = "payloans" },
        { key = "F16", modifiers = { "CONTROL" }, cmd = "xp", args = { "1000" } },
        { key = "F17", modifiers = { "CONTROL" }, cmd = "levelup" },
        { key = "F18", modifiers = { "CONTROL" }, cmd = "almostlevel" },

        -- Stream Deck row 2: weather and temperature
        { key = "F19", modifiers = { "CONTROL" }, cmd = "weather", args = { "sunny", "6" } },
        { key = "F20", modifiers = { "CONTROL" }, cmd = "weather", args = { "cloudy", "6" } },
        { key = "F21", modifiers = { "CONTROL" }, cmd = "weather", args = { "snow", "6" } },
        { key = "F22", modifiers = { "CONTROL" }, cmd = "blizzard", args = { "6" } },
        { key = "F13", modifiers = { "ALT" }, cmd = "temp", args = { "10F", "hold" } },
        { key = "F14", modifiers = { "ALT" }, cmd = "temp", args = { "35F", "hold" } },
        { key = "F13", modifiers = { "SHIFT" }, cmd = "temp", args = { "off" } },

        -- Stream Deck row 3: trails and staff
        { key = "F14", modifiers = { "SHIFT" }, cmd = "trails", args = { "open" } },
        { key = "F15", modifiers = { "SHIFT" }, cmd = "trails", args = { "close" } },
        { key = "F16", modifiers = { "SHIFT" }, cmd = "trails", args = { "groom" } },
        { key = "F17", modifiers = { "SHIFT" }, cmd = "staff", args = { "tireless", "on" } },
        { key = "F18", modifiers = { "SHIFT" }, cmd = "staff", args = { "tireless", "off" } },
        { key = "F19", modifiers = { "SHIFT" }, cmd = "staff", args = { "nobreakdowns", "on" } },
        { key = "F20", modifiers = { "SHIFT" }, cmd = "staff", args = { "xp", "10" } },

        -- Stream Deck row 4: time and guests
        { key = "F21", modifiers = { "SHIFT" }, cmd = "speed", args = { "20", "hold" } },
        { key = "F22", modifiers = { "SHIFT" }, cmd = "speed", args = { "off" } },
        { key = "F15", modifiers = { "ALT" }, cmd = "guests", args = { "cheer" } },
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
