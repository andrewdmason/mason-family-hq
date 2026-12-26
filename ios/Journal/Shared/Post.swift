import Foundation

// What the website's journal API answers with (src/lib/journal/app-posts.ts).

/// Who a post is for. The two feeds are the same split: Journal is what's
/// personal, Family what's shared.
enum Audience: String, Codable, Hashable, CaseIterable, Sendable {
    case personal = "private"
    case family

    var label: String { self == .family ? "Family" : "Personal" }
    var symbol: String { self == .family ? "person.2.fill" : "lock.fill" }
}

enum Feed: String, Codable, Hashable, CaseIterable, Sendable {
    case journal, family

    var title: String { self == .family ? "Family" : "Journal" }
    /// Who a post started from this feed is for, until its writer says otherwise.
    var audience: Audience { self == .family ? .family : .personal }
}

/// A post as its card shows it.
struct Post: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case standard, quote, link, recap
    }

    struct Photo: Codable, Identifiable, Hashable, Sendable {
        var id: UUID
        var url: String
        var videoUrl: String?
    }

    struct Link: Codable, Hashable, Sendable {
        var url: String
        var host: String
        var label: String
        /// "x", "youtube" or "card".
        var embed: String
        var note: String?
        var description: String?
        var imageUrl: String?
        var siteName: String?
    }

    var id: UUID
    /// The day it's about, YYYY-MM-DD.
    var date: String
    var kind: Kind
    /// Still being written.
    var isOpen: Bool
    var visibility: Audience
    var title: String?
    var summary: String?
    /// The kind of question it answers, when it answers one.
    var category: String?
    var quote: String?
    var attribution: String?
    var link: Link?
    var photos: [Photo]
    /// A drawing for it is on its way.
    var isMakingPhoto: Bool
    /// Set in the Family feed alone.
    var author: String?
    var commenters: [String]
    var isMine: Bool
    var isUnread: Bool
    var closedAt: Date?

    /// Just finished, and the website is still writing its summary. A summary
    /// that never comes stops being waited for after a minute.
    func isAwaitingSummary(now: Date = .now) -> Bool {
        guard kind == .standard, !isOpen, (summary ?? "").isEmpty, let closedAt else { return false }
        return now.timeIntervalSince(closedAt) < 60
    }
}

/// A post in full.
struct Entry: Codable, Sendable {
    struct Message: Codable, Identifiable, Hashable, Sendable {
        enum Role: String, Codable, Sendable { case user, assistant }
        var id: UUID
        var role: Role
        var content: String
    }

    /// A stretch of the post a comment can hang from.
    struct Block: Codable, Identifiable, Hashable, Sendable {
        var index: Int
        var isQuestion: Bool
        var content: String
        var id: Int { index }
    }

    struct Comment: Codable, Identifiable, Hashable, Sendable {
        var id: UUID
        var block: Int
        var content: String
        var author: String
        var isMine: Bool
        var createdAt: Date
    }

    var post: Post
    /// A recap's words.
    var recap: String?
    var messages: [Message]
    var blocks: [Block]
    var comments: [Comment]
    var canComment: Bool
    var canManagePhotos: Bool
    /// Can take down anyone's comment.
    var canModerate: Bool
    // Where the writing was left, for a post that's still open.
    var questionMode: Bool
    var timerFlippedOff: Bool
    var timerStartedAt: Date?
    var draft: String
}

/// A kind of question the interviewer can ask. A recurring one is a post of
/// its own to start, and is due when it's been long enough.
struct QuestionKind: Codable, Identifiable, Hashable, Sendable {
    var name: String
    var label: String
    var isRecurring: Bool
    var isDue: Bool
    var id: String { name }
}

/// A question on offer.
struct Question: Codable, Identifiable, Hashable, Sendable {
    var text: String
    var type: String?
    var visibility: Audience
    var conciseTitle: String?
    var id: String { text }

    /// "recent-calendar" as "Recent calendar", the way the website says it.
    var category: String? {
        guard let type, !type.isEmpty else { return nil }
        let words = type.replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

extension JSONDecoder {
    static let journal: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            if let date = (try? style.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a date: \(text)"))
        }
        return decoder
    }()
}

extension JSONEncoder {
    static let journal: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            // The style cuts to the millisecond instead of rounding, which would
            // lose one each time a date's saved and read back.
            try container.encode(date.addingTimeInterval(0.0005).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return encoder
    }()
}
