import SwiftData
import XCTest
@testable import SipSensei

/// Settings added on 6 Nov 2026: delete all data, CSV export, start of week.
@MainActor
final class SettingsAdditionsTests: XCTestCase {
    private let suite = "SettingsAdditionsTests"
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: Delete all data

    private func filledContext() throws -> ModelContext {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.insert(DrinkEntry(name: "Water", category: .water, volumeML: 250))
        context.insert(DrinkPreset(name: "Mine", category: .coffee, volumeML: 40, sortOrder: 0))
        context.insert(DayGoal(dayKey: "2026-11-06", goalML: 2000, isEstimate: false))
        try context.save()
        return context
    }

    func testDeleteAllRemovesDrinksPresetsGoalsAndSettings() throws {
        let context = try filledContext()
        defaults.set(3000.0, forKey: SettingsKey.dailyGoalML)
        defaults.set(5, forKey: SettingsKey.prestigeLevel)
        defaults.set(true, forKey: SettingsKey.tutorialSeen)
        defaults.set(true, forKey: SettingsKey.didSeedPresets)
        let widgets = UserDefaults(suiteName: suite + ".widgets")!
        WidgetStore.addPending(WidgetDrink(name: "Glass", categoryRaw: "water", volumeML: 250, nutrients: Nutrients(),
                                           timestamp: .now), in: widgets)

        try DataWipe.deleteAll(context: context, defaults: defaults, domain: suite, widgetStore: widgets)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DrinkEntry>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DayGoal>()), 0)
        XCTAssertNil(defaults.object(forKey: SettingsKey.dailyGoalML))
        XCTAssertNil(defaults.object(forKey: SettingsKey.prestigeLevel), "belts and progress go too")
        XCTAssertTrue(WidgetStore.pending(in: widgets).isEmpty)
        // Starts again like a new install: default presets come back, the tutorial shows.
        let presets = try context.fetch(FetchDescriptor<DrinkPreset>())
        XCTAssertFalse(presets.contains { $0.name == "Mine" })
        XCTAssertEqual(presets.count, DefaultPresets.make().count)
        XCTAssertFalse(defaults.bool(forKey: SettingsKey.tutorialSeen))
        XCTAssertTrue(defaults.bool(forKey: SettingsKey.firstLaunchChecked))
        widgets.removePersistentDomain(forName: suite + ".widgets")
    }

    // MARK: Start of week

    func testWeekStartFollowsTheRegionUntilChosen() {
        var us = Calendar(identifier: .gregorian); us.locale = Locale(identifier: "en_US")
        var ch = Calendar(identifier: .gregorian); ch.locale = Locale(identifier: "de_CH")
        XCTAssertEqual(WeekStart.regionDefault(us), .sunday)
        XCTAssertEqual(WeekStart.regionDefault(ch), .monday)
        XCTAssertEqual(WeekStart.calendar(raw: nil, base: us).firstWeekday, 1)
        XCTAssertEqual(WeekStart.calendar(raw: nil, base: ch).firstWeekday, 2)
        XCTAssertEqual(WeekStart.calendar(raw: "monday", base: us).firstWeekday, 2)
        XCTAssertEqual(WeekStart.calendar(raw: "sunday", base: ch).firstWeekday, 1)
    }

    func testDayBoundaryUsesTheChosenWeekStart() {
        defaults.set("sunday", forKey: SettingsKey.weekStart)
        XCTAssertEqual(DayBoundary.current(defaults: defaults).calendar.firstWeekday, 1)
        defaults.set("monday", forKey: SettingsKey.weekStart)
        XCTAssertEqual(DayBoundary.current(defaults: defaults).calendar.firstWeekday, 2)
    }

    func testWeekdayChartStartsOnTheChosenDay() {
        var calendar = zurich
        calendar.firstWeekday = 1
        let days = (0..<7).map { offset in
            DayPoint(day: zurich.date(byAdding: .day, value: offset, to: date(2026, 11, 2))!, ml: 1000, caffeineMg: 0,
                     standardDrinks: 0, goalML: 2000, goalReached: false)
        }
        XCTAssertEqual(StatsCalculator.weekdays(days, calendar: calendar).first?.weekday, 1, "Sunday first")
        calendar.firstWeekday = 2
        XCTAssertEqual(StatsCalculator.weekdays(days, calendar: calendar).first?.weekday, 2, "Monday first")
    }

    // MARK: CSV export

    func testCSVHasOneRowPerDrinkWithAllColumns() {
        var coffee = Nutrients()
        coffee.caffeineMg = 200  // per 100 ml → 80 mg in 40 ml
        let entries = [
            DrinkEntry(timestamp: date(2026, 11, 6, 8, 5), name: "Espresso", category: .coffee, volumeML: 40, nutrientsPer100ml: coffee),
            DrinkEntry(timestamp: date(2026, 11, 5, 19, 30), name: "Beer, \"lager\"", category: .beer, volumeML: 330, alcoholPercent: 5),
        ]
        entries[0].price = 3.8
        let lines = DrinkCSV.make(entries: entries, calendar: zurich).split(separator: "\r\n").map(String.init)
        XCTAssertEqual(lines.count, 3)
        XCTAssertEqual(lines[0], "Date,Time,Drink,Category,Amount (ml),Caffeine (mg),Alcohol (std. drinks),Price")
        XCTAssertEqual(lines[1], "2026-11-05,19:30,\"Beer, \"\"lager\"\"\",Beer,330,0,1.3,", "oldest first; commas and quotes escaped")
        XCTAssertEqual(lines[2], "2026-11-06,08:05,Espresso,Coffee,40,80,0,3.80")
    }

    func testPremiumIsUnlockedWhileNotOnSale() {
        XCTAssertFalse(PremiumAccess.onSale, "turn on only with the Stats widget (docs/roadmap/Roadmap.md)")
        // The debug "Premium: test store" switch may be on in this simulator; without it all is unlocked.
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: SettingsKey.premiumTestStore)
        defaults.set(false, forKey: SettingsKey.premiumTestStore)
        defer { defaults.set(saved, forKey: SettingsKey.premiumTestStore) }
        XCTAssertTrue(PremiumAccess.isUnlocked(.stats))
    }
}
