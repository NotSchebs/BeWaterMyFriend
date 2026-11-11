import Foundation

/// The period Stats shows (11 Nov 2026): a number of days (Week = 7, Month = 30),
/// or the calendar month so far ("November vs. October").
nonisolated enum StatsPeriod: Equatable, Sendable {
    case days(Int)
    case calendarMonth
}

/// Which logical days a period covers, as the start of each (like `DayBoundary.logicalDay`).
/// Day arithmetic goes through `Calendar`, so daylight-saving days count once.
enum StatsPeriods {
    /// The current period, oldest day first, ending today.
    static func days(_ period: StatsPeriod, today: Date, calendar: Calendar) -> [Date] {
        switch period {
        case .days(let n): return StatsCalculator.range(days: n, ending: today, calendar: calendar)
        case .calendarMonth:
            let first = calendar.dateInterval(of: .month, for: today)?.start ?? today
            return days(from: first, through: today, calendar: calendar)
        }
    }

    /// The period before: the n days before, or the same days of last month
    /// (1–11 Oct on 11 Nov; all of February on 31 March).
    static func previousDays(_ period: StatsPeriod, today: Date, calendar: Calendar) -> [Date] {
        switch period {
        case .days(let n):
            let end = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: today)) ?? today
            return StatsCalculator.range(days: n, ending: end, calendar: calendar)
        case .calendarMonth:
            guard let lastMonth = calendar.date(byAdding: .month, value: -1, to: today),  // clamps 31 Mar → 28 Feb
                  let first = calendar.dateInterval(of: .month, for: lastMonth)?.start else { return [] }
            return days(from: first, through: lastMonth, calendar: calendar)
        }
    }

    /// `count` periods, oldest first, the last being the current one. Past calendar months are whole.
    static func trend(_ period: StatsPeriod, count: Int, today: Date, calendar: Calendar) -> [[Date]] {
        (0..<max(count, 1)).reversed().map { back in
            switch period {
            case .days(let n):
                let end = calendar.date(byAdding: .day, value: -n * back, to: calendar.startOfDay(for: today)) ?? today
                return StatsCalculator.range(days: n, ending: end, calendar: calendar)
            case .calendarMonth:
                guard back > 0 else { return days(.calendarMonth, today: today, calendar: calendar) }
                guard let month = calendar.date(byAdding: .month, value: -back, to: today),
                      let whole = calendar.dateInterval(of: .month, for: month),
                      let last = calendar.date(byAdding: .day, value: -1, to: whole.end) else { return [] }
                return days(from: whole.start, through: last, calendar: calendar)
            }
        }
    }

    private static func days(from start: Date, through end: Date, calendar: Calendar) -> [Date] {
        let first = calendar.startOfDay(for: start), last = calendar.startOfDay(for: end)
        let count = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
        return (0..<max(count, 0)).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }
}

/// The money tracker (Premium, 11 Nov 2026). Prices are saved on each drink when
/// it's logged, so only drinks with a price count; water never does.
nonisolated enum Money {
    struct DrinkSpend: Equatable, Sendable {
        var name: String
        var total: Double
        var count: Int
        var averagePrice: Double { count > 0 ? total / Double(count) : 0 }
    }

    struct Spend: Equatable, Sendable {
        var total = 0.0
        /// Most spent first.
        var byDrink: [DrinkSpend] = []
        /// Non-water drinks in the period without a price (scans, drinks from before prices).
        var unpriced = 0
        var hasData: Bool { !byDrink.isEmpty }
    }

    /// Spending on the given logical days (`StatsPeriods`).
    @MainActor
    static func spend(entries: [DrinkEntry], days: [Date], boundary: DayBoundary) -> Spend {
        let wanted = Set(days)
        var result = Spend()
        var byName: [String: DrinkSpend] = [:]
        for entry in entries where ![.water, .sparklingWater].contains(entry.category) && wanted.contains(boundary.logicalDay(for: entry.timestamp)) {
            guard let price = entry.price else { result.unpriced += 1; continue }
            result.total += price
            byName[entry.name, default: DrinkSpend(name: entry.name, total: 0, count: 0)].total += price
            byName[entry.name]?.count += 1
        }
        result.byDrink = byName.values.sorted { ($0.total, $1.name) > ($1.total, $0.name) }
        return result
    }

    /// Positive = saved, negative = spent more than before.
    static func saved(spent: Double, before: Double) -> Double { before - spent }

    /// Against the usual weekly spend the user set; nil when none is set.
    static func savedVsUsual(spent: Double, usualPerWeek: Double?, days: Int) -> Double? {
        guard let usual = usualPerWeek, usual > 0 else { return nil }
        return usual * Double(days) / 7 - spent
    }

    /// Skipping one of these a week saves this much a month (52 weeks ÷ 12 months).
    static func skipOneAWeekPerMonth(averagePrice: Double) -> Double { averagePrice * 52 / 12 }
}
