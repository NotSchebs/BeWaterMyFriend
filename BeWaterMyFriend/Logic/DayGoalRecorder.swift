import Foundation
import SwiftData

/// What a day that wasn't recorded gets. Past temperatures were never stored, so
/// there's no weather part; the weight is today's. Pure and tested.
nonisolated enum DayGoalEstimate {
    static func make(isSuggested: Bool, currentGoalML: Double, weightKg: Double, workoutMinutes: Double,
                     rules: GoalRules) -> (goalML: Double, breakdown: GoalBreakdown?) {
        guard isSuggested else { return (currentGoalML, nil) }
        let breakdown = GoalCalculator.breakdown(weightKg: weightKg, workoutMinutes: workoutMinutes, maxTempC: nil,
                                                 rules: rules)
        return (breakdown.goalML, breakdown)
    }
}

/// Keeps one `DayGoal` per day: today's follows the goal, finished days stay as
/// they are, and days without one are filled in once.
@MainActor
enum DayGoalRecorder {
    private static var isFilling = false

    /// Saves today's goal, if it changed. Finished days are never touched.
    static func recordToday(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) {
        let boundary = boundary(defaults)
        let key = DayGoals.key(for: boundary.logicalDay(for: now), calendar: boundary.calendar)
        let goal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
        let breakdown = GoalService.isSuggested(defaults) ? GoalService.shared.breakdown.flatMap { $0.goalML == goal ? $0 : nil } : nil
        let descriptor = FetchDescriptor<DayGoal>(predicate: #Predicate { $0.dayKey == key })
        if let row = (try? context.fetch(descriptor))?.first {
            guard row.goalML != goal || row.isEstimate || (breakdown != nil && row.workoutMinutes != breakdown?.workoutMinutes)
                    || (breakdown != nil && row.maxTempC != breakdown?.maxTempC) else { return }
            row.goalML = goal
            row.isEstimate = false
            row.apply(breakdown)
        } else {
            context.insert(DayGoal(dayKey: key, goalML: goal, isEstimate: false, breakdown: breakdown))
        }
        try? context.save()
    }

    /// Gives every finished day with drinks but no goal an estimated one. Reads the
    /// whole history once, afterwards only the days since the last run. Goal days
    /// and streaks are then counted again; the belt can't drop (best count is kept).
    static func fillMissing(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) async {
        guard !isFilling else { return }
        isFilling = true
        defer { isFilling = false }

        let boundary = boundary(defaults)
        let calendar = boundary.calendar
        let until = boundary.interval(forLogicalDay: boundary.logicalDay(for: now)).start
        // A little earlier than last time: drinks can be logged a few days back.
        let from = (defaults.object(forKey: SettingsKey.dayGoalsFilledUntil) as? Date)
            .flatMap { calendar.date(byAdding: .day, value: -(LogTimeLimit.daysBack + 1), to: $0) } ?? .distantPast
        guard from < until else { return }

        let descriptor = FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from && $0.timestamp < until })
        let logged = Set(((try? context.fetch(descriptor)) ?? []).map { boundary.logicalDay(for: $0.timestamp) })
        let existing = Set(((try? context.fetch(FetchDescriptor<DayGoal>())) ?? []).map(\.dayKey))
        let missing = logged.filter { !existing.contains(DayGoals.key(for: $0, calendar: calendar)) }.sorted()

        if !missing.isEmpty {
            let isSuggested = GoalService.isSuggested(defaults)
            let currentGoal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
            let rules = GoalService.rules(from: defaults)
            let useWorkouts = defaults.object(forKey: SettingsKey.useWorkouts) as? Bool ?? true
            let weight = isSuggested ? await GoalService.latestWeight(defaults: defaults).kg : 0
            for day in missing {
                var minutes = 0.0
                if isSuggested && useWorkouts {
                    minutes = await HealthReader.shared.workoutMinutes(in: boundary.interval(forLogicalDay: day))
                }
                let estimate = DayGoalEstimate.make(isSuggested: isSuggested, currentGoalML: currentGoal, weightKg: weight,
                                                    workoutMinutes: minutes, rules: rules)
                context.insert(DayGoal(dayKey: DayGoals.key(for: day, calendar: calendar), goalML: estimate.goalML,
                                       isEstimate: true, breakdown: estimate.breakdown))
            }
            try? context.save()
            defaults.removeObject(forKey: SettingsKey.dojoArchive)
        }
        defaults.set(until, forKey: SettingsKey.dayGoalsFilledUntil)
    }

    private static func boundary(_ defaults: UserDefaults) -> DayBoundary {
        DayBoundary(dayEndMinutes: defaults.object(forKey: SettingsKey.dayEndMinutes) as? Int ?? SettingsDefault.dayEndMinutes)
    }
}

extension DayGoals {
    /// Today's goal is always the live one. A past day without a stored goal gets
    /// the base goal, not today's (which may include today's workout).
    @MainActor
    static func make(rows: [DayGoal], todayGoal: Double, today: Date, calendar: Calendar) -> DayGoals {
        var stored = Dictionary(rows.map { ($0.dayKey, $0.goalML) }, uniquingKeysWith: { first, _ in first })
        stored[key(for: today, calendar: calendar)] = todayGoal
        let base = GoalService.isSuggested() ? GoalService.shared.breakdown?.baseML : nil
        return DayGoals(stored: stored, fallback: base.map { min(max(($0 / 50).rounded() * 50, GoalCalculator.minimumGoalML), GoalCalculator.maximumSuggestedML) } ?? todayGoal,
                        calendar: calendar)
    }
}
