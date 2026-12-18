import Charts
import SwiftData
import SwiftUI

/// The link at the bottom of the Alcohol card (a sheet, so the card stays one card).
struct AlcoholPageLink: View {
    var boundary: DayBoundary
    @State private var showPage = false

    var body: some View {
        Button("Weekly limit, streaks and cost", systemImage: "wineglass") { showPage = true }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
            .tint(Dojo.ink)
            .accessibilityIdentifier("openAlcoholPage")
            .sheet(isPresented: $showPage) {
                NavigationStack {
                    AlcoholPage(boundary: boundary)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPage = false } } }
                }
            }
    }
}

/// "This week: 3.0 of 7.0" on the Alcohol card, only when a weekly limit is set (free).
struct AlcoholWeekLine: View {
    var entries: [DrinkEntry]
    var boundary: DayBoundary
    var today: Date
    @AppStorage(SettingsKey.alcoholWeeklyLimit) private var limit = 0.0

    var body: some View {
        if limit > 0 {
            let week = AlcoholInsights.thisWeek(AlcoholInsights.dayTotals(entries: entries, boundary: boundary),
                                                today: today, calendar: boundary.calendar)
            StackedValue("This week", value: String(localized: "\(Format.standardDrinks(week)) of \(Format.standardDrinks(limit))"))
        }
    }
}

/// The Alcohol page. Fetches the last 12 months of drinks once when it opens.
struct AlcoholPage: View {
    var boundary: DayBoundary
    @Environment(\.modelContext) private var context
    @State private var entries: [DrinkEntry]?

    var body: some View {
        Group {
            if let entries {
                AlcoholPageContent(entries: entries, boundary: boundary, today: boundary.logicalDay(for: .now))
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Alcohol")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let start = boundary.calendar.date(byAdding: .month, value: -12, to: boundary.logicalDay(for: .now)) ?? .now
            let from = boundary.interval(forLogicalDay: start).start
            entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from }))) ?? []
        }
    }
}

struct AlcoholPageContent: View {
    var entries: [DrinkEntry]
    var boundary: DayBoundary
    var today: Date

    @AppStorage(SettingsKey.alcoholWeeklyLimit) private var limit = 0.0
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"

    var body: some View {
        let totals = AlcoholInsights.dayTotals(entries: entries, boundary: boundary)
        let streaks = AlcoholInsights.streaks(totals)
        let week = AlcoholInsights.thisWeek(totals, today: today, calendar: boundary.calendar)
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(limit > 0 ? "\(Format.standardDrinks(week)) of \(Format.standardDrinks(limit))"
                                   : "\(Format.standardDrinks(week))")
                        .font(.title3.bold())
                        .monospacedDigit()
                    if limit > 0 {
                        ProgressView(value: min(week / limit, 1)).tint(Dojo.ink)
                    }
                }
                Stepper(value: $limit, in: 0...40, step: 1) {
                    StackedValue("Weekly limit", value: limit > 0 ? Format.standardDrinks(limit) : String(localized: "None"))
                }
                .accessibilityIdentifier("alcoholWeeklyLimit")
            } header: {
                Text("This week")
            } footer: {
                Text("Optional, in standard drinks (10 g of alcohol). Pick what suits you: Switzerland's official guidance is being revised and gives no numbers for now. Not medical advice.")
            }
            Section("Alcohol-free") {
                HStack(alignment: .top) {
                    tile("\(streaks.current)", "days in a row now")
                    if PremiumAccess.isUnlocked(.stats) {
                        tile("\(streaks.longest)", "longest in 12 months", premium: true)
                    } else {
                        // A blurred tile is too small for the "Part of Premium" label.
                        PremiumLink("Longest streak")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text("Only days with drinks logged count.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                freeDaysChart(totals)
                    .frame(height: 140)
                    .padding(.vertical, 6)
                    .premiumPreview(true)
            } header: {
                premiumHeader("Alcohol-free days per week")
            }
            Section {
                costChart
                    .frame(height: 140)
                    .padding(.vertical, 6)
                    .premiumPreview(true)
            } header: {
                premiumHeader("Cost per month")
            } footer: {
                Text("Drinks with alcohol and a price.")
            }
            Section {
                whenCharts
                    .premiumPreview(true)
            } header: {
                premiumHeader("When you drink")
            } footer: {
                Text("Standard drinks over the last 12 weeks. After midnight counts for the evening before.")
            }
        }
        .dojoBackground()
    }

    private func freeDaysChart(_ totals: [Date: Double]) -> some View {
        let weeks = AlcoholInsights.freeDaysPerWeek(totals, today: today, calendar: boundary.calendar)
        return Chart(weeks, id: \.weekStart) { week in
            // yStart/yEnd: the alcohol-free bar sits inside the logged-days bar instead of on top of it.
            BarMark(x: .value("Week", week.weekStart, unit: .weekOfYear), yStart: .value("Zero", 0), yEnd: .value("Logged days", week.logged))
                .foregroundStyle(Color.secondary.opacity(0.25))
            BarMark(x: .value("Week", week.weekStart, unit: .weekOfYear), yStart: .value("Zero", 0), yEnd: .value("Alcohol-free", week.free))
                .foregroundStyle(DrinkTint.water.color)
        }
        .chartYScale(domain: 0...7)
        .chartXAxis { AxisMarks(values: .stride(by: .weekOfYear, count: 4)) { _ in AxisValueLabel(format: .dateTime.day().month()) } }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Alcohol-free days per week, out of the days with drinks logged, last 12 weeks")
    }

    private var costChart: some View {
        let months = AlcoholInsights.costPerMonth(entries: entries, today: today, boundary: boundary)
        return Chart(months, id: \.month) { month in
            BarMark(x: .value("Month", month.month, unit: .month), y: .value("Spent", month.total))
                .foregroundStyle(DrinkTint.beer.color)
                .cornerRadius(3)
        }
        .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.narrow)) } }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel { if let v = value.as(Double.self) { Text(v.formatted(.currency(code: currency))) } }
            }
        }
        .overlay { if months.allSatisfy({ $0.total == 0 }) { Text("No prices on drinks with alcohol yet.").font(.subheadline).foregroundStyle(.secondary) } }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Spent on drinks with alcohol per month, last 12 months")
    }

    private var whenCharts: some View {
        let start = boundary.interval(forLogicalDay: boundary.calendar.date(byAdding: .weekOfYear, value: -12, to: today) ?? today).start
        let when = AlcoholInsights.whenYouDrink(entries: entries.filter { $0.timestamp >= start }, boundary: boundary)
        let calendar = boundary.calendar
        let weekdays = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        let parts: [(AlcoholInsights.PartOfDay, LocalizedStringKey)] = [(.morning, "Morning"), (.afternoon, "Afternoon"), (.evening, "Evening"), (.night, "Night")]
        return VStack(alignment: .leading, spacing: 12) {
            Chart(weekdays, id: \.self) { day in
                BarMark(x: .value("Day", calendar.shortWeekdaySymbols[day - 1]), y: .value("Standard drinks", when.weekdays[day] ?? 0))
                    .foregroundStyle(DrinkTint.beer.color)
            }
            .frame(height: 110)
            HStack(spacing: 8) {
                ForEach(parts, id: \.0) { part, name in
                    VStack(spacing: 2) {
                        Text(Format.standardDrinks(when.parts[part] ?? 0)).font(.subheadline.bold()).monospacedDigit()
                        Text(name).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func tile(_ value: String, _ title: LocalizedStringKey, premium: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(value).font(.title3.bold()).monospacedDigit()
                if premium { PremiumSeal() }
            }
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func premiumHeader(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 4) { Text(title); PremiumSeal(); PremiumLock() }
    }
}
