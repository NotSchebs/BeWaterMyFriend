import SwiftData
import XCTest
@testable import SipSensei

@MainActor
final class WidgetDataTests: XCTestCase {
    private func drink(_ name: String = "Water", _ category: DrinkCategory = .water, ml: Double = 250, at time: Date,
                       caffeinePer100: Double? = nil, alcohol: Double? = nil) -> WidgetDrink {
        var nutrients = Nutrients()
        nutrients.caffeineMg = caffeinePer100
        return WidgetDrink(name: name, categoryRaw: category.rawValue, volumeML: ml, alcoholPercent: alcohol,
                           nutrients: nutrients, timestamp: time)
    }

    private func snapshot(_ recent: [WidgetDrink], goal: Double = 2000) -> WidgetSnapshot {
        WidgetSnapshot(goalML: goal, dayEndMinutes: 0, beltRaw: Belt.blue.rawValue, prestige: 1, palette: .dojo,
                       recent: recent, quickDrinks: [])
    }

    private func freshDefaults() -> UserDefaults {
        let name = "WidgetDataTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    private let now = date(2026, 10, 31, 15, 0)

    func testStateUsesTodaysDrinksAndCountsDrinksLoggedFromTheWidget() {
        let old = drink(ml: 999, at: date(2026, 10, 30, 12))
        let today = drink(ml: 500, at: date(2026, 10, 31, 9))
        let pending = drink(ml: 250, at: date(2026, 10, 31, 14, 59))
        let state = WidgetState.make(snapshot: snapshot([old, today]), pending: [pending], now: now, calendar: zurich)
        XCTAssertEqual(state.ml, 750, accuracy: 0.001)
        XCTAssertEqual(state.progress, 0.375, accuracy: 0.001)
        XCTAssertEqual(state.belt, .blue)
        XCTAssertEqual(state.prestige, 1)
    }

    func testMoodComesFromTheDrinksAndTheWidgetKnowsWhenItChanges() throws {
        let coffee = drink("Coffee", .coffee, at: date(2026, 10, 31, 14), caffeinePer100: 40)
        let state = WidgetState.make(snapshot: snapshot([coffee]), pending: [], now: now, calendar: zurich)
        XCTAssertEqual(state.mood, .hyper)
        XCTAssertEqual(state.nextChange, date(2026, 10, 31, 17), "the caffeine wears off")
        XCTAssertEqual(state.message, CompanionLines.todayMessage(mood: .hyper, progress: state.progress))

        // Yesterday evening's beer still counts for the mood, not for today's amount.
        let beer = drink("Beer", .beer, ml: 500, at: date(2026, 10, 30, 23, 30), alcohol: 5)
        let night = WidgetState.make(snapshot: snapshot([beer]), pending: [], now: date(2026, 10, 31, 0, 30), calendar: zurich)
        XCTAssertEqual(night.mood, .tipsy)
        XCTAssertEqual(night.ml, 0)
    }

    func testPictureGoesOutOfDateAtTheEndOfTheDay() {
        let state = WidgetState.make(snapshot: snapshot([]), pending: [], now: now, calendar: zurich)
        XCTAssertEqual(state.nextChange, date(2026, 11, 1, 0, 0))
    }

    func testWithoutASnapshotTheWidgetAsksToOpenTheApp() {
        let state = WidgetState.make(snapshot: nil, pending: [], now: now, calendar: zurich)
        XCTAssertEqual(state.message, "Open the app once to start.")
        XCTAssertEqual(state.ml, 0)
    }

    func testStoreKeepsSnapshotAndPendingAndForgetsOnlyWhatItIsTold() throws {
        let defaults = freshDefaults()
        XCTAssertNil(WidgetStore.snapshot(in: defaults))
        WidgetStore.save(snapshot([drink(at: now)]), in: defaults)
        XCTAssertEqual(WidgetStore.snapshot(in: defaults)?.recent.count, 1)

        let a = drink("A", at: now), b = drink("B", at: now)
        WidgetStore.addPending(a, in: defaults)
        WidgetStore.addPending(b, in: defaults)
        XCTAssertEqual(WidgetStore.pending(in: defaults).map(\.name), ["A", "B"])
        WidgetStore.removePending(ids: [a.id], in: defaults)
        XCTAssertEqual(WidgetStore.pending(in: defaults).map(\.name), ["B"])
    }

    func testDrainingTurnsNotesIntoRealDrinksOnce() throws {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let defaults = freshDefaults()
        WidgetStore.addPending(drink("Espresso", .coffee, ml: 30, at: date(2026, 10, 31, 14, 12), caffeinePer100: 210), in: defaults)

        WidgetBridge.drainPending(context: context, store: defaults)
        WidgetBridge.drainPending(context: context, store: defaults)

        let entries = try context.fetch(FetchDescriptor<DrinkEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.name, "Espresso")
        XCTAssertEqual(entries.first?.timestamp, date(2026, 10, 31, 14, 12), "when it was tapped, not when the app opened")
        XCTAssertEqual(try XCTUnwrap(entries.first).caffeineMg, 63, accuracy: 0.001)
        XCTAssertTrue(WidgetStore.pending(in: defaults).isEmpty)
    }

    func testSnapshotHasStarsInOrderAndOnlyRecentDrinks() throws {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        context.insert(DrinkPreset(name: "Second", category: .water, volumeML: 500, sortOrder: 1))
        context.insert(DrinkPreset(name: "First", category: .coffee, volumeML: 30, sortOrder: 0))
        context.insert(DrinkPreset(name: "Third", category: .tea, volumeML: 250, sortOrder: 2))
        context.insert(DrinkPreset(name: "Fourth", category: .tea, volumeML: 250, sortOrder: 3))
        context.insert(DrinkEntry(timestamp: .now.addingTimeInterval(-60), name: "New", category: .water, volumeML: 250))
        context.insert(DrinkEntry(timestamp: .now.addingTimeInterval(-5 * 86400), name: "Old", category: .water, volumeML: 250))
        try context.save()

        let snapshot = WidgetBridge.makeSnapshot(context: context, defaults: freshDefaults())
        XCTAssertEqual(snapshot.quickDrinks.map(\.name), ["First", "Second", "Third"], "the Quick log's top three")
        XCTAssertEqual(snapshot.quickDrinks.map(\.starNumber), [1, 2, 3])
        XCTAssertEqual(snapshot.recent.map(\.name), ["New"])
    }

    /// The widgets' App Group must never move the drink database.
    /// Database version 3 (11 Nov): a star tapped on a widget keeps its preset's
    /// price, like a tap in the Quick log, so the Money card counts it (13 Nov).
    func testAWidgetTapKeepsThePresetsPrice() {
        let coffee = DrinkPreset(name: "Coffee to go", category: .coffee, volumeML: 300)
        coffee.price = 4.5
        let tapped = WidgetDrink(preset: coffee, now: date(2026, 11, 13, 9))
        XCTAssertEqual(tapped.makeEntry().price, 4.5)
        XCTAssertEqual(WidgetDrink(entry: tapped.makeEntry()).price, 4.5, "kept in the snapshot too")
    }

    /// Notes and snapshots written before prices existed still open.
    func testOldWidgetNotesWithoutAPriceStillDecode() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Water","categoryRaw":"water","volumeML":250,"nutrients":{},"timestamp":0}"#
        let drink = try JSONDecoder().decode(WidgetDrink.self, from: Data(old.utf8))
        XCTAssertNil(drink.price)
        XCTAssertNil(drink.makeEntry().price)
    }

    func testDatabaseStaysInTheAppsOwnFolder() {
        let url = DrinkDatabase.storeConfiguration.url
        XCTAssertEqual(url.lastPathComponent, "default.store")
        XCTAssertTrue(url.path.contains("/Library/Application Support/"), url.path)
        XCTAssertFalse(url.path.contains("/AppGroup/"), url.path)
    }

    func testPublishingOnlyCountsRealChanges() {
        let a = snapshot([drink(at: now)])
        var b = a
        b.recent = a.recent.map { var d = $0; d.id = UUID(); return d }
        XCTAssertTrue(WidgetBridge.isSame(a, b), "a new id alone isn't a change")
        b.goalML = 2500
        XCTAssertFalse(WidgetBridge.isSame(a, b))
        XCTAssertFalse(WidgetBridge.isSame(a, nil))
    }

    // MARK: Premium widgets (1.5)

    func testCaffeineCurveIsReadAtTheStepBefore() {
        let start = date(2026, 12, 18, 0, 0)
        let curve = WidgetCaffeine(start: start, mg: [0, 10, 20], bedtime: start.addingTimeInterval(30 * 60), latestCoffee: nil)
        XCTAssertEqual(curve.mg(at: start.addingTimeInterval(20 * 60)), 10, "between steps: the one before")
        XCTAssertEqual(curve.mg(at: start.addingTimeInterval(-60)), 0)
        XCTAssertEqual(curve.mg(at: start.addingTimeInterval(5 * 3600)), 20, "after the end: the last")
        XCTAssertEqual(curve.atBedtime, 20)
        XCTAssertEqual(curve.end, start.addingTimeInterval(30 * 60))
    }

    func testWeekUsesTodaysLiveAmountAndTurnsOver() {
        let monday = date(2026, 12, 14)
        let days = (0..<7).map { WidgetDay(day: zurich.date(byAdding: .day, value: $0, to: monday)!, ml: $0 < 4 ? 1500 : nil, goalML: 2000) }
        let thursday = date(2026, 12, 17)
        let week = WidgetState.week(days, today: thursday, todayML: 1800, goalML: 2100, calendar: zurich)
        XCTAssertEqual(week.map(\.ml), [1500, 1500, 1500, 1800, nil, nil, nil], "today live (widget taps count)")
        XCTAssertEqual(week[3].goalML, 2100, "today's goal is the live one")

        let nextTuesday = date(2026, 12, 22)
        let next = WidgetState.week(days, today: nextTuesday, todayML: 300, goalML: 2000, calendar: zurich)
        XCTAssertEqual(next.first?.day, date(2026, 12, 21), "a new week once the old one is over")
        XCTAssertEqual(next.map(\.ml), [nil, 300, nil, nil, nil, nil, nil], "unknown days stay no data")
        XCTAssertTrue(WidgetState.week([], today: thursday, todayML: 1, goalML: 2000, calendar: zurich).isEmpty)
    }

    func testSnapshotCarriesWeekCaffeineAndIsStable() throws {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        var coffee = Nutrients()
        coffee.caffeineMg = 50
        context.insert(DrinkEntry(timestamp: .now.addingTimeInterval(-3600), name: "Coffee", category: .coffee, volumeML: 200,
                                  nutrientsPer100ml: coffee))
        try context.save()
        let defaults = freshDefaults()
        let first = WidgetBridge.makeSnapshot(context: context, defaults: defaults)
        XCTAssertEqual(first.week?.count, 7)
        XCTAssertEqual(first.week?.compactMap(\.ml).count, 1, "only today has drinks")
        let caffeine = try XCTUnwrap(first.caffeine)
        XCTAssertGreaterThan(caffeine.mg(at: .now), 50, "the 100 mg coffee an hour ago")
        XCTAssertEqual(first.premium, PremiumAccess.isUnlocked(.stats))
        let again = WidgetBridge.makeSnapshot(context: context, defaults: defaults, now: .now.addingTimeInterval(60))
        XCTAssertTrue(WidgetBridge.isSame(first, again), "publishing a minute later doesn't reload the widgets")
    }

    func testGallerySampleIsUnlockedAndOnlyFillsDaysSoFar() {
        let sample = WidgetState.premiumSample(now: date(2026, 12, 17, 13), calendar: zurich)
        XCTAssertTrue(sample.premium)
        XCTAssertEqual(sample.week.count, 7)
        XCTAssertNil(sample.week.last?.ml, "no amounts after today")
        XCTAssertNotNil(sample.caffeine?.latestCoffee)
    }
}
