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

## 4. Designs and rewards

- **Free, earned:** 12 zodiac tatami backgrounds for streak milestones (rat → pig; unlocked ones stay when a streak breaks), an app icon per belt colour, the hidden easter egg.
- **Premium (supporter):** 3 extra palettes, 3 extra app icons, accessories for the drop (headband, hat, scarf), other Today backgrounds, and the **Golden Dragon** (the earned dragon stays free).
- **Tip:** the thank-you item.
- Each item gets designed one by one before it's built.

## 5. Apple Watch

- Free. Logging only: ★1–★3 as big buttons first, then all drinks with search, and Undo. Complication A: ring with the drop on the left, today's amount and the next ★ drink on the right.
- The phone keeps the only database and the only Health writing; the watch sends small notes over WatchConnectivity (plan in Concepts.md §4).
- Built for the current watchOS and tested in the simulator. The user's Apple Watch SE (2021, likely first generation) probably stops at watchOS 10, so it can't run it; a real watch test comes later.

## 6. Android

- For now only the backup format (block 1) is made official, so drinks can move both ways.
- Building an Android app is decided after the iOS launch.

## Later or parked

- Translations (German, Swiss German, French, Spanish): after the first release; the app stays English until then.
- App Store launch list: [Concepts.md](Concepts.md) §5 and the name checks.
- Very large text in Quick Log edit mode (Done overlaps a tile, names cut off).
