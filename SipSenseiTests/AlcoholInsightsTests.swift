import XCTest
@testable import SipSensei

/// The Alcohol page (18 Dec 2026): streaks over logged days, this week, weeks, cost, when.
@MainActor
final class AlcoholInsightsTests: XCTestCase {
    private let boundary: DayBoundary = {
        var monday = zurich
        monday.firstWeekday = 2
        return DayBoundary(dayEndMinutes: 3 * 60, calendar: monday)
    }()

    private func drink(_ category: DrinkCategory, abv: Double? = nil, ml: Double = 330, price: Double? = nil, at time: Date) -> DrinkEntry {
        let entry = DrinkEntry(timestamp: time, name: "x", category: category, volumeML: ml, alcoholPercent: abv)
        entry.price = price
        return entry
    }

    func testStreaksSkipDaysWithoutData() {
        let totals = AlcoholInsights.dayTotals(entries: [
            drink(.beer, abv: 5, at: date(2026, 12, 10, 20)),
            drink(.water, at: date(2026, 12, 11, 9)),
            drink(.water, at: date(2026, 12, 12, 9)),
            // 13 Dec: nothing logged, so it doesn't break the run or add to it
            drink(.water, at: date(2026, 12, 14, 9)),
        ], boundary: boundary)
        XCTAssertEqual(AlcoholInsights.streaks(totals).current, 3)
        XCTAssertEqual(AlcoholInsights.streaks(totals).longest, 3)
        XCTAssertEqual(AlcoholInsights.streaks([:]).current, 0)
    }

    func testThisWeekUsesTheLogicalDay() {
        // 330 ml at 5 % = 13.0 g = 1.3 standard drinks. Mon 14 Dec 01:00 still belongs to Sunday 13 Dec (day ends 03:00).
        let totals = AlcoholInsights.dayTotals(entries: [
            drink(.beer, abv: 5, at: date(2026, 12, 14, 1)),
            drink(.beer, abv: 5, at: date(2026, 12, 15, 20)),
        ], boundary: boundary)
        XCTAssertEqual(AlcoholInsights.thisWeek(totals, today: date(2026, 12, 18), calendar: boundary.calendar),
                       DrinkMath.standardDrinks(alcoholGrams: DrinkMath.alcoholGrams(volumeML: 330, alcoholPercent: 5)), accuracy: 0.001)
    }

    func testFreeDaysPerWeek() {
        let totals = AlcoholInsights.dayTotals(entries: [
            drink(.beer, abv: 5, at: date(2026, 12, 15, 20)),
            drink(.water, at: date(2026, 12, 16, 9)),
            drink(.water, at: date(2026, 12, 17, 9)),
        ], boundary: boundary)
        let weeks = AlcoholInsights.freeDaysPerWeek(totals, today: date(2026, 12, 18), calendar: boundary.calendar, weeks: 2)
        XCTAssertEqual(weeks.map(\.logged), [0, 3])
        XCTAssertEqual(weeks.last?.free, 2)
        XCTAssertEqual(weeks.last?.weekStart, date(2026, 12, 14))
    }

    func testCostCountsOnlyPricedAlcohol() {
        let months = AlcoholInsights.costPerMonth(entries: [
            drink(.beer, abv: 5, price: 6, at: date(2026, 12, 5, 20)),
            drink(.beer, abv: 5, price: nil, at: date(2026, 12, 6, 20)),
            drink(.coffee, price: 4, at: date(2026, 12, 6, 9)),
            drink(.wine, abv: 12, ml: 150, price: 9, at: date(2026, 11, 6, 20)),
        ], today: date(2026, 12, 18), boundary: boundary)
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.last?.total, 6)
        XCTAssertEqual(months[10].total, 9)
    }

    func testWhenYouDrink() {
        let when = AlcoholInsights.whenYouDrink(entries: [
            drink(.beer, abv: 5, at: date(2026, 12, 19, 1)),   // Sat 01:00 → Friday night
            drink(.beer, abv: 5, at: date(2026, 12, 18, 19)),  // Fri evening
            drink(.water, at: date(2026, 12, 18, 9)),
        ], boundary: boundary)
        XCTAssertEqual(when.weekdays.keys.sorted(), [6], "both on Friday (6)")
        XCTAssertEqual(Set(when.parts.keys), [.night, .evening])
        XCTAssertEqual(AlcoholInsights.PartOfDay.of(hour: 4), .night)
        XCTAssertEqual(AlcoholInsights.PartOfDay.of(hour: 12), .afternoon)
    }
}
