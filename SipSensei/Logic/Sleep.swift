import Foundation

/// Sleep read from Apple Health (Premium "Sleep & drinking", and the bedtime line
/// on "Caffeine today"), 11 Nov 2026. Only used when the user allows it.
/// Everything here is a pattern, not proof, and not medical advice.
@MainActor
enum Sleep {
    struct Night: Equatable, Sendable {
        var start: Date
        var end: Date
        var asleepHours: Double
    }

    /// Asleep samples less than 2 h apart are one night; under 3 h asleep is a nap and left out.
    /// Overlaps (Watch and iPhone recording the same night) count once. Durations are
    /// real time, so the night the clocks change counts its true length.
    static func nights(from asleep: [DateInterval]) -> [Night] {
        var nights: [Night] = []
        for sample in asleep.sorted(by: { $0.start < $1.start }) {
            if let last = nights.last, sample.start.timeIntervalSince(last.end) < 2 * 3600 {
                let new = sample.end.timeIntervalSince(max(sample.start, last.end))
                nights[nights.count - 1].end = max(last.end, sample.end)
                nights[nights.count - 1].asleepHours += max(0, new) / 3600
            } else {
                nights.append(Night(start: sample.start, end: sample.end, asleepHours: sample.duration / 3600))
            }
        }
        return nights.filter { $0.asleepHours >= 3 }
    }

    /// The calendar day a night follows: the day before the morning you wake up.
    static func day(before night: Night, calendar: Calendar) -> Date {
        let wake = calendar.startOfDay(for: night.end)
        return calendar.date(byAdding: .day, value: -1, to: wake) ?? wake
    }

    /// Median time of falling asleep, in minutes after midnight. Counted from noon
    /// so 23:30 and 00:30 average to midnight, not to noon.
    static func usualBedtimeMinutes(_ nights: [Night], calendar: Calendar) -> Int? {
        let fromNoon = nights.map { night -> Int in
            let c = calendar.dateComponents([.hour, .minute], from: night.start)
            return ((c.hour ?? 0) * 60 + (c.minute ?? 0) + 12 * 60) % (24 * 60)
        }.sorted()
        guard !fromNoon.isEmpty else { return nil }
        return (fromNoon[fromNoon.count / 2] + 12 * 60) % (24 * 60)
    }

    /// Tonight's bedtime on a logical day: a time in the first 12 hours of the
    /// day (00:30) belongs to the coming night, not to this morning.
    static func bedtime(_ minutes: Int, on day: Date, boundary: DayBoundary) -> Date {
        let time = Habits.time(minutes, on: day, boundary: boundary)
        let dayStart = boundary.interval(forLogicalDay: day).start
        guard time.timeIntervalSince(dayStart) < 12 * 3600 else { return time }
        return boundary.calendar.date(byAdding: .day, value: 1, to: time) ?? time
    }

    enum Group: CaseIterable, Sendable {
        /// Caffeine at or after the "no caffeine after" habit time.
        case lateCaffeine
        case alcohol
        case goalDay
    }

    struct Comparison: Equatable, Sendable {
        var group: Group
        /// Average hours asleep after those days; nil with fewer than 3 nights.
        var thoseNights: Double?
        var otherNights: Double?
        var count: Int
    }

    static let minimumNights = 3

    /// Nights after days in each group against nights after the other days.
    /// Nights after days without drinks are left out (no data, not "other").
    static func compare(nights: [Night], entries: [DrinkEntry], goals: DayGoals, rules: HabitRules,
                        boundary: DayBoundary) -> [Comparison] {
        Group.allCases.map { group in
            var those: [Double] = [], others: [Double] = []
            for night in nights {
                let day = Sleep.day(before: night, calendar: boundary.calendar)
                let habit: Habit = switch group {
                case .lateCaffeine: .noLateCaffeine
                case .alcohol: .alcoholFree
                case .goalDay: .goalReached
                }
                // Late caffeine and alcohol are "missed" habits; a goal day is a "kept" one.
                switch (group, Habits.result(habit, day: day, entries: entries, goalML: goals.goal(for: day),
                                             rules: rules, boundary: boundary)) {
                case (_, .noData): continue
                case (.goalDay, .kept), (.lateCaffeine, .missed), (.alcohol, .missed): those.append(night.asleepHours)
                default: others.append(night.asleepHours)
                }
            }
            return Comparison(group: group, thoseNights: average(those), otherNights: average(others), count: those.count)
        }
    }

    private static func average(_ hours: [Double]) -> Double? {
        hours.count >= minimumNights ? hours.reduce(0, +) / Double(hours.count) : nil
    }
}
