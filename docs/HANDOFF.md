# Handoff (2026-12-26: the in-game panel is built; shown at the main menu only, not yet tried in a resort)

## Lights / snowblowers planner rework (2026-12-27; on disk, NOT loaded in game yet: needs a SkiPanel reload)
User report: on some trails Add lights / Add snowblowers froze the game (panel and deck offline) and then covered
well under 80%. New resort, steep mountain, 27 trails, 831 lights, 351 blowers.
- **Causes, measured live (read only):** (1) about half the ground beside the bad trails is over 20° at every
  distance out (Hana's Hideaway: 0 lights planned, 280 sites refused for slope), yet 154 of the player's own 771
  Tower Lights stand on more than 20° (steepest 45.6°) and 27 blowers on more than 30°, all upright; (2) trails
  over about 50 m wide (55 to 90 m here) can't be lit across from the edges; (3) `MAX_PLACE` 60 ran out on long
  trails; (4) the freeze: the old planner rebuilt and scored every candidate for each dark sample it could not
  light (0.85 s for a 545 m trail, tens of seconds for 2.5 km), then spawned everything in the same call.
- **Now:** `lights.plan(curves, sources, siteInfo, radius, shape, opts)`: `siteInfo(x, y, onTrail)` returns the
  slope or nil; sites are made once and kept; order per dark sample = planned gap gentle (<= `MAX_SLOPE` 20),
  planned gap steep (<= `STEEP_SLOPE` 40), the same at +5/+10/+15 m, then (Tower Lights only, `centreAims`) the
  trail's centre line facing along it. `MAX_PLACE` 300, `MIN_APART_CM` 600. `lights.near` drops far sources
  before coverage tests. `siteChecker` buckets buildings by cell and returns the validator too.
- **Jobs:** new `skipanel/jobs.lua` (one job at a time, 12 ms of work per 25 ms tick). `lights.build(spec, reply)`
  runs the plan as a coroutine of plain Lua (game calls stay outside it: the coroutine yields each site question)
  and then builds a few per tick. `sp lights|blowers plan|place` answer at once ("Finding spots ..."), then
  "Placing N ...", progress every 2 s, then the result; a second request while one runs is refused.
- **Checked:** offline `test-plan.lua` 24 checks (scratchpad `...\904036308853\scratchpad\luatest`, `bun run.ts
  test-plan.lua`, wasmoon). Live, read only, new files dofile'd beside the loaded ones: Hana's Hideaway lights
  50 -> 99% (30 lights, 0.08 s; was 0 lights, 0.85 s), Whispering Runway 47 -> 100% (120, 71 of them centre,
  0.58 s), Crusty Creek 90 -> 100% (57), Zenith Spur 0 -> 88%, Jagged Steeps 0 -> 97%; blowers 100% on all eight
  tried. A plan-only job through `jobs.lua` in the live game: Whispering Runway answered after 2.1 s with the
  game running. **Not done: nothing was placed with the new code** (spawning per tick, a centre-row light and a
  light on 30°+ ground have not been seen in game). Tried and dropped: sites closer to the edge before the centre
  row (55 m trail: 300 lights for 48%).
- A wide trail now takes many lights (Whispering Runway 120). The tooltip and guide no longer warn of a freeze.

## In-game panel (built 2026-12-26; README "In-game panel", PLAN "Decisions")
**User's choices:** drawer on the right, two tabs (Mountain, Business), separate titled sections; F9 plus a small
"SkiPanel" screen tab; plain words, no command names, details in tooltips; look taken from the game; for the user now,
sharing later (packaging is its own session).

**Files:** `Scripts/skipanel/panel.lua` (the `SECTIONS` table is the whole panel: wording, commands, tooltips, which
state makes a switch "on"), `paneltheme.lua` (palette sampled from the main menu's sign boards, sizes, font donors,
ModMenu Init options, removal of widgets left by a reload), `paneltab.lua` (screen tab), `vendor/ModMenu/` (library
copied from the Manor Lords install: `...\Manor Lords\ManorLords\Binaries\Win64\ue4ss\Mods\shared\MLHub\vendor\ModMenu`,
plus SkiPanel patch 1, see VENDOR.md). `main.lua` passes one `states` table to the link and the panel. Config:
`panel`, `panel_key`, `panel_screen_tab`.

**Checked so far (game at the main menu, CL10101):** the library works unchanged on UE 5.8 / UE4SS 4; both files load
("Panel ready: F9 opens it."); the drawer draws with tabs, section labels, rows, switches, the danger button and the
status line (opened through the dev bridge with `MM.Init({ canOpen = false }); MM.Open()`, since `canOpen` refuses
without a resort); a reload removes the old widget. Offline: wasmoon check of every readout with and without state,
all Lua parses. `docs/guide.html` panel view matches the panel (PANEL_BUILT true, tabs, panel wording).

**Checked in a loaded resort (2026-12-26, 17:00, opened through the dev bridge):**
- The drawer draws with live values (weather, snowblowers, wind, trails, "nothing selected" lines), switches show
  the game's state (Calm winds and Unlit trails On), and with the engine font the lines updated between screenshots.
- The screen tab draws at the right edge, middle, clear of the HUD, and hides while the drawer is open.
- HUD fit at 2560x1440 (viewport scale 1.0): top bar is about 72 px; the game's column of map-overlay icons takes
  the bottom right (about 44 px wide, from y 940 down), the build dock is bottom left. Now `edgePx` 56 (drawer sits
  left of the icon column), `topPx` 96, `bottomPx` 24, `WIDTH` 470: the Mountain tab fits without scrolling.
- The game's alert toasts appear top right, under the top bar, and the open drawer covers most of one.

**Game fonts: borrowing a text block's font CRASHES the game. Do not retry it.**
- HUD text blocks (`TopStatusBarWidget.MoneyText`, `.DateText`, ...) have `FontObject` nil and typeface None: the
  face (Lexend) is set natively. With FONT_DONORS = `{ "TopStatusBarWidget", "DateText" }` the panel drew in Lexend
  and looked right, but it stopped updating (values stale, `SetTab` did not redraw) and about a minute later the
  game died: EXCEPTION_ACCESS_VIOLATION deep in Slate's paint recursion (crash folder
  `UECC-Windows-3D983A7C4C4E4322922842984FD3C827_0000`). FONT_DONORS is empty again; the engine font is back.
- Second crash, 17:25 (`UECC-Windows-F1CE406640E51CEFA6239489C8BCAC1F_0000`), same kind (access violation in
  Slate's layout pass). Script: construct a `/Script/Engine.Font` under the GameInstance, `FontCacheType = 1`,
  `mine.CompositeFont = roboto.CompositeFont`, then on each `DefaultTypeface.Fonts[i].Font` set
  `FontFilename = "../../../SkiResortSimulator/Content/Fonts/Lexend-Regular.ttf"` and `FontFaceAsset = nil`. The
  font was never put on a text. The bridge never answered, so which line did it is not known.
- Working theory for both crashes (not proven): **assigning a whole struct from Lua is a shallow copy in this
  UE4SS build on UE 5.8.** A copied FSlateFontInfo then shares the game's font pointer without counting it, and a
  copied CompositeFont shares Roboto's typeface array, so the "edit my copy" loop rewrote the engine's Roboto.
  Rule until disproven: never assign a struct that holds arrays, strings or pointers; write single fields only.
- Facts read safely: Roboto is `/Engine/EngineFonts/Roboto.Roboto`, FontCacheType 1, 5 typeface entries (Regular,
  Bold, Italic, Bold Italic, Light), each with empty `FontFilename` and a `FontFace` asset whose `SourceFilename`
  is `../../../Engine/Content/EngineFonts/Faces/RobotoRegular.ufont`, LoadingPolicy 0. The .ttf files are loose in
  `SkiResortSimulator\Content\Fonts` (Lexend-Regular, Caprasimo-Regular, SkiEOTrailSans-Regular, NotoSans).
- Untried third route, no struct assignment: `StaticConstructObject` with Roboto as the **Template** argument (the
  engine makes the deep copy), then write `FontFilename` / `FontFaceAsset` per entry, check that Roboto's own
  entries are unchanged BEFORE any text uses the new font, then hand it to ModMenu's `fontObject` (MLHub patch 7).
  Each attempt can cost the user a game restart: ask first.

**Checked with real input (2026-12-26, after the game restart, engine font):**
- F9 opens and closes the drawer; the screen tab opens it; the X closes it; a click on a tab header switches tabs;
  the drawer reopens on the tab it was left on. Business tab draws, all values live.
- +$100K pressed: balance went from $371,690 to $471,690 and the status line said "Added $100,000. Balance
  $471,690". No other button was pressed.
- Tooltips show on hover (engine default look, white box) and the 46-character wrap reads well.
- Inputs are polled (F9 every 50 ms, clicks every 33 ms), so a press shorter than that is missed: instant synthetic
  clicks and key taps did nothing, presses held 120-150 ms always worked. A very quick human tap could be missed.
- The top bar's level is one more than `GetCurrentLevel` ("Lv 14" for 13); the panel now adds 1 (`shownLevel`).

**Not checked yet:**
- Smaller / Larger buttons ("This panel" section at the end of both tabs, built and tried in game late on
  2026-12-26): steps 60, 70, 80, 90, 100, 115, 130, 145, 160%. A click rebuilds the open drawer live
  (`stepSize` in `panel.start`: setScale, a second `ModMenu.Init` with fonts + tabMetrics + width, SetLayout,
  every section registered again), 50 ms after the click, never inside it. Seen in game: 100 to 60% one step per
  click (so the UE4SS click path does not double-fire), "That is the smallest size." at the end, 60% kept over
  a reload (`saved.lasting("panel").text_size`), Larger to 70%, where it was left. Not tried: a game restart,
  sizes above 100% through the buttons. The status box keeps its height at small sizes.
  The user then saw "Pay off loans" and "Almost there" hang out of their buttons on the Business tab at 60%:
  button padding does not shrink with the text. `setScale` now shrinks widths less than text below 100%
  (width factor 0.3 + 0.7 x size, so 60% text = 72% width) and computes from base sizes. Business tab seen clean
  at 60% and 70% afterwards; 80% and 90% not looked at (they have more room per letter than 100%).
- `panel_text_size` in `config.lua` (0.6 to 1.6, default 1; only used until the buttons save a size; `paneltheme.setScale` scales fonts, drawer width,
  switch/step widths and tab metrics together). Written while the game was down: check 0.8, 1.3 and 1.6 by
  screenshot for clipping and for the drawer still fitting the screen height. Smaller / Larger buttons inside the
  panel are an open idea, not built.
- **OPEN PROBLEM (17:45, second game session of the day): presses on the panel's own buttons did not register in
  synthetic tests.** Hover works (a panel button reports `IsHovered`, tooltips show) but `IsPressed` stayed false
  while the mouse was held on a tab header for seconds, and the tab did not switch; the same held press on the
  game's Staff button worked. It failed with the click-through loop on AND off, so the loop is not the cause.
  In the first session (16:10 to 17:25) the same presses worked. Differences not ruled out: the game was launched
  by the assistant this time, the end-of-day summary and pause menu were shown, and the first open was under the
  short-lived patch-2 value 4. The user's own mouse has not been tried in this session: ask them first.
  18:00 to 18:10 follow-up (the user confirmed with their own mouse that panel clicks fail):
  - The screen tab (`paneltab.lua`, its own widget, `IsPressed` poll) DOES take presses in the same session.
  - With the panel closed the player controller sees a held left button at the panel's place; with the panel open
    and the mouse on a panel button it does not, and the button's `IsPressed` / `HasMouseCapture` stay false, in
    click method MouseDown (the library's choice) and in DownAndUp alike. Something takes the press before the
    button; not found. Not the click-through loop (same with `panel_click_through = false`), not input reclaims
    (`ModMenu.Activity()` stayed 0).
  - `ModMenu.PressMouse()` through the bridge, with the mouse over a tab header, switched the tab: the library's
    latch path (hover + "a click happened") works. So `panel.start` now binds `Key.LEFT_MOUSE_BUTTON` with UE4SS
    and feeds `PressMouse()` from the 33 ms loop. Result: presses held about 0.2 s work, presses of 0.1 s and
    instant clicks are missed (UE4SS polls keys too slowly). **Not good enough for normal clicking; needs a
    faster source for "left button went down", or the real cause.**
  - Third crash at 18:10:00 (`UECC-Windows-53806D474F115B4F6D25D0A2F305F92A_0000`), fonts off: access violation
    in Slate's layout recursion, like crash 2. It came about 70 s after a SkiPanel reload (so did crash 1) and
    right after a bridge script that called `SetClickMethod` / `SetTouchMethod` / `HasMouseCapture` on every
    Button found under `ModMenu_Root_SkiPanel` (50 found, 25 of them from the widget tree removed by the reload).
    Suspicion, unproven: touching widgets of a removed tree, or the removed tree itself, is what kills Slate at
    the next garbage collection; the font copies may have been innocent bystanders or a second cause. Until
    known: after a reload do not run FindAllOf loops that write to widgets, and filter on `IsInViewport` roots.
  18:11 to 18:25, three relaunches (the user allowed relaunch + load as often as needed until about 22:10, and had
  the game's autosave set to Off in Settings > Gameplay for the testing; it was "5 min" before, set it back when
  testing is over if they want it):
  - **Crash cause found: the reload, not the fonts (probably).** A fourth crash (18:16:19,
    `UECC-Windows-B2B48EF748EEC1E1B6966284912A311D_0000`) came 117 s after a plain reload with fonts off and no
    bridge scripts. The library names its root `ModMenu_Root_<instanceId>_<n>` and n restarts at 1 in the new Lua
    state, so with the fixed id "SkiPanel" the new root was constructed over the old, still living one (same
    name, same outer). `panel.start` now uses `instanceId = "SkiPanel_" .. os.time()`. After that: two reloads in
    one session, game still running 3.5 minutes after the second (before, crashes came 70 to 117 s after one).
    The log shows a harmless "KEY CONFLICT: F9 already claimed" line after a reload. Whether the two font crashes
    were this too is open: both came after reloads. Fonts stay off until someone tests that on purpose.
  - **Native presses on the drawer do not work in these sessions at all**, clean session or not, loop on or off.
    Cause still not found (they worked in the 16:10 session). What works: `RegisterKeyBind(Key.LEFT_MOUSE_BUTTON)`
    sets a flag, the 33 ms loop calls `ModMenu.PressMouse()`. With it, instant clicks on tab headers and on "Best
    price" worked, before and 2 minutes after a reload, and the game's Staff button opened with the drawer open.
    The "0.1 s presses are missed" result above was from a session already damaged by the name collision.
  - The user then tried it with their own mouse (asked to include a switch and the speed buttons): "It works".
  - `panel_text_size` tried at 0.8, 1.3 and 1.6 (evening, four more reloads, no crash): the drawer gets narrower or
    wider with the text, nothing is clipped or wrapped, and at 1.3 and 1.6 the list scrolls to reach the last
    lines. Only blemish: at 1.3 and above the gap above a section title does not grow, so titles sit close to the
    line before. Back at 1. Smaller/Larger buttons inside the panel are still only an idea.
  - Not checked by the assistant: a switch or stepper through this path (does one click ever count twice?),
    the screen tab with an instant click (missed once; a 0.15 s press opens it; F9 always works).
- Game HUD buttons while the drawer is open: **cause confirmed, fix works.** ModMenu's root widget covers the screen
  and, while Visible, swallows HUD clicks (Staff button and the pause menu's Resume were dead; with the root at
  SelfHitTestInvisible they worked). Fix is the 33 ms loop in `panel.start`: root Visible only while the mouse is
  over the drawer, SelfHitTestInvisible elsewhere (`panel_click_through = false` in config, or
  `_G.SKIPANEL_NO_CLICK_THROUGH = true` through the bridge, switches it off). With it on, Staff opened with the
  drawer open. The game's speed buttons themselves were not pressed (speed rule). `VIS_ROOT_SHOWN` in the vendored
  library is back at 0; an attempt to shrink the root with Set...InViewport made the drawer vanish.
- Escape with the drawer open goes to the game (closes its window, or opens the pause menu); it does not close
  the drawer.
- Whether the drawer covers the game's trail and lift panels it reads the selection from; the "selected" section
  with a trail or lift actually selected.
- Every button other than +$100K, and every switch, when pressed from the panel (the commands themselves are the
  Stream Deck's, already tested there).
- Screenshots without the user: `shot showui` through the bridge writes
  `%LOCALAPPDATA%\SkiResortSimulator\Saved\Screenshots\Windows\*.png` (2560x1440).
- The game has a `ModHudSlot` (`UModHudSlotWidget.Stack`, a VerticalBox on the player controller) meant for mods:
  a possible home for the screen tab, not tried.

**Loose ends from 2026-12-26 (small, any session):**
- Temp ▼ / Temp / Temp ▲ have not been pressed in game (the game wasn't running; they need a game start or a
  SkiPanel reload). Check: steps of 5 F, the middle key's "held / snow hold / not held", release.
- `config.lua` still binds Alt+F13 / Alt+F14 to `temp 10F hold` / `temp 35F hold` (keyboard fallback profile
  "Ski-E-O (keys)" has matching titles). Change both to `temp down` / `temp up` or leave; the user wasn't asked.
- Profile "Ski-E-O (old layout)" is the pre-redesign backup: delete it once the user is happy with the new layout.
- The user hasn't said whether the new layout feels right on the physical deck (icons and colours unseen by me).
- Uncommitted and not from the 2026-12-26 session: the snow report feature (`features/snowreport.lua`, its lines
  in `main.lua`, `link.ts`, `link.test.ts`, `toggle.html`), changes in `guests.lua` and `marketing.lua`, and the
  hiring / crash notes further down this file. Its key is on the deck (page 2 row 2) and it was on in game on
  2026-12-26. Ask the user before committing or changing them.
- Offline Lua tests: the old scratchpad's wasmoon folder is gone (its `luascripts\test-*.ts` are still there).
  `bun add wasmoon` in a scratch folder brings it back; the temp test used it that way.

## Latest state (session closed 2026-12-20, about 00:15 real time)
Everything below is committed on `main` (not pushed) and loaded in the game (last reload 00:13, clean).
The newest findings are appended at the end of this file, by date; this section is the summary.

**Stream Deck layout redesign (2026-12-26; game not running, nothing pressed in game yet)**
- Rules: page 1 "Mountain", page 2 "Business"; one subject per row, live readouts at the right-hand end in the
  order of the row's groups; page key bottom-left on both pages; stepping keys as ▼ ▲ pairs. Map: README
  "Stream Deck" (it replaces every key position given further down in this file).
- Temperature: Hold 10°F / Hold 35°F / Temp normal are gone (and their toggle presets). New `sp temp up|down
  [step F]` (`weather.stepTemperature`: 5 F grid, from the held or current temperature, -20..60 F, always held; an
  automatic snow hold becomes a plain one) and live display `temp` ("Temp / 25°F / held|snow hold|not held").
  Keys on page 1 row 1: Temp ▼ (`temp down`), Temp (display, press `temp off`), Temp ▲ (`temp up`).
  Offline: scratchpad test 10 checks, `bun test`, tsc ok; plugin installed. **Needs a SkiPanel reload / game start
  before the keys work; not tried in game.** Useful marks: snowblowers start below 28 F (-2.2 C), forced snow
  holds 18 F. `config.lua` still binds Alt+F13 / Alt+F14 to the old 10 F / 35 F holds (keyboard fallback profile).
- Powder day key deleted (dead). Demolish got a red icon (`streamdeck/icons/danger.svg`).
- Keys that changed page were recreated (new ids); every id below for a key is stale. Read ids with
  `layer_list_actions` when needed.
- Backup of the old layout: profile "Ski-E-O (old layout)" (id `69b5e0c5-420a-452b-a9b4-e8ccb9795d95`, no
  auto-switch); delete once the user is happy.

**Loaded and verified in game this session**
- Light model = what the game does (`lights.lua`): a Tower Light lights ~37 m, in a fan +-80 deg in front, nothing
  behind (fitted to 1470 guests' `bLitByFixture`); other lights round at 0.74 x EffectRadius (unmeasured).
  Planner places ~29 lights/km on a 25 m trail; never on the trail itself. Home Free 89% after the user's
  hand-placed centre row. `LIT_ENOUGH` 0.8. Daylight trails is ON and still judges by the old 50 m `zone`
  measure (trails.lua) so it doesn't cut trails now reading 40-78%: switch to `coverage` once they are re-lit.
- Trail keys: names wrapped 2 x 8 chars (`shortTrail`), refuse a trail name two trails share.
- Faster chairs (`features/lifts.lua`, `sp lifts ...`): writes DispatchIntervalSeconds and calls
  `RebuildChairMeshes(0)`; +58% riders measured at 5.3 s (Nova Chair 64 -> 101/game h vs Uplift 77 -> 78).
  Kept per map by lift id in lasting section `fastchairs`, re-applied every 10 s after a load. Steps 5.3 /
  4.5 / 4.0 / 3.5 / 3.0 s (only 5.3 tried live). Now: Nova Chair, Uplift, Whirlwind Quad, Vern's Cruiser at 5.3.
- Chairs keys (page 2, 0-based row 2, cols 5-6): Chairs ▲ (32b7cdcf, live, `lifts faster selected`) shows the lift open in
  the lift panel (`ULiftControlPanelWidget.ManagedLift`, nil when closed) - name, s/chair (* = changed), wait;
  Chairs ▼ (beb018f7, `lifts slower selected`). Verified open and closed.
- Usage logger (`features/usage.lua`, `sp usage`, from the usage-study session): a line per quarter game hour to
  `%LOCALAPPDATA%\SkiPanel\usage-<map>.jsonl`, running since 23:50.

**Open / next**
- Usage study session "Chart trail and lift usage, pick trails to redo" (local_56906807-77a1-48de-b2ea-26d995ce2008):
  charts at https://claude.ai/artifact/HxXD1NVzWGQQYiQUaSCPvL; its time-of-day charts need a game day or two of
  logger data, then a rebuild (steps in the shared notes folder, `usage-study.md`). Its picks: demolish 13
  Osprey/Harebell back-country trails; Mellow Lane / Harebell Creek are dead because their lifts are; Home Free
  carries 32% of runs; light the Whirlwind pod; Dec-Jan Y2 run counts look broken (unexplained).
- Demolished 2026-12-19 ~00:00 at the user's request (by hand through the dev bridge): the 13 back-country trails
  (Hold My Pole 47, Lucky Refuge 58, First Chair 59, Sketchy Ledge 60, Avalanche Slot 61, Old Joe's Wipeout 62,
  Sweet Spot 63, Sunset Alley 64, Easy Point 65, Hilde's Freefall 66, Crystal Hideaway 67, Abominable 68, Upper
  Fang 69), then the 5 Tower Lights that lit only Lucky Refuge. Every other light and blower nearby still reaches a
  kept trail. Left for the user: buildings by the old First Chair (counter bar, maintenance shed, picnic tables,
  heaters). Not checked: the corridors in game, and that a save + load keeps them gone.
- `sp demolish <trail> [confirm]` (`features/demolish.lua`, built 2026-12-20, offline test 19/19). Loaded 2026-12-20
  15:48; previews checked live (Mellow Lane 3 lights to go / 10 kept, Harebell Creek 7+2 / 4, Lynx Noodle 8+4 / 3,
  Home Free 57+25 / 28; 22-50 ms; partial name and empty `selected` refused). `confirm` ran once (Mellow Lane, clean),
  then lost to the crash below. The light-array fix below is committed but NOT loaded yet (needs a reload).
- Demolish key (2026-12-20): page 2 row 3 col 8 (e8ff89f5, resort.svg, display "demolish", press `demolish press`).
  `demolish.state` = { selected, same, armed (s left), lights, blowers }; first press previews, a second within
  `KEY_SECONDS` 10 on the same selected trail demolishes. Plugin installed. Mellow Lane was demolished by command at
  ~15:50 (3 lights, neighbours' coverage unchanged) but the crash below reverted it: the game reloaded an older save.
  Key verified live 16:08 after the fix was loaded (16:05): Harebell Creek (7 lights, 2 blowers; its first press was
  my own test arm) and Mellow Lane (3 lights, 1 blower) demolished, 29 trails, Crispy Lane still 98% lit, no crash.
- **Guests can't reach the bars (2026-12-20 evening):** game toast "10 guests: Can't reach the bars (in Harebell
  Falls)". Harebell Falls = hub at -98,260 m (Vern's Cruiser top, Harebell Skyway bottom, Crispy Lane start, Frosty
  Lane end); all 10 apres venues are open, and the base ones (Basecamp) are busy. Mellow Lane and Harebell Creek were the
  only Beginner runs from Harebell Falls to Basecamp; only Crispy Lane (Intermediate) is left, so beginners there have
  no way down to the bars. Fix needs a Beginner run Harebell Falls -> Basecamp (built by the user in game). `sp
  demolish` checks lights and blowers only, not routes. A hook on GuestAlertToastWidget:OnGuestNeedSpike collects
  alerts in `_G.spAlerts` (dev bridge; gone on reload).
  Fixed by the user: new Beginner run Harebell Way (160, 7.5-21, Harebell Falls -> Basecamp). By noon the next game day
  the hook had seen no bar alerts, only: night trails too dark on Hoss's Launch (10 guests) and Professor's Runway
  (14), and Whirlwind Gulch too hard (9).
- New game 2026-12-20 ~23:20: Lights and Snow (blowers) keys failed with "build one Tower Light by hand first".
  `lights.validator` now falls back to any placed building's ValidationComponent (six building types gave identical
  ground and slope). Loaded ~23:35; `lights plan 16` and `blowers plan 16` answer in the new game. Lights then placed
  fine (Chairlift Chatter, 16). Snow then failed "snowblower class not found": a new game hadn't loaded
  BP_Snowblower_C (same path as before). New `game.class(path)` loads it with UE4SS `LoadAsset(path)` when
  StaticFindObject misses; lights and blowers place use it. User confirmed snow placing works.
- Hiring (2026-12-21, user wants a "reset hiring" key): no way found to roll new applicants. UStaffSubsystem
  OnMonthChanged (4 and 5) and OnYearChanged did not change the pool; OnYearChanged gave all 27 staff +1
  YearsOfService (wages unchanged; can't be undone). HireFromPool (Lucia Santos, Maintenance) shrank the pool 9 -> 8
  with no replacement. No CVar or log string. A watcher (bridge, `_G.spPoolWatch`, game-thread loop every 5 s) logs
  pool changes with the game date to find the refill trigger; gone on reload.
- **Crash 2026-12-21 01:25, new signature `AC19EB2C...`**, ~3 h in, while the user spammed Tower Lights by hand
  (the auto Lights key just before had blocked the game long enough for the deck to show offline: expected).
  UE4SS.pdb: engine tick -> process_delayed_actions -> pcall -> a userdata __index -> lua_rawget -> ltable.c
  getgeneric, reading 0xffff...: a corrupted Lua table. Most likely cause: the first pool watcher, started through
  the dev bridge with `LoopAsync`, which runs Lua on another thread at the same time as SkiPanel's game-thread loops.
  Never use LoopAsync / ExecuteAsync in SkiPanel or the bridge; LoopInGameThreadWithDelay only.
- **Crashes 2026-12-20 (CL10036), same signature `PCallStackHash 9BAB39AA...`**: 15:47:10 (18 s after launch) and
  15:57:26 (just after a SkiPanel reload while Harebell Creek's trail panel was open; the Demolish key had only
  previewed, no demolish ran). Symbolised with `UE4SS.pdb` + dbghelp (scratchpad `sym.ps1`): engine tick ->
  `process_delayed_actions` -> lua_pcall -> luaB_pcall x2 -> TArray `ForEach` lambda -> `push_objectproperty` ->
  `RemoteUnrealParam::construct` -> `FFieldClassVariant::GetFName`, access violation (0x3d00000034 / -1). Two pcalls
  deep = daylight loop -> pcall(lights.trailCoverage) (first tick 15 s after load) or link state -> pcall(lights.state),
  both into `lights.sources()` -> `PlaceableRegistrySubsystem.AoESources:ForEach`. Fix: lights.sources and
  demolish.gearNear use `FindAllOf("AoEEffectComponent")` / `FindAllOf("BP_TowerLight_C")` (same 700 components /
  331 lights / 247 towers live; coverage identical). Root cause not proven; other code still walks `Buildings` arrays
  only on commands (lights place/clear). Watch for this signature again.
- Game updated 2026-12-20 15:46 to Steam build 27537612, most likely Patch CL10036 (notes posted 2026-12-19 21:57
  UTC; CL9963 had no notes). UE 5.8.4. SkiPanel loaded clean; status, lights, lifts, usage, blowers, wind, snow
  answer normally; faster chairs re-applied. Relevant notes: guests skip an open run that only leads to closed
  runs (panel: "Open, but the runs below are closed"), and a skier whose next run closes re-routes at the next
  fork; staff may ride a lift whose top runs are all closed; staff promoted under the old curve restart at 0%;
  autosave right after load waits for snow. Mod API 3 is about pak mod packs, not UE4SS. Types dump not regenerated.
- Re-light the under-lit night trails with the new model (Lights key per trail): Snowy Wall 20%, Easy Street 42,
  Ice Ice Baby 48, Snow Angel 53, Pika 61, Lucky Refuge 62, Hoss 63, Chillax 66, Eagle 68, Crystal 69, Fuzzy 71,
  Icy Wander 76, Frosty 76. Then point Daylight trails at `coverage`.
- Planner: add a centre row for trails too wide to light from their edges (on-trail Tower Lights work).
- Chairs below 5.3 s untested (watch for bunching / loading). Snowblowers on Home Free placed earlier (36).
- Not tried in game: `sp lights clear`, `sp lifts normal`, calm winds off + game restart.
- Offline tests live in the old scratchpad
  (`C:\Users\Admin\AppData\Local\Temp\claude\s\106953925907\scratchpad\luascripts`, wasmoon in `..\luatest`):
  all suites pass (plan 31, daylight 25, lifts, snowplan 9, features 21/13, saved 22, wind 15, party 15,
  promote 8); plugin `bun test` 4 files pass. The scratchpad can be wiped by a reboot.

## Where things stand
- SkiPanel is a UE4SS 4 Lua mod (`mod/SkiPanel`, junctioned into the game's `ue4ss\Mods`). All game features live in
  `Scripts/skipanel/features/*.lua` and are registered as `sp <command>` in `Scripts/main.lua`
  (`commands.lua` is the registry; `commands.run(name, args, reply)` runs one on the game thread and returns ok).
- In-game panel: see the top of this file (2026-12-26). Stream Deck XL, device `@(1)[4057/108/CL10K1A01146]`.
- **New: SkiPanel Stream Deck plugin** (`streamdeck/plugin`, UUID `com.dlac101.skipanel`), installed by copy into
  `%APPDATA%\Elgato\StreamDeck\Plugins` with `streamdeck\plugin\tools\install.ps1`. Three key types: command,
  live value, toggle. Transport: `Scripts/skipanel/link.lua` ↔ `src/link.ts` through `%LOCALAPPDATA%\SkiPanel\link`
  (`state.json` out once a second, `commands.txt` in, polled every 200 ms). Decision and trade-offs: `docs/PLAN.md`.
- Profile **"Ski-E-O"** (id `53f6f32f-bb0c-4c00-870a-344dcdf5486d`, page 1 `cd3c73d0-991e-40f5-be74-214b4a704092`,
  page 2 "More" `1f3c1edb-533a-400e-97ca-d249700cd3f6`)
  was rebuilt with plugin keys: same 4 colour rows and positions, titles 12 px white, middle, outline 2. Tireless
  ON/OFF became one toggle; Hold 10°F, Hold 35°F, Speed 20x, Tireless, No breakdowns and Staff XP x10 are toggles.
  Live keys in column 8: balance/loans, level/XP (row 1), weather (row 2), trails (row 3), guests (row 4).
  Map: README "Stream Deck". It still auto-switches on `skieogame.exe`.
- The old Hotkey profile is kept as **"Ski-E-O (keys)"** (id `aa461638-d376-49dc-8b73-0e74bd6147b1`, no
  auto-switch). The F-key binds in `config.lua` still work while the game has focus.
- Stream Deck **developer mode is on** (needed for `streamdeck restart`); `bun run streamdeck dev --disable` in
  `streamdeck\plugin` turns it off.
- Git: `main`, not pushed.

## Verified (without the game)
- Lua side: `link.lua` run under Lua 5.4 (wasm) with stubbed UE4SS globals: skips lines queued before start, runs
  new ids once and in order, records ok/failed/unknown commands and late replies, writes valid JSON, survives a
  failing state reader. All SkiPanel Lua files parse.
- Plugin: `bun test` (watch expressions, titles, queue and settle, offline), `tsc` clean, `streamdeck validate` ok.
- Installed plugin connects to Stream Deck; with `tools/fake-skipanel.ts` running, the live keys showed
  "$1.25M / 2 loans / $40K", "Level 3 / 1,200 / 2,000 XP", "Sunny / 41°F / next 2.5h", "70 guests / 77% happy".

## Verified in game (2026-12-19, CL9963)
- "Stream Deck link on" in `UE4SS.log`; all five live keys showed the resort's real values.
- With the game unfocused: +$100K, Hold 10°F and its release all ran and reported ok; balance and °F followed.
- With the game minimised (Win+D from full screen): a queued command was answered in about 250 ms.
- The Hold 10°F toggle lit up while held and went dark on release; the user saw no stutter.
- Details and quirks: NOTES "Stream Deck link, live test".

## New features (2026-12-19, loaded in game; only `sp snow` status and the new live groups checked so far)
- `sp money set <n>`, `sp money freeze [on|off]` (money.lua); `sp snow [start|stop] | free | boost` (new
  snow.lua, live group `snow`); `sp staff rest <x>|off`, `sp staff perbuilding <x>|off`; `sp guests rich [x]`.
- Plugin: live value "Snowmaking"; toggle presets Freeze money, Free snowmaking, Snowmaking x10, Staff rest x10,
  Staff per building x2. Installed. On the profile (user chose the free slots; icons keep their group's colour):
  Staff rest x10 at row 3 col 7; Freeze money (green), Make snow, Free snow, Snow x10 (blue) at row 4 cols 4–7.
  The XL is now full; per building and the snowmaking live value aren't placed.
- Checked offline: all Lua parses; a wasm Lua test with stubbed objects covers set/freeze (refund, rising floor,
  unfreeze), snow start/free/boost/restore and new snowblowers, rest, per building, rich guests. `bun test`, tsc ok.
- Reloaded in game (clean log, "1 snowblower(s), 0 making snow", `snow`/`money.frozen`/`staff.restFactor` in
  state.json; the BOM fix is live too). Still to test with the user:
  freeze (does each top-up pop a notification?), set money down (RequestExpense is untested), snow start in winter,
  per building (does a save/restart unassign the extra staff?), rich guests (the guest sim may overwrite Budget).
- The user reports using many of these features and that everything worked so far (2026-12-19).

## Second batch (2026-12-19, loaded in game; `sp campaign` list, `sp tickets` and the `marketing` group checked)
- `sp guests more [count]|off` and `sp powderday [0-1]|off` (guests.lua, through the game's console variables:
  `game.setCVar` / `game.getCVar` in game.lua); `sp campaign [list] | <n|name> | extend [h]` and
  `sp tickets [price|max|neutral] [day|half|night]` (new marketing.lua, live group `marketing`).
- Plugin: live values "Ticket price and demand", "Marketing campaigns"; guests key shows count/target and
  "powder day"; toggle presets Powder day, More guests (2x). Installed and placed on a second profile page
  "More" (layer `1f3c1edb-533a-400e-97ca-d249700cd3f6`; map in README). Stream Deck added Previous Page at row 4
  col 1 there; page 1's Almost level moved to page 2 (user's choice) and Next Page took its spot (row 1 col 6).
  Keys can't move between pages through the MCP: recreate on the other page, then delete.
- Checked offline: Lua parses; a wasm Lua test (20 checks) covers launch by name/number, reuse, no relaunch while
  running, extend, ticket max/neutral/night and the late reply, powder on/off, more guests with cap raise and
  restore, and state surviving a CVar read failure. `bun test`, tsc ok.
- **Reload hazard, fixed (2026-12-19, verified in game):** SkiPanel used to
  keep the game's original values (staff settings, snowblower cost/rate, guest cap) only in Lua memory, so a
  reload with tweaks on lost them ("off" couldn't restore; Snow x10 pressed again stacked to 100x). Now
  `Scripts/skipanel/saved.lua` writes them, plus the temperature hold, money freeze and snow free/boost, to
  `mod/SkiPanel/saved.lua` (gitignored) after every change, tagged with the run id (the GameEngine object's
  address, new each game start; read live: an integer like 138479948070912). On a reload in the same run, main.lua
  reopens it before the features load and, 1 s later, restarts the hold, freeze and snow keeper ("Reloaded:
  remembered ..." and "Restored after reload: ..." in UE4SS.log). A new game run ignores the old file. Speed holds
  are deliberately not restored (never change speed unasked). Offline: test-saved.ts, 23 checks.
  Live test (2026-12-19, all six toggles off first, so the loading reload was safe): switched on Hold 10°F, Snow
  x10, Tireless, No breakdowns, Staff XP x10, Rest x10; saved.lua held run 138479948070912, 16 snowblowers' cost
  10.0 / rate 1.6 and 9 staff originals. Reloaded: log "Reloaded: remembered snow, staff, weather", then "Restored
  after reload: temperature held at 10 F; snowmaking 10x (16 snowblower(s))"; 10°F held, toggles on. Rate stayed
  16 cm/h after pressing Snow x10 again (no stacking). All off afterwards gave back 1.6 cm/h, 30/10 recovery,
  6 XP, 3.33 decay. Money freeze and the guest cap were covered offline only.
- Answered: ExecuteConsoleCommand does NOT set the game's guest CVars (see "More guests, rebuilt" below).
- Still to test with the user: does a campaign launch and a reused one
  work, does extend change GetCampaignRemainingHours, does BP_RequestTicketPrice change the price.

## Daylight trails (2026-12-19, built and offline-tested, NOT yet loaded in game)
- Cause found for "too dark" complaints on Frosty Lane: open until 17:30 with bNightSkiing false, sunset 16:58
  (`UTimeSubsystem:GetSunsetHour`). Mellow Lane, Crispy Lane, Harebell Creek (21:00) and Snow Angel (18:00) too.
- `sp trails daylight [on|off]` (trails.lua): keeps unlit trails inside sunrise-sunset (rounded inward to 0:15)
  with `UTrailMapSubsystem:SetTrailHours`, checked every 15 s, so it follows the season. The player's hours are
  kept in `saved.lasting("trails")` (new in saved.lua: survives game restarts too), keyed by the trail map
  subsystem's full name + trail id; an hours edit by the player is adopted as theirs; a trail that gets night
  skiing gets its hours back; off restores them (another resort's, when it next loads). Trails with hours all
  after dark are left alone. Live `trails.daylight` / `trails.limited`; trails key adds "daylight".
- Plugin preset "Daylight trails"; key on page 2 row 3 col 2 (id 1e118687). Installed.
- Fix before first use: bNightSkiing is false even on fully lit trails, so daylight would have cut the user's
  three lit evening trails (Mellow, Crispy, Harebell: 100% lit, open to 21:00) at sunset. Now a trail counts as
  lit with night skiing or >= 90% coverage (lights.lua, checked read-only in game: 28 ms for 31 trails).
- Offline: test-daylight.ts 21 checks. Needs a reload (safe now: saved.lua is loaded), then check in game that
  SetTrailHours takes effect and shows in the trail panel, and that complaints stop at dusk.

## Trail lights (requested 2026-12-19 from a side chat; research done, placement NOT built)
- Goal: like the fan mods Auto Trail Lights / Better Trails (their GitHub repos return 404 now): place Tower
  Lights along a trail so the light zones cover it; report lit share.
- Read live: `UPlaceableRegistrySubsystem.AoESources` (all area effects; EffectKind 3 = Light). Tower Light
  `BP_TowerLight_C` (`/Game/Blueprints/Decorations/BP_TowerLight.BP_TowerLight_C`, row TowerLight): $820,
  refund $820, BuildingRadius 500 cm, conforms to terrain, max slope 22°, light radius 5000 cm. Lamp post 3000;
  rope-light anchors (ABarrierLightAnchorActor, on ABarrierRunActor.LightAnchors) 1000. The user has 19 towers,
  6 lamp posts, 59 rope-light anchors on 9 runs. Frosty Lane: 1144 m, 25 m wide, 11 curves, 3% lit.
- Built: `sp lights [trail]` (lights.lua) reports lit share per trail.
- **One-light test (2026-12-19, user approved, 22:04 game time):** `UGameplayStatics:BeginDeferredActorSpawnFromClass(pc,
  BP_TowerLight_C, {Rotation quat, Translation, Scale3D}, 1 AlwaysSpawn, nil, 1)` + `FinishSpawningActor` +
  `actor:FinalizePlacement()` placed `BP_TowerLight_C_2147243447` at -5619, 48229 (bottom of Frosty Lane, curve 10,
  right side, 10 m off the edge, slope 1.3°); terrain snapped Z 21979 -> 21974. Registry: towers 19 -> 20, light
  zones 84 -> 85; light zone kind 3 r 5000 active, plus a kind 2 r 600 (happiness) zone; unique PlaceableId,
  HubId 0 like existing towers. **No money charged** (balance unchanged). Frosty Lane lit 3% -> 9%.
  `UPlacementValidationComponent:ValidatePlacement` returned Valid even at 40° slope: don't trust it; use
  `GetSlopeAngleAt` (<= 20) and `TraceToTerrain(loc, hitTable)` (fills hit.ImpactPoint; towers sit ~14 cm above).
  Aim: the lamps (SpotLightComponents "NightSpot" + one more, pitch -30) point along the actor's forward (yaw), so
  spawn with yaw = bearing from the light to the nearest trail point. The test light was spawned at yaw 0 (131°
  off; the user saw it facing away). Placed buildings are Static (root Mobility 0): K2_SetActorRotation returns
  false; it worked with root:SetMobility(2), rotate, SetMobility(0) -> yaw -130.8. Tower Lights run 7:00-24:00.
  Camera: BP_SkiResortCameraPawn_C; the camera sits at the pawn and uses the controller's rotation, so
  pawn:K2_SetActorLocation(target - viewDir * 150 m, false, {}, true) centres a target (stays put).
  Distance: the user's own towers sit mostly 2-4 m outside the trail edge (one on the edge, one inside Lucky
  Refuge). The test light at 10 m looked too far to the user; moved 8 m along its aim to 2.0 m (-6142, 47623,
  21936; slope 3.0°). At 2 m the user found it too close (and thinks their own may be too), so it went to
  5.0 m (-5946, 47851, 21952), then on request to 7.0 m (-5815, 48002, 21963; slope 3.2°). The user settled on 7 m for this
  25 m trail and asked for the gap to scale with trail width: `lights.edgeGap(width)` = 0.28 x width, at least 3 m
  (10 m trail 3 m, 25 m trail 7 m, 36 m Harebell Creek 10 m). Measure from the edge of the curve section the
  light stands by (CorridorWidth varies per section).
  **Survives save + load (user checked 2026-12-19):** after loading, the light is BP_TowerLight_C_2147239288 at
  the same spot (-5815, 48002, 21963), yaw -130.8; 20 towers; no charge. Still unknown: bulldoze/refund (a refund
  of the free light would pay $820).
- Bug found by that load and fixed (loaded 2026-12-19: all 28 records moved to map keys, 28 limited): daylight records were keyed by the trail map
  subsystem's full name, which changes on every save load (_2147481519 -> _2147241161), orphaning all 28. Now keyed
  by the map path, old keys migrate automatically; test-daylight.ts 26 checks. The records' setClose (16.5) still
  matched the trails, so nothing was lost. Records show the user's own close as 17:00 for Frosty Lane and Snow
  Angel (were 17:30 / 18:00). Frosty Lane: the user set 17:00 by hand. Snow Angel: a bug, see next.
- Bug fixed 2026-12-19 (needs a SkiPanel reload): SetTrailHours rounds to the nearest half hour (asked 16.75 ->
  stored 17.0, 16.6 -> 16.5, 7.25 -> 7.5). Daylight rounded sunset to a quarter hour (16:45), the game stored
  17:00, and sync() read the mismatch as a player edit and adopted 17:00 as Snow Angel's own close (was 18:00).
  Daylight now uses half-hour steps (STEP 0.5); test-daylight.ts's stub rounds like the game, 27 checks, and fails
  10 with the old 0.25 step. Snow Angel's record was set back to 18:00 in game. All other 27 records were checked
  against the hours listed before daylight was first used: they match.
- Half-hour fix loaded 2026-12-19 16:57: unlit trails 7:30-16:30, records kept (Snow Angel own 18:00).
- **Placement tool decision (user, 2026-12-19): lights placed by SkiPanel are free** (no RequestExpense).
  Bulldozing one may still refund $820; not tested.
- Earlier: no reflected "place building at location" call. The build tool (UPlacementManagerComponent,
  UBuildDockComponent:OnPaletteItemSelected, APlaceableActor:FinalizePlacement) is mostly native. Next step is a
  one-light experiment on Frosty Lane, only with the user's OK ($820): spawn BP_TowerLight_C (deferred spawn),
  FinalizePlacement, then check registry/AoE counts, balance, coverage, bulldoze/refund, and a save + reload.

## Not verified yet
1. Pay loans, weather, speed and the other toggles through the plugin (same commands as the hotkeys, which were
   tested). Ask before weather or speed presses; never change speed without asking.
2. Still open from before: staff buttons (winter retest: read
   `StaffManagementMenuWidget.RosterRows[i].StaminaMeter.Percent` with the Staff menu open, over 3+ game hours at
   about 100 real seconds per game hour; normal decay is 3.33 per hour), Hold 35°F, Cheer guests,
   Speed 20x hold, whether "Mark groomed" grooms the snow.

## Working rules (from the user)
- Never change game speed without asking. Ask before live tests that noticeably change the resort.
- `tools\reload-skipanel.ps1` restarts SkiPanel in game. Once saved.lua is loaded it keeps tweaks, the temperature
  hold and the money freeze, but always drops a held speed: tell the user.
- No Claude attribution in commits. Use `bun`/`bunx`, never npm/npx; run the Elgato CLI as `bun run streamdeck`
  inside `streamdeck\plugin` (`bunx streamdeck` elsewhere fetches an unrelated npm package).

## Wind (research 2026-12-19, read only; user asked about wind holds)

- `UWeatherSubsystem:GetWindSpeedMph()` / `GetWindDirectionDegrees()`. Live: 25.3 mph during weather 2; 3 lifts
  "Operating / Slowed for wind: 27-30 mph at top" (`ALiftActor:GetStatusReasonText()`). Wind is stronger at the top.
- Wind comes from the forecast: each `FForecastEntry` has `WindSpeedMph`, `WindDirectionDegrees`, `WindEvent`
  (EWindEvent None 0, Chinook 1, PostFrontal 2). 25 slots; weather 3 slots carry 23-40 mph, clear ones 4-7.
  The current speed and `TargetWindSpeedMph` are only in `FWeatherSaveData`, not reflected on the subsystem.
- Per-lift wind-hold limit (`bWindHoldOverridden`, `WindHoldMph`) is only in `FLiftSaveData`; the lift panel's
  WindHold up/down/reset buttons set it. Not reachable from Lua directly.
- **Live test 2026-12-19 (user approved):** capped WindSpeedMph at 10 on the current and later slots (12 of 25;
  originals kept in a scratch file). The live wind eases toward the current slot's speed, faster when far off:
  24.6 mph at 12:38 -> 17.2 at 13:25 -> 11.9 at 14:24 (about 8 mph per game hour at first). It went below the
  old 17 and stayed falling while the 40 mph slot became current at 13:41, so the cap drives it. Lift wind holds
  ("Slowed for wind") went 3 -> 1 -> 0 by 13:37 as the top wind fell under about 20 mph.
- **Built and loaded 2026-12-19 17:16:** (on in game: 9 test slots adopted with their originals + 2 new capped = 11;
  wind 8 mph, 0 lifts slowed; deck Wind key "Wind / 8 mph / calm ≤10", toggle lit) `skipanel/features/wind.lua`, `sp wind | calm [on|off] |
  cap <mph>`. Lasting section "wind": on, cap, slots "<map>#<start hour %.3f>" -> {mph = own, set}. A 10 s loop
  caps current and later slots while on (new slots too), drops records of past slots, adopts a slot's new speed if
  the game changed it, and puts own speeds back when off (also for another map once it's loaded again).
  State `wind = {calm, cap, mph, slowed}`; plugin display "Wind" and toggle preset "Calm winds". Keys on page 2:
  toggle row 3 col 3 (dcf9a5d9, weather.svg / weather-on.svg), display row 3 col 8 (36566d9e).
  test-wind.ts 16 checks. Not yet seen in game: switching it off (puts originals back), a game restart.
- Original plan: "Calm winds" toggle that caps WindSpeedMph on forecast slots (as weather.lua edits
  slots), re-applied as new slots appear; first test whether the live wind follows a capped current slot and how fast.

## Auto trail lights (built 2026-12-19)

- `lights.plan(curves, sources, siteOk)` (pure, test-plan.ts 13 checks): samples every 5 m on 5 lines; candidate
  sites edgeGap(width) outside either edge, square to the trail, facing it; greedy by "pushes the first dark
  sample furthest along", then most new samples. 1 km straight 25 m trail: 12 lights, alternating sides.
- In game: site check = TraceToTerrain from Z 1e6 (works) + GetSlopeAngleAt <= 20, >= 2.5 m outside every
  trail's edge, >= 10 m from buildings, >= 8 m from a lift's terminal-to-terminal line. Borrows a placed Tower
  Light's ValidationComponent. Spawn as in the one-light test with the yaw as a quaternion; free.
- Dry run on Frosty Lane: 15 lights, 11% -> 100% (plan sampling; `sp lights` said 9%), 0.05 s; sites turned
  down: trail 41, lift 10, building 5, slope 1.
- **Placed 2026-12-19 17:21 (user approved):** `sp lights place frosty` built 15 free Tower Lights (towers 20 -> 35,
  light zones 85 -> 100, all registered, not preview, balance not charged); Frosty Lane 100% lit. The command said
  "0 placed, 15 failed": FinalizePlacement() returns nothing, so the old check failed; now checks bIsPreview.
  14 lights exactly 7.0 m out, aim within 3°. Light 2 (-1656, 104344) is 7 m outside its own stretch but 5.2 m
  from another part of the bend (aim 23° off that part): plan now keeps sites >= NEAR_GAP 0.9 x gap from every
  stretch (hairpin test: 4.0 m without, 7.0 m with). That light was left as placed.
- User: all lights are partly hidden by trees. Trees live in `UObstacleDataManager` (FindFirstOf
  "ObstacleDataManager"): Obstacles (FObstacleData Location, Type 0 = Tree, ClearingCost), ClearedZones.
  Calls: GetObstaclesInRadius(center, r) -> Lua table whose items need :get(); DoesSegmentIntersectTrees(a, b,
  clearance); EstimateClearingCostInRadius(center, r); ClearObstaclesAlongLine(a, b, halfWidth, bRecordExpense);
  ClearObstaclesAlongCorridor(path, halfWidths, bRecordExpense, bClearTreeCanopies); ClearObstaclesInBox(...).
  Read only so far: all 15 new lights' line to the trail is blocked; 34 trees in strips from 3 m behind each light
  to 10 m in front, 12 m wide; clearing estimate $580.
- **Cleared 2026-12-19 (user approved):** ClearObstaclesAlongCorridor({3 m behind, 10 m ahead}, {600, 600},
  bRecordExpense true, canopies true) per light: all 34 trees gone, every line open (DoesSegmentIntersectTrees
  false), estimate $0 after. No charge visible in the balance.
- Built in: `sp lights place` now clears the same strip in front of each new light (to gap + 3 m);
  `sp lights clear <trail>` clears toward the nearest trail point for every Tower Light within 15 m of the edge,
  the player's own too. Both are offline syntax-checked only; not yet run in game (needs a reload).
- User: the corridor clearing was too keen behind the lights; wants ~225° in front. Now: trees in the strip AND
  within 112.5° of the aim, each cleared with ClearObstaclesInBox(trunk, 150 cm half extents, expense, canopies).
  test-plan.ts checks the wedge (0°/90°/101° felled; 124°/180°/out of reach kept). Box clearing per tree not yet
  tried in game. The Frosty Lane trees already felled behind the lights can only be replanted. Don't run
  `clear frosty` without asking: one of the user's own towers (gap 12.3 m) is in range.
- Selected trail (for a "Light selected trail" key): `UTrailMapSubsystem:GetCurrentTrailId()` (also
  SetCurrentTrailId). With nothing chosen it read 81, not a registered trail (maybe the editor's next id); two
  TrailEditWidget instances report visible. With Frosty Lane selected it still read 81: not the selection.
  The selection is the in-viewport UTrailEditWidget's NameEditBox text ("Frosty Lane"); a second instance, not in
  the viewport, holds the name too. `lights.selectedTrailName()`; `sp lights plan|place|clear selected`; link
  state `lights = {selected, lit}`; plugin display "Lights" ("Lights / <name> / N% lit", "select a trail").
  Deck: page 2 row 3 col 4 (8f9a4c8a, resort.svg), press = `lights place selected`. Checked in game via the
  bridge: selected Frosty Lane, 100% lit, plan 0 lights. Needs a SkiPanel reload for the key's live value.

## More guests, rebuilt (2026-12-19, loaded in game)
- User report: the More guests key did nothing. Cause: `ExecuteConsoleCommand` sets engine CVars (t.MaxFPS
  144 -> 143 -> 144 read back) but the game's own CVars stay at -1 whatever the world context or player
  (`Guests.TargetOverride`, `.PowderDayStrengthOverride`, `.SnowboarderFraction`): locked in the release build.
  So the old forced target and Powder day never worked; the key watched `guests.target>0`, never true.
- A later jump to ~700 guests (18:30 game time) was the game's own: calendar entry "Holiday Peak" (demand x2,
  game hours 415-429) plus an evening wave, mostly walking; it thinned within minutes.
- Now `sp guests more [x]|off` scales `TimeSubsystem.CachedBiomeSettings.MonthlyClimate[i].GuestDemandMultiplier`
  (DA_BiomeSettings_Tahoe, 12 months, 1-based in ForEach: 0.1 0.1 0.15 0.3 0.7 1 1 1 0.9 0.6 0.25 0.15), all
  months, default x2. Originals in `saved.get("guests").demand`, factor in `.factor`; off restores them (and an
  old `S.cap` if one is left). Writing struct fields through `e:get()` sticks (checked: x2, read back, restored).
  Link state `guests.more`; the guests key shows "guests x2"; toggle preset `guests.more>0`. The deck's existing
  key (page 2 row 4 col 2, 99d5faa8) was switched to that watch. `sp powderday` now errors with the reason; the
  Powder day key (page 2 row 2 col 1, bda163c2) is left in place, the preset removed.
- Other demand inputs found (not changed): campaign `GuestBonusPct` (only while running), event calendar
  `Entries[i].DemandMultiplier`, ticket price. Reputation `BaseGuestPopulation` (580 at level 4) is only a copy
  via `GetLevelConfig`. The day's target breakdown (`FDailyGuestTargetBreakdown`: season, snow, lodging, terrain,
  lift capacity, clamp) isn't reflected; `BuildingManagementWidget.InfoDemand*Label` show it while that building
  info tab is open. `GuestSimulationSubsystem:GetDebugStats()` = "Guests: N | Skiing | Walking | InBuilding ...".
- Live: a SkiPanel reload with it on (17:36) logged "remembered guests"; demand stayed x2, originals kept.
- Offline: test-features2.ts 22 checks (x2 every month, x3 from originals with no stacking, bad factors, saved
  originals, off restores demand and an old cap, powder day error). `bun test`, tsc ok.
- Not confirmed: whether x2 raises the day's target (Demand tab never open; 48 -> 124 guests by 10:37 in month 6).
  The user switched it off at 21:30 (real time).
- Morning with 0 skiing / 0 on lifts (month 6, 7:26-11:05): only Vern's Cruiser started at the base village
  (~70 m from the Ticket Office), and it read 23% condition with 7 riders that day, so it was most likely down.
  Eagle Connector and Harebell Skyway start at its top; the rest start higher. The user built Nova Chair (4-seat,
  speed x1.4) next to the base the same day: 387 rides, all of them laps, since nothing off its top reaches another
  lift. By month 8, 7:23 Vern's, Eagle and Harebell read 100% (repaired); Nova Connector 36%, Zenith 63%.
  Guest records: `GuestState` (Hints.bCantFindLift, Stats.LiftRides/RunsCompleted, bHasLiftTicket) in
  `GuestSimulationSubsystem.Guests`; `GuestHotState` (ActivityState `EGuestActivityState`, WalkReason
  `EWalkReason`: Normal, NoSnowDetour, EgressToGraph, StuckRecovery, FlatStall) in `.GuestsHot`, same order.
  `ALiftActor`: GetCondition, GetRidersToday, GetStatusLabelText, OpenHour/CloseHour, MinOperatingSnowDepthCm 10.
- Night hours (user asked 2026-12-19): after `sp lights place` (also when nothing needed placing) a trail that is
  >= 90% lit gets its close moved to the standard night close = most common close among the other lit trails
  (later on a tie; 21:00 if none), never earlier; open kept. `lights.nightClose`, test-plan.ts 4 + 4 checks.
  Live read: lit trails Mellow, Crispy, Frosty, Harebell 21:00 and Snow Angel 18:00 (lit by Frosty Lane's new
  lights; Daylight gave back its own 18:00) -> standard 21:00. Loaded 17:36 (Lights key reads "select a trail"
  with no panel open); a press that extends hours hasn't been tried in game yet.
- Slip: commit d274172 also swept in the More guests session's guests.lua (staged the whole Scripts folder).

## Hiring cap (user asked 2026-12-19; read only so far)

- `UStaffSubsystem`: GetHiringPool() (Lua table of FStaffMember, :get()), HireFromPool(StaffId), GetRoster(),
  GetUnassignedStaff(), GetStaffCount(role), GetMaxStaffPerBuilding(role), GetDailyWage(role). Pool lives in
  FStaffSaveData.HiringPool with HiringRngSeed; no reflected pool-size or staff-cap setting in
  UStaffSettingsDataAsset (RoleConfigs only carry BaseWage, MaxPerBuilding).
- Live: pool 14 (Liftie 5, Ski Patrol 3, Groomer 3, Maintenance 3); roster 42, unassigned 0; max per building
  5/4/5/5 (Staff x2/bldg on). Staff menu (UStaffManagementMenuWidget.HiringRows) has 14 rows, all HireButtons
  enabled; tab label "Hiring 11". So no disabled hire button; asked the user what the cap looks like.
- User: zero maintenance applicants when needed. Pool 14 -> 11 a few minutes later (the 3 maintenance gone,
  probably hired). No reflected refill call; only HireFromPool and the OnHiringPoolChanged delegate. StaffSubsystem
  has OnMonthChanged / OnYearChanged handlers (callable) and a log category Staff_Hiring in the binary. Guess: pool
  refills monthly. Watching (scratchpad pool-watch.sh, read only) to see when new applicants appear. Idea, not
  tried: calling OnMonthChanged(current month) to force a refill (unknown monthly side effects; ask first).
- Watch 1 (pool-watch.ps1 + pool-diff.lua in scratchpad): game 9:09 -> 11:05 (2 game hours, then paused), pool
  stayed 11, nobody new. So no hourly refill; daily or monthly still open.
- Watch 2 started at day-19 00:40 (total 456.7): pool had grown 11 -> 19 between 11:05 and 00:40 while nobody
  watched, so the refill is probably daily at midnight. Watcher runs up to 4 h to catch the next one.

## Apres party (user asked to "build it out", 2026-12-19; read only so far)

- "Apres Party" is a marketing campaign, not its own system. SeasonCampaigns (3 per season, UI has 3 cards)
  changes by season: now VIP Experience (running, 61.8 h left), Powder Chasers $1,500, Holiday Rush $26,500; no
  Apres Party, so the deck's Apres Party key has nothing to launch. FMarketingCampaign.ApresBias 0-1 (VIP 0.4,
  Holiday 0.2, Powder 0). No reflected pool of all campaigns (EconomySettingsDataAsset has none).
- Apres venues: BuildingActor:HasAnyCapability(4): Irish Pub x2, Counter Bar x2, Wine Bar x1, Base Lodge x1.
  UGuestInteractionProcessor.ApresBarApresRegenPerGameMinute read -0.012 (via FindFirstOf, may be the CDO),
  DanceSlotShare 0.35. FGuestNeeds.Apres; EGuestArchetype.ApresFiend; ERevenueCategory.Apres = 2.
- Idea: "Apres Party anytime": borrow an unused campaign slot (rename, +16% guests, high ApresBias, 8 h), launch
  free, restore the slot after. Unknowns: setting the FText name, what ApresBias does in practice.
- Built (not yet loaded): marketing.lua M.party / checkParty / start. `sp campaign party|apres` (the deck's
  "campaign apres" key) launches the season's own party if it has one, else borrows the cheapest idle slot:
  name "Apres Party" (with accent), $500, +16%, SkillBias 0.5, ApresBias 1.0, 8 h, bUsed false; cost added
  first. Original kept in lasting "party"[map]; a 10 s loop marks it started, gives the slot back (own values,
  bUsed as it was) once it stops running, or after 120 s if it never started. Leaves a slot alone if it no
  longer holds the party (new season / older save). Checked live first: writing slot fields and
  DisplayName = FText("Apres Party" with accent) both stick and read back. Offline: test-party.ts 15 PASS.
  While a slot is borrowed, that campaign's own key (e.g. "campaign powder") finds nothing.

## Auto-promote (user asked to plan, 2026-12-19; read only so far)

- UStaffSubsystem: CountPromotionsAvailable(), GetRoster() (FStaffMember.bPromotionAvailable, Traits,
  PromotionsApplied, ID), GetPromotableTraits(ID) (Lua table, :get()), BP_RequestPromoteStaff(ID, trait)
  (queued, untested). Settings.TraitConfigs has each trait's role, universal / hire-only flag and description.
  Live: 2 promotions ready, both Maintenance; each could pick 9 traits (5 universal + the role's own not held).
- User values guest happiness and faster fixes; stamina matters less (SkiPanel tweaks it). Draft order:
  Patrol Field Medic > Safety Hawk > Avalanche Eye; Liftie Greeter > Dispatcher > Quick Hands; Groomer Gearhead >
  Lead Foot > Heavy Hauler; Maint Quick Fix > Jack of All Trades > Preventive > Snow Hand; then Fleet Footed >
  Fast Learner; stamina last (First Responder, Night Owl, Workhorse, Mentor, Tireless, Quick Rester).
- Built and loaded 21:58: staff.lua M.promoteAll / pickTrait / promotionsReady (state staff.promotions);
  `sp staff promote`; plugin display "promote" ("Promote / N ready"); deck page 2 row 3 col 5 (id 395054f9,
  resort.svg, press: staff promote), showing "Promote / 2 ready". BP_RequestPromoteStaff not yet pressed live.
  Offline: test-promote.ts 8 PASS. Same reload loaded the Apres Party (a7687c4); not yet pressed live (the
  user's 21:48 press hit the old code: "no campaign called 'apres'").
- User pressed Promote 2026-12-19: "promote works great" (BP_RequestPromoteStaff works live).

## Auto snowmaking for a trail (user asked 2026-12-19; read only so far)

- ASnowblowerActor (BP_Snowblower_C, /Game/Blueprints/Buildings/BP_Snowblower.BP_Snowblower_C), 16 placed:
  ConeLength 9000 cm, ConeHalfAngleDeg 50, SnowDepthPerGameHour 1.6, BlowDurationGameHours 1, TargetDepthCm
  (30-168 as set), StartBelowTempC -2.2, bAutomationEnabled true, OperatingCostPerMinute 10. Setters:
  SetTargetDepthCm, SetStartBelowTempC, SetAutomationEnabled, SetBlowing. Snow is simulated on the GPU
  (USnowSimulationSubsystem render targets), so depth isn't readable from Lua. The panel groups blowers per
  trail (USnowblowerPanelWidget.TrailGroup, "start trail group", "apply to group").
- DepositDecal sits on the actor (no offset), size (5000, 9000, 9000), turns with the actor yaw: the cone
  most likely points along the yaw. The player's blowers all have yaw in 90 degree steps; distance from the
  nearest trail edge 3-24 m (typically 7-14 m) for 10 of them, 57-112 m for 5; several face away from the
  nearest trail (90-170 deg off), so facing may matter less than thought, or they serve another trail.
- Plan: reuse lights.plan with a cone test instead of a circle (and several aim angles per site), free
  placement like the Tower Light, a "Snow" key for the selected trail. Next: place one test blower and have
  the user look at its cone.
- Test blower placed 2026-12-19 by Home Free (id 83, 69 m wide, 1316 m, 10 curves): BP_Snowblower_C_2147025102,
  curve 5 middle, 10 m off the edge, yaw 118 (square into the trail), slope 14; spawned like the Tower Light
  (BeginDeferredActorSpawnFromClass + FinishSpawningActor + FinalizePlacement): valid, not preview, automation
  on, target 30 cm (default). Camera moved to it. Waiting for the user to look at the cone.
- Light gap on wide trails: Home Free's 41 lights sit 19.4 m out (0.28 x 69 m); the user finds that a bit far.
  Home Free is only 68% lit (50 m light radius vs 19 m gap + 69 m width). Gap rule needs a cap.
- User confirmed the test blower's cone points into Home Free (follows the actor yaw).
- Built (not loaded yet): snowmaking.lua (`sp blowers [trail] | plan | place`, state blowers {selected,
  covered}). lights.plan now takes a shape (lights.circleShape(radius) by default; snowmaking.shape(len, half)
  = cone at 0.9 x length and 0.9 x half-angle, gap 10 m, aims 0/+-20/+-40 off square), samples counted per
  window for speed; lights results unchanged (test-plan.ts ALL PASS). Exposed lights.findTrail, siteChecker,
  point, tangent; sites carry aim. New blowers copy the settings of a blower already covering the trail; trees
  felled tree by tree inside the cone up to 3 m past the trail edge (toward the trail). Offline
  test-snowplan.ts: 13 blowers/km on 25 m, 23/km on 69 m, all PASS. Plugin display "blowers" ("Snow / <trail> /
  N% covered"), deck page 2 row 3 col 6 (id e751d9b5, weather.svg, press: blowers place selected).
- Loaded 22:25 (clean). `sp blowers plan home free`: 5% covered now (the test blower), 36 snowblowers -> 100%,
  no site refused, 0.11 s to plan. Nothing placed yet.
- Page 2 regrouped by colour (2026-12-19, user: the busy row was disorganised). Row 2 (blue): Powder day (0),
  Calm winds (1, dcf9a5d9), Snow (2, e751d9b5), Wind live (6, 36566d9e), Snowmaking live (7). Row 3 (orange):
  Daylight trails (0, 1e118687), Lights (1, 8f9a4c8a), Staff x2/bldg (3, 1c802e5b), Promote (4, 395054f9),
  col 7 empty. 0-based columns.
- Hiring pool, watch 2 result: pool 19 at day-20 00:40; 10 hired through the day (left 10:03-15:30); then at the
  next day change (first seen 02:28, total 482.5; midnight = 480) the whole list was replaced: 18 new
  (6 Maintenance, 5 Groomer, 4 Ski Patrol, 3 Liftie), the 9 left over gone. So: a fresh list of ~18-19, all
  roles mixed, once a day at midnight. No reflected call to force it.

## Light gap cap, Home Free move, Shorty's Escape (2026-12-19)

- lights.edgeGap capped at MAX_EDGE_GAP_CM 1000 (user: "cap the light gap at 10m"); 25 m trail still 7 m.
- lights.plan: when no candidate at the planned gap is accepted for a dark spot, FALLBACK_EXTRA_CM 5/10/15 m
  further out are tried (shape.fallbacks for others). Unchanged results where the gap works (test-plan.ts).
  Not loaded yet (needs a reload); live planning tried via dofile of the new file.
- Moved Home Free's lights (SetMobility 2, K2_SetActorLocation / Rotation, SetMobility 0) from 19.4 m to
  10 m: 36 at 10.0 m, 1 at 15 m (fallback), aim within 1 deg; 4 at 19.4 m left (nearer another trail). Trees
  felled 0. Home Free lit 68% -> 95%. Its close moved 17:00 -> 21:00 with lights._extendHours (night rule).
  Slip: the move script ran twice (first run's output didn't show), and the second overwrote the undo file;
  scratchpad homefree-undo.txt now holds approximate old spots (19.4 m out on the same line, z unknown).
- Shorty's Escape (id 85): 82% lit, below LIT_ENOUGH 0.9, so its 17:00 close stayed (the player's own;
  daylight on but no record). 44 dark spots refused (slope 51, building 4); with the fallbacks still 42
  (slope 212): steep on both sides. Asked the user how to treat it.
- User chose to lower the bar: lights.LIT_ENOUGH 0.9 -> 0.8 (trails.lua comment, README daylight row). Only
  Shorty's Escape (82%) crosses it; mostly-lit trails now: 13 at 100%, Lucky Refuge 99, Hoss's Launch 97,
  Home Free 95; below: Ice Ice Baby 75, Upper Kicker 59. Not loaded yet.
- Offline tests updated for today's changes: test-daylight gap check (cap), test-features2 econ stub
  GetFullName (Apres Party map key); old More guests / Powder day checks dropped from test-features2 and
  test-saved (guests.target was replaced by guests.more in the More guests session). All suites pass.
- Loaded 22:45 (clean): LIT_ENOUGH 0.8, gap cap 10 m, fallbacks live. Shorty's Escape close moved
  17:00 -> 21:00 with lights._extendHours.
- Trail keys' titles shortened (user: names ran off the keys): format.ts shortTrail packs the name into at most
  2 lines of 8 characters ("Shorty's / Escape", "Old / Joe's..."), and the last line is just "82%".
  Lights: "Lights / <name> / N%"; Snow: "Snow / <name> / N%". Installed; not yet seen with a trail selected.
- "Easy Street 100% with neither": the user made a second trail named Easy Street (id 137, 234 m, 24 m from
  Home Free) while the first (id 123, 525 m, 12 lights at 12.3 m and 8 blowers at 10 m) still had that name;
  the keys find the selected trail by the panel's name box (UTrailEditWidget has no trail id) and took id 123,
  so they said "nothing to place". The user renamed id 123 to Chillax Run; then it worked.
- Guard (not loaded yet): lights.findTrail errors "N trails are called 'X': rename one" when the name repeats;
  lights.state / snowmaking.state return same = N, and the keys show "Lights / <name> / 2 same / name!".
- Duplicate-name guard loaded 23:20 (clean).
- "Home Free too dark" study (read only, 23:2x, night): FGuestHotState (GuestSimulationSubsystem.GuestsHot) has
  WorldPosition, CurrentTrailId and bLitByFixture - the game's own lit test; FGuestState.Hints has bOnDarkTrail
  and DarkExposure. 1470 samples of guests near Tower Lights (none within 40 m of another light kind), fitted:
  a Tower Light lights ~37 m from its base, front half only (half-angle 75-90 fits the same, 89% agreement;
  circle centred ahead fits no better). Lit share by distance in front: 100% to 30 m, ~75% 30-35, ~40% 35-40,
  ~0 past 40. SkiPanel's model (50 m EffectRadius, all round) agrees 50%: it never says dark, too optimistic.
  Other kinds: BP_LampPost_C radius 30 m (25 placed), BarrierLightAnchorActor 10 m (59), Tower 50 m (158).
- Game-like coverage (Tower = 37 m fan +-75, others 0.74 x radius; centre, edges and quarter lines every 5 m):
  Home Free 65% (SkiPanel 94), Shorty 54 (82), Easy Street 41 (99), Snowy Wall 20, Snow Angel 49, Falcon 58,
  Lucky Refuge 58, Hoss 60, Pika 60, Chillax 67, Mellow 96, Crispy 98, most others 64-78.
- Home Free is 69 m wide: centre line 34.5 m from each edge, at the light's limit. Re-plan with the game-like
  shape: ~40 more lights, 66% -> 80%, ~270 centre samples unreachable at any set-back (10/5/3/1.5 m alike).
  4 Tower Lights (and 5 barrier lights) already stand inside some trail corridor, so on-trail may be allowed.
- User placed ~24 Tower Lights down Home Free's middle by hand (on-trail placement works) and says it's lit now.
- Light model fixed (not loaded yet): lights.sources() gives each light r (lit reach), a facing fan (fx, fy, cos)
  for BP_TowerLight_C (TOWER_LIT_CM 3700, TOWER_HALF_DEG 80) and zone (EffectRadius); other kinds round at
  LIT_RANGE_RATIO 0.74 x EffectRadius (unmeasured). coverage() samples 5 lines (was 3). trailCoverage adds
  zone = the old 50 m-circle measure. Planner default is towerShape (95% reach, 90% fan, aims 0/+-25):
  ~29 lights per km on a 25 m trail (was 14); a 69 m trail can't be lit from its edges (centre skipped).
- Daylight trails is ON, and is held on cov.zone (trails.lua) so it doesn't cut trails that now read 40-78%;
  switch it to cov.coverage once trails are re-lit. extendHours (Lights key) uses the real coverage.
- Live, with the new file dofile'd: Home Free 89% (game: 116 of 158 guests lit, model 121, agree 139).
  Others: Upper Kicker 3, Snowy Wall 20, Easy Street 42, Ice Ice Baby 48, Snow Angel 53, Pika 61, Lucky 62,
  Hoss 63, Chillax 66, Eagle 68, Crystal 69, Fuzzy 71, Icy Wander 76, Frosty 76, Harebell 83, Shorty 94,
  Mellow 97, Falcon 98, Crispy 98.
- Not done: the planner never places on the trail itself; a centre row for wide trails would be the next step.

- Loaded 23:28 (clean): tower reach 3700, fan 80; sp lights reads Home Free 89%, Snowy Wall 20%. Trail closes
  unchanged (18 at 21:00, 24 at 17:00), so the Daylight trails hold works.

## Demolishing trails (2026-12-19/20)
- `UTrailMapSubsystem:UnregisterTrail(id)` = demolish. Its broadcast reaches the game's own handlers (grooming,
  guests, staff, hub connectivity, trail visuals): the trail line leaves `TrailVisualizationSubsystem.SpawnedTrailLines`
  and no `TrailNodes[].ConnectedTrailIds` points at it. No charge, no refund, no UE4SS log errors (13 trails).
- `AActor:K2_DestroyActor()` on a Tower Light: `PlaceableRegistrySubsystem.Buildings` and `AoESources` (both its
  area effects) drop it at once, no invalid entries left; no charge or refund (5 lights).
- The game's bulldoze UI: `UConfirmBulldozeDialogWidget`, `UBulldozeComponent` (not used). Placeables have
  `GetRefundValue()` (820 for a Tower Light, 6200 for a snowblower) and `UEconomySubsystem:RequestRefundExpense
  (Amount, EExpenseCategory)`; `sp demolish` refunds nothing since SkiPanel's own lights and blowers were free.
- `sp demolish` (`features/demolish.lua`): "reaches only this trail" = covers some sample of it (every 5 m, five
  lines across) and none of any other trail; Tower Light = the measured 37 m +-80 deg fan, snowblower = its full
  cone (ConeLength, ConeHalfAngleDeg). Other trails are first rejected by a box round their curves. Closes the
  game's trail panel if it shows the trail, then unregisters it and checks it is gone. Exact name, id or
  `selected` only; `confirm` within 120 s of a preview of the same trail.

## Trail opening time (2026-12-19, loaded in game)
- `sp trails opening <time>` (trails.lua `setAllOpenHour`, `parseHour`): every trail's OpenHour to one time,
  half-hour steps (rounded); CloseHour never changes; trails closing by then are skipped and listed. With
  Daylight trails on, the new time becomes the player's own in the daylight records, then sync() runs, so unlit
  trails still wait for sunrise and switching daylight off gives back the new time.
- Live test on all 43 trails: 8:15 -> 8:30 for 43; 17:30 -> 19 set, 24 skipped (close 17:00); 5:00 -> 19 at
  5:00, 24 unlit held to 5:30 by daylight; closings identical every time. Original hours (7:30/8:00/9:00) and
  daylight records (none) restored afterward; checked equal to the snapshot after a daylight tick.
- Stream Deck: page 2 row 3 col 3, "Open at 7:30" (command `trails opening 7:30`, resort.svg, id 19922100).
  Not pressed yet. The plugin's command.html hint mentions it, but the plugin isn't reinstalled (hint only).
- Basecamp lift test (user OK'd "lets try it"), quad A = BP_FixedChair4_C at (-6408, 3285), quad B at (-4952, 7873)
  as control, both Fast, 1021 m cable:
  - Writing ALiftActor.DispatchIntervalSeconds 8.0 -> 5.3 changes GetDispatchIntervalSeconds and the wait estimate
    only: riders stayed 64/game h (B 77). Chairs come at cable speed / spacing, and spacing was laid out at
    build as OperatingSpeed x DispatchInterval (7 m/s x 8 s = 56 m -> 36 chairs).
  - ALiftActor:RebuildChairMeshes(0) after the write re-lays them: 55 chairs, still Operating. Riders then
    101/game h vs B 78 (+58%, chairs x1.53). Queue still grew in the morning rush, slower.
  - Live only: likely back to 8 s / 36 chairs on load (economy row FourPersonFixed dispatch 8.0). Not yet a
    SkiPanel feature. Usage study session started (usage.lua logger, b4f92f8), loaded 23:50.

- Faster chairs loaded 00:03 (c4dad45, clean): sp lifts fast nova chair / uplift -> both 55 chairs at 5.3 s,
  remembered in lasting section "fastchairs" (orig from DT_BuildingEconomy). Quad A = Nova Chair, B = Uplift.
- Chairs key: page 2 row 2 col 5 (32b7cdcf, resort.svg, display "chairs", press `lifts fast all`). lifts.state()
  -> { faster, slower, wait, waitLift } (guest queue walk, cached 10 s); "Chairs / 2 fast / wait 4m". Plugin
  installed; SkiPanel side needs a reload.
- Chairs up/down (user's idea): lifts.faster()/slower() step every chairlift along STEPS 5.3/4.5/4.0/3.5/3.0
  (only 5.3 tried live); state.step = fastest interval set. Keys: page 2 row 2 col 5 (32b7cdcf) now press
  `lifts faster`, title "Chairs ▲ / 5.3s all / wait 2m"; col 6 (beb018f7) command `lifts slower`, "Chairs ▼ /
  slower". Also fixed: fast/normal cleared a global stateCache (declared below them). Before this load the user
  pressed the old key (`lifts fast all`): 4 chairlifts at 5.3 s.
- Chairs keys per selected lift (user: "only for the lift that is selected", "same mech as snow and light"):
  lifts.selectedName() = visible UBuildingManagementWidget.NameEditBox (lifts open in the building panel; live
  it read "Mid East Maint Shop", visibility 4); find("selected") refuses none / not a lift / shared name.
  faster/slower step one lift from its own place; state = { selected, interval, own, wait } or { selected, same }.
  Keys: 32b7cdcf `lifts faster selected` ("Chairs ▲ / Nova / Chair / 5.3s* / wait 4m"), beb018f7 `lifts
  slower selected`. Not yet seen with a lift selected; unknown whether a closed panel stays "visible".
- Correction: lifts don't open in UBuildingManagementWidget (it kept "Mid East Maint Shop" with Whirlwind Quad
  open). ULiftControlPanelWidget.ManagedLift holds the open lift (nil before any was opened; the widget is nested,
  IsInViewport false). lifts.selectedLift() uses it: the actor itself, so shared names can't mix lifts up.
  Live with the file dofile'd: Whirlwind Quad, 5.3 s (own 8.0), wait 222 s. Unknown: cleared on close?

- Loaded 00:13: Chairs key read "Whirlwi… / Quad / 5.3s* / wait 53s"; after the user closed the panel ManagedLift
  was nil and the key went back to "select a lift". Verified both ways.
