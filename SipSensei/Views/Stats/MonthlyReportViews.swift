import Charts
import SwiftData
import SwiftUI

/// One month's report page (step 6). Always light on paper, a fixed width, so the image and
/// the PDF look the same as on screen.
struct MonthlyReportPage: View {
    static let width: CGFloat = 420

    var report: MonthlyReports.Report
    var belt: Belt
    /// Fixed for the image and PDF; nil on screen, to fit the phone.
    var width: CGFloat? = MonthlyReportPage.width
    var includeAlcohol = true
    var includeMoney = true
    var currency = "CHF"

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if report.hasData {
                water
                if !report.tintTotals.isEmpty { drinks }
                if report.caffeinePerDay != nil { caffeine }
                if includeAlcohol && report.hasAlcohol { alcohol }
                if includeMoney && report.spend.hasData { money }
                if !report.stamps.isEmpty { stamps }
            }
            Text("SipSensei · estimates, not medical advice")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .background(Dojo.paper)
        .environment(\.colorScheme, .light)
        .fontDesign(.rounded)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 22) {
            NinjaDrop(progress: min(report.summary.goalShare ?? 0, 1), belt: belt, mood: .calm, animated: false)
                .frame(width: 50, height: 66)
            VStack(alignment: .leading, spacing: 4) {
                Text(report.month.formatted(.dateTime.month(.wide).year()))
                    .font(.title.bold())
                Text(headline).font(.headline)
                Text(cheer).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var headline: String {
        report.hasData ? String(localized: "Goal on \(report.goalDays) of \(report.loggedDays) days")
                       : String(localized: "No drinks logged this month.")
    }

    /// The drop only cheers.
    private var cheer: String {
        let share = report.summary.goalShare ?? 0
        if share >= 0.8 { return String(localized: "A strong month. Well trained.") }
        if share >= 0.5 { return String(localized: "A steady month. Keep the rhythm.") }
        return String(localized: "Every sip counts. On to the next month.")
    }

    // MARK: Sections

    private var water: some View {
        section("Water", symbol: "drop.fill") {
            HStack(alignment: .top) {
                tile(report.averageML.map { Format.volume($0) } ?? "–", "a day on average",
                     change: change(report.averageML, report.previous?.averageML))
                tile("\(report.longestGoalRun)", "days in a row with the goal")
                tile("\(report.loggedDays)", "days with drinks")
            }
            Chart(report.points) { point in
                BarMark(x: .value("Day", point.day, unit: .day), y: .value("ml", point.ml ?? 0))
                    .foregroundStyle(point.goalReached ? Dojo.ink : DrinkTint.water.color)
                    .cornerRadius(2)
                RectangleMark(x: .value("Day", point.day, unit: .day), y: .value("Goal", point.goalML), height: 1.5)
                    .foregroundStyle(Color.primary.opacity(0.4))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisValueLabel(format: .dateTime.day()) } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel { if let ml = value.as(Double.self) { Text(Format.volume(ml)) } }
            } }
            .frame(height: 110)
            .accessibilityLabel("Water each day, with each day's goal")
        }
    }

    private var drinks: some View {
        let total = report.tintTotals.reduce(0) { $0 + $1.ml }
        let top = report.tintTotals.sorted { $0.ml > $1.ml }.prefix(5)
        return section("What you drank", symbol: "chart.pie.fill") {
            HStack(spacing: 16) {
                Chart(report.tintTotals, id: \.tint) { slice in
                    SectorMark(angle: .value("ml", slice.ml), innerRadius: .ratio(0.6), angularInset: 1.5)
                        .foregroundStyle(slice.tint.ringColor)
                }
                .frame(width: 80, height: 80)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(top), id: \.tint) { slice in
                        HStack(spacing: 6) {
                            Circle().fill(slice.tint.ringColor).frame(width: 8, height: 8)
                            Text(slice.tint.displayName).font(.caption)
                            Spacer()
                            Text(Format.percent(total > 0 ? slice.ml / total : 0)).font(.caption).monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private var caffeine: some View {
        section("Caffeine", symbol: "cup.and.saucer.fill") {
            HStack(alignment: .top) {
                tile(Format.mg(report.caffeinePerDay ?? 0), "a day with caffeine",
                     change: change(report.caffeinePerDay, report.previous?.caffeinePerDay))
                tile(report.lastCaffeineMinutes.map { StatsCardViews.clock($0, on: report.month) } ?? "–", "last caffeine, usually")
            }
        }
    }

    private var alcohol: some View {
        section("Alcohol", symbol: "wineglass.fill") {
            HStack(alignment: .top) {
                tile(Format.standardDrinks(report.standardDrinks), "standard drinks",
                     change: change(report.standardDrinks, report.previous?.standardDrinks))
                tile("\(report.alcoholFreeDays)", "alcohol-free days")
            }
        }
    }

    private var money: some View {
        section("Money", symbol: "banknote.fill") {
            HStack(alignment: .top) {
                tile(report.spend.total.formatted(.currency(code: currency)), "spent on drinks",
                     change: change(report.spend.total, report.previous?.spent))
                if let first = report.spend.byDrink.first {
                    tile(first.name, "most spent on")
                }
            }
        }
    }

    private var stamps: some View {
        section("Challenge stamps", symbol: "seal.fill") {
            HStack(spacing: 12) {
                ForEach(report.stamps, id: \.self) { kind in
                    ChallengeStamp(symbol: ChallengeText.symbol(kind), date: String(localized: "30 days"))
                }
            }
        }
    }

    // MARK: Parts

    private func section<Content: View>(_ title: LocalizedStringKey, symbol: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.subheadline.bold()).foregroundStyle(Dojo.ink)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Dojo.card, in: .rect(cornerRadius: 14))
    }

    private func tile(_ value: String, _ title: LocalizedStringKey, change: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                if let change { Text(change).font(.caption2.bold()).foregroundStyle(.secondary) }
            }
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "↑ 12 %" / "↓ 8 %" against last month; nothing under 5 % or without last month.
    private func change(_ now: Double?, _ before: Double?) -> String? {
        guard let now, let percent = StatsExtras.changePercent(now: now, before: before), abs(percent) >= 5 else { return nil }
        return "\(percent > 0 ? "↑" : "↓") \(Int(abs(percent).rounded())) %"
    }
}

// MARK: Settings › Stats › Monthly reports

/// Finished months, newest first. Each row works out its own line when it appears, so a long
/// history is never summarised in one go.
struct MonthlyReportsPage: View {
    @Environment(\.modelContext) private var context
    @State private var months: [Date]?

    var body: some View {
        List {
            if let months {
                if months.isEmpty {
                    Text("Your first report is ready after your first full month.")
                        .foregroundStyle(.secondary)
                } else {
                    Section {
                        ForEach(months, id: \.self) { month in
                            NavigationLink { MonthlyReportScreen(month: month) } label: { MonthlyReportRow(month: month) }
                        }
                    } footer: {
                        Text("A month's report is ready on the 1st of the next month.")
                    }
                }
            }
        }
        .dojoBackground()
        .navigationTitle("Monthly reports")
        .task {
            let boundary = DayBoundary.current(defaults: .standard)
            var first = FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)])
            first.fetchLimit = 1
            let firstDay = (try? context.fetch(first))?.first.map { boundary.logicalDay(for: $0.timestamp) }
            months = MonthlyReports.finishedMonths(firstDay: firstDay, today: boundary.logicalDay(for: .now),
                                                   calendar: boundary.calendar)
        }
    }
}

private struct MonthlyReportRow: View {
    var month: Date
    @Environment(\.modelContext) private var context
    @State private var line: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
            Text(line ?? " ").font(.subheadline).foregroundStyle(.secondary)
        }
        .task {
            guard let report = MonthlyReportLoader.load(month: month, context: context, withPrevious: false) else { return }
            line = report.hasData ? String(localized: "Goal on \(report.goalDays) of \(report.loggedDays) days")
                                  : String(localized: "No drinks logged")
        }
    }
}

/// Fetches only the month (and the month before, for the comparison).
enum MonthlyReportLoader {
    /// The month-end pop-up, on opening the app: the month to announce (Premium only), or nil.
    /// Marks the month as seen either way, so a free user who buys later isn't shown an old one.
    static func announcement(context: ModelContext, defaults: UserDefaults = .standard) -> Date? {
        let boundary = DayBoundary.current(defaults: defaults)
        let calendar = boundary.calendar
        let today = boundary.logicalDay(for: .now)
        guard let current = calendar.dateInterval(of: .month, for: today)?.start,
              let lastMonth = calendar.date(byAdding: .month, value: -1, to: current) else { return nil }
        let lower = boundary.interval(forLogicalDay: lastMonth).start
        let upper = boundary.interval(forLogicalDay: current).start
        var any = FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= lower && $0.timestamp < upper })
        any.fetchLimit = 1
        let hadDrinks = ((try? context.fetchCount(any)) ?? 0) > 0
        let result = MonthlyReports.announcement(today: today, lastSeen: defaults.string(forKey: SettingsKey.monthlyReportSeen),
                                                 lastMonthHadDrinks: hadDrinks, calendar: calendar)
        defaults.set(result.seen, forKey: SettingsKey.monthlyReportSeen)
        return PremiumAccess.isUnlocked(.stats) ? result.month : nil
    }

    static func load(month: Date, context: ModelContext, withPrevious: Bool = true,
                     defaults: UserDefaults = .standard) -> MonthlyReports.Report? {
        let boundary = DayBoundary.current(defaults: defaults)
        let calendar = boundary.calendar
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let from = calendar.date(byAdding: .month, value: withPrevious ? -1 : 0, to: start),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
        let lower = boundary.interval(forLogicalDay: from).start
        let upper = boundary.interval(forLogicalDay: end).start
        let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= lower && $0.timestamp < upper }))) ?? []
        let fromKey = DayGoals.key(for: from, calendar: calendar)
        let endKey = DayGoals.key(for: end, calendar: calendar)
        let rows = (try? context.fetch(FetchDescriptor<DayGoal>(predicate: #Predicate { $0.dayKey >= fromKey && $0.dayKey < endKey }))) ?? []
        let todayGoal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
        let goals = DayGoals.make(rows: rows, todayGoal: todayGoal, today: boundary.logicalDay(for: .now), calendar: calendar)
        let log = ChallengeLog(stored: defaults.string(forKey: SettingsKey.challenges) ?? "")
        return MonthlyReports.make(month: start, entries: entries, goals: goals, boundary: boundary,
                                   challenges: log.history, withPrevious: withPrevious)
    }
}

/// One report: the share switches, the page and Share (image or PDF). Locked: blurred, no sharing.
struct MonthlyReportScreen: View {
    var month: Date
    @Environment(\.modelContext) private var context
    @State private var report: MonthlyReports.Report?

    var body: some View {
        Group {
            if let report {
                MonthlyReportContent(report: report)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(month.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .task { report = MonthlyReportLoader.load(month: month, context: context) }
    }
}

struct MonthlyReportContent: View {
    var report: MonthlyReports.Report
    @AppStorage(SettingsKey.reportIncludesAlcohol) private var includeAlcohol = true
    @AppStorage(SettingsKey.reportIncludesMoney) private var includeMoney = true
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeBaseGoalDays) private var prestigeBase = 0
    @State private var files: (image: URL, pdf: URL)?

    private var unlocked: Bool { PremiumAccess.isUnlocked(.stats) }

    private var page: MonthlyReportPage {
        MonthlyReportPage(report: report, belt: Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0)),
                          includeAlcohol: includeAlcohol, includeMoney: includeMoney, currency: currency)
    }

    private var onScreen: MonthlyReportPage {
        var page = page
        page.width = nil
        return page
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if unlocked && (report.hasAlcohol || report.spend.hasData) {
                    VStack(spacing: 0) {
                        if report.hasAlcohol { Toggle("Include alcohol", isOn: $includeAlcohol).padding(.vertical, 10) }
                        if report.hasAlcohol && report.spend.hasData { Divider() }
                        if report.spend.hasData { Toggle("Include money", isOn: $includeMoney).padding(.vertical, 10) }
                    }
                    .padding(.horizontal, 16)
                    .background(Dojo.card, in: .rect(cornerRadius: 14))
                }
                onScreen
                .clipShape(.rect(cornerRadius: 14))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .premiumPreview(true)
            }
            .padding()
        }
        .dojoBackground()
        .toolbar {
            if unlocked, let files {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ShareLink(item: files.image) { Label("Share as image", systemImage: "photo") }
                        ShareLink(item: files.pdf) { Label("Share as PDF", systemImage: "doc.richtext") }
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("shareMonthlyReport")
                }
            }
        }
        .task(id: "\(includeAlcohol)\(includeMoney)") { if unlocked { files = MonthlyReportExport.files(page, month: report.month) } }
    }
}

/// The page as PNG (3×) and as an A4 PDF, in the temporary folder.
enum MonthlyReportExport {
    static func files(_ page: MonthlyReportPage, month: Date) -> (image: URL, pdf: URL)? {
        let name = String(localized: "SipSensei \(month.formatted(.dateTime.month(.wide).year()))")
        let folder = FileManager.default.temporaryDirectory
        let image = folder.appendingPathComponent("\(name).png")
        let pdf = folder.appendingPathComponent("\(name).pdf")
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData(), (try? data.write(to: image)) != nil else { return nil }
        // A4 in points; the page is scaled to fit the width (or the height, if it's very long).
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(url: pdf as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        renderer.render { size, draw in
            let scale = min(box.width / size.width, box.height / size.height)
            context.beginPDFPage(nil)
            context.translateBy(x: (box.width - size.width * scale) / 2, y: box.height - size.height * scale)
            context.scaleBy(x: scale, y: scale)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
        return (image, pdf)
    }
}
