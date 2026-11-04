import XCTest
@testable import BeWaterMyFriend

/// Everything is stored in ml; fl oz is only for showing and typing.
@MainActor
final class VolumeUnitTests: XCTestCase {
    private let oz = VolumeUnit.usFluidOunce

    func testConversionsAreExact() {
        XCTAssertEqual(VolumeUnit.mlPerUSFluidOunce, 29.5735295625)
        XCTAssertEqual(oz.fromML(29.5735295625), 1, accuracy: 1e-12)
        XCTAssertEqual(oz.toML(64), 1892.7, accuracy: 0.05)
        XCTAssertEqual(oz.fromML(250), 8.45, accuracy: 0.01)
        XCTAssertEqual(VolumeUnit.ml.fromML(250), 250)
        XCTAssertEqual(VolumeUnit.ml.toML(250), 250)
    }

    func testRoundTripLosesNothing() {
        for ml in [0.0, 1, 30, 250, 330, 355, 500, 2000, 6000] {
            XCTAssertEqual(oz.toML(oz.fromML(ml)), ml, accuracy: 1e-9, "\(ml) ml")
        }
    }

    func testDisplayRounding() {
        XCTAssertEqual(VolumeUnit.ml.displayValue(249.6), 250, "ml: whole numbers")
        XCTAssertEqual(oz.displayValue(250), 8.5, "below 10 fl oz: one decimal")
        XCTAssertEqual(oz.displayValue(30), 1.0)
        XCTAssertEqual(oz.displayValue(296), 10, "10 fl oz and more: whole numbers")
        XCTAssertEqual(oz.displayValue(2000), 68)
        XCTAssertEqual(oz.format(250), "8.5 fl oz")
        XCTAssertEqual(oz.format(355), "12 fl oz")
        XCTAssertEqual(VolumeUnit.ml.format(250), "250 ml")
    }

    func testEditorKeepsTheExactMlWhenTheShownValueIsUnchanged() {
        // 250 ml shows as 8.5 fl oz. Leaving it alone must not turn it into 251.4 ml.
        XCTAssertEqual(oz.editedML(old: 250, typed: 8.5), 250)
        XCTAssertEqual(oz.editedML(old: 250, typed: 12), 12 * VolumeUnit.mlPerUSFluidOunce, accuracy: 1e-9)
        XCTAssertEqual(VolumeUnit.ml.editedML(old: 250, typed: 330), 330)
    }

    func testStepperValuesSnapToWholeSteps() {
        XCTAssertEqual(oz.step(forML: 250), 8)
        XCTAssertEqual(oz.step(forML: 50), 2)
        XCTAssertEqual(VolumeUnit.ml.step(forML: 250), 250)
        // 2000 ml = 67.6 fl oz: the stepper starts from 68, so + 8 gives 76 exactly.
        XCTAssertEqual(oz.stepperValue(2000, step: 8), 68)
        XCTAssertEqual(VolumeUnit.ml.stepperValue(2100, step: 250), 2100, "ml values stay as they are")
    }

    func testChartTicksAreRoundFluidOunces() {
        let ticks = oz.axisTicksML(top: 2700)   // about 91 fl oz
        XCTAssertEqual(ticks.map { oz.fromML($0) }.map { $0.rounded() }, [0, 32, 64])
        XCTAssertTrue(ticks.allSatisfy { $0 <= 2700 })
        XCTAssertEqual(oz.axisTicksML(top: 900).map { oz.fromML($0).rounded() }, [0, 8, 16, 24])
        XCTAssertTrue(VolumeUnit.ml.axisTicksML(top: 2700).isEmpty, "ml keeps the chart's own ticks")
    }

    func testDefaultFollowsTheRegion() {
        XCTAssertEqual(VolumeUnit.regionDefault(Locale(identifier: "en_US")), .usFluidOunce)
        XCTAssertEqual(VolumeUnit.regionDefault(Locale(identifier: "de_CH")), .ml)
        XCTAssertEqual(VolumeUnit.regionDefault(Locale(identifier: "en_GB")), .ml)
    }

    func testStoreUsesTheSavedChoiceOverTheRegion() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let store = UnitStore(defaults: defaults, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(store.unit, .usFluidOunce, "nothing chosen yet: the region decides")
        store.select(.ml)
        XCTAssertEqual(UnitStore(defaults: defaults, locale: Locale(identifier: "en_US")).unit, .ml)
    }

    func testBackupAndWidgetCarryTheUnit() throws {
        XCTAssertTrue(Backup.settingKeys.contains(SettingsKey.volumeUnit))
        let snapshot = WidgetSnapshot(goalML: 2000, dayEndMinutes: 0, beltRaw: 0, prestige: 0, palette: nil,
                                      volumeUnit: .usFluidOunce, recent: [], quickDrinks: [])
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(decoded.volumeUnit, .usFluidOunce)
        // A snapshot from before units existed still opens.
        let old = #"{"goalML":2000,"dayEndMinutes":0,"beltRaw":0,"prestige":0,"recent":[],"quickDrinks":[]}"#
        XCTAssertNil(try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8)).volumeUnit)
    }

    func testScannerReadsFluidOunces() {
        XCTAssertEqual(try XCTUnwrap(OpenFoodFacts.volumeML(quantity: "12 fl oz", productQuantity: nil, unit: nil)),
                       354.9, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(OpenFoodFacts.volumeML(quantity: "16.9 FL. OZ (500 mL)", productQuantity: nil, unit: nil)),
                       499.8, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(OpenFoodFacts.volumeML(quantity: nil, productQuantity: 20, unit: "fl oz")),
                       591.5, accuracy: 0.1)
        XCTAssertEqual(OpenFoodFacts.volumeML(quantity: "33 cl", productQuantity: nil, unit: nil), 330, "metric unchanged")
    }
}
