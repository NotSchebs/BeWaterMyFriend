# Premium on sale: App Store Connect checklist (step 7, 18 Dec 2026)

**Status: parked (user, 18 Dec 2026)** until the paid Apple Developer account, expected in a few weeks.
Premium stays off sale until then, so everything stays unlocked as before.

Everything here is done by the developer in the browser or on the iPhone. Claude changes no code until
the last box: then `PremiumAccess.onSale` becomes `true` (one line), after the developer says go.

Why the order matters: with `onSale = true` the app asks the App Store for the five products. Until they
exist in App Store Connect, every Premium item is locked, also on the developer's own iPhone (nothing is
deleted; it comes back once Premium is bought or restored).

## 1. Account

- [ ] Join the Apple Developer Program (paid, yearly; individual is fine). Free provisioning can't use
      App Store Connect products or sandbox purchases.
- [ ] In Xcode, switch the signing team of both targets (app and widget) to the paid team. Check that the
      App Group `group.com.notschebs.BeWaterMyFriend` and HealthKit are still on. Profiles then last a
      year instead of 7 days.

## 2. Agreements

- [ ] App Store Connect › Business (Agreements, Tax and Banking): accept the **Paid Apps agreement**,
      add the bank account and the tax forms. In-app purchases only work once its status is *Active*.
- [ ] Optional: apply for the App Store Small Business Program (lower commission).

## 3. The app record

- [ ] Certificates, Identifiers & Profiles: register the bundle ID `com.notschebs.BeWaterMyFriend`
      (old name on purpose, like the App Group) with App Groups and HealthKit.
- [ ] App Store Connect › Apps › New App: iOS, name SipSensei (if taken, see the name checks in
      Concepts.md §5), primary language English, that bundle ID, any SKU.

## 4. The five in-app purchases

The IDs must match `SipSensei.storekit` and `PremiumProduct` exactly.

| Product ID | Type | Price | Display name | Notes |
|---|---|---|---|---|
| `com.notschebs.BeWaterMyFriend.premium` | Non-consumable | CHF 4.90 / USD 4.99 / EUR 4.99 | SipSensei Premium | Family Sharing **on**. Description says one-time, not a subscription. |
| `com.notschebs.BeWaterMyFriend.trial14` | Non-consumable | Free | 14-Day Trial | Apple's free-trial pattern for one-time unlocks (guideline 3.1.1); the name must state the length. |
| `com.notschebs.BeWaterMyFriend.tip.small` | Consumable | CHF/USD/EUR 1 | Small coffee | Tips unlock nothing but the cup. |
| `com.notschebs.BeWaterMyFriend.tip.coffee` | Consumable | 3 | Coffee | |
| `com.notschebs.BeWaterMyFriend.tip.big` | Consumable | 5 | Big thank-you | |

- [ ] For each: reference name, price (base country Switzerland; if CHF 4.90 isn't a price point, take
      the nearest one and tell Claude so the texts match), English display name and description,
      a review screenshot (the Premium page or the Tip jar), review notes.
- [ ] They show *Ready to Submit*. The first ones are reviewed together with the first app version.

## 5. Sandbox testing

- [ ] Users and Access › Sandbox › Testers: add a tester with an email that isn't an Apple Account yet.
- [ ] On the iPhone, after installing a build from Xcode: Settings › Developer › Sandbox Apple Account,
      sign in with the tester.
- [ ] Tell Claude: then `onSale = true` goes into a test build, and together we try buying Premium,
      the trial (14 days, ends by itself), each tip, Restore, and Family Sharing if possible.
      Sandbox purchases cost nothing.

## 6. Before release (not now)

- App privacy details, screenshots, the support page and the rest: Concepts.md §5.
- Translations of the store texts once the English is final.
