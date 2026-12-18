import Charts
import SwiftData
import SwiftUI

/// Marks Premium once you have it (step 4, user 18 Dec 2026): a small gold seal, so Premium
/// feels like something you own. While locked, `PremiumLock` shows instead.
struct PremiumSeal: View {
    static let gold = Color(red: 0.83, green: 0.63, blue: 0.2)

    var body: some View {
        if PremiumAccess.isUnlocked(.stats) {
            Image(systemName: "seal.fill")
                .font(.caption2)
                .foregroundStyle(Self.gold)
                .accessibilityLabel("Premium")
        }
    }
}

/// The Money page (Premium), opened from the Money card. Fetches the last 12 months of drinks
/// with a price once when it opens; nothing here runs while scrolling Stats.
struct MoneyPage: View {
    var boundary: DayBoundary
    @Environment(\.modelContext) private var context
    @State private var report: Money.Report?

    var body: some View {
        Group {
            if let report { MoneyPageContent(report: report) } else { ProgressView() }
        }
        .navigationTitle("Money")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { HStack(spacing: 4) { Text("Money").font(.headline); PremiumSeal() } } }
        .task { load() }
    }

    private func load() {
        let today = boundary.logicalDay(for: .now)
        let start = boundary.calendar.date(byAdding: .month, value: -12, to: today) ?? today
        let from = boundary.interval(forLogicalDay: start).start
        let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(
            predicate: #Predicate { $0.timestamp >= from && $0.price != nil }))) ?? []
        report = Money.report(entries: entries, today: today, boundary: boundary)
    }
}

/// The page's sections; takes plain data so it can be previewed.
struct MoneyPageContent: View {
    var report: Money.Report
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"
    @AppStorage(SettingsKey.usualWeeklySpend) private var usual = 0.0
    @AppStorage(SettingsKey.monthlyBudget) private var budget = 0.0

    var body: some View {
        List {
            Section("Spending per month") {
                monthChart
                    .frame(height: 170)
                    .padding(.vertical, 6)
            }
            if !report.categories.isEmpty {
                Section {
                    ForEach(report.categories, id: \.category) { spend in
                        HStack {
                            Image(systemName: spend.category.symbolName)
                                .foregroundStyle(spend.category.tint.iconColor)
                                .frame(width: 24)
                            Text(spend.category.displayName)
                            Spacer()
                            trend(spend)
                            Text(money(spend.total)).monospacedDigit()
                        }
                    }
                } header: {
                    Text("This month by type")
                } footer: {
                    Text("Arrows compare with the same days of last month.")
                }
            }
            Section("Cost per day") {
                HStack {
                    tile(money(report.perDay), "a day this month")
                    tile(money(report.perYear), "a year at this pace")
                }
            }
            if let top = report.topHabit {
                Section("Most expensive habit") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(top.name).font(.headline)
                        Text("\(money(top.total)) · \(top.count) times in 90 days")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Skip one a week: \(money(Money.skipOneAWeekPerMonth(averagePrice: top.averagePrice))) a month")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            budgetSection
            Section {
                if let saved = Money.savedVsUsual(spent: report.yearSpent, usualPerWeek: usual, days: report.yearDays) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(saved >= 0 ? "Saved \(money(saved))" : "\(money(-saved)) over your usual")
                            .font(.title3.bold())
                            .monospacedDigit()
                        Text("Spent \(money(report.yearSpent)) this year, against your usual \(money(usual)) a week.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Spent \(money(report.yearSpent)) this year.").monospacedDigit()
                    Text("Set your usual weekly spend in Settings › Stats to see what you saved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("This year")
            }
        }
        .dojoBackground()
    }

    private var monthChart: some View {
        Chart(report.months, id: \.month) { month in
            if let projected = month.projected {
                // yStart/yEnd: both bars start at zero instead of stacking.
                BarMark(x: .value("Month", month.month, unit: .month), yStart: .value("Zero", 0), yEnd: .value("At this pace", projected))
                    .foregroundStyle(DrinkTint.juice.color.opacity(0.25))
                    .cornerRadius(3)
            }
            BarMark(x: .value("Month", month.month, unit: .month), yStart: .value("Zero", 0), yEnd: .value("Spent", month.total))
                .foregroundStyle(DrinkTint.juice.color)
                .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow))
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel { if let v = value.as(Double.self) { Text(money(v)) } }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Spent per month, last 12 months. The faint bar is this month at its current pace.")
    }

    @ViewBuilder
    private var budgetSection: some View {
        let spent = report.months.last?.total ?? 0
        Section {
            if let state = Money.budget(spent: spent, budget: budget) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(money(spent)) of \(money(budget))").monospacedDigit()
                        Spacer()
                        Text(Format.percent(state.fraction)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    ProgressView(value: min(state.fraction, 1))
                        .tint(state.nearLimit ? .orange : Dojo.ink)
                }
            }
            HStack {
                Text("Budget")
                Spacer()
                TextField("None", value: budgetValue, format: .currency(code: currency))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 140)
                    .accessibilityIdentifier("monthlyBudget")
            }
        } header: {
            Text("Monthly budget")
        } footer: {
            Text("Optional. It only shows here: no reminders, and the bar turns orange from 80 %.")
        }
    }

    /// Empty when no budget is set (0 is stored).
    private var budgetValue: Binding<Double?> {
        Binding(get: { budget > 0 ? budget : nil }, set: { budget = max($0 ?? 0, 0) })
    }

    @ViewBuilder
    private func trend(_ spend: Money.CategorySpend) -> some View {
        if spend.before > 0 {
            let change = (spend.total - spend.before) / spend.before
            if abs(change) >= 0.05 {
                Label(Format.percent(abs(change)), systemImage: change > 0 ? "arrow.up" : "arrow.down")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(change > 0 ? "Up \(Format.percent(change))" : "Down \(Format.percent(-change))")
            }
        }
    }

    private func tile(_ value: String, _ title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func money(_ value: Double) -> String { value.formatted(.currency(code: currency)) }
}
