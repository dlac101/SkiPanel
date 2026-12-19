# SkiPanel plan

## Goal
A live, in-game panel (no restart, no save editing) for cheats and resort tools. For my own use only.

## Decisions (2026-12-19)
- **Tech:** UE4SS v4 Lua mod. Panel built at runtime as UMG widgets from Lua, the same approach as MobsPanel
  (Manor Lords). No Unreal editor, no cooked Modkit widgets.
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

## Phases
0. **Setup and discovery.** Install UE4SS, dump the game's classes (CXX header dump, Lua types), and use the live
   object viewer to find where money, loans, XP, weather, grooming, staff and guests live. Record findings in
   `docs/NOTES.md`. Find the achievement/modded flag.
1. **Hotkey prototype.** Money and pay-off-loan on hotkeys, with an on-screen message. Proves the approach end to end.
2. **Features.** One Lua file per group under `Scripts/skipanel/features/`, each registering its commands with a
   shared registry so the panel and the console use the same code.
3. **Panel.** Tabbed UMG panel built from Lua (Money, Trails, Weather, Staff, Guests, Time, Settings), mouse-friendly,
   toggled with Insert (F8 is the game's "Report a bug"; UE4SS key binds don't swallow keys, so the game sees them too).
4. **Hardening.** Game build check (the game's build is in `Modkit\ModkitRelease.txt`, e.g. CL9963), `mod.ini` for
   Z's Mod Manager, self-test command, crash-safe guards.

## Phase 0 result (2026-12-19)
Done: dev bridge, Lua types, live read of every system. See `docs/NOTES.md`. Every feature has a candidate route;
the riskiest are the staff roster (UFunction arrays), forcing weather (forecast rewrite), and marking a resort modded.

## Open items
- Achievements: a UE4SS-only mod probably doesn't trip the game's modded flag. Decide whether SkiPanel should set
  it anyway (needs a save-time hook) or only warn.
- The `ModMenu` UMG library MobsPanel used is not in its repo. Find it again or write a small builder of our own.
- Check Z's Mod Manager `mod.ini` format before adding one.
