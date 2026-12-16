import SwiftUI

extension EnvironmentValues {
    /// The drop's look on Today, already limited to what's unlocked (block 4).
    @Entry var dropLook = DropLook()
    @Entry var todayBackground = TodayBackground.waves
}

/// Reads the Appearance choices once at the root and hands them down, so views
/// that draw the drop or the background don't each read eight settings.
struct CosmeticsReader: ViewModifier {
    @AppStorage(SettingsKey.dojoBestStreak) private var bestStreak = 0
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    @AppStorage(SettingsKey.todayBackground) private var background = "waves"
    @AppStorage(SettingsKey.dropHat) private var hat = false
    @AppStorage(SettingsKey.dropPlate) private var plate = false
    @AppStorage(SettingsKey.dropCup) private var cup = false
    @AppStorage(SettingsKey.dropHand) private var hand = ""
    @AppStorage(SettingsKey.dropSuit) private var suit = false

    func body(content: Content) -> some View {
        let unlocks = Cosmetics.unlocks(bestStreak: bestStreak, bestGoalDays: bestGoalDays, prestigeLevel: prestigeLevel)
        let chosen = TodayBackground(stored: background)
        content
            .environment(\.dropLook, unlocks.look(hat: hat, plate: plate,
                                                  hand: cup ? .cup : HandItem(rawValue: hand) ?? .none, suit: suit))
            .environment(\.todayBackground, unlocks.allows(chosen) ? chosen : .waves)
    }
}

enum Cosmetics {
    /// What's earned and bought right now. Premium items follow `PremiumAccess` (all unlocked until on sale).
    static func unlocks(bestStreak: Int, bestGoalDays: Int, prestigeLevel: Int) -> CosmeticUnlocks {
        CosmeticUnlocks(bestStreak: bestStreak, bestGoalDays: bestGoalDays, prestigeLevel: prestigeLevel,
                        premium: PremiumAccess.isUnlocked(.looks), cup: PremiumAccess.isUnlocked(.cup))
    }
}
