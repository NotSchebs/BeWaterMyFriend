# SipSensei backup format (version 1)

A backup is one UTF-8 JSON file, made by Settings › Data & Health (manual or automatic). It holds everything needed to move to a new phone or to another app, such as a future Android version. The code is `SipSensei/Logic/Backup.swift`; this file describes the format so it can be read without the code.

**Keep it stable:** never rename or remove a field. New fields must be optional, so older and newer apps can still read each other's files. A change that older apps can't read raises `currentVersion`.

## Top level

| Field | Type | Notes |
|---|---|---|
| `version` | integer | Format version, currently `1`. Read first: a file with a higher version than the app knows is refused with "update the app". |
| `exportedAt` | date | When the file was made. |
| `drinks` | array of Drink | Every logged drink. |
| `presets` | array of Preset | The saved drinks (Quick log and the preset list). |
| `dayGoals` | array of Goal, optional | Each day's own goal. Missing in files from before 2 Nov 2026. |
| `settings` | object | Setting name → value (see below). |

Dates are ISO 8601 with a time zone, e.g. `2026-12-16T09:30:00Z`. Amounts are always millilitres, whatever unit the app shows.

**Writing from another app (e.g. Android):** fields marked optional may be left out, and fields this app doesn't know are ignored, so a file may carry extra ones (`writtenBy`, say). Dates may have fractions of a second and any offset (`2026-12-16T09:30:00.5+01:00`); SipSensei writes whole seconds in UTC. `nutrientsPer100ml` is required but may be `{}`. `BackupFormatTests` imports such a file, and fails if a field name here and in the code differ.

## Drink

| Field | Type | Notes |
|---|---|---|
| `timestamp` | date | When it was drunk. |
| `name` | text | |
| `category` | text | One of: `water`, `sparklingWater`, `tea`, `coffee`, `juice`, `softDrink`, `energyDrink`, `milk`, `sportsDrink`, `electrolytes`, `proteinShake`, `proteinDrink`, `beer`, `wine`, `spirits`, `cocktail`, `other`. Unknown values are read as `other`. |
| `volumeML` | number | The liquid, in ml. |
| `alcoholPercent` | number, optional | 0–100 (% ABV). |
| `hydrationPercent` | number, optional | How much of it counts as water; missing = the category's default. |
| `powderGrams` | number, optional | For powders and tablets: set means the nutrients are per 100 g of powder, not per 100 ml. |
| `nutrientsPer100ml` | Nutrients | See below. |
| `source` | text | `manual`, `preset` or `scan`. Unknown values are read as `manual`. |
| `barcode` | text, optional | |
| `healthSyncID` | UUID text, optional | Ties the drink to its Apple Health samples. |
| `healthWrittenAt` | date, optional | Set when the drink is already in Apple Health, so importing never writes it twice. |
| `price` | number, optional | Price of this serving. Missing before 11 Nov 2026. |

## Preset

Same meaning as in Drink: `name`, `category`, `volumeML`, `alcoholPercent`, `hydrationPercent`, `powderGrams`, `nutrientsPer100ml`, `barcode`, `price`. Also:

| Field | Type | Notes |
|---|---|---|
| `sortOrder` | integer | Position in the list; the first three are the ★ drinks. |
| `inQuickLog` | boolean | Shown in the Quick log. |

Old files may also have `isFavourite` and `starNumber`; they are ignored.

## Goal

| Field | Type | Notes |
|---|---|---|
| `dayKey` | text | The logical day, `YYYY-MM-DD` (the day can end after midnight). |
| `goalML` | number | That day's goal. |
| `isEstimate` | boolean | Suggested by the formula rather than set by hand. |
| `weightKg`, `workoutMinutes`, `workoutML`, `maxTempC`, `heatML`, `coldML` | numbers, optional | What the suggestion was based on. `maxTempC` may be below zero. |

## Nutrients

An object of optional numbers, per 100 ml (or per 100 g with `powderGrams`). A missing value means unknown, never 0. Names end in their unit: `energyKcal`, `proteinG`, `carbohydratesG`, `sugarG`, `fiberG`, `fatTotalG`, …, `sodiumMg`, `potassiumMg`, …, `vitaminDMcg`, …, `caffeineMg`. The full list is `SipSensei/Model/Nutrients.swift`.

## Settings

Values are a tagged object: `{"number": {"_0": 2500}}`, `{"bool": {"_0": true}}` or `{"text": {"_0": "dark"}}`. Unknown names are ignored. The app writes:

`dailyGoalML`, `dayEndMinutes`, `selectedPalette`, `customPalettes`, `dojoBestGoalDays`, `dojoBelt`, `prestigeLevel`, `prestigeBaseGoalDays`, `healthWriteDelay`, `appearance`, `reminderStartMinutes`, `reminderEndMinutes`, `reminderIntervalMinutes`, `reminderSkipOnTrack`, `reminderSmart`, `goalMode`, `weightFromHealth`, `manualWeightKg`, `goalMlPerKg`, `useWorkouts`, `workoutMlPerHour2`, `useWeather`, `heatThresholdC`, `heatExtraML2`, `heatMaxExtraML2`, `coldThresholdC`, `coldExtraML`, `temperatureUnit`, `volumeUnit`, `paceNotes`, `weekStart`, `hapticsEnabled`, `statsCards`, `statsCalendarMonth`, `habits`, `caffeineSpeed`, `bedtimeMinutes`, `currencyCode`, `usualWeeklySpend`, `dropCup` (since 0.5), `dojoBestStreak` (only goes up, like `dojoBestGoalDays`), `todayBackground`, `dropHat`, `dropPlate`, `dropHand`, `dropSuit` (since 0.7), `challenges` (since 1.1: JSON text with the running challenge and the history), `monthlyBudget` (since 1.2; 0 = none), `alcoholWeeklyLimit` (since 1.4; standard drinks a week, 0 = none), `reportIncludesAlcohol`, `reportIncludesMoney` (since 1.6; the monthly report's share switches).

`customPalettes` is text holding a JSON array of palettes: `{"id": "…", "name": "…", "colors": {"water": "#3A7BD5", …}}`.

## Importing

Importing only ever adds:
- A drink already there (same second, name and amount) is skipped.
- A preset already there (same barcode, or same name and type) is skipped.
- A day's goal already on the phone stays.
- Dojo progress (best goal days, belt, prestige) only goes up.
- Palettes are merged: the phone's own stay, identical ones are skipped, and one whose name is taken but whose colours differ comes in as "Name (backup)". The phone keeps its selected palette.
- Other settings take the file's values.

## Checks before importing

A file is refused, and nothing changes, if:
- it is larger than 50 MB;
- its `version` is missing, below 1 or newer than the app knows;
- its layout doesn't match;
- a number is not finite, an amount, nutrient or price is negative, or alcohol is over 100 %;
- a date is before 2000 or more than two days in the future;
- a `dayKey` isn't `YYYY-MM-DD`;
- a text is absurdly long (over 500 characters for names);
- the palettes can't be read or hold a colour that isn't `#RRGGBB`.

Unusual but possible values, like a 5 l bottle, pass.
