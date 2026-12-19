# SipSensei roadmap after the kip course

Decided together on 16 Dec 2026. No deadline; each block starts only after an OK. Details and options live in [Monetization.md](Monetization.md) and [Concepts.md](Concepts.md); where they disagree, this file wins.

## The rule

**The app's main features stay free for everyone.** Logging, Quick log, widgets, scanning, presets, palettes, goals and pace notes, reminders, Apple Health, backups, the drop with belts, Dan ranks and prestige, History and today's Stats are free. Premium only adds deeper, long-term analysis and cosmetics. Nothing is ever taken away from free users, and safety is never paid.

## Order

1. **Sealed and secure** (below).
2. **Monetisation and tip jar** (one StoreKit piece).
3. **Stats: past weeks and months, year view.**
4. **Designs and rewards.**
5. **Apple Watch.**
6. **Android**: only the backup format for now.

The paid Apple developer account (about CHF 99 a year) is bought only once the purchase code is built. Until then, purchases are tested with a StoreKit configuration file in Xcode, plus unit tests for what is unlocked when.

## 1. Sealed and secure

- **Backup file:** a format version, strict checks on import (size limit; broken or wrong data is rejected before anything changes) and a written spec, so other apps (Android) can read it.
- **Palettes on import:** merged, not replaced. Palettes on the phone stay, new ones from the file are added, identical ones are skipped, a palette with the same name but other colours is added as "Name (backup)". The selected palette stays.
- **Database:** a test that rehearses the hard change (renaming a field, changing its type) with a custom migration.
- **Data on the phone:** keep the iOS default (locked after a restart until the first unlock; stricter would break widgets and background Health writes), checked by a test.
- **Store rules:** PrivacyInfo.xcprivacy, no secrets in the code.
- **Leftover:** remove `hitches.txt` from the app's Documents folder (from the removed hitch logger).

## 2. Monetisation and tip jar

- **Premium:** one-time CHF 4.90 (USD/EUR 4.99), Family Sharing on. **Not a subscription**, and every place that offers it says so.
- **Trial:** 14 days, as a free non-consumable. When it ends nothing is deleted: prices stay saved but hidden, locked cards show a blurred preview.
- **Premium contents:**
  - Stats cards Compare, Money (with prices on drinks) and Sleep, and the trend on Habits (Training & weather is free, user 16 Dec);
  - browsing past weeks and months, and the year view (block 3);
  - supporter cosmetics (block 4).
- **Free again:** the CSV export (it's your own data).
- **Locks:** every Premium thing shows a lock; with Premium the lock is gone.
- **Where Premium is offered:** a Premium row in Settings, tapping something locked, and one last page in the tutorial ("Everything you need is free"; **Continue for free** is the big button, "See Premium" a small link, and it says one-time purchase, no subscription). No pop-ups, no reminders, the drop never asks.
- **Tip jar** (Settings › About): CHF 1, 3 and 5. The first tip of any size unlocks one thank-you item: a coffee cup the drop holds, switched on and off in Settings › Appearance like every cosmetic (user, 16 Dec); bigger tips unlock nothing more. Tips are consumables kept in the purchase history (`SKIncludeConsumableInAppPurchaseHistory`, iOS 18+), so the item comes back on a new phone. The tip screen says what it unlocks.
- **When it goes on sale:** after block 3, together with the Stats widget (below). The code is built in block 2 behind an "on sale" switch that stays off until then, so everything stays free on the phone meanwhile.
- **More Premium, decided 16 Dec:** extra widgets (a Stats widget with this week's bars and average; a Caffeine widget with caffeine left at bedtime, also on the Lock Screen; the current widgets stay free) and a monthly report (one page per month, shared as an image or PDF). Ideas kept for later: comparing any two periods, nutrient trends over months.
- **Free:** sharing a card as an image (it also advertises the app).
- **Other platforms:** Apple's StoreKit only, for now. When an Android app exists: RevenueCat with a one-time transfer code (no account, no email); purchases made before can be carried over.

## 3. Stats: past periods

- Period: **Week · Month · Year**, with **‹ 9–15 Dec ›** arrows around the date.
- Cards that are about today (Caffeine today) are hidden for past periods.
- Free users see the arrows too; tapping back opens the Premium page.
- First version, then we look at it on the phone and adjust.
- **Built 16 Dec (0.6):** going back shows whole calendar weeks (the user's start of week) and months, back to the first drink; the current week and month stay "last 7 / 30 days" or "the month so far". Year: the year so far against the same days last year, past years whole. The year view draws one bar per month (daily average of the logged days, `StatsPeriods.monthly`). The drop's insights only talk about the current week or month. Logic in `Logic/StatsBrowse.swift` (tested).

## 4. Designs and rewards

- **Free, earned:** 12 zodiac tatami backgrounds for streak milestones (rat → pig; unlocked ones stay when a streak breaks), an app icon per belt colour, the hidden easter egg.
- **Premium (supporter):** 3 extra palettes, 3 extra app icons, accessories for the drop (headband, hat), other Today backgrounds, and the **Golden Dragon** (the earned dragon stays free).
- **Tip:** the thank-you item.
- Each item gets designed one by one before it's built.
- **Decided 16 Dec:** zodiac backgrounds are the wave pattern with small animals scattered on it (mock-up D), unlocked by best streak at 3, 7, 14, 21, 30, 45, 60, 90, 120, 180, 270 and 365 days: rat, ox, tiger, rabbit, snake, horse, goat, monkey, rooster, dog, pig, and the **dragon last** at 365 (the user's favourite). Belt icons for each coloured belt reached. Easter egg: a yellow suit with black side stripes and nunchaku, at a 365-day streak or 10th Dan with prestige, hidden until unlocked, no names or quotes. Premium: palettes Sakura, Torii (red) and Gold (checked in dark mode); icons dark, gold and ink; accessories as homages without names or logos: straw hat with a red band, a forehead plate with our own drop mark, an orange orb with red stars, a bamboo stick (the scarf was dropped after the first look, user 16 Dec); backgrounds Sakura and Golden Dragon. Slots: head, headband, hand (cup, orb or stick); the strong pose holds nothing.
- **Built 16 Dec (0.7):** all of the above in Settings › Appearance (the drop with a live preview, Today's background, App icon). Animals are silhouettes of the system emoji, so all 12 match. Belt icons exist for yellow to black (7). Premium items follow the one Premium gate, so they're free until it goes on sale.

## Step 4: more in Stats (decided 18 Dec 2026)

- **Rule:** today and this week stay free; history, trends, comparisons and money are Premium. Nothing free on Stats today ever becomes Premium. Premium cards and pages get a small gold seal, also once bought. No new notifications; the drop only cheers, never scolds.
- **Batch 1, Challenges (free, 1.1):** one at a time, 7 or 30 days from today; the 5 Habit rules plus no soft/energy drinks, caffeine under a limit (200 mg), nothing spent on drinks. Days without drinks don't count; a missed day never ends it; ending early asks and keeps the result. History on the card; a Dojo stamp per 30-day challenge kept on ≥80 % of days with data. A line under the drop on Today while it runs. Logic: `Logic/Challenges.swift` (tested), stored as JSON in `challenges` (backed up).
- **Batch 2, Money page (Premium, from the Money card):** spending per month (12 months, projection), per drink type with trend, cost per day and per year, most expensive habit (3 months), a gentle monthly budget (orange, never red), saved this year vs. usual.
- **Batch 3, Caffeine page:** free: latest coffee time (also on Caffeine today), today's curve with bedtime. Premium: any past day's curve, caffeine before poor nights (<6.5 h, Health sleep on, ≥10 nights), last-coffee trend.
- **Batch 4, Alcohol page:** free: weekly standard-drink limit you set (none by default, Swiss guidance as a hint), current alcohol-free streak. Premium: longest streak, alcohol-free days per week (12 weeks), cost per month, when you drink. Neutral wording.
- Detail pages open for everyone; Premium sections show blurred with a lock for free users.

## 5. Apple Watch

- Free. Logging only: ★1–★3 as big buttons first, then all drinks with search, and Undo. Complication A: ring with the drop on the left, today's amount and the next ★ drink on the right.
- The phone keeps the only database and the only Health writing; the watch sends small notes over WatchConnectivity (plan in Concepts.md §4).
- Built for the current watchOS and tested in the simulator. The user's Apple Watch SE (2021, likely first generation) probably stops at watchOS 10, so it can't run it; a real watch test comes later.

## 6. Android

- For now only the backup format (block 1) is made official, so drinks can move both ways.
- Building an Android app is decided after the iOS launch. The plan (stack, porting order, Wear OS, Premium on both): [Android.md](Android.md).

## Later or parked

- Translations (German, Swiss German, French, Spanish): after the first release; the app stays English until then.
- App Store launch list: [Concepts.md](Concepts.md) §5 and the name checks.
- Very large text in Quick Log edit mode (Done overlaps a tile, names cut off).
