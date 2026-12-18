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

    static func days(from start: Date, through end: Date, calendar: Calendar) -> [Date] {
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

/// The Money page (Premium, 18 Dec 2026, step 4 batch 2): a year of spending, per drink type,
/// cost per day, the most expensive habit, a gentle monthly budget, saved this year.
extension Money {
    struct MonthSpend: Equatable, Sendable {
        /// The first day of the month.
        var month: Date
        var total: Double
        /// The current month only: what it comes to at this pace.
        var projected: Double?
    }

    struct CategorySpend: Equatable, Sendable {
        var category: DrinkCategory
        /// This month so far.
        var total: Double
        /// The same days of last month (1–18 Nov on 18 Dec), for a fair trend.
        var before: Double
    }

    struct Report: Equatable, Sendable {
        /// 12 months, oldest first, the last being the current one.
        var months: [MonthSpend] = []
        /// This month, most spent first.
        var categories: [CategorySpend] = []
        /// This month's spending ÷ its days so far.
        var perDay = 0.0
        var perYear: Double { perDay * 365 }
        /// The drink that cost the most over the last 90 days.
        var topHabit: DrinkSpend?
        var yearSpent = 0.0
        /// Days of this year so far, today included.
        var yearDays = 0
        var hasData: Bool { months.contains { $0.total > 0 } }
    }

    /// `entries` should hold at least the last 12 months of drinks with a price.
    @MainActor
    static func report(entries: [DrinkEntry], today: Date, boundary: DayBoundary) -> Report {
        let calendar = boundary.calendar
        var report = Report()
        let priced = entries.filter { $0.price != nil && ![.water, .sparklingWater].contains($0.category) }
            .map { (day: boundary.logicalDay(for: $0.timestamp), entry: $0) }
        let thisMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let daysSoFar = (calendar.dateComponents([.day], from: thisMonth, to: today).day ?? 0) + 1
        let daysInMonth = calendar.range(of: .day, in: .month, for: today)?.count ?? 30

        var byMonth: [Date: Double] = [:]
        for (day, entry) in priced {
            byMonth[calendar.dateInterval(of: .month, for: day)?.start ?? day, default: 0] += entry.price ?? 0
        }
        report.months = (0..<12).reversed().compactMap { back in
            guard let month = calendar.date(byAdding: .month, value: -back, to: thisMonth) else { return nil }
            let total = byMonth[month] ?? 0
            return MonthSpend(month: month, total: total,
                              projected: back == 0 && total > 0 ? total / Double(daysSoFar) * Double(daysInMonth) : nil)
        }

        let now = Set(StatsPeriods.days(.calendarMonth, today: today, calendar: calendar))
        let before = Set(StatsPeriods.previousDays(.calendarMonth, today: today, calendar: calendar))
        var categories: [DrinkCategory: CategorySpend] = [:]
        for (day, entry) in priced where now.contains(day) || before.contains(day) {
            var spend = categories[entry.category] ?? CategorySpend(category: entry.category, total: 0, before: 0)
            if now.contains(day) { spend.total += entry.price ?? 0 } else { spend.before += entry.price ?? 0 }
            categories[entry.category] = spend
        }
        report.categories = categories.values.filter { $0.total > 0 }
            .sorted { ($0.total, $1.category.rawValue) > ($1.total, $0.category.rawValue) }
        report.perDay = (byMonth[thisMonth] ?? 0) / Double(daysSoFar)

        let ninety = Set(StatsPeriods.days(.days(90), today: today, calendar: calendar))
        report.topHabit = spend(entries: priced.filter { ninety.contains($0.day) }.map(\.entry),
                                days: Array(ninety), boundary: boundary).byDrink.first

        let yearStart = calendar.dateInterval(of: .year, for: today)?.start ?? today
        report.yearSpent = priced.filter { $0.day >= yearStart && $0.day <= today }.reduce(0) { $0 + ($1.entry.price ?? 0) }
        report.yearDays = (calendar.dateComponents([.day], from: yearStart, to: today).day ?? 0) + 1
        return report
    }

    /// The gentle budget: how full it is (may pass 1) and whether to show it orange (from 80 %).
    /// Never red, never a warning: it only informs (user, 18 Dec 2026).
    static func budget(spent: Double, budget: Double) -> (fraction: Double, nearLimit: Bool)? {
        guard budget > 0 else { return nil }
        let fraction = spent / budget
        return (fraction, fraction >= 0.8)
    }
}
