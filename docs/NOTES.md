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
Everything below was read live unless marked _untested_. Nothing has been changed in game yet.

### Money and loans — `UEconomySubsystem`
- Read: `GetBalance()`, `GetTotalLoanBalance()`, property `ActiveLoans` (TArray<FActiveLoan>: Tier, OriginalPrincipal,
  RemainingBalance, MonthlyInterestRate, PaybackMonths). Read the property, not `GetActiveLoans()` (UFunction array).
- **Verified 2026-12-19:** `AddFundsWithNotification(Amount)` changes the balance at once.
- **Verified 2026-12-19:** `BP_RequestRepayLoan(LoanIndex)` (0-based) is queued: nothing changes in the same call,
  the loan disappears about a second later and its remaining balance is charged. Repaying from the last index down
  keeps the other indices valid.
- Change (_untested_): `BP_RequestTakeLoan(Tier)`, `RequestExpense(Amount, Category)`,
  `RequestRefundExpense(Amount, Category)`.
- `ELoanTier`: Small=0, Medium=1, Large=2.

### XP / reputation — `UReputationSubsystem`
- Read: `GetCurrentXP()`, `GetCurrentLevel()`, `GetXPForNextLevel()`.
- Change (_untested_): `RequestAddXP(Amount, Source)`.
- `EReputationLevel`: SmallHill=0 … LegendaryResort=13 (14 levels).

### Weather — `UWeatherSubsystem`
- Read: `GetWeatherType()`, `GetBaseTemperature()` (°C), `GetHoursUntilNextWeatherChange()`, `GetDebugInfoString()`,
  property `ForecastTimeline` (TArray<FForecastEntry>: Weather, StartGameHour, WindSpeedMph, WindDirectionDegrees,
  WindEvent). About 23 entries, roughly one per game hour.
- The game can pin weather and temperature (`IsWeatherPinned`, `IsTemperaturePinned`, `ReleaseForcedWeather`,
  `ReleaseForcedTemperature`), but the force functions themselves are C++ only. No console command for it.
- Plan for "start a blizzard" (_untested_): rewrite upcoming `ForecastTimeline` entries to Blizzard/Snowing, and
  write `CurrentBaseTemperature` for temperature.
- `EWeatherType`: Sunny=0, Cloudy=1, Snowing=2, Blizzard=3. `EWindEvent`: None, Chinook, PostFrontal.

### Trails and grooming — `UTrailMapSubsystem`, `UGroomingSubsystem`
- Read: property `RegisteredTrails` (TMap<int32, FTrailInfo>: DisplayName, bIsGroomed, bManuallyDisabled, Length,
  OpenHour, CloseHour, …). 9 trails in the test resort.
- Change (_untested_): `SetTrailGroomed(TrailId, bGroomed)`, `SetTrailDisabled(TrailId, bDisabled)`,
  `SetTrailHours(TrailId, Open, Close)`. Unknown whether `SetTrailGroomed` also refreshes the groomed snow surface
  (that lives in GPU textures in `USnowSimulationSubsystem`, e.g. `GroomFreshnessRT`).

### Snow — `USnowSimulationSubsystem`
- No reflected function to add snow. Snow comes from the weather sim, so snowfall = forcing Snowing/Blizzard.
- CVar `SkiResortSimulator.Guests.PowderDayStrengthOverride` (0–1) forces today's powder-day rush.

### Staff — `UStaffSubsystem`
- `FStaffMember`: Role, Status, DailyWage, Traits, XP, bPromotionAvailable, PromotionsApplied, Stamina, bFurloughed, …
- The roster is not a reflected property; only `GetRoster()` / `GetStaffByRole(Role)` (UFunction arrays). Reading
  those crashed UE4SS 3 in Manor Lords; must test carefully in UE4SS 4.
- Change (_untested_): `BP_RequestPromoteStaff(StaffId, Trait)`, `HireFromPool(StaffId)`, `BP_RequestHurryStaff`.
- `EStaffRole`: SkiPatrol=0, Liftie=1, Groomer=2, Maintenance=3.

### Guests — `UGuestSimulationSubsystem`
- Read: `GetGuestCount()` (70), `GuestCap` (500), `MaxGuests` (15000), property `Guests` (TArray<FGuestState>),
  `TryGetAverageHappiness`. `FGuestNeeds`: Skiing, Apres, Rest, Hunger, Warmth, Shopping, Freestyle.
- CVar `SkiResortSimulator.Guests.TargetOverride` forces the concurrent guest target (-1 = off).

### Time — `UTimeSubsystem`
- Read: `GetTimeRate()`, `GetCurrentMonth()`, `GetDayOfMonth()`, `GetDaysPerMonth()`, `GetTotalGameHoursElapsed()`.
- Change (_untested_): `SetTimeRate(Rate)`, `SetTimeRateLocked`, `PauseTime()`, `ResumeTime()`.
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
