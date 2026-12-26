import Foundation
import MasonKit
import Supabase

/// The journal on the website.
@MainActor
final class JournalAPI: JournalBackend {
    private struct Reply: Decodable {
        var id: UUID?
        var error: String?
    }

    func posts(_ feed: Feed) async throws -> [Post] {
        struct Answer: Decodable { var posts: [Post] }
        return try await read(Answer.self, "app/feed", ["feed": feed.rawValue]).posts
    }

    func entry(_ id: UUID) async throws -> Entry {
        try await read(Entry.self, "app/entry", ["id": id.wire])
    }

    func kinds() async throws -> [QuestionKind] {
        struct Answer: Decodable { var kinds: [QuestionKind] }
        return try await read(Answer.self, "app/templates").kinds
    }

    func send(_ change: Change) async throws -> UUID? {
        let (action, body) = change.request
        // A link's page is read and a recap summed up before they answer, and
        // drawing a photo takes a minute or two.
        var timeout: TimeInterval = 60
        if case .drawPhoto = change { timeout = 300 }
        return try await read(Reply.self, "app/\(action)", body, timeout: timeout).id
    }

    private struct Questions: Decodable { var candidates: [Question] }

    func questions(on id: UUID) async throws -> [Question] {
        try await read(Questions.self, "opening-candidates",
                       ["entryId": id.wire, "tz": TimeZone.current.identifier], timeout: 120).candidates
    }

    func otherQuestions(on id: UUID, kind: String?, audience: Audience?) async throws -> [Question] {
        var body: [String: Any] = ["entryId": id.wire, "tz": TimeZone.current.identifier]
        body["categoryName"] = kind
        body["audience"] = audience?.rawValue ?? "any"
        return try await read(Questions.self, "regenerate-opening", body, timeout: 120).candidates
    }

    func reply(to id: UUID, text: String) -> AsyncThrowingStream<String, Error> {
        stream("chat", ["entryId": id.wire, "userMessage": text])
    }

    func askAgain(_ id: UUID) -> AsyncThrowingStream<String, Error> {
        stream("regenerate", ["entryId": id.wire])
    }

    func summarize(_ id: UUID) async throws {
        struct Done: Decodable {}
        _ = try await read(Done.self, "close", ["entryId": id.wire], timeout: 300)
    }

    func addPhoto(to id: UUID, _ media: Media) async throws {
        struct Upload: Decodable {
            var originalPath, originalToken, displayPath, displayToken: String
        }
        let upload = try await read(Upload.self, "app/photo-upload", [
            "id": id.wire, "photoId": UUID().wire, "ext": media.fileExtension,
        ])
        let bucket = Session.shared.client.storage.from("journal-photos")
        do {
            _ = try await bucket.uploadToSignedURL(
                upload.originalPath, token: upload.originalToken, fileURL: media.file,
                options: FileOptions(contentType: media.contentType))
            _ = try await bucket.uploadToSignedURL(
                upload.displayPath, token: upload.displayToken, data: media.display,
                options: FileOptions(contentType: "image/jpeg"))
        } catch let error as URLError {
            throw error.code == .cancelled ? error : JournalProblem.offline
        } catch {
            throw JournalProblem.refused("That file couldn't be uploaded.")
        }
        _ = try await read(Reply.self, "app/photo-attach", [
            "id": id.wire, "originalPath": upload.originalPath, "displayPath": upload.displayPath,
            "isVideo": media.isVideo,
        ])
    }

    // MARK: Asking

    /// `--website=<url>` points the app at another server.
    private static let website = Launch.value("website").flatMap(URL.init(string:)) ?? Config.website

    private func request(_ path: String, _ body: [String: Any], timeout: TimeInterval) async throws -> URLRequest {
        let token: String
        do {
            token = try await Session.shared.client.auth.session.accessToken
        } catch {
            throw JournalProblem.offline
        }
        var request = URLRequest(url: Self.website.appending(path: "journal/api/\(path)"))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(TimeZone.current.identifier, forHTTPHeaderField: "X-Timezone")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func read<T: Decodable>(
        _ type: T.Type, _ path: String, _ body: [String: Any] = [:], timeout: TimeInterval = 60
    ) async throws -> T {
        let request = try await request(path, body, timeout: timeout)
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw JournalProblem.offline
        }
        try Self.check(response, data)
        guard let answer = try? JSONDecoder.journal.decode(T.self, from: data) else {
            throw JournalProblem.refused("Family HQ gave an answer this copy of the app can't read.")
        }
        return answer
    }

    private static func check(_ response: URLResponse, _ data: Data) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 500
        guard !(200..<300).contains(status) else { return }
        // The app's own actions explain themselves in JSON, the older routes in plain words.
        let why = (try? JSONDecoder().decode(Reply.self, from: data))?.error
            ?? (status < 600 && data.count < 300 ? String(data: data, encoding: .utf8) : nil)
        let words = why.flatMap { $0.contains("<") || $0.isEmpty ? nil : $0 }
        throw JournalProblem.refused(words ?? "That didn't go through. Try again.")
    }

    private func stream(_ path: String, _ body: [String: Any]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try await self.request(path, body, timeout: 120)
                    let (bytes, response): (URLSession.AsyncBytes, URLResponse)
                    do {
                        (bytes, response) = try await URLSession.shared.bytes(for: request)
                    } catch {
                        throw JournalProblem.offline
                    }
                    if (response as? HTTPURLResponse)?.statusCode != 200 {
                        var data = Data()
                        for try await byte in bytes { data.append(byte) }
                        try Self.check(response, data)
                    }
                    var words = ""
                    for try await character in bytes.characters {
                        words.append(character)
                        // By the word, not the letter: each one redraws the question.
                        if character.isWhitespace { continuation.yield(words) }
                    }
                    // The route can only report a failure in the text itself.
                    if let error = words.range(of: "[error: ") {
                        words = String(words[..<error.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                        if words.isEmpty { throw JournalProblem.refused("The interviewer didn't answer. Try again.") }
                    }
                    continuation.yield(words)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension UUID {
    /// As Postgres writes it.
    var wire: String { uuidString.lowercased() }
}

extension Change {
    /// The website's name for this change, and what it's sent.
    var request: (action: String, body: [String: Any]) {
        switch self {
        case .startText(let audience, let date):
            var body: [String: Any] = ["visibility": audience.rawValue]
            body["date"] = date
            return ("start-text", body)
        case .startQuestion: return ("start-question", [:])
        case .pick(let id, let question): return ("pick", ["id": id.wire, "question": question])
        case .postQuote(let quote, let attribution, let audience):
            return ("post-quote", ["quote": quote, "attribution": attribution, "visibility": audience.rawValue])
        case .postLink(let url, let note, let audience):
            return ("post-link", ["url": url, "note": note, "visibility": audience.rawValue])
        case .postRecap(let title, let body, let audience):
            return ("post-recap", ["title": title, "body": body, "visibility": audience.rawValue])
        case .append(let id, let text): return ("append", ["id": id.wire, "text": text])
        case .draft(let id, let text): return ("draft", ["id": id.wire, "text": text])
        case .title(let id, let title): return ("title", ["id": id.wire, "title": title])
        case .questionMode(let id, let on): return ("question-mode", ["id": id.wire, "on": on])
        case .timerDone(let id): return ("timer-done", ["id": id.wire])
        case .dropQuestion(let id): return ("drop-question", ["id": id.wire])
        case .finish(let id): return ("finish", ["id": id.wire])
        case .editText(let id, let title, let messages):
            return ("edit-text", [
                "id": id.wire, "title": title,
                "messages": messages.map { ["id": $0.id.wire, "content": $0.content] },
            ])
        case .editQuote(let id, let quote, let attribution):
            return ("edit-quote", ["id": id.wire, "quote": quote, "attribution": attribution])
        case .editLink(let id, let url, let note): return ("edit-link", ["id": id.wire, "url": url, "note": note])
        case .editRecap(let id, let title, let body):
            return ("edit-recap", ["id": id.wire, "title": title, "body": body])
        case .date(let id, let date): return ("date", ["id": id.wire, "date": date])
        case .visibility(let id, let audience):
            return ("visibility", ["id": id.wire, "visibility": audience.rawValue])
        case .delete(let id): return ("delete", ["id": id.wire])
        case .deletePhoto(let id): return ("photo-delete", ["photoId": id.wire])
        case .drawPhoto(let id): return ("photo-draw", ["id": id.wire])
        case .comment(let id, let block, let text):
            return ("comment", ["id": id.wire, "block": block, "text": text])
        case .editComment(let id, let text): return ("comment-edit", ["commentId": id.wire, "text": text])
        case .deleteComment(let id): return ("comment-delete", ["commentId": id.wire])
        case .viewed(let id): return ("viewed", ["id": id.wire])
        }
    }
}

/// What the app was launched with, for trying it out. Values ride on the flag
/// with an `=`: the Mac takes a bare word after a flag for a file to open.
enum Launch {
    static let isDemo = CommandLine.arguments.contains("--demo")

    static func value(_ name: String) -> String? {
        let flag = "--\(name)="
        return CommandLine.arguments.first { $0.hasPrefix(flag) }.map { String($0.dropFirst(flag.count)) }
    }
}
