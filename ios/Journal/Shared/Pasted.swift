import Foundation

/// What was pasted on the feed, as the kind of post it makes.
enum Pasted: Equatable {
    case media([URL])
    case link(String)
    case quote(String, attribution: String)
    case text(String)

    /// Words from the clipboard; nil when there are none.
    init?(words raw: String) {
        let words = raw.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return nil }
        if Self.isLink(words) {
            self = .link(words)
        } else if let quote = words.wholeMatch(of: /["“]([^"“”]+)["”]\s*(?:[—–\-]+\s*([^\n]+))?/) {
            self = .quote(
                quote.1.trimmingCharacters(in: .whitespacesAndNewlines),
                attribution: quote.2?.trimmingCharacters(in: .whitespaces) ?? "")
        } else {
            self = .text(words)
        }
    }

    /// Stricter than the link sheet, where anything with a dot in it will do:
    /// here "Done." is a word.
    static func isLink(_ words: String) -> Bool {
        words.firstMatch(of: /^(?:https?:\/\/|www\.)/.ignoresCase()) != nil && JournalText.link(words) != nil
    }
}
