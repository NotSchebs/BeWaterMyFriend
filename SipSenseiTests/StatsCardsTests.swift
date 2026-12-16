import XCTest
@testable import SipSensei

@MainActor
final class StatsCardsTests: XCTestCase {
    /// The 12 cards of the overhaul (11 Nov 2026); never more than 15.
    func testTheCardSet() {
        XCTAssertEqual(StatsCard.allCases.count, 12)
        XCTAssertLessThanOrEqual(StatsCard.allCases.count, 15)
        XCTAssertEqual(StatsCard.allCases.filter(\.isPremium), [.compare, .money, .sleep])
        XCTAssertFalse(StatsCard.workouts.isPremium, "Training & weather is free (user, 16 Dec 2026)")
        XCTAssertFalse(StatsCard.caffeineLeft.isPremium, "the caffeine curve stays free")
    }

    func testDefaultShowsFourCards() {
        let layout = StatsLayout(stored: "")
        XCTAssertEqual(layout.visible, [.daily, .drinkTypes, .caffeine, .habits])
        XCTAssertEqual(layout.hidden, Set(StatsCard.allCases).subtracting([.daily, .drinkTypes, .caffeine, .habits]))
    }

    func testRoundTripKeepsOrderAndHidden() {
        var layout = StatsLayout(stored: "")
        layout.toggle(.alcohol)
        layout.toggle(.daily)
        let reloaded = StatsLayout(stored: layout.stored)
        XCTAssertEqual(reloaded, layout)
        XCTAssertEqual(reloaded.visible, [.drinkTypes, .caffeine, .habits, .alcohol])
    }

    func testUnknownKeysAreDroppedAndMissingCardsAddedHidden() {
        let layout = StatsLayout(stored: "alcohol,-daily,sparkles,weekday,drinkTypes,caffeine,-weekly")
        XCTAssertEqual(Array(layout.order.prefix(5)), [.alcohol, .daily, .weekday, .drinkTypes, .caffeine])
        XCTAssertEqual(layout.visible, [.alcohol, .weekday, .drinkTypes, .caffeine])
        XCTAssertTrue(layout.hidden.contains(.money), "a card added later starts hidden")
    }

    /// Old cards were merged (11 Nov 2026): a shown old card shows its new home, in its place.
    func testRetiredCardsShowTheirNewHome() {
        let layout = StatsLayout(stored: "daily,firstLast,-pace,-timeOfDay,lastCaffeine,-caffeine,custom,year,belt,temperature,-workouts")
        XCTAssertEqual(layout.visible, [.daily, .timeOfDay, .caffeine, .compare, .workouts])
        XCTAssertEqual(StatsLayout(stored: "-timeOfDay,firstLast").visible, [.timeOfDay], "any shown old card shows it")
        XCTAssertEqual(StatsLayout(stored: "-alcoholFree,-alcohol").visible, [], "hidden stays hidden")
        XCTAssertEqual(StatsLayout(stored: "alcoholFree").visible, [.alcohol])
        XCTAssertEqual(StatsLayout(stored: "weekend,waterShare,drinkCount,nutrients,goalChanges").visible,
                       [.weekday, .drinkTypes, .compare, .workouts])
        XCTAssertEqual(StatsLayout(stored: "streak,bestDay,calendar,weekly").visible, [], "removed cards are gone")
    }

    func testMoveReordersOnlyTheShownCards() {
        var layout = StatsLayout(stored: "")
        layout.show(.alcohol)
        XCTAssertEqual(layout.visible, [.daily, .drinkTypes, .caffeine, .habits, .alcohol], "a shown card goes to the end")
        layout.move(fromOffsets: IndexSet(integer: 4), toOffset: 0)
        XCTAssertEqual(layout.visible, [.alcohol, .daily, .drinkTypes, .caffeine, .habits])
        XCTAssertEqual(StatsLayout(stored: layout.stored).visible, layout.visible)
        layout.hide(.daily)
        XCTAssertEqual(layout.visible, [.alcohol, .drinkTypes, .caffeine, .habits])
        XCTAssertEqual(layout.addable.first, .daily, "the tray lists the hidden cards")
    }
}
