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
    // Classic's spirits was #D18A2E, almost the same as its tea (ΔE 2.5 with normal vision):
    // purple since 4 Nov 2026, so no two drinks share a colour (`lookalike`).
    static let dojo = DrinkPalette(id: "dojo", name: String(localized: "Classic"), hex: [
        "#549EED", "#99663D", "#CC9433", "#F59E33", "#BF5433", "#B3D138",
        "#F0E6D1", "#5CD1B3", "#F5C733", "#8F2B47", "#7E5FB5",
    ])
    static let clearSight = DrinkPalette(id: "clearSight", name: String(localized: "Clear Sight"), hex: [
        "#126DDE", "#7D4520", "#039877", "#B9A00D", "#C95615", "#C5DA00",
        "#C2DCE5", "#1ABFDD", "#F5A58D", "#7E0052", "#7D4E9A",
    ])
    static let steps = DrinkPalette(id: "steps", name: String(localized: "Greyscale Steps"), hex: [
        "#1264BF", "#3A2E05", "#419860", "#EB8700", "#CE482F", "#A1F217",
        "#DCEFF4", "#4CCDBB", "#E1CA6E", "#751637", "#743699",
    ])
    static let garden = DrinkPalette(id: "garden", name: String(localized: "Garden"), hex: [
        "#4798CC", "#8E6518", "#A99A81", "#FD841F", "#CE555C", "#BED305",
        "#C4DCFB", "#4ACBBE", "#FFC78B", "#87384E", "#8D65A3",
    ])
    // Forest and Waterfall (6 Nov 2026), same search and scoring as Garden:
    // colour blind 8.0 and 8.1, normal vision 15.0 and 14.9.
    static let forest = DrinkPalette(id: "forest", name: String(localized: "Forest"), hex: [
        "#3F7FA8", "#6D541A", "#728A4E", "#DA8E21", "#A74359", "#87C778",
        "#DFDAC8", "#1EB6CA", "#F6C619", "#711D31", "#5B4686",
    ])
    static let waterfall = DrinkPalette(id: "waterfall", name: String(localized: "Waterfall"), hex: [
        "#0182D8", "#785B3C", "#7A988F", "#DC9E56", "#DA5F57", "#BAD440",
        "#B8D3FF", "#17CEC5", "#FFD2A1", "#7D2F67", "#8F66A6",
    ])
    // Premium (block 4, 16 Dec 2026), same search and bar as Forest: colour blind ≥ 8.2,
    // normal vision ≥ 15.1, checked against the light and dark surfaces. Gold's beer is salmon
    // and its energy lime: with more golds it falls below the colour-blind bar.
    static let sakura = DrinkPalette(id: "sakura", name: String(localized: "Sakura"), hex: [
        "#56A8FF", "#896A4F", "#96A446", "#FE9089", "#EF4786", "#A9D909",
        "#F5CCFE", "#77CAC1", "#EDCE8E", "#9B3165", "#B483C0",
    ])
    static let torii = DrinkPalette(id: "torii", name: String(localized: "Torii"), hex: [
        "#4873A0", "#45510D", "#8C8763", "#F08B25", "#EB3B1A", "#F6C905",
        "#E8D4C6", "#0EAABE", "#97BF82", "#B0003A", "#43416A",
    ])
    static let gold = DrinkPalette(id: "gold", name: String(localized: "Gold"), hex: [
        "#2D7FC8", "#58380C", "#8B9C29", "#E8AD08", "#BF502B", "#B8E84A",
        "#DDCDBD", "#1EB0AF", "#FF8275", "#951543", "#8B5894",
    ])
    /// Clear Sight first: the default since 6 Nov 2026 (Classic fails for colour blindness).
    static let presets = [clearSight, dojo, steps, garden, forest, waterfall, sakura, torii, gold]
    /// Locked in the palette list without Premium (PaletteSettingsView). While locked (trial ended,
    /// refund) a chosen one isn't drawn: see `shown(selected:premiumUnlocked:)`.
    static let premiumIDs: Set<String> = [sakura.id, torii.id, gold.id]
    var isPremium: Bool { Self.premiumIDs.contains(id) }

    /// What's drawn: the chosen palette, or the default while it needs Premium that isn't there.
    /// The choice itself stays saved, so it comes back after buying or restoring (18 Dec 2026).
    static func shown(selected: DrinkPalette, premiumUnlocked: Bool) -> DrinkPalette {
        selected.isPremium && !premiumUnlocked ? .standard : selected
    }
    /// For new installs. Older installs keep Classic (`FirstLaunch`).
    static let standard = clearSight

    var isPreset: Bool { Self.presets.contains { $0.id == id } }

    /// One line under the name in the palette list.
    var note: String {
        switch id {
        case Self.dojo.id: String(localized: "The original look")
        case Self.clearSight.id: String(localized: "Easiest to tell apart with colour blindness")
        case Self.steps.id: String(localized: "Made for the iPhone's Greyscale filter")
        case Self.garden.id: String(localized: "Soft, natural tones")
        case Self.forest.id: String(localized: "Moss, bark and berries")
        case Self.waterfall.id: String(localized: "Blues, mist and stone")
        case Self.sakura.id: String(localized: "Cherry blossom and spring")
        case Self.torii.id: String(localized: "Shrine red, gold and ink")
        case Self.gold.id: String(localized: "Amber, bronze and honey")
        default: String(localized: "Your palette")
        }
    }

    func hex(for tint: DrinkTint) -> String {
        if let hex = colors[tint.key], Self.rgb(hex: hex) != nil { return hex }
        return Self.dojo.colors[tint.key] ?? "#808080"
    }

    /// An editable copy: "My Garden", then "My Garden 2" and so on.
    /// Palettes from a backup added to the phone's own (16 Dec 2026). The phone's stay as they are;
    /// an identical one (same name and colours) is skipped; one whose name is taken but whose colours
    /// differ comes in as "Name (backup)"; a taken id gets a new one. Importing twice changes nothing.
    static func merging(_ incoming: [DrinkPalette], into own: [DrinkPalette]) -> [DrinkPalette] {
        var result = own
        for var palette in incoming {
            let sameName = { (p: DrinkPalette) in p.name.lowercased() == palette.name.lowercased() }
            if result.contains(where: { sameName($0) && $0.colors == palette.colors }) { continue }
            let backupName = "\(palette.name) (backup)"
            if let twin = result.first(where: { $0.name.lowercased() == backupName.lowercased() }), twin.colors == palette.colors { continue }
            let taken = (presets + result).map { $0.name.lowercased() }
            if taken.contains(palette.name.lowercased()) {
                var name = backupName
                var number = 2
                while taken.contains(name.lowercased()) { name = "\(backupName) \(number)"; number += 1 }
                palette.name = name
            }
            if result.contains(where: { $0.id == palette.id }) || presets.contains(where: { $0.id == palette.id }) {
                palette.id = UUID().uuidString
            }
            result.append(palette)
        }
        return result
    }

    func copy(id: String, existingNames: [String]) -> DrinkPalette {
        let base = isPreset ? String(localized: "My \(name)") : name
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

    private(set) var active: DrinkPalette = .standard
    private(set) var custom: [DrinkPalette] = []
    private(set) var colors: [DrinkTint: Color] = [:]
    /// For drink icons: the same colours, made darker in light mode or lighter in dark
    /// mode where they would be too faint to see (`ColorContrast.readable`).
    private(set) var iconColors: [DrinkTint: Color] = [:]
    /// The last colour edit was too close to another drink's and got nudged.
    private(set) var nudged: (tint: DrinkTint, tooCloseTo: DrinkTint)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    var all: [DrinkPalette] { DrinkPalette.presets + custom }

    /// Set by the app from `PremiumAccess` (this file is shared with the widget, which draws the
    /// snapshot's palette and never sets it).
    var premiumUnlocked = true {
        didSet { if premiumUnlocked != oldValue { showSelected() } }
    }

    private func showSelected() {
        let selected = all.first { $0.id == defaults.string(forKey: SettingsKey.selectedPalette) } ?? .standard
        let shown = DrinkPalette.shown(selected: selected, premiumUnlocked: premiumUnlocked)
        if shown != active { show(shown) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        reload()
    }

    /// Reads the settings again (at launch and after a backup import).
    func reload() {
        let text = defaults.string(forKey: SettingsKey.customPalettes) ?? ""
        let saved = (try? JSONDecoder().decode([DrinkPalette].self, from: Data(text.utf8))) ?? []
        // Palettes saved before the no-twins rule are fixed once here.
        custom = saved.map { $0.withoutLookalikes() }
        if custom != saved { saveCustom() }
        let selected = all.first { $0.id == defaults.string(forKey: SettingsKey.selectedPalette) } ?? .standard
        show(DrinkPalette.shown(selected: selected, premiumUnlocked: premiumUnlocked))
    }

    func select(_ palette: DrinkPalette) {
        nudged = nil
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
        let result = active.distinct(hex, for: tint)
        nudged = result.tooCloseTo.map { (tint, $0) }
        edited.colors[tint.key] = result.hex
        replaceCustom(edited)
    }

    /// Gives any palette a new name. A built-in one stays as it is: renaming it makes
    /// your own copy with that name and selects it (like changing one of its colours).
    /// The name is trimmed; an empty one is refused (false), a taken one gets " 2".
    @discardableResult
    func rename(_ palette: DrinkPalette, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let others = all.filter { $0.id != palette.id }.map { $0.name.lowercased() }
        var unique = trimmed
        var number = 2
        while others.contains(unique.lowercased()) {
            unique = "\(trimmed) \(number)"
            number += 1
        }
        if palette.isPreset {
            let copy = DrinkPalette(id: UUID().uuidString, name: unique, colors: palette.colors)
            custom.append(copy)
            select(copy)
            saveCustom()
        } else if let index = custom.firstIndex(where: { $0.id == palette.id }) {
            custom[index].name = unique
            if active.id == palette.id { active = custom[index] }
            saveCustom()
        }
        return true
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
        var icons: [DrinkTint: Color] = [:]
        for tint in DrinkTint.allCases {
            let hex = palette.hex(for: tint)
            if let (red, green, blue) = DrinkPalette.rgb(hex: hex) {
                parsed[tint] = Color(red: red, green: green, blue: blue)
            }
            // Worked out once per palette, never while drawing.
            icons[tint] = Color(light: Self.uiColor(ColorContrast.readable(hex, on: ColorContrast.lightSurfaces)),
                                dark: Self.uiColor(ColorContrast.readable(hex, on: ColorContrast.darkSurfaces)))
        }
        iconColors = icons
        // Classic keeps its slightly different water for light and dark mode.
        if palette.id == DrinkPalette.dojo.id { parsed[.water] = Dojo.water }
        colors = parsed
    }

    private static func uiColor(_ hex: String) -> UIColor {
        let (red, green, blue) = DrinkPalette.rgb(hex: hex) ?? (0.5, 0.5, 0.5)
        return UIColor(red: red, green: green, blue: blue, alpha: 1)
    }
}
