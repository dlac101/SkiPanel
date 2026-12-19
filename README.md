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
3. Start the game and load a resort. **Insert** toggles the panel (`panel_key` / `panel_modifiers` in
   `Scripts/skipanel/config.lua`). Avoid F8: it is the game's "Report a bug". **Ctrl+Home** reloads mods after an edit
   (set `HotReloadKey = HOME` in `ue4ss\UE4SS-settings.ini`; the default Ctrl+R clashes with the game).
   Until the panel exists, SkiPanel's output appears only in the UE4SS console window and `ue4ss\UE4SS.log`.

## Use (phases 1–2)
| Key / console | Does | Tested in game |
| --- | --- | --- |
| **Ctrl+Insert** / `sp money [amount]` | Add money (default `add_money_amount`, $100,000) | Yes |
| **Shift+Insert** / `sp payloans` | Pay off every loan; SkiPanel adds the money first, so it's free | Calls yes, command no |
| `sp xp <n>` / `sp levelup` / `sp almostlevel` | Reputation XP, next level, or 1 XP short of it | Calls yes, command no |
| `sp weather <sunny\|cloudy\|snow\|blizzard> [hours]`, `sp blizzard [hours]` | Change the weather now, for N game hours (default 6) | Calls yes, command no |
| `sp temp <20F\|-5C> [hold]`, `sp temp off` | Set the temperature, optionally holding it | Write yes, hold no |
| `sp trails <open\|close\|groom\|ungroom>` | All trails at once (bowls can't be groomed) | Open/close/flag yes |
| `sp staff tireless\|nobreakdowns [on\|off]`, `sp staff xp <x>`, `sp staff wages <x>` | Session-only staff tuning | No |
| `sp speed <rate> [hold]`, `sp speed off` | Game speed beyond the normal presets | Rate yes, hold no |
| `sp guests`, `sp guests cheer [happiness 0-1] [budget]` | Guest stats, cheer everyone up | Read only |
| `sp status` | Everything at a glance | Yes |
| `sp help` | List commands | Yes |

"Calls yes" means the underlying game call was tested live; the `sp` command wrapper hasn't been run yet.
Instant grooming isn't possible from Lua (see `docs/NOTES.md`); `groom` only marks trails groomed.

Open the Unreal console with **~** (or F10) to type `sp` commands. Hotkeys live in `config.lua` → `hotkeys`.

## Rules this code follows
Carried over from MobsPanel (Manor Lords), where each one was learned from a crash:
- Only game-thread timers (`LoopInGameThreadWithDelay` / `ExecuteInGameThreadWithDelay`). Never `LoopAsync` / `ExecuteWithDelay`.
- Never read the items of an array returned by a UFunction; read the array property instead.
- Every startup step runs in its own `pcall`, so one failure never breaks the rest or other mods.
