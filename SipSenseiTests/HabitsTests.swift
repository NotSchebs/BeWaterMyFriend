import XCTest
@testable import SipSensei

/// The Habits card (11 Nov 2026): a fixed set, each on/off with an editable time.
@MainActor
final class HabitsTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
    private let rules = HabitRules()
    private let day = date(2026, 11, 10)

    private func drink(_ category: DrinkCategory, ml: Double = 250, at time: Date, caffeine: Double? = nil, abv: Double? = nil) -> DrinkEntry {
        var n = Nutrients()
        n.caffeineMg = caffeine
        return DrinkEntry(timestamp: time, name: "x", category: category, volumeML: ml, alcoholPercent: abv, nutrientsPer100ml: n)
    }

    private func result(_ habit: Habit, _ entries: [DrinkEntry], goal: Double = 2000,
                        rules: HabitRules? = nil, boundary: DayBoundary? = nil, on day: Date? = nil) -> HabitResult {
        Habits.result(habit, day: day ?? self.day, entries: entries, goalML: goal,
                      rules: rules ?? self.rules, boundary: boundary ?? self.boundary)
    }

    func testNoDrinksIsNoDataNeverMissed() {
        for habit in Habit.allCases {
            XCTAssertEqual(result(habit, []), .noData, "\(habit)")
        }
    }

    func testWaterBeforeTen() {
        XCTAssertEqual(result(.waterEarly, [drink(.water, at: date(2026, 11, 10, 9, 59))]), .kept)
        XCTAssertEqual(result(.waterEarly, [drink(.water, at: date(2026, 11, 10, 10, 0))]), .missed, "10:00 is not before 10:00")
        XCTAssertEqual(result(.waterEarly, [drink(.water, ml: 200, at: date(2026, 11, 10, 8))]), .missed, "needs 250 ml")
        XCTAssertEqual(result(.waterEarly, [drink(.water, ml: 150, at: date(2026, 11, 10, 7)),
                                            drink(.tea, ml: 150, at: date(2026, 11, 10, 9))]), .kept, "goal fluid adds up")
        XCTAssertEqual(result(.waterEarly, [drink(.beer, ml: 500, at: date(2026, 11, 10, 9), abv: 5)]), .missed,
                       "beer doesn't count toward the goal")
        var early = rules
        early.waterBeforeMinutes = 8 * 60
        XCTAssertEqual(result(.waterEarly, [drink(.water, at: date(2026, 11, 10, 9))], rules: early), .missed)
    }

    func testNoCaffeineAfterThree() {
        XCTAssertEqual(result(.noLateCaffeine, [drink(.coffee, at: date(2026, 11, 10, 14, 59), caffeine: 40)]), .kept)
        XCTAssertEqual(result(.noLateCaffeine, [drink(.coffee, at: date(2026, 11, 10, 15), caffeine: 40)]), .missed)
        XCTAssertEqual(result(.noLateCaffeine, [drink(.coffee, at: date(2026, 11, 10, 20), caffeine: 0),
                                                drink(.water, at: date(2026, 11, 10, 21))]), .kept, "decaf is fine")
    }

    func testLateNightCaffeineCountsForTheDayBeforeWhenTheDayEndsLater() {
        let late = DayBoundary(dayEndMinutes: 180, calendar: zurich)  // day ends at 03:00
        let espresso = drink(.coffee, at: date(2026, 11, 11, 1, 30), caffeine: 200)
        XCTAssertEqual(result(.noLateCaffeine, [espresso], boundary: late), .missed, "01:30 still belongs to 10 Nov")
        XCTAssertEqual(result(.noLateCaffeine, [espresso], boundary: boundary, on: date(2026, 11, 11)), .kept,
                       "with midnight as day end it's 11 Nov, before 15:00")
    }

    func testGoalReachedUsesThatDaysGoal() {
        let litres = [drink(.water, ml: 1000, at: date(2026, 11, 10, 9)), drink(.water, ml: 1200, at: date(2026, 11, 10, 15))]
        XCTAssertEqual(result(.goalReached, litres, goal: 2200), .kept)
        XCTAssertEqual(result(.goalReached, litres, goal: 2500), .missed)
    }

    func testAlcoholFree() {
        XCTAssertEqual(result(.alcoholFree, [drink(.water, at: date(2026, 11, 10, 9))]), .kept)
        XCTAssertEqual(result(.alcoholFree, [drink(.beer, ml: 330, at: date(2026, 11, 10, 20), abv: 5)]), .missed)
        XCTAssertEqual(result(.alcoholFree, [drink(.beer, ml: 330, at: date(2026, 11, 10, 20), abv: 0)]), .kept, "alcohol-free beer")
    }

    func testSteadyDrinking() {
        let steady = [8, 11, 13.5, 16, 19].map { drink(.water, at: date(2026, 11, 10, Int($0), Int(($0 - Double(Int($0))) * 60))) }
        XCTAssertEqual(result(.steady, steady), .kept)
        let gap = [drink(.water, at: date(2026, 11, 10, 8)), drink(.water, at: date(2026, 11, 10, 11, 1))]
        XCTAssertEqual(result(.steady, gap), .missed, "3 h 1 min is too long")
        XCTAssertEqual(result(.steady, [drink(.water, at: date(2026, 11, 10, 8))]), .missed, "one drink isn't steady")
        var loose = rules
        loose.maxGapHours = 4
        XCTAssertEqual(result(.steady, gap, rules: loose), .kept)
    }

    func testSteadyAcrossTheDaylightSavingChangeUsesRealTime() {
        // 25 Oct 2026, Zurich: 03:00 summer time becomes 02:00. 01:30 → 03:30 is 3 real hours.
        let day = date(2026, 10, 25)
        let drinks = [drink(.water, at: date(2026, 10, 25, 1, 30)), drink(.water, at: date(2026, 10, 25, 3, 30))]
        XCTAssertEqual(result(.steady, drinks, on: day), .kept)
    }

    func testScoreLeavesOutDaysWithoutData() {
        XCTAssertEqual(try XCTUnwrap(Habits.score([.kept, .missed, .noData, .kept])), 2.0 / 3, accuracy: 0.0001)
        XCTAssertNil(Habits.score([.noData, .noData]), "no score without data")
        XCTAssertNil(Habits.score([]))
    }

    func testStoredChoiceRoundTrips() {
        var rules = HabitRules()
        XCTAssertEqual(rules.enabled, [.waterEarly, .noLateCaffeine, .goalReached], "three on by default")
        rules.enabled = [.alcoholFree, .steady]
        rules.caffeineCutoffMinutes = 14 * 60
        XCTAssertEqual(HabitRules(stored: rules.stored), rules)
        XCTAssertEqual(HabitRules(stored: ""), HabitRules(), "empty = the defaults")
        XCTAssertEqual(HabitRules(stored: "garbage"), HabitRules(), "unreadable = the defaults")
    }
}
