import SwiftData
import SwiftUI

// The sub-screens of Settings. The main list (SettingsView) only links here.

/// A sub-screen of Settings: a Form with the app's background and a small title.
struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Form { content }
            .dojoBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Goal

struct GoalSettingsPage: View {
    var body: some View {
        SettingsPage("Goal") {
            GoalSection()
        }
    }
}

// MARK: Units & day (13 Nov; becomes "Language & region" once the Language link joins after the hand-in)

struct UnitsDaySettingsPage: View {
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @AppStorage(SettingsKey.weekStart) private var weekStartRaw = WeekStart.regionDefault().rawValue
    @AppStorage(SettingsKey.temperatureUnit) private var temperatureRaw = TemperatureUnit.celsius.rawValue

    var body: some View {
        SettingsPage("Units & day") {
            Section {
                Picker("Volume", selection: Binding(get: { UnitStore.shared.unit },
                                                    set: { UnitStore.shared.select($0) })) {
                    Text("ml").tag(VolumeUnit.ml)
                    Text("fl oz (US)").tag(VolumeUnit.usFluidOunce)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("volumeUnitPicker")
                Picker("Temperature", selection: $temperatureRaw) {
                    ForEach(TemperatureUnit.allCases) { Text($0.symbol).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("temperatureUnitPicker")
            } header: {
                InfoHeader("Units", info: "Only changes what you see. Drinks are saved in ml, so switching back and forth never changes an amount. Apple Health shows its own unit.")
            }

            Section {
                Picker("Day ends at", selection: $dayEndMinutes) {
                    ForEach(Array(stride(from: 0, through: 6 * 60, by: 30)), id: \.self) { minutes in
                        Text(timeLabel(minutes)).tag(minutes)
                    }
                }
                Picker("Start of week", selection: $weekStartRaw) {
                    ForEach(WeekStart.allCases) { start in
                        Text(start.label).tag(start.rawValue)
                    }
                }
                .accessibilityIdentifier("weekStartPicker")
            } header: {
                InfoHeader("Day", info: "Drinks before this time count for the previous day. Useful if you go to bed after midnight. The start of the week is used by Stats and the History calendar.")
            }
        }
    }

    private func timeLabel(_ minutes: Int) -> String {
        let comps = DateComponents(hour: minutes / 60, minute: minutes % 60)
        let date = Calendar.current.date(from: comps) ?? .now
        let label = date.formatted(date: .omitted, time: .shortened)
        return minutes == 0 ? String(localized: "\(label) (midnight)") : label
    }
}

/// "Open iPhone Settings": the app's own page there (permissions, language).
struct OpenIPhoneSettingsLink: View {
    var body: some View {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            Link("Open iPhone Settings", destination: url)
                .font(.footnote)
        }
    }
}

// MARK: Reminders

struct RemindersSettingsPage: View {
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = false
    @AppStorage(SettingsKey.reminderStartMinutes) private var reminderStart = ReminderSettings().startMinutes
    @AppStorage(SettingsKey.reminderEndMinutes) private var reminderEnd = ReminderSettings().endMinutes
    @AppStorage(SettingsKey.reminderIntervalMinutes) private var reminderInterval = ReminderSettings().intervalMinutes
    @AppStorage(SettingsKey.reminderSkipOnTrack) private var reminderSkipOnTrack = ReminderSettings().skipWhenOnTrack
    @AppStorage(SettingsKey.reminderSmart) private var reminderSmart = ReminderSettings().smart
    @State private var notificationsDenied = false
    @Environment(\.modelContext) private var context

    var body: some View {
        SettingsPage("Reminders") {
            Section {
                Toggle("Remind me to drink", isOn: $remindersEnabled)
                    .onChange(of: remindersEnabled) { _, isOn in
                        Task {
                            if isOn {
                                let allowed = await ReminderScheduler.shared.requestPermission()
                                notificationsDenied = !allowed
                                if !allowed { remindersEnabled = false }
                            }
                            await ReminderScheduler.shared.reschedule(context: context)
                        }
                    }
                if notificationsDenied {
                    Text("Notifications are turned off for SipSensei. You can allow them in the iPhone's Settings app.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    OpenIPhoneSettingsLink()
                }
                if remindersEnabled {
                    DatePicker("From", selection: timeBinding($reminderStart), displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: timeBinding($reminderEnd), displayedComponents: .hourAndMinute)
                    Picker(reminderSmart ? "About every" : "Every", selection: $reminderInterval) {
                        ForEach([30, 45, 60, 90, 120, 180], id: \.self) { minutes in
                            Text(minutes < 60 ? "\(minutes) min"
                                 : (minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"))
                                .tag(minutes)
                        }
                    }
                    Toggle("Smart reminders", isOn: $reminderSmart)
                    if reminderSmart {
                        Toggle("Skip when I'm on track", isOn: $reminderSkipOnTrack)
                    }
                }
            } header: {
                InfoHeader("Reminders", info: reminderSmart
                     ? "Smart: a reminder at a random moment within each interval, so it doesn't feel robotic. \"Skip when I'm on track\" leaves out reminders while you're ahead of an even pace. Long-press a reminder to log your last drink again, add a new one, or scan."
                     : "Reminders come exactly every interval, starting at the \"From\" time. Long-press a reminder to log your last drink again, add a new one, or scan.")
            }
            .onChange(of: [reminderStart, reminderEnd, reminderInterval]) {
                Task { await ReminderScheduler.shared.reschedule(context: context) }
            }
            .onChange(of: [reminderSkipOnTrack, reminderSmart]) {
                Task { await ReminderScheduler.shared.reschedule(context: context) }
            }
        }
    }
}

/// Edits a "minutes after midnight" value with a time picker.
private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60,
                                      second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
}

// MARK: Stats (11 Nov 2026)

/// Habits, the caffeine estimate, sleep from Health and (Premium) money.
struct StatsSettingsPage: View {
    @AppStorage(SettingsKey.habits) private var habitsStored = ""
    @AppStorage(SettingsKey.caffeineSpeed) private var speedRaw = CaffeineSpeed.average.rawValue
    @AppStorage(SettingsKey.bedtimeMinutes) private var bedtime = 23 * 60
    @AppStorage(SettingsKey.useHealthSleep) private var useHealthSleep = false
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"
    @AppStorage(SettingsKey.usualWeeklySpend) private var usual = 0.0

    var body: some View {
        let rules = HabitRules(stored: habitsStored)
        SettingsPage("Stats") {
            Section {
                Button("Cards on the Stats screen", systemImage: "rectangle.stack") {
                    AppRouter.shared.editStatsCards = true
                }
                .accessibilityIdentifier("statsCardsLink")
            } footer: {
                Text("Opens Stats to show, hide and arrange the cards.")
            }

            Section {
                habitToggle(.waterEarly, "Water in the morning")
                if rules.enabled.contains(.waterEarly) {
                    DatePicker("At least \(Format.volume(HabitRules.waterBeforeML)) before", selection: timeBinding(rule(\.waterBeforeMinutes)), displayedComponents: .hourAndMinute)
                }
                habitToggle(.noLateCaffeine, "No late caffeine")
                if rules.enabled.contains(.noLateCaffeine) {
                    DatePicker("No caffeine after", selection: timeBinding(rule(\.caffeineCutoffMinutes)), displayedComponents: .hourAndMinute)
                }
                habitToggle(.goalReached, "Goal reached")
                habitToggle(.alcoholFree, "Alcohol-free day")
                habitToggle(.steady, "Steady drinking")
                if rules.enabled.contains(.steady) {
                    Stepper(value: Binding(get: { rules.maxGapHours }, set: { hours in update { $0.maxGapHours = hours } }),
                            in: 2...6, step: 1) {
                        StackedValue("Longest gap", value: String(localized: "\(Int(rules.maxGapHours)) h"))
                    }
                }
            } header: {
                InfoHeader("Habits", info: "Shown on the Habits card in Stats. A day without drinks counts as no data, never as missed.")
            }

            Section {
                Picker("Wears off", selection: $speedRaw) {
                    Text("Fast (3 h)").tag(CaffeineSpeed.fast.rawValue)
                    Text("Average (5 h)").tag(CaffeineSpeed.average.rawValue)
                    Text("Slow (7 h)").tag(CaffeineSpeed.slow.rawValue)
                }
                DatePicker("Bedtime", selection: timeBinding($bedtime), displayedComponents: .hourAndMinute)
                Toggle("Use sleep from Apple Health", isOn: $useHealthSleep)
            } header: {
                InfoHeader("Caffeine and sleep", info: "How fast caffeine halves differs from person to person. With sleep from Apple Health, Caffeine today uses your usual bedtime, and Sleep & drinking compares your nights. A rough estimate, not medical advice.")
            }
            .onChange(of: useHealthSleep) { _, on in
                if on { Task { await HealthReader.shared.requestSleepAccess() } }
            }

            if !PremiumAccess.isUnlocked(.stats) {
                Section {
                    PremiumLink("Money: prices on drinks and what you spend")
                }
            } else {
                Section {
                    Picker("Currency", selection: $currency) {
                        ForEach(Array(Set(["CHF", "EUR", "USD", "GBP", currency])).sorted(), id: \.self) { code in
                            Text(Locale.current.localizedString(forCurrencyCode: code) ?? code).tag(code)
                        }
                    }
                    LabeledContent("Usual spend a week") {
                        TextField("Optional", value: $usual, format: .currency(code: currency))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    InfoHeader("Money", info: "Set prices on your drink presets. \"Usual spend\" lets the Money card show what you saved against it. Leave it at 0 to skip.")
                }
            }
        }
    }

    private func habitToggle(_ habit: Habit, _ title: LocalizedStringKey) -> some View {
        Toggle(title, isOn: Binding(
            get: { HabitRules(stored: habitsStored).enabled.contains(habit) },
            set: { on in update { if on { $0.enabled.insert(habit) } else { $0.enabled.remove(habit) } } }
        ))
    }

    private func rule(_ keyPath: WritableKeyPath<HabitRules, Int>) -> Binding<Int> {
        Binding(get: { HabitRules(stored: habitsStored)[keyPath: keyPath] },
                set: { value in update { $0[keyPath: keyPath] = value } })
    }

    private func update(_ change: (inout HabitRules) -> Void) {
        var rules = HabitRules(stored: habitsStored)
        change(&rules)
        habitsStored = rules.stored
    }
}

// MARK: Data & Health

struct DataHealthSettingsPage: View {
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @AppStorage(SettingsKey.healthSyncEnabled) private var healthEnabled = false
    @AppStorage(SettingsKey.healthWriteDelay) private var delayRaw = HealthWriteDelay.oneHour.rawValue
    @AppStorage(SettingsKey.goalMode) private var goalMode = "manual"
    @AppStorage(SettingsKey.weightFromHealth) private var weightFromHealth = true
    @AppStorage(SettingsKey.useWorkouts) private var useWorkouts = true
    @AppStorage(SettingsKey.useHealthSleep) private var useHealthSleep = false
    @Environment(\.modelContext) private var context
    @Query(HealthSync.candidates(now: .now)) private var allEntries: [DrinkEntry]
    private var health = HealthSync.shared
    @State private var isWritingNow = false
    @State private var writeDenied = false
    @State private var showResult = false

    var body: some View {
        SettingsPage("Data & Health") {
            healthSection
            if health.isAvailable { healthReadsSection }
            BackupSection()
            CSVExportSection()
            DeleteAllDataSection()
        }
        .haptic(.success, trigger: health.manualSyncCount)
    }

    @ViewBuilder
    private var healthSection: some View {
        Section {
            if health.isAvailable {
                Toggle("Write to Apple Health", isOn: $healthEnabled)
                    .onChange(of: healthEnabled) { _, isOn in
                        guard isOn else { return }
                        Task {
                            try? await health.requestAuthorization()
                            // Refused: the switch goes back off and says why, like reminders.
                            writeDenied = health.writeDenied
                            if writeDenied { healthEnabled = false; return }
                            await syncNow(ignoreDelay: false)
                        }
                    }
                // Also when access was taken away later in iPhone Settings.
                if writeDenied || (healthEnabled && health.writeDenied) {
                    Text("Apple Health doesn't allow SipSensei to write. You can allow it in iPhone Settings › Apps › SipSensei › Health.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    OpenIPhoneSettingsLink()
                }
                if healthEnabled {
                    Picker("When", selection: $delayRaw) {
                        ForEach(HealthWriteDelay.allCases) { delay in
                            Text(delay.label).tag(delay.rawValue)
                        }
                    }
                    // Status with a refresh button: writes waiting drinks right away.
                    // Hidden while writing is refused: "All drinks are in Apple Health" can't be true then.
                    if !health.writeDenied {
                    HStack {
                        pendingStatus
                        Spacer()
                        Button {
                            writeNow()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.body.weight(.semibold))
                                .rotationEffect(.degrees(isWritingNow ? 360 : 0))
                                .animation(isWritingNow ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                                           value: isWritingNow)
                        }
                        .buttonStyle(.borderless)
                        .disabled(isWritingNow)
                        .accessibilityLabel("Write waiting drinks to Apple Health now")
                    }
                    }
                    if showResult, let result = health.lastResult {
                        Label(result, systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    if let error = health.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else if let lastSync = health.lastSync {
                        LabeledContent("Last checked", value: lastSync.formatted(date: .omitted, time: .shortened))
                    }
                }
            } else {
                Text("Apple Health isn't available on this device.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            InfoHeader("Apple Health", info: "Writes water (with each drink's percentage), caffeine, alcohol and known nutrients. Waiting gives you time to fix mistakes before they reach Health; drinks keep their original time. Edits and deletes are updated in Health too. Writing happens while the app is open.")
        }
    }

    /// What the app reads from Health, and where each one is switched (13 Nov).
    private var healthReadsSection: some View {
        let suggested = goalMode == "suggested"
        return Section {
            NavigationLink { GoalSettingsPage() } label: {
                LabeledContent("Weight", value: onOff(suggested && weightFromHealth))
            }
            NavigationLink { GoalSettingsPage() } label: {
                LabeledContent("Workouts", value: onOff(suggested && useWorkouts))
            }
            NavigationLink { StatsSettingsPage() } label: {
                LabeledContent("Sleep", value: onOff(useHealthSleep))
            }
        } header: {
            Text("Reads from Apple Health")
        } footer: {
            Text("Weight and workouts shape the suggested goal; sleep is for Stats.")
        }
    }

    private func onOff(_ on: Bool) -> String {
        on ? String(localized: "On") : String(localized: "Off")
    }

    /// How many drinks are still waiting, and when the next one is due.
    @ViewBuilder
    private var pendingStatus: some View {
        let delay = HealthWriteDelay(rawValue: delayRaw) ?? .oneHour
        let boundary = DayBoundary(dayEndMinutes: dayEndMinutes)
        let pending = allEntries.filter(\.needsHealthWrite)
        if pending.isEmpty {
            Label("All drinks are in Apple Health", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        } else {
            let next = pending
                .map { HealthPlan.dueDate(timestamp: $0.timestamp, modifiedAt: $0.modifiedAt, delay: delay, boundary: boundary) }
                .min() ?? .now
            let time = next.formatted(date: .omitted, time: .shortened)
            Label(next <= .now ? "\(pending.count) drinks waiting · next check" : "\(pending.count) drinks waiting · next at \(time)",
                  systemImage: "clock")
                .foregroundStyle(.secondary)
        }
    }

    /// Writes everything pending, with visible progress and a result that
    /// stays for a few seconds, so the tap always gets feedback.
    private func writeNow() {
        isWritingNow = true
        showResult = false
        Task {
            let started = Date.now
            await syncNow(ignoreDelay: true)
            // If an automatic sync was already running, our tap was queued: wait for it.
            while health.isSyncing { try? await Task.sleep(for: .milliseconds(100)) }
            // Keep the spinner visible briefly, even when writing is instant.
            let elapsed = Date.now.timeIntervalSince(started)
            if elapsed < 0.8 { try? await Task.sleep(for: .seconds(0.8 - elapsed)) }
            withAnimation {
                isWritingNow = false
                showResult = true
            }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showResult = false }
        }
    }

    private func syncNow(ignoreDelay: Bool) async {
        await health.sync(context: context,
                          delay: HealthWriteDelay(rawValue: delayRaw) ?? .oneHour,
                          boundary: DayBoundary(dayEndMinutes: dayEndMinutes),
                          ignoreDelay: ignoreDelay)
    }
}

// MARK: Appearance

struct AppearanceSettingsPage: View {
    @AppStorage(SettingsKey.appearance) private var appearanceRaw = Appearance.system.rawValue
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @AppStorage(SettingsKey.dropCup) private var dropCup = false

    var body: some View {
        SettingsPage("Appearance") {
            Section {
                Picker("Appearance", selection: $appearanceRaw) {
                    ForEach(Appearance.allCases) { appearance in
                        Text(appearance.label).tag(appearance.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                NavigationLink {
                    PaletteSettingsView()
                } label: {
                    LabeledContent("Drink colours", value: PaletteStore.shared.active.name)
                }
            }

            Section {
                Toggle("Haptics", isOn: $hapticsEnabled)
                    .accessibilityIdentifier("hapticsToggle")
            } footer: {
                Text("Small vibrations when you log a drink, earn a belt or arrange tiles.")
            }

            // The ninja drop's look; app icons and Premium extras join here later (block 4).
            Section {
                if PremiumAccess.isUnlocked(.cup) {
                    Toggle(isOn: $dropCup) {
                        Label("Coffee cup", systemImage: "cup.and.saucer.fill")
                    }
                    .accessibilityIdentifier("cupToggle")
                } else {
                    Label("Coffee cup", systemImage: "lock.fill")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("The drop")
            } footer: {
                Text(PremiumAccess.isUnlocked(.cup)
                     ? "The drop holds a coffee cup on Today. A thank-you for your tip."
                     : "A thank-you for any tip, in Settings › About › Tip jar.")
            }
        }
    }
}

// MARK: About

struct AboutSettingsPage: View {
    @AppStorage(SettingsKey.tutorialSeen) private var tutorialSeen = false

    var body: some View {
        SettingsPage("About") {
            Section {
                VStack(spacing: 6) {
                    NinjaDrop(progress: 0.7, belt: .white, mood: .calm, animated: false)
                        .frame(width: 56, height: 72)
                        .accessibilityHidden(true)
                    Text("SipSensei").font(.headline)
                    Text("Version \(AboutInfo.version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label("Estimates, not medical advice.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }

            Section {
                NavigationLink { AboutStoryView() } label: { Label("The story", systemImage: "figure.martial.arts") }
                NavigationLink { AboutGoalView() } label: { Label("How your goal works", systemImage: "target") }
                NavigationLink { AboutPrivacyView() } label: { Label("Privacy", systemImage: "hand.raised") }
                NavigationLink { AboutCreditsView() } label: { Label("Credits", systemImage: "heart.text.square") }
                    .accessibilityIdentifier("aboutCredits")
                NavigationLink { AboutWhatsNewView() } label: { Label("What's new", systemImage: "sparkles.rectangle.stack") }
            }

            Section {
                NavigationLink { FAQView() } label: { Label("FAQ", systemImage: "questionmark.circle") }
                Button("Show tutorial again", systemImage: "sparkles") { tutorialSeen = false }
                    .accessibilityIdentifier("showTutorial")
                if let mail = URL(string: "mailto:\(AboutInfo.contactEmail)") {
                    Link(destination: mail) { Label("Send feedback", systemImage: "envelope") }
                }
            }

            Section {
                NavigationLink { TipJarPage() } label: { Label("Tip jar", systemImage: "cup.and.saucer") }
                    .accessibilityIdentifier("aboutTipJar")
                // Once bought, Premium moves here from the top of Settings (user, 16 Dec 2026).
                if PremiumAccess.enforced && PurchaseStore.shared.entitlements.status == .premium {
                    NavigationLink { PremiumPage() } label: { Label("Premium: thank you", systemImage: "star.fill") }
                }
            }
        }
    }
}
