import Foundation

/// The monthly report (18 Dec 2026, step 6; Premium). One page per finished month, found in
/// Settings › Stats › Monthly reports. Premium users get one pop-up when a new one is ready.
/// Days without drinks are "no data": averages and goal days only count days with drinks.
@MainActor
enum MonthlyReports {
    struct Report: Equatable {
        var month: Date
        var points: [DayPoint]
        var loggedDays: Int
        var goalDays: Int
        var averageML: Double?
        /// Days in a row with the goal reached, inside the month (days without drinks end a run).
        var longestGoalRun: Int
        var tintTotals: [TintTotal]
        /// Average on the days with caffeine.
        var caffeinePerDay: Double?
        /// Usual last caffeine, minutes after the logical day's start.
        var lastCaffeineMinutes: Double?
        var standardDrinks: Double
        /// Days with drinks and no alcohol.
        var alcoholFreeDays: Int
        var spend: Money.Spend
        /// Challenges that ended this month and earned a stamp.
        var stamps: [ChallengeKind]
        var previous: Summary?

        var hasData: Bool { loggedDays > 0 }
        var hasAlcohol: Bool { standardDrinks > 0 }
        var summary: Summary {
            Summary(averageML: averageML, goalShare: loggedDays > 0 ? Double(goalDays) / Double(loggedDays) : nil,
                    caffeinePerDay: caffeinePerDay, standardDrinks: standardDrinks,
                    spent: spend.hasData ? spend.total : nil)
        }
    }

    /// The numbers the next month is compared with.
    struct Summary: Equatable {
        var averageML: Double?
        var goalShare: Double?
        var caffeinePerDay: Double?
        var standardDrinks: Double
        var spent: Double?
    }

    /// `entries` should cover the month and the month before (for the comparison).
    static func make(month: Date, entries: [DrinkEntry], goals: DayGoals, boundary: DayBoundary,
                     challenges: [ChallengeResult] = [], withPrevious: Bool = true) -> Report {
        let calendar = boundary.calendar
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let days = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let last = calendar.date(byAdding: .day, value: days - 1, to: start) ?? start
        let interval = DateInterval(start: boundary.interval(forLogicalDay: start).start,
                                    end: boundary.interval(forLogicalDay: last).end)
        let inMonth = entries.filter { interval.contains($0.timestamp) }
        let stats = StatsCalculator.report(entries: inMonth, days: days, goals: goals, today: last, boundary: boundary)
        var run = 0, longest = 0
        for point in stats.points {
            run = point.ml != nil && point.goalReached ? run + 1 : 0
            longest = max(longest, run)
        }
        let caffeineDays = stats.points.filter { $0.caffeineMg > 0 }
        let stamps = challenges.filter { result in
            guard result.earnsStamp, let first = Challenges.day(fromKey: result.startKey, calendar: calendar),
                  let end = calendar.date(byAdding: .day, value: result.daysRun - 1, to: first) else { return false }
            return calendar.isDate(end, equalTo: start, toGranularity: .month)
        }.map(\.kind)
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: start) ?? start
        return Report(
            month: start, points: stats.points, loggedDays: stats.loggedDays, goalDays: stats.goalDays,
            averageML: stats.averageML, longestGoalRun: longest, tintTotals: stats.tintTotals,
            caffeinePerDay: caffeineDays.isEmpty ? nil : caffeineDays.map(\.caffeineMg).reduce(0, +) / Double(caffeineDays.count),
            lastCaffeineMinutes: StatsExtras.lastCaffeine(entries: inMonth, boundary: boundary),
            standardDrinks: stats.totalStandardDrinks,
            alcoholFreeDays: stats.points.filter { $0.ml != nil && $0.standardDrinks == 0 }.count,
            spend: Money.spend(entries: inMonth, days: StatsPeriods.days(from: start, through: last, calendar: calendar),
                                      boundary: boundary),
            stamps: stamps,
            previous: withPrevious ? {
                let before = make(month: previousMonth, entries: entries, goals: goals, boundary: boundary, withPrevious: false)
                return before.hasData ? before.summary : nil
            }() : nil)
    }

    /// Finished months from the first drink's month, newest first. The current month never counts.
    static func finishedMonths(firstDay: Date?, today: Date, calendar: Calendar) -> [Date] {
        guard let firstDay, let first = calendar.dateInterval(of: .month, for: firstDay)?.start,
              let current = calendar.dateInterval(of: .month, for: today)?.start else { return [] }
        var months: [Date] = []
        var month = calendar.date(byAdding: .month, value: -1, to: current) ?? current
        while month >= first {
            months.append(month)
            guard let earlier = calendar.date(byAdding: .month, value: -1, to: month) else { break }
            month = earlier
        }
        return months
    }

    static func key(for month: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month], from: month)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    /// The month-end pop-up: which month to announce (nil for none) and what to store as seen.
    /// The very first time nothing is announced: the first pop-up is for the next month that ends.
    /// Only the newest finished month is ever announced; older ones are just in the list.
    static func announcement(today: Date, lastSeen: String?, lastMonthHadDrinks: Bool,
                             calendar: Calendar) -> (month: Date?, seen: String) {
        let current = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: current) ?? current
        let key = key(for: lastMonth, calendar: calendar)
        guard let lastSeen, lastSeen < key else { return (nil, lastSeen ?? key) }
        return (lastMonthHadDrinks ? lastMonth : nil, key)
    }
}
