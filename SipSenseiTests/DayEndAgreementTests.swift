import XCTest
@testable import SipSensei

/// The day end, checked across the app (13 Nov): with "Day ends at" 03:00, a drink
/// at 02:55 belongs to the day before and one at 03:05 to the new day, and History,
/// Stats, habits, the day's goal and the widget all agree on that.
@MainActor
final class DayEndAgreementTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 3 * 60, calendar: zurich)
    private let thursday = date(2026, 11, 12)
    private let friday = date(2026, 11, 13)
    private lazy var before = DrinkEntry(timestamp: date(2026, 11, 13, 2, 55), name: "Water", category: .water, volumeML: 250)
    private lazy var after = DrinkEntry(timestamp: date(2026, 11, 13, 3, 5), name: "Water", category: .water, volumeML: 500)
    private var entries: [DrinkEntry] { [before, after] }

    func testHistoryPutsEachDrinkOnItsOwnDay() {
        let days = Dictionary(uniqueKeysWithValues: Summaries.daily(entries: entries, boundary: boundary).map { ($0.day, $0.goalFluidML) })
        XCTAssertEqual(days, [thursday: 250, friday: 500])
    }

    func testStatsAgree() {
        let report = StatsCalculator.report(entries: entries, days: 7, goals: .constant(2000), today: friday, boundary: boundary)
        XCTAssertEqual(report.points.first { $0.day == thursday }?.ml, 250)
        XCTAssertEqual(report.points.first { $0.day == friday }?.ml, 500)
    }

    func testHabitsAgree() {
        let rules = HabitRules()
        XCTAssertEqual(Habits.result(.goalReached, day: friday, entries: entries, goalML: 500, rules: rules, boundary: boundary), .kept)
        XCTAssertEqual(Habits.result(.goalReached, day: thursday, entries: entries, goalML: 500, rules: rules, boundary: boundary), .missed)
        // 02:55 is late Thursday night, not Friday morning.
        XCTAssertEqual(Habits.result(.waterEarly, day: thursday, entries: entries, goalML: 500, rules: rules, boundary: boundary), .missed)
    }

    func testEachDrinkIsJudgedAgainstItsOwnDaysGoal() {
        XCTAssertEqual(DayGoals.key(for: boundary.logicalDay(for: before.timestamp), calendar: zurich), "2026-11-12")
        XCTAssertEqual(DayGoals.key(for: boundary.logicalDay(for: after.timestamp), calendar: zurich), "2026-11-13")
        let goals = DayGoals(stored: ["2026-11-12": 250, "2026-11-13": 3000], fallback: 2000, calendar: zurich)
        let report = StatsCalculator.report(entries: entries, days: 2, goals: goals, today: friday, boundary: boundary)
        XCTAssertEqual(report.points.map(\.goalReached), [true, false], "Thursday reached its 250 ml, Friday not its 3000 ml")
    }

    func testWidgetAgrees() {
        let snapshot = WidgetSnapshot(goalML: 2000, dayEndMinutes: 3 * 60, beltRaw: 0, prestige: 0,
                                      recent: entries.map(WidgetDrink.init(entry:)), quickDrinks: [])
        XCTAssertEqual(WidgetState.make(snapshot: snapshot, pending: [], now: date(2026, 11, 13, 2, 58), calendar: zurich).ml, 250,
                       "at 02:58 the widget still shows Thursday")
        XCTAssertEqual(WidgetState.make(snapshot: snapshot, pending: [], now: date(2026, 11, 13, 10), calendar: zurich).ml, 500,
                       "after 03:00 only Friday's drink counts")
    }
}
