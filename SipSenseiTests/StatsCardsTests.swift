import XCTest
@testable import SipSensei

@MainActor
final class StatsCardsTests: XCTestCase {
    func testDefaultShowsOnlyThreeCards() {
        let layout = StatsLayout(stored: "")
        XCTAssertEqual(layout.visible, [.daily, .weekday, .drinkTypes])
        XCTAssertEqual(layout.hidden, [.weekly, .caffeine, .alcohol, .bestDay])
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
        XCTAssertEqual(layout.order, [.alcohol, .daily, .weekday, .drinkTypes, .caffeine, .weekly, .bestDay])
        XCTAssertEqual(layout.visible, [.alcohol, .weekday, .drinkTypes, .caffeine])
        XCTAssertTrue(layout.hidden.contains(.bestDay), "a card added later starts hidden")
    }

    func testVisibleChartsForTheDrop() {
        let layout = StatsLayout(stored: "")
        XCTAssertEqual(layout.dropCharts, [.daily, .weekday])
    }
}
