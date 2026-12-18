import XCTest
@testable import SipSensei

@MainActor
final class StatsBrowseTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        c.firstWeekday = 2  // Monday
        return c
    }()

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    // Wednesday 16 Dec 2026
    private var today: Date { day(2026, 12, 16) }

    func testCurrentPeriodsStayAsBefore() {
        let week = StatsPeriods.window(.week, offset: 0, calendarMonth: false, today: today, calendar: calendar)
        XCTAssertEqual(week.days, StatsPeriods.days(.days(7), today: today, calendar: calendar))
        XCTAssertEqual(week.before.count, 7)
        let month = StatsPeriods.window(.month, offset: 0, calendarMonth: true, today: today, calendar: calendar)
        XCTAssertEqual(month.days.first, day(2026, 12, 1))
        XCTAssertEqual(month.lastDay, today)
    }

    func testPastWeekIsAWholeCalendarWeek() {
        let w = StatsPeriods.window(.week, offset: -1, calendarMonth: false, today: today, calendar: calendar)
        XCTAssertEqual(w.days.first, day(2026, 12, 7))   // Monday
        XCTAssertEqual(w.days.last, day(2026, 12, 13))   // Sunday
        XCTAssertEqual(w.before.first, day(2026, 11, 30))
        XCTAssertEqual(w.before.count, 7)
    }

    func testWeekStartIsRespected() {
        var sunday = calendar
        sunday.firstWeekday = 1
        let w = StatsPeriods.window(.week, offset: -1, calendarMonth: false, today: today, calendar: sunday)
        XCTAssertEqual(w.days.first, day(2026, 12, 6))
    }

    func testPastMonthIsWholeAndComparesWithTheMonthBefore() {
        let m = StatsPeriods.window(.month, offset: -10, calendarMonth: false, today: today, calendar: calendar)
        XCTAssertEqual(m.days.first, day(2026, 2, 1))
        XCTAssertEqual(m.days.count, 28)
        XCTAssertEqual(m.before.first, day(2026, 1, 1))
        XCTAssertEqual(m.before.count, 31)
    }

    func testYears() {
        let now = StatsPeriods.window(.year, offset: 0, calendarMonth: false, today: today, calendar: calendar)
        XCTAssertEqual(now.days.first, day(2026, 1, 1))
        XCTAssertEqual(now.lastDay, today)
        XCTAssertEqual(now.before.first, day(2025, 1, 1))
        XCTAssertEqual(now.before.last, day(2025, 12, 16))
        let last = StatsPeriods.window(.year, offset: -1, calendarMonth: false, today: today, calendar: calendar)
        XCTAssertEqual(last.days.count, 365)
        XCTAssertEqual(last.days.first, day(2025, 1, 1))
        XCTAssertEqual(last.before.count, 366)  // 2024, a leap year
    }

    func testLeapDayYearSoFar() {
        let leap = day(2028, 2, 29)
        let w = StatsPeriods.window(.year, offset: 0, calendarMonth: false, today: leap, calendar: calendar)
        XCTAssertEqual(w.before.last, day(2027, 2, 28))
    }

    func testEarliestOffsetStopsAtTheFirstDrink() {
        let first = day(2026, 10, 20)
        XCTAssertEqual(StatsPeriods.earliestOffset(.month, firstDay: first, today: today, calendar: calendar), -2)
        XCTAssertEqual(StatsPeriods.earliestOffset(.year, firstDay: first, today: today, calendar: calendar), 0)
        XCTAssertEqual(StatsPeriods.earliestOffset(.week, firstDay: day(2026, 12, 7), today: today, calendar: calendar), -1)
        XCTAssertEqual(StatsPeriods.earliestOffset(.week, firstDay: nil, today: today, calendar: calendar), 0)
    }

    func testOffsetOfAPickedDay() {
        // today is Wed 16 Dec 2026, weeks start on Monday.
        XCTAssertEqual(StatsPeriods.offset(.week, containing: day(2026, 12, 14), today: today, calendar: calendar), 0)
        XCTAssertEqual(StatsPeriods.offset(.week, containing: day(2026, 12, 13), today: today, calendar: calendar), -1)
        XCTAssertEqual(StatsPeriods.offset(.month, containing: day(2026, 11, 30), today: today, calendar: calendar), -1)
        XCTAssertEqual(StatsPeriods.offset(.month, containing: day(2025, 12, 31), today: today, calendar: calendar), -12)
        XCTAssertEqual(StatsPeriods.offset(.year, containing: day(2024, 6, 1), today: today, calendar: calendar), -2)
        XCTAssertEqual(StatsPeriods.offset(.month, containing: day(2027, 1, 5), today: today, calendar: calendar), 0)
    }

    func testMonthlyAveragesOnlyLoggedDays() {
        let points = [
            DayPoint(day: day(2026, 1, 1), ml: 2000, caffeineMg: 100, standardDrinks: 0, goalML: 2000, goalReached: true),
            DayPoint(day: day(2026, 1, 2), ml: nil, caffeineMg: 0, standardDrinks: 0, goalML: 2000, goalReached: false),
            DayPoint(day: day(2026, 1, 3), ml: 1000, caffeineMg: 0, standardDrinks: 2, goalML: 2200, goalReached: false),
            DayPoint(day: day(2026, 2, 1), ml: nil, caffeineMg: 0, standardDrinks: 0, goalML: 2000, goalReached: false),
        ]
        let months = StatsPeriods.monthly(points, calendar: calendar)
        XCTAssertEqual(months.map(\.day), [day(2026, 1, 1), day(2026, 2, 1)])
        XCTAssertEqual(months[0].ml, 1500)
        XCTAssertEqual(months[0].caffeineMg, 50)
        XCTAssertEqual(months[0].standardDrinks, 1)
        XCTAssertEqual(months[0].goalML, 2100)
        XCTAssertFalse(months[0].goalReached)
        XCTAssertNil(months[1].ml)
        XCTAssertFalse(months[1].goalReached)
    }
}
