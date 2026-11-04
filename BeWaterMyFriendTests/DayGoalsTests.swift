import SwiftData
import XCTest
@testable import BeWaterMyFriend

/// A past day keeps its own goal, whatever today's goal is.
@MainActor
final class DayGoalsTests: XCTestCase {
    private var zurich: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()
    private var boundary: DayBoundary { DayBoundary(dayEndMinutes: 0, calendar: zurich) }
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DayGoalsTests")
        defaults.removePersistentDomain(forName: "DayGoalsTests")
    }

    private func date(_ day: Int, hour: Int = 0) -> Date {
        zurich.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
    }

    private func water(_ ml: Double, on day: Int) -> DrinkEntry {
        DrinkEntry(timestamp: date(day, hour: 12), name: "Water", category: .water, volumeML: ml)
    }

    private func goals(_ byDay: [Int: Double], fallback: Double = 2000) -> DayGoals {
        DayGoals(stored: Dictionary(uniqueKeysWithValues: byDay.map { (DayGoals.key(for: date($0), calendar: zurich), $1) }),
                 fallback: fallback, calendar: zurich)
    }

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        addTeardownBlock { _ = container }
        return ModelContext(container)
    }

    func testKeyIsTheDateItNamesAndSortsLikeDates() {
        XCTAssertEqual(DayGoals.key(for: date(5), calendar: zurich), "2026-10-05")
        XCTAssertLessThan(DayGoals.key(for: date(5), calendar: zurich), DayGoals.key(for: date(20), calendar: zurich))
    }

    /// The bug: a week at 2 l reaching the goal, then a 3 l workout day.
    func testTodaysHigherGoalDoesntChangePastDays() {
        let entries = [water(2000, on: 20), water(2000, on: 21), water(1000, on: 22)]
        let today = date(22)
        let goals = goals([20: 2000, 21: 2000, 22: 3000])
        let report = StatsCalculator.report(entries: entries, days: 3, goals: goals, today: today, boundary: boundary)
        XCTAssertEqual(report.points.map(\.goalReached), [true, true, false])
        XCTAssertEqual(report.points.map(\.goalML), [2000, 2000, 3000])
        XCTAssertEqual(report.goalDays, 2)
    }

    /// The other way: today's low goal must not turn a missed day into a goal day.
    func testTodaysLowerGoalDoesntRewardPastDays() {
        let days = Summaries.daily(entries: [water(1500, on: 20), water(1500, on: 21)], boundary: boundary)
        let stats = DojoProgress.stats(days: days, goals: goals([20: 2000, 21: 1000]), today: date(21), calendar: zurich)
        XCTAssertEqual(stats.goalDays, 1)
        XCTAssertEqual(stats.currentStreak, 1)
    }

    func testStreakAndArchiveUseEachDaysGoal() {
        let days = Summaries.daily(entries: [water(2000, on: 10), water(3000, on: 11), water(2000, on: 12)], boundary: boundary)
        let goals = goals([10: 2000, 11: 3000, 12: 2000], fallback: 5000)
        let archive = DojoArchive().advanced(through: date(12), days: days, goals: goals, calendar: zurich)
        XCTAssertEqual(archive.goalDays, 3)
        XCTAssertEqual(archive.bestStreak, 3)
    }

    func testMonthAndWeekCountEachDaysGoal() {
        let entries = [water(2000, on: 20), water(2000, on: 21)]
        let goals = goals([20: 2000, 21: 3000])
        let days = Summaries.daily(entries: entries, boundary: boundary)
        XCTAssertEqual(Summaries.monthly(days: days, goals: goals, calendar: zurich).first?.daysGoalReached, 1)
        let weeks = StatsCalculator.weeks(entries: entries, weeks: 1, goals: goals, today: date(21), boundary: boundary)
        XCTAssertEqual(weeks.last?.goalDays, 1)
    }

    func testEstimateForSuggestedAndManual() {
        var rules = GoalRules()
        rules.mlPerKg = 35
        let suggested = DayGoalEstimate.make(isSuggested: true, currentGoalML: 3000, weightKg: 70, workoutMinutes: 60, rules: rules)
        XCTAssertEqual(suggested.goalML, 2450, "1960 ml base + 500 ml workout, rounded; today's 3 l doesn't matter")
        XCTAssertEqual(suggested.breakdown?.weightKg, 70)
        XCTAssertNil(suggested.breakdown?.maxTempC, "past temperatures aren't known")
        let manual = DayGoalEstimate.make(isSuggested: false, currentGoalML: 2500, weightKg: 70, workoutMinutes: 60, rules: rules)
        XCTAssertEqual(manual.goalML, 2500)
        XCTAssertNil(manual.breakdown)
    }

    func testTodayFollowsTheGoalAndFinishedDaysStayFrozen() throws {
        let context = try makeContext()
        defaults.set(2000.0, forKey: SettingsKey.dailyGoalML)
        DayGoalRecorder.recordToday(context: context, defaults: defaults, now: date(20, hour: 9))
        defaults.set(3000.0, forKey: SettingsKey.dailyGoalML)
        DayGoalRecorder.recordToday(context: context, defaults: defaults, now: date(20, hour: 18))
        DayGoalRecorder.recordToday(context: context, defaults: defaults, now: date(21, hour: 9))
        defaults.set(1500.0, forKey: SettingsKey.dailyGoalML)
        DayGoalRecorder.recordToday(context: context, defaults: defaults, now: date(21, hour: 18))

        let rows = try context.fetch(FetchDescriptor<DayGoal>(sortBy: [SortDescriptor(\.dayKey)]))
        XCTAssertEqual(rows.map(\.goalML), [3000, 1500], "the last value of each day")
        XCTAssertEqual(rows.map(\.isEstimate), [false, false])
    }

    func testLiveGoalWinsForTodayAndPastDayWithoutRowDoesntUseIt() throws {
        let row = DayGoal(dayKey: DayGoals.key(for: date(20), calendar: zurich), goalML: 2000, isEstimate: false)
        let goals = DayGoals.make(rows: [row], todayGoal: 3000, today: date(21), calendar: zurich)
        XCTAssertEqual(goals.goal(for: date(20)), 2000)
        XCTAssertEqual(goals.goal(for: date(21)), 3000)
    }

    func testFilterByKeyWorksInTheDatabase() throws {
        let context = try makeContext()
        for day in ["2026-10-05", "2026-10-20", "2026-11-01"] {
            context.insert(DayGoal(dayKey: day, goalML: 2000, isEstimate: false))
        }
        try context.save()
        let cutoff = "2026-10-20"
        let found = try context.fetch(FetchDescriptor<DayGoal>(predicate: #Predicate { $0.dayKey >= cutoff }))
        XCTAssertEqual(found.map(\.dayKey).sorted(), ["2026-10-20", "2026-11-01"])
    }

    func testFillGivesOnlyDaysWithDrinksAGoalOnceAndRecountsProgress() async throws {
        let context = try makeContext()
        context.insert(water(1000, on: 18))
        context.insert(water(1000, on: 20))
        context.insert(DayGoal(dayKey: DayGoals.key(for: date(20), calendar: .current), goalML: 2750, isEstimate: false))
        try context.save()
        defaults.set(2500.0, forKey: SettingsKey.dailyGoalML)
        defaults.set(Data([1]), forKey: SettingsKey.dojoArchive)

        await DayGoalRecorder.fillMissing(context: context, defaults: defaults, now: date(22, hour: 9))
        let rows = try context.fetch(FetchDescriptor<DayGoal>(sortBy: [SortDescriptor(\.dayKey)]))
        XCTAssertEqual(rows.map(\.goalML), [2500, 2750], "the recorded day isn't overwritten")
        XCTAssertEqual(rows.map(\.isEstimate), [true, false])
        XCTAssertNil(defaults.data(forKey: SettingsKey.dojoArchive), "goal days are counted again")
        XCTAssertNotNil(defaults.object(forKey: SettingsKey.dayGoalsFilledUntil))

        defaults.set(Data([1]), forKey: SettingsKey.dojoArchive)
        await DayGoalRecorder.fillMissing(context: context, defaults: defaults, now: date(22, hour: 10))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DayGoal>()), 2)
        XCTAssertNotNil(defaults.data(forKey: SettingsKey.dojoArchive), "nothing new, nothing recounted")
    }

    func testBackupCarriesDayGoalsAndKeepsThoseAlreadyOnThePhone() throws {
        let context = try makeContext()
        let row = DayGoal(dayKey: "2026-10-20", goalML: 2750, isEstimate: true)
        row.weightKg = 72
        row.workoutMinutes = 45
        row.maxTempC = 31
        context.insert(row)
        try context.save()
        let file = try Backup.make(context: context, defaults: defaults)
        XCTAssertEqual(file.dayGoals?.first?.maxTempC, 31)

        let decoded = try JSONDecoder.backup(JSONEncoder.backup(file))
        let newPhone = try makeContext()
        newPhone.insert(DayGoal(dayKey: "2026-10-20", goalML: 9000, isEstimate: false))
        newPhone.insert(DayGoal(dayKey: "2026-10-21", goalML: 3000, isEstimate: false))
        try newPhone.save()
        var withExtra = decoded
        withExtra.dayGoals?.append(.init(dayKey: "2026-10-19", goalML: 2100, isEstimate: true, weightKg: 72))
        _ = try Backup.restore(withExtra, into: newPhone, defaults: defaults)

        let rows = try newPhone.fetch(FetchDescriptor<DayGoal>(sortBy: [SortDescriptor(\.dayKey)]))
        XCTAssertEqual(rows.map(\.goalML), [2100, 9000, 3000])
        XCTAssertEqual(rows.first?.weightKg, 72)
    }

    func testOldBackupWithoutDayGoalsStillImports() throws {
        let json = #"{"version":1,"exportedAt":0,"drinks":[],"presets":[],"settings":{}}"#
        let file = try JSONDecoder().decode(BackupFile.self, from: Data(json.utf8))
        XCTAssertNil(file.dayGoals)
        XCTAssertNoThrow(try Backup.restore(file, into: makeContext(), defaults: defaults))
    }
}

private extension JSONEncoder {
    static func backup(_ file: BackupFile) throws -> Data { try JSONEncoder().encode(file) }
}

private extension JSONDecoder {
    static func backup(_ data: Data) throws -> BackupFile { try JSONDecoder().decode(BackupFile.self, from: data) }
}
