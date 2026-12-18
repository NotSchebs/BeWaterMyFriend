import XCTest
@testable import SipSensei

/// The Caffeine page (18 Dec 2026): latest coffee, poor nights, last-coffee trend.
@MainActor
final class CaffeineInsightsTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)

    private func coffee(_ mg: Double, at time: Date) -> DrinkEntry {
        var n = Nutrients()
        n.caffeineMg = mg  // per 100 ml, and the drink is 100 ml
        return DrinkEntry(timestamp: time, name: "Coffee", category: .coffee, volumeML: 100, nutrientsPer100ml: n)
    }

    func testLatestCoffeeAgreesWithTheCaffeineModel() throws {
        let bedtime = date(2026, 12, 18, 23)
        for speed in CaffeineSpeed.allCases {
            let latest = try XCTUnwrap(CaffeineInsights.latestCoffee(alreadyAtBedtime: 0, bedtime: bedtime, speed: speed))
            let left = StatsExtras.caffeineLeft(entries: [coffee(100, at: latest)], at: bedtime, speed: speed)
            XCTAssertEqual(left, 50, accuracy: 0.01, "\(speed)")
        }
        // Average (5 h): 45 min + one half-life before bed = 17:15.
        XCTAssertEqual(CaffeineInsights.latestCoffee(alreadyAtBedtime: 0, bedtime: bedtime, speed: .average),
                       date(2026, 12, 18, 17, 15))
    }

    func testLatestCoffeeIsEarlierWithCaffeineAlreadyIn() throws {
        let bedtime = date(2026, 12, 18, 23)
        let none = try XCTUnwrap(CaffeineInsights.latestCoffee(alreadyAtBedtime: 0, bedtime: bedtime, speed: .average))
        let some = try XCTUnwrap(CaffeineInsights.latestCoffee(alreadyAtBedtime: 25, bedtime: bedtime, speed: .average))
        XCTAssertLessThan(some, none)
        XCTAssertNil(CaffeineInsights.latestCoffee(alreadyAtBedtime: 50, bedtime: bedtime, speed: .average), "already at the limit")
    }

    private func night(endingOn day: Int, hours: Double) -> Sleep.Night {
        let end = date(2026, 12, day, 7)
        return Sleep.Night(start: end.addingTimeInterval(-hours * 3600), end: end, asleepHours: hours)
    }

    func testBeforeNightsNeedsTenNightsWithDrinks() throws {
        var entries: [DrinkEntry] = []
        var nights: [Sleep.Night] = []
        for day in 1...10 {
            entries.append(coffee(day <= 3 ? 300 : 100, at: date(2026, 12, day, 10)))
            nights.append(night(endingOn: day + 1, hours: day <= 3 ? 5.5 : 7.5))
        }
        let split = try XCTUnwrap(CaffeineInsights.beforeNights(nights, entries: entries, boundary: boundary))
        XCTAssertEqual(split.poorNights, 3)
        XCTAssertEqual(split.goodNights, 7)
        XCTAssertEqual(split.poorMg, 300, accuracy: 0.01)
        XCTAssertEqual(split.goodMg, 100, accuracy: 0.01)
        XCTAssertNil(CaffeineInsights.beforeNights(Array(nights.dropLast()), entries: entries, boundary: boundary), "9 nights")
        XCTAssertNil(CaffeineInsights.beforeNights(nights.map { Sleep.Night(start: $0.start, end: $0.end, asleepHours: 8) },
                                                   entries: entries, boundary: boundary), "no poor nights to compare")
    }

    func testLastCoffeeTrendAveragesEachWeek() {
        // Fri 18 Dec 2026, weeks starting on Monday (the user's setting).
        var monday = zurich
        monday.firstWeekday = 2
        let today = date(2026, 12, 18)
        let trend = CaffeineInsights.lastCoffeeTrend(entries: [
            coffee(80, at: date(2026, 12, 14, 9)), coffee(80, at: date(2026, 12, 14, 15)),  // last at 15:00
            coffee(80, at: date(2026, 12, 15, 13)),                                           // 13:00
            DrinkEntry(timestamp: date(2026, 12, 16, 20), name: "Water", category: .water, volumeML: 250),
        ], today: today, boundary: DayBoundary(dayEndMinutes: 0, calendar: monday), weeks: 3)
        XCTAssertEqual(trend.count, 3)
        XCTAssertEqual(trend.last?.weekStart, date(2026, 12, 14))
        XCTAssertEqual(trend.last?.minutes ?? 0, 14 * 60, accuracy: 0.01, "(15:00 + 13:00) / 2")
        XCTAssertNil(trend.first?.minutes)
    }
}
