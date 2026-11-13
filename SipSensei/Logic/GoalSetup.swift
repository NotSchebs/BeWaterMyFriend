import Foundation

/// The tutorial's goal step (6 Nov 2026): a suggested goal next to a manual one.
/// The suggestion uses the same formula as Settings › Goal (`GoalCalculator`).
/// Without a weight from Apple Health it uses a typed weight; with neither there
/// is no suggestion yet and the step asks for the weight (13 Nov, no more
/// "average adult").
@MainActor
enum GoalSetup {
    struct Suggestion: Equatable, Sendable {
        var breakdown: GoalBreakdown
        /// True when weight or workouts came from Apple Health.
        var usesHealth: Bool
        var weightFromHealth: Bool
    }

    /// Same limits as the weight field in Settings › Goal.
    static let weightRange = 30.0...200.0

    /// HealthKit never says whether reading was allowed: no weight and no workouts
    /// looks the same as "not allowed", so both count as "without Health".
    static func suggestion(healthWeightKg: Double?, workoutMinutes: Double,
                           defaults: UserDefaults = .standard) -> Suggestion? {
        guard let weight = healthWeightKg ?? defaults.object(forKey: SettingsKey.manualWeightKg) as? Double else { return nil }
        let breakdown = GoalCalculator.breakdown(weightKg: weight, workoutMinutes: workoutMinutes, maxTempC: nil,
                                                 rules: GoalService.rules(from: defaults))
        return Suggestion(breakdown: breakdown, usesHealth: healthWeightKg != nil || workoutMinutes > 0,
                          weightFromHealth: healthWeightKg != nil)
    }

    /// A weight typed in the goal step, kept within `weightRange`.
    static func enterWeight(_ kg: Double, defaults: UserDefaults = .standard) {
        defaults.set(min(max(kg, weightRange.lowerBound), weightRange.upperBound), forKey: SettingsKey.manualWeightKg)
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
