import Foundation
import Observation

/// A text post being written: its title, what's been said so far, and the
/// passage under the cursor. Everything saves itself as it's typed.
///
/// The website has nothing until there's something to keep: looking at a blank
/// page and leaving makes no post.
@MainActor
@Observable
final class Writing: Identifiable {
    /// What's already been said: the writer's passages and the interviewer's
    /// questions, in order.
    struct Passage: Identifiable, Hashable {
        let id: UUID
        var isQuestion: Bool
        var text: String
    }

    struct Photo: Identifiable {
        let id: UUID
        /// Where it is on the website; nil while it's on its way there.
        var remote: Post.Photo?
        /// The picture to show until then.
        var preview: Data?
    }

    nonisolated let id = UUID()
    let backend: any JournalBackend
    private(set) var entryID: UUID?
    var title = "" { didSet { if title != oldValue { isTitleDirty = true; touch() } } }
    var draft = "" { didSet { if draft != oldValue { isDraftDirty = true; touch() } } }
    private(set) var passages: [Passage] = []
    private(set) var photos: [Photo] = []
    private(set) var audience: Audience
    /// The interviewer asks a question after each passage that's sent.
    private(set) var isInterviewing = false
    /// A question as it's being written; nil when none is.
    private(set) var incoming: String?
    private(set) var isFinishing = false
    var problem: String?
    /// When the five minutes started.
    private(set) var startedAt: Date?
    /// The interviewer steps back once, when the five minutes are up; after
    /// that it's the writer's to turn on and off.
    private(set) var hasSteppedBack = false
    /// The day the first photo was taken, offered as the post's own.
    private(set) var offeredDay: String?
    private(set) var day: String?

    static let minimum: TimeInterval = 5 * 60

    @ObservationIgnored private var isTitleDirty = false
    @ObservationIgnored private var isDraftDirty = false
    @ObservationIgnored private var isSetting = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var starting: Task<UUID, Error>?
    @ObservationIgnored private let pause: Duration

    init(backend: any JournalBackend, audience: Audience, pause: Duration = .milliseconds(800)) {
        self.backend = backend
        self.audience = audience
        self.pause = pause
    }

    /// Pick up a post that's still open.
    init(backend: any JournalBackend, resuming entry: Entry, pause: Duration = .milliseconds(800)) {
        self.backend = backend
        self.pause = pause
        audience = entry.post.visibility
        entryID = entry.post.id
        set(title: entry.post.title ?? "", draft: entry.draft)
        passages = entry.messages.map { Passage(id: $0.id, isQuestion: $0.role == .assistant, text: $0.content) }
        photos = entry.post.photos.map { Photo(id: $0.id, remote: $0) }
        isInterviewing = entry.questionMode
        hasSteppedBack = entry.timerFlippedOff
        startedAt = entry.timerStartedAt
        day = entry.post.date
    }

    /// Change the words without saving them: they came from the website, or
    /// are on their way there.
    private func set(title: String, draft: String) {
        let dirty = (isTitleDirty, isDraftDirty)
        isSetting = true
        self.title = title
        self.draft = draft
        isSetting = false
        (isTitleDirty, isDraftDirty) = dirty
    }

    // MARK: Where it stands

    private var words: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The last thing said is a question with no answer yet.
    var isAsked: Bool { passages.last?.isQuestion == true }
    /// The opening question was picked from a set, so only a follow-up can be
    /// swapped for another.
    var canAskAgain: Bool { isAsked && passages.count > 1 && incoming == nil }
    var canSend: Bool { !words.isEmpty && incoming == nil && !isFinishing }
    var isUploading: Bool { photos.contains { $0.remote == nil } }
    var isEmpty: Bool {
        words.isEmpty && title.trimmingCharacters(in: .whitespaces).isEmpty && passages.isEmpty && photos.isEmpty
    }
    /// There's something of the writer's own to post.
    var canFinish: Bool {
        !isFinishing && incoming == nil && !isUploading
            && (!words.isEmpty || passages.contains { !$0.isQuestion } || !photos.isEmpty)
    }

    /// How much of the five minutes has gone, 0 to 1.
    func progress(at now: Date = .now) -> Double {
        guard let startedAt else { return 0 }
        return min(1, max(0, now.timeIntervalSince(startedAt) / Self.minimum))
    }

    // MARK: Saving

    private func touch() {
        guard !isSetting, saving == nil else { return }
        saving = Task { [weak self, pause] in
            try? await Task.sleep(for: pause)
            await self?.save()
            self?.saving = nil
            // Typed while that was on its way.
            if let self, self.isTitleDirty || self.isDraftDirty, self.problem == nil { self.touch() }
        }
    }

    private func save() async {
        guard entryID != nil || !isEmpty else { return }
        do {
            let id = try await start()
            if isTitleDirty {
                isTitleDirty = false
                do { try await backend.send(.title(id, title)) } catch { isTitleDirty = true; throw error }
            }
            if isDraftDirty {
                isDraftDirty = false
                do { try await backend.send(.draft(id, draft)) } catch { isDraftDirty = true; throw error }
            }
            problem = nil
        } catch {
            problem = "Not saved yet. \(error.localizedDescription)"
        }
    }

    /// The post's row on the website, made the first time it's needed.
    private func start() async throws -> UUID {
        if let entryID { return entryID }
        if let starting { return try await starting.value }
        let task = Task { [backend, audience, day] in
            guard let id = try await backend.send(.startText(audience, date: day)) else {
                throw JournalProblem.refused("The post couldn't be started. Try again.")
            }
            return id
        }
        starting = task
        defer { starting = nil }
        let id = try await task.value
        entryID = id
        startedAt = startedAt ?? .now
        return id
    }

    /// Save whatever hasn't been: before leaving the page, or quitting.
    /// A post with nothing left in it goes.
    func leave() async {
        await saving?.value
        if isEmpty, let id = entryID, !isFinishing {
            _ = try? await backend.send(.delete(id))
            entryID = nil
        } else if isTitleDirty || isDraftDirty {
            await save()
        }
    }

    // MARK: The interviewer

    func setInterviewing(_ on: Bool) {
        isInterviewing = on
        attempt { try await self.backend.send(.questionMode(try await self.start(), on)) }
    }

    /// The five minutes are up.
    func timeIsUp() {
        guard !hasSteppedBack, progress() >= 1, let id = entryID else { return }
        hasSteppedBack = true
        isInterviewing = false
        attempt { try await self.backend.send(.timerDone(id)) }
    }

    /// Send the passage and hear the next question.
    func send() async {
        guard canSend else { return }
        let text = words
        incoming = ""
        problem = nil
        do {
            let id = try await start()
            await saving?.value
            var question = ""
            passages.append(Passage(id: UUID(), isQuestion: false, text: text))
            set(title: title, draft: "")
            do {
                for try await words in backend.reply(to: id, text: text) {
                    question = words
                    incoming = words
                }
            } catch {
                // It may have been kept before the interviewer failed: ask.
                if let entry = try? await backend.entry(id) {
                    passages = entry.messages.map {
                        Passage(id: $0.id, isQuestion: $0.role == .assistant, text: $0.content)
                    }
                    if !entry.messages.contains(where: { $0.content == text }) { set(title: title, draft: text) }
                } else {
                    passages.removeLast()
                    set(title: title, draft: text)
                }
                throw error
            }
            incoming = nil
            if !question.isEmpty { passages.append(Passage(id: UUID(), isQuestion: true, text: question)) }
            try await backend.send(.draft(id, draft))
        } catch {
            problem = error.localizedDescription
        }
        incoming = nil
    }

    /// Swap the question for a different one.
    func askAgain() async {
        guard canAskAgain, let id = entryID, let asked = passages.popLast() else { return }
        incoming = ""
        var question = ""
        do {
            for try await words in backend.askAgain(id) {
                question = words
                incoming = words
            }
        } catch {
            problem = error.localizedDescription
        }
        incoming = nil
        passages.append(question.isEmpty ? asked : Passage(id: UUID(), isQuestion: true, text: question))
    }

    /// Take the question away.
    func dropQuestion() async {
        guard isAsked, let id = entryID, let asked = passages.popLast() else { return }
        do {
            try await backend.send(.dropQuestion(id))
        } catch {
            passages.append(asked)
            problem = error.localizedDescription
        }
    }

    // MARK: Who and when

    func share(with audience: Audience) {
        self.audience = audience
        guard entryID != nil || starting != nil else { return }
        attempt { try await self.backend.send(.visibility(try await self.start(), audience)) }
    }

    /// Date the post to when its photo was taken, or leave it at today.
    func answerDay(_ take: Bool) {
        let day = offeredDay
        offeredDay = nil
        guard take, let day else { return }
        self.day = day
        guard entryID != nil || starting != nil else { return }
        attempt { try await self.backend.send(.date(try await self.start(), day)) }
    }

    // MARK: Photos

    /// `takenOn` is YYYY-MM-DD, when the file says.
    func add(_ media: Media, takenOn: String? = nil) async {
        if photos.isEmpty, passages.isEmpty, let takenOn, takenOn != JournalText.isoDay(.now) { offeredDay = takenOn }
        let photo = Photo(id: UUID(), preview: media.display)
        photos.append(photo)
        do {
            let id = try await start()
            try await backend.addPhoto(to: id, media)
            // Its place on the website, among the ones already there.
            let known = Set(photos.compactMap(\.remote?.id))
            let remote = try await backend.entry(id).post.photos.last { !known.contains($0.id) }
            if let at = photos.firstIndex(where: { $0.id == photo.id }) {
                if let remote { photos[at].remote = remote } else { photos.remove(at: at) }
            }
        } catch {
            photos.removeAll { $0.id == photo.id }
            problem = error.localizedDescription
        }
    }

    func remove(_ photo: Photo) async {
        guard let remote = photo.remote, let at = photos.firstIndex(where: { $0.id == photo.id }) else { return }
        photos.remove(at: at)
        do {
            try await backend.send(.deletePhoto(remote.id))
        } catch {
            photos.insert(photo, at: min(at, photos.count))
            problem = error.localizedDescription
        }
    }

    // MARK: Done

    /// Post it. Answers with its id, or nil (and says why) when it didn't go.
    func finish() async -> UUID? {
        guard canFinish else { return nil }
        isFinishing = true
        defer { isFinishing = false }
        await saving?.value
        problem = nil
        do {
            let id = try await start()
            try await backend.send(.title(id, title))
            isTitleDirty = false
            let text = words
            if !text.isEmpty {
                try await backend.send(.append(id, text))
                // From here a second try mustn't say it twice.
                passages.append(Passage(id: UUID(), isQuestion: false, text: text))
                set(title: title, draft: "")
            }
            isDraftDirty = false
            try await backend.send(.draft(id, ""))
            try await backend.send(.finish(id))
            return id
        } catch {
            problem = "Not posted yet. \(error.localizedDescription)"
            return nil
        }
    }

    private func attempt(_ change: @escaping () async throws -> Void) {
        Task {
            do { try await change() } catch { problem = error.localizedDescription }
        }
    }
}
