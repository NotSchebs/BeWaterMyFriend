# SipSensei

A dojo-themed hydration tracker for iPhone with a ninja-drop companion, built with SwiftUI and SwiftData, with Apple Health integration and barcode scanning.

Mini-Challenge *KI-gestütztes Programmieren (kip)*, HS26 — Sébastien André Bagdasarianz.

The app was first called BeWaterMyFriend. That phrase is linked to Bruce Lee and filed as a trademark, so the app is now named SipSensei. The project, targets, folders and types use the new name too; only identifiers that existing installs depend on (bundle ID, App Group, Health metadata key, widget kind, link scheme) keep the old one.

## How it started

SipSensei started as a school project: in the Mini-Challenge *KI-gestütztes Programmieren* (AI-assisted programming) we were asked to build an app together with an AI and report what we found. I designed the app and its logic, and Claude (Anthropic) implemented most of the code with me. That's why some commits list Claude as a co-author. It turned out well, so I decided to keep developing the app on my own after the course.

> All goals and values in this app are estimates, not medical advice.

## Features

**Logging**
- Quick log with up to 12 drinks (long-press to rearrange, remove or add), a checkmark and Undo after each tap; search past drinks with +; new drinks ask before joining the Quick log
- Drinks can be added for today and the two days before
- 17 drink types (incl. ready-to-drink protein) with a free-text name, amount, time and optional alcohol %
- All nutrients that Apple Health supports (38), stored per 100 ml and scaled to the amount
- Powder drinks (electrolytes, protein): scoop size in grams plus the liquid it was mixed with
- Home screen widgets (Small, Medium, Large) with today's ring and the drop; your starred drinks (★1–★3) log with one tap
- Lock Screen widgets with your water progress
- Drink colour palettes: presets for colour blindness and the Greyscale filter, or your own colours
- Barcode scanning (camera, or type the number) with data from [Open Food Facts](https://world.openfoodfacts.org); every scan is reviewed before saving, and corrections are remembered for that barcode

**Goal and history**
- Daily goal set by hand, or suggested: body weight × 35 ml/kg minus about 20 % from food, plus workouts (default +1 l per hour), hot days (500 ml from 28 °C, rising to 1 l at 45 °C) and cold days (250 ml up to 3 °C); weight and workouts from Apple Health, temperature from [Open-Meteo](https://open-meteo.com); every number adjustable and the calculation shown
- Custom end of day (e.g. 3 am for late nights)
- Each drink counts toward the goal with a percentage: automatic (non-alcohol share, so a 5 % beer counts 95 %) or set by hand
- Separate totals for water, caffeine, alcohol (standard drinks) and nutrients
- History by day and month; days without entries count as "no data", not zero

**Ninja drop**
- Fills in the colours of the day's drinks (grouped by type, with a legend) and grows with progress
- Reacts to the last drink: jittery after caffeine, tipsy after alcohol (extra drunk after too much), flexing after protein, sparks after electrolytes
- Belts from white to black, then ten Dan ranks and an optional prestige; ranks are never lost
- The mask shows the current belt

**Apple Health**
- Writes water, caffeine, alcohol and known nutrients (40 types), immediately, after 1 hour, or at the end of the day
- Edits and deletes are updated in Health (every sample is tagged with its drink's sync ID)

**Reminders**
- Smart (a random moment within each interval, optionally skipped when on track) or fixed (exactly every interval); default every hour, 9:00–18:00
- Long-press a reminder to log the last drink again, add a new one, or scan

**Other:** System, Light or Dark appearance; backup export/import (JSON) for a new phone; FAQ.

## Privacy

No account and no backend. Data stays on the phone and, if allowed, in Apple Health. Network requests: the barcode lookup on Open Food Facts (only the barcode number is sent) and, if weather is turned on, today's temperature from Open-Meteo (only a location rounded to about 1 km is sent). The camera is used only while scanning.

## Project structure

| Folder | Contents |
|---|---|
| `SipSensei/Model` | SwiftData models (`DrinkEntry`, `DrinkPreset`), nutrients, drink types |
| `SipSensei/Logic` | Pure, tested logic: day boundary, totals, goal %, suggested goal, belts, moods, Health plan, Open Food Facts and Open-Meteo parsing, reminder planning |
| `SipSensei/Health` | HealthKit: writing drinks, reading weight and workouts |
| `SipSensei/Notifications` | Reminder scheduling and actions |
| `SipSensei/Views` | SwiftUI screens and the companion |
| `SipSenseiTests` | XCTest unit tests (123), including daylight-saving days and real Open Food Facts responses |
| `Design` | App icon and icon concepts, with the scripts that generate them |

## Requirements

- Xcode 27, iOS 26 or newer
- A free Apple ID is enough to run it on your own iPhone (reinstall every 7 days)

## Development

Open `SipSensei.xcodeproj` in Xcode and run on an iPhone or simulator. Run the tests with ⌘U, or:

```bash
xcodebuild -scheme SipSensei -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

Camera scanning, Health permissions and reminders work best on a real device.

## Sources for the suggested goal

- Mallett LJ et al. (2021). Total water intake by kilogram of body weight: Analysis of the Australian 2011 to 2013 National Nutrition and Physical Activity Survey. *Nutrition & Dietetics* 78(5):496–505. [doi:10.1111/1747-0080.12697](https://doi.org/10.1111/1747-0080.12697)
- EFSA Panel on Dietetic Products, Nutrition and Allergies (2010). Scientific Opinion on Dietary Reference Values for water. *EFSA Journal* 8(3):1459.
- Orysiak J, Młynarczyk M, Bugajska J, Łastowiecka-Moras E (2025). Hydration of Workers in Thermal Environments—Practical Recommendation. *Nutrients* 18(1):64. [doi:10.3390/nu18010064](https://doi.org/10.3390/nu18010064)

## Credits

Weather data from [Open-Meteo](https://open-meteo.com) (CC BY 4.0). Product data from [Open Food Facts](https://world.openfoodfacts.org), available under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/).
