import Charts
import SwiftData
import SwiftUI

/// The estimated caffeine over a stretch of time, with "now" and bedtime marked.
/// Used by Caffeine today and the Caffeine page.
struct CaffeineCurveChart: View {
    var curve: [StatsExtras.CaffeinePoint]
    var bedtime: Date
    /// nil on past days.
    var now: Date?

    var body: some View {
        let top = max(curve.map(\.mg).max() ?? 0, 100)
        Chart {
            ForEach(curve) { point in
                AreaMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                    .foregroundStyle(DrinkTint.coffee.color.opacity(0.25))
                LineMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                    .foregroundStyle(DrinkTint.coffee.color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let now {
                RuleMark(x: .value("Now", now))
                    .foregroundStyle(.secondary)
            }
            RuleMark(x: .value("Bedtime", bedtime))
                .foregroundStyle(.primary)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .annotation(position: .top, alignment: .trailing) {
                    Image(systemName: "bed.double.fill").font(.caption2).foregroundStyle(.secondary)
                }
        }
        .chartYScale(domain: 0...(top * 1.2))
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour()) }
        }
        .chartYAxisLabel("mg")
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Estimated caffeine through the day")
    }
}

/// The link at the bottom of the Caffeine card. A sheet, not a navigation link: a link would
/// make the whole card one row.
struct CaffeinePageLink: View {
    var boundary: DayBoundary
    @State private var showPage = false

    var body: some View {
        Button("Latest coffee, past days and sleep", systemImage: "cup.and.saucer") { showPage = true }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
            .tint(Dojo.ink)
            .accessibilityIdentifier("openCaffeinePage")
            .sheet(isPresented: $showPage) {
                NavigationStack {
                    CaffeinePage(boundary: boundary)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPage = false } } }
                }
            }
    }
}

enum CaffeineText {
    /// The free "latest coffee" line (step 4: free on Caffeine today and the page).
    static func latestCoffee(entries: [DrinkEntry], today: Date, bedtime: Date, speed: CaffeineSpeed, now: Date = .now) -> String {
        let already = StatsExtras.caffeineLeft(entries: entries, at: bedtime, speed: speed)
        let bed = bedtime.formatted(date: .omitted, time: .shortened)
        guard let latest = CaffeineInsights.latestCoffee(alreadyAtBedtime: already, bedtime: bedtime, speed: speed) else {
            return String(localized: "Today's caffeine already leaves about \(Format.mg(already)) at bedtime (\(bed)).")
        }
        if latest <= now {
            return String(localized: "Another coffee today would leave more than \(Format.mg(CaffeineInsights.bedtimeLimitMg)) at bedtime (\(bed)).")
        }
        return String(localized: "A \(Format.mg(CaffeineInsights.referenceMg)) coffee before \(latest.formatted(date: .omitted, time: .shortened)) leaves under \(Format.mg(CaffeineInsights.bedtimeLimitMg)) at bedtime (\(bed)).")
    }
}

/// The Caffeine page, opened from the Caffeine card. Fetches 12 weeks of drinks (and nights from
/// Health, if allowed) once when it opens.
struct CaffeinePage: View {
    var boundary: DayBoundary
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.useHealthSleep) private var useHealthSleep = false
    @State private var entries: [DrinkEntry]?
    @State private var nights: [Sleep.Night]?

    var body: some View {
        Group {
            if let entries {
                CaffeinePageContent(entries: entries, nights: useHealthSleep ? nights : nil, boundary: boundary,
                                    today: boundary.logicalDay(for: .now))
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Caffeine")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let start = boundary.calendar.date(byAdding: .weekOfYear, value: -12, to: boundary.logicalDay(for: .now)) ?? .now
            let from = boundary.interval(forLogicalDay: start).start.addingTimeInterval(-24 * 3600)
            entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from }))) ?? []
            guard useHealthSleep, !AppEnvironment.isUITest else { nights = []; return }
            nights = Sleep.nights(from: await HealthReader.shared.asleepIntervals(in: DateInterval(start: from, end: .now)))
        }
    }
}

struct CaffeinePageContent: View {
    var entries: [DrinkEntry]
    /// nil when sleep from Health is off.
    var nights: [Sleep.Night]?
    var boundary: DayBoundary
    var today: Date
    var now: Date = .now

    @AppStorage(SettingsKey.caffeineSpeed) private var speedRaw: String?
    @AppStorage(SettingsKey.bedtimeMinutes) private var bedtimeSetting = 23 * 60
    /// 0 = today; older days are Premium.
    @State private var daysBack = 0
    @State private var showPremium = false

    var body: some View {
        let speed = CaffeineSpeed.stored(speedRaw)
        let caffeinated = entries.filter { $0.caffeineMg > 0 }
        let todayBedtime = Sleep.bedtime(bedtimeSetting, on: today, boundary: boundary)
        List {
            Section {
                Text(CaffeineText.latestCoffee(entries: caffeinated, today: today, bedtime: todayBedtime, speed: speed, now: now))
            } header: {
                Text("Latest coffee today")
            } footer: {
                Text("A rough guide from your bedtime and caffeine speed (Settings › Stats). Not medical advice.")
            }
            daySection(caffeinated, speed: speed)
            Section {
                nightsContent
                    .premiumPreview(true)
            } header: {
                premiumHeader("Before poor nights")
            }
            Section {
                trendChart(caffeinated)
                    .frame(height: 150)
                    .padding(.vertical, 6)
                    .premiumPreview(true)
            } header: {
                premiumHeader("Last caffeine of the day")
            } footer: {
                Text("Weekly average over 12 weeks.")
            }
        }
        .dojoBackground()
        .sheet(isPresented: $showPremium) {
            NavigationStack {
                PremiumPage()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPremium = false } } }
            }
        }
    }

    private func daySection(_ caffeinated: [DrinkEntry], speed: CaffeineSpeed) -> some View {
        let calendar = boundary.calendar
        let day = calendar.date(byAdding: .day, value: -daysBack, to: today) ?? today
        let start = boundary.interval(forLogicalDay: day).start
        let bedtime = Sleep.bedtime(bedtimeSetting, on: day, boundary: boundary)
        let end = daysBack == 0 ? max(bedtime, now).addingTimeInterval(3600) : max(bedtime.addingTimeInterval(3600), boundary.interval(forLogicalDay: day).end)
        let relevant = caffeinated.filter { $0.timestamp >= start.addingTimeInterval(-24 * 3600) && $0.timestamp < end }
        let oldest = calendar.date(byAdding: .weekOfYear, value: -12, to: today) ?? today
        return Section {
            HStack {
                Button("Earlier day", systemImage: "chevron.left") {
                    if PremiumAccess.isUnlocked(.stats) { daysBack += 1 } else { showPremium = true }
                }
                .disabled(day <= oldest)
                Text(daysBack == 0 ? String(localized: "Today") : day.formatted(.dateTime.weekday(.wide).day().month()))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                Button("Later day", systemImage: "chevron.right") { daysBack -= 1 }
                    .disabled(daysBack == 0)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .listRowSeparator(.hidden)
            .accessibilityIdentifier("caffeineDayNav")
            CaffeineCurveChart(curve: StatsExtras.caffeineCurve(entries: relevant, from: start, to: end, speed: speed),
                               bedtime: bedtime, now: daysBack == 0 ? now : nil)
                .frame(height: 150)
            let atBed = StatsExtras.caffeineLeft(entries: relevant, at: bedtime, speed: speed)
            StackedValue("At bedtime (\(bedtime.formatted(date: .omitted, time: .shortened)))", value: Format.mg(atBed))
        } header: {
            Text("Caffeine through the day")
        } footer: {
            Text("Today is free; earlier days are Premium.")
        }
    }

    @ViewBuilder
    private var nightsContent: some View {
        if let nights {
            if let split = CaffeineInsights.beforeNights(nights, entries: entries, boundary: boundary) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        tile(Format.mg(split.poorMg), "before nights under 6.5 h (\(split.poorNights))")
                        tile(Format.mg(split.goodMg), "before the other nights (\(split.goodNights))")
                    }
                    Text("Caffeine on the day before. A pattern, not proof.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Needs at least \(CaffeineInsights.minimumNights) nights from Apple Health after days with drinks, with some shorter and some longer nights.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("Turn on \"Use sleep from Apple Health\" in Settings › Stats to compare your nights.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func trendChart(_ caffeinated: [DrinkEntry]) -> some View {
        let points = CaffeineInsights.lastCoffeeTrend(entries: caffeinated, today: today, boundary: boundary)
            .compactMap { point in point.minutes.map { (point.weekStart, $0) } }
        let dayStart = boundary.interval(forLogicalDay: today).start
        return Chart(points, id: \.0) { week, minutes in
            LineMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Last caffeine", minutes))
                .foregroundStyle(DrinkTint.coffee.color)
            PointMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Last caffeine", minutes))
                .foregroundStyle(DrinkTint.coffee.color)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) {
                        Text(dayStart.addingTimeInterval(minutes * 60).formatted(date: .omitted, time: .shortened))
                    }
                }
            }
        }
        .chartXAxis { AxisMarks(values: .stride(by: .weekOfYear, count: 4)) { _ in AxisValueLabel(format: .dateTime.day().month()) } }
        .overlay { if points.isEmpty { Text("No caffeine in the last 12 weeks.").font(.subheadline).foregroundStyle(.secondary) } }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Average time of the last caffeine each week")
    }

    private func premiumHeader(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 4) { Text(title); PremiumSeal(); PremiumLock() }
    }

    private func tile(_ value: String, _ title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
