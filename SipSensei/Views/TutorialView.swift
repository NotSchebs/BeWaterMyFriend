import SwiftUI
import UniformTypeIdentifiers

/// Version B of the first-launch tutorial (picked 6 Nov 2026): four intro screens
/// before the app, guided by the drop. Shown once on a new install and again from
/// Settings › About. Every permission comes with its reason and its own switch;
/// iOS only asks when a switch goes on.
struct TutorialView: View {
    @AppStorage(SettingsKey.tutorialSeen) private var tutorialSeen = false
    @State private var page = 0
    @State private var goalAsksHealth = false
    @State private var goalNotNow = 0
    /// The Premium page (16 Dec 2026) only appears once Premium is on sale: before that there's nothing to buy.
    private let showsPremium = PremiumAccess.enforced
    private var lastPage: Int { showsPremium ? 4 : 3 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < lastPage {
                    Button("Skip") { finish() }
                        .accessibilityIdentifier("tutorialSkip")
                }
            }
            .frame(height: 44)
            .padding(.horizontal)

            TabView(selection: $page) {
                TutorialPage { WelcomeStep() }.tag(0)
                TutorialPage { LoggingStep() }.tag(1)
                TutorialPage { GoalStep(asksHealth: $goalAsksHealth, notNowRequests: goalNotNow) }.tag(2)
                TutorialPage { HelpersStep() }.tag(3)
                if showsPremium {
                    TutorialPage { PremiumStep() }.tag(4)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                // On the Health question, Next means "Not now": skipping it silently kept 2'000 ml (13 Nov).
                if page == 2 && goalAsksHealth { goalNotNow += 1 }
                else if page < lastPage { withAnimation { page += 1 } } else { finish() }
            } label: {
                Text(page < lastPage ? "Next" : showsPremium ? "Continue for free" : "Start")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding()
            .accessibilityIdentifier("tutorialNext")
        }
        .dojoBackground()
        .interactiveDismissDisabled()
    }

    private func finish() {
        tutorialSeen = true
    }
}

/// One screen: scrolls when the text is large, centred otherwise.
private struct TutorialPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 20) { content }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 48)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct StepText: View {
    var title: LocalizedStringKey
    var text: LocalizedStringResource

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(tidy: text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: The four steps

/// The last page, only while Premium is on sale. The big button is "Continue for free";
/// Premium is a small link, so nobody thinks they need it (user, 16 Dec 2026).
private struct PremiumStep: View {
    @State private var showPremium = false

    var body: some View {
        NinjaDrop(progress: 1, belt: .white, mood: .calm)
            .frame(width: 90, height: 115)
            .accessibilityHidden(true)
        StepText(title: "Everything you need is free.",
                 text: "Logging, goals, reminders, Apple Health, backups and your belts: free, for good.")
        Label("Premium adds long-term stats and extras, if you ever want them. One-time purchase, not a subscription.",
              systemImage: "star")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        Button("See Premium") { showPremium = true }
            .font(.subheadline)
            .accessibilityIdentifier("tutorialSeePremium")
            .sheet(isPresented: $showPremium) {
                NavigationStack {
                    PremiumPage()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPremium = false } } }
                }
            }
    }
}

private struct WelcomeStep: View {
    var body: some View {
        NinjaDrop(progress: 0.7, belt: .white, mood: .calm)
            .frame(width: 110, height: 140)
            .accessibilityHidden(true)
        StepText(title: "Oss! I'm your Sip Sensei.",
                 text: "SipSensei tracks water, coffee, tea and everything else you drink.")
        Label { Text(tidy: "Reach your goal to earn belts, from white to black.") } icon: { Image(systemName: "figure.martial.arts") }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        Label("Estimates, not medical advice.", systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

private struct LoggingStep: View {
    private let samples: [(LocalizedStringKey, DrinkCategory)] = [("Glass", .water), ("Bottle", .water), ("Espresso", .coffee)]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(samples.indices, id: \.self) { index in
                let (name, category) = samples[index]
                VStack(spacing: 6) {
                    Image(systemName: category.symbolName)
                        .font(.title2)
                        .foregroundStyle(category.tint.iconColor)
                    Text(name)
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, minHeight: 72)
                .background(.background.secondary, in: .rect(cornerRadius: 14))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
        StepText(title: "One tap to log",
                 text: "Tap a Quick log tile to log it. Long-press to arrange them. The first three are on your widgets.")
        Label("+ finds every other drink, and you can scan a barcode.", systemImage: "plus.circle")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

/// Health is asked right before the goal options, with its reason, so the
/// suggestion can be shown at once. Without Health (or "Not now") the suggestion
/// is a basic estimate and says so. Choosing a card stores it (`GoalSetup`).
private struct GoalStep: View {
    private enum Stage { case askHealth, loading, choose }
    private enum Choice { case suggested, manual }

    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var stage: Stage
    @Binding var asksHealth: Bool
    var notNowRequests: Int
    @State private var suggestion: GoalSetup.Suggestion?
    @State private var choice = Choice.suggested
    @State private var manualML = SettingsDefault.dailyGoalML
    @State private var workoutMinutes = 0.0
    @State private var typedWeight: Double?
    @FocusState private var typingWeight: Bool

    private let reader = HealthReader.shared
    private var defaults: UserDefaults { AppEnvironment.isUITest ? AppEnvironment.testDefaults : .standard }

    init(asksHealth: Binding<Bool>, notNowRequests: Int) {
        // UI tests never touch Health; neither do devices without it.
        let canAsk = HealthReader.shared.isAvailable && !AppEnvironment.isUITest
        _stage = State(initialValue: canAsk ? .askHealth : .choose)
        _asksHealth = asksHealth
        self.notNowRequests = notNowRequests
    }

    var body: some View {
        Group {
            switch stage {
            case .askHealth: healthQuestion
            case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            case .choose: options.onAppear { if suggestion == nil { load(withHealth: false) } }
            }
        }
        .onChange(of: stage, initial: true) { asksHealth = stage == .askHealth }
        .onChange(of: notNowRequests) { if stage == .askHealth { load(withHealth: false) } }
    }

    private var healthQuestion: some View {
        Group {
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 56))
                .foregroundStyle(.pink)
                .accessibilityHidden(true)
            StepText(title: "Your goal",
                     text: "To suggest a goal that fits you, SipSensei reads your weight and today's workouts from Apple Health. It never leaves your iPhone.")
            VStack(spacing: 10) {
                Button {
                    Task {
                        stage = .loading
                        await reader.requestReadAccess(weight: true, workouts: true)
                        load(withHealth: true)
                    }
                } label: {
                    Label("Connect Apple Health", systemImage: "heart.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("tutorialConnectHealth")
                Button("Not now") { load(withHealth: false) }
                    .accessibilityIdentifier("tutorialHealthNotNow")
            }
        }
    }

    private var options: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return Group {
            StepText(title: "Your goal", text: "Pick one. You can change it any time in Settings › Goal.")
            if suggestion?.weightFromHealth != true { weightField }
            layout {
                card(.suggested) {
                    Text("Recommended")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.18), in: .capsule)
                        .foregroundStyle(Color.accentColor)
                    Text("Suggested").font(.headline)
                    Text(suggestion.map { Format.volume($0.breakdown.goalML) } ?? "–")
                        .font(.title2.bold().monospacedDigit())
                    Text(suggestion == nil ? "Enter your weight above for a suggestion."
                         : suggestion?.weightFromHealth == true ? "From your weight and workouts in Apple Health. Updates by itself."
                         : suggestion?.usesHealth == true ? "From your weight and your workouts in Apple Health."
                         : "From your weight. Connect Apple Health later to add workouts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("tutorialSuggested")
                card(.manual) {
                    Text("Manual").font(.headline)
                    Text(Format.volume(manualML))
                        .font(.title2.bold().monospacedDigit())
                    Stepper("Daily goal", value: volumeBinding($manualML, mlStep: 250),
                            in: volumeStepperRange(500...GoalCalculator.maximumManualML),
                            step: UnitStore.shared.unit.step(forML: 250))
                        .labelsHidden()
                        .onChange(of: manualML) { choose(.manual) }
                    Text("A fixed number you set yourself.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("tutorialGoal")
            }
            Picker("Volume", selection: Binding(get: { UnitStore.shared.unit },
                                                set: { UnitStore.shared.select($0) })) {
                Text("ml").tag(VolumeUnit.ml)
                Text("fl oz (US)").tag(VolumeUnit.usFluidOunce)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("tutorialUnitPicker")
            Label("Estimates, not medical advice.", systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// No weight from Health: ask for it instead of guessing (decided 13 Nov).
    /// Outside the cards, so the card's tap doesn't catch the field.
    private var weightField: some View {
        LabeledContent("Your weight") {
            HStack(spacing: 4) {
                TextField("Enter", value: $typedWeight, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80)
                    .focused($typingWeight)
                    .accessibilityLabel("Your weight in kg")
                    .accessibilityIdentifier("tutorialWeight")
                Text(verbatim: "kg").foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typingWeight = false }
            }
        }
        .onChange(of: typingWeight) { _, typing in
            guard !typing, let typedWeight else { return }
            GoalSetup.enterWeight(typedWeight, defaults: defaults)
            self.typedWeight = defaults.double(forKey: SettingsKey.manualWeightKg)
            suggestion = GoalSetup.suggestion(healthWeightKg: nil, workoutMinutes: workoutMinutes, defaults: defaults)
            choose(.suggested)
        }
    }

    private func card(_ kind: Choice, @ViewBuilder content: () -> some View) -> some View {
        let selected = choice == kind
        return VStack(alignment: .leading, spacing: 6) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(.background.secondary, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .padding(8)
                }
            }
            .contentShape(.rect(cornerRadius: 14))
            .onTapGesture { choose(kind) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { choose(kind) }
    }

    /// Reads Health (if asked for), works out the suggestion and selects it.
    private func load(withHealth: Bool) {
        manualML = goalML
        Task {
            var weight: Double?
            var minutes = 0.0
            if withHealth {
                weight = await reader.latestWeightKg()
                let boundary = DayBoundary.current(defaults: defaults)
                minutes = await reader.workoutMinutes(in: boundary.interval(forLogicalDay: boundary.logicalDay(for: .now)))
            }
            workoutMinutes = minutes
            typedWeight = defaults.object(forKey: SettingsKey.manualWeightKg) as? Double
            suggestion = GoalSetup.suggestion(healthWeightKg: weight, workoutMinutes: minutes, defaults: defaults)
            stage = .choose
            choose(suggestion == nil ? .manual : .suggested)
        }
    }

    private func choose(_ kind: Choice) {
        choice = kind
        switch kind {
        case .suggested:
            guard let suggestion else { return }
            GoalSetup.chooseSuggested(suggestion, defaults: defaults)
            // Settings › Goal shows GoalService's breakdown: bring it up to date.
            if !AppEnvironment.isUITest { Task { await GoalService.shared.refresh() } }
        case .manual:
            GoalSetup.chooseManual(goalML: manualML, defaults: defaults)
        }
    }
}

private struct HelpersStep: View {
    @AppStorage(SettingsKey.healthSyncEnabled) private var healthEnabled = false
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = false
    @AppStorage(SettingsKey.autoBackupEnabled) private var backupEnabled = false
    @AppStorage(SettingsKey.autoBackupFolderName) private var backupFolder = ""
    @Environment(\.modelContext) private var context
    @State private var notificationsDenied = false
    @State private var choosingFolder = false
    @State private var healthDenied = false
    @State private var folderKind: AutoBackup.FolderKind?
    private var health = HealthSync.shared

    var body: some View {
        StepText(title: "Three optional helpers", text: "All stay off unless you turn them on.")
        VStack(spacing: 12) {
            if health.isAvailable {
                helper(isOn: $healthEnabled, title: "Apple Health", symbol: "heart.fill", color: .pink,
                       reason: "Your drinks show up in Apple Health too.")
                    .onChange(of: healthEnabled) { _, isOn in
                        guard isOn else { return }
                        Task {
                            try? await health.requestAuthorization()
                            healthDenied = health.writeDenied
                            if healthDenied { healthEnabled = false }
                        }
                    }
                if healthDenied {
                    Text("Apple Health doesn't allow SipSensei to write. You can allow it in iPhone Settings › Apps › SipSensei › Health.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    OpenIPhoneSettingsLink()
                }
            }
            helper(isOn: $remindersEnabled, title: "Reminders", symbol: "bell.fill", color: .red,
                   reason: "A gentle nudge if you forget, only between the times you choose.")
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
            helper(isOn: $backupEnabled, title: "Automatic backup", symbol: "externaldrive.fill", color: .blue,
                   reason: "Your drinks live only on this phone. A weekly copy goes to a folder you choose, like iCloud Drive.")
                .onChange(of: backupEnabled) { _, on in
                    if on && backupFolder.isEmpty { choosingFolder = true }
                }
                .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
                    AutoBackup.useFolder(result, context: context)
                }
                .task(id: backupFolder) { folderKind = AutoBackup.folderKind() }
            // The picker opens at "On My iPhone": say which folder it is, and warn like Settings does.
            if backupEnabled && !backupFolder.isEmpty {
                Label(AutoBackup.folderLabel(name: backupFolder, kind: folderKind), systemImage: "folder")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if folderKind == .thisApp {
                    Label("This folder is deleted with the app. Choose iCloud Drive or another cloud folder.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    Button("Choose another folder") { choosingFolder = true }
                        .font(.footnote)
                }
            }
        }
        Text(tidy: "You'll find all three in Settings later. In Stats, choose which cards you see with Customise at the bottom.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private func helper(isOn: Binding<Bool>, title: LocalizedStringKey, symbol: String, color: Color,
                        reason: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                Label {
                    Text(title).font(.headline)
                } icon: {
                    Image(systemName: symbol).foregroundStyle(color)
                }
            }
            Text(tidy: reason)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 14))
    }
}

#Preview {
    TutorialView()
}
