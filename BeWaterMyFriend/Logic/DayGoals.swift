import Foundation

/// Which goal counts for which day. Everything that judges a day asks this, so
/// a past day is never measured against today's goal.
nonisolated struct DayGoals: Equatable, Sendable {
    /// Goal per `key(for:calendar:)`.
    var stored: [String: Double]
    /// For a day without a stored goal.
    var fallback: Double
    var calendar: Calendar = .current

    /// The same goal for every day.
    static func constant(_ goal: Double) -> DayGoals { DayGoals(stored: [:], fallback: goal) }

    func goal(for day: Date) -> Double {
        if stored.isEmpty { return fallback }
        return stored[Self.key(for: day, calendar: calendar)] ?? fallback
    }

    /// "2026-11-02" for the logical day `day` (its midnight). Sorts like the dates do.
    static func key(for day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
