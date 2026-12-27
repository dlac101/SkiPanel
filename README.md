# SkiPanel

A personal cheat and tools mod for **Ski-E-O! Ski Resort Tycoon** (Steam, Unreal Engine 5.8),
built as a UE4SS Lua mod. Not published; for my own play.

Status: **phase 3c**. Every function works three ways: the in-game panel (**F9**, or the small SkiPanel tab on screen),
a Stream Deck XL through a custom plugin that also shows live values, and the console (`sp ...`).
See [docs/PLAN.md](docs/PLAN.md) for features, phases and decisions.

## Layout
| Path | Purpose |
| --- | --- |
| `mod/SkiPanel/` | The UE4SS mod folder itself (`enabled.txt`, `Scripts/`) |
| `docs/PLAN.md` | Feature list, phases, achievement policy, loader decision |
| `docs/guide.html` | Interactive guide to every function: open it in a browser. Has a Stream Deck version and an in-game panel version; both read one list of functions in the file |
| `docs/HANDOFF.md` | Where work stopped and what's next |
| `docs/NOTES.md` | What we learn about the game's classes, properties and functions |
| `tools/dev-link.ps1` | Links `mod/SkiPanel` into the game's `ue4ss\Mods` folder for development |
| `tools/run-in-game.ps1` | Runs Lua in the running game through the dev bridge |
| `tools/reload-skipanel.ps1` | Restarts only SkiPanel in the running game (dev bridge). Tweaks, the temperature hold and money freeze carry over (kept in `mod/SkiPanel/saved.lua`); a held speed does not |
| `streamdeck/icons/` | Row background colours for the Stream Deck buttons (`*-on.svg`: a toggle that is on; `danger.svg`: the Demolish key) |
| `streamdeck/plugin/` | The SkiPanel Stream Deck plugin (TypeScript, `@elgato/streamdeck`, built with Bun) |

## Install (development)
1. Install UE4SS v4.0.0+ into `SkiResortSimulator\Binaries\Win64` (next to `skieogame.exe`).
2. Run `tools\dev-link.ps1` once. It makes `ue4ss\Mods\SkiPanel` point at this repo's `mod\SkiPanel`.
3. Start the game and load a resort. **Ctrl+Home** reloads mods after an edit (set `HotReloadKey = HOME` in
   `ue4ss\UE4SS-settings.ini`; the default Ctrl+R clashes with the game), or run `tools\reload-skipanel.ps1`.
   Avoid F8 for binds: it is the game's "Report a bug". SkiPanel's replies appear in the game console (~), the UE4SS
   console window and `ue4ss\UE4SS.log`.

## In-game panel
**F9** (`panel_key` in `config.lua`) or a click on the small **SkiPanel** tab at the screen edge opens a drawer on the
right. Two tabs, one section per kind of function:

| Tab | Sections |
| --- | --- |
| Mountain | Weather · Snowmaking and wind · All trails · The trail or lift you clicked · Game speed |
| Business | Money · Lift tickets · Guests · Reputation · Staff · Marketing |

- Plain words only: no command names. Pointing at a control shows a tooltip with what it does and what to watch out
  for (the same explanations as `docs/guide.html`). The line under the tabs shows the result of the last press.
- Light blue lines are live values. Switches show the game's real state (read twice a second while the drawer is
  open), so a reload, a Stream Deck key or a console command can't leave one wrong.
- Each control runs the same `sp` command as its Stream Deck key (`commands.run`).
- Text size: the **Smaller** and **Larger** buttons at the bottom of each tab ("This panel") step from 60% to 160%.
  The drawer rebuilds at once and the choice is remembered across game restarts (`saved.lua`). `panel_text_size` in
  `config.lua` is only the size before the buttons are first used.
- Code: `Scripts/skipanel/panel.lua` (what is in the panel: the `SECTIONS` table), `paneltheme.lua` (colours, sizes,
  fonts), `paneltab.lua` (the screen tab), `vendor/ModMenu/` (the UMG menu library, MIT, see `VENDOR.md` there).
- `panel = false` in `config.lua` switches the panel off; `panel_screen_tab = false` only the screen tab.

## Stream Deck
A **Ski-E-O** profile on the Stream Deck XL switches on by itself while the game is in front. Its keys come from the
**SkiPanel plugin** (`streamdeck/plugin`), which talks to SkiPanel through two small files in
`%LOCALAPPDATA%\SkiPanel\link` (see `Scripts/skipanel/link.lua`): SkiPanel writes the resort's live values to
`state.json` about once a second and runs the `sp` commands the plugin queues in `commands.txt` (only `sp` commands,
never Lua). Keys work with the game in the background.

The layout follows three rules: page 1 is the mountain and page 2 is the business; each row is one subject, with
its live readouts at the right-hand end in the same order as the row's key groups; and the page key sits bottom-left
on both pages. Keys you step with come as a ▼ ▲ pair, less on the left.

Page 1, "Mountain":

| Row | Keys | Right-hand end (live) |
| --- | --- | --- |
| 1 Weather (blue) | Sunny, Cloudy, Snow, Blizzard (6 game hours each), then **Temp ▼**, **Temp** (live: °F and whether it's held; press gives the temperature back to the game), **Temp ▲** (each press holds the temperature one 5 °F step colder or warmer) | Weather, °F, next change |
| 2 Snow and wind (blue) | Make snow, Free snow ⏻, Snow x10 ⏻, Calm winds ⏻ | Snowmaking; Wind (speed, lifts slowed by wind) |
| 3 Trails (orange) | Open trails, Close trails, Mark groomed, Open at 7:30 (every trail's opening; closings untouched), Daylight trails ⏻ | Trails open/closed/groomed |
| 4 Time, then whatever is selected in the game | **Next page ▶**, Speed 20x (held) ⏻, Speed normal (purple), then the keys that act on the trail or lift open in the game's panel: **Lights** (live: the trail and how lit it is; press lights it: free Tower Lights + trees cleared in front, can't be undone), **Snow** (blue; live: how much of the trail is inside snowblower cones; press places free snowblowers 10 m off the edge, aimed into the trail, and fells the trees between; can't be undone), **Chairs ▼** (that lift one step slower; from 5.3 s back to its own), **Chairs ▲** (live: the lift, its seconds per chair, * when SkiPanel changed it, and its wait; press: one step faster) | **Demolish** (red; live: the selected trail; press once to see what would go, the key then reads AGAIN with the seconds left and the Tower Lights (L) and snowblowers (B) that go with it; press again within 10 s to demolish; can't be undone) |

Page 2, "Business":

| Row | Keys | Right-hand end (live) |
| --- | --- | --- |
| 1 Money and tickets (green) | +$100K, +$1M, Pay loans, Freeze money ⏻, then Ticket max, Ticket normal | Balance and loans; ticket price and demand |
| 2 Guests and reputation | Cheer guests, More guests ⏻ (season guest demand x2), Snow report ⏻ (guest demand from conditions, not the month), then (green) +1000 XP, Almost level, Level up | Guests and happiness; level and XP |
| 3 Staff (orange) | Tireless staff ⏻, No breakdowns ⏻, Staff XP x10 ⏻, Staff rest x10 ⏻, Staff x2/bldg ⏻, **Promote** (live: staff ready for promotion; press promotes them all, happiness and repair traits first) | |
| 4 Marketing (purple) | **◀ Previous page**, Powder Chasers, VIP ads (each launches that campaign free), Après Party (free, any season: borrows an idle campaign slot when the season has no party), Ads +24h | Campaigns running |

The layout before the 2026-12-26 redesign is kept as the profile **Ski-E-O (old layout)** (not auto-switching);
delete it once the new one has settled. The Powder day key is gone: the game locks that setting.

⏻ = toggle: the key gets a coloured frame and a white dot while that is on in the game, and a press turns it off again.
A key flashes a tick when SkiPanel ran the command and a warning triangle when it failed or the game isn't running.
Live keys say "SkiPanel offline" when the game (or SkiPanel) isn't running and "No resort loaded" in the menus.

The plugin has three key types, set up in each key's settings: **SkiPanel command** (any `sp` command, e.g.
`money 100000`), **SkiPanel live value** (pick what to show, optionally a command on press) and **SkiPanel toggle**
(presets, or "On while" + on/off commands, e.g. `staff.xpFactor>1`, `staff xp 10`, `staff xp 1`).

Fallback: the keyboard version of the profile is kept as **Ski-E-O (keys)** (not auto-switching). Its keys send
Ctrl/Shift/Alt + F13–F22, which SkiPanel still binds (`hotkeys` in `config.lua`); they only work while the game has
focus. The F-key map is in `config.lua`.

### Plugin development
Node isn't needed: Stream Deck runs the plugin on its own Node 24 runtime, and Bun builds it.
```powershell
cd streamdeck\plugin; bun install; bun test; bun run check
.\tools\install.ps1          # build, copy into Stream Deck's Plugins folder, restart the plugin
bun tools/fake-skipanel.ts 60 # pretend to be SkiPanel for 60 s (no game needed)
```
Stream Deck's developer mode is on (`bun run streamdeck dev`), which `install.ps1` needs to restart the plugin. Plugin
logs: `%APPDATA%\Elgato\StreamDeck\Plugins\com.dlac101.skipanel.sdPlugin\logs`. Always run the Elgato CLI through
`bun run streamdeck` inside `streamdeck\plugin`: `bunx streamdeck` elsewhere fetches an unrelated npm package.

## Use (phases 1–2)
| Key / console | Does | Tested in game |
| --- | --- | --- |
| **Ctrl+Insert** / `sp money [amount]` | Add money (default `add_money_amount`, $100,000) | Yes |
| `sp money set <amount>` | Set the balance exactly (lowering books an "Other" expense) | No |
| `sp money freeze [on\|off]` | Spending is refunded every second, so the balance never goes down; income still counts | No |
| **Shift+Insert** / `sp payloans` | Pay off every loan; SkiPanel adds the money first, so it's free | Calls yes, command no |
| `sp xp <n>` / `sp levelup` / `sp almostlevel` | Reputation XP, next level, or 1 XP short of it | Calls yes, command no |
| `sp weather <sunny\|cloudy\|snow\|blizzard> [hours]`, `sp blizzard [hours]` | Change the weather now, for N game hours (default 6). Snow and blizzard also hold 18 °F or colder until they end, so they don't fall as rain | Calls yes, command no |
| `sp temp <20F\|-5C> [hold]`, `sp temp up\|down [step]`, `sp temp off` | Set the temperature, optionally holding it; up / down hold it one step (5 °F) warmer or colder on a 5 °F grid, from the held or current temperature, between -20 and 60 °F; off gives it back to the game | Set, hold, off yes; up / down offline only |
| `sp trails <open\|close\|groom\|ungroom>` | All trails at once (bowls can't be groomed) | Open/close/flag yes |
| `sp lights [trail]` | How much of each trail lies in a light zone (Tower Lights, lamp posts, rope lights), least lit first | Yes (read-only) |
| `sp lights plan <trail>` | Where free Tower Lights would go to light a trail fully, without placing: count, lit share before/after, each site | Yes (read-only) |
| `sp lights place <trail>` | Places those Tower Lights, free: 0.28 x trail width outside the edge, facing the trail, alternating sides as needed; prefers ground up to 20° and uses steeper ground (to 40°) only where nothing gentler lights a spot; trails too wide to light from the edges also get a row down the middle; skips sites near buildings or lift lines, and edge sites on or near a trail. Works in the background (the game keeps running): it answers at once, then with the result. Clears the trees between each new light and the trail (can't be undone). Once the trail is lit, moves its close to the standard night close (the most common close of your lit trails, 21:00 if none), never earlier | Placing yes (Frosty Lane); clearing in the command not yet |
| `sp lights ... selected` | Any of plan / place / clear for the trail open in the game's trail panel | Plan yes |
| `sp lights clear <trail>` | Clears the trees between the trail and every Tower Light within 15 m of its edge, yours included (can't be undone) | Not yet |
| `sp lifts` | Every chairlift: chairs on the cable, chair interval, riders this hour; faster ones marked | Yes (read-only) |
| `sp lifts fast <lift\|all> [seconds]` | More chairs on a chairlift's cable (a chair every 5.3 s by default, the High-Speed Quad's), so it carries more skiers: a fixed quad goes from 36 to 55 chairs. Kept across save loads | Yes (basecamp quad, +58% riders) |
| `sp lifts faster` / `sp lifts slower` `[lift\|selected\|all]` | A chairlift (default: the one open in the game's panel) one step along 5.3, 4.5, 4.0, 3.5, 3.0 s per chair; slower from 5.3 s = its own. `all` steps each chairlift from where it is. Only 5.3 s was tried live: tighter steps may bunch chairs at the terminals | 5.3 s yes |
| `sp lifts normal <lift\|all>` | Back to the lift's own interval and chairs | Not yet |
| `sp trails opening <time>` | Every trail opens at that time (`8:30`, `830`, `9am`; half-hour steps, rounded). Closing hours stay as they are; trails that close by then are left alone. With daylight trails on, the new time becomes your own and unlit trails still wait for sunrise. Writes trail hours into your save, like the trail panel | Yes (8:15, 17:30, 5:00) |
| `sp demolish <trail>` then `sp demolish <trail> confirm`; `sp demolish press` (the Demolish key: twice within 10 s on the selected trail) | Demolishes a trail (full name, id or `selected`; part of a name is refused) and removes the Tower Lights and snowblowers that reach only it. A light or blower that also reaches another trail stays; lamp posts, barrier lights and buildings stay. The first command only says what it would do; `confirm` within 2 minutes of it goes ahead. No refund. Can't be undone except by loading an earlier save | Preview yes (Mellow Lane, Harebell Creek, Lynx Noodle, Home Free; ~25 ms); confirm not yet run by the command (the same game calls, run by hand, removed 13 trails and 5 lights) |
| `sp trails daylight [on\|off]` | Trails that aren't lit (under 80% in light, no night skiing) keep to today's sunrise-sunset in half-hour steps (follows the season); off puts your own hours back. Writes trail hours into your save, like the trail panel | Yes |
| `sp wind [calm on\|off \| cap <mph>]` | Calm winds: caps the wind in the forecast (default 10 mph, kept up as new forecast slots appear), so lifts stop slowing for wind; the live wind eases down over a game hour or two. Off puts each slot's own wind back. Writes into your save | Yes |
| `sp snow`, `sp snow start\|stop` | Snowblower status; start or stop every snowblower now (they need cold weather) | No |
| `sp snow free [on\|off]`, `sp snow boost <x>\|off` | Session-only: snowmaking costs nothing; snowblowers make x times the snow (default 10) | No |
| `sp staff tireless\|nobreakdowns [on\|off]`, `sp staff xp <x>`, `sp staff wages <x>` | Session-only staff tuning | No |
| `sp staff rest <x>\|off`, `sp staff perbuilding <x>\|off` | Session-only: stamina recovers x times faster (default 10); x times the staff per building (default 2) | No |
| `sp speed <rate> [hold]`, `sp speed off` | Game speed beyond the normal presets | Rate yes, hold no |
| `sp guests`, `sp guests cheer [happiness 0-1] [budget]` | Guest stats, cheer everyone up | Read only |
| `sp guests rich [x]` | Every guest on the mountain gets at least x times their starting budget (default 3) | No |
| `sp guests more [x]\|off` | Scale the season's guest demand (every month, default x2), which sets each day's guest target; extra guests come from the next arrival wave. Off restores the game's values | No |
| `sp powderday [0-1]\|off` | Would force today's powder-day rush, but the game locks that console variable in the release build, so it only reports that | No |
| `sp blowers [trail]`, `sp blowers plan <trail>`, `sp blowers place <trail>` | How much of a trail lies inside snowblower cones; plan or place free snowblowers along it (trail = name, id or `selected`), 10 m off the edge, aimed into it, settings copied from its existing blowers, trees in each cone between blower and trail felled; ground up to 20° preferred, to 40° where needed; works in the background like the lights | Planning yes; placing with the new planner not yet |
| `sp staff promote` | Promote everyone who is ready, each with the first trait they can take: guest happiness and faster fixes first (Field Medic, Safety Hawk, Avalanche Eye / Greeter, Dispatcher, Quick Hands / Gearhead, Lead Foot, Heavy Hauler / Quick Fix, Jack of All Trades, Preventive, Snow Hand), then Fleet Footed, Fast Learner, stamina traits last | No |
| `sp campaign [list]`, `sp campaign <number\|name>`, `sp campaign party`, `sp campaign extend [hours]` | List this season's marketing campaigns, launch one free (even if already used), throw an Après Party in any season (`apres` works too; borrows the cheapest idle slot, +16% guests, après crowd, 8 h, and gives it back afterwards), extend running ones (default 24 h) | No |
| `sp tickets [price\|max\|neutral] [day\|half\|night]` | Ticket prices and demand; set a price (neutral = no demand loss) | No |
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
