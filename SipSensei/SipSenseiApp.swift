import SwiftData
import SwiftUI
import UserNotifications

@main
struct SipSenseiApp: App {
    /// nil when the database can't be opened: the app then only explains that.
    let container: ModelContainer?
    private var databaseProblem = ""
    /// Kept alive here: the notification center only holds a weak reference.
    private var notificationHandler: NotificationHandler?

    init() {
        if AppEnvironment.simulatesDatabaseProblem {
            container = nil
            databaseProblem = "Test"
        } else if AppEnvironment.isUITest {
            // Sample drinks in memory: the real database is never opened.
            container = PreviewData.container
            // Smoke tests start in the app; only the tutorial test sees the intro.
            AppEnvironment.testDefaults.set(!AppEnvironment.showsTutorialForTest, forKey: SettingsKey.tutorialSeen)
            PaletteStore.shared = PaletteStore(defaults: AppEnvironment.testDefaults)
            UnitStore.shared = UnitStore(defaults: AppEnvironment.testDefaults)
        } else {
            // Before anything reads the settings (the palette store included).
            FirstLaunch.prepare(defaults: .standard)
            // Left in Documents by the removed hitch logger (Nov 2026; it showed in the Files app).
            // shortcut: checked on every launch (a no-op once it's gone); delete this line after the first App Store version.
            try? FileManager.default.removeItem(at: URL.documentsDirectory.appending(path: "hitches.txt"))
            do {
                let opened = try DrinkDatabase.makeContainer()
                container = opened
                DefaultPresets.seedIfNeeded(in: opened.mainContext)
                if let presets = try? opened.mainContext.fetch(FetchDescriptor<DrinkPreset>()),
                   DrinkStars.migrateToPositions(presets) {
                    try? opened.mainContext.save()
                }
            } catch {
                container = nil
                databaseProblem = String(describing: error)
            }
        }
        if let container {
            let handler = NotificationHandler(container: container)
            notificationHandler = handler
            UNUserNotificationCenter.current().delegate = handler
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                ContentView()
                    .defaultAppStorage(AppEnvironment.isUITest ? AppEnvironment.testDefaults : .standard)
                    .modelContainer(container)
            } else {
                DatabaseProblemView(details: databaseProblem)
            }
        }
    }
}

/// Automated UI tests (SipSenseiUITests) launch the app with `-UITestMode`.
/// The app then uses sample drinks in memory and separate, empty settings, and
/// skips Health, weather and reminders, so a test run on the real iPhone never
/// touches the user's drinks, settings, ranks or Health data. Debug builds only.
enum AppEnvironment {
    static let uiTestFlag = "-UITestMode"

    static var isUITest: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(uiTestFlag)
        #else
        false
        #endif
    }

    /// UI test for the black belt moment, which normally takes months to reach.
    static var showsBlackBeltForTest: Bool {
        isUITest && ProcessInfo.processInfo.arguments.contains("-UITestBlackBelt")
    }

    /// UI test for the intro screens (other smoke tests skip them).
    static var showsTutorialForTest: Bool {
        isUITest && ProcessInfo.processInfo.arguments.contains("-UITestTutorial")
    }

    /// UI test for the screen shown when the database can't be opened.
    static var simulatesDatabaseProblem: Bool {
        isUITest && ProcessInfo.processInfo.arguments.contains("-UITestDatabaseProblem")
    }

    /// Wiped at every launch, so each test run starts from the defaults.
    static let testDefaults: UserDefaults = {
        let name = "SipSensei-UITests"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()
}
