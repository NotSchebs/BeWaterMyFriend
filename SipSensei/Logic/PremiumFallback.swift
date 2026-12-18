import Foundation

/// Premium looks the user chose stay chosen when Premium is lost (trial ended, refund), but
/// aren't shown: the palette draws the default (`DrinkPalette.shown`), and the app icon goes
/// back to the normal one and returns once Premium is back (18 Dec 2026). Pure, tested.
enum PremiumFallback {
    /// The Premium app icons (Settings › Appearance › App icon).
    static let premiumIcons: Set<String> = ["AppIconLight", "AppIconGold", "AppIconInk"]

    enum IconChange: Equatable {
        case none
        /// nil = the normal icon.
        case switchTo(String?)
    }

    /// `current`: the icon iOS shows (nil = normal). `setAside`: the Premium icon put away earlier.
    static func icon(current: String?, setAside: String?, unlocked: Bool) -> (change: IconChange, setAside: String?) {
        if !unlocked, let current, premiumIcons.contains(current) {
            return (.switchTo(nil), current)
        }
        if unlocked, let setAside {
            // Only if the normal icon is still on: an icon picked in the meantime wins.
            return (current == nil ? .switchTo(setAside) : .none, nil)
        }
        return (.none, setAside)
    }
}
