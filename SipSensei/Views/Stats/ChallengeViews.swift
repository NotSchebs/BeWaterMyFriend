import SwiftUI

/// Challenges (18 Dec 2026): the Stats card, the picker, the line on Today and the Dojo stamps.
/// Logic in `Logic/Challenges.swift`; these views only draw.
enum ChallengeText {
    static func title(_ kind: ChallengeKind, rules: HabitRules, limitMg: Double, boundary: DayBoundary) -> String {
        let time = { (minutes: Int) in
            Habits.time(minutes, on: boundary.logicalDay(for: .now), boundary: boundary).formatted(date: .omitted, time: .shortened)
        }
        return switch kind {
        case .waterEarly: String(localized: "Water before \(time(rules.waterBeforeMinutes))")
        case .noLateCaffeine: String(localized: "No caffeine after \(time(rules.caffeineCutoffMinutes))")
        case .goalReached: String(localized: "Reach your goal")
        case .alcoholFree: String(localized: "No alcohol")
        case .steady: String(localized: "No gap over \(Int(rules.maxGapHours)) h")
        case .noSoftDrinks: String(localized: "No soft or energy drinks")
        case .caffeineUnder: String(localized: "Caffeine under \(Format.mg(limitMg))")
        case .noSpending: String(localized: "Nothing spent on drinks")
        }
    }

    static func symbol(_ kind: ChallengeKind) -> String {
        switch kind {
        case .waterEarly: "sunrise"
        case .noLateCaffeine: "moon.zzz"
        case .goalReached: "target"
        case .alcoholFree: "wineglass"
        case .steady: "timer"
        case .noSoftDrinks: "bubbles.and.sparkles"
        case .caffeineUnder: "bolt"
        case .noSpending: "banknote"
        }
    }
}

/// One mark per day: kept, missed (another shape, not only colour), no data, today, still to come.
struct ChallengeMarks: View {
    /// One per day of the challenge; nil = not yet.
    var results: [HabitResult?]
    /// 0-based index of today, if it's inside the challenge.
    var today: Int?

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: min(results.count, 10))
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(Array(results.enumerated()), id: \.offset) { index, result in
                mark(result)
                    .font(.system(size: 18))
                    .frame(height: 22)
                    .overlay {
                        if index == today { Circle().stroke(Dojo.ink, lineWidth: 2).frame(width: 26, height: 26) }
                    }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func mark(_ result: HabitResult?) -> some View {
        switch result {
        case .kept: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .missed: Image(systemName: "xmark.circle").foregroundStyle(.secondary)
        case .noData: Image(systemName: "minus").foregroundStyle(.tertiary)
        case nil: Image(systemName: "circle").foregroundStyle(.quaternary)
        }
    }
}

/// The card's content. `results` covers the days so far (today included).
struct ChallengeCardContent: View {
    var log: ChallengeLog
    var title: (ChallengeKind, Double) -> String
    var results: [HabitResult]
    var dayNumber: Int
    var start: () -> Void
    var endEarly: () -> Void

    @State private var confirmEnd = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let challenge = log.active {
                active(challenge)
            } else {
                Text("Pick one rule for 7 or 30 days. A missed day never ends it.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Start a challenge", systemImage: "flag.checkered", action: start)
                    .buttonStyle(.borderedProminent)
                    .tint(Dojo.ink)
                    .accessibilityIdentifier("startChallenge")
            }
            if !log.history.isEmpty { history }
        }
        .padding(.vertical, 4)
    }

    private func active(_ challenge: Challenge) -> some View {
        let kept = results.filter { $0 == .kept }.count
        let judged = kept + results.filter { $0 == .missed }.count
        let marks: [HabitResult?] = (0..<challenge.length).map { $0 < results.count ? results[$0] : nil }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(title(challenge.kind, challenge.caffeineLimitMg), systemImage: ChallengeText.symbol(challenge.kind))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("Day \(min(dayNumber, challenge.length)) of \(challenge.length)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ChallengeMarks(results: marks, today: dayNumber <= challenge.length ? dayNumber - 1 : nil)
            HStack {
                Text(judged > 0 ? String(localized: "Kept \(kept) of \(judged) days with data") : String(localized: "Log a drink to count today."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("End early", role: .destructive) { confirmEnd = true }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .confirmationDialog("End this challenge?", isPresented: $confirmEnd, titleVisibility: .visible) {
                        Button("End challenge", role: .destructive, action: endEarly)
                    } message: {
                        Text("It goes into your history with the days so far.")
                    }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Earlier").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(log.history.suffix(3).reversed().enumerated()), id: \.offset) { _, done in
                HStack(spacing: 6) {
                    Image(systemName: done.earnsStamp ? "seal.fill" : ChallengeText.symbol(done.kind))
                        .foregroundStyle(done.earnsStamp ? Dojo.seal : .secondary)
                        .frame(width: 18)
                    Text(title(done.kind, 200)).lineLimit(1)
                    Spacer()
                    Text(done.endedEarly ? String(localized: "ended early, \(done.kept) of \(done.judged)")
                                         : String(localized: "\(done.kept) of \(done.judged)"))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.caption)
            }
        }
    }
}

/// The picker: a rule, 7 or 30 days, and the caffeine limit for "Caffeine under".
struct ChallengePicker: View {
    var title: (ChallengeKind, Double) -> String
    var start: (ChallengeKind, Int, Double) -> Void

    @State private var kind = ChallengeKind.noLateCaffeine
    @State private var length = 7
    @State private var limitMg = 200.0

    var body: some View {
        Form {
            Section {
                Picker("Length", selection: $length) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Starts today. Days without drinks don't count either way.")
            }
            Section("Rule") {
                ForEach(ChallengeKind.allCases, id: \.self, content: choice)
                if kind == .caffeineUnder {
                    Stepper(value: $limitMg, in: 50...400, step: 25) {
                        StackedValue("Daily limit", value: Format.mg(limitMg))
                    }
                }
            }
        }
        .navigationTitle("New challenge")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Start") { start(kind, length, limitMg) }
                    .accessibilityIdentifier("confirmStartChallenge")
            }
        }
    }
}

extension ChallengePicker {
    private func choice(_ option: ChallengeKind) -> some View {
        let name: String = title(option, limitMg)
        return ChallengeChoiceRow(title: name, symbol: ChallengeText.symbol(option), selected: option == kind)
            .contentShape(Rectangle())
            .onTapGesture { kind = option }
    }
}

struct ChallengeChoiceRow: View {
    var title: String
    var symbol: String
    var selected: Bool

    var body: some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(Dojo.ink).frame(width: 26)
            Text(title)
            Spacer()
            if selected { Image(systemName: "checkmark").foregroundStyle(Dojo.ink).fontWeight(.semibold) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Under the drop on Today, only while a challenge runs.
struct ChallengeTodayLine: View {
    var text: String

    var body: some View {
        Label(text, systemImage: "flag.checkered")
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

/// A red seal per 30-day challenge kept on at least 80 % of the days with data.
struct ChallengeStamp: View {
    var symbol: String
    var date: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Dojo.seal, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(.white.opacity(0.8), lineWidth: 1.5).padding(4))
                .rotationEffect(.degrees(-4))
            Text(date).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// The Stats card (current period only). Uses the drinks Stats already holds (the last 10 weeks),
/// which always cover a running challenge.
struct ChallengesCard: View {
    var data: StatsCardData
    @AppStorage(SettingsKey.challenges) private var stored = ""
    @State private var picking = false

    var body: some View {
        let log = ChallengeLog(stored: stored)
        let title = { (kind: ChallengeKind, mg: Double) in
            ChallengeText.title(kind, rules: data.habitRules, limitMg: mg, boundary: data.boundary)
        }
        ChallengeCardContent(log: log, title: title, results: log.active.map(results) ?? [],
                             dayNumber: log.active.map { Challenges.dayNumber($0, today: data.today, calendar: data.calendar) } ?? 1,
                             start: { picking = true }, endEarly: { end(log) })
            // A challenge that ended while the app was open moves into the history here.
            .task(id: data.today) { settle() }
            .sheet(isPresented: $picking) {
                NavigationStack {
                    ChallengePicker(title: title) { kind, length, limit in
                        var log = ChallengeLog(stored: stored)
                        log.active = Challenge(kind: kind, length: length,
                                               startKey: DayGoals.key(for: data.today, calendar: data.calendar), caffeineLimitMg: limit)
                        stored = log.stored
                        picking = false
                    }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { picking = false } } }
                }
            }
    }

    /// The days so far, today included.
    private func results(_ challenge: Challenge) -> [HabitResult] {
        Challenges.days(challenge, calendar: data.calendar).filter { $0 <= data.today }.map {
            Challenges.result(challenge, day: $0, entries: data.allEntries, goals: data.goals, rules: data.habitRules, boundary: data.boundary)
        }
    }

    private func settle() {
        var log = ChallengeLog(stored: stored)
        guard let challenge = log.active, Challenges.isOver(challenge, today: data.today, calendar: data.calendar) else { return }
        log.history.append(Challenges.finish(challenge, results: results(challenge), endedEarly: false))
        log.active = nil
        stored = log.stored
    }

    private func end(_ log: ChallengeLog) {
        guard let challenge = log.active else { return }
        var log = log
        log.history.append(Challenges.finish(challenge, results: results(challenge), endedEarly: true))
        log.active = nil
        stored = log.stored
    }
}
