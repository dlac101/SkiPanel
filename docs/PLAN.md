# SkiPanel plan

## Goal
Live cheats and resort tools (no restart, no save editing), driven from an in-game panel or a Stream Deck. For my own use now; sharing it is planned (packaging not done).

## Decisions (2026-12-19)
- **Tech:** UE4SS v4 Lua mod. No Unreal editor, no cooked Modkit widgets.
- **Controls (changed 2026-12-19):** no in-game panel, to keep the screen clear. A Stream Deck XL profile sends
  Ctrl/Shift + F13–F24 to the game and SkiPanel maps each combo to an `sp` command. Upgrade path if live readouts
  (balance, weather) are wanted on the keys: a custom Stream Deck plugin that talks to SkiPanel directly.
- **In-game panel (2026-12-26, reverses "no in-game panel"):** a second way in, for players without a Stream Deck; the
  deck stays. Chosen by the user: a drawer on the right edge with two tabs (Mountain, Business) and one titled section
  per kind of function; opened with F9 or a small "SkiPanel" tab on screen; plain words, details in tooltips; colours
  and fonts from the game. Built as runtime UMG from Lua on the ModMenu library (as the Manor Lords panel), not ImGui
  (developer look, own window) and not a cooked Modkit widget (needs the Unreal editor and a pak per game build).
  Audience: the user now, sharing later; packaging (install without `tools\dev-link.ps1`, dev bridge off, the
  achievements question) is a later session.
- **Plugin transport (2026-12-19):** UE4SS Lua has no sockets and a C++ helper would be a second build to maintain,
  so the plugin and SkiPanel share two files in `%LOCALAPPDATA%\SkiPanel\link`: SkiPanel writes `state.json` about
  once a second (temp file + rename) and polls `commands.txt` every 200 ms for `<id>\t<sp command>` lines. Ids are the
  plugin's clock in ms, so they keep growing across restarts; SkiPanel runs each new id once and reports `lastId` and
  recent replies in `state.json`, and lines already there when SkiPanel starts are skipped. Separate from the dev
  bridge and limited to registered `sp` commands (no Lua), so it stays on in normal play. The plugin creates the
  folder; SkiPanel only writes into it, so nothing appears on disk without the plugin. Cost: up to ~200 ms latency
  and a small file read on the game thread 5 times a second. The F-key binds stay as a fallback.
- **Plugin build:** Bun (`bun build`, `bun test`), no Node or rollup. Stream Deck runs it on its bundled Node 24.
- **Loaders:** plain UE4SS mod (`ue4ss\Mods\SkiPanel`). This also works under the Ski-E-O Mod Loader. Add a
  `mod.ini` later so Z's Mod Manager can load it too (format still to check). If Z's manager gets installed, let it
  own UE4SS rather than mixing setups.
- **Achievements:** the game already marks a resort as modded forever when gameplay mods are on, and its New Game
  cheat options turn achievements off. SkiPanel follows the same rule:
  - In a resort that can still earn achievements, the first cheat asks once ("this resort will be marked as modded").
    On yes, set the game's own modded/cheat flag so it behaves like the built-in cheats.
  - Sandbox resorts and resorts started with cheats skip the question.
  - Still to find out: whether the game notices a UE4SS script mod on its own.

## Features (v1)
| Group | Features |
| --- | --- |
| Money | Add money (+10k, +100k, custom), set money, pay off all loans, freeze money |
| Progress | Add XP, level up now (and "1 XP from next level") |
| Trails | Groom all trails now, top up snow depth, open or close all trails |
| Weather | Start snowfall or a blizzard now, set temperature, edit the forecast |
| Staff | Refill stamina for everyone, set wages, promote, hiring limits |
| Guests | Max happiness, budget multiplier |
| Time | Extra speeds, skip a day, skip to winter |

Status (2026-12-19): everything above is built except:
- **Dropped:** skip a day (the game's fast-forward does it), skip to winter (the game has it).
- **Instead:** "top up snow depth" became snowmaking controls (snow depth is GPU textures; snowblowers can be
  started, made free and boosted); "refill stamina" became faster recovery (the roster isn't safely readable).
- **Added beyond v1 (2026-12-19):** powder day, more guests, marketing campaigns (free launch, reuse, extend),
  ticket prices.
- **Not yet:** promotions (needs `GetRoster`, a UFunction array: test carefully with the user present), editing
  the forecast beyond the current "weather now for N hours".

## Phases
0. **Setup and discovery.** Install UE4SS, dump the game's classes (CXX header dump, Lua types), and use the live
   object viewer to find where money, loans, XP, weather, grooming, staff and guests live. Record findings in
   `docs/NOTES.md`. Find the achievement/modded flag.
1. **Hotkey prototype.** Money and pay-off-loan on hotkeys, with an on-screen message. Proves the approach end to end.
2. **Features.** One Lua file per group under `Scripts/skipanel/features/`, each registering its commands with a
   shared registry so the panel and the console use the same code.
3c. **In-game panel (2026-12-26).** `skipanel/panel.lua` on the vendored ModMenu library; see README "In-game panel".
3. **Stream Deck (done 2026-12-19).** 23 buttons in 4 colour-coded rows; replaces the planned UMG panel.
   **3b. Stream Deck plugin (done 2026-12-19, tested live).** Custom plugin (`streamdeck/plugin`) instead of
   Hotkey keys: commands work with the game in the background, and keys show live values and held states.
4. **Hardening.** Game build check (the game's build is in `Modkit\ModkitRelease.txt`, e.g. CL9963), `mod.ini` for
   Z's Mod Manager, self-test command, crash-safe guards.

## Phase 0 result (2026-12-19)
Done: dev bridge, Lua types, live read of every system. See `docs/NOTES.md`. Every feature has a candidate route;
the riskiest are the staff roster (UFunction arrays), forcing weather (forecast rewrite), and marking a resort modded.

## Open items
- Achievements: a UE4SS-only mod probably doesn't trip the game's modded flag. Decide whether SkiPanel should set
  it anyway (needs a save-time hook) or only warn.
- Check Z's Mod Manager `mod.ini` format before adding one.
