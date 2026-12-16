import Foundation

/// The one place that decides what Premium unlocks (6 Nov 2026; real purchases 16 Dec 2026).
/// Views ask `isUnlocked`; reading `PurchaseStore.shared.entitlements` here makes them redraw
/// by themselves after a purchase, a refund or the trial ending.
enum PremiumAccess {
    enum Feature: Sendable {
        /// Premium Stats cards, the Habits trend and prices on drinks (11 Nov 2026).
        case stats
        /// The coffee cup, the thank-you for any tip.
        case cup
        /// Supporter looks: palettes, app icons, the drop's accessories, backgrounds (block 4).
        case looks
    }

    /// Off until Premium goes on sale (with the Stats widget, after block 3 of docs/roadmap/Roadmap.md). While off,
    /// everything is unlocked and no store is contacted, so builds installed from the Mac keep working.
    static let onSale = false

    /// Locks are real: on sale, or the debug switch for trying purchases with SipSensei.storekit.
    static var enforced: Bool {
        if onSale { return true }
        #if DEBUG
        return UserDefaults.standard.bool(forKey: SettingsKey.premiumTestStore) && !AppEnvironment.isUITest
        #else
        return false
        #endif
    }

    static func isUnlocked(_ feature: Feature) -> Bool {
        guard enforced else { return true }
        let entitlements = PurchaseStore.shared.entitlements
        switch feature {
        case .stats, .looks: return entitlements.hasPremium
        case .cup: return entitlements.hasCup
        }
    }
}
