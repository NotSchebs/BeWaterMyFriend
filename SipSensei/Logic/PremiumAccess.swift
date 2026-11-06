import Foundation

/// The one place that decides what Premium unlocks (6 Nov 2026). Everything is
/// unlocked during development and testing; when Premium exists, change
/// `isUnlocked` here and every locked feature follows.
nonisolated enum PremiumAccess {
    enum Feature: Sendable {
        case csvExport
    }

    /// Flip to `false` (or check the purchase) to lock Premium features.
    static let developmentUnlocked = true

    static func isUnlocked(_ feature: Feature) -> Bool {
        developmentUnlocked
    }
}
