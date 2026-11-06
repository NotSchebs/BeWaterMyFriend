import SwiftUI

/// Version B of the first-launch tutorial (picked 6 Nov 2026): four intro screens
/// before the app, guided by the drop. Shown once on a new install and again from
/// Settings › About. Every permission comes with its reason and its own switch;
/// iOS only asks when a switch goes on.
struct TutorialView: View {
    @AppStorage(SettingsKey.tutorialSeen) private var tutorialSeen = false
    @State private var page = 0
    private let lastPage = 3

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
                TutorialPage { GoalStep() }.tag(2)
                // Later: a Premium step goes here, before the last one (launch only).
                TutorialPage { HelpersStep() }.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < lastPage { withAnimation { page += 1 } } else { finish() }
            } label: {
                Text(page < lastPage ? "Next" : "Start")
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
    var text: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: The four steps

private struct WelcomeStep: View {
    var body: some View {
        NinjaDrop(progress: 0.7, belt: .white, mood: .calm)
            .frame(width: 110, height: 140)
            .accessibilityHidden(true)
        StepText(title: "Osu! I'm your water sensei.",
                 text: "SipSensei tracks water, coffee, tea and everything else you drink.")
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

private struct GoalStep: View {
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML

    var body: some View {
        Image(systemName: "target")
            .font(.system(size: 56))
            .foregroundStyle(Color.accentColor)
            .accessibilityHidden(true)
        StepText(title: "Your goal",
                 text: "Pick a number to start with. You can change it any time.")
        Stepper(value: volumeBinding($goalML, mlStep: 250), in: volumeStepperRange(500...GoalCalculator.maximumManualML),
                step: UnitStore.shared.unit.step(forML: 250)) {
            StackedValue("Daily goal", value: Format.volume(goalML))
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .accessibilityIdentifier("tutorialGoal")
        Text("Or let the app suggest one from your weight, workouts and the weather: Settings › Goal.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

private struct HelpersStep: View {
    @AppStorage(SettingsKey.healthSyncEnabled) private var healthEnabled = false
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = false
    @Environment(\.modelContext) private var context
    @State private var notificationsDenied = false
    private var health = HealthSync.shared

    var body: some View {
        StepText(title: "Two optional helpers", text: "Both stay off unless you turn them on.")
        VStack(spacing: 12) {
            if health.isAvailable {
                helper(isOn: $healthEnabled, title: "Apple Health", symbol: "heart.fill", color: .pink,
                       reason: "Your drinks show up in Health, and a suggested goal can use your weight and workouts.")
                    .onChange(of: healthEnabled) { _, isOn in
                        guard isOn else { return }
                        Task { try? await health.requestAuthorization() }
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
            }
        }
        Text("You'll find both in Settings later.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    private func helper(isOn: Binding<Bool>, title: LocalizedStringKey, symbol: String, color: Color,
                        reason: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                Label {
                    Text(title).font(.headline)
                } icon: {
                    Image(systemName: symbol).foregroundStyle(color)
                }
            }
            Text(reason)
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
