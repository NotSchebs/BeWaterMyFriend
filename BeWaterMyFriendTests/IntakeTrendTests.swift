import XCTest
@testable import BeWaterMyFriend

@MainActor
final class IntakeTrendTests: XCTestCase {
    private var zurich: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()

    private func day(_ offset: Int) -> Date {
        zurich.date(byAdding: .day, value: offset, to: zurich.date(from: DateComponents(year: 2026, month: 10, day: 1))!)!
    }

    private func trend(days: Int = 30, values: [Int: Double]) -> IntakeTrend {
        let shown = (0..<days).map(day)
        let previous = (0..<days).map { day($0 - days) }
        let summaries = Dictionary(uniqueKeysWithValues: values.map { offset, value in
            let date = day(offset)
            var summary = DaySummary(day: date)
            summary.caffeineMg = value
            return (date, summary)
        })
        return StatsCalculator.intakeTrend(days: shown, previous: previous, summaries: summaries, value: \.caffeineMg)
    }

    private func logged(_ range: Range<Int>, _ value: Double) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: range.map { ($0, value) })
    }

    func testLineIsTheAverageOfTheLast7Days() {
        var values = logged(0..<7, 0)
        values[6] = 70
        values[5] = 70
        let t = trend(values: values)
        XCTAssertEqual(t.line.first { $0.day == day(6) }?.value ?? -1, 20, accuracy: 0.001)
    }

    func testDaysWithoutEntriesAreNotCountedAsZero() {
        // Logged 100 on four of seven days: the average is 100, not 57.
        let t = trend(values: [0: 100, 2: 100, 4: 100, 6: 100])
        XCTAssertEqual(t.line.last?.value ?? -1, 100, accuracy: 0.001)
    }

    func testTooFewLoggedDaysInAWindowLeavesAGap() {
        let t = trend(values: [0: 100, 1: 100, 2: 100])
        XCTAssertTrue(t.line.isEmpty)
    }

    func testNoLineForAMonthWithoutIt() {
        XCTAssertTrue(trend(values: logged(0..<30, 0)).line.isEmpty)
        var oneNight = logged(0..<30, 0)
        oneNight[10] = 2
        XCTAssertTrue(trend(values: oneNight).line.isEmpty, "one day isn't a direction")
    }

    func testComparisonNeedsHalfOfBothPeriods() {
        XCTAssertNil(trend(values: logged(0..<30, 100)).changePercent, "no earlier data")
        let short = logged(0..<30, 100).merging(logged(-5..<0, 50)) { a, _ in a }
        XCTAssertNil(trend(values: short).changePercent, "5 earlier days aren't enough")
        let full = logged(0..<30, 112).merging(logged(-30..<0, 100)) { a, _ in a }
        XCTAssertEqual(trend(values: full).changePercent ?? 0, 12, accuracy: 0.001)
    }

    func testNoPercentFromNothing() {
        let values = logged(0..<30, 100).merging(logged(-30..<0, 0)) { a, _ in a }
        XCTAssertNil(trend(values: values).changePercent)
    }

    func testCaption() {
        XCTAssertNil(IntakeTrend().caption(days: 30))
        XCTAssertEqual(IntakeTrend(changePercent: 12.4).caption(days: 30), "12 % more than the 30 days before.")
        XCTAssertEqual(IntakeTrend(changePercent: -30).caption(days: 30), "30 % less than the 30 days before.")
        XCTAssertEqual(IntakeTrend(changePercent: 3).caption(days: 30), "About the same as the 30 days before.")
        XCTAssertEqual(IntakeTrend(line: [.init(day: day(0), value: 1)]).caption(days: 30), "Line: 7-day average.")
    }

    func testWeekViewHasNoTrend() {
        let entry = DrinkEntry(timestamp: day(0).addingTimeInterval(43200), name: "Coffee", category: .coffee, volumeML: 250)
        let report = StatsCalculator.report(entries: [entry], days: 7, goals: .constant(2000), today: day(3),
                                            boundary: DayBoundary(dayEndMinutes: 0, calendar: zurich))
        XCTAssertEqual(report.caffeineTrend, IntakeTrend())
    }

    func testWeekGoalRangeIsLowestToHighestOfItsDays() {
        let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
        let goals = DayGoals(stored: [DayGoals.key(for: day(0), calendar: zurich): 2300, DayGoals.key(for: day(1), calendar: zurich): 3300],
                             fallback: 9000, calendar: zurich)
        let entries = [0, 1].map { DrinkEntry(timestamp: day($0).addingTimeInterval(43200), name: "Water", category: .water, volumeML: 1000) }
        let weeks = StatsCalculator.weeks(entries: entries, weeks: 1, goals: goals, today: day(1), boundary: boundary)
        XCTAssertEqual(weeks.last?.goalRange, 2300...3300)
    }

    func testWeekdayGoalRangeIsLowestToHighestOfThatWeekday() {
        // Three Thursdays: 1, 8 and 15 Oct 2026.
        let points = [(0, 2300.0), (7, 3300.0), (14, 2800.0)].map { offset, goal in
            DayPoint(day: day(offset), ml: 2000, caffeineMg: 0, standardDrinks: 0, goalML: goal, goalReached: false)
        }
        let weekdays = StatsCalculator.weekdays(points + [DayPoint(day: day(21), ml: nil, caffeineMg: 0, standardDrinks: 0,
                                                                   goalML: 9000, goalReached: false)], calendar: zurich)
        XCTAssertEqual(weekdays.count, 1)
        XCTAssertEqual(weekdays[0].goalRange, 2300...3300, "a day without drinks doesn't count")
    }
}
