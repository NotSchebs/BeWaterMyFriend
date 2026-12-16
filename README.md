# SipSensei

A dojo-themed hydration tracker for iPhone, with a ninja-drop companion who earns belts as you reach your goal.

<p>
  <img src="docs/images/today.png" alt="Today: the goal ring, totals and the ninja drop" width="260">
  <img src="docs/images/stats.png" alt="Stats: weekly summary and daily amounts against each day's goal" width="260">
</p>

> All goals and values are estimates, not medical advice.

## Features

- **One-tap logging** with a Quick log, search, and barcode scanning via Open Food Facts
- **A goal that fits you:** set by hand, or suggested from weight, workouts and weather
- **Water, caffeine, alcohol and nutrients,** with your own end of day
- **History and Stats:** 12 cards to arrange, habits, routine, caffeine left at bedtime
- **The ninja drop** reacts to what you drink and climbs from white belt to 10th Dan
- **Apple Health,** Home Screen and Lock Screen widgets, smart reminders, backups
- **Language:** English (German, Swiss German, French and Spanish are translated and ready for launch)

The full list is in [docs/features.md](docs/features.md).

## Getting started

**Requirements:** a Mac with Xcode 27, and an iPhone or the simulator with iOS 26 or newer. A free Apple ID is enough to run it on your own iPhone (reinstall every 7 days).

```bash
git clone https://github.com/NotSchebs/BeWaterMyFriend.git
open BeWaterMyFriend/SipSensei.xcodeproj
```

Choose the **SipSensei** scheme and press Run (⌘R). Camera scanning, Health and reminders work best on a real device.

## Architecture

| Folder | What's in it |
|---|---|
| `SipSensei/Model` | SwiftData models (drinks, presets, each day's goal) and database versions |
| `SipSensei/Logic` | Pure, tested logic: day boundary, totals, goal formula, stats, habits, Health plan, parsing |
| `SipSensei/Health` | The only code that talks to HealthKit |
| `SipSensei/Views` | SwiftUI screens and the companion |
| `SipSenseiWidget` | Home Screen and Lock Screen widgets |

Data flow: drinks are stored on the phone with SwiftData. Views read them and ask `Logic` for every number. After each save, background jobs write to Apple Health, update the goal and reminders, and leave the widgets a small snapshot. Widgets never open the database. More in [docs/design-decisions.md](docs/design-decisions.md).

## Tests

```bash
# Unit tests (simulator)
xcodebuild -scheme SipSensei -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test

# Smoke tests (UI), also on a real iPhone; they use sample data in memory
xcodebuild -scheme SmokeTests -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

Or press ⌘U in Xcode.

## Privacy

No account, no server, no tracking. Drinks stay on the phone and, if you allow it, in Apple Health. Only two things leave the phone: a barcode number when you scan (Open Food Facts), and a location rounded to about 1 km when weather is turned on (Open-Meteo).

## Credits

- Product data: [Open Food Facts](https://world.openfoodfacts.org), under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/)
- Weather data: [Open-Meteo](https://open-meteo.com) (CC BY 4.0)
- The black-belt quote: Lao Tzu, *Tao Te Ching*, English translation by Stephen Mitchell (1988), German translation by Richard Wilhelm (1911)
- Built with Claude (Anthropic), first for the kip course on AI-assisted programming (HS26; the hand-in is tagged `kip-handin`). The goal formula and its sources: [docs/goal-formula.md](docs/goal-formula.md)

## Licence

© 2026 Sébastien André Bagdasarianz. All rights reserved. The code is public for viewing; please ask before reusing it.
