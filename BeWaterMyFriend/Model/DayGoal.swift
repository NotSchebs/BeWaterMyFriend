import Foundation
import SwiftData

/// The goal of one logical day and what it was made of. Updated while the day
/// runs, frozen once it's over, so past days are never judged by today's goal.
@Model
final class DayGoal {
    /// "2026-11-02": the date it names, so travelling can't move it to another day.
    @Attribute(.unique) var dayKey: String
    var goalML: Double
    /// True when filled in afterwards instead of recorded on the day.
    var isEstimate: Bool
    // Only for a suggested goal; nil for a manual one.
    var weightKg: Double?
    var workoutMinutes: Double?
    var workoutML: Double?
    var maxTempC: Double?
    var heatML: Double?
    var coldML: Double?

    init(dayKey: String, goalML: Double, isEstimate: Bool, breakdown: GoalBreakdown? = nil) {
        self.dayKey = dayKey
        self.goalML = goalML
        self.isEstimate = isEstimate
        apply(breakdown)
    }

    func apply(_ breakdown: GoalBreakdown?) {
        weightKg = breakdown?.weightKg
        workoutMinutes = breakdown?.workoutMinutes
        workoutML = breakdown?.workoutML
        maxTempC = breakdown?.maxTempC
        heatML = breakdown?.heatML
        coldML = breakdown?.coldML
    }
}
