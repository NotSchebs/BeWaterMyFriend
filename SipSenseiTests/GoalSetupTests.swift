import XCTest
@testable import SipSensei

/// The tutorial's goal step: a suggestion with or without Apple Health, and the choice it stores.
@MainActor
final class GoalSetupTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "GoalSetupTests")
        defaults.removePersistentDomain(forName: "GoalSetupTests")
    }

    func testWithoutHealthUsesAverageAdult() {
        let s = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 0, defaults: defaults)
        XCTAssertFalse(s.usesHealth)
        XCTAssertEqual(s.breakdown.weightKg, 70)
        XCTAssertEqual(s.breakdown.goalML, 1950)
    }

    func testWithoutHealthUsesAnEnteredWeight() {
        defaults.set(80.0, forKey: SettingsKey.manualWeightKg)
        let s = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 0, defaults: defaults)
        XCTAssertFalse(s.usesHealth)
        XCTAssertEqual(s.breakdown.goalML, 2250, "80 kg × 35 ml − 20 % food = 2240 → 2250")
    }

    func testHealthWeightAndWorkoutsCount() {
        let s = GoalSetup.suggestion(healthWeightKg: 60, workoutMinutes: 60, defaults: defaults)
        XCTAssertTrue(s.usesHealth)
        XCTAssertEqual(s.breakdown.goalML, 2200, "60 kg: 1680 + 500 for 1 h = 2180 → 2200")
    }

    func testWorkoutsAloneCountAsHealth() {
        let s = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 30, defaults: defaults)
        XCTAssertTrue(s.usesHealth, "workouts came from Health even without a weight")
    }

    func testChoosingSuggestedStoresModeAndGoal() {
        let s = GoalSetup.suggestion(healthWeightKg: 60, workoutMinutes: 0, defaults: defaults)
        GoalSetup.chooseSuggested(s, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.goalMode), "suggested")
        XCTAssertEqual(defaults.double(forKey: SettingsKey.dailyGoalML), s.breakdown.goalML)
        XCTAssertNotNil(defaults.data(forKey: SettingsKey.goalBreakdown))
    }

    func testChoosingManualKeepsTheTypedGoal() {
        GoalSetup.chooseSuggested(GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 0, defaults: defaults), defaults: defaults)
        GoalSetup.chooseManual(goalML: 2500, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.goalMode), "manual")
        XCTAssertEqual(defaults.double(forKey: SettingsKey.dailyGoalML), 2500)
    }
}
