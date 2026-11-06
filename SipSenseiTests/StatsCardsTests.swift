import XCTest
@testable import SipSensei

@MainActor
final class StatsCardsTests: XCTestCase {
    func testDefaultShowsOnlyThreeCards() {
        let layout = StatsLayout(stored: "")
        XCTAssertEqual(layout.visible, [.daily, .weekday, .drinkTypes])
        XCTAssertEqual(layout.hidden, Set(StatsCard.allCases).subtracting([.daily, .weekday, .drinkTypes]))
    }

    func testRoundTripKeepsOrderAndHidden() {
        var layout = StatsLayout(stored: "")
        layout.toggle(.caffeine)
        layout.toggle(.daily)
        let reloaded = StatsLayout(stored: layout.stored)
        XCTAssertEqual(reloaded, layout)
        XCTAssertEqual(reloaded.visible, [.weekday, .drinkTypes, .caffeine])
    }

    func testUnknownKeysAreDroppedAndMissingCardsAddedHidden() {
        // An old or newer version stored something we don't know, and lacks "bestDay".
        let layout = StatsLayout(stored: "alcohol,-daily,sparkles,weekday,drinkTypes,caffeine,-weekly")
        XCTAssertEqual(Array(layout.order.prefix(7)), [.alcohol, .daily, .weekday, .drinkTypes, .caffeine, .weekly, .bestDay])
        XCTAssertEqual(layout.visible, [.alcohol, .weekday, .drinkTypes, .caffeine])
        XCTAssertTrue(layout.hidden.contains(.bestDay), "a card added later starts hidden")
    }

    func testVisibleChartsForTheDrop() {
        let layout = StatsLayout(stored: "")
        XCTAssertEqual(layout.dropCharts, [.daily, .weekday])
    }

    func testMoveReordersOnlyTheShownCards() {
        var layout = StatsLayout(stored: "")
        layout.show(.caffeine)
        XCTAssertEqual(layout.visible, [.daily, .weekday, .drinkTypes, .caffeine], "a shown card goes to the end")
        layout.move(fromOffsets: IndexSet(integer: 3), toOffset: 0)
        XCTAssertEqual(layout.visible, [.caffeine, .daily, .weekday, .drinkTypes])
        XCTAssertEqual(StatsLayout(stored: layout.stored).visible, layout.visible)
        layout.hide(.daily)
        XCTAssertEqual(layout.visible, [.caffeine, .weekday, .drinkTypes])
        XCTAssertEqual(layout.addable.first, .daily, "the tray lists the hidden cards")
    }

    func testPremiumCardsAreMarkedButNotTheFreeOnes() {
        XCTAssertFalse(StatsCard.daily.isPremium)
        XCTAssertFalse(StatsCard.streak.isPremium)
        XCTAssertTrue(StatsCard.year.isPremium)
        XCTAssertTrue(StatsCard.caffeineLeft.isPremium)
        XCTAssertEqual(StatsCard.allCases.filter(\.isPremium).count, 9)
    }
}
