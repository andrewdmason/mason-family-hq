import Foundation

/// The kinds of post you can start, in the order they're offered. None is the
/// default: answering a question is one of them, alongside the rest. The same
/// list as the website's (src/lib/journal/post-templates.ts).
enum Template: String, CaseIterable, Identifiable, Hashable, Sendable {
    case text, photo, question, quote, link, recap

    var id: String { rawValue }

    var label: String {
        switch self {
        case .text: "Text"
        case .photo: "Photo"
        case .question: "Question"
        case .quote: "Quote"
        case .link: "Link"
        case .recap: "Recap"
        }
    }

    var symbol: String {
        switch self {
        case .text: "textformat"
        case .photo: "camera.fill"
        case .question: "questionmark.bubble.fill"
        case .quote: "quote.opening"
        case .link: "link"
        case .recap: "clock.arrow.circlepath"
        }
    }
}

extension QuestionKind {
    /// A recurring post that looks back, which is offered under Recap.
    var isRecap: Bool { isRecurring && label.localizedCaseInsensitiveContains("recap") }

    /// A calendar for a recurring post, with the seven of a week for a weekly one.
    var symbol: String { name.localizedCaseInsensitiveContains("week") ? "7.calendar" : "calendar" }
}

enum JournalText {
    /// A piece of a post's body: the same reading of its markdown-ish lines as
    /// the website's (src/lib/journal/markdown-blocks.ts).
    enum Block: Hashable {
        case heading(level: Int, String)
        case paragraph(String)
        case list([String])
    }

    static func blocks(_ content: String) -> [Block] {
        var blocks: [Block] = []
        var items: [String] = []
        func endList() {
            if !items.isEmpty { blocks.append(.list(items)) }
            items = []
        }
        for line in content.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if let bullet = line.wholeMatch(of: /\s*[-*+•·]\s+(.*)/) {
                items.append(String(bullet.1))
                continue
            }
            endList()
            if let heading = line.wholeMatch(of: /\s*(#{1,3})\s+(.*)/) {
                blocks.append(.heading(level: heading.1.count, String(heading.2)))
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                blocks.append(.paragraph(line))
            }
        }
        endList()
        return blocks
    }

    /// "Saturday, December 26", with the year when it isn't this one.
    static func day(_ date: String, today: Date = .now, calendar: Calendar = .current) -> String {
        guard let day = parse(date, calendar) else { return date }
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).month(.wide).day()
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: today)
        return day.formatted(sameYear ? style : style.year())
    }

    static func parse(_ date: String, _ calendar: Calendar = .current) -> Date? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// YYYY-MM-DD, as the website keeps a post's day.
    static func isoDay(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "December Chatbot Recap": the month it's pasted in, as the website does.
    static func recapTitle(_ now: Date = .now) -> String {
        "\(now.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en_US")))) Chatbot Recap"
    }

    /// What was pasted as a link, or nil when it isn't one (src/lib/journal/link-url.ts).
    static func link(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.rangeOfCharacter(from: .whitespaces) == nil else { return nil }
        let full = text.firstMatch(of: /^[A-Za-z][A-Za-z\d+.\-]*:/) != nil ? text : "https://\(text)"
        guard let url = URL(string: full), ["http", "https"].contains(url.scheme?.lowercased()),
              url.user == nil, let host = url.host(), host.contains(".")
        else { return nil }
        return url
    }

    /// "Rosa and Theo", "Rosa, Theo, and Sam".
    static func names(_ names: [String]) -> String {
        names.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }
}
