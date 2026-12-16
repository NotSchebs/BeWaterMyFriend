# SipSensei: how to earn money without accounts or subscriptions

Research only (5 Nov 2026). Nothing is built. Requirements from you: every current feature stays free, no user accounts, no subscription.

Rule details marked *(check before launch)* were true in my research on 5 Nov 2026 but are moving (court cases, Apple policy updates). Read Apple's current [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) before submitting.

---

## 1. How paying works on iOS without accounts

You never need your own accounts. Apple's account (the Apple ID) is the "account".

| Question | Answer |
|---|---|
| Who handles the payment? | Apple, through **StoreKit 2** (In-App Purchase, IAP). The app never sees card data or the user's identity. |
| What does the app get? | A signed **transaction** saying "this Apple ID owns product X". StoreKit 2 checks the signature on the device. |
| How does the app know Premium is unlocked? | On launch it reads `Transaction.currentEntitlements` (all non-consumables the Apple ID owns). It works **offline**: StoreKit keeps a signed local copy. |
| New iPhone, reinstall, iPad | Same Apple ID → `currentEntitlements` lists the purchase again, usually automatically. A **Restore Purchases** button (`AppStore.sync()`) must still be there: Apple requires it for non-consumables. |
| Family Sharing | Can be switched on per **non-consumable** in App Store Connect: up to 5 family members get Premium free. Not possible for consumables (tips). |
| Refunds | Apple decides. A refunded purchase disappears from `currentEntitlements`; the app should simply lock Premium again (no punishment, data stays). |
| What about tips on a new phone? | Consumables (tips) are not restored. They unlock nothing, so nothing is lost. If you show a "supporter" thank-you, store it in the backup file. |
| Apple's cut | 30 %, or **15 % with the App Store Small Business Program** (under USD 1 M per year; you apply once). |
| What you need first | The **paid Apple Developer Program** (USD 99/year), the Paid Apps Agreement, tax and bank details in App Store Connect. |

Health data rule: HealthKit data may never be used for advertising or sold, so ads or data deals are out. That fits the app anyway.

---

## 2. Options

### a. One-time Premium unlock (one non-consumable)
**What:** one purchase unlocks a bundle of extras, e.g. extended stats, Habits, money stats, special widgets.
- **Pros:** simplest for users and for the code (one product, one `if`), easy to explain, Family Sharing works, no account.
- **Cons:** you must decide the bundle well; people who want only one thing pay for all.
- **Effort:** about 3–4 days for the purchase flow (paywall screen, StoreKit 2, Restore, tests with a StoreKit config file), **plus** building the Premium features themselves.
- **Price:** CHF / USD **4.90–6.90** once. Similar one-time unlocks in health and habit apps usually cost 3–10.
- **App Store rules:** unlocking features **must** use IAP (guideline 3.1.1). Restore button required. A free, time-limited trial is allowed: a second non-consumable at price 0 ("Try Premium for 7 days") *(check before launch)*.

### b. Several small one-time unlocks
**What:** e.g. "Stats Pro" 2.–, "Habits" 2.–, "Money stats" 2.–, "Widget pack" 1.–, optionally plus a bundle that costs less than all of them together.
- **Pros:** people pay only for what they want; each product is easy to understand.
- **Cons:** more products to maintain, translate and test (each needs its own name and description in 4 languages); the shop screen gets busier; it can feel nickel-and-dime-y, which clashes with a calm, friendly app.
- **Effort:** about 5–6 days for the purchase flow (more screens and states), plus the features.
- **Price:** CHF / USD 0.99–2.99 each; the bundle around 4.90.
- **App Store rules:** same as a. Apple's bundles for non-consumables are just another non-consumable that you treat as "owns all".

### c. Tip jar ("buy me a coffee")
**In the app via IAP (consumables):** e.g. "Small coffee" 1.–, "Coffee" 3.–, "Big thank-you" 5.–.
- **Pros:** fully allowed: Apple's guideline 3.1.1 explicitly lets apps use IAP so customers can tip the developer. No account. Feels friendly, and the drop could say thank you.
- **Cons:** brings in little on its own; Apple keeps 15 %; tips cannot be shared with family or restored (fine, they unlock nothing).
- **Effort:** about 1–2 days on top of a (or 1 day if a already exists).
- **App Store rules:** a tip must not unlock features, otherwise it's a purchase and must be a non-consumable. Wording "tip" / "support the developer", not "donation" (donations outside IAP are only for approved nonprofits).

**Outside the app (Buy Me a Coffee, Ko-fi, PayPal link):**
- **Outside the US:** not allowed as a link or button in the app for anything digital, tips included; IAP is required.
- **US App Store only:** since the Epic v. Apple ruling (April/May 2025), apps on the US storefront may show buttons and links to outside payment, as long as IAP is also offered. Whether Apple may charge a fee on those purchases is still open in court: Apple proposed 15 % (5 % for small developers) in August 2026, Epic is fighting any fee *(check before launch)*. For a tip jar it is not worth the complexity: you'd need country-specific screens, and most of your first users are in Switzerland, where IAP is required.
- **Allowed everywhere:** a link on your **website** or in the App Store description isn't part of the app; mentioning a website in the app without a buy button is a grey area, so don't.

### d. Paid app upfront vs. free app with unlocks
**Paid upfront (e.g. CHF 2.90):**
- **Pros:** no purchase code at all; everyone who has it, paid.
- **Cons:** far fewer downloads (people rarely pay before trying a habit app); you said all current features stay free, which a paid app can't do; switching later from paid to free is possible (`AppTransaction.originalAppVersion` tells you who paid, so they can keep Premium), but switching from free to paid angers users.
- **Effort:** none in the app; the price is set in App Store Connect.

**Free with unlocks (a, b, c):** more downloads, people try first, the core stays free. This is what most indie apps without subscriptions do.

### e. Other account-free options worth knowing
1. **Free trial of Premium** (a price-0 non-consumable that starts a trial, as in a). Lets people try before buying. The start date comes from Apple's signed transaction (its purchase date), so it belongs to the Apple ID: deleting and reinstalling the app does not restart the trial. See section 6.
2. **Supporter cosmetics:** extra palettes, app icons or a golden headband for the drop, each a small non-consumable. Nothing functional is locked, which matches "all normal features free". Could be the content of b.
3. **Physical goods** (stickers, a SipSensei water bottle) may be sold through a normal web shop or Apple Pay, outside IAP, because they are physical. Fun, but a separate business (stock, shipping, VAT).
4. **Ads:** technically possible without accounts, but they would track people in a health app, clash with the calm design and with Apple's HealthKit rules. Not recommended.
5. **Sponsorship / brand deals** (e.g. a drink brand): no account needed, but it would bias the drink database and the drop's advice. Not recommended.

---

## 3. Comparison

| Option | Users pay | Fits "everything free, no accounts, no subscription" | Earning potential | App effort (purchase part) | Apple's cut | Risk at review |
|---|---|---|---|---|---|---|
| a. One Premium unlock | once, 4.90–6.90 | yes | medium | 3–4 days | 15 % | low |
| b. Several small unlocks | 1–3 each | yes | medium (more friction) | 5–6 days | 15 % | low |
| c1. Tips via IAP | 1 / 3 / 5 | yes | low | 1–2 days | 15 % | low |
| c2. Tips via external link | any | US only | low | 2–3 days + country logic | 0–15 %, unsettled | medium |
| d. Paid upfront | once, before trying | **no** (current features would be paid) | low–medium | 0 | 15 % | low |
| e1. Free trial of Premium | — | yes | raises a | +1 day | — | low |
| e2. Cosmetic unlocks | 1–3 each | yes | low–medium | like b | 15 % | low |
| e4. Ads | — | no (tracking, HealthKit) | low | 2 days | — | medium |

---

## 4. My recommendation

**Free app + one Premium unlock (non-consumable, Family Sharing on) + a free trial of Premium + a tip jar via IAP.** No external links, no ads. (Your choice, 5 Nov: one-time Premium, with a trial, and the tip jar. Still conceptual.)

- **Price:** Premium **CHF 4.90** (USD 4.99, EUR 4.99). Tips **1.–, 3.–, 5.–** ("Small coffee", "Coffee", "Big thank-you"; the drop says thanks, nothing unlocks).
- **Why:** one product keeps the code, the tests, the four translations and the paywall simple; it matches the calm tone; Family Sharing is a nice, free extra for users; tips let fans pay more without locking anything.

**Always free (unchanged):**
- logging, Quick log, stars and widgets as they are today, scanning, presets, palettes;
- goals (manual and suggested), per-day goals, pace notes (safety is never paid);
- reminders, Apple Health, backups (manual and automatic);
- the ninja drop, belts, Dan ranks, prestige, day replay;
- History, the current Stats (week and month), all four languages.

**Premium (new things only, nothing taken away):**
- **Extended stats:** year view, long-term trends, comparing months, CSV export.
- **Habits:** what you drink when, on which weekdays, and how that changes over time.
- **Money stats:** estimated money spent on drinks other than water, and what you saved compared with other weeks. Needs a price per preset, which is a stored field, so **database version 3** (with a migration test).
- **Extra widgets:** a stats widget, a habit widget, extra drop styles.
- **Supporter cosmetics:** a few extra palettes and app icons.

---

## 5. What we'd need to set up

1. **Accounts and contracts:** paid Apple Developer Program (USD 99/year), Paid Apps Agreement, tax forms and bank account in App Store Connect, App Store Small Business Program application.
2. **Products in App Store Connect** (product IDs can't be reused once created, so pick them carefully). Suggestion, independent of the bundle ID:
   - `sipsensei.premium`: non-consumable, CHF 4.90, Family Sharing on;
   - `sipsensei.tip.small` / `sipsensei.tip.medium` / `sipsensei.tip.large`: consumables, 1.– / 3.– / 5.–;
   - `sipsensei.premium.trial`: non-consumable at price 0, named like "14-Day Trial" (Apple's naming rule for free trials of non-subscription apps).
   Each needs a display name and description in English, German, French and Spanish, and a review screenshot of the purchase screen.
3. **Code:** a `Store` type with StoreKit 2 (`Product.products(for:)`, `purchase()`, `Transaction.updates` listener started at launch, `Transaction.currentEntitlements` on launch, `AppStore.sync()` for Restore); a Premium flag that views read; a paywall screen with prices from StoreKit (never hard-coded, so each country sees its own currency); the Restore button in Settings; Premium listed in backups only as information (the real proof is always StoreKit).
4. **Testing without real money:**
   - a **StoreKit Configuration file** (`.storekit`) in Xcode with the same products: purchases work in the simulator, and you can simulate refunds, failures and "Ask to Buy";
   - **unit tests** with `SKTestSession` (StoreKitTest framework) for: buying unlocks, refund locks again, tips unlock nothing, Restore works, offline launch keeps Premium;
   - **sandbox testers** in App Store Connect for the real device, and **TestFlight** (purchases are free there).
5. **Privacy and review:** the privacy label stays "no data collected"; the review notes explain that tips unlock nothing.

**Rough effort:** purchase flow, paywall, Restore and tests about 4–5 days; the Premium features themselves extra (extended stats and Habits about a week each; money stats about a week including database version 3).

---

## 6. Your questions (5 Nov)

### How safe is it without an account? What about a new phone?
- **The purchase belongs to the Apple ID, not to the phone.** On a new iPhone (or iPad) signed in with the same Apple ID, StoreKit lists Premium again, usually by itself; otherwise the Restore Purchases button fetches it. Deleting and reinstalling the app works the same way.
- **It can't be faked by normal users:** StoreKit 2 checks Apple's signature on every transaction on the device. Someone with a hacked (jailbroken) phone can bypass any app's checks, even apps with servers; for a CHF 4.90 unlock that isn't worth fighting, and no account or server would change it.
- **What does not move with the purchase: the drinks.** Purchases follow the Apple ID; the drink history follows the backup file (manual or automatic backup). On a new phone: sign in with the same Apple ID (Premium is back) and import the backup (the data is back). The app should say this in one line on the purchase screen.
- **A different Apple ID** (e.g. a friend's phone) doesn't get Premium, except through Family Sharing.
- **Refunds:** if Apple refunds a purchase, Premium locks again; nothing is deleted.

### Paying on an iPhone, later using Android
- **Apple and Google are separate shops.** A purchase made on the App Store is invisible to an Android app, and the other way round. Without some kind of identity that both apps know, the app can't find out that the same person paid elsewhere.
- **Both stores would allow honouring the other purchase** (Apple calls it "multiplatform services", guideline 3.1.3(b): content bought on another platform may be unlocked, as long as it can also be bought inside the iOS app). But it needs a link between the two devices: an account, or at least a small server that checks a transfer code. That breaks "no accounts" (or adds a server to run, pay for and protect).
- **Options without accounts:**
  1. **Buy separately on each platform** (most common for small apps). Honest and simple; say it in the store description. With a low price and a trial, few people mind.
  2. **Later, if many people switch:** a one-time "transfer code" (iPhone shows a code, Android redeems it once), checked by a tiny server, or a service like RevenueCat that does the cross-store bookkeeping. Both mean running a server, so only if it's really needed.
- **The drinks can move to Android anyway:** the backup file is plain JSON, so an Android version could read the same file. Worth keeping the format stable for that.

### Free trial
- **How:** a free non-consumable, e.g. "14-Day Trial". Tapping it (no payment) starts the trial; Apple's signed purchase date marks the start, so a reinstall doesn't reset it, and it works on all devices with that Apple ID. After the trial, Premium locks again and the app offers the one-time unlock. **Nothing is charged automatically:** it is not a subscription.
- **Rules:** the screen must say how long the trial lasts, what's included, and that Premium costs CHF 4.90 afterwards (Apple guideline 3.1.1).
- **Length: 14 days** (your choice, 5 Nov). A habit app needs more than a week to show trends.
- **During the trial:** everything that Premium adds is visible; when it ends, the extra stats and widgets simply go back to "unlock to see", and the data behind them stays, so buying later shows everything at once.
- **Extra effort:** about 1 day on top of the purchase flow (the trial product, a countdown line in Settings, the "trial ended" screen, tests with the StoreKit config file).

---

## Sources (5 Nov 2026)
- Apple: [In-App Purchase](https://developer.apple.com/in-app-purchase/), [App Review Guideline update: tipping developers via IAP (3.1.1)](https://developer.apple.com/news/?id=3ozbk628)
- [US apps can link to payment options on the developer's website (guidelines history, Jan 2024)](https://www.appstorereviewguidelineshistory.com/articles/2024-01-17-storekit-review-guideline-update/)
- [Michael Tsai: App Review Guidelines updated for Epic anti-steering (May 2025)](https://mjtsai.com/blog/2025/05/02/app-review-guidelines-updated-for-epic-anti-steering/)
- [9to5Mac: Apple proposes commissions of up to 15 % for off-App Store purchases in the US (Aug 2026)](https://9to5mac.com/2026/08/13/apple-proposes-commissions-of-up-to-15-for-off-app-store-purchases-in-the-us/)
- [AppleInsider: Apple's latest commission rates for external purchases haven't satisfied Epic (Aug 2026)](https://appleinsider.com/articles/26/08/13/apples-latest-commission-rates-for-external-app-store-purchases-havent-satisfied-epic)
- [RevenueCat: what the anti-steering ruling means for developers](https://www.revenuecat.com/blog/growth/apple-anti-steering-ruling-monetization-strategy)
- [GitHub research note on tip jars and App Review (individual developer, not Apple)](https://github.com/chaninlaw/Mewt/issues/3)
