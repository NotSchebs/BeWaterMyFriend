import SwiftUI

/// Tapping the dates on Stats (18 Dec 2026): jump to any week, month or year since the first drink.
/// Week: a day calendar (the week holding the tapped day). Month and year: a grid of names.
struct StatsPeriodPicker: View {
    var span: StatsSpan
    /// The first day with a drink and today, both logical days.
    var first: Date
    var today: Date
    /// Any day of the period shown now, to mark it.
    var shown: Date
    var calendar: Calendar
    var pick: (Date) -> Void

    var body: some View {
        Group {
            switch span {
            case .week:
                ScrollView { weekList }.defaultScrollAnchor(.bottom, for: .initialOffset)
            case .month:
                ScrollView { monthList }.defaultScrollAnchor(.bottom, for: .initialOffset)
            case .year:
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                    ForEach(years, id: \.self) { year in
                        cell(year.formatted(.dateTime.year()), date: year, component: .year)
                    }
                }
                .padding()
                Spacer(minLength: 0)
            }
        }
        .navigationTitle(span == .week ? "Pick a week" : span == .month ? "Pick a month" : "Pick a year")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Every month since the first drink, a row per week.
    var weekList: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            ForEach(monthsSinceFirst, id: \.self) { month in
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                weekGrid(month)
            }
        }
        .padding()
    }

    /// Every year since the first drink, twelve months each.
    var monthList: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            ForEach(years, id: \.self) { year in
                Text(year.formatted(.dateTime.year())).font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                    ForEach(months(of: year), id: \.self) { month in
                        cell(month.formatted(.dateTime.month(.abbreviated)), date: month, component: .month)
                    }
                }
            }
        }
        .padding()
    }

    private func cell(_ title: String, date: Date, component: Calendar.Component) -> some View {
        let start = calendar.dateInterval(of: component, for: date)?.start ?? date
        let selected = calendar.isDate(date, equalTo: shown, toGranularity: component)
        // A month before the first drink or after today can't be picked.
        let open = start <= today && (calendar.dateInterval(of: component, for: date)?.end ?? date) > first
        return Button { pick(max(start, first)) } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Dojo.ink : Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .opacity(open ? 1 : 0.35)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// One month of days; the shown week is marked across the row, tapping any day picks its week.
    private func weekGrid(_ month: Date) -> some View {
        let cells = CalendarGrid.cells(forMonthContaining: month, calendar: calendar)
        return VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(Array(CalendarGrid.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<cells.count / 7, id: \.self) { row in
                let week = cells[row * 7..<row * 7 + 7]
                let selected = week.contains { $0.map { calendar.isDate($0, equalTo: shown, toGranularity: .weekOfYear) } ?? false }
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        if let day, day >= first, day <= today {
                            Button { pick(day) } label: {
                                Text(day.formatted(.dateTime.day())).monospacedDigit()
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(day?.formatted(.dateTime.day()) ?? "").monospacedDigit()
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                    }
                }
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Dojo.ink : .clear, in: Capsule())
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The first day of every month from the first drink to today, oldest first.
    private var monthsSinceFirst: [Date] {
        let start = CalendarGrid.startOfMonth(first, calendar: calendar)
        let count = calendar.dateComponents([.month], from: start, to: today).month ?? 0
        return (0...max(count, 0)).compactMap { calendar.date(byAdding: .month, value: $0, to: start) }
    }

    /// 1 Jan of every year from the first drink to today, oldest first.
    private var years: [Date] {
        let from = calendar.component(.year, from: first), to = calendar.component(.year, from: today)
        return (from...max(from, to)).compactMap { calendar.date(from: DateComponents(year: $0, month: 1, day: 1)) }
    }

    private func months(of year: Date) -> [Date] {
        (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: year) }
    }
}
