import SwiftUI

/// The ninja drop's dojo: current rank, training stats, all belts and Dan
/// ranks, and the optional prestige once the 10th Dan is reached.
struct DojoView: View {
    var progress: Double
    var layers: [FillLayer]
    var mood: CompanionMood
    var belt: Belt
    var stats: DojoStats
    /// Goal days counted for ranks (the highest ever reached, since the last prestige).
    var goalDays: Int
    var prestige: Int
    var onPrestige: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmPrestige = false
    @AppStorage(SettingsKey.challenges) private var challengesStored = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
                        .listRowBackground(
                            ZStack {
                                Dojo.card
                                SeigaihaPattern().opacity(0.08)
                            }
                        )
                }

                Section("Training") {
                    StatTileRow {
                        StatTile(title: "Goal days", value: "\(goalDays)", symbol: "checkmark.seal.fill")
                        StatTile(title: "Streak", value: "\(stats.currentStreak)", symbol: "flame.fill")
                        StatTile(title: "Best streak", value: "\(stats.bestStreak)", symbol: "trophy.fill")
                    }
                    .padding(.vertical, 4)
                }

                let stamps = ChallengeLog(stored: challengesStored).history.filter(\.earnsStamp)
                if !stamps.isEmpty {
                    Section {
                        ScrollView(.horizontal) {
                            HStack(spacing: 16) {
                                ForEach(Array(stamps.enumerated()), id: \.offset) { _, stamp in
                                    ChallengeStamp(symbol: ChallengeText.symbol(stamp.kind),
                                                   date: Challenges.day(fromKey: stamp.startKey, calendar: .current)?
                                                       .formatted(.dateTime.month(.abbreviated).year()) ?? "")
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .scrollIndicators(.hidden)
                    } header: {
                        Text("Challenge stamps")
                    } footer: {
                        Text("One for each 30-day challenge kept on at least 80 % of the days with data.")
                    }
                }

                Section("Belts") {
                    ForEach(Belt.allCases.filter { !$0.isDan }, id: \.self) { item in
                        rankRow(item)
                    }
                }

                Section {
                    ForEach(Belt.allCases.filter(\.isDan), id: \.self) { item in
                        rankRow(item)
                    }
                } header: {
                    Text("Dan ranks")
                } footer: {
                    Text(belt.isDan || belt == .black
                         ? "Black belt is only the beginning."
                         : "Unlock after the black belt. Black belt is only the beginning.")
                }

                if DojoProgress.canPrestige(belt) {
                    Section {
                        Button("Begin again with prestige ★\(prestige + 1)") {
                            confirmPrestige = true
                        }
                        .foregroundStyle(Dojo.seal)
                    } footer: {
                        Text("Start the ranks again at white belt and earn a permanent prestige seal. Your history and goal days are kept.")
                    }
                }
            }
            .dojoBackground()
            .navigationTitle("Dojo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Start again at white belt?", isPresented: $confirmPrestige, titleVisibility: .visible) {
                Button("Begin again", role: .destructive) {
                    onPrestige()
                    dismiss()
                }
            } message: {
                Text("You'll get the prestige seal ★\(prestige + 1) and keep it forever. Your drinks, history and goal days stay; only the ranks start over.")
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            NinjaDrop(progress: progress, belt: belt, layers: layers, mood: mood, prestige: prestige)
                .frame(width: 110, height: 145)
                .padding(.top, 8)
            Text(belt.title)
                .font(.title2.bold())
            HStack(spacing: 6) {
                BeltBadge(belt: belt)
                Text([belt.name, belt.japaneseName].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                if prestige > 0 {
                    Text("★\(prestige)")
                        .font(.subheadline.bold())
                        .foregroundStyle(Dojo.seal)
                }
            }
            if let next = belt.next {
                let done = goalDays - belt.requiredGoalDays
                let needed = next.requiredGoalDays - belt.requiredGoalDays
                ProgressView(value: Double(max(done, 0)), total: Double(needed))
                    .tint(next == .white ? Dojo.ink : next.color)
                    .padding(.horizontal)
                Text(next.isDan ? "\(needed - done) more goal days to \(next.nameInSentence)"
                                : "\(needed - done) more goal days to the \(next.nameInSentence)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Highest rank reached.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }

    private func rankRow(_ item: Belt) -> some View {
        HStack(spacing: 12) {
            BeltBadge(belt: item)
                .scaleEffect(1.3)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text([item.name, item.japaneseName].compactMap { $0 }.joined(separator: " · "))
                Text(item == .white ? item.title : String(localized: "\(item.title) · \(item.requiredGoalDays) goal days"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if item <= belt {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(Dojo.seal)
            } else {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
            }
        }
        .opacity(item <= belt ? 1 : 0.6)
    }
}

/// Shown once when a new rank is earned.
struct BeltEarnedView: View {
    var belt: Belt
    @Environment(\.dismiss) private var dismiss
    @State private var appear = false
    /// Black belt only: after the congratulations, the drop passes on the quote.
    @State private var showQuote = false

    var body: some View {
        Group {
            if showQuote {
                BlackBeltQuoteView { dismiss() }
                    .transition(.opacity)
            } else {
                congratulations
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Dojo.paper)
    }

    private var congratulations: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                SeigaihaPattern().opacity(0.12).frame(width: 260, height: 180).mask(Circle())
                NinjaDrop(progress: 1, belt: belt)
                    .frame(width: 120, height: 158)
                    .scaleEffect(appear ? 1 : 0.4)
                    .rotationEffect(.degrees(appear ? 0 : -20))
            }
            Text(belt.isDan ? "New Dan rank!" : "New belt!")
                .font(.headline)
                .foregroundStyle(Dojo.seal)
            Text(belt.name)
                .font(.largeTitle.bold())
            Text("You are now a \(belt.title).")
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                if belt == .black {
                    withAnimation(.easeInOut(duration: 0.4)) { showQuote = true }
                } else {
                    dismiss()
                }
            } label: {
                Text(belt == .black ? "Continue" : "Keep flowing")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal)
        }
        .padding()
        .haptic(.success, trigger: appear)
        .onAppear {
            withAnimation(.spring(duration: 0.8, bounce: 0.5)) { appear = true }
        }
    }
}

/// After the black belt congratulations: one centered line fades in and out, then
/// the quote fades in. The drop sits at the bottom. Tapping skips to the quote.
struct BlackBeltQuoteView: View {
    var onDone: () -> Void

    private enum Phase { case line, quote }

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var phase = Phase.line
    @State private var textVisible = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Group {
                switch phase {
                case .line:
                    Text(CompanionLines.blackBeltLine)
                        .font(.title2.weight(.semibold))
                case .quote:
                    VStack(spacing: 16) {
                        Text(CompanionLines.laoTzuQuote)
                            // A named font: the app's rounded design would override a system serif.
                            .font(.custom("Georgia-Italic", size: 21, relativeTo: .title3))
                            .lineSpacing(6)
                        VStack(spacing: 4) {
                            Text("— Lao Tzu")
                                .font(.custom("Georgia", size: 15, relativeTo: .subheadline))
                            Text("(trans. Stephen Mitchell)")
                                .font(.custom("Georgia", size: 12, relativeTo: .caption))
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 12)
            .opacity(textVisible ? 1 : 0)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            Spacer()

            NinjaDrop(progress: 1, belt: .black)
                .frame(width: 84, height: 110)
                .padding(.trailing, 14)  // the tails stick out to the right

            Button(action: onDone) {
                Text("Keep flowing")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal)
            // Reserves its place from the start, so nothing shifts when it appears.
            .opacity(phase == .quote && textVisible ? 1 : 0)
            .disabled(phase != .quote)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture { showQuote() }
        .task(id: phase) { await play() }
    }

    private func showQuote() {
        guard phase != .quote else { return }
        textVisible = false
        phase = .quote
    }

    private func play() async {
        switch phase {
        case .line:
            // VoiceOver reads at its own pace, so it goes straight to the quote.
            if voiceOver { showQuote(); return }
            withAnimation(.easeIn(duration: 0.8)) { textVisible = true }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.7)) { textVisible = false }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            showQuote()
        case .quote:
            withAnimation(.easeIn(duration: 1.2)) { textVisible = true }
        }
    }
}

#Preview("Dojo") {
    DojoView(progress: 0.7, layers: [FillLayer(tint: .water, fraction: 0.5), FillLayer(tint: .coffee, fraction: 0.2)],
             mood: .hyper, belt: .dan2, stats: DojoStats(goalDays: 210, currentStreak: 12, bestStreak: 40),
             goalDays: 210, prestige: 1, onPrestige: {})
}

#Preview("Belt earned") {
    BeltEarnedView(belt: .dan1)
}
