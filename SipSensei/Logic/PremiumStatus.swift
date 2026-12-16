import Foundation

/// The App Store products (16 Dec 2026). The IDs keep the old app name, like the bundle ID,
/// and must match App Store Connect and `SipSensei.storekit` exactly.
nonisolated enum PremiumProduct {
    /// One-time unlock, Family Sharing on. Not a subscription.
    static let premium = "com.notschebs.BeWaterMyFriend.premium"
    /// A free non-consumable that starts the trial (Apple guideline 3.1.1: "14-Day Trial").
    static let trial = "com.notschebs.BeWaterMyFriend.trial14"
    /// Consumables, smallest first. The first one unlocks the cup.
    static let tips = ["com.notschebs.BeWaterMyFriend.tip.small",
                       "com.notschebs.BeWaterMyFriend.tip.coffee",
                       "com.notschebs.BeWaterMyFriend.tip.big"]
    static let all = [premium, trial] + tips
    static let trialDays = 14
}

/// One purchase as the App Store reports it: only what the decision needs.
nonisolated struct PurchaseRecord: Equatable, Sendable {
    var productID: String
    /// Apple's signed date, so reinstalling or changing the clock doesn't restart the trial.
    var purchaseDate: Date
    /// Refunded: counts as never bought. Nothing the user saved is deleted.
    var revoked: Bool
}

/// What the purchases unlock. Pure, so every case is tested (`PremiumStatusTests`).
nonisolated struct PremiumEntitlements: Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case free
        case trial(daysLeft: Int, endsAt: Date)
        case trialEnded
        case premium
    }

    var status: Status
    /// The trial was started once; it can't be started again.
    var trialUsed: Bool
    var tipCount: Int

    var hasPremium: Bool {
        switch status {
        case .premium, .trial: true
        case .free, .trialEnded: false
        }
    }

    /// The thank-you cup: any tip, any size, once.
    var hasCup: Bool { tipCount > 0 }

    static let none = PremiumEntitlements(status: .free, trialUsed: false, tipCount: 0)

    init(status: Status, trialUsed: Bool, tipCount: Int) {
        self.status = status
        self.trialUsed = trialUsed
        self.tipCount = tipCount
    }

    init(records: [PurchaseRecord], now: Date, calendar: Calendar) {
        let valid = records.filter { !$0.revoked }
        tipCount = valid.filter { PremiumProduct.tips.contains($0.productID) }.count
        let trialStart = valid.filter { $0.productID == PremiumProduct.trial }.map(\.purchaseDate).min()
        trialUsed = trialStart != nil
        if valid.contains(where: { $0.productID == PremiumProduct.premium }) {
            status = .premium
        } else if let trialStart,
                  let ends = calendar.date(byAdding: .day, value: PremiumProduct.trialDays, to: trialStart) {
            if now < ends {
                // Partly used days count as a whole one, so the last day says "1 day left", not 0.
                let days = Int((ends.timeIntervalSince(now) / 86_400).rounded(.up))
                status = .trial(daysLeft: days, endsAt: ends)
            } else {
                status = .trialEnded
            }
        } else {
            status = .free
        }
    }
}
