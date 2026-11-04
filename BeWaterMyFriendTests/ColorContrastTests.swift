import XCTest
@testable import BeWaterMyFriend

final class ColorContrastTests: XCTestCase {
    // MARK: WCAG contrast

    func testContrastRatioMatchesKnownWCAGValues() {
        XCTAssertEqual(ColorContrast.ratio("#000000", "#FFFFFF"), 21, accuracy: 0.01)
        XCTAssertEqual(ColorContrast.ratio("#FFFFFF", "#FFFFFF"), 1, accuracy: 0.001)
        // #767676 on white is the classic "just passes 4.5:1" grey.
        XCTAssertEqual(ColorContrast.ratio("#767676", "#FFFFFF"), 4.54, accuracy: 0.01)
        XCTAssertEqual(ColorContrast.ratio("#FFFFFF", "#767676"), 4.54, accuracy: 0.01, "order doesn't matter")
    }

    func testColourThatAlreadyStandsOutStaysTheSame() {
        XCTAssertEqual(ColorContrast.readable("#126DDE", on: ColorContrast.lightSurfaces), "#126DDE")
    }

    func testLightColourIsDarkenedOnLightBackgrounds() {
        let milk = "#F0E6D1"   // Classic's milk: almost invisible on white
        let fixed = ColorContrast.readable(milk, on: ColorContrast.lightSurfaces)
        XCTAssertNotEqual(fixed, milk)
        for surface in ColorContrast.lightSurfaces {
            XCTAssertGreaterThanOrEqual(ColorContrast.ratio(fixed, surface), ColorContrast.minimumRatio)
        }
    }

    func testDarkColourIsLightenedOnDarkBackgrounds() {
        let wine = "#8F2B47"
        let fixed = ColorContrast.readable(wine, on: ColorContrast.darkSurfaces)
        XCTAssertGreaterThan(ColorContrast.luminance(fixed), ColorContrast.luminance(wine))
        for surface in ColorContrast.darkSurfaces {
            XCTAssertGreaterThanOrEqual(ColorContrast.ratio(fixed, surface), ColorContrast.minimumRatio)
        }
    }

    func testFallbackKeepsTheHue() {
        let wine = ColorContrast.oklab("#8F2B47")
        let fixed = ColorContrast.oklab(ColorContrast.readable("#8F2B47", on: ColorContrast.darkSurfaces))
        XCTAssertEqual(atan2(fixed.b, fixed.a), atan2(wine.b, wine.a), accuracy: 0.15, "still a wine red, not white")
    }

    func testEveryBuiltInColourIsReadableInLightAndDarkMode() {
        for palette in DrinkPalette.presets {
            for tint in DrinkTint.allCases {
                let hex = palette.hex(for: tint)
                for surfaces in [ColorContrast.lightSurfaces, ColorContrast.darkSurfaces] {
                    let fixed = ColorContrast.readable(hex, on: surfaces)
                    for surface in surfaces {
                        XCTAssertGreaterThanOrEqual(ColorContrast.ratio(fixed, surface), ColorContrast.minimumRatio,
                                                    "\(palette.name) \(tint) on \(surface)")
                    }
                }
            }
        }
    }

    func testIconColoursStayDistinctAfterTheContrastFix() {
        for palette in DrinkPalette.presets {
            for surfaces in [ColorContrast.lightSurfaces, ColorContrast.darkSurfaces] {
                let fixed = DrinkTint.allCases.map { ColorContrast.readable(palette.hex(for: $0), on: surfaces) }
                XCTAssertEqual(Set(fixed).count, fixed.count, "\(palette.name): two icons ended up the same colour")
            }
        }
    }

    // MARK: No two categories share a colour

    func testDeltaE() {
        XCTAssertEqual(ColorContrast.deltaE("#549EED", "#549EED"), 0, accuracy: 0.001)
        XCTAssertGreaterThan(ColorContrast.deltaE("#000000", "#FFFFFF"), 99)
    }

    func testBuiltInPalettesHaveNoLookalikes() {
        for palette in DrinkPalette.presets {
            XCTAssertNil(palette.lookalike(), "\(palette.name): \(String(describing: palette.lookalike()))")
        }
    }

    func testLookalikeIsFound() {
        var palette = DrinkPalette.clearSight
        palette.colors[DrinkTint.beer.key] = palette.hex(for: .coffee)
        let pair = palette.lookalike()
        XCTAssertEqual(pair.map { Set([$0.0, $0.1]) }, [.coffee, .beer])
    }

    func testDistinctNudgesAColourAwayFromOthers() {
        let palette = DrinkPalette.clearSight
        let taken = palette.hex(for: .coffee)
        let nudged = palette.distinct(taken, for: .beer)
        XCTAssertNotEqual(nudged.hex, taken)
        XCTAssertEqual(nudged.tooCloseTo, .coffee)
        for tint in DrinkTint.allCases where tint != .beer {
            XCTAssertGreaterThanOrEqual(ColorContrast.deltaE(nudged.hex, palette.hex(for: tint)), DrinkPalette.minimumDeltaE)
        }
    }

    func testDistinctLeavesAFineColourAlone() {
        let result = DrinkPalette.clearSight.distinct("#FF00FF", for: .beer)
        XCTAssertEqual(result.hex, "#FF00FF")
        XCTAssertNil(result.tooCloseTo)
    }

    func testRemovingLookalikesFixesAnOldPalette() {
        var palette = DrinkPalette.garden
        palette.colors[DrinkTint.wine.key] = palette.hex(for: .soda)
        palette.colors[DrinkTint.spirits.key] = palette.hex(for: .soda)
        let fixed = palette.withoutLookalikes()
        XCTAssertNil(fixed.lookalike())
        XCTAssertEqual(fixed.hex(for: .soda), palette.hex(for: .soda), "the first of a pair keeps its colour")
    }
}
