import Foundation

/// All logged drinks as a CSV file (Settings › Data & Health, Premium).
/// One row per drink, oldest first. Numbers use a dot and amounts are always ml,
/// so spreadsheets read them the same in every region. Fields with commas,
/// quotes or line breaks are quoted (RFC 4180), rows end with CRLF.
@MainActor
enum DrinkCSV {
    static func make(entries: [DrinkEntry], calendar: Calendar = .current) -> String {
        let header = [String(localized: "Date"), String(localized: "Time"), String(localized: "Drink"),
                      String(localized: "Category"), String(localized: "Amount (ml)"),
                      String(localized: "Caffeine (mg)"), String(localized: "Alcohol (std. drinks)"),
                      String(localized: "Price")]
        var rows = [header.map(field).joined(separator: ",")]
        for entry in entries.sorted(by: { $0.timestamp < $1.timestamp }) {
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: entry.timestamp)
            let date = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
            let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            let std = DrinkMath.standardDrinks(alcoholGrams: entry.alcoholGrams)
            rows.append([date, time, entry.name, entry.category.displayName,
                         number(entry.volumeML, decimals: 0), number(entry.caffeineMg, decimals: 0),
                         number(std, decimals: 1), entry.price.map { String(format: "%.2f", $0) } ?? ""].map(field).joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    static func fileName(now: Date = .now) -> String {
        "SipSensei-drinks-\(now.formatted(.iso8601.year().month().day()))"
    }

    /// "1.3", "80", never "1,3"; trailing ".0" dropped.
    private static func number(_ value: Double, decimals: Int) -> String {
        let text = String(format: "%.\(decimals)f", value)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    private static func field(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
