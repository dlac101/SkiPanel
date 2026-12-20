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

## How to explore
- Lua types: `GenerateLuaTypes()` writes `ue4ss\Mods\shared\types\` (the game's own classes are in
  `SkiResortSimulator.lua`, enums in `SkiResortSimulator_enums.lua`). Regenerate after a game update.
- Live probing: `tools\run-in-game.ps1 -Code '...'` through the dev bridge (`dev_bridge = true`).
- The game is built from world subsystems: `FindFirstOf("EconomySubsystem")` etc. return the live one.

## Classes and objects (CL9963, probed 2026-12-19 in a running resort)
Everything below was read live unless marked _untested_. "Verified" means the change was made in game and checked.

### Money and loans — `UEconomySubsystem`
- Read: `GetBalance()`, `GetTotalLoanBalance()`, property `ActiveLoans` (TArray<FActiveLoan>: Tier, OriginalPrincipal,
  RemainingBalance, MonthlyInterestRate, PaybackMonths). Read the property, not `GetActiveLoans()` (UFunction array).
- **Verified 2026-12-19:** `AddFundsWithNotification(Amount)` changes the balance at once.
- **Verified 2026-12-19:** `BP_RequestRepayLoan(LoanIndex)` (0-based) is queued: nothing changes in the same call,
  the loan disappears about a second later and its remaining balance is charged. Repaying from the last index down
  keeps the other indices valid.
- Change (_untested_): `BP_RequestTakeLoan(Tier)`, `RequestExpense(Amount, Category)`,
  `RequestRefundExpense(Amount, Category)`. `EExpenseCategory`: Construction=0 … Other=7 … EquipmentFuel=15.
- `ELoanTier`: Small=0, Medium=1, Large=2.
- Marketing (read live 2026-12-19): `SeasonCampaigns` (TArray<FMarketingCampaign>: DisplayName, Cost, GuestBonusPct,
  SkillBias, ApresBias, DurationHours, EndGameHours, bUsed) held Powder Chasers $500 +19% 4.1 h, VIP Experience
  $16,000 +8% 71.2 h, Après Party $500 +16% 8.1 h. `IsCampaignRunning(i)`, `GetCampaignRemainingHours(i)`,
  `BP_RequestActivateCampaign(i)` take 0-based indices (TArray ForEach indices are 1-based).
- Tickets (read live): `GetTicketPrice()` (day) 120, `GetNeutralTicketPrice()` 120, `GetMaxTicketPrice()` 180,
  `GetTicketDemandMultiplier()` 1.0; set with `BP_RequestTicketPrice(ETicketType, price)` (_untested_).
  `ETicketType`: Day=0, AfternoonHalfDay=1, Night=2. The demand curve lives in `FReputationLevelConfig`
  (MaxTicketPrice, TicketElasticity per level), only reachable as a copy through `GetLevelConfig(Level)`.

### XP / reputation — `UReputationSubsystem`
- Read: `GetCurrentXP()`, `GetCurrentLevel()`, `GetXPForNextLevel()`.
- **Verified 2026-12-19:** `RequestAddXP(Amount, 4 /*Other*/)` adds XP at once; crossing a level is applied a moment
  later. `GetXPForNextLevel()` is the absolute threshold (e.g. 2000, then 5000).
- `EReputationSource`: HappinessTrickle=0, Marketing=1, Events=2, Milestones=3, Other=4.
- `EReputationLevel`: SmallHill=0 … LegendaryResort=13 (14 levels).

### Weather — `UWeatherSubsystem`
- Read: `GetWeatherType()`, `GetBaseTemperature()` (°C), `GetHoursUntilNextWeatherChange()`, `GetDebugInfoString()`,
  property `ForecastTimeline` (TArray<FForecastEntry>: Weather, StartGameHour, WindSpeedMph, WindDirectionDegrees,
  WindEvent). About 23 entries, roughly one per game hour.
- The game can pin weather and temperature (`IsWeatherPinned`, `IsTemperaturePinned`, `ReleaseForcedWeather`,
  `ReleaseForcedTemperature`), but the force functions themselves are C++ only. No console command for it.
- **Verified 2026-12-19:** the weather follows `ForecastTimeline`: when a slot's `StartGameHour` passes, the weather
  becomes that slot's `Weather`. Editing upcoming slots works (Blizzard arrived on schedule), and setting the next
  slot's `StartGameHour` to now + 0.02 makes the change happen at once (tested Sunny, then Blizzard).
- **Verified 2026-12-19:** writing `CurrentBaseTemperature` applies at once, then drifts back toward the game's target
  (about 0.35 °C per 0.05 game hours), so holding a temperature means re-applying it.
- **Verified 2026-12-19:** "Snowing" falls as rain when it's warm (seen at 42°F in May); with the temperature held at
  10°F the same weather falls as snow. So snow on demand needs both the weather and a cold temperature: `sp weather snow`/`sp blizzard` now hold
  -8 °C (or colder) until the forced weather ends (verified: snowing at 17.7 °F, held).
- `EWeatherType`: Sunny=0, Cloudy=1, Snowing=2, Blizzard=3. `EWindEvent`: None, Chinook, PostFrontal.

### Trails and grooming — `UTrailMapSubsystem`, `UGroomingSubsystem`
- Read: property `RegisteredTrails` (TMap<int32, FTrailInfo>: DisplayName, bIsGroomed, bManuallyDisabled, Length,
  OpenHour, CloseHour, bNightSkiing, SeasonFromMonth/ToMonth, …). 9 trails in the test resort; 31 in the user's.
  `SetTrailHours(TrailId, OpenHour, CloseHour)` exists (used by daylight trails and `sp trails opening`; verified
  2026-12-19 on all 43 trails: openings changed, every CloseHour untouched). Darkness: `UTimeSubsystem`
  GetSunsetHour / GetSunriseHour (16.96 / 7.04 in game month of 2026-12-19), IsDark, IsNoticeablyDark; guests carry
  `bOnDarkTrail` and `DarkExposure`, and complaint `TooDark` = 49. `bNightSkiing` is NOT set by lighting
  (false on fully lit trails) and has no reflected setter; nothing in the trail panel sets it either.
- Lights: `UPlaceableRegistrySubsystem` (Lifts, Buildings, Snowblowers, AoESources, AdjacencySources).
  `UAoEEffectComponent` EffectKind (Warmth 0, Apres 1, Happiness 2, Light 3), EffectRadius cm, bEffectActive.
  Tower Light 5000 cm ($820), lamp post 3000, rope-light anchor 1000. Trail curves: quadratic Beziers
  (StartPoint, ControlPoint, Endpoint), CorridorWidth (EndCorridorWidth 0 = same).
- **Verified 2026-12-19:** `SetTrailDisabled(TrailId, bool)` closes/opens at once; `SetTrailGroomed(TrailId, bool)` flips
  `bIsGroomed` at once. Unknown whether that flag grooms the snow surface (in GPU textures in
  `USnowSimulationSubsystem`, e.g. `GroomFreshnessRT`) or is only the "kept groomed" marking.
- No scriptable instant groom: no groom paint mode (`EPaintMode` has none), the shed's "Groom now" is a UI handler
  (`UShedTrailRowHandler:OnGroomNow`) that only exists while the shed panel is open. Snowcat sheds keep their own
  trail lists (game changelog). Instant grooming would need a native (C++) hook.

### Snow — `USnowSimulationSubsystem`
- No reflected function to add snow. Snow comes from the weather sim, so snowfall = forcing Snowing/Blizzard.
- Snowblowers, `ASnowblowerActor` (read live 2026-12-19, one in the test resort): OperatingCostPerMinute 10,
  SnowDepthPerGameHour 1.6 (cm), BlowDurationGameHours 1, TargetDepthCm 30.5, StartBelowTempC -2.2,
  bAutomationEnabled; `SetBlowing(bool)`, `IsBlowing()`, `GetCurrentEfficiency01()` (0 in summer).
  `FSnowblowerSaveData` keeps only target depth, start temperature and automation, so cost and rate edits are
  session-only. `FSnowblowerStartResult` (Started, Skipped, WarmestSkippedTempC) belongs to a non-reflected
  "start all" function.
- CVar `SkiResortSimulator.Guests.PowderDayStrengthOverride` (0–1) forces today's powder-day rush.

### Staff — `UStaffSubsystem`
- `FStaffMember`: Role, Status, DailyWage, Traits, XP, bPromotionAvailable, PromotionsApplied, Stamina, bFurloughed, …
- The roster is not a reflected property; only `GetRoster()` / `GetStaffByRole(Role)` (UFunction arrays). Reading
  those crashed UE4SS 3 in Manor Lords; must test carefully in UE4SS 4.
- Change (_untested_): `BP_RequestPromoteStaff(StaffId, Trait)`, `HireFromPool(StaffId)`, `BP_RequestHurryStaff`.
- Tuning lives in `Settings` = `/Game/Data/DA_StaffSettings` (`UStaffSettingsDataAsset`), all writable. Read live:
  BaseStaminaDecayPerHour 3.33, EventHandlingExtraDecayPerHour 10, HurryingExtraDecayPerHour 25,
  XPPerWorkingHour 6, BasePromotionXP 2000, GroomerBreakdownBaseChance 0.03 (+0.05 snowing), RoleConfigs base
  wages Ski Patrol 200, Liftie 120, Groomer 180, Maintenance 175. Edits are session-only (not saved); whether the
  sim caches values is _untested_.
- `EStaffRole`: SkiPatrol=0, Liftie=1, Groomer=2, Maintenance=3.
- Staff menu stamina bars (`StaffManagementMenuWidget.RosterRows[i].StaminaMeter.Percent`, name and status in the
  row's text widgets) are a snapshot taken when the menu opens: they don't move while it stays open. Reopen it to
  see current values. Checked 2026-12-19 with Tireless + Rest x10 on: idle staff went from 61.8% and 63.3% to 100%
  between two openings; working staff held steady. Staff tackling an event still dropped slightly (100 -> 99.4%)
  with all four decay settings at 0, so events have another small drain.
- More settings read live (2026-12-19): StaminaRecoveryPerBreakHour 30, IdleStaminaRecoveryPerHour 10,
  LowStaminaThreshold 1, BreakEndStaminaThreshold 100, PromotionWagePercent 0.15; `RoleConfigs[i].MaxPerBuilding`
  Ski Patrol 5, Liftie 4, Groomer 5, Maintenance 5 (`GetMaxStaffPerBuilding(Role)` agrees).

### Guests — `UGuestSimulationSubsystem`
- Happiness is 0–1 (average 0.77 live); `Budget` in dollars (average about $742).
- Read: `GetGuestCount()` (70), `GuestCap` (500), `MaxGuests` (15000), property `Guests` (TArray<FGuestState>),
  `TryGetAverageHappiness`. `FGuestNeeds`: Skiing, Apres, Rest, Hunger, Warmth, Shopping, Freestyle.
- CVar `SkiResortSimulator.Guests.TargetOverride` forces the concurrent guest target (-1 = off).
- Read live 2026-12-19 (summer): 87 guests, GuestCap 1200, MaxGuests 15000, `UReputationSubsystem:
  GetBaseGuestPopulation()` 580 at level 2.
- Console variables: read with `Default__KismetSystemLibrary:GetConsoleVariableFloatValue(name)` (verified: the
  guest CVars read -1); set with `ExecuteConsoleCommand(worldContext, "<name> <value>", pc)` (_untested_).
  The only gameplay CVars in the exe are `Guests.PowderDayStrengthOverride`, `Guests.TargetOverride` and
  `Guests.SnowboarderFraction`; the rest are camera, rendering, debug and performance switches.

### Time — `UTimeSubsystem`
- Read: `GetTimeRate()`, `GetCurrentMonth()`, `GetDayOfMonth()`, `GetDaysPerMonth()`, `GetTotalGameHoursElapsed()`.
- **Verified 2026-12-19:** `SetTimeRate(20)` ran the game at 20x, but the game dropped back to 1x by itself after
  about 10 real seconds (twice, near weather changes). `GetTimeRate`/`GetAchievedRate` sometimes read 0 while the
  game runs normally, so they aren't a reliable speed readout. Never change speed unless the player asks.
- Change (_untested_): `SetTimeRateLocked`, `PauseTime()`, `ResumeTime()`.
- The game already has "Skip to winter" (`UCalendarSubsystem.OnJumpedToWinter`).

### Achievements, cheats and the modded flag
- Saved per resort in `USkiResortSaveGame`: `bSandboxMode`, `bCheatInfiniteMoney`, `bCheatMaxReputation`,
  `SandboxGuestCap`, `ActiveMods` (TArray<FSavedModInfo>: ID, Version), `bModded`.
- No save-game object stays in memory while playing; the live flags are in non-reflected C++ state.
- The game has its own mod loader (`Source/SkiResortSimulator/Mods/ModLoader.cpp`) that fills `ActiveMods`.
- The exe's references to `ue4ss`, `UE4SS.dll`, `~mods`, `LogicMods`, `mods.ue4ss`, `mods.paks` sit with the Sentry
  and PostHog crash/analytics fields: they tag crash reports, they don't appear to mark resorts as modded.
- So a UE4SS-only mod most likely does **not** mark the resort as modded by itself. Setting `bModded` ourselves would
  need a hook at save time (open item).
- `UAchievementSubsystem` listens to balance, reputation, weather, staff, month and year changes.
- `USkiResortCheatManager` exists but has no reflected commands, and isn't created in a normal session.

### UE4SS tips
- `RestartCurrentMod()` (UE4SS 4) restarts the calling mod from Lua; `tools\reload-skipanel.ps1` uses it through the
  dev bridge, so no Ctrl+Home is needed after an edit. A restart rebuilds the Lua state and stops the mod's
  delayed-action loops; values written into game objects stay. SkiPanel's `skipanel/saved.lua` therefore keeps
  originals and holds in `<mod>/saved.lua`, tagged with `FindFirstOf("GameEngine"):GetAddress()` as a run id
  (stable within a game process, new on each start).
- Keys sent by the Stream Deck's Hotkey action (SendInput) are seen by `RegisterKeyBind`, including F13–F24.

### Stream Deck plugin tips (Stream Deck 8.0, SDK `@elgato/streamdeck` 3.0.8, 2026-12-19)
- Stream Deck downloads its own Node (`%APPDATA%\Elgato\StreamDeck\NodeJS\24.22.1`) and runs plugins with it; no
  system Node needed. The CLI (`@elgato/cli`) and the SDK both run and build fine under Bun 1.4.
- `Nodejs.Debug` in the manifest is passed to Node as command-line arguments in developer mode, so a value like
  `"disabled"` makes Node exit with code 1 before any script runs (Stream Deck logs only "Process stopped
  (unexpected): code=0x00000001"). Leave it out.
- `streamdeck restart` / `stop` deep links only work in developer mode (`streamdeck dev`); otherwise the log says
  "Feature only enabled in developer mode".
- Never `bunx streamdeck` outside `streamdeck\plugin`: bunx then fetches the unrelated npm package `streamdeck`.
- The plugin's PNG-only file is the marketplace `Icon`; key, action and category images can be SVG.
- The MCP `action_place` accepts settings for plugins without a settings schema, and `action_set_icon` takes an
  SVG path; for a two-state action set state 0's icon first, then state 1's.
- Stream Deck app logs: `%APPDATA%\Elgato\StreamDeck\logs\StreamDeck.log`.

### Stream Deck link, live test (CL9963, 2026-12-19)
- The game keeps running SkiPanel's loop when unfocused and when minimised (Win+D from full screen): commands
  queued through `commands.txt` were answered in about 250 ms either way.
- Key presses tested: +$100K, Hold 10°F, then release (`temp off`); all ok, values on the keys followed.
- `temp off` does not restore the old temperature: the base temperature stays where the hold left it until the
  game's next weather change.
- `GetGuestCount()` and the `Guests` array can disagree by a guest for a moment (count 1, empty list, off season).
- PowerShell 5.1 `Add-Content -Encoding utf8` writes a BOM to a new file; `link.lua` strips one now.
