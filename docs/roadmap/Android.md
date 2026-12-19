# SipSensei for Android and Wear OS: build plan

Written 19 Dec 2026 for whoever builds it, a person or an agent. Read this first, then `CLAUDE.md` (the iOS rules, most of which carry over) and `docs/backup-format.md`.

**Status: not started.** The roadmap decides on an Android app only after the iOS launch. Nothing here is built yet; this is the plan.

## What stays the same

The Android app is the same app, not a new design. These rules from the iOS app apply unchanged:

- Everything works offline. No accounts, no sign-in, no server for the app itself.
- Goals are estimates, never medical advice; the goal is always editable.
- All amounts are stored in ml; units only change what's shown.
- Days end at the user's "Day ends at" time, not midnight. Day keys are text (`2026-11-02`).
- Days with no drinks are "no data", never zero.
- Only the phone saves drinks. The watch and widgets leave notes that the phone turns into drinks.
- The drop never dies or loses progress.
- Core logic has tests. UI is checked by hand.

## The contract between the two apps

The **backup file** (`docs/backup-format.md`) is the only thing both apps must agree on. Drinks move between iPhone and Android by exporting on one and importing on the other.

- Write and read exactly that format. Never rename a field; new fields are optional.
- `SipSenseiTests/BackupFormatTests.swift › testAFileFromAnotherAppImports` holds a file written the way Android would. Copy that JSON into the Android tests too, and add the reverse: a file exported by the iOS app must import on Android.
- **A backup never carries Premium.** It's plain JSON anyone can edit, so it must not unlock anything. (It doesn't today: no Premium value is in `Backup.settingKeys`.)

## Stack

| iOS | Android | Notes |
|---|---|---|
| Swift, SwiftUI | Kotlin, Jetpack Compose | |
| SwiftData (`Model/`) | Room | Same fields as the backup's Drink, Preset, Goal. Nutrients as a JSON column (per 100 ml). |
| UserDefaults (`SettingsKey`) | DataStore (Preferences) | Use the same key names, so backup settings map 1:1. |
| WidgetKit (`SipSenseiWidget/`) | Jetpack Glance | Same rule: widgets read a snapshot, never the database. |
| HealthKit (`Health/`) | Health Connect | Hydration records; optional, off by default. Sync IDs go in the record's client ID. |
| Local notifications (`Notifications/`) | WorkManager + notifications | `ReminderPlanner` logic ports as is. |
| StoreKit 2 (`Store/`) | Google Play Billing via RevenueCat | See "Premium on both" below. |
| watchOS app + WidgetKit faces | Wear OS app + Tiles + Complications | See "Watch". |
| WatchConnectivity (`PhoneWatchLink`) | Wearable Data Layer (`DataClient`, `MessageClient`) | Same message shapes as `Logic/WatchSync.swift`. |
| VisionKit barcode scan | ML Kit barcode scanning | Open Food Facts parsing ports as is. |

## Porting the logic

`SipSensei/Logic/` is plain Swift with no Apple UI, and each file has a test file in `SipSenseiTests/`. Port file by file, **tests first**: turn each Swift test into a Kotlin test with the same numbers, then write the Kotlin until it passes. The Swift tests are the spec.

Port in this order, since later ones lean on earlier ones:

1. Basics: `DayBoundary`, `VolumeUnit`, `DrinkMath`, `Summaries`, `DayGoals`, `GoalCalculator`, `HydrationPace`.
2. Data: `Backup` (with the format tests above), `DrinkCSV`, `DataWipe`, `QuickLogRules`, `EntryActions`.
3. Companion and progress: `CompanionMood`, `CompanionLines`, `DojoProgress`, `Challenges`, `Cosmetics`.
4. Stats: `StatsCalculator`, `StatsCards`, `StatsBrowse`, `StatsExtras`, `StatsCompanion`, `Habits`, `Sleep`, `Money`, `CaffeineInsights`, `AlcoholInsights`, `MonthlyReport`.
5. Platform glue last: `ReminderPlanner`, `WidgetData`, `WatchSync`, `PremiumStatus`, `PremiumAccess`, `PremiumFallback`, `OpenFoodFacts`, `Weather`.

iOS-only, no direct port: `Typesetting`, `ColorContrast` (redo for Material colours), `WidgetBridge` and `GoalService` (rewrite around Android's own APIs).

## Watch (Wear OS)

"Android watches" means **Wear OS 3 or newer**: Samsung Galaxy Watch 4 and later, Pixel Watch, and other current Wear OS watches. Older Samsung watches (Tizen) and fitness bands can't run apps and are left out.

The iOS watch app is the model: show the ring, the drop and the three ★ drinks, with a 3-second Undo. The phone saves; the watch only sends notes. No Health on the watch. The watch app needs the phone app.

- **App:** Compose for Wear OS, round screens first.
- **Tile** (swipe from the watch face): today's ring and the ★ drinks.
- **Complications** (`ComplicationDataSourceService`): `RANGED_VALUE` for the ring with today's %, `SHORT_TEXT` for the %, `SMALL_IMAGE` for the drop. Tapping opens the app.
- **Sync:** the phone sends the snapshot with `DataClient`; a watch tap sends a note with `MessageClient` after the Undo. Mirror `WatchSync` (the "applied" note ids and the 50-note limit).
- Test in the Wear OS emulator first, then on a real watch.

## Premium on both

**Not built yet; the plan exists.** Apple and Google are separate shops: Premium bought on an iPhone is invisible to Android, and the other way round. Both stores allow honouring a purchase from the other one, but something must link the two phones.

Decided so far (Roadmap §2, Monetization.md "Paying on an iPhone, later using Android"):

1. **At the Android launch:** Premium is bought separately on each platform, and the store description says so. Simple and honest; with a low price and a trial, few people mind.
2. **If many people switch:** a one-time **transfer code** with no account and no email. The iPhone shows a code; Android redeems it once. A service like RevenueCat keeps track of who bought what in which store. This adds a service to run and pay for, so only build it if it's really needed.

Open for the user: whether to start with option 1, or build the transfer code before launch.

## Order of work

Each phase ends with tests passing and a build on a real device.

1. **Set-up:** Android Studio, a Kotlin + Compose project in `android/` in this repo. One test and a "Hello" screen on the emulator.
2. **Logic:** the ports above, with their tests.
3. **Today and logging:** Quick log, the drop, the add screen. Backup import/export, so real data can come over from the iPhone.
4. **Stats, Dojo, Settings:** the free parts first.
5. **Widgets (Glance), reminders, Health Connect.**
6. **Wear OS:** app, tile, complications, sync.
7. **Premium and the tip jar:** Play Billing, with the same locks (`PremiumAccess`).
8. **Play Console:** a developer account (one-time USD 25), store listing, internal testing track.

## Still to decide

- Minimum Android version.
- Whether the Wear OS app comes with the first release or later.
- Premium: separate purchases at first, or the transfer code from day one.
- Package name, for example `com.notschebs.sipsensei`. Product IDs may differ from Apple's.
