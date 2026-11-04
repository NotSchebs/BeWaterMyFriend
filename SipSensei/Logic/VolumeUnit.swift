import Foundation
import Observation

/// How volumes are shown and typed. Everything is stored in ml (entries, presets,
/// goals, settings, backups, Apple Health); this only converts at the screen.
nonisolated enum VolumeUnit: String, CaseIterable, Codable, Identifiable, Sendable {
    case ml
    case usFluidOunce

    /// Exact by definition: 1 US fl oz = 1/128 US gallon = 29.5735295625 ml.
    static let mlPerUSFluidOunce = 29.5735295625

    var id: String { rawValue }
    var symbol: String { self == .ml ? "ml" : "fl oz" }

    /// fl oz where the region uses US units (the US, Liberia, Myanmar), otherwise ml.
    static func regionDefault(_ locale: Locale = .current) -> VolumeUnit {
        locale.measurementSystem == .us ? .usFluidOunce : .ml
    }

    func fromML(_ ml: Double) -> Double { self == .ml ? ml : ml / Self.mlPerUSFluidOunce }
    func toML(_ value: Double) -> Double { self == .ml ? value : value * Self.mlPerUSFluidOunce }

    /// What the screen shows: whole ml; fl oz with one decimal below 10 (8.5 fl oz
    /// is a normal glass), whole above.
    func displayValue(_ ml: Double) -> Double {
        let value = fromML(ml)
        return self == .usFluidOunce && value < 9.95 ? (value * 10).rounded() / 10 : value.rounded()
    }

    func format(_ ml: Double) -> String {
        let value = displayValue(ml)
        let digits = self == .usFluidOunce && value < 10 ? 1 : 0
        return "\(value.formatted(.number.precision(.fractionLength(digits)))) \(symbol)"
    }

    /// A typed amount back to ml. If the user left the shown value alone, the exact
    /// stored ml stays (250 ml is shown as 8.5 fl oz, which would be 251.4 ml).
    func editedML(old: Double, typed: Double) -> Double {
        typed == displayValue(old) ? old : toML(typed)
    }

    /// Stepper step in this unit for a step that is `mlStep` in ml: 8 fl oz (a cup)
    /// for the big ones, 2 fl oz for the 50 ml ones.
    func step(forML mlStep: Double) -> Double {
        self == .ml ? mlStep : (mlStep >= 250 ? 8 : 2)
    }

    /// Chart grid lines at round fl oz (as ml positions, since charts plot ml), at most
    /// four. Empty for ml: the chart's own ticks are already round.
    func axisTicksML(top: Double) -> [Double] {
        guard self == .usFluidOunce, top > 0 else { return [] }
        let topOz = fromML(top)
        let step = [8.0, 16, 32, 64, 128].first { topOz / $0 < 4 } ?? 128
        return stride(from: 0, through: topOz, by: step).map(toML)
    }

    /// The value a stepper starts from: in fl oz the whole number the label shows
    /// (2000 ml → 68), so one tap adds exactly one step; ml values are used as they are.
    func stepperValue(_ ml: Double, step: Double) -> Double {
        self == .ml ? ml : fromML(ml).rounded()
    }
}

/// The unit in use. Views format through `Format.volume`, which reads `unit`, so
/// they redraw by themselves when it changes (like `PaletteStore`).
@Observable
final class UnitStore {
    /// UI tests swap this for one using their separate settings; widgets set the
    /// unit from their snapshot.
    static var shared = UnitStore(defaults: .standard)

    private(set) var unit: VolumeUnit
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let locale: Locale

    init(defaults: UserDefaults, locale: Locale = .current) {
        self.defaults = defaults
        self.locale = locale
        unit = Self.read(defaults, locale)
    }

    func select(_ unit: VolumeUnit) {
        self.unit = unit
        defaults.set(unit.rawValue, forKey: SettingsKey.volumeUnit)
    }

    /// For the widgets: show this unit, saving nothing.
    func use(_ unit: VolumeUnit) {
        if unit != self.unit { self.unit = unit }
    }

    /// Reads the setting again (after a backup import).
    func reload() {
        unit = Self.read(defaults, locale)
    }

    private static func read(_ defaults: UserDefaults, _ locale: Locale) -> VolumeUnit {
        defaults.string(forKey: SettingsKey.volumeUnit).flatMap(VolumeUnit.init(rawValue:)) ?? .regionDefault(locale)
    }
}
