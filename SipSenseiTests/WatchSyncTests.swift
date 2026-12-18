import XCTest
@testable import SipSensei

/// Phone ↔ watch (18 Dec 2026): what's sent, what the watch keeps, the 3-second Undo.
@MainActor
final class WatchSyncTests: XCTestCase {
    private func note(at time: Date) -> WidgetDrink {
        WidgetDrink(name: "Glass of water", categoryRaw: DrinkCategory.water.rawValue, volumeML: 250,
                    nutrients: Nutrients(), timestamp: time)
    }

    func testContextRoundTrips() throws {
        let snapshot = WidgetSnapshot(goalML: 2000, dayEndMinutes: 0, beltRaw: 1, prestige: 0, recent: [], quickDrinks: [])
        let context = WatchSync.Context(snapshot: snapshot, applied: [UUID()])
        XCTAssertEqual(WatchSync.context(from: WatchSync.message(context)), context)
        XCTAssertNil(WatchSync.context(from: ["other": 1]))
    }

    func testNoteRoundTripsKeepingItsIdAndTime() throws {
        let tapped = note(at: date(2026, 12, 18, 9, 30))
        let received = try XCTUnwrap(WatchSync.note(from: WatchSync.message(tapped)))
        XCTAssertEqual(received.id, tapped.id)
        XCTAssertEqual(received.timestamp, tapped.timestamp, "the drink keeps the time of the tap")
    }

    func testWatchForgetsNotesOnceThePhoneSavedThem() {
        let a = note(at: .now), b = note(at: .now)
        XCTAssertEqual(WatchSync.stillPending([a, b], applied: [a.id]).map(\.id), [b.id])
    }

    func testPhoneRemembersALimitedListWithoutTwins() {
        let first = UUID()
        var list = WatchSync.remember([first], in: [])
        list = WatchSync.remember([first], in: list)
        XCTAssertEqual(list, [first])
        list = WatchSync.remember((0..<60).map { _ in UUID() }, in: list)
        XCTAssertEqual(list.count, WatchSync.appliedLimit)
        XCTAssertFalse(list.contains(first), "the oldest go first")
    }

    func testNotesWaitForTheUndoAndGoOnce() {
        let now = date(2026, 12, 18, 9, 0).addingTimeInterval(10)
        let fresh = note(at: now.addingTimeInterval(-1)), old = note(at: now.addingTimeInterval(-3)), sent = note(at: now.addingTimeInterval(-9))
        XCTAssertEqual(WatchSync.readyToSend([fresh, old, sent], sent: [sent.id], now: now).map(\.id), [old.id])
    }
}
