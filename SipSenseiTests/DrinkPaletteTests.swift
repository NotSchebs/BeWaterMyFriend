import XCTest
@testable import SipSensei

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
        store.rename(store.active, to: "Mine")
        store.saveCustom()
        let restarted = PaletteStore(defaults: defaults)
        XCTAssertEqual(restarted.active.name, "Mine")
        XCTAssertEqual(restarted.active.hex(for: .tea), "#112233")
        XCTAssertEqual(restarted.custom.count, 1)
    }

    func testPickingAnotherDrinksColourNudgesIt() {
        let store = PaletteStore(defaults: defaults)
        store.select(.clearSight)
        store.setColor(DrinkPalette.clearSight.hex(for: .coffee), for: .beer)
        XCTAssertNil(store.active.lookalike(), "no two drinks share a colour")
        XCTAssertNotEqual(store.active.hex(for: .beer), DrinkPalette.clearSight.hex(for: .beer), "the change still happened")
        XCTAssertEqual(store.nudged?.tint, .beer)
        XCTAssertEqual(store.nudged?.tooCloseTo, .coffee)
        store.setColor("#FF00FF", for: .beer)
        XCTAssertNil(store.nudged, "a fine colour clears the note")
    }

    func testOldPaletteWithTwinColoursIsFixedOnLoad() throws {
        var old = DrinkPalette.garden.copy(id: "old", existingNames: [])
        old.colors[DrinkTint.spirits.key] = old.hex(for: .wine)
        let data = try JSONEncoder().encode([old])
        defaults.set(String(decoding: data, as: UTF8.self), forKey: SettingsKey.customPalettes)
        defaults.set("old", forKey: SettingsKey.selectedPalette)
        let store = PaletteStore(defaults: defaults)
        XCTAssertNil(store.active.lookalike())
        XCTAssertEqual(store.active.hex(for: .wine), DrinkPalette.garden.hex(for: .wine))
    }

    func testEveryDrinkHasAnIconColour() {
        let store = PaletteStore(defaults: defaults)
        for palette in DrinkPalette.presets {
            store.select(palette)
            XCTAssertEqual(Set(store.iconColors.keys), Set(DrinkTint.allCases), palette.name)
        }
    }

    func testDeletingTheActivePaletteGoesBackToClassic() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        store.delete(store.active)
        XCTAssertTrue(store.custom.isEmpty)
        XCTAssertEqual(store.active.id, DrinkPalette.dojo.id)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), DrinkPalette.dojo.id)
    }

    func testPresetsCantBeDeleted() {
        let store = PaletteStore(defaults: defaults)
        store.select(.steps)
        store.delete(.steps)
        XCTAssertEqual(store.active, .steps)
    }

    // MARK: Renaming

    func testRenamingACustomPalette() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        let id = store.active.id
        XCTAssertTrue(store.rename(store.active, to: "  Sunset  "))
        XCTAssertEqual(store.active.name, "Sunset", "trimmed")
        XCTAssertEqual(store.active.id, id, "the same palette, not a copy")
        XCTAssertEqual(store.custom.count, 1)
    }

    func testRenamingABuiltInMakesANamedCopy() {
        let store = PaletteStore(defaults: defaults)
        store.select(.garden)
        XCTAssertTrue(store.rename(.garden, to: "Meadow"))
        XCTAssertEqual(store.custom.count, 1)
        XCTAssertEqual(store.active.name, "Meadow")
        XCTAssertFalse(store.active.isPreset)
        XCTAssertEqual(store.active.colors, DrinkPalette.garden.colors)
        XCTAssertEqual(store.all.first { $0.id == DrinkPalette.garden.id }?.name, "Garden", "the built-in stays")
    }

    func testRenamingAnotherPaletteKeepsTheSelection() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        let other = store.active
        store.select(.clearSight)
        XCTAssertTrue(store.rename(other, to: "Later"))
        XCTAssertEqual(store.active.id, DrinkPalette.clearSight.id)
        XCTAssertEqual(store.custom.first?.name, "Later")
    }

    func testEmptyNameIsRefused() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        let before = store.active.name
        XCTAssertFalse(store.rename(store.active, to: ""))
        XCTAssertFalse(store.rename(store.active, to: "   \n"))
        XCTAssertEqual(store.active.name, before)
        XCTAssertFalse(store.rename(.garden, to: " "))
        XCTAssertEqual(store.custom.count, 1, "no copy for a refused name")
    }

    func testTakenNameGetsANumber() {
        let store = PaletteStore(defaults: defaults)
        store.addCopyOfActive()
        XCTAssertTrue(store.rename(store.active, to: "garden"))
        XCTAssertEqual(store.active.name, "garden 2", "Garden is taken, whatever the case")
        XCTAssertTrue(store.rename(store.active, to: "garden 2"))
        XCTAssertEqual(store.active.name, "garden 2", "its own name isn't a clash")
    }

    func testRenamedNameSurvivesARestart() {
        let store = PaletteStore(defaults: defaults)
        store.rename(.steps, to: "Mono")
        store.saveCustom()
        let restarted = PaletteStore(defaults: defaults)
        XCTAssertEqual(restarted.active.name, "Mono")
        XCTAssertEqual(restarted.custom.map(\.name), ["Mono"])
    }

    func testUnknownSelectionOrBrokenSavedDataStartsWithTheDefault() {
        defaults.set("gone", forKey: SettingsKey.selectedPalette)
        defaults.set("not json", forKey: SettingsKey.customPalettes)
        let store = PaletteStore(defaults: defaults)
        XCTAssertEqual(store.active.id, DrinkPalette.standard.id)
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

    func testNewInstallStartsOnClearSight() {
        XCTAssertEqual(PaletteStore(defaults: defaults).active, .clearSight)
    }

    func testNewNaturePalettesPassTheColourBlindCheck() {
        XCTAssertTrue(DrinkPalette.presets.contains(.forest))
        XCTAssertTrue(DrinkPalette.presets.contains(.waterfall))
        for palette in [DrinkPalette.forest, .waterfall] {
            XCTAssertNil(palette.lookalike(), "\(palette.name) has two drinks closer than ΔE 5")
        }
    }
}

@MainActor
final class FirstLaunchTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "FirstLaunchTests")
        defaults.removePersistentDomain(forName: "FirstLaunchTests")
    }

    func testFreshInstallGetsTheTutorialAndTheNewDefault() {
        FirstLaunch.prepare(defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: SettingsKey.tutorialSeen))
        XCTAssertNil(defaults.string(forKey: SettingsKey.selectedPalette), "falls back to Clear Sight")
    }

    func testExistingInstallKeepsClassicAndSkipsTheTutorial() {
        defaults.set(true, forKey: SettingsKey.didSeedPresets)
        FirstLaunch.prepare(defaults: defaults)
        XCTAssertTrue(defaults.bool(forKey: SettingsKey.tutorialSeen))
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), DrinkPalette.dojo.id)
        XCTAssertEqual(PaletteStore(defaults: defaults).active, .dojo)
    }

    func testAPaletteAlreadyPickedStaysAndItRunsOnlyOnce() {
        defaults.set(true, forKey: SettingsKey.didSeedPresets)
        defaults.set(DrinkPalette.garden.id, forKey: SettingsKey.selectedPalette)
        FirstLaunch.prepare(defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), DrinkPalette.garden.id)
        // A later launch of a fresh install (presets now seeded) doesn't count as an old one.
        let fresh = UserDefaults(suiteName: "FirstLaunchTests2")!
        fresh.removePersistentDomain(forName: "FirstLaunchTests2")
        FirstLaunch.prepare(defaults: fresh)
        fresh.set(true, forKey: SettingsKey.didSeedPresets)
        FirstLaunch.prepare(defaults: fresh)
        XCTAssertFalse(fresh.bool(forKey: SettingsKey.tutorialSeen))
        XCTAssertNil(fresh.string(forKey: SettingsKey.selectedPalette))
    }
}
