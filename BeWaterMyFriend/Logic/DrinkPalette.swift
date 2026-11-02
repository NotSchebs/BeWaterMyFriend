import SwiftUI

/// A set of drink colours. Colours are hex text per `DrinkTint.key`, so a palette
/// fits in settings, backups and the widget snapshot. A missing or broken colour
/// falls back to Classic rather than failing.
nonisolated struct DrinkPalette: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var colors: [String: String]

    init(id: String, name: String, colors: [String: String]) {
        self.id = id
        self.name = name
        self.colors = colors
    }

    /// Colours in `DrinkTint.allCases` order.
    private init(id: String, name: String, hex: [String]) {
        self.init(id: id, name: name,
                  colors: Dictionary(uniqueKeysWithValues: zip(DrinkTint.allCases.map(\.key), hex)))
    }

    // The sets were searched by script and checked with the data-viz validator
    // (OKLab ΔE ×100, all pairs, protan and deutan):
    // Classic 0.2 (water and spirits look the same), Clear Sight 11.1, Garden 8.0,
    // Steps 6.1, but about 5 lightness steps between any two greys (the range fits no more).
    static let dojo = DrinkPalette(id: "dojo", name: "Classic", hex: [
        "#549EED", "#99663D", "#CC9433", "#F59E33", "#BF5433", "#B3D138",
        "#F0E6D1", "#5CD1B3", "#F5C733", "#8F2B47", "#D18A2E",
    ])
    static let clearSight = DrinkPalette(id: "clearSight", name: "Clear Sight", hex: [
        "#126DDE", "#7D4520", "#039877", "#B9A00D", "#C95615", "#C5DA00",
        "#C2DCE5", "#1ABFDD", "#F5A58D", "#7E0052", "#7D4E9A",
    ])
    static let steps = DrinkPalette(id: "steps", name: "Greyscale Steps", hex: [
        "#1264BF", "#3A2E05", "#419860", "#EB8700", "#CE482F", "#A1F217",
        "#DCEFF4", "#4CCDBB", "#E1CA6E", "#751637", "#743699",
    ])
    static let garden = DrinkPalette(id: "garden", name: "Garden", hex: [
        "#4798CC", "#8E6518", "#A99A81", "#FD841F", "#CE555C", "#BED305",
        "#C4DCFB", "#4ACBBE", "#FFC78B", "#87384E", "#8D65A3",
    ])
    static let presets = [dojo, clearSight, steps, garden]

    var isPreset: Bool { Self.presets.contains { $0.id == id } }

    /// One line under the name in the palette list.
    var note: String {
        switch id {
        case Self.dojo.id: "The original look"
        case Self.clearSight.id: "Easiest to tell apart with colour blindness"
        case Self.steps.id: "Made for the iPhone's Greyscale filter"
        case Self.garden.id: "Soft, natural tones"
        default: "Your palette"
        }
    }

    func hex(for tint: DrinkTint) -> String {
        if let hex = colors[tint.key], Self.rgb(hex: hex) != nil { return hex }
        return Self.dojo.colors[tint.key] ?? "#808080"
    }

    /// An editable copy: "My Garden", then "My Garden 2" and so on.
    func copy(id: String, existingNames: [String]) -> DrinkPalette {
        let base = isPreset ? "My \(name)" : name
        var candidate = base
        var number = 2
        while existingNames.contains(candidate) {
            candidate = "\(base) \(number)"
            number += 1
        }
        return DrinkPalette(id: id, name: candidate, colors: colors)
    }

    // MARK: Colour maths

    /// Red, green, blue from 0 to 1, or nil if it isn't "#RRGGBB".
    static func rgb(hex: String) -> (red: Double, green: Double, blue: Double)? {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return (Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
    }

    static func hex(red: Double, green: Double, blue: Double) -> String {
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    /// How light a colour looks in the iPhone's Greyscale filter, 0 to 100
    /// (cube root of relative luminance, the same scale as OKLab's lightness).
    static func greyLightness(hex: String) -> Double {
        guard let (red, green, blue) = rgb(hex: hex) else { return 0 }
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return cbrt(0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)) * 100
    }

    /// Two drinks that would look almost the same in Greyscale, closest first.
    /// A hint for custom palettes; the legend and tapping still name each drink.
    func greyClash(below limit: Double = 2) -> (DrinkTint, DrinkTint)? {
        var closest: (DrinkTint, DrinkTint, Double)?
        let tints = DrinkTint.allCases
        for (index, first) in tints.enumerated() {
            for second in tints[(index + 1)...] {
                let gap = abs(Self.greyLightness(hex: hex(for: first)) - Self.greyLightness(hex: hex(for: second)))
                if gap < limit, gap < closest?.2 ?? .infinity { closest = (first, second, gap) }
            }
        }
        return closest.map { ($0.0, $0.1) }
    }
}

/// The palette in use and the user's own palettes. Views read `colors` through
/// `DrinkTint.color`, so they redraw by themselves when the palette changes;
/// parsed colours are kept so drawing never parses hex.
@Observable
final class PaletteStore {
    /// UI tests swap this for one using their separate settings.
    static var shared = PaletteStore(defaults: .standard)

    private(set) var active: DrinkPalette = .dojo
    private(set) var custom: [DrinkPalette] = []
    private(set) var colors: [DrinkTint: Color] = [:]

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    var all: [DrinkPalette] { DrinkPalette.presets + custom }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        reload()
    }

    /// Reads the settings again (at launch and after a backup import).
    func reload() {
        let text = defaults.string(forKey: SettingsKey.customPalettes) ?? ""
        custom = (try? JSONDecoder().decode([DrinkPalette].self, from: Data(text.utf8))) ?? []
        let selected = defaults.string(forKey: SettingsKey.selectedPalette)
        show(all.first { $0.id == selected } ?? .dojo)
    }

    func select(_ palette: DrinkPalette) {
        show(palette)
        defaults.set(palette.id, forKey: SettingsKey.selectedPalette)
    }

    /// For the widgets: draw with the palette from the snapshot, saving nothing.
    func use(_ palette: DrinkPalette) {
        if palette != active { show(palette) }
    }

    /// A new palette based on the current one, selected straight away.
    func addCopyOfActive() {
        let copy = active.copy(id: UUID().uuidString, existingNames: all.map(\.name))
        custom.append(copy)
        select(copy)
        saveCustom()
    }

    /// Presets stay as they are: changing one first makes a copy.
    func setColor(_ hex: String, for tint: DrinkTint) {
        if active.isPreset { addCopyOfActive() }
        var edited = active
        edited.colors[tint.key] = hex
        replaceCustom(edited)
    }

    func rename(to name: String) {
        guard !active.isPreset else { return }
        var edited = active
        edited.name = name
        replaceCustom(edited)
    }

    func delete(_ palette: DrinkPalette) {
        guard !palette.isPreset else { return }
        custom.removeAll { $0.id == palette.id }
        if active.id == palette.id { select(.dojo) }
        saveCustom()
    }

    /// Dragging in the colour picker changes a colour many times a second, so
    /// edits are written shortly after the last one.
    private func replaceCustom(_ edited: DrinkPalette) {
        if let index = custom.firstIndex(where: { $0.id == edited.id }) { custom[index] = edited }
        show(edited)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.saveCustom()
        }
    }

    func saveCustom() {
        saveTask?.cancel()
        guard let data = try? JSONEncoder().encode(custom) else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: SettingsKey.customPalettes)
    }

    private func show(_ palette: DrinkPalette) {
        active = palette
        var parsed: [DrinkTint: Color] = [:]
        for tint in DrinkTint.allCases {
            if let (red, green, blue) = DrinkPalette.rgb(hex: palette.hex(for: tint)) {
                parsed[tint] = Color(red: red, green: green, blue: blue)
            }
        }
        // Classic keeps its slightly different water for light and dark mode.
        if palette.id == DrinkPalette.dojo.id { parsed[.water] = Dojo.water }
        colors = parsed
    }
}
