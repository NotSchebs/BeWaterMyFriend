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

    /// Decided 13 Nov: no average adult. Without a weight the step asks for one.
    func testWithoutAnyWeightThereIsNoSuggestionYet() {
        XCTAssertNil(GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 0, defaults: defaults))
        XCTAssertNil(GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 30, defaults: defaults),
                     "workouts alone don't give a weight")
    }

    func testATypedWeightIsSavedWithinLimits() {
        GoalSetup.enterWeight(80, defaults: defaults)
        XCTAssertEqual(defaults.double(forKey: SettingsKey.manualWeightKg), 80)
        GoalSetup.enterWeight(5, defaults: defaults)
        XCTAssertEqual(defaults.double(forKey: SettingsKey.manualWeightKg), 30)
        GoalSetup.enterWeight(900, defaults: defaults)
        XCTAssertEqual(defaults.double(forKey: SettingsKey.manualWeightKg), 200)
    }

    func testWithoutHealthUsesAnEnteredWeight() {
        GoalSetup.enterWeight(80, defaults: defaults)
        let s = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 0, defaults: defaults)!
        XCTAssertFalse(s.usesHealth)
        XCTAssertFalse(s.weightFromHealth)
        XCTAssertEqual(s.breakdown.goalML, 2250, "80 kg × 35 ml − 20 % food = 2240 → 2250")
    }

    func testHealthWeightAndWorkoutsCount() {
        let s = GoalSetup.suggestion(healthWeightKg: 60, workoutMinutes: 60, defaults: defaults)!
        XCTAssertTrue(s.usesHealth)
        XCTAssertTrue(s.weightFromHealth)
        XCTAssertEqual(s.breakdown.goalML, 2200, "60 kg: 1680 + 500 for 1 h = 2180 → 2200")
    }

    func testWorkoutsAloneCountAsHealth() {
        GoalSetup.enterWeight(70, defaults: defaults)
        let s = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: 30, defaults: defaults)!
        XCTAssertTrue(s.usesHealth, "workouts came from Health even without a weight")
        XCTAssertFalse(s.weightFromHealth)
    }

    func testChoosingSuggestedStoresModeAndGoal() {
        let s = GoalSetup.suggestion(healthWeightKg: 60, workoutMinutes: 0, defaults: defaults)!
        GoalSetup.chooseSuggested(s, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.goalMode), "suggested")
        XCTAssertEqual(defaults.double(forKey: SettingsKey.dailyGoalML), s.breakdown.goalML)
        XCTAssertNotNil(defaults.data(forKey: SettingsKey.goalBreakdown))
    }

    func testChoosingManualKeepsTheTypedGoal() {
        GoalSetup.chooseSuggested(GoalSetup.suggestion(healthWeightKg: 60, workoutMinutes: 0, defaults: defaults)!, defaults: defaults)
        GoalSetup.chooseManual(goalML: 2500, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.goalMode), "manual")
        XCTAssertEqual(defaults.double(forKey: SettingsKey.dailyGoalML), 2500)
    }
}
