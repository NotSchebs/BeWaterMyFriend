# Design decisions

The main choices behind SipSensei, and why. The full working notes for development are in [CLAUDE.md](../CLAUDE.md).

## The name

The app was first called BeWaterMyFriend. That phrase is linked to Bruce Lee and filed as a trademark, so the app was renamed SipSensei on 5 Nov 2026. The project, targets, folders and types use the new name; only identifiers that existing installs depend on (bundle ID, App Group, Health metadata key, widget kind, link scheme) keep the old one, and so does this repository's name.

## Principles

- **Estimates, not medical advice.** Every goal and value is an estimate. The goal is always editable; any automatic change is shown and can be overridden.
- **No guilt.** The drop never dies and ranks are never lost. No drink is said to dehydrate you by a specific amount.
- **Offline first.** Everything works without internet. Weather, location and the camera are optional and off by default.
- **Honest data.** Days without entries are "no data", never zero, so averages aren't pulled down by days you didn't log.

## Data

- **Stored in ml, shown in your unit.** Drinks are always saved in ml; fl oz is only for display and typing, so switching units never changes an amount. Nutrients are stored per 100 ml and scaled to the amount.
- **The day can end after midnight.** Every place that asks "which day?" goes through one rule (`DayBoundary`), built on the calendar so daylight-saving days have 23 or 25 hours. History, Stats, habits, goals and widgets are tested to agree (`DayEndAgreementTests`).
- **Each day keeps its own goal** (`DayGoal`), so changing today's goal never rewrites the past.
- **Database versions.** Every change to a stored field gets a new SwiftData schema version with a migration, tested against saved sample databases. If a database can't be opened, the app shows a recovery screen and changes nothing.
- **Backups are additive.** Importing adds what's missing and never deletes; rank progress only goes up.

## Apple Health

- Each drink's Health samples carry its sync ID, so edits and deletes reach Health too and a drink is never written twice.
- A delay before writing gives time to fix mistakes. A drink only counts as written once Health accepted something.
- The app only reads what it needs (weight, workouts, sleep) and only after asking.

## Performance

- Screens only load recent drinks; old goal days and streaks are kept in a small archive, updated once a day. Tested with 10 years of data (`BenchmarkTests`).
- The hidden Stats tab draws nothing, and background work runs 2 s after the last save, so fast logging stays smooth.
- Measured on an iPhone 12 (13 Nov 2026): about 5 % CPU and 43 MB on Today.

## Widgets

- Widgets never open the database. The app leaves them a small snapshot; a widget tap leaves a note that the app turns into a real drink when it opens, keeping the tap's time and price.

## Accessibility

- Large text sizes: rows stack, long explanations open as scrollable sheets, fixed-size graphics cap their text size.
- Drink colours come from palettes checked for colour blindness; colour never carries meaning alone (names in the legend, VoiceOver labels).
