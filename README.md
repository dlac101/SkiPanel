# SkiPanel

A personal cheat and tools mod for **Ski-E-O! Ski Resort Tycoon** (Steam, Unreal Engine 5.8),
built as a UE4SS Lua mod. Not published; for my own play.

Status: **phase 3**. Commands work from the console (`sp ...`), the keyboard and a Stream Deck XL profile.
There is no in-game panel: the Stream Deck replaces it.
See [docs/PLAN.md](docs/PLAN.md) for features, phases and decisions.

## Layout
| Path | Purpose |
| --- | --- |
| `mod/SkiPanel/` | The UE4SS mod folder itself (`enabled.txt`, `Scripts/`) |
| `docs/PLAN.md` | Feature list, phases, achievement policy, loader decision |
| `docs/HANDOFF.md` | Where work stopped and what's next |
| `docs/NOTES.md` | What we learn about the game's classes, properties and functions |
| `tools/dev-link.ps1` | Links `mod/SkiPanel` into the game's `ue4ss\Mods` folder for development |
| `tools/run-in-game.ps1` | Runs Lua in the running game through the dev bridge |
| `tools/reload-skipanel.ps1` | Restarts only SkiPanel in the running game (dev bridge) |
| `streamdeck/icons/` | Row background colours for the Stream Deck buttons |

## Install (development)
1. Install UE4SS v4.0.0+ into `SkiResortSimulator\Binaries\Win64` (next to `skieogame.exe`).
2. Run `tools\dev-link.ps1` once. It makes `ue4ss\Mods\SkiPanel` point at this repo's `mod\SkiPanel`.
3. Start the game and load a resort. **Ctrl+Home** reloads mods after an edit (set `HotReloadKey = HOME` in
   `ue4ss\UE4SS-settings.ini`; the default Ctrl+R clashes with the game), or run `tools\reload-skipanel.ps1`.
   Avoid F8 for binds: it is the game's "Report a bug". SkiPanel's replies appear in the game console (~), the UE4SS
   console window and `ue4ss\UE4SS.log`.

## Stream Deck
A **Ski-E-O** profile on the Stream Deck XL switches on by itself while the game is in front. Each button sends
Ctrl, Shift or Alt + F13–F22 (keys normal keyboards don't have, so nothing clashes), and SkiPanel maps each combo to an
`sp` command in `hotkeys` in `Scripts/skipanel/config.lua`. To change a button, edit both the button and that
list. Buttons only work while the game window has focus, and they can't show live values.

| Row (colour) | Buttons | Keys |
| --- | --- | --- |
| 1 (green) | +$100K, +$1M, Pay loans, +1000 XP, Level up, Almost level | Ctrl+F13 – Ctrl+F18 |
| 2 (blue) | Sunny, Cloudy, Snow, Blizzard (6 game hours), Hold 10°F, Hold 35°F, Temp normal | Ctrl+F19 – Ctrl+F22, Alt+F13, Alt+F14, Shift+F13 |
| 3 (orange) | Open trails, Close trails, Mark groomed, Tireless on/off, No breakdowns, Staff XP x10 | Shift+F14 – Shift+F20 |
| 4 (purple) | Speed 20x (held), Speed normal, Cheer guests | Shift+F21, Shift+F22, Alt+F15 |

## Use (phases 1–2)
| Key / console | Does | Tested in game |
| --- | --- | --- |
| **Ctrl+Insert** / `sp money [amount]` | Add money (default `add_money_amount`, $100,000) | Yes |
| **Shift+Insert** / `sp payloans` | Pay off every loan; SkiPanel adds the money first, so it's free | Calls yes, command no |
| `sp xp <n>` / `sp levelup` / `sp almostlevel` | Reputation XP, next level, or 1 XP short of it | Calls yes, command no |
| `sp weather <sunny\|cloudy\|snow\|blizzard> [hours]`, `sp blizzard [hours]` | Change the weather now, for N game hours (default 6). Snow and blizzard also hold 18 °F or colder until they end, so they don't fall as rain | Calls yes, command no |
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
