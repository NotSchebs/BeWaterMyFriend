import XCTest
@testable import SipSensei

/// The numbers behind the new Stats cards (6 Nov 2026).
@MainActor
final class StatsExtrasTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)
    private let today = date(2026, 10, 26)

    private func drink(_ category: DrinkCategory, _ ml: Double, _ day: Int, _ hour: Int, _ minute: Int = 0,
                       caffeine: Double? = nil, alcohol: Double? = nil, sugarPer100: Double? = nil) -> DrinkEntry {
        var nutrients = Nutrients()
        nutrients.caffeineMg = caffeine.map { $0 / ml * 100 }
        nutrients.sugarG = sugarPer100
        return DrinkEntry(timestamp: date(2026, 10, day, hour, minute), name: category.displayName, category: category,
                          volumeML: ml, alcoholPercent: alcohol, nutrientsPer100ml: nutrients)
    }

    private func report(_ entries: [DrinkEntry], days: Int = 7, goal: Double = 2000) -> StatsReport {
        StatsCalculator.report(entries: entries, days: days, goals: .constant(goal), today: today, boundary: boundary)
    }

    // MARK: Free cards

    func testFirstAndLastDrinkAverageOverLoggedDays() throws {
        let entries = [drink(.water, 250, 24, 7), drink(.water, 250, 24, 21),
                       drink(.water, 250, 25, 9), drink(.water, 250, 25, 23)]
        let times = try XCTUnwrap(StatsExtras.firstAndLast(entries: entries, boundary: boundary))
        XCTAssertEqual(times.first, 8 * 60, accuracy: 0.1)
        XCTAssertEqual(times.last, 22 * 60, accuracy: 0.1)
        XCTAssertNil(StatsExtras.firstAndLast(entries: [], boundary: boundary))
    }

    func testFirstAndLastFollowTheDayEndAfterMidnight() throws {
        // The day ends at 03:00: a drink at 01:00 belongs to the evening before.
        let late = DayBoundary(dayEndMinutes: 180, calendar: zurich)
        let entries = [drink(.water, 250, 24, 9), drink(.water, 250, 25, 1)]
        let times = try XCTUnwrap(StatsExtras.firstAndLast(entries: entries, boundary: late))
        XCTAssertEqual(times.first, 9 * 60, accuracy: 0.1)
        XCTAssertEqual(times.last, 25 * 60, accuracy: 0.1, "01:00 counts as 25:00 of the day before")
    }

    func testLastCaffeineIsTheAverageTimeOfEachDaysLastCoffee() throws {
        let entries = [drink(.coffee, 30, 24, 8, caffeine: 60), drink(.coffee, 30, 24, 15, caffeine: 60),
                       drink(.coffee, 30, 25, 17, caffeine: 60), drink(.water, 500, 25, 20)]
        let time = try XCTUnwrap(StatsExtras.lastCaffeine(entries: entries, boundary: boundary))
        XCTAssertEqual(time, 16 * 60, accuracy: 0.1)
        XCTAssertNil(StatsExtras.lastCaffeine(entries: [drink(.water, 500, 25, 9)], boundary: boundary))
    }

    func testWaterShareCountsPlainAndSparklingWater() throws {
        let entries = [drink(.water, 600, 24, 9), drink(.sparklingWater, 200, 24, 10), drink(.juice, 200, 24, 11)]
        let share = try XCTUnwrap(StatsExtras.waterShare(entries: entries))
        XCTAssertEqual(share, 0.8, accuracy: 0.001)
        XCTAssertNil(StatsExtras.waterShare(entries: []))
    }

    func testPaceAtThreeComparesWithAnEvenPace() {
        // Even pace from 07:00 to 22:00: by 15:00, 8/15 of the goal (about 1067 ml of 2000).
        let entries = [drink(.water, 1200, 23, 10), drink(.water, 1000, 23, 18),   // ahead
                       drink(.water, 500, 24, 10), drink(.water, 1500, 24, 18),    // behind
                       drink(.water, 1500, 25, 16)]                                 // behind (nothing by 15:00)
        let r = report(entries)
        let check = StatsExtras.paceAt(hour: 15, entries: entries, points: r.points, boundary: boundary,
                                       now: date(2026, 10, 26, 12))
        XCTAssertEqual(check.ahead, 1)
        XCTAssertEqual(check.behind, 2, "today isn't judged before 15:00")
    }

    func testWeekendSplitAveragesLoggedDaysOnly() {
        // 24/25 Oct 2026 are Saturday and Sunday.
        let entries = [drink(.water, 2000, 22, 9), drink(.water, 1000, 23, 9), drink(.water, 900, 24, 9), drink(.water, 1100, 25, 9)]
        let split = StatsExtras.weekendSplit(points: report(entries).points, calendar: zurich)
        XCTAssertEqual(split.weekday, 1500)
        XCTAssertEqual(split.weekend, 1000)
    }

    func testDrinkCountAndTypicalGlass() throws {
        let entries = [drink(.water, 250, 24, 9), drink(.water, 250, 24, 12), drink(.water, 500, 24, 15),
                       drink(.coffee, 30, 25, 8)]
        let count = try XCTUnwrap(StatsExtras.drinkCount(entries: entries, loggedDays: 2))
        XCTAssertEqual(count.perDay, 2)
        XCTAssertEqual(count.typicalML, 250, "the median, so one espresso doesn't drag it down")
        XCTAssertNil(StatsExtras.drinkCount(entries: [], loggedDays: 0))
    }

    // MARK: Premium cards

    func testAlcoholFreeRunSkipsDaysWithoutEntries() {
        // 20 beer, 21 water, 22 nothing logged, 23–25 water, 26 (today) water.
        var entries = [drink(.beer, 500, 20, 20, alcohol: 5)]
        entries += [21, 23, 24, 25, 26].map { drink(.water, 1000, $0, 9) }
        let run = StatsExtras.alcoholFree(points: report(entries).points)
        XCTAssertEqual(run.current, 5, "a day without entries is no data: it neither counts nor breaks the run")
        XCTAssertEqual(run.best, 5)
    }

    /// 11 Nov 2026: caffeine builds up over 45 min, then halves every 3, 5 or 7 hours (setting).
    func testCaffeineBuildsUpThenHalves() {
        let entries = [drink(.coffee, 30, 25, 8, caffeine: 100)]
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 7)), 0, "nothing before the drink")
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 8)), 0, accuracy: 0.01, "just drunk")
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 8, 15)), 33.33, accuracy: 0.01)
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 8, 45)), 100, accuracy: 0.01, "fully taken up")
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 13, 45)), 50, accuracy: 0.01)
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 11, 45), speed: .fast), 50, accuracy: 0.01)
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 15, 45), speed: .slow), 50, accuracy: 0.01)
        let curve = StatsExtras.caffeineCurve(entries: entries, from: date(2026, 10, 25, 6), to: date(2026, 10, 25, 18))
        XCTAssertEqual(curve.count, 49, "every 15 minutes, both ends included")
        XCTAssertEqual(curve.map(\.mg).max() ?? 0, 100, accuracy: 0.01)
    }

    /// 18 Nov 2026: the halving never reaches zero, so under 5 mg in total counts as none.
    func testCaffeineUnderFiveMilligramsCountsAsNone() {
        let coffee = [drink(.coffee, 30, 25, 8, caffeine: 100)]
        // Taken up at 08:45, then 4 half-lives (20 h) leave 6.25 mg; 22 h leave about 4.7 mg.
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: coffee, at: date(2026, 10, 26, 4, 45)), 6.25, accuracy: 0.01)
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: coffee, at: date(2026, 10, 26, 6, 45)), 0, "below the cutoff")
        let curve = StatsExtras.caffeineCurve(entries: coffee, from: date(2026, 10, 25, 6), to: date(2026, 10, 26, 8))
        XCTAssertEqual(curve.last?.mg, 0, "the curve reaches zero")
        // The cutoff is on the total: two small leftovers of about 3 mg still add up to 6 mg.
        let two = [drink(.coffee, 30, 25, 8, caffeine: 50), drink(.coffee, 30, 25, 8, caffeine: 50)]
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: two, at: date(2026, 10, 26, 4, 45)), 6.25, accuracy: 0.01)
        // Only the fading tail is cut: a small drink still being taken up shows what it has so far.
        let cola = [drink(.softDrink, 330, 25, 8, caffeine: 10)]
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: cola, at: date(2026, 10, 25, 8, 15)), 3.33, accuracy: 0.01)
    }

    /// The night clocks go back (25 Oct 2026, Zurich) has an extra hour: real time counts.
    func testCaffeineUsesRealTimeAcrossTheClockChange() {
        let entries = [drink(.coffee, 30, 25, 0, caffeine: 100)]  // 00:00 summer time
        // 05:45 winter time is 6 h 45 min later: 45 min to take up, then 6 h of halving.
        XCTAssertEqual(StatsExtras.caffeineLeft(entries: entries, at: date(2026, 10, 25, 5, 45)), 100 * pow(0.5, 6.0 / 5), accuracy: 0.01)
    }

    func testCaffeineSpeedIsStoredByName() {
        XCTAssertEqual(CaffeineSpeed.allCases.map(\.halfLifeHours), [3, 5, 7])
        XCTAssertEqual(CaffeineSpeed(rawValue: "average"), .average)
        XCTAssertEqual(CaffeineSpeed.stored(nil), .average, "the default")
        XCTAssertEqual(CaffeineSpeed.stored("nonsense"), .average)
    }

    func testChangePercent() {
        XCTAssertEqual(try XCTUnwrap(StatsExtras.changePercent(now: 82, before: 100)), -18, accuracy: 0.001)
        XCTAssertNil(StatsExtras.changePercent(now: 50, before: 0), "nothing to compare with")
        XCTAssertNil(StatsExtras.changePercent(now: 50, before: nil))
    }

    func testNutrientAveragesUseOnlyDaysWithData() throws {
        // Juice with 10 g sugar per 100 ml: 300 ml → 30 g on the 24th, 100 ml → 10 g on the 25th.
        let now = [drink(.juice, 300, 24, 9, sugarPer100: 10), drink(.juice, 100, 25, 9, sugarPer100: 10),
                   drink(.water, 500, 23, 9)]
        let before = [drink(.juice, 100, 18, 9, sugarPer100: 10)]
        let days = Summaries.daily(entries: now, boundary: boundary)
        let previous = Summaries.daily(entries: before, boundary: boundary)
        let sugar = try XCTUnwrap(StatsExtras.nutrientAverages([.sugar, .sodium], days: days, previous: previous).first)
        XCTAssertEqual(sugar.nutrient, .sugar)
        XCTAssertEqual(sugar.average, 20, accuracy: 0.001)
        XCTAssertEqual(sugar.changePercent ?? 0, 100, accuracy: 0.001)
        XCTAssertEqual(StatsExtras.nutrientAverages([.sodium], days: days, previous: previous).count, 0,
                       "no drink had sodium data")
    }

    func testWorkoutSplitComparesWorkoutAndRestDays() {
        let entries = [drink(.water, 3000, 24, 9), drink(.water, 2000, 25, 9), drink(.water, 1000, 23, 9)]
        let factors = [DayGoals.key(for: date(2026, 10, 24), calendar: zurich): StatsExtras.DayFactors(goalML: 2500, workoutMinutes: 45),
                       DayGoals.key(for: date(2026, 10, 25), calendar: zurich): StatsExtras.DayFactors(goalML: 2000, workoutMinutes: 0)]
        let split = StatsExtras.workoutSplit(points: report(entries).points, factors: factors, calendar: zurich)
        XCTAssertEqual(split.workout, 3000)
        XCTAssertEqual(split.rest, 1500, "days without a record count as rest days")
        XCTAssertEqual(split.workoutDays, 1)
    }

    func testTemperaturePointsNeedBothValues() {
        let entries = [drink(.water, 3000, 24, 9), drink(.water, 2000, 25, 9)]
        let factors = [DayGoals.key(for: date(2026, 10, 24), calendar: zurich): StatsExtras.DayFactors(goalML: 2500, maxTempC: 28),
                       DayGoals.key(for: date(2026, 10, 23), calendar: zurich): StatsExtras.DayFactors(goalML: 2000, maxTempC: 12)]
        let points = StatsExtras.temperaturePoints(points: report(entries).points, factors: factors, calendar: zurich)
        XCTAssertEqual(points.map(\.tempC), [28])
        XCTAssertEqual(points.map(\.ml), [3000])
    }

    func testGoalPartsSplitTheGoalIntoBaseWorkoutAndWeather() throws {
        let key = DayGoals.key(for: date(2026, 10, 24), calendar: zurich)
        let factors = [key: StatsExtras.DayFactors(goalML: 2800, workoutML: 500, heatML: 300)]
        let points = report([]).points
        let parts = StatsExtras.goalParts(points: points, factors: factors, calendar: zurich)
        XCTAssertEqual(parts.count, 1, "only days with a stored goal")
        let part = try XCTUnwrap(parts.first)
        XCTAssertEqual(part.base, 2000)
        XCTAssertEqual(part.workout, 500)
        XCTAssertEqual(part.weather, 300)
    }

}
