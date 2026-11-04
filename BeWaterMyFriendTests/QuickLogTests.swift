import XCTest
@testable import BeWaterMyFriend

@MainActor
final class QuickLogTests: XCTestCase {
    private func preset(_ name: String, order: Int, shown: Bool = true) -> DrinkPreset {
        let p = DrinkPreset(name: name, category: .water, volumeML: 250, sortOrder: order)
        p.isInQuickLog = shown
        return p
    }

    func testQuickLogShowsAtMostTwelveInTheUsersOrder() {
        var presets = (0..<15).map { preset("Drink \($0)", order: $0) }
        presets.append(preset("Hidden", order: -1, shown: false))
        let visible = QuickLogRules.visible(presets)
        XCTAssertEqual(visible.count, 12)
        XCTAssertEqual(visible.first?.name, "Drink 0")
        XCTAssertFalse(visible.contains { $0.name == "Hidden" })
        XCTAssertTrue(QuickLogRules.isFull(presets))
    }

    func testDraggedTileTakesTheSlotAndOthersShift() {
        let order = ["A", "B", "C", "D"]
        XCTAssertEqual(QuickLogRules.moved("A", toSlot: 2, in: order), ["B", "C", "A", "D"], "forward")
        XCTAssertEqual(QuickLogRules.moved("D", toSlot: 0, in: order), ["D", "A", "B", "C"], "backward")
        XCTAssertEqual(QuickLogRules.moved("B", toSlot: 1, in: order), order, "its own slot")
        XCTAssertEqual(QuickLogRules.moved("B", toSlot: 9, in: order), order, "no such slot")
    }

    func testSavingANewOrderKeepsHiddenDrinksInPlace() {
        let a = preset("A", order: 0), hidden = preset("Hidden", order: 1, shown: false)
        let b = preset("B", order: 2), c = preset("C", order: 3)
        let all = [c, a, hidden, b]
        QuickLogRules.reorder([c, a, b], in: all)
        XCTAssertEqual(QuickLogRules.visible(all).map(\.name), ["C", "A", "B"])
        XCTAssertEqual(hidden.sortOrder, 1, "Settings keeps it where it was")
    }

    func testMatchingANewTileIsExact() {
        let coffee = DrinkPreset(name: "Coffee", category: .coffee, volumeML: 250)
        let cola = DrinkPreset(name: "Cola", category: .softDrink, volumeML: 330, barcode: "5449000000996")
        var draft = DrinkDraft()
        draft.name = " coffee "
        draft.category = .coffee
        draft.volumeML = 250
        XCTAssertTrue(QuickLogRules.matching(draft, in: [coffee, cola]) === coffee)
        draft.volumeML = 500   // a bigger coffee is its own tile
        XCTAssertNil(QuickLogRules.matching(draft, in: [coffee, cola]))
        draft.barcode = "5449000000996"
        XCTAssertTrue(QuickLogRules.matching(draft, in: [coffee, cola]) === cola)
        XCTAssertEqual(QuickLogRules.nextSortOrder([]), 0)
        coffee.sortOrder = 7
        XCTAssertEqual(QuickLogRules.nextSortOrder([coffee, cola]), 8)
    }

    func testOlderPresetsWithoutTheFlagAreShown() {
        let p = DrinkPreset(name: "Old", category: .water, volumeML: 250)
        XCTAssertNil(p.inQuickLog)
        XCTAssertTrue(p.isInQuickLog)
    }

    func testFindsExistingPresetByBarcodeOrNameAndType() {
        let cola = DrinkPreset(name: "Coca-Cola", category: .softDrink, volumeML: 330, barcode: "5449000000996")
        let presets = [cola]
        XCTAssertTrue(QuickLogRules.existingPreset(barcode: "5449000000996", name: "x", category: .other, in: presets) === cola)
        XCTAssertTrue(QuickLogRules.existingPreset(barcode: nil, name: " coca-cola ", category: .softDrink, in: presets) === cola)
        XCTAssertNil(QuickLogRules.existingPreset(barcode: nil, name: "Coca-Cola", category: .water, in: presets))
    }

    func testSearchFindsPastDrinksOncePerNameAndAmount() {
        let entries = [
            DrinkEntry(timestamp: date(2026, 10, 25, 9), name: "Matcha Latte", category: .tea, volumeML: 300),
            DrinkEntry(timestamp: date(2026, 10, 24, 9), name: "Matcha latte", category: .tea, volumeML: 300),
            DrinkEntry(timestamp: date(2026, 10, 23, 9), name: "Mate", category: .tea, volumeML: 500),
        ]
        let results = DrinkSearch.results(query: "mat", presets: [], entries: entries)
        XCTAssertEqual(results.map(\.draft.name), ["Matcha Latte", "Mate"])
        XCTAssertTrue(DrinkSearch.results(query: "cola", presets: [], entries: entries).isEmpty)
    }
}

@MainActor
final class DrinkStarsTests: XCTestCase {
    private func drinks(_ names: String...) -> [DrinkPreset] {
        names.enumerated().map { DrinkPreset(name: $1, category: .water, volumeML: 250, sortOrder: $0) }
    }

    /// "1A" = A is star 1.
    private func stars(_ presets: [DrinkPreset]) -> [String] {
        DrinkStars.starred(presets).map { "\(DrinkStars.number(of: $0, in: presets) ?? 0)\($0.name)" }
    }

    private func quickLog(_ presets: [DrinkPreset]) -> [String] {
        QuickLogRules.visible(presets).map(\.name)
    }

    func testTheFirstThreeQuickLogSpotsAreTheStars() {
        let all = drinks("A", "B", "C", "D")
        XCTAssertEqual(stars(all), ["1A", "2B", "3C"])
        XCTAssertNil(DrinkStars.number(of: all[3], in: all))
    }

    func testMovingADrinkIntoTheTopThreeStarsItAndPushesOneOut() {
        let all = drinks("A", "B", "C", "D")
        let d = all[3]
        QuickLogRules.reorder(QuickLogRules.moved(d, toSlot: 1, in: QuickLogRules.visible(all)), in: all)
        XCTAssertEqual(stars(all), ["1A", "2D", "3B"])
        XCTAssertNil(DrinkStars.number(of: all[2], in: all), "C was pushed to spot 4 and lost its star")
    }

    func testMovingAStarDownUnstarsIt() {
        let all = drinks("A", "B", "C", "D")
        QuickLogRules.reorder(QuickLogRules.moved(all[0], toSlot: 3, in: QuickLogRules.visible(all)), in: all)
        XCTAssertEqual(stars(all), ["1B", "2C", "3D"])
        XCTAssertNil(DrinkStars.number(of: all[0], in: all))
    }

    func testRemovingAStarFromTheQuickLogLetsTheNextOneUp() {
        let all = drinks("A", "B", "C", "D")
        all[1].isInQuickLog = false
        XCTAssertEqual(stars(all), ["1A", "2C", "3D"])
        XCTAssertNil(DrinkStars.number(of: all[1], in: all), "hidden drinks are never stars")
    }

    func testFewerThanThreeDrinksMeansFewerStars() {
        XCTAssertEqual(stars(drinks("A", "B")), ["1A", "2B"])
        XCTAssertEqual(stars([]), [])
    }

    func testWidgetDrinksAreTheStarsInOrder() {
        let all = drinks("A", "B", "C", "D")
        XCTAssertEqual(DrinkStars.widgetDrinks(all).map(\.name), ["A", "B", "C"])
        QuickLogRules.reorder(QuickLogRules.moved(all[3], toSlot: 0, in: QuickLogRules.visible(all)), in: all)
        XCTAssertEqual(DrinkStars.widgetDrinks(all).map(\.name), ["D", "A", "B"])
    }

    // MARK: One-time move from the old numbered stars

    func testOldStarsMoveToTheTopInStarOrder() {
        let all = drinks("A", "B", "C", "D", "E", "F", "G", "H")
        all[7].starNumber = 2
        all[4].starNumber = 1
        XCTAssertTrue(DrinkStars.migrateToPositions(all))
        XCTAssertEqual(quickLog(all), ["E", "H", "A", "B", "C", "D", "F", "G"], "the others keep their order")
        XCTAssertEqual(stars(all), ["1E", "2H", "3A"])
        XCTAssertTrue(all.allSatisfy { $0.starNumber == nil && !$0.isFavourite })
    }

    func testHiddenOldStarComesBackToTheQuickLog() {
        let all = drinks("A", "B", "C")
        all[2].isInQuickLog = false
        all[2].starNumber = 1
        DrinkStars.migrateToPositions(all)
        XCTAssertEqual(quickLog(all), ["C", "A", "B"])
    }

    func testFullQuickLogHidesItsLastNonStar() {
        let all = (0..<13).map { DrinkPreset(name: "D\($0)", category: .water, volumeML: 250, sortOrder: $0) }
        all[12].isInQuickLog = false
        all[12].starNumber = 1
        DrinkStars.migrateToPositions(all)
        XCTAssertEqual(QuickLogRules.visible(all).count, QuickLogRules.maxItems)
        XCTAssertEqual(quickLog(all).first, "D12")
        XCTAssertFalse(all[11].isInQuickLog, "made room")
    }

    func testOldFavouritesFillFreeStarsAfterNumberedOnes() {
        let all = drinks("A", "B", "C", "D", "E")
        all[3].starNumber = 1
        [all[1], all[2], all[4]].forEach { $0.isFavourite = true }
        DrinkStars.migrateToPositions(all)
        XCTAssertEqual(stars(all), ["1D", "2B", "3C"])
        XCTAssertEqual(quickLog(all), ["D", "B", "C", "A", "E"], "a fourth favourite just stays where it was")
    }

    func testMigrationRunsOnlyOnce() {
        let all = drinks("A", "B", "C")
        all[2].starNumber = 1
        XCTAssertTrue(DrinkStars.migrateToPositions(all))
        QuickLogRules.reorder(QuickLogRules.moved(all[2], toSlot: 2, in: QuickLogRules.visible(all)), in: all)
        XCTAssertFalse(DrinkStars.migrateToPositions(all))
        XCTAssertEqual(quickLog(all), ["A", "B", "C"], "the user's later order stays")
    }

    func testNothingToMoveChangesNothing() {
        let all = drinks("A", "B", "C")
        XCTAssertFalse(DrinkStars.migrateToPositions(all))
        XCTAssertEqual(quickLog(all), ["A", "B", "C"])
    }
}
