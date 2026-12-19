# Game internals notes

Findings about Ski-E-O's classes, properties and functions. Note the game build (CL number) for each finding,
because updates can move things.

## Game facts
- Engine: Unreal Engine 5.8. Exe: `SkiResortSimulator\Binaries\Win64\skieogame.exe`.
- Content: `SkiResortSimulator\Content\Paks\SkiResortSimulator-Windows.{pak,ucas,utoc}` (IoStore).
- Official Modkit in the install: `Modkit\` (Unreal editor project `SkiResortSimulator.uproject`, `CookMod.bat`,
  `GameText\<lang>\Game.po`). Release on 2026-12-19: `SkiResortSimulator-2026-12-18-1829-CL9963`.
- Achievement text (from `Game.po`): "Any cheat turns off achievements" (New Game dialog, next to "Infinite money"),
  and gameplay mods mark a resort as modded permanently.

- Key bindings: rebindable in game (Settings > Keybinds), defaults compiled in `Core/Input/KeybindCatalog.cpp`,
  not in any .ini. F8 = Report a bug. Action list: camera, building, time speeds, 9 overlays, tools, photo mode,
  pause menu, radial menu, hide icons, trail map, management menu.
- UE4SS key binds don't swallow keys. Known clashes: F8 (Report a bug), Ctrl+R (game action; UE4SS hot reload
  moved to Ctrl+Home). UE4SS's ConsoleEnablerMod opens the Unreal console on ~ and F10.

## Classes and objects
_To fill in during phase 0._
