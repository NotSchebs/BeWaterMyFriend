import Foundation

/// The Caffeine page (18 Dec 2026, step 4 batch 3). Rough estimates on top of
/// `StatsExtras.caffeineLeft`; not medical advice.
/// Free: the latest coffee time. Premium: caffeine before poor nights, the last-coffee trend.
@MainActor
enum CaffeineInsights {
    /// A typical coffee, and what still counts as "little" at bedtime (a rough guide, user 18 Dec 2026).
    static let referenceMg = 100.0
    static let bedtimeLimitMg = 50.0
    /// Nights under this many hours asleep count as poor.
    static let poorNightHours = 6.5
    static let minimumNights = 10

    /// The latest time a `referenceMg` drink keeps the caffeine at bedtime at or under
    /// `bedtimeLimitMg`, given what today's drinks leave at bedtime. nil when that's already over.
    /// Same model as `caffeineLeft`: 45 minutes uptake, then halving every `speed.halfLifeHours`.
    static func latestCoffee(alreadyAtBedtime: Double, bedtime: Date, speed: CaffeineSpeed) -> Date? {
        let room = bedtimeLimitMg - alreadyAtBedtime
        guard room > 0 else { return nil }
        let hours = 0.75 + speed.halfLifeHours * log2(referenceMg / room)
        return bedtime.addingTimeInterval(-hours * 3600)
    }

    struct NightSplit: Equatable, Sendable {
        /// Average caffeine (mg) on the day before a poor night, and before the other nights.
        var poorMg: Double
        var goodMg: Double
        var poorNights: Int
        var goodNights: Int
    }

    /// Caffeine on the day before each night, poor nights (< 6.5 h asleep) against the others.
    /// Only days with drinks count; nil with fewer than 10 such nights or none in a group.
    static func beforeNights(_ nights: [Sleep.Night], entries: [DrinkEntry], boundary: DayBoundary) -> NightSplit? {
        var byDay: [Date: Double] = [:]
        for entry in entries { byDay[boundary.logicalDay(for: entry.timestamp), default: 0] += entry.caffeineMg }
        var poor: [Double] = [], good: [Double] = []
        for night in nights {
            guard let mg = byDay[Sleep.day(before: night, calendar: boundary.calendar)] else { continue }
            if night.asleepHours < poorNightHours { poor.append(mg) } else { good.append(mg) }
        }
        guard poor.count + good.count >= minimumNights, !poor.isEmpty, !good.isEmpty else { return nil }
        return NightSplit(poorMg: poor.reduce(0, +) / Double(poor.count), goodMg: good.reduce(0, +) / Double(good.count),
                          poorNights: poor.count, goodNights: good.count)
    }

    struct WeekPoint: Equatable, Sendable {
        var weekStart: Date
        /// Average time of the day's last caffeine, in minutes after the logical day started; nil without any.
        var minutes: Double?
    }

    /// The last `weeks` weeks (the user's start of week), oldest first, ending with the current one.
    static func lastCoffeeTrend(entries: [DrinkEntry], today: Date, boundary: DayBoundary, weeks: Int = 12) -> [WeekPoint] {
        let calendar = boundary.calendar
        var lastByDay: [Date: Date] = [:]
        for entry in entries where entry.caffeineMg > 0 {
            let day = boundary.logicalDay(for: entry.timestamp)
            lastByDay[day] = max(lastByDay[day] ?? entry.timestamp, entry.timestamp)
        }
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<weeks).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let minutes = lastByDay.filter { $0.key >= start && $0.key < end }.map { day, last in
                last.timeIntervalSince(boundary.interval(forLogicalDay: day).start) / 60
            }
            return WeekPoint(weekStart: start, minutes: minutes.isEmpty ? nil : minutes.reduce(0, +) / Double(minutes.count))
        }
    }
}
