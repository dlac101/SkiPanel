# Vendored ModMenu

`ModMenu.lua` is the in-game UMG menu library by Matthew Arvidson (MIT, see `LICENSE`), in the patched form the
Manor Lords hub panel (MLHub) uses: upstream bundle of 8018 lines plus MLHub patches 2-20 (pinned header, fixed
pixel width, chrome off, tooltips, header tab strip, label-style groups, row controls, meters, scroll lists).
Copied on 2026-12-26 from `Mods/shared/MLHub/vendor/ModMenu/ModMenu.lua` (sha256 of that file
`4ed9714d83e62b8f1b28545daefdc06bfac4ea0c599ee609fed2b0e40d1cede8`). Its module keys are `MLHub.vendor.ModMenu.*`,
so it never shares modules with another ModMenu copy in the same Lua state; SkiPanel loads it with
`require("skipanel.vendor.ModMenu.ModMenu")`.

## SkiPanel patches (marked `[SkiPanel patch n]` in the file)

1. **font donor** (2 hunks, core/umg) - `Umg.SetFontDonor(fn)`: `StyleText` copies the `FSlateFontInfo` that
   `fn(size)` returns onto the text block before it writes the size. Ski-E-O loads its fonts natively (no UFont
   asset), so the only way to use them is to copy the font struct of one of the game's own text blocks.
- **Patch 2** (2026-12-26): the root widget's shown visibility is a named constant, `Session.VIS_ROOT_SHOWN`, left at 0
  (Visible). SkiPanel flips the root between 0 and 4 itself (panel.lua, click-through loop), because a Visible
  full-screen root swallows clicks on the game's own HUD.
