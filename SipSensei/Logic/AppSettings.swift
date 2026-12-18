import Foundation

/// UserDefaults keys and defaults for `@AppStorage`.
enum SettingsKey {
    static let dailyGoalML = "dailyGoalML"
    /// `ChallengeLog` as JSON (18 Dec 2026).
    static let challenges = "challenges"
    /// Monthly report (1.6): the last month announced ("2026-11"), and the share switches.
    static let monthlyReportSeen = "monthlyReportSeen"
    /// A Premium app icon set aside while Premium is locked, put back once it's unlocked again (1.7).
    static let lockedAppIcon = "lockedAppIcon"
    static let reportIncludesAlcohol = "reportIncludesAlcohol"
    static let reportIncludesMoney = "reportIncludesMoney"
    static let dayEndMinutes = "dayEndMinutes"
    static let didSeedPresets = "didSeedPresets"
    static let dojoBestGoalDays = "dojoBestGoalDays"
    static let dojoBelt = "dojoBelt"
    static let prestigeLevel = "prestigeLevel"
    /// Total goal days at the last prestige; ranks count from here.
    static let prestigeBaseGoalDays = "prestigeBaseGoalDays"
    /// Encoded `DojoArchive`.
    static let dojoArchive = "dojoArchive"
    static let healthSyncEnabled = "healthSyncEnabled"
    static let healthWriteDelay = "healthWriteDelay"
    static let appearance = "appearance"
    static let remindersEnabled = "remindersEnabled"
    static let reminderStartMinutes = "reminderStartMinutes"
    static let reminderEndMinutes = "reminderEndMinutes"
    static let reminderIntervalMinutes = "reminderIntervalMinutes"
    static let reminderSkipOnTrack = "reminderSkipOnTrack"
    static let reminderSmart = "reminderSmart"
    static let goalMode = "goalMode"  // "manual" or "suggested"
    static let weightFromHealth = "weightFromHealth"
    static let manualWeightKg = "manualWeightKg"
    static let goalMlPerKg = "goalMlPerKg"
    static let useWorkouts = "useWorkouts"
    /// New key names since the 4 Nov formula, so values saved for the old
    /// formula (e.g. 1000 ml per hour) don't carry over.
    static let workoutMlPerHour = "workoutMlPerHour2"
    static let useWeather = "useWeather"
    static let heatThresholdC = "heatThresholdC"
    static let heatExtraML = "heatExtraML2"
    static let heatMaxExtraML = "heatMaxExtraML2"
    static let coldThresholdC = "coldThresholdC"
    static let coldExtraML = "coldExtraML"
    static let temperatureUnit = "temperatureUnit"
    /// `VolumeUnit` raw value. Missing = the region's unit.
    static let volumeUnit = "volumeUnit"
    static let goalBreakdown = "goalBreakdown"
    /// Automatic backups (AutoBackup). Only for this phone, so not in backups.
    static let autoBackupEnabled = "autoBackupEnabled"
    static let autoBackupBookmark = "autoBackupBookmark"
    static let autoBackupFolderName = "autoBackupFolderName"
    static let autoBackupLastSuccess = "autoBackupLastSuccess"
    static let autoBackupError = "autoBackupError"
    /// The drop's notes on drinking a lot quickly or far past the goal (default on).
    static let paceNotes = "paceNotes"
    /// Days before this are done for `DayGoalRecorder.fillMissing`.
    static let dayGoalsFilledUntil = "dayGoalsFilledUntil"
    static let selectedPalette = "selectedPalette"
    /// Encoded [DrinkPalette], as text so backups can carry it.
    static let customPalettes = "customPalettes"
    /// Stats cards: order and hidden ones (`StatsLayout`).
    static let statsCards = "statsCards"
    /// Stats Month view: true = the calendar month so far, false = the last 30 days.
    static let statsCalendarMonth = "statsCalendarMonth"
    /// `HabitRules` as JSON text (Habits card).
    static let habits = "habits"
    /// `CaffeineSpeed` raw value. Missing = average (5 h).
    static let caffeineSpeed = "caffeineSpeed"
    /// Bedtime in minutes after midnight, for the caffeine curve. Missing = 23:00.
    static let bedtimeMinutes = "bedtimeMinutes"
    /// Read sleep from Apple Health (asks for permission when turned on). Not in backups.
    static let useHealthSleep = "useHealthSleep"
    /// ISO currency code for prices. Missing = the region's currency.
    static let currencyCode = "currencyCode"
    /// Usual spend on drinks per week, for "saved vs. your usual". 0 = not set.
    static let usualWeeklySpend = "usualWeeklySpend"
    /// The gentle monthly budget on the Money page (0 = none; 18 Dec 2026).
    static let monthlyBudget = "monthlyBudget"
    /// The weekly standard-drink limit on the Alcohol page (0 = none; 18 Dec 2026).
    static let alcoholWeeklyLimit = "alcoholWeeklyLimit"
    /// The intro screens were shown (or skipped). Settings › About shows them again.
    static let tutorialSeen = "tutorialSeen"
    /// `WeekStart` raw value. Missing = the region's first day of the week.
    static let weekStart = "weekStart"
    /// Vibration feedback (default on).
    static let hapticsEnabled = "hapticsEnabled"
    /// `FirstLaunch` has looked at this install.
    static let firstLaunchChecked = "firstLaunchChecked"
    /// Debug builds only: lock Premium and buy from SipSensei.storekit (16 Dec 2026).
    static let premiumTestStore = "premiumTestStore"
    /// Cosmetic: the drop holds a coffee cup on Today (the tip's thank-you, 16 Dec 2026).
    static let dropCup = "dropCup"
    /// Block 4 (16 Dec 2026): best goal-day streak ever (only goes up; unlocks the zodiac backgrounds).
    static let dojoBestStreak = "dojoBestStreak"
    /// Today's background (`TodayBackground.stored`) and the drop's look (Settings › Appearance).
    static let todayBackground = "todayBackground"
    static let dropHat = "dropHat"
    static let dropPlate = "dropPlate"
    /// `HandItem` other than the cup (the cup keeps its own `dropCup` switch from 0.5).
    static let dropHand = "dropHand"
    static let dropSuit = "dropSuit"
}

/// Runs once per install, before anything else reads the settings: tells a
/// fresh install from one that existed before 6 Nov 2026, so older installs
/// keep Classic and skip the intro, while new ones start on Clear Sight.
enum FirstLaunch {
    static func prepare(defaults: UserDefaults) {
        guard !defaults.bool(forKey: SettingsKey.firstLaunchChecked) else { return }
        defaults.set(true, forKey: SettingsKey.firstLaunchChecked)
        // Presets are seeded on the very first launch, so this marks an older install.
        guard defaults.bool(forKey: SettingsKey.didSeedPresets) else { return }
        defaults.set(true, forKey: SettingsKey.tutorialSeen)
        if defaults.string(forKey: SettingsKey.selectedPalette) == nil {
            defaults.set(DrinkPalette.dojo.id, forKey: SettingsKey.selectedPalette)
        }
    }
}

/// Light, dark, or follow the system setting.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

enum SettingsDefault {
    /// A common starting estimate; the user should adjust it.
    static let dailyGoalML = 2000.0
    static let dayEndMinutes = 0
}

extension DayBoundary {
    /// The day boundary from the user's "Day ends at" setting.
    static func current(defaults: UserDefaults = .standard) -> DayBoundary {
        DayBoundary(dayEndMinutes: defaults.object(forKey: SettingsKey.dayEndMinutes) as? Int ?? SettingsDefault.dayEndMinutes,
                    calendar: WeekStart.calendar(raw: defaults.string(forKey: SettingsKey.weekStart)))
    }
}

/// First day of the week for Stats and the History calendar (6 Nov 2026).
/// Until the user picks one, it follows the region (Sunday in the US, Monday in
/// Switzerland); regions that start on another day get Monday.
nonisolated enum WeekStart: String, CaseIterable, Identifiable, Sendable {
    case monday, sunday

    var id: String { rawValue }
    var firstWeekday: Int { self == .sunday ? 1 : 2 }

    var label: String {
        switch self {
        case .monday: String(localized: "Monday")
        case .sunday: String(localized: "Sunday")
        }
    }

    static func regionDefault(_ base: Calendar = .current) -> WeekStart {
        base.firstWeekday == 1 ? .sunday : .monday
    }

    /// `base` with the chosen (or the region's) first day of the week.
    static func calendar(raw: String?, base: Calendar = .current) -> Calendar {
        var calendar = base
        calendar.firstWeekday = (raw.flatMap(WeekStart.init(rawValue:)) ?? regionDefault(base)).firstWeekday
        return calendar
    }
}
