import XCTest
@testable import SipSensei

/// The drop on every Stats card (6 Nov 2026): one drop, on the active card, in a pose that fits.
@MainActor
final class StatsDropTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
    private let today = date(2026, 10, 26)

    private func water(_ ml: Double, on day: Int) -> DrinkEntry {
        DrinkEntry(timestamp: date(2026, 10, day, 12), name: "Water", category: .water, volumeML: ml)
    }

    // MARK: Which card has the drop

    func testTappedCardWinsWhileInView() {
        XCTAssertEqual(StatsCompanion.activeCard(current: .daily, inView: [.daily, .weekday], tapped: .weekday), .weekday)
    }

    func testTheDropStaysOnItsCardWhileThatCardIsInView() {
        // No jumping back and forth while scrolling: only when his card leaves does he move.
        XCTAssertEqual(StatsCompanion.activeCard(current: .weekday, inView: [.daily, .weekday], tapped: nil), .weekday)
        XCTAssertEqual(StatsCompanion.activeCard(current: .weekday, inView: [.drinkTypes, .caffeine], tapped: nil), .drinkTypes)
        XCTAssertEqual(StatsCompanion.activeCard(current: nil, inView: [.habits, .money], tapped: nil), .habits)
        XCTAssertNil(StatsCompanion.activeCard(current: .daily, inView: [], tapped: nil))
    }

    func testATappedCardScrolledAwayLetsGo() {
        XCTAssertEqual(StatsCompanion.activeCard(current: .money, inView: [.sleep], tapped: .money), .sleep)
    }

    // MARK: Poses

    func testEveryCardHasAPose() {
        XCTAssertEqual(StatsCompanion.pose(for: .caffeine, hasContent: true), .jittery)
        XCTAssertEqual(StatsCompanion.pose(for: .alcohol, hasContent: true), .concerned)
        XCTAssertEqual(StatsCompanion.pose(for: .drinkTypes, hasContent: true), .peekWithCup)
        XCTAssertEqual(StatsCompanion.pose(for: .habits, hasContent: true), .proud)
        XCTAssertEqual(StatsCompanion.pose(for: .caffeineLeft, hasContent: true), .jittery)
        XCTAssertEqual(StatsCompanion.pose(for: .workouts, hasContent: true), .flexing)
        for card in StatsCard.allCases {
            XCTAssertEqual(StatsCompanion.pose(for: card, hasContent: false), .asleep, "\(card) without data")
        }
    }

    func testOnlyChartsLetHimStandOnABar() {
        let charts = StatsCard.allCases.filter { $0.dropChart != nil }
        XCTAssertEqual(Set(charts), [.daily, .weekday, .caffeine, .alcohol])
    }

    // MARK: Where he stands without a tap

    private func spot(_ chart: StatsCompanion.Chart, _ entries: [DrinkEntry], pin: StatsCompanion.Pin? = nil) -> StatsCompanion.Spot? {
        let report = StatsCalculator.report(entries: entries, days: 7, goals: .constant(2000), today: today, boundary: boundary)
        let weeks = StatsCalculator.weeks(entries: entries, weeks: 8, goals: .constant(2000), today: today, boundary: boundary)
        return StatsCompanion.cardSpot(chart: chart, pin: pin, report: report,
                                       weekdays: StatsCalculator.weekdays(report.points, calendar: zurich), weeks: weeks,
                                       entries: entries, calendar: zurich, today: today, taps: 0)
    }

    func testByWeekdayStandsOnTheBestDay() throws {
        let entries = (20...25).map { water($0 == 22 ? 3000 : 1500, on: $0) }  // 22 Oct 2026 is a Thursday
        let s = try XCTUnwrap(spot(.weekday, entries))
        XCTAssertEqual(s.weekday, 5)
    }

    func testCaffeineCardIsJitteryAndAlcoholCardNeverLooksFun() throws {
        var coffee = Nutrients(); coffee.caffeineMg = 200
        let entries = [water(1500, on: 24),
                       DrinkEntry(timestamp: date(2026, 10, 25, 9), name: "Espresso", category: .coffee, volumeML: 40, nutrientsPer100ml: coffee),
                       DrinkEntry(timestamp: date(2026, 10, 25, 20), name: "Beer", category: .beer, volumeML: 500, alcoholPercent: 5)]
        let caffeine = try XCTUnwrap(spot(.caffeine, entries))
        XCTAssertEqual(caffeine.day, date(2026, 10, 25), "the day with the most caffeine")
        XCTAssertEqual(caffeine.mood, .hyper)
        let alcohol = try XCTUnwrap(spot(.alcohol, entries))
        XCTAssertEqual(alcohol.day, date(2026, 10, 25))
        XCTAssertEqual(alcohol.mood, .calm, "never tipsy or drunk on the Alcohol card")
    }

    func testWeeklyStandsOnTheLatestWeekAndATapPicksAnother() throws {
        let entries = (12...25).map { water(1800, on: $0) }
        let latest = try XCTUnwrap(spot(.weekly, entries))
        let weeks = StatsCalculator.weeks(entries: entries, weeks: 8, goals: .constant(2000), today: today, boundary: boundary)
        XCTAssertEqual(latest.day, weeks.last(where: { $0.averageML != nil })?.weekStart)
        let earlier = try XCTUnwrap(weeks.first(where: { $0.averageML != nil })?.weekStart)
        let tapped = try XCTUnwrap(spot(.weekly, entries, pin: .init(chart: .weekly, day: earlier)))
        XCTAssertEqual(tapped.day, earlier)
        XCTAssertFalse(tapped.text.isEmpty)
    }

    func testDailyWithoutTapStandsOnALoggedDay() throws {
        // The insight's day if the insight is about this chart, otherwise the latest logged day.
        let entries = (20...24).map { water(1500, on: $0) }
        let day = try XCTUnwrap(spot(.daily, entries)?.day)
        XCTAssertTrue((20...24).map { date(2026, 10, $0) }.contains(day))
    }
}
