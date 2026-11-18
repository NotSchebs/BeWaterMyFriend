import XCTest
@testable import SipSensei

@MainActor
final class CocktailTests: XCTestCase {
    private func standardDrinks(_ name: String) throws -> Double {
        let cocktail = try XCTUnwrap(Cocktail.all.first { $0.name == name })
        return DrinkMath.standardDrinks(alcoholGrams: DrinkMath.alcoholGrams(volumeML: cocktail.volumeML,
                                                                             alcoholPercent: cocktail.alcoholPercent))
    }

    /// Values agreed 18 Nov from the IBA recipes (10 g per standard drink).
    func testRecipeStandardDrinks() throws {
        XCTAssertEqual(try standardDrinks("Long Island Iced Tea"), 2.4, accuracy: 0.1)
        XCTAssertEqual(try standardDrinks("Whiskey Sour"), 1.4, accuracy: 0.1)
        XCTAssertEqual(try standardDrinks("Hugo"), 1.1, accuracy: 0.1)
    }

    func testListHas25CocktailsThenGeneralThenMocktail() {
        XCTAssertEqual(Cocktail.all.count, 27)
        XCTAssertEqual(Set(Cocktail.all.map(\.name)).count, 27, "names are unique")
        XCTAssertEqual(Cocktail.all.last?.alcoholPercent, 0)
        XCTAssertTrue(Cocktail.all.dropLast().allSatisfy { $0.alcoholPercent > 0 && $0.volumeML > 0 })
    }

    func testPickingFillsVolumeAlcoholAndEmptyName() throws {
        var draft = DrinkDraft()
        draft.category = .cocktail
        draft.pick(try XCTUnwrap(Cocktail.all.first))
        XCTAssertEqual(draft.name, "Long Island Iced Tea")
        XCTAssertEqual(draft.volumeML, 230)
        XCTAssertEqual(draft.alcoholPercent, 13)
        XCTAssertEqual(draft.category, .cocktail)
    }

    func testPickingKeepsATypedName() {
        var draft = DrinkDraft()
        draft.category = .cocktail
        draft.name = "Birthday drink"
        draft.pick(Cocktail.all[1])
        XCTAssertEqual(draft.name, "Birthday drink")
    }

    func testMocktailBecomesASoftDrinkWithoutAlcohol() throws {
        var draft = DrinkDraft()
        draft.category = .cocktail
        draft.alcoholPercent = 13
        draft.pick(try XCTUnwrap(Cocktail.all.last))
        XCTAssertEqual(draft.category, .softDrink)
        XCTAssertNil(draft.alcoholPercent)
        XCTAssertEqual(draft.volumeML, 250)
        XCTAssertEqual(draft.makeEntry().hydrationML, 250)
    }

    func testMocktailDropsAManualWaterGoalShare() {
        var draft = DrinkDraft()
        draft.category = .cocktail
        draft.hydrationPercent = 60
        draft.pick(.mocktail)
        XCTAssertNil(draft.hydrationPercent, "back to automatic: a soft drink counts 100 %")
    }

    func testGeneralAndMocktailComeLast() {
        XCTAssertEqual(Cocktail.all.suffix(2), [.general, .mocktail])
        XCTAssertEqual(Cocktail.all.dropLast(2), Cocktail.named[...])
    }
}
