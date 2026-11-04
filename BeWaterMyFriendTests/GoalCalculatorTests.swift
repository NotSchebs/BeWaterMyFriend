import XCTest
@testable import BeWaterMyFriend

final class GoalCalculatorTests: XCTestCase {
    private let rules = GoalRules()

    private func goal(kg: Double = 70, minutes: Double = 0, temp: Double? = nil) -> Double {
        GoalCalculator.breakdown(weightKg: kg, workoutMinutes: minutes, maxTempC: temp, rules: rules).goalML
    }

    // MARK: The six example days (PartB_Proposals.md, approved 4 Nov). 70 kg, base 1960 ml.

    func testExampleDays() {
        XCTAssertEqual(goal(), 1950, "normal day")
        XCTAssertEqual(goal(minutes: 60), 2450, "1 h gym: +500")
        XCTAssertEqual(goal(minutes: 240), 3450, "4 h hike: 500 + 2 × 375 + 250 = +1500")
        XCTAssertEqual(goal(temp: 32), 2400, "hot day: +450")
        XCTAssertEqual(goal(minutes: 240, temp: 32), 3700, "4 h hike, 32 °C: 1500 + half of 450")
        XCTAssertEqual(goal(minutes: 360, temp: 38), 4350, "6 h hike, 38 °C: 2000 (capped) + half of 750")
    }

    func testBaseFromBodyWeightMinusFood() {
        let b = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: nil, rules: rules)
        XCTAssertEqual(b.totalWaterML, 2450)
        XCTAssertEqual(b.fromFoodML, 490)
        XCTAssertEqual(b.baseML, 1960)
        XCTAssertEqual(b.goalML, 1950, "rounded to 50 ml")
    }

    // MARK: Exercise tapers

    func testExerciseTapersWithLongerSessions() {
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 45, rules: rules), 375, "full rate in the 1st hour")
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 60, rules: rules), 500)
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 120, rules: rules), 875, "75 % in hours 2–3")
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 180, rules: rules), 1250)
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 240, rules: rules), 1500, "50 % after 3 h")
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 600, rules: rules), 2000, "capped at +2 L")
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: -30, rules: rules), 0)
    }

    func testExerciseRateIsAdjustable() {
        var custom = rules
        custom.workoutMLPerHour = 1000
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 120, rules: custom), 1750)
        XCTAssertEqual(GoalCalculator.workoutExtra(minutes: 240, rules: custom), 2000, "the cap still holds")
    }

    // MARK: Weather

    func testHeatScalesWithTemperature() {
        XCTAssertEqual(GoalCalculator.heatExtra(at: 27.9, rules: rules), 0)
        XCTAssertEqual(GoalCalculator.heatExtra(at: 28, rules: rules), 250)
        XCTAssertEqual(GoalCalculator.heatExtra(at: 33, rules: rules), 500, "halfway to 38 °C")
        XCTAssertEqual(GoalCalculator.heatExtra(at: 38, rules: rules), 750)
        XCTAssertEqual(GoalCalculator.heatExtra(at: 45, rules: rules), 750, "capped")
    }

    func testHeatAmountIsStableForTheSameTemperature() {
        // Recalculated every minute: the same weather must give the same goal.
        let a = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 31, rules: rules)
        let b = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 31, rules: rules)
        XCTAssertEqual(a, b)
    }

    func testColdFromThreshold() {
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 3, rules: rules).coldML, 250)
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 3.1, rules: rules).coldML, 0)
    }

    func testMildWeatherAndNoWeatherAddNothing() {
        let mild = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 15, rules: rules)
        XCTAssertEqual(mild.heatML + mild.coldML, 0)
        let none = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: nil, rules: rules)
        XCTAssertNil(none.maxTempC)
        XCTAssertEqual(none.goalML, mild.goalML)
    }

    // MARK: Heat and exercise don't simply stack

    func testOverlapHalvesTheSmallerExtra() {
        let b = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 240, maxTempC: 32, rules: rules)
        XCTAssertEqual(b.workoutML, 1500)
        XCTAssertEqual(b.heatML, 450)
        XCTAssertEqual(b.overlapML, 225, "half of the smaller one comes off")
        XCTAssertEqual(b.countedWorkoutML, 1500)
        XCTAssertEqual(b.countedHeatML, 225)
        // Heat is the bigger one: then the workout is halved.
        let short = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 30, maxTempC: 38, rules: rules)
        XCTAssertEqual(short.countedHeatML, 750)
        XCTAssertEqual(short.countedWorkoutML, 125)
    }

    func testNoOverlapWithOnlyOneExtra() {
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 60, maxTempC: 15, rules: rules).overlapML, 0)
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 32, rules: rules).overlapML, 0)
    }

    func testColdStillAddsWithAWorkout() {
        // 70 kg, 1 h, 2 °C: 1960 + 500 + 250 = 2710 → 2700
        XCTAssertEqual(goal(minutes: 60, temp: 2), 2700)
    }

    func testEverythingTogether() {
        // 80 kg, 90 min BJJ, 28 °C: 2240 + 687.5 + half of 250 = 3052.5 → 3050
        XCTAssertEqual(goal(kg: 80, minutes: 90, temp: 28), 3050)
    }

    // MARK: Hard limits

    func testExtrasAreCappedAt2500() {
        var custom = rules
        custom.coldExtraML = 1000
        custom.workoutMLPerHour = 1000
        // 2000 workout + 1000 cold = 3000 → capped at +2500
        let b = GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 300, maxTempC: 0, rules: custom)
        XCTAssertEqual(b.goalML, 4450, "1960 + 2500 = 4460 → 4450")
        XCTAssertEqual(b.capML, 500)
        XCTAssertTrue(b.isCapped)
    }

    func testSuggestionIsCappedAt4500() {
        let b = GoalCalculator.breakdown(weightKg: 120, workoutMinutes: 360, maxTempC: 38, rules: rules)
        XCTAssertEqual(b.goalML, 4500, "3360 + 2375 would be 5735")
        XCTAssertEqual(b.capML, 1235, "the lines add up to exactly 4500")
        XCTAssertTrue(b.isCapped)
        XCTAssertFalse(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 240, maxTempC: 32, rules: rules).isCapped)
    }

    func testGoalStaysInSensibleRange() {
        XCTAssertEqual(goal(kg: 0), 1000)
        XCTAssertEqual(goal(kg: 150, minutes: 600, temp: 40), 4500)
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: -30, maxTempC: nil, rules: rules).workoutML, 0)
        XCTAssertEqual(GoalCalculator.maximumManualML, 5000, "a manual goal can go a bit higher than a suggestion")
    }

    func testCustomRules() {
        var custom = rules
        custom.mlPerKg = 30
        custom.foodShare = 0
        custom.heatThresholdC = 25
        XCTAssertEqual(GoalCalculator.breakdown(weightKg: 70, workoutMinutes: 0, maxTempC: 25, rules: custom).goalML, 2350)
    }

    func testOldSavedBreakdownStillDecodes() throws {
        // Saved by the app before 4 Nov, without the overlap and cap fields.
        let old = #"{"weightKg":70,"totalWaterML":2450,"fromFoodML":490,"workoutMinutes":60,"workoutML":1000,"heatML":0,"coldML":0,"goalML":2950}"#
        let b = try JSONDecoder().decode(GoalBreakdown.self, from: Data(old.utf8))
        XCTAssertEqual(b.goalML, 2950)
        XCTAssertEqual(b.overlapML, 0)
        XCTAssertFalse(b.isCapped)
    }

    func testFahrenheitConversion() {
        let f = TemperatureUnit.fahrenheit
        XCTAssertEqual(f.fromCelsius(28), 82.4, accuracy: 0.001)
        XCTAssertEqual(f.toCelsius(82.4), 28, accuracy: 0.001)
        XCTAssertEqual(f.format(3), "37 °F")
        XCTAssertEqual(TemperatureUnit.celsius.format(28), "28 °C")
    }
}

final class OpenMeteoTests: XCTestCase {
    /// Real response for Zurich, 25 Oct 2026.
    private let zurichResponse = #"""
    {"latitude":47.376667,"longitude":8.543693,"timezone":"Europe/Zurich","daily_units":{"time":"iso8601","temperature_2m_max":"°C"},"daily":{"time":["2026-10-25"],"temperature_2m_max":[13.4]}}
    """#

    func testParsesTodaysMaximum() {
        XCTAssertEqual(OpenMeteo.parseMaxTemperature(Data(zurichResponse.utf8)), 13.4)
    }

    func testBadResponsesGiveNil() {
        XCTAssertNil(OpenMeteo.parseMaxTemperature(Data("<html>error</html>".utf8)))
        XCTAssertNil(OpenMeteo.parseMaxTemperature(Data(#"{"daily":{"temperature_2m_max":[]}}"#.utf8)))
    }

    func testLocationIsRoundedBeforeSending() throws {
        let url = try XCTUnwrap(OpenMeteo.url(latitude: 47.376667, longitude: 8.543693))
        XCTAssertTrue(url.absoluteString.contains("latitude=47.38&longitude=8.54"), url.absoluteString)
    }
}
