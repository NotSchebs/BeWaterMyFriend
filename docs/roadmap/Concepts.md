# Sipsensei (formerly BeWaterMyFriend): concepts (work in progress)

Ideas to design together. **Not part of the kip project** unless there's time left; most of it is for a possible launch later. Nothing here is built yet.

---

## 1. More ninja drop, but always with a purpose

Rule (from you and your girlfriend): the drop only appears where it *does something*, never just as decoration.

| Where | Purpose (what it does) | Idea |
|---|---|---|
| **History** | Explains a day at a glance | Tapping a day shows a small drop with that day's mood and fill (e.g. tipsy on a party Saturday, full and happy on a goal day). Your past days get a face, so patterns are memorable. |
| **Stats** | Interprets the numbers in one sentence | A drop with a speech bubble that reads the trend: "You drink 20 % less on weekends", "Caffeine up this week, water down". It's a short summary of the charts. |
| **Adding a drink** | Feedback before saving | In the editor, the drop previews what the drink will do: fills a little, turns brown for coffee, sways if this drink would make you tipsy. You see the effect before you commit. |
| **Scanning** | Guides the user | While the camera looks for a barcode, the drop "searches" (looking around). Found: thumbs up. Not found / no internet: a shrug with a clear message. It replaces a plain spinner and error. |
| **Reminders** | Makes them friendlier | Notification text in the drop's voice, matching its mood or belt ("Your green-belt ninja is thirsty"). Already partly there. |
| **Empty states** | Explains what to do | First launch, empty history, no stats yet: the drop points at the button you need. |

My suggestion for an order: Stats sentence → scan states → add-drink preview → History. Each is small, and each has a clear job.

---

## 2. Rewards and cosmetics

### Streak rewards: zodiac tatami backgrounds
- **The idea (yours):** streak milestones unlock a new tatami pattern for the Today background, based on the **Chinese zodiac**: 12 animals, each with one of the 5 elements (wood, fire, earth, metal, water).
- **Combinations:** 12 × 5 = 60, too many to design. Suggested limit:
  - **12 animal patterns**, one per streak milestone (e.g. 7, 14, 30, 60, 100 … days), in the order of the zodiac (rat → pig).
  - **5 elements as colour or material variants**, unlocked by something else (prestige levels or rare achievements), not by default.
- **Open question:** what happens when a streak breaks? Suggestion: unlocked patterns stay forever (like belts); only the *next* one needs a new streak.

### App icons
- **From the start:** light, dark (and tinted, which iOS supports).
- **Unlocked with each belt:** the icon's headband or accent in the belt colour.
- **Prestige:** the 水 stamp on the icon in the prestige colour.
- **Zodiac belts:** the zodiac animal embroidered on the high Dan belts, e.g. a small dragon on the red 10th Dan belt.
- **Watch out:** too many icons get confusing. Suggestion: about 6–10 icons in total, chosen in Settings.

### Hidden achievement (easter egg)
- **Idea:** something rare turns the drop into a **martial-arts film homage**: the drop in a yellow tracksuit with a nunchaku.
- **Rule (4 Nov):** homage only. No name, no photo or likeness, and no "Be water, my friend" text anywhere.
- **Trigger ideas:** a 365-day streak, or 10th Dan with prestige.

### Monetisation (only if launched)
- **Paid cosmetics:** some patterns and icons; the core app stays free.
- **Tip jar:** "Buy me a coffee?"
- **Admin / developer unlock:** so you don't pay for your own items. Simplest honest version: the debug build (from Xcode) unlocks everything, like the dojo test mode. No hidden backdoor in the App Store version.
- **Rule to keep:** nothing that affects hydration (goal, reminders, Health) behind a paywall.

---

### Before launch
- Quote: done (4 Nov). The Bruce Lee quote is replaced by one Lao Tzu line (Tao Te Ching ch. 8, trans. Stephen Mitchell) on the black-belt screen.
- Name: the app is now "Sipsensei" (backup: Hydrojo). Still to do: check the exact name on USPTO, Swissreg, EUIPO and the App Store.

### Units (to-do, 2 Nov, not built; user's choice, not tied to a region)
- Stored values stay in ml, g and kg, so this needs no database change; only showing and typing amounts converts.
- Volume: ml or fl oz. US and UK fl oz differ. Round-number presets and goal steps (250 ml, 250 ml steps) need sensible equivalents.
- Weight for the suggested goal: kg or lb. Temperature already has a setting.
- Careful: a "standard drink" isn't the same everywhere (10 g of alcohol here, 14 g in the US). Decide whether that's a setting too.
- Most text goes through `Format`, so most of the screens follow; the amount inputs and steppers are the real work. A moderate job, not a rebuild.

### Before more people use it (2 Nov, user's plan: after 29 Nov)
- Friends testing on other iPhones; talk to my teacher; maybe the paid Apple developer account. Automatic backups (below).

### Automatic backups (agreed idea, 2 Nov, not built)
- Optional switch. The user picks the folder once, so iCloud Drive or another service in the Files app such as Google Drive.
- Runs when the app opens, if the last backup is 7+ days old (iOS can't reliably schedule it). Keeps 3 files, deletes the oldest, shows "Last backup: date".
- An (i) explains the important part: a file saved "On My iPhone" dies with the phone, so choose a cloud folder.
- To test before relying on it: whether the app keeps write access to a chosen folder after a restart, per service, especially Google Drive. A failed backup must say so instead of staying silent.
- Before an App Store launch: check Apple's rules on health data in iCloud.

### Friends testing (later)
- TestFlight needs the paid Apple developer account. I'll ask my professor whether there's a solution through the school.

### Lock Screen widget (built 2 Nov)
- One tint on the Lock Screen, so a ring with the % and "1'310 ml of 1'950 ml" with a bar. Water progress only, no alcohol.

### Help videos (much later, only if launched)
- **Idea (yours, 31 Oct):** next to the FAQ, a link to a "Sipsensei" YouTube channel with app tutorials and answered questions. If there's ever a family of similar apps, one channel could cover them all.
- **Status:** backlog only, nothing built. Like the Apple Watch, a background thought.

---

## 3. Performance and storage (measured 27 Oct)

| Measurement | Result |
|---|---|
| CPU on iPhone 12, Today screen open | 4–9 % (debug build) |
| CPU on iPhone 12, first ~10 s after opening | 20–38 % |
| CPU in background | ~0.6 % (simulator) |
| Memory | ~36–58 MB on iPhone 12 (normal) |
| Storage after 10 years (36,500 drinks) | 5.6 MB database (~158 bytes per drink) |
| App size | 7.4 MB (debug build; smaller as a release build) |
| Daily totals over 10 years of data | ~1 s (Mac simulator; slower on the phone) |

**Battery:** low overall. iOS's own limit for a warning is 50 % CPU over 3 minutes; the app is far below that once running. (Before the 26 Oct fix it used 83–100 %, which triggered exactly that warning.)

**Storage:** it can't realistically reach 1 GB: at 158 bytes per drink that would be about 6 million drinks, ~1,800 years at 10 a day. Your 11.8 MB is mostly the app itself.

**Done 27 Oct** (fixes 1 and 2): each update with 10 years of data 0.98 s → 0.004 s; Health check 0.22 s → 0.005 s; iPhone 12 first 10 s avg ~28 % → 15.6 % CPU.

**What I suggested:**
1. **Startup spike:** on opening, the app syncs Health, refreshes the goal, re-plans reminders and recalculates all days at the same time. Spread them out (goal and reminders a few seconds later) → shorter, lower spike.
2. **Don't recalculate all history on every change:** the Today screen recalculates every day ever logged to count goal days for the belts. With years of data that becomes ~1 s each time. Fix: only look at recent days for streaks and the screen, and keep the goal-day count as a stored number that's updated when a day changes.
3. **Release build:** Xcode builds a debug version (slower, bigger). A release build is faster and smaller. Worth doing for daily use.
4. **Optional:** pause the drop's animation when Low Power Mode is on.

## 4. Apple Watch (plan only, 6 Nov; not built, after the kip hand-in)

**Scope:** logging only. No scanning, no new drinks, no editing presets on the watch. The phone stays the one place that owns the database and writes to Apple Health.

### Complication / Smart Stack

Watch complications are WidgetKit widgets now (the same code style as our Lock Screen widgets), so the small widget's ring + drop can be reused. Tapping any complication opens the watch app.

| Family | Where it shows | What fits |
|---|---|---|
| `accessoryCircular` | small round slot on most faces | Ring with the drop's face inside (no text) or ring + % (like `Format.lockRingPercent`). Too small for both. |
| `accessoryCorner` | corners of Infograph-style faces | Curved gauge along the edge + a small drop icon. No room for the drop's face. |
| `accessoryRectangular` | big slot on Modular faces, **and the Smart Stack** | Ring with drop on the left, "1'250 / 2'000 ml" + the next star drink on the right. The best fit for the "drop in the ring" idea. |
| `accessoryInline` | one line of text at the top | "💧 62 % · 1'250 ml". Text only, no drawing. |

Faces may draw complications in one tint (like the Lock Screen), so the drop must still read in monochrome: outline + eyes, no colour-only meaning.

### Watch app (main screen)

1. Today's ring + drop at the top (small).
2. **★1–★3** as three big buttons: one tap logs it (with a short haptic and the drop's reaction).
3. **All drinks**: a list of all saved presets with search (dictation / Scribble), A–Z sections and filters by drink type (water, coffee/tea, other).
4. Undo for the last log (a few seconds), so a wrong tap isn't a problem.

### Sync

- **Phone → watch:** the phone already writes a `WidgetSnapshot` (today's total, goal, palette, unit, the starred drinks). It sends the same snapshot plus the preset list to the watch with WatchConnectivity (`updateApplicationContext`: only the newest copy counts, so it's cheap). An App Group can't do this: it is shared between apps on one device, not between phone and watch.
- **Watch → phone:** a log is a small note (preset ID + time), like the widget's `WidgetStore.addPending`. The watch counts it in its own ring straight away, keeps it in a queue and sends it with `transferUserInfo` (queued by iOS, delivered even if the phone app isn't open, survives restarts). The phone turns it into a real drink with the tap's time, the same way as `drainPending`.
- **Apple Health:** only the phone writes, as now. Health then syncs to the watch by itself. If the watch wrote too, every drink would risk being in Health twice.
- **Offline:** the watch works without the phone nearby; the queue is sent when they meet again. The 2-days-back logging limit is checked on the phone when the note arrives.

### What works with the free Apple ID

- Installing a watch app from Xcode onto your own watch works with a free Personal Team, like the phone app.
- Same limit as now: the signature runs out after **7 days**, then both phone and watch app need reinstalling from Xcode. A watch target adds App IDs (the free account allows only a few new ones per week).
- WatchConnectivity needs no special capability; HealthKit stays on the phone only.
- No TestFlight, so friends can't test the watch app without a paid account.

### Risks

- Installing on the watch through Xcode is slow and sometimes fails (watch has to be unlocked, on the charger, and paired in Xcode).
- WatchConnectivity can take minutes, so the phone and watch may disagree for a while. The watch's own queue handles that, but it needs careful tests (same note sent twice, phone offline, day boundary at midnight).
- Complications only refresh a limited number of times per day; the ring may lag behind.
- More code to keep working until the hand-in: **recommend starting after 29 Nov.**

### Layout options

**Complication (rectangular / Smart Stack)**
- **A, ring left:** ring with drop · "1'250 / 2'000 ml" · "★1 Glass of water".
- **B, progress bar:** drop icon · full-width bar · % on the right. Reads better at a glance, less of the drop.
- **C, drop only:** big drop whose water level is the progress, mood face, no numbers. The most playful, the least exact.

**Main screen**
- **1, stars first:** the three star buttons fill the first screen, the ring is a small header, and "All drinks" follows when scrolling down. Fastest logging.
- **2, ring first:** big ring + drop on the first screen, the star buttons under it and "All drinks" further down. Nicer, but one scroll before logging.
- **3, pages:** swipe between "Log" (stars + list) and "Today" (ring + today's drinks). Clear, but hides one of them.

Recommendation: complication **A** + main screen **1**.

## 5. Next steps after the hand-in (noted 14 Nov)

### Developer account and testing
- Paid Apple Developer Program account (1 year).
- TestFlight for friends.

### Launch list
- Privacy policy.
- App Store privacy questionnaire ("nutrition label").
- A simple website with a support page and the privacy policy (e.g. GitHub Pages).
- A separate email address for SipSensei (replaces the placeholder in About).
- App Store listing: screenshots, description, keywords, age rating.
- Name and domain checks: USPTO, Swissreg, EUIPO, App Store.
- Bank and tax details in App Store Connect.
- A review note explaining why the app uses Health (writing drinks; reading weight, workouts and sleep, all optional).

### Ideas
- Siri and Shortcuts ("log a glass of water").
- A Control Center button for ★1.
- Read water logged by other apps from Health.
- MetricKit crash reports for TestFlight.
- Run the tests on GitHub Actions.

### Android
- Premium doesn't carry over from Apple. If it should: an optional sign-in (e.g. RevenueCat).
- Make sure the JSON backup imports on Android.
