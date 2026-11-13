import Foundation

/// Tidier line breaks for running text (SwiftUI has no setting for this), in
/// any language: a one-letter word ("I", "a", "à", "y") stays with the next
/// word, the last two or three words stay together while they're short (no
/// paragraph ends with one lonely word), and short hyphenated words like
/// "Long-press" don't break at the hyphen.
nonisolated enum Typesetting {
    private static let noBreakSpace: Character = "\u{00A0}"
    private static let noBreakHyphen: Character = "\u{2011}"
    /// Longer endings may break: gluing them could overflow a narrow line.
    private static let endingLimit = 16
    private static let hyphenWordLimit = 12

    static func tidy(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(tidyLine)
            .joined(separator: "\n")
    }

    private static func tidyLine(_ line: Substring) -> String {
        let words = line.split(separator: " ", omittingEmptySubsequences: false).map(keepHyphen)
        // The ending: the last two or three words, as long as they stay short together.
        var endingStart = words.count - 1
        var endingLength = words.last?.count ?? 0
        while endingStart > 0, words.count - endingStart < 3,
              endingLength + words[endingStart - 1].count < endingLimit {
            endingStart -= 1
            endingLength += words[endingStart].count
        }
        var out = ""
        for (i, word) in words.enumerated() {
            out += word
            guard i < words.count - 1 else { break }
            let oneLetter = word.count == 1 && word.first!.isLetter
            out.append(oneLetter || i >= endingStart ? noBreakSpace : " ")
        }
        return out
    }

    /// "Long-press" → "Long‑press" (no break); long compounds keep their break point.
    private static func keepHyphen(_ word: Substring) -> String {
        let chars = Array(word)
        guard chars.count <= hyphenWordLimit else { return String(word) }
        var out = chars
        for i in chars.indices.dropFirst().dropLast()
        where chars[i] == "-" && chars[i - 1].isLetter && chars[i + 1].isLetter {
            out[i] = noBreakHyphen
        }
        return String(out)
    }
}
