import XCTest
@testable import SipSensei

/// Premium looks while Premium is locked (18 Dec 2026): not shown, but kept for later.
@MainActor
final class PremiumFallbackTests: XCTestCase {
    func testPremiumPaletteDrawsTheDefaultWhileLocked() {
        XCTAssertEqual(DrinkPalette.shown(selected: .sakura, premiumUnlocked: false), .standard)
        XCTAssertEqual(DrinkPalette.shown(selected: .sakura, premiumUnlocked: true), .sakura)
        XCTAssertEqual(DrinkPalette.shown(selected: .garden, premiumUnlocked: false), .garden, "free palettes stay")
    }

    func testStoreKeepsTheChoiceAndBringsItBack() {
        let name = "PremiumFallbackTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PaletteStore(defaults: defaults)
        store.select(.gold)
        store.premiumUnlocked = false
        XCTAssertEqual(store.active, .standard)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), DrinkPalette.gold.id, "the choice stays")
        store.premiumUnlocked = true
        XCTAssertEqual(store.active, .gold)
    }

    func testIconIsSetAsideAndComesBack() {
        let locked = PremiumFallback.icon(current: "AppIconGold", setAside: nil, unlocked: false)
        XCTAssertEqual(locked.change, .switchTo(nil))
        XCTAssertEqual(locked.setAside, "AppIconGold")
        let back = PremiumFallback.icon(current: nil, setAside: "AppIconGold", unlocked: true)
        XCTAssertEqual(back.change, .switchTo("AppIconGold"))
        XCTAssertNil(back.setAside)
    }

    func testOtherIconsAndNewChoicesAreLeftAlone() {
        XCTAssertEqual(PremiumFallback.icon(current: "AppIconBlueBelt", setAside: nil, unlocked: false).change, .none,
                       "earned belt icons stay")
        let picked = PremiumFallback.icon(current: "AppIconBlueBelt", setAside: "AppIconInk", unlocked: true)
        XCTAssertEqual(picked.change, .none, "an icon picked in the meantime wins")
        XCTAssertNil(picked.setAside)
        XCTAssertEqual(PremiumFallback.icon(current: nil, setAside: nil, unlocked: true).change, .none)
    }
}
