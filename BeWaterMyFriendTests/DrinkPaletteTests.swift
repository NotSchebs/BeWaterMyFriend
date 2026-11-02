import XCTest
@testable import BeWaterMyFriend

@MainActor
final class DrinkPaletteTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DrinkPaletteTests")
        defaults.removePersistentDomain(forName: "DrinkPaletteTests")
    }

    func testEveryPresetHasAValidColourForEveryDrink() {
        for palette in DrinkPalette.presets {
            for tint in DrinkTint.allCases {
                XCTAssertNotNil(palette.colors[tint.key], "\(palette.name) \(tint)")
                XCTAssertNotNil(DrinkPalette.rgb(hex: palette.hex(for: tint)), "\(palette.name) \(tint)")
            }
        }
    }

    func testPresetsAreAllDifferent() {
        XCTAssertEqual(Set(DrinkPalette.presets.map(\.id)).count, DrinkPalette.presets.count)
        XCTAssertEqual(Set(DrinkPalette.presets.map(\.colors)).count, DrinkPalette.presets.count)
    }

    func testStepsPaletteStaysApartInGreyscale() {
        let greys = DrinkTint.allCases.map { DrinkPalette.greyLightness(hex: DrinkPalette.steps.hex(for: $0)) }.sorted()
        for (dark, light) in zip(greys, greys.dropFirst()) {
            XCTAssertGreaterThanOrEqual(light - dark, 4.5)
        }
        XCTAssertNil(DrinkPalette.steps.greyClash())
    }

    func testGreyClashFindsTwoDrinksOfTheSameLightness() {
        var palette = DrinkPalette.steps
        palette.colors[DrinkTint.coffee.key] = "#808080"
        palette.colors[DrinkTint.wine.key] = "#808080"
        let clash = palette.greyClash()
        XCTAssertEqual(clash?.0, .coffee)
        XCTAssertEqual(clash?.1, .wine)
    }

    func testHexRoundTripAndBadInput() {
        let rgb = DrinkPalette.rgb(hex: "#126DDE")
        XCTAssertEqual(rgb.map { DrinkPalette.hex(red: $0.red, green: $0.green, blue: $0.blue) }, "#126DDE")
        XCTAssertNil(DrinkPalette.rgb(hex: "126DDE"))
        XCTAssertNil(DrinkPalette.rgb(hex: "#GGGGGG"))
        XCTAssertEqual(DrinkPalette.hex(red: 1.2, green: -0.1, blue: 0), "#FF0000", "Wide-colour values are clamped")
    }

    func testMissingOrBrokenColourFallsBackToClassic() {
        let palette = DrinkPalette(id: "x", name: "x", colors: [DrinkTint.tea.key: "nonsense"])
        XCTAssertEqual(palette.hex(for: .tea), DrinkPalette.dojo.hex(for: .tea))
        XCTAssertEqual(palette.hex(for: .beer), DrinkPalette.dojo.hex(for: .beer))
    }

    func testCopyNamesDontRepeat() {
        XCTAssertEqual(DrinkPalette.garden.copy(id: "a", existingNames: []).name, "My Garden")
        XCTAssertEqual(DrinkPalette.garden.copy(id: "a", existingNames: ["My Garden"]).name, "My Garden 2")
        XCTAssertEqual(DrinkPalette.garden.copy(id: "a", existingNames: ["My Garden", "My Garden 2"]).name, "My Garden 3")
    }

    func testChangingAPresetMakesACopyAndKeepsThePreset() {
        let store = PaletteStore(defaults: defaults)
        store.select(.garden)
        store.setColor("#112233", for: .coffee)
        XCTAssertEqual(store.custom.count, 1)
        XCTAssertEqual(store.active.name, "My Garden")
        XCTAssertEqual(store.active.hex(for: .coffee), "#112233")
        XCTAssertEqual(DrinkPalette.garden.hex(for: .coffee), "#8E6518")
        store.setColor("#445566", for: .coffee)
        XCTAssertEqual(store.custom.count, 1, "A second change edits the same copy")
    }

    func testPalettesSurviveARestart() {
        let store = PaletteStore(defaults: defaults)
        store.select(.clearSight)
        store.setColor("#112233", for: .tea)
        store.rename(to: "Mine")
        store.saveCustom()
        let restarted = PaletteStore(defaults: defaults)
        XCTAssertEqual(restarted.active.name, "Mine")
        XCTAssertEqual(restarted.active.hex(for: .tea), "#112233")
        XCTAssertEqual(restarted.custom.count, 1)
    }

    func testDeletingTheActivePaletteGoesBackToClassic() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        store.delete(store.active)
        XCTAssertTrue(store.custom.isEmpty)
        XCTAssertEqual(store.active.id, DrinkPalette.dojo.id)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), DrinkPalette.dojo.id)
    }

    func testPresetsCantBeDeletedOrRenamed() {
        let store = PaletteStore(defaults: defaults)
        store.select(.steps)
        store.delete(.steps)
        store.rename(to: "Nope")
        XCTAssertEqual(store.active, .steps)
    }

    func testUnknownSelectionOrBrokenSavedDataStartsWithClassic() {
        defaults.set("gone", forKey: SettingsKey.selectedPalette)
        defaults.set("not json", forKey: SettingsKey.customPalettes)
        let store = PaletteStore(defaults: defaults)
        XCTAssertEqual(store.active.id, DrinkPalette.dojo.id)
        XCTAssertTrue(store.custom.isEmpty)
    }

    func testBackupCarriesThePaletteSettings() {
        XCTAssertTrue(Backup.settingKeys.contains(SettingsKey.selectedPalette))
        XCTAssertTrue(Backup.settingKeys.contains(SettingsKey.customPalettes))
    }

    func testWidgetsGetThePaletteFromTheSnapshot() {
        let snapshot = WidgetSnapshot(goalML: 2000, dayEndMinutes: 0, beltRaw: 0, prestige: 0, palette: .garden,
                                      recent: [], quickDrinks: [])
        XCTAssertEqual(WidgetState.make(snapshot: snapshot, pending: [], now: .now).palette, .garden)
        // A snapshot saved before palettes existed still opens, as Classic.
        let old = #"{"goalML":2000,"dayEndMinutes":0,"beltRaw":0,"prestige":0,"companionEnabled":true,"recent":[],"quickDrinks":[]}"#
        let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        XCTAssertNotNil(decoded)
        XCTAssertEqual(WidgetState.make(snapshot: decoded, pending: [], now: .now).palette, .dojo)
    }

    func testLockScreenRingTextAlwaysHasAPercentSignAndAtMostThreeDigits() {
        XCTAssertEqual(Format.lockRingPercent(0), "0%")
        XCTAssertEqual(Format.lockRingPercent(0.48), "48%")
        XCTAssertEqual(Format.lockRingPercent(1), "100%")
        XCTAssertEqual(Format.lockRingPercent(1.57), "157%")
        XCTAssertEqual(Format.lockRingPercent(9.99), "999%")
        XCTAssertEqual(Format.lockRingPercent(12), "999%")
    }
}
