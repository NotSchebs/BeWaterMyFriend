import XCTest
@testable import SipSensei

/// Challenges (18 Dec 2026): 7 or 30 days, misses never end one, no-data days don't count.
@MainActor
final class ChallengesTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
    private let day = date(2026, 12, 18)

    private func drink(_ category: DrinkCategory, at time: Date, caffeine: Double? = nil, price: Double? = nil) -> DrinkEntry {
        var n = Nutrients()
        n.caffeineMg = caffeine
        let entry = DrinkEntry(timestamp: time, name: "x", category: category, volumeML: 100, nutrientsPer100ml: n)
        entry.price = price
        return entry
    }

    private func challenge(_ kind: ChallengeKind, length: Int = 7) -> Challenge {
        Challenge(kind: kind, length: length, startKey: "2026-12-18")
    }

    private func result(_ kind: ChallengeKind, _ entries: [DrinkEntry]) -> HabitResult {
        Challenges.result(challenge(kind), day: day, entries: entries, goals: .constant(2000), rules: HabitRules(), boundary: boundary)
    }

    func testNewKinds() {
        let noon = date(2026, 12, 18, 12)
        XCTAssertEqual(result(.noSoftDrinks, [drink(.water, at: noon)]), .kept)
        XCTAssertEqual(result(.noSoftDrinks, [drink(.energyDrink, at: noon)]), .missed)
        XCTAssertEqual(result(.noSoftDrinks, [drink(.softDrink, at: noon)]), .missed)
        // 100 ml at 199 mg/100 ml is under 200 mg; 200 mg is not.
        XCTAssertEqual(result(.caffeineUnder, [drink(.coffee, at: noon, caffeine: 199)]), .kept)
        XCTAssertEqual(result(.caffeineUnder, [drink(.coffee, at: noon, caffeine: 200)]), .missed)
        XCTAssertEqual(result(.noSpending, [drink(.coffee, at: noon, price: nil)]), .kept, "no price counts as nothing spent")
        XCTAssertEqual(result(.noSpending, [drink(.coffee, at: noon, price: 4.5)]), .missed)
        XCTAssertEqual(result(.noSpending, []), .noData)
    }

    func testHabitKindsUseTheHabitRules() {
        XCTAssertEqual(result(.alcoholFree, [drink(.water, at: date(2026, 12, 18, 9))]), .kept)
        XCTAssertEqual(result(.alcoholFree, []), .noData)
    }

    func testDaysAndDayNumber() {
        let c = challenge(.goalReached, length: 7)
        let days = Challenges.days(c, calendar: zurich)
        XCTAssertEqual(days.first, day)
        XCTAssertEqual(days.last, date(2026, 12, 24))
        XCTAssertEqual(Challenges.dayNumber(c, today: day, calendar: zurich), 1)
        XCTAssertFalse(Challenges.isOver(c, today: date(2026, 12, 24), calendar: zurich))
        XCTAssertTrue(Challenges.isOver(c, today: date(2026, 12, 25), calendar: zurich))
    }

    func testScoreIgnoresNoDataAndStampNeeds80Percent() {
        let c = challenge(.goalReached, length: 30)
        let results = Array(repeating: HabitResult.kept, count: 20) + Array(repeating: .missed, count: 5)
            + Array(repeating: .noData, count: 5)
        let done = Challenges.finish(c, results: results, endedEarly: false)
        XCTAssertEqual(done.kept, 20)
        XCTAssertEqual(done.judged, 25)
        XCTAssertEqual(done.daysRun, 30)
        XCTAssertTrue(done.earnsStamp, "20 of 25 = 80 %")
        XCTAssertFalse(Challenges.finish(c, results: results + [], endedEarly: true).earnsStamp, "ended early")
        let worse = Challenges.finish(c, results: Array(repeating: .kept, count: 19) + Array(repeating: .missed, count: 6), endedEarly: false)
        XCTAssertFalse(worse.earnsStamp)
        XCTAssertFalse(Challenges.finish(challenge(.goalReached, length: 7), results: Array(repeating: .kept, count: 7),
                                         endedEarly: false).earnsStamp, "only 30-day challenges")
        XCTAssertFalse(Challenges.finish(c, results: Array(repeating: .noData, count: 30), endedEarly: false).earnsStamp)
    }

    func testEndedEarlyKeepsDaysRun() {
        let done = Challenges.finish(challenge(.noLateCaffeine, length: 30), results: [.kept, .missed, .kept], endedEarly: true)
        XCTAssertEqual(done.daysRun, 3)
        XCTAssertTrue(done.endedEarly)
    }

    func testStoredTextRoundTripsAndBadTextIsEmpty() {
        var log = ChallengeLog()
        log.active = challenge(.caffeineUnder)
        log.history = [Challenges.finish(challenge(.noSpending), results: [.kept], endedEarly: true)]
        XCTAssertEqual(ChallengeLog(stored: log.stored), log)
        XCTAssertEqual(ChallengeLog(stored: "nonsense"), ChallengeLog())
        XCTAssertEqual(ChallengeLog(stored: ""), ChallengeLog())
    }

    func testKindRawValuesMatchHabits() {
        for habit in Habit.allCases { XCTAssertEqual(ChallengeKind(rawValue: habit.rawValue)?.habit, habit) }
    }
}
