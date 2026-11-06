import Foundation

/// The tutorial's goal step (6 Nov 2026): a suggested goal next to a manual one.
/// The suggestion uses the same formula as Settings › Goal (`GoalCalculator`).
/// Without Apple Health it falls back to the weight entered in Settings, or an
/// average adult (70 kg), and says the goal gets more accurate with Health.
@MainActor
enum GoalSetup {
    struct Suggestion: Equatable, Sendable {
        var breakdown: GoalBreakdown
        /// True when weight or workouts came from Apple Health.
        var usesHealth: Bool
    }

    static let averageWeightKg = 70.0

    /// HealthKit never says whether reading was allowed: no weight and no workouts
    /// looks the same as "not allowed", so both count as "without Health".
    static func suggestion(healthWeightKg: Double?, workoutMinutes: Double,
                           defaults: UserDefaults = .standard) -> Suggestion {
        let weight = healthWeightKg ?? (defaults.object(forKey: SettingsKey.manualWeightKg) as? Double ?? averageWeightKg)
        let breakdown = GoalCalculator.breakdown(weightKg: weight, workoutMinutes: workoutMinutes, maxTempC: nil,
                                                 rules: GoalService.rules(from: defaults))
        return Suggestion(breakdown: breakdown, usesHealth: healthWeightKg != nil || workoutMinutes > 0)
    }

    /// Suggested mode: the app keeps the goal up to date from now on (GoalService).
    static func chooseSuggested(_ suggestion: Suggestion, defaults: UserDefaults = .standard) {
        defaults.set("suggested", forKey: SettingsKey.goalMode)
        defaults.set(suggestion.breakdown.goalML, forKey: SettingsKey.dailyGoalML)
        defaults.set(try? JSONEncoder().encode(suggestion.breakdown), forKey: SettingsKey.goalBreakdown)
    }

    static func chooseManual(goalML: Double, defaults: UserDefaults = .standard) {
        defaults.set("manual", forKey: SettingsKey.goalMode)
        defaults.set(goalML, forKey: SettingsKey.dailyGoalML)
    }
}
