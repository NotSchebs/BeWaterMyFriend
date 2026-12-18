import SwiftUI

/// Settings › Appearance: the drop's look, Today's background and the app icon (block 4, 16 Dec 2026).
/// Earned things unlock by streak or belt and stay; supporter things are Premium; the cup comes with a tip.
struct LooksSections: View {
    @AppStorage(SettingsKey.dojoBestStreak) private var bestStreak = 0
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    @AppStorage(SettingsKey.dojoBelt) private var beltRaw = 0
    @AppStorage(SettingsKey.dropHat) private var hat = false
    @AppStorage(SettingsKey.dropPlate) private var plate = false
    @AppStorage(SettingsKey.dropCup) private var cup = false
    @AppStorage(SettingsKey.dropHand) private var hand = ""
    @AppStorage(SettingsKey.dropSuit) private var suit = false
    @Environment(\.dropLook) private var look

    private var unlocks: CosmeticUnlocks {
        Cosmetics.unlocks(bestStreak: bestStreak, bestGoalDays: bestGoalDays, prestigeLevel: prestigeLevel)
    }

    private var handChoice: Binding<HandItem> {
        Binding(get: { cup ? .cup : HandItem(rawValue: hand) ?? .none },
                set: { item in cup = item == .cup; hand = item == .cup ? "" : item.rawValue })
    }

    var body: some View {
        Section {
            NinjaDrop(progress: 0.7, belt: Belt(rawValue: beltRaw) ?? .white, mood: .calm, animated: false, look: look)
                .frame(width: 64, height: 84)
                .padding(.leading, look.hand == .none ? 6 : 34)
                .padding(.trailing, 22)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            let items = HandItem.allCases.filter(unlocks.allows)
            if items.count > 1 {
                Picker(selection: handChoice) {
                    ForEach(items, id: \.self) { item in
                        Text(Self.name(item)).tag(item)
                    }
                } label: {
                    Label("In the hand", systemImage: "hand.raised")
                }
                .accessibilityIdentifier("dropHand")
            } else {
                HStack {
                    Label("In the hand", systemImage: "hand.raised")
                    Spacer()
                    PremiumLink("Premium")
                }
            }
            premiumToggle("Straw hat", symbol: "sun.max", isOn: $hat)
            premiumToggle("Forehead plate", symbol: "shield", isOn: $plate)
            if unlocks.easterEgg {
                Toggle(isOn: $suit) { Label("Yellow suit", systemImage: "figure.martial.arts") }
            }
        } header: {
            Text("The drop")
        } footer: {
            Text(unlocks.cup ? "Hat, forehead plate, orb and bamboo stick are Premium."
                             : "The coffee cup is a thank-you for any tip (About › Tip jar). Hat, forehead plate, orb and bamboo stick are Premium.")
        }

        Section {
            NavigationLink { BackgroundPickerPage() } label: { Label("Today's background", systemImage: "square.on.square.dashed") }
                .accessibilityIdentifier("backgroundPicker")
            NavigationLink { AppIconPage() } label: { Label("App icon", systemImage: "app.badge") }
                .accessibilityIdentifier("appIconPicker")
        } footer: {
            Text("Zodiac backgrounds and belt icons are earned with streaks and belts, and stay once earned.")
        }
    }

    @ViewBuilder
    private func premiumToggle(_ title: LocalizedStringKey, symbol: String, isOn: Binding<Bool>) -> some View {
        if unlocks.premium {
            Toggle(isOn: isOn) { Label(title, systemImage: symbol) }
        } else {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                PremiumLink("Premium")
            }
        }
    }

    static func name(_ item: HandItem) -> LocalizedStringResource {
        switch item {
        case .none: "Nothing"
        case .cup: "Coffee cup"
        case .orb: "Orb"
        case .stick: "Bamboo stick"
        }
    }
}

/// Today's background: the waves, the 12 zodiac animals (by best streak), and two Premium ones.
struct BackgroundPickerPage: View {
    @AppStorage(SettingsKey.todayBackground) private var stored = "waves"
    @AppStorage(SettingsKey.dojoBestStreak) private var bestStreak = 0
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0

    var body: some View {
        let unlocks = Cosmetics.unlocks(bestStreak: bestStreak, bestGoalDays: bestGoalDays, prestigeLevel: prestigeLevel)
        let selected = TodayBackground(stored: stored)
        List {
            Section {
                ForEach(TodayBackground.all, id: \.self) { background in
                    let open = unlocks.allows(background)
                    Button {
                        stored = background.stored
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Dojo.card
                                TodayBackgroundView(background: background)
                            }
                            .frame(width: 64, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Self.name(background)).foregroundStyle(open ? Color.primary : Color.secondary)
                                if !open, let need = Self.requirement(background) {
                                    Text(need).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if selected == background && open {
                                Image(systemName: "checkmark").foregroundStyle(Dojo.ink)
                            } else if !open {
                                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(!open)
                }
            } footer: {
                Text("Best streak so far: \(bestStreak) days. Earned backgrounds stay when a streak breaks.")
            }
        }
        .dojoBackground()
        .navigationTitle("Today's background")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func name(_ background: TodayBackground) -> String {
        switch background {
        case .waves: String(localized: "Waves")
        case .sakura: String(localized: "Sakura")
        case .goldenDragon: String(localized: "Golden Dragon")
        case .zodiac(let animal):
            switch animal {
            case .rat: String(localized: "Rat"); case .ox: String(localized: "Ox"); case .tiger: String(localized: "Tiger")
            case .rabbit: String(localized: "Rabbit"); case .snake: String(localized: "Snake"); case .horse: String(localized: "Horse")
            case .goat: String(localized: "Goat"); case .monkey: String(localized: "Monkey"); case .rooster: String(localized: "Rooster")
            case .dog: String(localized: "Dog"); case .pig: String(localized: "Pig"); case .dragon: String(localized: "Dragon")
            }
        }
    }

    static func requirement(_ background: TodayBackground) -> String? {
        switch background {
        case .waves: nil
        case .zodiac(let animal): String(localized: "A streak of \(animal.streakDays) goal days")
        case .sakura, .goldenDragon: String(localized: "Premium")
        }
    }
}

/// The app icon: the normal one, one per coloured belt reached, and three Premium ones.
struct AppIconPage: View {
    @AppStorage(SettingsKey.dojoBestStreak) private var bestStreak = 0
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    /// nil = the normal icon. Read from iOS, which keeps the choice.
    @State private var current = UIApplication.shared.alternateIconName

    private static let belts: [Belt] = [.yellow, .orange, .green, .blue, .purple, .brown, .black, .dan1, .dan6]
    /// The Dark icon was replaced on 18 Dec 2026 by the normal icon's own iOS dark version.
    private static let retired = ["AppIconDark"]
    private static let premium: [(name: String, title: LocalizedStringResource, color: Color)] = [
        ("AppIconLight", "Light", Color(red: 0.96, green: 0.94, blue: 0.89)),
        ("AppIconGold", "Gold", Color(red: 0.82, green: 0.63, blue: 0.25)),
        ("AppIconInk", "Ink", Color(red: 0.93, green: 0.9, blue: 0.85)),
    ]

    var body: some View {
        let unlocks = Cosmetics.unlocks(bestStreak: bestStreak, bestGoalDays: bestGoalDays, prestigeLevel: prestigeLevel)
        List {
            Section {
                row(nil, title: "SipSensei", swatch: Color(red: 0.11, green: 0.27, blue: 0.56), open: true, need: nil)
            } footer: {
                Text("Follows your iPhone's dark and tinted Home Screen.")
            }
            Section("Belts") {
                ForEach(Self.belts, id: \.self) { belt in
                    row(Self.iconName(belt), title: Self.title(belt), swatch: belt.color,
                        open: unlocks.beltIcons.contains(belt), need: String(localized: "Reach the \(belt.nameInSentence)"))
                }
            }
            Section("Premium") {
                ForEach(Self.premium, id: \.name) { icon in
                    row(icon.name, title: icon.title, swatch: icon.color, open: unlocks.premium, need: String(localized: "Premium"))
                }
            }
        }
        .dojoBackground()
        .navigationTitle("App icon")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // A retired icon falls back to the normal one.
            if let current, Self.retired.contains(current) {
                try? await UIApplication.shared.setAlternateIconName(nil)
                self.current = UIApplication.shared.alternateIconName
            }
        }
    }

    static func iconName(_ belt: Belt) -> String {
        switch belt {
        case .dan1: "AppIconDan"
        case .dan6: "AppIconRedDan"
        default: "AppIcon\(String(describing: belt).capitalized)Belt"
        }
    }

    private static func title(_ belt: Belt) -> LocalizedStringResource {
        switch belt {
        case .dan1: "1st–5th Dan"
        case .dan6: "6th–10th Dan"
        default: LocalizedStringResource(stringLiteral: belt.name)
        }
    }

    private func row(_ name: String?, title: LocalizedStringResource, swatch: Color, open: Bool, need: String?) -> some View {
        Button {
            Task {
                // iOS shows its own short note that the icon changed.
                try? await UIApplication.shared.setAlternateIconName(name)
                // A new pick replaces any Premium icon set aside while locked.
                UserDefaults.standard.removeObject(forKey: SettingsKey.lockedAppIcon)
                current = UIApplication.shared.alternateIconName
            }
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 7).fill(swatch)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.secondary.opacity(0.3)))
                    .overlay(Image(systemName: "drop.fill").foregroundStyle(.white.opacity(0.9)).font(.caption))
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(open ? Color.primary : Color.secondary)
                    if !open, let need { Text(need).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if current == name && open {
                    Image(systemName: "checkmark").foregroundStyle(Dojo.ink)
                } else if !open {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                }
            }
        }
        .disabled(!open)
    }
}
