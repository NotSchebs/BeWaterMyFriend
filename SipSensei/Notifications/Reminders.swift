import Foundation
import Observation
import SwiftData
import UserNotifications

/// Where the app should go after a reminder action that opens it.
enum QuickAction: Equatable {
    case newDrink
    case scan
    /// The Add drink screen, which offers New drink and Scan (the widgets' "+").
    case addDrink
}

/// Tells the UI to open a screen (e.g. after tapping "Scan" on a reminder).
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()
    var pendingAction: QuickAction?
    /// The Quick log edit mode. Here because its Done button floats above everything.
    var editingQuickLog = false
    /// Settings › Stats › "Cards on the Stats screen": open Stats in its edit mode.
    var editStatsCards = false
    /// A held tile with very large text: the page stops scrolling so the tile can move.
    var holdingQuickLogTile = false
    /// The drink just logged from the Quick log, shown with Undo at the bottom of the screen.
    var lastLogged: DrinkEntry?
    private var toastToken = UUID()

    func showLogged(_ entry: DrinkEntry) {
        let token = UUID()
        toastToken = token
        lastLogged = entry
        Task {
            try? await Task.sleep(for: .seconds(5))
            if toastToken == token { lastLogged = nil }
        }
    }
}

/// Schedules drink reminders as local notifications. iOS can't run our code at
/// reminder time, so reminders are planned ahead (today and the next days) and
/// re-planned whenever the app opens or a drink changes.
///
/// Apple documentation:
/// - https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app
/// - https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types
@MainActor
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    static let categoryID = "drinkReminder"
    enum ActionID {
        static let logLast = "logLast"
        static let newDrink = "newDrink"
        static let scan = "scan"
    }

    /// iOS keeps at most 64 pending local notifications per app.
    private let maxPending = 60
    private let daysAhead = 6
    private let center = UNUserNotificationCenter.current()

    private let messages = [
        String(localized: "Flow like water. Time for a sip."),
        String(localized: "Your ninja drop is getting thirsty."),
        String(localized: "A quick drink keeps the training going."),
        String(localized: "Water break! One glass, then back to it."),
        String(localized: "Stay sharp: have something to drink."),
    ]

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func settings(from defaults: UserDefaults = .standard) -> ReminderSettings {
        var s = ReminderSettings()
        if defaults.object(forKey: SettingsKey.reminderStartMinutes) != nil {
            s.startMinutes = defaults.integer(forKey: SettingsKey.reminderStartMinutes)
        }
        if defaults.object(forKey: SettingsKey.reminderEndMinutes) != nil {
            s.endMinutes = defaults.integer(forKey: SettingsKey.reminderEndMinutes)
        }
        if defaults.object(forKey: SettingsKey.reminderIntervalMinutes) != nil {
            s.intervalMinutes = defaults.integer(forKey: SettingsKey.reminderIntervalMinutes)
        }
        if defaults.object(forKey: SettingsKey.reminderSmart) != nil {
            s.smart = defaults.bool(forKey: SettingsKey.reminderSmart)
        }
        if defaults.object(forKey: SettingsKey.reminderSkipOnTrack) != nil {
            s.skipWhenOnTrack = defaults.bool(forKey: SettingsKey.reminderSkipOnTrack)
        }
        return s
    }

    /// Replaces all pending reminders with a fresh plan.
    func reschedule(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) async {
        center.removeAllPendingNotificationRequests()
        guard defaults.bool(forKey: SettingsKey.remindersEnabled) else { return }

        let settings = Self.settings(from: defaults)
        let calendar = Calendar.current
        // Only the last two days are needed (performance): today's progress and the last drink.
        let since = Calendar.current.date(byAdding: .day, value: -2, to: now) ?? now
        let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(
            predicate: #Predicate { $0.timestamp >= since },
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]))) ?? []
        var newest = FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp, order: .reverse)])
        newest.fetchLimit = 1
        registerCategory(lastDrink: entries.first ?? (try? context.fetch(newest))?.first)

        // Today's progress, for "skip when on track".
        let goal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
        let boundary = DayBoundary.current(defaults: defaults)
        let today = boundary.logicalDay(for: now)
        let progress = Summaries.summary(forLogicalDay: today, entries: entries, boundary: boundary).progress(goalML: goal)

        var generator = SystemRandomNumberGenerator()
        var times: [Date] = []
        for offset in 0...daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            let planned = ReminderPlanner.times(on: day, settings: settings, calendar: calendar, using: &generator)
            times += offset == 0
                ? ReminderPlanner.todaysTimes(planned, now: now, progress: progress, settings: settings, calendar: calendar)
                : planned
        }

        for (index, time) in times.prefix(maxPending).enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "SipSensei"
            content.body = messages[index % messages.count]
            content.sound = .default
            content.categoryIdentifier = Self.categoryID
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: time)
            let request = UNNotificationRequest(identifier: "reminder-\(index)", content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }

    /// The buttons shown when long-pressing a reminder. "Log again" names the
    /// last drink and works without opening the app.
    private func registerCategory(lastDrink: DrinkEntry?) {
        var actions: [UNNotificationAction] = []
        if let last = lastDrink {
            actions.append(UNNotificationAction(identifier: ActionID.logLast,
                                                title: String(localized: "Log \(last.name) (\(Format.volume(last.volumeML))) again"),
                                                options: []))
        }
        actions.append(UNNotificationAction(identifier: ActionID.newDrink, title: String(localized: "New drink"), options: [.foreground]))
        actions.append(UNNotificationAction(identifier: ActionID.scan, title: String(localized: "Scan"), options: [.foreground]))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.categoryID, actions: actions, intentIdentifiers: [])
        ])
    }
}

/// Handles taps on reminders and their buttons.
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    /// Uses the completion-handler version on purpose: iOS must get "done" on the
    /// main thread. The async version finished on a background thread, and UIKit
    /// then aborted the app (crash reports from 26 Oct: an assertion in
    /// -[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]).
    /// https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate/usernotificationcenter(_:didreceive:withcompletionhandler:)
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        // UIKit's handler isn't marked Sendable; it's only ever called once, on main.
        nonisolated(unsafe) let completionHandler = completionHandler
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                switch action {
                case ReminderScheduler.ActionID.logLast: self.logLastDrinkAgain()
                case ReminderScheduler.ActionID.newDrink: AppRouter.shared.pendingAction = .newDrink
                case ReminderScheduler.ActionID.scan: AppRouter.shared.pendingAction = .scan
                default: break  // plain tap just opens the app
                }
            }
            completionHandler()
        }
    }

    /// Show reminders even while the app is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        DispatchQueue.main.async { completionHandler([.banner, .sound]) }
    }

    /// Copies the most recent drink with the current time.
    @MainActor
    private func logLastDrinkAgain() {
        let context = container.mainContext
        var newest = FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp, order: .reverse)])
        newest.fetchLimit = 1
        guard let last = try? context.fetch(newest).first else { return }
        var draft = DrinkDraft(entry: last)
        draft.timestamp = .now
        draft.source = last.source == .scan ? .scan : .manual
        draft.barcode = last.barcode
        context.insert(draft.makeEntry())
        try? context.save()
    }
}
