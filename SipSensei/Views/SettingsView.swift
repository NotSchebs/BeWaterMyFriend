import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = false
    @AppStorage(SettingsKey.premiumTestStore) private var premiumTestStore = false

    /// A short list like the iPhone's Settings app; each row opens its own
    /// screen (Views/Settings/SettingsPages.swift).
    var body: some View {
        NavigationStack {
            List {
                // Once bought, it moves to Settings › About, so it doesn't sit on top like an ad.
                if !(PremiumAccess.enforced && PurchaseStore.shared.entitlements.status == .premium) {
                    Section {
                        NavigationLink { PremiumPage() } label: {
                            SettingsRow("Premium", symbol: "star.fill", color: .orange)
                        }
                        .accessibilityIdentifier("settingsPremium")
                    }
                }

                Section {
                    NavigationLink { GoalSettingsPage() } label: {
                        SettingsRow("Goal", symbol: "target", color: .blue, value: Format.volume(goalML))
                    }
                    .accessibilityIdentifier("settingsGoal")
                    NavigationLink { RemindersSettingsPage() } label: {
                        SettingsRow("Reminders", symbol: "bell.fill", color: .red,
                                    value: remindersEnabled ? String(localized: "On") : String(localized: "Off"))
                    }
                    .accessibilityIdentifier("settingsReminders")
                    NavigationLink { StatsSettingsPage() } label: {
                        SettingsRow("Stats", symbol: "chart.bar.fill", color: .green)
                    }
                    .accessibilityIdentifier("settingsStats")
                    NavigationLink { DataHealthSettingsPage() } label: {
                        SettingsRow("Data & Health", symbol: "heart.fill", color: .pink)
                    }
                    .accessibilityIdentifier("settingsData")
                }

                Section {
                    NavigationLink { UnitsDaySettingsPage() } label: {
                        SettingsRow("Units & day", symbol: "globe", color: .indigo)
                    }
                    .accessibilityIdentifier("settingsUnits")
                    NavigationLink { AppearanceSettingsPage() } label: {
                        SettingsRow("Appearance", symbol: "paintbrush.fill", color: .purple)
                    }
                    .accessibilityIdentifier("settingsAppearance")
                    NavigationLink { PresetListView() } label: {
                        SettingsRow("Quick log & presets", symbol: "square.grid.2x2.fill", color: .teal)
                    }
                    .accessibilityIdentifier("settingsPresets")
                }

                Section {
                    NavigationLink { AboutSettingsPage() } label: {
                        SettingsRow("About", symbol: "info", color: .gray)
                    }
                    .accessibilityIdentifier("settingsAbout")
                } footer: {
                    Text("Estimates, not medical advice.")
                }

                #if DEBUG
                Section {
                    NavigationLink {
                        SettingsPage("Dojo test mode") { DojoTestSection() }
                    } label: {
                        SettingsRow("Dojo test mode", symbol: "hammer.fill", color: .orange)
                    }
                    Toggle("Premium: test store", isOn: $premiumTestStore)
                } footer: {
                    Text("Locks Premium and buys from SipSensei.storekit. Run from Xcode with that file chosen in the scheme (Run › Options › StoreKit Configuration). Reopen a screen after switching.")
                }
                #endif
            }
            .dojoBackground()
            .navigationTitle("Settings")
        }
    }
}

struct PresetListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\DrinkPreset.sortOrder), SortDescriptor(\DrinkPreset.name)])
    private var presets: [DrinkPreset]
    @State private var editor: EditorMode?

    var body: some View {
        List {
            Section {
            ForEach(presets) { preset in
                HStack {
                    Button {
                        editor = .editPreset(preset)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: preset.category.symbolName)
                                .foregroundStyle(preset.category.tint.iconColor)
                                .frame(width: 28)
                            VStack(alignment: .leading) {
                                Text(preset.name)
                                Text("\(preset.category.displayName) · \(Format.volume(preset.volumeML))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .contentShape(.rect)
                    }
                    .tint(.primary)

                    Button {
                        preset.isInQuickLog.toggle()
                        try? context.save()
                    } label: {
                        Image(systemName: preset.isInQuickLog ? "square.grid.2x2.fill" : "square.grid.2x2")
                            .foregroundStyle(preset.isInQuickLog ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!preset.isInQuickLog && QuickLogRules.isFull(presets))
                    .accessibilityLabel(preset.isInQuickLog ? "Remove from Quick log" : "Add to Quick log")

                    if let number = DrinkStars.number(of: preset, in: presets) {
                        StarBadge(number: number)
                            .font(.caption)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Star \(number), on the widgets")
                    }
                }
            }
            .onDelete { offsets in
                let deleted = offsets.map { presets[$0] }
                deleted.forEach(context.delete)
                try? context.save()
            }
            .onMove { from, to in
                var reordered = presets
                reordered.move(fromOffsets: from, toOffset: to)
                for (index, preset) in reordered.enumerated() {
                    preset.sortOrder = index
                }
                try? context.save()
            }
            } header: {
                InfoHeader(verbatimTitle: Text("Quick log: \(presets.filter(\.isInQuickLog).count) of \(QuickLogRules.maxItems)"),
                           info: "▦ shows a drink in the Quick log (at most \(QuickLogRules.maxItems)); drinks not in it are still found with search when you tap +. ★1–★3 are the drinks for the home screen widgets; tap a star to change its number.")
            }
        }
        .dojoBackground()
        .navigationTitle("Presets")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add preset", systemImage: "plus") { editor = .newPreset }
            }
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .accessibilityIdentifier("presetList")
        .overlay {
            if presets.isEmpty {
                ContentUnavailableView("No presets", systemImage: "square.grid.2x2",
                                       description: Text("Add drinks you have often for one-tap logging."))
            }
        }
        .sheet(item: $editor) { mode in
            DrinkEditorView(mode: mode)
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(PreviewData.container)
}

/// A row of the main Settings list: a white symbol in a coloured square, like
/// the iPhone's Settings app, with an optional value on the right.
struct SettingsRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color
    var value: String?
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 29
    /// Grows with the text, but not so much that it squeezes the title.
    private var size: CGFloat { min(scaledSize, 38) }

    init(_ title: LocalizedStringKey, symbol: String, color: Color, value: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.value = value
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.55, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(color.gradient, in: .rect(cornerRadius: size * 0.24))
                .accessibilityHidden(true)
            if let value {
                StackedValue(title, value: value)
            } else {
                Text(title)
            }
        }
    }
}
