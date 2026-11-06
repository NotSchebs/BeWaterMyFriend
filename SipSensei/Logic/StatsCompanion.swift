import CoreGraphics
import Foundation

/// Where the drop stands on the Stats screen and what it says. Pure and tested;
/// StatsView only draws what this decides. There's only ever one drop: on the
/// bar the user tapped, or else on the spot the insight sentence is about.
enum StatsCompanion {
    enum Chart: Hashable, CaseIterable { case daily, weekly, weekday, caffeine, alcohol }

    /// A bar the drop stands on: a day (daily, caffeine, alcohol), a week's first day (weekly) or a weekday.
    struct Pin: Equatable {
        var chart: Chart
        var day: Date?
        var weekday: Int?
    }

    struct Spot: Equatable {
        var chart: Chart
        var day: Date?
        var weekday: Int?
        var text: String
        var mood: CompanionMood
        /// Share of the goal, for the drop's fill and size.
        var progress: Double
    }

    /// The tapped bar (`pin`), or the insight's spot when nothing is tapped.
    /// nil when there's nothing to stand on (too little data, a bar without data).
    /// `visible`: the charts on screen. The drop never stands on a hidden one:
    /// if the insight is about one, it stands on the latest day with drinks instead.
    static func spot(pin: Pin?, report: StatsReport, weekdays: [WeekdayPoint], entries: [DrinkEntry],
                     calendar: Calendar, today: Date, taps: Int,
                     visible: Set<Chart> = Set(Chart.allCases)) -> Spot? {
        if let pin {
            guard visible.contains(pin.chart) else { return nil }
            return spot(for: pin, text: nil, report: report, weekdays: weekdays, calendar: calendar, seed: taps)
        }
        guard let insight = StatsInsight.make(report: report, entries: entries, calendar: calendar,
                                              seed: CompanionLines.daySeed(today, calendar: calendar)) else { return nil }
        let target: Pin = switch insight.target {
        case .daily(let day): Pin(chart: .daily, day: day)
        case .weekday(let weekday): Pin(chart: .weekday, weekday: weekday)
        case .caffeine(let day): Pin(chart: .caffeine, day: day)
        }
        if visible.contains(target.chart) {
            return spot(for: target, text: insight.text, report: report, weekdays: weekdays, calendar: calendar, seed: taps)
        }
        guard visible.contains(.daily), let latest = report.points.last(where: { $0.ml != nil }) else { return nil }
        return spot(for: Pin(chart: .daily, day: latest.day), text: nil, report: report, weekdays: weekdays,
                    calendar: calendar, seed: taps)
    }

    private static func spot(for pin: Pin, text: String?, report: StatsReport, weekdays: [WeekdayPoint],
                             calendar: Calendar, seed: Int) -> Spot? {
        if pin.chart == .weekday {
            guard let weekday = pin.weekday, let point = weekdays.first(where: { $0.weekday == weekday }) else { return nil }
            return Spot(chart: .weekday, weekday: weekday,
                        text: text ?? CompanionLines.statsWeekday(ml: point.averageML,
                                                                  weekdayText: calendar.weekdaySymbols[weekday - 1], seed: seed),
                        mood: .calm, progress: point.averageGoalML > 0 ? point.averageML / point.averageGoalML : 0)
        }
        guard let day = pin.day, let point = report.points.first(where: { calendar.isDate($0.day, inSameDayAs: day) }) else { return nil }
        let dayText = point.day.formatted(.dateTime.weekday(.abbreviated).day().month())
        let line: String = switch pin.chart {
        case .caffeine: CompanionLines.statsCaffeine(mg: point.caffeineMg, dayText: dayText, seed: seed)
        case .alcohol: CompanionLines.statsAlcohol(standardDrinks: point.standardDrinks, dayText: dayText, seed: seed)
        default: CompanionLines.statsDay(ml: point.ml, goalML: point.goalML, dayText: dayText, seed: seed)
        }
        return Spot(chart: pin.chart, day: point.day, text: text ?? line,
                    mood: CompanionLogic.dayMood(standardDrinks: point.standardDrinks, caffeineMg: point.caffeineMg),
                    progress: point.goalML > 0 ? (point.ml ?? 0) / point.goalML : 0)
    }

    // MARK: One drop for every card (6 Nov 2026)

    /// What the drop does on a card that isn't about one bar.
    enum Pose: Equatable, Sendable {
        case calm, jittery, concerned, peekWithCup, proud, asleep, studying, flexing, sweating, relaxed, sprinting
    }

    /// The card with the drop. A tapped card wins while it's in view. Otherwise he
    /// stays on his card as long as it's in view (no jumping back and forth while
    /// scrolling) and only then moves to the topmost card in view.
    /// `inView`: the cards on screen, in layout order.
    static func activeCard(current: StatsCard?, inView: [StatsCard], tapped: StatsCard?) -> StatsCard? {
        if let tapped, inView.contains(tapped) { return tapped }
        if let current, inView.contains(current) { return current }
        return inView.first
    }

    /// His pose on a card. Bar charts use it for his face on the bar (caffeine
    /// jittery, alcohol concerned); cards without data put him to sleep.
    static func pose(for card: StatsCard, hasContent: Bool) -> Pose {
        guard hasContent else { return .asleep }
        switch card {
        case .daily, .weekly, .weekday, .waterShare: return .calm
        case .caffeine, .lastCaffeine, .caffeineLeft: return .jittery
        case .alcohol: return .concerned
        case .drinkTypes, .drinkCount: return .peekWithCup
        case .bestDay, .streak, .belt, .alcoholFree: return .proud
        case .timeOfDay, .firstLast, .calendar, .year, .nutrients, .goalChanges, .compare, .custom: return .studying
        case .workouts: return .flexing
        case .temperature: return .sweating
        case .weekend: return .relaxed
        case .pace: return .sprinting
        }
    }

    /// Where he stands on one bar chart: the tapped bar, else the insight's spot
    /// if it's about this chart, else a default (By weekday: always the best day; Caffeine
    /// and Alcohol: the day with the most; Daily and Weekly: the latest with data).
    static func cardSpot(chart: Chart, pin: Pin?, report: StatsReport, weekdays: [WeekdayPoint], weeks: [WeekPoint],
                         entries: [DrinkEntry], calendar: Calendar, today: Date, taps: Int) -> Spot? {
        if chart == .weekly {
            let target = pin?.chart == .weekly ? pin?.day : weeks.last(where: { $0.averageML != nil })?.weekStart
            guard let target, let week = weeks.first(where: { calendar.isDate($0.weekStart, inSameDayAs: target) }),
                  let avg = week.averageML else { return nil }
            let goal = week.goalRange.map { ($0.lowerBound + $0.upperBound) / 2 } ?? 0
            return Spot(chart: .weekly, day: week.weekStart,
                        text: CompanionLines.statsWeek(ml: avg, goalDays: week.goalDays, loggedDays: week.loggedDays,
                                                       weekText: week.weekStart.formatted(.dateTime.day().month()), seed: taps),
                        mood: .calm, progress: goal > 0 ? avg / goal : 0)
        }
        var target: Pin?
        var text: String?
        if let pin, pin.chart == chart {
            target = pin
        } else if chart != .weekday, let insight = StatsInsight.make(report: report, entries: entries, calendar: calendar,
                                                  seed: CompanionLines.daySeed(today, calendar: calendar)) {
            let insightPin: Pin = switch insight.target {
            case .daily(let day): Pin(chart: .daily, day: day)
            case .weekday(let weekday): Pin(chart: .weekday, weekday: weekday)
            case .caffeine(let day): Pin(chart: .caffeine, day: day)
            }
            if insightPin.chart == chart { target = insightPin; text = insight.text }
        }
        if target == nil {
            switch chart {
            case .weekday:
                let best = weekdays.max { ($0.averageGoalML > 0 ? $0.averageML / $0.averageGoalML : 0)
                                        < ($1.averageGoalML > 0 ? $1.averageML / $1.averageGoalML : 0) }
                target = best.map { Pin(chart: .weekday, weekday: $0.weekday) }
            case .caffeine:
                target = report.points.filter { $0.caffeineMg > 0 }.max { $0.caffeineMg < $1.caffeineMg }
                    .map { Pin(chart: .caffeine, day: $0.day) }
            case .alcohol:
                target = report.points.filter { $0.standardDrinks > 0 }.max { $0.standardDrinks < $1.standardDrinks }
                    .map { Pin(chart: .alcohol, day: $0.day) }
            default:
                break
            }
            // Daily (and caffeine/alcohol without any): the latest day with drinks.
            if target == nil, let latest = report.points.last(where: { $0.ml != nil }) {
                target = Pin(chart: chart, day: latest.day)
            }
        }
        guard let target, var spot = spot(for: target, text: text, report: report, weekdays: weekdays,
                                           calendar: calendar, seed: taps) else { return nil }
        // The card's own face: jittery for caffeine; on the Alcohol card never tipsy or
        // drunk, so drinking never looks like fun (the worried face is drawn by the view).
        switch chart {
        case .caffeine: spot.mood = .hyper
        case .alcohol: spot.mood = .calm
        default: break
        }
        return spot
    }

    /// Which donut slice a tap hit: the angle from 12 o'clock, clockwise (the
    /// way Swift Charts draws it), compared with each drink's running total.
    /// nil for the hole in the middle or outside the ring.
    static func donutSlice(at point: CGPoint, in size: CGSize, totals: [TintTotal],
                           innerRatio: Double = 0.55) -> DrinkTint? {
        let dx = point.x - size.width / 2, dy = point.y - size.height / 2
        let radius = min(size.width, size.height) / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        let total = totals.reduce(0) { $0 + $1.ml }
        guard distance >= radius * innerRatio, distance <= radius, total > 0 else { return nil }
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let target = angle / (2 * .pi) * total
        var running = 0.0
        return totals.first { slice in
            running += slice.ml
            return target <= running
        }?.tint
    }
}
