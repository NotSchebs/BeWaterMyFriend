import Foundation

/// Colour checks for drink icons, on "#RRGGBB" text like `DrinkPalette`.
///
/// - Contrast is WCAG 2's ratio of relative luminance. Icons are graphics, so the
///   bar is 3:1 (WCAG 1.4.11 "Non-text contrast"), not the 4.5:1 for body text.
///   https://www.w3.org/TR/WCAG22/#non-text-contrast
/// - "Looks the same" is the distance in OKLab ×100 (ΔE), the scale the palette
///   search and the data-viz validator use. https://bottosson.github.io/posts/oklab/
nonisolated enum ColorContrast {
    static let minimumRatio = 3.0

    /// Where drink icons are drawn in light mode: white cards and list rows, the
    /// washi paper, and a Quick log tile (indigo at 10 % over white).
    static let lightSurfaces = ["#FFFFFF", "#F7F4EC", "#E9EDF6"]
    /// The same in dark mode: the dark card, the night paper, a tile (blue at 10 % over the card),
    /// and black (widgets).
    static let darkSurfaces = ["#1C222E", "#11161F", "#222D41", "#000000"]

    // MARK: Contrast

    /// WCAG relative luminance, 0 (black) to 1 (white).
    static func luminance(_ hex: String) -> Double {
        guard let (r, g, b) = DrinkPalette.rgb(hex: hex) else { return 0 }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// 1 (no contrast) to 21 (black on white).
    static func ratio(_ first: String, _ second: String) -> Double {
        let a = luminance(first), b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The colour itself if it stands out on every surface; otherwise the same hue made
    /// darker (light surfaces) or lighter (dark surfaces) just until it does. Only if no
    /// shade of that hue works: the app's indigo, or white.
    static func readable(_ hex: String, on surfaces: [String]) -> String {
        func passes(_ candidate: String) -> Bool { surfaces.allSatisfy { ratio(candidate, $0) >= minimumRatio } }
        if passes(hex) { return hex }
        let darkSurfaces = surfaces.map(luminance).reduce(0, +) / Double(surfaces.count) < 0.2
        let start = oklab(hex)
        var lightness = start.l
        for _ in 0..<100 {
            lightness += darkSurfaces ? 0.01 : -0.01
            guard (0...1).contains(lightness) else { break }
            // Less colourful when far from the original lightness, so it stays in the sRGB range.
            let scale = min(1, max(0, 1 - abs(lightness - start.l)))
            let candidate = hexFromOKLab(l: lightness, a: start.a * scale, b: start.b * scale)
            if passes(candidate) { return candidate }
        }
        return darkSurfaces ? "#FFFFFF" : "#1F4FA3"
    }

    // MARK: Telling colours apart

    /// Distance in OKLab ×100: about 2 is barely visible, below 5 two colours read as the same.
    static func deltaE(_ first: String, _ second: String) -> Double {
        let a = oklab(first), b = oklab(second)
        return ((a.l - b.l) * (a.l - b.l) + (a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b)).squareRoot() * 100
    }

    /// A colour as far as `distance` lighter (+) or darker (−) in OKLab, same hue.
    static func shifted(_ hex: String, lightness distance: Double) -> String {
        let c = oklab(hex)
        return hexFromOKLab(l: min(max(c.l + distance, 0), 1), a: c.a, b: c.b)
    }

    // MARK: OKLab

    struct Lab: Equatable { var l, a, b: Double }

    static func oklab(_ hex: String) -> Lab {
        guard let (r, g, b) = DrinkPalette.rgb(hex: hex) else { return Lab(l: 0, a: 0, b: 0) }
        let (lr, lg, lb) = (linear(r), linear(g), linear(b))
        let l = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb)
        let m = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb)
        let s = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb)
        return Lab(l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    static func hexFromOKLab(l: Double, a: Double, b: Double) -> String {
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let (l3, m3, s3) = (l_ * l_ * l_, m_ * m_ * m_, s_ * s_ * s_)
        let r = 4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3
        let g = -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3
        let bl = -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3
        return DrinkPalette.hex(red: gamma(r), green: gamma(g), blue: gamma(bl))
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func gamma(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}

nonisolated extension DrinkPalette {
    /// Below this ΔE two drink colours count as the same colour.
    static let minimumDeltaE = 5.0

    /// Two colour groups that look the same, or nil.
    func lookalike() -> (DrinkTint, DrinkTint)? {
        let tints = DrinkTint.allCases
        for (index, first) in tints.enumerated() {
            for second in tints[(index + 1)...]
            where ColorContrast.deltaE(hex(for: first), hex(for: second)) < Self.minimumDeltaE {
                return (first, second)
            }
        }
        return nil
    }

    /// `hex` for `tint`, nudged lighter or darker (whichever needs less) until no
    /// other group looks the same. `tooCloseTo` names the group it was too close to.
    func distinct(_ hex: String, for tint: DrinkTint) -> (hex: String, tooCloseTo: DrinkTint?) {
        distinct(hex, for: tint, from: DrinkTint.allCases.filter { $0 != tint })
    }

    private func distinct(_ hex: String, for tint: DrinkTint, from others: [DrinkTint]) -> (hex: String, tooCloseTo: DrinkTint?) {
        func clash(_ candidate: String) -> DrinkTint? {
            others.min { ColorContrast.deltaE(candidate, self.hex(for: $0)) < ColorContrast.deltaE(candidate, self.hex(for: $1)) }
                .flatMap { ColorContrast.deltaE(candidate, self.hex(for: $0)) < Self.minimumDeltaE ? $0 : nil }
        }
        guard let first = clash(hex) else { return (hex, nil) }
        for step in 1...100 {
            for direction in [-1.0, 1.0] {
                let candidate = ColorContrast.shifted(hex, lightness: direction * Double(step) * 0.01)
                if clash(candidate) == nil { return (candidate, first) }
            }
        }
        return (hex, first)
    }

    /// Fixes saved palettes from before this rule: the later colour of a lookalike pair moves.
    func withoutLookalikes() -> DrinkPalette {
        var fixed = self
        let tints = DrinkTint.allCases
        for (index, tint) in tints.enumerated() where index > 0 {
            fixed.colors[tint.key] = fixed.distinct(fixed.hex(for: tint), for: tint, from: Array(tints[..<index])).hex
        }
        return fixed
    }
}
