-- SkiPanel settings. Edit, then press Ctrl+R in game to reload mods.
return {
    -- Key that opens and closes the panel: a UE4SS Key name ("INS", "HOME", "F10", ...).
    -- The game still sees the key too, so pick one the game doesn't use.
    -- F8 is the game's "Report a bug".
    panel_key = "INS",

    -- Optional modifiers held with panel_key: any of "CONTROL", "SHIFT", "ALT".
    -- Example: { "CONTROL" } makes it Ctrl+Insert.
    panel_modifiers = {},

    -- Ask once before the first cheat in a resort that can still earn achievements.
    confirm_before_cheats = true,

    -- Extra log lines in ue4ss\UE4SS.log.
    debug = false,
}
