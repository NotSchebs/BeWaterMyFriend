import Foundation

/// Stats › Week · Month · Year with ‹ › (block 3, 16 Dec 2026).
/// Offset 0 is the current period as before (last 7 days, last 30 days or the month so far,
/// the year so far). Going back shows whole calendar weeks, months or years, using the
/// user's start of week (`calendar.firstWeekday`).
nonisolated enum StatsSpan: String, CaseIterable, Identifiable, Sendable {
    case week = "Week", month = "Month", year = "Year"
    var id: String { rawValue }

    fileprivate var component: Calendar.Component {
        switch self { case .week: .weekOfYear; case .month: .month; case .year: .year }
    }
}

/// The days a Stats page shows and the days it compares with, both oldest first.
nonisolated struct StatsWindow: Equatable, Sendable {
    var days: [Date]
    var before: [Date]
    /// The last day shown: today for the current period.
    var lastDay: Date { days.last ?? .distantPast }
}

extension StatsPeriods {
    static func window(_ span: StatsSpan, offset: Int, calendarMonth: Bool, today: Date, calendar: Calendar) -> StatsWindow {
        if offset >= 0 {
            switch span {
            case .week, .month:
                let period: StatsPeriod = span == .week ? .days(7) : calendarMonth ? .calendarMonth : .days(30)
                return StatsWindow(days: days(period, today: today, calendar: calendar),
                                   before: previousDays(period, today: today, calendar: calendar))
            case .year:
                // The year so far against the same days last year (29 Feb → 28 Feb).
                let lastYear = calendar.date(byAdding: .year, value: -1, to: today) ?? today
                return StatsWindow(days: days(from: start(.year, of: today, calendar), through: today, calendar: calendar),
                                   before: days(from: start(.year, of: lastYear, calendar), through: lastYear, calendar: calendar))
            }
        }
        let shown = calendar.date(byAdding: span.component, value: offset, to: today) ?? today
        let earlier = calendar.date(byAdding: span.component, value: -1, to: start(span.component, of: shown, calendar)) ?? shown
        return StatsWindow(days: whole(span.component, of: shown, calendar), before: whole(span.component, of: earlier, calendar))
    }

    /// How far ‹ may go: the period that holds the first drink ever logged (0 without drinks).
    static func earliestOffset(_ span: StatsSpan, firstDay: Date?, today: Date, calendar: Calendar) -> Int {
        guard let firstDay else { return 0 }
        return offset(span, containing: firstDay, today: today, calendar: calendar)
    }

    /// The offset of the week, month or year that holds `day` (the calendar picker, 18 Dec 2026).
    /// 0 for the current one and for future days.
    static func offset(_ span: StatsSpan, containing day: Date, today: Date, calendar: Calendar) -> Int {
        let steps = calendar.dateComponents([span.component], from: start(span.component, of: day, calendar),
                                            to: start(span.component, of: today, calendar)).value(for: span.component) ?? 0
        return -max(steps, 0)
    }

    /// Year view: one point per month (oldest first) with the daily average of the days
    /// that have drinks. A month without drinks stays "no data". The goal is the average goal
    /// of the logged days; the month counts as reached when its average reaches that.
    static func monthly(_ points: [DayPoint], calendar: Calendar) -> [DayPoint] {
        let months = Dictionary(grouping: points) { start(.month, of: $0.day, calendar) }
        return months.keys.sorted().map { month in
            let all = months[month] ?? []
            let logged = all.filter { $0.ml != nil }
            let mean = { (values: [Double]) in values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }
            let ml = logged.isEmpty ? nil : mean(logged.compactMap(\.ml))
            let goal = mean((logged.isEmpty ? all : logged).map(\.goalML))
            return DayPoint(day: month, ml: ml, caffeineMg: mean(logged.map(\.caffeineMg)),
                            standardDrinks: mean(logged.map(\.standardDrinks)), goalML: goal, goalReached: (ml ?? 0) >= goal && ml != nil)
        }
    }

    /// Year view of the Training & weather chart: each part's average per month.
    static func monthly(_ parts: [StatsExtras.GoalPart], calendar: Calendar) -> [StatsExtras.GoalPart] {
        let months = Dictionary(grouping: parts) { start(.month, of: $0.day, calendar) }
        return months.keys.sorted().map { month in
            let all = months[month] ?? []
            let n = Double(max(all.count, 1))
            return StatsExtras.GoalPart(day: month, base: all.map(\.base).reduce(0, +) / n,
                                        workout: all.map(\.workout).reduce(0, +) / n, weather: all.map(\.weather).reduce(0, +) / n)
        }
    }

    private static func start(_ component: Calendar.Component, of day: Date, _ calendar: Calendar) -> Date {
        calendar.dateInterval(of: component, for: day)?.start ?? calendar.startOfDay(for: day)
    }

    private static func whole(_ component: Calendar.Component, of day: Date, _ calendar: Calendar) -> [Date] {
        guard let interval = calendar.dateInterval(of: component, for: day),
              let last = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return [] }
        return days(from: interval.start, through: last, calendar: calendar)
    }
}
