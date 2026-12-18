import XCTest
@testable import SipSensei

/// The Money page (18 Dec 2026): a year by month, per type, per day, the top habit, budget, year.
@MainActor
final class MoneyReportTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
    private let today = date(2026, 12, 10)

    private func drink(_ name: String, _ category: DrinkCategory, _ price: Double?, _ time: Date) -> DrinkEntry {
        let entry = DrinkEntry(timestamp: time, name: name, category: category, volumeML: 250)
        entry.price = price
        return entry
    }

    func testTwelveMonthsWithAProjectionForThisMonth() {
        let report = Money.report(entries: [
            drink("Latte", .coffee, 5, date(2026, 12, 2, 9)),
            drink("Latte", .coffee, 5, date(2026, 12, 9, 9)),
            drink("Cola", .softDrink, 3, date(2026, 1, 15, 12)),
            drink("Cola", .softDrink, 3, date(2025, 12, 15, 12)),  // 13 months back: left out
        ], today: today, boundary: boundary)
        XCTAssertEqual(report.months.count, 12)
        XCTAssertEqual(report.months.first?.month, date(2026, 1, 1))
        XCTAssertEqual(report.months.first?.total, 3)
        XCTAssertEqual(report.months.last?.total, 10)
        XCTAssertEqual(report.months.last?.projected ?? 0, 10.0 / 10 * 31, accuracy: 0.001, "10 days so far of 31")
        XCTAssertNil(report.months.first?.projected)
        XCTAssertEqual(report.perDay, 1, accuracy: 0.001)
        XCTAssertEqual(report.perYear, 365, accuracy: 0.001)
    }

    func testCategoriesCompareTheSameDaysOfLastMonth() {
        let report = Money.report(entries: [
            drink("Latte", .coffee, 5, date(2026, 12, 3, 9)),
            drink("Latte", .coffee, 4, date(2026, 11, 3, 9)),
            drink("Latte", .coffee, 4, date(2026, 11, 20, 9)),  // after 10 Nov: not compared
            drink("Beer", .beer, 7, date(2026, 12, 5, 20)),
        ], today: today, boundary: boundary)
        XCTAssertEqual(report.categories.map(\.category), [.beer, .coffee])
        XCTAssertEqual(report.categories.last?.before, 4)
    }

    func testWaterAndUnpricedDrinksNeverCount() {
        let report = Money.report(entries: [
            drink("Bottle", .water, 2, date(2026, 12, 3, 9)),
            drink("Tea", .tea, nil, date(2026, 12, 3, 9)),
        ], today: today, boundary: boundary)
        XCTAssertFalse(report.hasData)
        XCTAssertNil(report.topHabit)
    }

    func testTopHabitIsTheLast90DaysAndYearSpentStartsInJanuary() {
        let report = Money.report(entries: [
            drink("Latte", .coffee, 5, date(2026, 12, 1, 9)),
            drink("Latte", .coffee, 5, date(2026, 11, 1, 9)),
            drink("Smoothie", .juice, 8, date(2026, 10, 1, 9)),
            drink("Champagne", .wine, 90, date(2026, 6, 1, 20)),  // older than 90 days
        ], today: today, boundary: boundary)
        XCTAssertEqual(report.topHabit?.name, "Latte")
        XCTAssertEqual(report.topHabit?.count, 2)
        XCTAssertEqual(report.yearSpent, 108)
        XCTAssertEqual(report.yearDays, 344)
    }

    func testBudgetIsGentle() {
        XCTAssertNil(Money.budget(spent: 50, budget: 0), "no budget set")
        XCTAssertEqual(Money.budget(spent: 79, budget: 100)?.nearLimit, false)
        XCTAssertEqual(Money.budget(spent: 80, budget: 100)?.nearLimit, true)
        XCTAssertEqual(Money.budget(spent: 120, budget: 100)?.fraction ?? 0, 1.2, accuracy: 0.001)
    }
}
