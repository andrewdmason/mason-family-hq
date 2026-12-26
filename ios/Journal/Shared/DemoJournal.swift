import Foundation

/// A made-up journal for `--demo`, for trying the app with no account. It
/// answers like the website does and forgets everything on quitting.
@MainActor
final class DemoJournal: JournalBackend {
    private(set) var entries: [Entry]
    private var asked = 0
    /// How long an answer takes; none in the tests.
    private let pause: Duration

    init(pause: Duration = .milliseconds(250), entries: [Entry]? = nil) {
        self.pause = pause
        self.entries = entries ?? Self.made
    }

    private func wait(_ times: Int = 1) async { try? await Task.sleep(for: pause * times) }

    // MARK: Reading

    func posts(_ feed: Feed) async throws -> [Post] {
        await wait()
        return Self.cards(entries, feed)
    }

    static func cards(_ entries: [Entry], _ feed: Feed) -> [Post] {
        entries.map(\.post)
            .filter { ($0.visibility == .family) == (feed == .family) }
            .filter { !$0.isOpen || $0.title != nil || $0.summary != nil || !$0.photos.isEmpty }
            .sorted { $0.date > $1.date }
    }

    func entry(_ id: UUID) async throws -> Entry {
        await wait()
        guard let at = index(id) else { throw JournalProblem.refused("That post isn't here any more.") }
        return entries[at]
    }

    func kinds() async throws -> [QuestionKind] { Self.kinds }

    // MARK: Changing

    func send(_ change: Change) async throws -> UUID? {
        await wait()
        switch change {
        case .startText(let audience, let date): return add(audience, date: date) { $0.post.title = "" }
        case .startQuestion: return add(.personal)
        case .pick(let id, let text):
            let question = Self.questions.joined().first { $0.text == text }
            try edit(id) {
                $0.messages = [.init(id: UUID(), role: .assistant, content: text)]
                $0.post.title = question?.conciseTitle
                $0.post.category = question?.category
                $0.post.visibility = question?.visibility ?? .personal
                $0.questionMode = true
                $0.timerStartedAt = .now
            }
        case .postQuote(let quote, let attribution, let audience):
            return add(audience, done: true) {
                $0.post.kind = .quote
                $0.post.quote = quote
                $0.post.attribution = attribution.isEmpty ? nil : attribution
            }
        case .postLink(let url, let note, let audience):
            guard let link = JournalText.link(url) else { throw JournalProblem.refused("That doesn't look like a link.") }
            return add(audience, done: true) {
                $0.post.kind = .link
                $0.post.title = link.host()
                $0.post.link = Self.link(link, note: note)
            }
        case .postRecap(let title, let body, let audience):
            return add(audience, done: true) {
                $0.post.kind = .recap
                $0.post.title = title
                $0.post.summary = "A month of questions, in one sitting."
                $0.recap = body
            }
        case .append(let id, let text):
            try edit(id) { $0.messages.append(.init(id: UUID(), role: .user, content: text)) }
        case .draft(let id, let text): try edit(id) { $0.draft = text }
        case .title(let id, let title): try edit(id) { $0.post.title = title.isEmpty ? nil : title }
        case .questionMode(let id, let on): try edit(id) { $0.questionMode = on }
        case .timerDone(let id): try edit(id) { ($0.questionMode, $0.timerFlippedOff) = (false, true) }
        case .dropQuestion(let id): try edit(id) { _ = $0.messages.popLast() }
        case .finish(let id):
            try edit(id) {
                $0.post.isOpen = false
                $0.post.closedAt = .now
                $0.canComment = $0.post.visibility == .family
            }
        case .editText(let id, let title, let messages):
            try edit(id) { entry in
                entry.post.title = title
                for edited in messages {
                    guard let at = entry.messages.firstIndex(where: { $0.id == edited.id }) else { continue }
                    entry.messages[at].content = edited.content
                }
            }
        case .editQuote(let id, let quote, let attribution):
            try edit(id) { ($0.post.quote, $0.post.attribution) = (quote, attribution) }
        case .editLink(let id, let url, let note):
            guard let link = JournalText.link(url) else { throw JournalProblem.refused("That doesn't look like a link.") }
            try edit(id) { $0.post.link = Self.link(link, note: note) }
        case .editRecap(let id, let title, let body):
            try edit(id) { ($0.post.title, $0.recap) = (title, body) }
        case .date(let id, let date): try edit(id) { $0.post.date = date }
        case .visibility(let id, let audience):
            try edit(id) {
                $0.post.visibility = audience
                $0.canComment = audience == .family && !$0.post.isOpen
                $0.post.author = audience == .family ? "Sam" : nil
            }
        case .delete(let id): entries.removeAll { $0.post.id == id }
        case .deletePhoto(let id):
            for at in entries.indices { entries[at].post.photos.removeAll { $0.id == id } }
        case .drawPhoto(let id):
            try edit(id) { $0.post.isMakingPhoto = true }
            await wait(12)
            try edit(id) {
                $0.post.isMakingPhoto = false
                $0.post.photos.append(Self.picture("Big Sur Mountains"))
            }
        case .comment(let id, let block, let text):
            try edit(id) {
                $0.comments.append(.init(id: UUID(), block: block, content: text, author: "Sam", isMine: true, createdAt: .now))
            }
        case .editComment(let id, let text):
            for at in entries.indices {
                guard let comment = entries[at].comments.firstIndex(where: { $0.id == id }) else { continue }
                entries[at].comments[comment].content = text
            }
        case .deleteComment(let id):
            for at in entries.indices { entries[at].comments.removeAll { $0.id == id } }
        case .viewed(let id): try edit(id) { $0.post.isUnread = false }
        }
        return nil
    }

    func questions(on id: UUID) async throws -> [Question] {
        await wait(4)
        return Self.questions[asked % Self.questions.count]
    }

    func otherQuestions(on id: UUID, kind: String?, audience: Audience?) async throws -> [Question] {
        asked += 1
        return try await questions(on: id)
    }

    func reply(to id: UUID, text: String) -> AsyncThrowingStream<String, Error> {
        try? edit(id) { $0.messages.append(.init(id: UUID(), role: .user, content: text)) }
        return ask(id, "What do you think you'll still remember about it a year from now?")
    }

    func askAgain(_ id: UUID) -> AsyncThrowingStream<String, Error> {
        try? edit(id) { _ = $0.messages.popLast() }
        return ask(id, "Who would you have wanted there with you, and what would they have said?")
    }

    private func ask(_ id: UUID, _ question: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                await self.wait(2)
                var words = ""
                for word in question.split(separator: " ") {
                    words += words.isEmpty ? String(word) : " \(word)"
                    continuation.yield(words)
                    try? await Task.sleep(for: self.pause / 5)
                }
                try? self.edit(id) { $0.messages.append(.init(id: UUID(), role: .assistant, content: question)) }
                continuation.finish()
            }
        }
    }

    func summarize(_ id: UUID) async throws {
        await wait(8)
        try edit(id) {
            $0.post.summary = "A few lines on an ordinary day; Worth keeping"
            Self.lay(&$0)
        }
    }

    func addPhoto(to id: UUID, _ media: Media) async throws {
        await wait(4)
        let file = FileManager.default.temporaryDirectory.appending(path: "demo-\(UUID().wire).jpg")
        try media.display.write(to: file)
        try edit(id) { $0.post.photos.append(.init(id: UUID(), url: file.absoluteString, videoUrl: nil)) }
    }

    // MARK: Keeping

    private func index(_ id: UUID) -> Int? { entries.firstIndex { $0.post.id == id } }

    private func edit(_ id: UUID, _ change: (inout Entry) -> Void) throws {
        guard let at = index(id) else { throw JournalProblem.refused("That post isn't here any more.") }
        change(&entries[at])
        Self.lay(&entries[at])
    }

    private func add(_ audience: Audience, date: String? = nil, done: Bool = false, _ fill: (inout Entry) -> Void = { _ in }) -> UUID {
        var entry = Self.blank(date ?? JournalText.isoDay(.now), audience, isOpen: !done)
        fill(&entry)
        Self.lay(&entry)
        entries.insert(entry, at: 0)
        return entry.post.id
    }

    /// The blocks a post's words fall into, as the website's entry-blocks.ts has it.
    private static func lay(_ entry: inout Entry) {
        guard entry.post.kind == .standard else {
            entry.blocks = [.init(index: 0, isQuestion: false, content: "")]
            return
        }
        let pieces: [(Bool, String)] = entry.messages.allSatisfy { $0.role == .user }
            ? entry.messages.flatMap { $0.content.components(separatedBy: "\n\n") }.map { (false, $0) }
            : entry.messages.map { ($0.role == .assistant, $0.content) }
        entry.blocks = pieces.enumerated().map { .init(index: $0.offset, isQuestion: $0.element.0, content: $0.element.1) }
    }

    // MARK: The made-up journal

    private static func blank(_ date: String, _ audience: Audience, isOpen: Bool) -> Entry {
        Entry(
            post: Post(
                id: UUID(), date: date, kind: .standard, isOpen: isOpen, visibility: audience,
                photos: [], isMakingPhoto: false, author: audience == .family ? "Sam" : nil, commenters: [],
                isMine: true, isUnread: false, closedAt: isOpen ? nil : .now),
            messages: [], blocks: [], comments: [], canComment: audience == .family && !isOpen, canManagePhotos: true, canModerate: true,
            questionMode: false, timerFlippedOff: false, timerStartedAt: nil, draft: "")
    }

    private static func post(_ daysAgo: Int, _ audience: Audience = .personal, isOpen: Bool = false, _ fill: (inout Entry) -> Void) -> Entry {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        var entry = blank(JournalText.isoDay(day), audience, isOpen: isOpen)
        entry.post.closedAt = isOpen ? nil : day.addingTimeInterval(-3600)
        fill(&entry)
        lay(&entry)
        return entry
    }

    private static func said(_ text: String) -> Entry.Message { .init(id: UUID(), role: .user, content: text) }
    private static func asked(_ text: String) -> Entry.Message { .init(id: UUID(), role: .assistant, content: text) }

    /// One of the pictures every Mac comes with.
    static func picture(_ name: String) -> Post.Photo {
        let file = URL(filePath: "/System/Library/Desktop Pictures/.thumbnails/\(name).heic")
        return .init(id: UUID(), url: file.absoluteString, videoUrl: nil)
    }

    private static func link(_ url: URL, note: String) -> Post.Link {
        .init(url: url.absoluteString, host: url.host() ?? "", label: url.host() ?? "", embed: "card",
              note: note.isEmpty ? nil : note, description: nil, imageUrl: nil, siteName: url.host())
    }

    static let kinds: [QuestionKind] = [
        .init(name: "recent-calendar", label: "Recent calendar", isRecurring: false, isDue: false),
        .init(name: "reminiscence", label: "Reminiscence", isRecurring: false, isDue: false),
        .init(name: "currently-reading", label: "Currently reading", isRecurring: false, isDue: false),
        .init(name: "gratitude", label: "Gratitude", isRecurring: false, isDue: false),
        .init(name: "monthly-recap", label: "Monthly recap", isRecurring: true, isDue: true),
        .init(name: "weekly-recap", label: "Weekly recap", isRecurring: true, isDue: false),
    ]

    static let questions: [[Question]] = [
        [
            .init(text: "The tide pools were Saturday’s plan, but it sounds like the drive home was the real event. What happened on that drive?",
                  type: "recent-calendar", visibility: .family, conciseTitle: "The drive home"),
            .init(text: "What’s something your grandmother did in her kitchen that you now catch yourself doing?",
                  type: "reminiscence", visibility: .family, conciseTitle: "Her kitchen, my hands"),
            .init(text: "What did you change your mind about this month, and who changed it?",
                  type: "gratitude", visibility: .personal, conciseTitle: "Changing my mind"),
        ],
        [
            .init(text: "Which sentence from the book you’re reading would you read aloud to someone tonight?",
                  type: "currently-reading", visibility: .personal, conciseTitle: "Read aloud"),
            .init(text: "What was the smell of the house you grew up in?",
                  type: "reminiscence", visibility: .family, conciseTitle: "The smell of home"),
            .init(text: "What’s a small thing that went right this week that nobody else noticed?",
                  type: "gratitude", visibility: .personal, conciseTitle: "Went right"),
        ],
    ]

    static let made: [Entry] = [
        post(0, isOpen: true) {
            $0.post.title = "Starting the garden over"
            $0.draft = "The raised beds came apart this morning, and I was happier about it than I should have been. The boards had gone soft at the corners years ago."
            $0.timerStartedAt = Date.now.addingTimeInterval(-130)
        },
        post(1) {
            $0.post.title = "Low tide at Point Reyes"
            $0.post.summary = "Up before six for the tide; Sea stars, cold hands, and a thermos that saved the morning"
            $0.post.photos = [picture("Big Sur Coastline"), picture("Big Sur Shore Rocks"), picture("Big Sur Waters Edge")]
            $0.messages = [said("We were on the road before six, which nobody thought we’d manage. The fog sat right down on the water until about eight and then lifted all at once, like someone had remembered to raise the blinds.\n\nRosa found the first sea star. After that everyone had to find one of their own, and nobody would leave until they had.\n\n## What I want to remember\n\n- The thermos, passed around like something holy\n- How quiet the kids got\n- Driving home with the heat on and every window fogged")]
        },
        post(3) {
            $0.post.kind = .quote
            $0.post.quote = "You don’t have to finish the day. You only have to leave it somewhere you can find it."
            $0.post.attribution = "Rosa, putting away the dishes"
        },
        post(6) {
            $0.post.title = "Learning the slow movement"
            $0.post.category = "Gratitude"
            $0.post.summary = "Practising badly on purpose; The left hand finally stops shouting; What a teacher’s silence is for"
            $0.messages = [
                asked("You mentioned the piano has been going better. What changed?"),
                said("I stopped trying to play it well. My teacher had me play the slow movement at half the speed, as badly as I liked, and just listen to where the left hand was shouting over the right."),
                asked("What did you hear, once you were listening for it?"),
                said("That I rush whenever it gets beautiful. As if I’m embarrassed by it. So now I stay a beat longer than is comfortable, and it’s the first time the piece has sounded like it has a floor under it."),
            ]
        },
        post(9) {
            $0.post.kind = .link
            $0.post.title = "The Quiet Art of Repairing Things"
            $0.post.link = .init(
                url: "https://example.com/repair", host: "example.com", label: "example.com/repair", embed: "card",
                note: "I keep coming back to the part about the teapot.",
                description: "A potter in Mashiko on why she mends what other people throw away, and what the cracks are for.",
                imageUrl: picture("Catalina Rock").url, siteName: "Example Magazine")
        },
        post(25) {
            $0.post.kind = .recap
            $0.post.title = JournalText.recapTitle(Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now)
            $0.post.summary = "A month of sourdough failures, a science fair volcano, and one very long question about gutters."
            $0.recap = "# What you were working on\n\nMostly the house. You asked about gutters eleven times.\n\n- Sourdough that wouldn’t rise\n- A volcano for the science fair\n- Whether to repair or replace the fence\n\n## A thread worth keeping\n\nYou kept returning to the question of **what’s worth fixing**, in the house and out of it."
        },
        post(2, .family) {
            $0.post.author = "Rosa"
            $0.post.title = "The lantern walk"
            $0.post.summary = "Forty paper lanterns, one gust of wind; The whole street came out"
            $0.post.photos = [picture("Catalina Evening")]
            $0.post.isMine = false
            $0.post.isUnread = true
            $0.post.commenters = ["Theo", "Sam"]
            $0.canManagePhotos = false
            $0.messages = [said("We made forty lanterns and lost nine of them to the wind before we got to the corner.\n\nThen the Okafors came out with theirs, and the people from the yellow house, and by the end I couldn’t tell whose were whose.")]
            $0.comments = [
                .init(id: UUID(), block: 0, content: "Mine was the one that went over the fence.", author: "Theo", isMine: false, createdAt: .now),
                .init(id: UUID(), block: 0, content: "It’s still in the Okafors’ tree.", author: "Sam", isMine: true, createdAt: .now),
            ]
        },
        post(5, .family) {
            $0.post.kind = .quote
            $0.post.author = "Theo"
            $0.post.isMine = false
            $0.canManagePhotos = false
            $0.post.quote = "I’m not lost. I’m early for somewhere else."
            $0.post.attribution = "Me, in the car park"
        },
        post(12, .family) {
            $0.post.title = "Snow, finally"
            $0.post.summary = "Four inches by breakfast; The good sled is still the bad sled"
            $0.post.photos = [picture("Big Sur Mountains"), picture("Big Sur Horizon")]
            $0.messages = [said("Four inches by breakfast, and the whole hill to ourselves until ten.")]
        },
    ]
}
