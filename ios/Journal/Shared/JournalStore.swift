import Foundation
import Observation

/// Both feeds and the templates, kept as last seen so the app opens on them.
@MainActor
@Observable
final class JournalStore {
    let backend: any JournalBackend
    private(set) var feeds: [Feed: [Post]] = [:]
    private(set) var kinds: [QuestionKind] = []
    /// Something that didn't go through, for the window to say.
    var problem: String?

    @ObservationIgnored private let saved: SavedJournal?
    @ObservationIgnored private var watching: Task<Void, Never>?

    /// `saved` is where this member's feeds are kept between launches.
    init(backend: any JournalBackend, saved: SavedJournal? = nil) {
        self.backend = backend
        self.saved = saved
        for feed in Feed.allCases { feeds[feed] = saved?.posts(feed) }
        kinds = saved?.kinds() ?? []
    }

    /// One's own recaps, picked from under Recap.
    var recaps: [QuestionKind] { kinds.filter(\.isRecap) }
    /// The other recurring posts, each a template of its own.
    var recurring: [QuestionKind] { kinds.filter { $0.isRecurring && !$0.isRecap } }
    var hasUnread: Bool { (feeds[.family] ?? []).contains(where: \.isUnread) }

    func post(_ id: UUID) -> Post? {
        feeds.values.lazy.flatMap { $0 }.first { $0.id == id }
    }

    #if DEBUG
    /// Straight to showing something, for a picture of it.
    func fill(_ journal: [Post], _ family: [Post], _ kinds: [QuestionKind]) {
        feeds = [.journal: journal, .family: family]
        self.kinds = kinds
    }
    #endif

    // MARK: Loading

    func refresh() async {
        async let journal: Void = load(.journal)
        async let family: Void = load(.family)
        async let kinds: Void = loadKinds()
        _ = await (journal, family, kinds)
        watch()
    }

    private func load(_ feed: Feed) async {
        do {
            let posts = try await backend.posts(feed)
            if feeds[feed] != posts { feeds[feed] = posts }
            saved?.keep(posts, feed)
        } catch is CancellationError {
        } catch {
            // What was last seen stays up; only an empty window needs the news.
            if feeds[feed] == nil { problem = error.localizedDescription }
        }
    }

    private func loadKinds() async {
        guard let answer = try? await backend.kinds() else { return }
        if kinds != answer { kinds = answer }
        saved?.keep(answer)
    }

    /// While the website is writing a summary or drawing a photo, look again
    /// until it lands.
    private func watch() {
        guard watching == nil, isWaiting else { return }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self, self.isWaiting else { break }
                await self.load(.journal)
                await self.load(.family)
            }
            self?.watching = nil
        }
    }

    private var isWaiting: Bool {
        feeds.values.contains { $0.contains { $0.isAwaitingSummary() || $0.isMakingPhoto } }
    }

    // MARK: Changes

    /// Make a change and catch the feeds up. Says so when it doesn't go
    /// through, and answers whether it did.
    @discardableResult
    func make(_ change: Change) async -> Bool {
        do {
            try await backend.send(change)
            await refresh()
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    func delete(_ id: UUID) async -> Bool {
        let before = feeds
        for feed in Feed.allCases { feeds[feed]?.removeAll { $0.id == id } }
        guard await make(.delete(id)) else {
            feeds = before
            return false
        }
        return true
    }

    /// Have a drawing made for a post. It takes a minute or two, so the cards
    /// show it's on its way meanwhile.
    func draw(_ id: UUID) async {
        let drawing = Task { try await backend.send(.drawPhoto(id)) }
        try? await Task.sleep(for: .seconds(2))
        await refresh()
        do {
            _ = try await drawing.value
        } catch {
            problem = error.localizedDescription
        }
        await refresh()
    }

    /// Finish a post that's been closed: its summary is written after the fact.
    func summarize(_ id: UUID) {
        Task {
            await refresh()
            try? await backend.summarize(id)
            await refresh()
        }
    }

    func viewed(_ id: UUID) async {
        guard let posts = feeds[.family], let at = posts.firstIndex(where: { $0.id == id }), posts[at].isUnread else { return }
        feeds[.family]?[at].isUnread = false
        _ = try? await backend.send(.viewed(id))
    }
}

/// The feeds as last seen, in a folder only this user account can read.
struct SavedJournal {
    let folder: URL

    /// One member's; `userID` is theirs.
    init(userID: UUID) {
        folder = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "io.mason.journal")
            .appending(path: "journal-\(userID.wire)")
    }

    init(folder: URL) { self.folder = folder }

    func posts(_ feed: Feed) -> [Post]? { read([Post].self, feed.rawValue) }
    func kinds() -> [QuestionKind]? { read([QuestionKind].self, "kinds") }
    func keep(_ posts: [Post], _ feed: Feed) { write(posts, feed.rawValue) }
    func keep(_ kinds: [QuestionKind]) { write(kinds, "kinds") }

    private func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appending(path: "\(name).json")) else { return nil }
        return try? JSONDecoder.journal.decode(type, from: data)
    }

    private func write(_ value: some Encodable, _ name: String) {
        guard let data = try? JSONEncoder.journal.encode(value) else { return }
        try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: folder.appending(path: "\(name).json"), options: .atomic)
    }
}
