import Charts
import SwiftUI
import WidgetKit

// The Premium widgets (1.5): this week, and caffeine today. Shared with the widget
// target (membership exception) so the app's tests can draw them too.

/// Shown instead of a Premium widget while Premium is locked.
struct PremiumWidgetLocked: View {
    var family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "lock.fill").font(.title3)
        case .accessoryRectangular:
            Label("Premium widget", systemImage: "lock.fill").font(.headline)
        default:
            VStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.title2).foregroundStyle(Dojo.ink)
                Text("Part of Premium").font(.subheadline.bold())
                Text("Open SipSensei to unlock.").font(.caption).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
        }
    }
}

private struct WidgetTitle: View {
    var title: LocalizedStringKey
    var symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

// MARK: This week

struct WeekWidgetView: View {
    var state: WidgetState
    var family: WidgetFamily

    private var logged: [Double] { state.week.compactMap(\.ml) }
    private var average: Double? { logged.isEmpty ? nil : logged.reduce(0, +) / Double(logged.count) }
    private var reached: Int { state.week.filter { ($0.ml ?? 0) >= $0.goalML && $0.goalML > 0 }.count }
    /// Days without drinks are "no data", like the average.

    var body: some View {
        if !state.premium {
            PremiumWidgetLocked(family: family)
        } else if state.week.isEmpty {
            Text("Open the app once to start.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        } else {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(average.map { Format.volume($0) } ?? "–") a day").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    bars(labels: false).frame(height: 22)
                }
            case .systemMedium:
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        WidgetTitle(title: "This week", symbol: "chart.bar.fill")
                        Spacer(minLength: 0)
                        numbers
                    }
                    .frame(width: 110, alignment: .leading)
                    bars(labels: true)
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    WidgetTitle(title: "This week", symbol: "chart.bar.fill")
                    bars(labels: false).frame(maxHeight: .infinity)
                    numbers
                }
            }
        }
    }

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(average.map { Format.volume($0) } ?? "–").font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text("a day on average").font(.caption2).foregroundStyle(.secondary)
            Text("Goal on \(reached) of \(logged.count) days").font(.caption2.bold()).padding(.top, 2).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func bars(labels: Bool) -> some View {
        let calendar = Calendar.current
        let top = max(state.week.map { max($0.ml ?? 0, $0.goalML) }.max() ?? 1, 1) * 1.08
        return Chart(state.week, id: \.day) { day in
            let name = day.day.formatted(.dateTime.weekday(.narrow))
            let key = String(calendar.component(.weekday, from: day.day))
            BarMark(x: .value("Day", key), y: .value("ml", day.ml ?? 0), width: .ratio(0.62))
                .foregroundStyle((day.ml ?? 0) >= day.goalML ? Dojo.ink : DrinkTint.water.color)
                .cornerRadius(3)
                .annotation(position: .bottom, spacing: 2) {
                    if labels { Text(name).font(.system(size: 9)).foregroundStyle(.secondary) }
                }
            RectangleMark(x: .value("Day", key), y: .value("Goal", day.goalML), width: .ratio(0.8), height: 1.5)
                .foregroundStyle(Color.primary.opacity(0.45))
        }
        .chartYScale(domain: 0...top)
        .widgetAccentable()
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Water this week, with each day's goal")
    }
}

// MARK: Caffeine

struct CaffeineWidgetView: View {
    var state: WidgetState
    var family: WidgetFamily

    var body: some View {
        if !state.premium {
            PremiumWidgetLocked(family: family)
        } else if let caffeine = state.caffeine {
            content(caffeine)
        } else {
            Text("Open the app once to start.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private func content(_ caffeine: WidgetCaffeine) -> some View {
        let now = caffeine.mg(at: state.now)
        let bed = caffeine.bedtime.formatted(date: .omitted, time: .shortened)
        switch family {
        case .accessoryCircular:
            Gauge(value: min(now, 400), in: 0...400) {
                Image(systemName: "cup.and.saucer.fill")
            } currentValueLabel: {
                Text("\(Int(now.rounded()))").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("\(Format.mg(now)) now", systemImage: "cup.and.saucer.fill").font(.headline).lineLimit(1)
                Text("\(Format.mg(caffeine.atBedtime)) at \(bed)").lineLimit(1)
                latest(caffeine).lineLimit(1)
            }
            .font(.caption)
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    WidgetTitle(title: "Caffeine", symbol: "cup.and.saucer.fill")
                    Spacer(minLength: 0)
                    numbers(caffeine, now: now, bed: bed)
                }
                .frame(width: 120, alignment: .leading)
                curve(caffeine)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle(title: "Caffeine", symbol: "cup.and.saucer.fill")
                Spacer(minLength: 0)
                numbers(caffeine, now: now, bed: bed)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func numbers(_ caffeine: WidgetCaffeine, now: Double, bed: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Format.mg(now)).font(.title2.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text("in you now").font(.caption2).foregroundStyle(.secondary)
            Text("\(Format.mg(caffeine.atBedtime)) at bedtime (\(bed))").font(.caption2).lineLimit(2).padding(.top, 2)
            latest(caffeine).font(.caption2.bold()).lineLimit(2)
        }
    }

    private func latest(_ caffeine: WidgetCaffeine) -> Text {
        if let latest = caffeine.latestCoffee, latest > state.now {
            Text("Latest coffee: \(latest.formatted(date: .omitted, time: .shortened))")
        } else {
            Text("Past today's latest coffee")
        }
    }

    private func curve(_ caffeine: WidgetCaffeine) -> some View {
        let points = caffeine.mg.enumerated().map { (caffeine.start.addingTimeInterval(Double($0.offset) * WidgetCaffeine.step), $0.element) }
        let top = max(caffeine.mg.max() ?? 0, 100) * 1.15
        return Chart {
            ForEach(points, id: \.0) { time, mg in
                AreaMark(x: .value("Time", time), y: .value("mg", mg))
                    .foregroundStyle(DrinkTint.coffee.color.opacity(0.3))
                LineMark(x: .value("Time", time), y: .value("mg", mg))
                    .foregroundStyle(DrinkTint.coffee.color)
            }
            RuleMark(x: .value("Now", state.now)).foregroundStyle(Color.primary.opacity(0.35))
            RuleMark(x: .value("Bedtime", caffeine.bedtime))
                .foregroundStyle(Color.primary.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .chartYScale(domain: 0...top)
        .widgetAccentable()
        .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()) } }
        .chartYAxis(.hidden)
        .accessibilityLabel("Estimated caffeine today, with now and bedtime marked")
    }
}
