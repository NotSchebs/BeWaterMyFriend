import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.appearance) private var appearanceRaw = Appearance.system.rawValue
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @State private var selectedTab = AppTab.today
    @AppStorage(SettingsKey.tutorialSeen) private var tutorialSeen = false
    @State private var saveWork: Task<Void, Never>?
    /// Month-end pop-up (1.6): the report announced, and the one opened from it.
    @State private var readyReport: Date?
    @State private var openReport: Date?
    private var router = AppRouter.shared

    enum AppTab: Hashable { case today, history, stats, settings }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Today", systemImage: "drop.fill", value: AppTab.today) {
                TodayView()
            }
            Tab("History", systemImage: "calendar", value: AppTab.history) {
                HistoryView()
            }
            Tab("Stats", systemImage: "chart.bar.fill", value: AppTab.stats) {
                StatsView(isActive: selectedTab == .stats)
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView()
            }
        }
        .modifier(CosmeticsReader())
        // Links: bewatermyfriend://new and bewatermyfriend://scan (same path as the reminder buttons).
        .onOpenURL { url in
            switch url.host() {
            case "new": router.pendingAction = .newDrink
            case "scan": router.pendingAction = .scan
            case "add": router.pendingAction = .addDrink
            default: break
            }
        }
        // A reminder's "New drink" or "Scan" opens the Today tab, which shows the screen.
        .onChange(of: router.pendingAction, initial: true) { _, action in
            if action != nil { selectedTab = .today }
        }
        // Leaving the tab ends Quick log editing, like Done (the order is already saved).
        .onChange(of: selectedTab) { router.editingQuickLog = false }
        .onChange(of: router.editStatsCards) { _, open in if open { selectedTab = .stats } }
        // "Logged … · Undo" pinned to the bottom of the screen, whatever is scrolled
        // where. It sits above the whole TabView, so no list can catch its taps.
        .overlay(alignment: .bottom) {
            if let entry = router.lastLogged {
                LoggedToast(entry: entry) {
                    EntryActions.delete([entry], in: context)
                    withAnimation { router.lastLogged = nil }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 74)  // just above the tab bar
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: router.lastLogged?.persistentModelID)
        // Quick log edit mode: right under + and Scan. It floats, so the page doesn't
        // move when it appears; above the TabView, so no list can catch its taps.
        .overlay(alignment: .topTrailing) {
            if router.editingQuickLog {
                Button("Done") { withAnimation(.snappy) { router.editingQuickLog = false } }
                    .font(.headline)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.trailing, 16)
                    .padding(.top, 50)
                    .transition(.scale(scale: 0.8, anchor: .topTrailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: router.editingQuickLog)
        .fontDesign(.rounded)
        .preferredColorScheme(colorScheme)
        // The intro screens: once on a new install, again from Settings › About.
        .fullScreenCover(isPresented: Binding(get: { !tutorialSeen }, set: { tutorialSeen = !$0 })) {
            TutorialView()
                .fontDesign(.rounded)
                .preferredColorScheme(colorScheme)
        }
        // Widgets: on opening, turn drinks logged from a widget into real ones and
        // follow its "+"; on leaving, leave them today's numbers.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background { router.editingQuickLog = false }
            guard !AppEnvironment.isUITest else { return }
            if phase == .active {
                WidgetBridge.drainPending(context: context)
                WidgetBridge.publish(context: context)
                if tutorialSeen, readyReport == nil {
                    readyReport = MonthlyReportLoader.announcement(context: context)
                }
            } else if phase == .background {
                WidgetBridge.publish(context: context)
            }
        }
        .alert(readyReport.map { String(localized: "Your \($0.formatted(.dateTime.month(.wide))) report is ready") } ?? "",
               isPresented: Binding(get: { readyReport != nil }, set: { if !$0 { readyReport = nil } }),
               presenting: readyReport) { month in
            Button("Open") { openReport = month }
            Button("Later", role: .cancel) {}
        } message: { _ in
            Text("You'll always find it in Settings › Stats › Monthly reports.")
        }
        .sheet(isPresented: Binding(get: { openReport != nil }, set: { if !$0 { openReport = nil } })) {
            NavigationStack {
                MonthlyReportScreen(month: openReport ?? .now)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { openReport = nil } } }
            }
        }
        // Premium looks while Premium is locked: shown again once it's back (PremiumFallback).
        // Only once purchases are known, so a slow App Store never takes anything away.
        .task(id: premiumLooksKey) {
            guard !PremiumAccess.enforced || PurchaseStore.shared.loaded else { return }
            let unlocked = PremiumAccess.isUnlocked(.looks)
            PaletteStore.shared.premiumUnlocked = unlocked
            let defaults = UserDefaults.standard
            let result = PremiumFallback.icon(current: UIApplication.shared.alternateIconName,
                                              setAside: defaults.string(forKey: SettingsKey.lockedAppIcon), unlocked: unlocked)
            defaults.set(result.setAside, forKey: SettingsKey.lockedAppIcon)
            if case .switchTo(let name) = result.change {
                try? await UIApplication.shared.setAlternateIconName(name)
            }
        }
        // Apple Watch (1.8): a tap there arrives as a widget note; save it like one.
        .task {
            guard !AppEnvironment.isUITest else { return }
            PhoneWatchLink.shared.start()
        }
        .onReceive(NotificationCenter.default.publisher(for: PhoneWatchLink.noteArrived)) { _ in
            guard !AppEnvironment.isUITest, scenePhase == .active else { return }
            WidgetBridge.drainPending(context: context)
            WidgetBridge.publish(context: context)
        }
        .onChange(of: goalML) {
            guard !AppEnvironment.isUITest else { return }
            DayGoalRecorder.recordToday(context: context)
        }
        // Background work (Health, goal, reminders): see BackgroundJobs. Skipped in UI tests.
        .task(id: scenePhase) {
            guard scenePhase == .active, !AppEnvironment.isUITest else { return }
            // Purchases made elsewhere, refunds and the trial's days left (only once Premium is real).
            if PremiumAccess.enforced {
                PurchaseStore.shared.start()
                await PurchaseStore.shared.refresh()
            }
            await BackgroundJobs.whileActive(context: context)
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            guard !AppEnvironment.isUITest else { return }
            // Several saves in a row (fast Quick log taps, a sync writing many drinks)
            // trigger one run, 2 s after the last one: the run briefly blocks the screen.
            saveWork?.cancel()
            saveWork = Task {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                await BackgroundJobs.afterSave(context: context)
            }
        }
    }

    private var premiumLooksKey: String {
        "\(PremiumAccess.enforced)-\(PurchaseStore.shared.loaded)-\(PremiumAccess.isUnlocked(.looks))"
    }

    /// `nil` follows the system setting.
    private var colorScheme: ColorScheme? {
        switch Appearance(rawValue: appearanceRaw) ?? .system {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(PreviewData.container)
}
