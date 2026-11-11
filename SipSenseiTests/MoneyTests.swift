import XCTest
@testable import SipSensei

/// Stats periods (Week, Month as last 30 days or calendar month) and the money tracker (11 Nov 2026).
@MainActor
final class MoneyTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)

    private func drink(_ name: String, _ category: DrinkCategory, price: Double?, at time: Date) -> DrinkEntry {
        let entry = DrinkEntry(timestamp: time, name: name, category: category, volumeML: 330)
        entry.price = price
        return entry
    }

    // MARK: Periods

    func testWeekIsTheLastSevenDaysAndTheSevenBefore() {
        let today = date(2026, 11, 11)
        let now = StatsPeriods.days(.days(7), today: today, calendar: zurich)
        XCTAssertEqual(now.first, date(2026, 11, 5))
        XCTAssertEqual(now.last, today)
        XCTAssertEqual(now.count, 7)
        let before = StatsPeriods.previousDays(.days(7), today: today, calendar: zurich)
        XCTAssertEqual(before.first, date(2026, 10, 29))
        XCTAssertEqual(before.last, date(2026, 11, 4))
    }

    func testCalendarMonthComparesTheSameDaysOfLastMonth() {
        let today = date(2026, 11, 11)
        let now = StatsPeriods.days(.calendarMonth, today: today, calendar: zurich)
        XCTAssertEqual(now.first, date(2026, 11, 1))
        XCTAssertEqual(now.count, 11)
        let before = StatsPeriods.previousDays(.calendarMonth, today: today, calendar: zurich)
        XCTAssertEqual(before.first, date(2026, 10, 1))
        XCTAssertEqual(before.last, date(2026, 10, 11), "a half-finished month is compared fairly")
    }

    func testCalendarMonthOnTheLastDayOfALongMonth() {
        let before = StatsPeriods.previousDays(.calendarMonth, today: date(2027, 3, 31), calendar: zurich)
        XCTAssertEqual(before.first, date(2027, 2, 1))
        XCTAssertEqual(before.last, date(2027, 2, 28), "February has no 31st: the whole month")
    }

    func testPeriodsAcrossTheDaylightSavingChange() {
        // Zurich clocks go back on 25 Oct 2026: that day has 25 hours.
        let days = StatsPeriods.days(.days(7), today: date(2026, 10, 28), calendar: zurich)
        XCTAssertEqual(days, (22...28).map { date(2026, 10, $0) })
        let late = drink("Cola", .softDrink, price: 3, at: date(2026, 10, 25, 23, 30))
        XCTAssertEqual(Money.spend(entries: [late], days: days, boundary: boundary).total, 3)
    }

    func testTrendIsOldestFirstAndEndsWithTheCurrentPeriod() {
        let today = date(2026, 11, 11)
        let weeks = StatsPeriods.trend(.days(7), count: 3, today: today, calendar: zurich)
        XCTAssertEqual(weeks.count, 3)
        XCTAssertEqual(weeks.last, StatsPeriods.days(.days(7), today: today, calendar: zurich))
        XCTAssertEqual(weeks[0].first, date(2026, 10, 22))
        let months = StatsPeriods.trend(.calendarMonth, count: 2, today: today, calendar: zurich)
        XCTAssertEqual(months[0].first, date(2026, 10, 1))
        XCTAssertEqual(months[0].last, date(2026, 10, 31), "past months are whole")
        XCTAssertEqual(months[1].last, today)
    }

    // MARK: Money

    func testSpendCountsPricedDrinksButNotWater() {
        let days = StatsPeriods.days(.days(7), today: date(2026, 11, 11), calendar: zurich)
        let entries = [
            drink("Coffee to go", .coffee, price: 4.2, at: date(2026, 11, 10, 8)),
            drink("Coffee to go", .coffee, price: 4.8, at: date(2026, 11, 11, 8)),
            drink("Cola", .softDrink, price: 3.5, at: date(2026, 11, 9, 13)),
            drink("Office coffee", .coffee, price: 0, at: date(2026, 11, 9, 10)),
            drink("Mineral water", .water, price: 1.5, at: date(2026, 11, 9, 12)),
            drink("Scanned tea", .tea, price: nil, at: date(2026, 11, 9, 16)),
            drink("Tap water", .water, price: nil, at: date(2026, 11, 9, 17)),
            drink("Old cola", .softDrink, price: 3.5, at: date(2026, 11, 1, 12)),  // before the week
        ]
        let spend = Money.spend(entries: entries, days: days, boundary: boundary)
        XCTAssertEqual(spend.total, 12.5, accuracy: 0.001, "water is left out, even with a price")
        XCTAssertEqual(spend.unpriced, 1, "only the tea: water never needs a price")
        XCTAssertTrue(spend.hasData, "a free coffee still counts as a priced drink")
        XCTAssertEqual(spend.byDrink.map(\.name), ["Coffee to go", "Cola", "Office coffee"], "most spent first")
        XCTAssertEqual(spend.byDrink[0].count, 2)
        XCTAssertEqual(spend.byDrink[0].averagePrice, 4.5, accuracy: 0.001)
    }

    func testNoPricedDrinksMeansNoData() {
        let days = StatsPeriods.days(.days(7), today: date(2026, 11, 11), calendar: zurich)
        XCTAssertFalse(Money.spend(entries: [], days: days, boundary: boundary).hasData)
        let unpriced = [drink("Tea", .tea, price: nil, at: date(2026, 11, 10, 9))]
        let spend = Money.spend(entries: unpriced, days: days, boundary: boundary)
        XCTAssertFalse(spend.hasData)
        XCTAssertEqual(spend.unpriced, 1)
    }

    func testLateNightDrinkBelongsToTheDayBefore() {
        let lateBoundary = DayBoundary(dayEndMinutes: 180, calendar: zurich)  // day ends at 03:00
        let days = [date(2026, 11, 11)]
        let beer = drink("Beer", .beer, price: 6, at: date(2026, 11, 12, 1, 30))
        XCTAssertEqual(Money.spend(entries: [beer], days: days, boundary: lateBoundary).total, 6)
    }

    func testSavings() {
        XCTAssertEqual(Money.saved(spent: 24, before: 30), 6)
        XCTAssertEqual(Money.saved(spent: 30, before: 24), -6, "negative = spent more")
        XCTAssertEqual(try XCTUnwrap(Money.savedVsUsual(spent: 24, usualPerWeek: 40, days: 7)), 16, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(Money.savedVsUsual(spent: 100, usualPerWeek: 35, days: 30)), 50, accuracy: 0.001)
        XCTAssertNil(Money.savedVsUsual(spent: 24, usualPerWeek: nil, days: 7), "no usual spend set")
        XCTAssertNil(Money.savedVsUsual(spent: 24, usualPerWeek: 0, days: 7))
        XCTAssertEqual(Money.skipOneAWeekPerMonth(averagePrice: 3), 13, "3 × 52 ÷ 12")
    }

    // MARK: Price through the editor

    func testEditorKeepsThePrice() {
        let cola = DrinkPreset(name: "Cola", category: .softDrink, volumeML: 500)
        cola.price = 3.5
        let entry = DrinkDraft(preset: cola).makeEntry()
        XCTAssertEqual(entry.price, 3.5, "picked from the list: the preset's price")

        var edit = DrinkDraft(entry: entry)
        edit.volumeML = 330
        edit.apply(to: entry)
        XCTAssertEqual(entry.price, 3.5, "a smaller amount keeps the price paid")

        var draft = DrinkDraft()
        draft.name = "Iced tea"
        draft.price = 2.9
        XCTAssertEqual(draft.makePreset(sortOrder: 0).price, 2.9)
        let preset = DrinkPreset(name: "Iced tea", category: .tea, volumeML: 500)
        draft.apply(to: preset)
        XCTAssertEqual(preset.price, 2.9)
    }
}
