# Handoff (2026-12-19, end of day)

## Where things stand
- SkiPanel is a UE4SS 4 Lua mod (`mod/SkiPanel`, junctioned into the game's `ue4ss\Mods`). All game features live in
  `Scripts/skipanel/features/*.lua` and are registered as `sp <command>` in `Scripts/main.lua`
  (`commands.lua` is the registry; `commands.run(name, args, reply)` runs one on the game thread).
- There is **no in-game panel** by the user's choice (keeps the screen clear). Control is a Stream Deck XL profile
  **"Ski-E-O"** (profile id `53f6f32f-bb0c-4c00-870a-344dcdf5486d`, page layer `cd3c73d0-991e-40f5-be74-214b4a704092`,
  device `@(1)[4057/108/CL10K1A01146]`), auto-switching when `skieogame.exe` is in front.
- Each of the 23 buttons is the built-in Elgato **Hotkey** action sending Ctrl/Shift/Alt + F13–F22. SkiPanel maps
  each combo to an `sp` command in `hotkeys` in `Scripts/skipanel/config.lua`. Button map: README "Stream Deck".
  Row colours come from `streamdeck/icons/*.svg`; titles are vertically centred, 12 px, white.
- `docs/NOTES.md` records what was verified live; `docs/PLAN.md` the decisions.
- Git: `main`, last commit `e78812a` plus this handoff. Not pushed (user said "Not now"; GitHub is behind).

## Verified in game today
Money, pay loans, XP/level up, weather (forecast rewrite; snow and blizzard hold -8 °C until they end, because warm
"Snowing" falls as rain), temperature hold, trails open/close/mark groomed, speed, guest stats, the deck itself
(+$100K, Hold 10 °F, Snow).

## Not verified yet
- **Staff buttons** (Tireless, No breakdowns, Staff XP x10): the save is in summer and every staff member is
  furloughed, so there was nothing to measure. Retest in winter. Method that works without risky UFunction arrays:
  open the game's Staff menu and read `FindFirstOf("StaffManagementMenuWidget").RosterRows[i].StaminaMeter.Percent`
  and `.StatusText` (only live while the menu is open). At 1x, one game hour is about 100 real seconds.
  Normal decay is 3.33 per hour on a 0-100 scale, so watch for 3+ game hours.
- Hold 35 °F, Cheer guests (writing guest happiness may be overwritten by the guest sim), Speed 20x hold.
- Whether "Mark groomed" grooms the snow or only sets the flag.

## Next: Stream Deck plugin (started as its own session)
Replace one-way keystrokes with a custom Stream Deck plugin that talks to SkiPanel directly, so keys can show live
values (balance, loans, weather and temperature, level/XP, held states) and work without the game focused.
Open questions for that session: transport between plugin and SkiPanel (the dev bridge is file polling at 500 ms;
UE4SS Lua has no sockets, so likely a separate command/state file pair or a small UE4SS C++ helper); keeping
F-key binds as a fallback; security (anything that can write the command file can drive the game, as with the
dev bridge).

## Working rules (from the user)
- Never change game speed without asking. Ask before live tests that noticeably change the resort.
- `tools\reload-skipanel.ps1` restarts SkiPanel in game (no Ctrl+Home needed) but drops any held temperature or
  speed: tell the user when you restart it.
- No Claude attribution in commits. Use `bun`/`bunx`, never npm/npx.
