import Foundation
import SwiftData

/// Challenges (block 4+, 18 Dec 2026; decided with the user): one at a time, 7 or 30 days from
/// the day it starts. Free for everyone. A missed day never ends it; days without drinks are
/// "no data" and don't count, like Habits. Stored as one JSON text in `SettingsKey.challenges`.
/// Raw values are stored: never rename them.
nonisolated enum ChallengeKind: String, CaseIterable, Codable, Sendable {
    // The Habits card's rules (same raw values as `Habit`), judged with its settings.
    case waterEarly, noLateCaffeine, goalReached, alcoholFree, steady
    /// No soft drink or energy drink that day.
    case noSoftDrinks
    /// Caffeine under `Challenge.caffeineLimitMg` that day.
    case caffeineUnder
    /// No drink with a price that day (water never has one).
    case noSpending

    var habit: Habit? { Habit(rawValue: rawValue) }
}

nonisolated struct Challenge: Codable, Equatable, Sendable {
    var kind: ChallengeKind
    /// 7 or 30 days.
    var length: Int
    /// The first logical day as text ("2026-12-18", `DayGoals.key`), so travelling can't move it.
    var startKey: String
    var caffeineLimitMg = 200.0

    static let lengths = [7, 30]
}

/// A finished or ended challenge, kept in the history.
nonisolated struct ChallengeResult: Codable, Equatable, Sendable {
    var kind: ChallengeKind
    var length: Int
    var startKey: String
    var kept: Int
    /// Days with data (kept + missed).
    var judged: Int
    /// Days it ran: `length`, or fewer when ended early.
    var daysRun: Int
    var endedEarly: Bool

    /// A Dojo stamp: a full 30-day challenge with at least 80 % of the days with data kept.
    var earnsStamp: Bool {
        length == 30 && !endedEarly && judged > 0 && Double(kept) >= 0.8 * Double(judged)
    }
}

/// The running challenge and the history, newest last.
nonisolated struct ChallengeLog: Codable, Equatable, Sendable {
    var active: Challenge?
    var history: [ChallengeResult] = []

    init() {}

    /// Empty or unreadable text gives an empty log.
    init(stored: String) {
        self = (try? JSONDecoder().decode(Self.self, from: Data(stored.utf8))) ?? ChallengeLog()
    }

    var stored: String {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

@MainActor
enum Challenges {
    /// The challenge's logical days, oldest first.
    static func days(_ challenge: Challenge, calendar: Calendar) -> [Date] {
        guard let start = day(fromKey: challenge.startKey, calendar: calendar) else { return [] }
        return (0..<challenge.length).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// 1 on the first day; above `length` once it's over.
    static func dayNumber(_ challenge: Challenge, today: Date, calendar: Calendar) -> Int {
        guard let start = day(fromKey: challenge.startKey, calendar: calendar) else { return 1 }
        return (calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
    }

    static func isOver(_ challenge: Challenge, today: Date, calendar: Calendar) -> Bool {
        dayNumber(challenge, today: today, calendar: calendar) > challenge.length
    }

    /// One day of a challenge. `entries` may hold other days too.
    static func result(_ challenge: Challenge, day: Date, entries: [DrinkEntry], goals: DayGoals,
                       rules: HabitRules, boundary: DayBoundary) -> HabitResult {
        if let habit = challenge.kind.habit {
            return Habits.result(habit, day: day, entries: entries, goalML: goals.goal(for: day), rules: rules, boundary: boundary)
        }
        let interval = boundary.interval(forLogicalDay: day)
        let drinks = entries.filter { interval.contains($0.timestamp) && $0.timestamp < interval.end }
        guard !drinks.isEmpty else { return .noData }
        let kept: Bool
        switch challenge.kind {
        case .noSoftDrinks: kept = !drinks.contains { $0.category == .softDrink || $0.category == .energyDrink }
        case .caffeineUnder: kept = drinks.reduce(0) { $0 + $1.caffeineMg } < challenge.caffeineLimitMg
        case .noSpending: kept = !drinks.contains { ($0.price ?? 0) > 0 }
        default: kept = false  // habits are handled above
        }
        return kept ? .kept : .missed
    }

    /// The history entry. `results` are the days so far (today included when ended early).
    static func finish(_ challenge: Challenge, results: [HabitResult], endedEarly: Bool) -> ChallengeResult {
        let kept = results.filter { $0 == .kept }.count
        return ChallengeResult(kind: challenge.kind, length: challenge.length, startKey: challenge.startKey,
                               kept: kept, judged: kept + results.filter { $0 == .missed }.count,
                               daysRun: min(results.count, challenge.length), endedEarly: endedEarly)
    }

    /// Moves a challenge that is over into the history. Fetches only its days.
    static func settle(context: ModelContext, defaults: UserDefaults = .standard) {
        var log = ChallengeLog(stored: defaults.string(forKey: SettingsKey.challenges) ?? "")
        guard let challenge = log.active else { return }
        let boundary = DayBoundary.current(defaults: defaults)
        let today = boundary.logicalDay(for: .now)
        guard isOver(challenge, today: today, calendar: boundary.calendar) else { return }
        let results = dayResults(challenge, through: nil, context: context, defaults: defaults, boundary: boundary)
        log.history.append(finish(challenge, results: results, endedEarly: false))
        log.active = nil
        defaults.set(log.stored, forKey: SettingsKey.challenges)
    }

    /// Each day's result, up to and including `through` (all days when nil).
    static func dayResults(_ challenge: Challenge, through last: Date?, context: ModelContext,
                           defaults: UserDefaults = .standard, boundary: DayBoundary) -> [HabitResult] {
        let days = days(challenge, calendar: boundary.calendar).filter { last == nil || $0 <= last! }
        guard let first = days.first, let end = days.last else { return [] }
        let from = boundary.interval(forLogicalDay: first).start
        let until = boundary.interval(forLogicalDay: end).end
        let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(
            predicate: #Predicate { $0.timestamp >= from && $0.timestamp < until }))) ?? []
        let dayGoals = (try? context.fetch(FetchDescriptor<DayGoal>())) ?? []
        let goal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
        let goals = DayGoals.make(rows: dayGoals, todayGoal: goal, today: boundary.logicalDay(for: .now), calendar: boundary.calendar)
        let rules = HabitRules(stored: defaults.string(forKey: SettingsKey.habits) ?? "")
        return days.map { result(challenge, day: $0, entries: entries, goals: goals, rules: rules, boundary: boundary) }
    }

    static func day(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
