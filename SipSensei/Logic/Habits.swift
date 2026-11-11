import Foundation

/// The habits on the Habits card (11 Nov 2026). A fixed set, each turned on or
/// off with its own time. Raw values are stored: never rename them.
nonisolated enum Habit: String, CaseIterable, Codable, Sendable {
    /// At least `waterBeforeML` of goal fluid before a time (default 10:00). Drinks
    /// with alcohol don't count here, even though beer counts toward the goal.
    case waterEarly
    /// No caffeine from a time on (default 15:00) until the day ends.
    case noLateCaffeine
    /// The day's own goal reached.
    case goalReached
    /// No alcohol that day.
    case alcoholFree
    /// No gap longer than `maxGapHours` between the first and last drink.
    case steady
}

/// What a day did for one habit. Days without drinks are "no data", never missed.
nonisolated enum HabitResult: Equatable, Sendable {
    case kept, missed, noData
}

/// The user's choices, stored as one JSON text in `SettingsKey.habits`.
nonisolated struct HabitRules: Codable, Equatable, Sendable {
    var enabled: Set<Habit> = [.waterEarly, .noLateCaffeine, .goalReached]
    var waterBeforeMinutes = 10 * 60
    var caffeineCutoffMinutes = 15 * 60
    var maxGapHours = 3.0

    static let waterBeforeML = 250.0

    init() {}

    /// Empty or unreadable text gives the defaults.
    init(stored: String) {
        self = (try? JSONDecoder().decode(Self.self, from: Data(stored.utf8))) ?? HabitRules()
    }

    var stored: String {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

@MainActor
enum Habits {
    /// One habit on one logical day. `entries` may hold other days too.
    static func result(_ habit: Habit, day: Date, entries: [DrinkEntry], goalML: Double,
                       rules: HabitRules, boundary: DayBoundary) -> HabitResult {
        let interval = boundary.interval(forLogicalDay: day)
        let drinks = entries.filter { interval.contains($0.timestamp) && $0.timestamp < interval.end }
            .sorted { $0.timestamp < $1.timestamp }
        guard !drinks.isEmpty else { return .noData }
        let kept: Bool
        switch habit {
        case .waterEarly:
            let until = time(rules.waterBeforeMinutes, on: day, boundary: boundary)
            kept = drinks.filter { $0.timestamp < until && $0.alcoholGrams == 0 }.reduce(0) { $0 + $1.hydrationML } >= HabitRules.waterBeforeML
        case .noLateCaffeine:
            let from = time(rules.caffeineCutoffMinutes, on: day, boundary: boundary)
            kept = !drinks.contains { $0.timestamp >= from && $0.caffeineMg > 0 }
        case .goalReached:
            kept = Summaries.summary(forLogicalDay: day, entries: drinks, boundary: boundary).goalReached(goalML: goalML)
        case .alcoholFree:
            kept = !drinks.contains { $0.alcoholGrams > 0 }
        case .steady:
            // Real time between drinks, so a daylight-saving night counts its true length.
            let gaps = zip(drinks, drinks.dropFirst()).map { $1.timestamp.timeIntervalSince($0.timestamp) }
            kept = drinks.count >= 2 && (gaps.max() ?? 0) <= rules.maxGapHours * 3600
        }
        return kept ? .kept : .missed
    }

    /// Kept ÷ (kept + missed); nil when no day has data.
    static func score(_ results: [HabitResult]) -> Double? {
        let kept = results.filter { $0 == .kept }.count
        let judged = kept + results.filter { $0 == .missed }.count
        return judged > 0 ? Double(kept) / Double(judged) : nil
    }

    /// A clock time on a logical day. Times before the day end (e.g. 01:00 when the
    /// day ends at 03:00) fall on the next calendar date, still within that day.
    static func time(_ minutes: Int, on day: Date, boundary: DayBoundary) -> Date {
        let calendar = boundary.calendar
        let date = minutes < boundary.dayEndMinutes ? calendar.date(byAdding: .day, value: 1, to: day) ?? day : day
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date) ?? date
    }
}
