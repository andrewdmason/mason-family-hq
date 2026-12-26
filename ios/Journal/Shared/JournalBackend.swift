import Foundation

/// A change to the journal. Each is an action of the website's journal API
/// (src/app/(journal)/journal/api/app/[action]/route.ts), which runs the same
/// function the website itself does.
enum Change: Sendable {
    /// A blank page. `date` is YYYY-MM-DD, when it isn't about today.
    case startText(Audience, date: String?)
    /// A blank entry for questions to be written on.
    case startQuestion
    case pick(UUID, question: String)
    case postQuote(String, attribution: String, Audience)
    case postLink(String, note: String, Audience)
    case postRecap(title: String, body: String, Audience)

    case append(UUID, String)
    case draft(UUID, String)
    case title(UUID, String)
    case questionMode(UUID, Bool)
    case timerDone(UUID)
    case dropQuestion(UUID)
    case finish(UUID)

    case editText(UUID, title: String, messages: [Entry.Message])
    case editQuote(UUID, String, attribution: String)
    case editLink(UUID, String, note: String)
    case editRecap(UUID, title: String, body: String)
    case date(UUID, String)
    case visibility(UUID, Audience)
    case delete(UUID)

    case deletePhoto(UUID)
    case drawPhoto(UUID)

    case comment(UUID, block: Int, String)
    case editComment(UUID, String)
    case deleteComment(UUID)
    case viewed(UUID)
}

/// Where the journal comes from: the website, or a made-up one (`--demo`).
@MainActor
protocol JournalBackend: AnyObject {
    func posts(_ feed: Feed) async throws -> [Post]
    func entry(_ id: UUID) async throws -> Entry
    func kinds() async throws -> [QuestionKind]

    /// Make a change. Answers with the post's id when it starts one.
    @discardableResult
    func send(_ change: Change) async throws -> UUID?

    /// The questions on offer on a blank entry; new ones when asked for.
    func questions(on id: UUID) async throws -> [Question]
    func otherQuestions(on id: UUID, kind: String?, audience: Audience?) async throws -> [Question]

    /// Send what's been written and hear the interviewer's next question, as
    /// it's written.
    func reply(to id: UUID, text: String) -> AsyncThrowingStream<String, Error>
    /// A different question in place of the last one.
    func askAgain(_ id: UUID) -> AsyncThrowingStream<String, Error>

    /// Have the website write a finished post's summary.
    func summarize(_ id: UUID) async throws
    func addPhoto(to id: UUID, _ media: Media) async throws
}

/// A photo or video ready to upload: the file as it was, and the picture shown
/// for it.
struct Media: Sendable {
    var file: URL
    var fileExtension: String
    var contentType: String
    var isVideo: Bool
    /// A JPEG no more than 2,000 points on its long side; a video's first frame.
    var display: Data
}

/// Why something didn't happen, in words fit to show.
enum JournalProblem: LocalizedError, Equatable {
    case offline
    case refused(String)

    var errorDescription: String? {
        switch self {
        case .offline: "Family HQ couldn't be reached."
        case .refused(let why): why
        }
    }
}
