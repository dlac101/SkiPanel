# SkiPanel

A personal in-game cheat and tools panel for **Ski-E-O! Ski Resort Tycoon** (Steam, Unreal Engine 5.8),
built as a UE4SS Lua mod. Not published; for my own play.

Status: **phase 0** (setup and finding the game's internals). Nothing works in game yet.
See [docs/PLAN.md](docs/PLAN.md) for features, phases and decisions.

## Layout
| Path | Purpose |
| --- | --- |
| `mod/SkiPanel/` | The UE4SS mod folder itself (`enabled.txt`, `Scripts/`) |
| `docs/PLAN.md` | Feature list, phases, achievement policy, loader decision |
| `docs/NOTES.md` | What we learn about the game's classes, properties and functions |
| `tools/dev-link.ps1` | Links `mod/SkiPanel` into the game's `ue4ss\Mods` folder for development |

## Install (development)
1. Install UE4SS v4.0.0+ into `SkiResortSimulator\Binaries\Win64` (next to `skieogame.exe`).
2. Run `tools\dev-link.ps1` once. It makes `ue4ss\Mods\SkiPanel` point at this repo's `mod\SkiPanel`.
3. Start the game and load a resort. **F8** toggles the panel (`panel_key` in `Scripts/skipanel/config.lua`).

## Rules this code follows
Carried over from MobsPanel (Manor Lords), where each one was learned from a crash:
- Only game-thread timers (`LoopInGameThreadWithDelay` / `ExecuteInGameThreadWithDelay`). Never `LoopAsync` / `ExecuteWithDelay`.
- Never read the items of an array returned by a UFunction; read the array property instead.
- Every startup step runs in its own `pcall`, so one failure never breaks the rest or other mods.
