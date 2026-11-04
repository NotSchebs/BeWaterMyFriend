import Foundation

enum Format {
    /// A volume stored in ml, in the unit the user picked (`UnitStore`). Reading the
    /// store here makes every view that shows a volume redraw when the unit changes.
    static func volume(_ ml: Double, unit: VolumeUnit = UnitStore.shared.unit) -> String {
        unit.format(ml)
    }

    static func mg(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)))) mg"
    }

    static func amount(_ value: Double, unit: String) -> String {
        let digits = value < 10 ? 2 : (value < 100 ? 1 : 0)
        return "\(value.formatted(.number.precision(.fractionLength(0...digits)))) \(unit)"
    }

    static func standardDrinks(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    /// "1 day", "3 days".
    static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n) \(n == 1 ? singular : plural)"
    }

    static func percent(_ progress: Double) -> String {
        progress.formatted(.percent.precision(.fractionLength(0)))
    }

    /// For the Lock Screen ring: no space before the %, and never more than three
    /// digits, because that's what fits (999 % would be 20 l on a 2 l goal).
    static func lockRingPercent(_ progress: Double) -> String {
        "\(min(Int((progress * 100).rounded()), 999))%"
    }
}
