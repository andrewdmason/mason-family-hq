import AppKit
import MasonKit
import Observation
import SwiftUI

/// A page opened on top of the feed.
enum Route: Hashable {
    case post(UUID)
    case write(Writing)
    case edit(UUID)
}

extension Writing: Hashable {
    nonisolated static func == (a: Writing, b: Writing) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// The posts that are done in one go, filled in over the feed. With a post,
/// it's that one being changed.
enum Slip: Identifiable {
    case quote(Post?, pasted: String = "", attribution: String = "")
    case link(Post?, pasted: String = "")
    /// Which kind of recap to write, then writing it.
    case newRecap
    /// A chatbot's recap being changed.
    case recap(Entry)
    /// A set of questions to pick from; of one kind, for a recurring post.
    case question(QuestionKind?)

    var id: String {
        switch self {
        case .quote: "quote"
        case .link: "link"
        case .newRecap: "new-recap"
        case .recap: "recap"
        case .question: "question"
        }
    }

    var template: Template {
        switch self {
        case .quote: .quote
        case .link: .link
        case .newRecap, .recap: .recap
        case .question: .question
        }
    }
}

/// What the window is showing.
@MainActor
@Observable
final class AppModel {
    private(set) var store: JournalStore
    var feed: Feed = .journal
    var path: [Route] = []
    var slip: Slip?
    /// The file picker for a photo post.
    var isPickingPhotos = false
    /// The post about to be deleted, once that's been confirmed.
    var deleting: Post?
    var viewing: (photos: [Post.Photo], index: Int)?
    /// The questions last on offer, so closing the picker and coming back
    /// finds the same ones.
    @ObservationIgnored var offer: QuestionOffer?

    init() {
        store = JournalStore(backend: DemoJournal(entries: Launch.isDemo ? nil : []))
    }

    /// Show the journal of whoever's signed in.
    func open(for userID: UUID?) {
        guard !Launch.isDemo else { return }
        path = []
        slip = nil
        offer = nil
        guard let userID else {
            store = JournalStore(backend: DemoJournal(entries: []))
            return
        }
        store = JournalStore(backend: JournalAPI(), saved: SavedJournal(userID: userID))
    }

    // MARK: Starting a post

    func start(_ template: Template) {
        switch template {
        case .text: path.append(.write(Writing(backend: store.backend, audience: feed.audience)))
        case .photo: isPickingPhotos = true
        case .question: slip = .question(nil)
        case .quote: slip = .quote(nil)
        case .link: slip = .link(nil)
        case .recap: slip = .newRecap
        }
    }

    /// Nothing's in front of the feed.
    var isOnFeed: Bool { path.isEmpty && slip == nil && viewing == nil && deleting == nil && !isPickingPhotos }

    /// Start the kind of post that was pasted, filled in.
    func start(_ pasted: Pasted?) {
        switch pasted {
        case .media(let files): startPhotoPost(files)
        case .link(let url): slip = .link(nil, pasted: url)
        case .quote(let words, let attribution): slip = .quote(nil, pasted: words, attribution: attribution)
        case .text(let words):
            let writing = Writing(backend: store.backend, audience: feed.audience)
            writing.draft = words
            path.append(.write(writing))
        case nil: store.problem = "The journal can’t keep what’s on the clipboard."
        }
    }

    func startPhotoPost(_ files: [URL]) {
        let files = files.filter(MediaFile.canTake)
        guard !files.isEmpty else {
            store.problem = "The journal keeps photos and videos."
            return
        }
        let writing = Writing(backend: store.backend, audience: feed.audience)
        path.append(.write(writing))
        Task { await add(files, to: writing) }
    }

    func add(_ files: [URL], to writing: Writing) async {
        // One at a time, so they stay in order.
        for file in files {
            do {
                let (media, takenOn) = try await MediaFile.read(file)
                await writing.add(media, takenOn: takenOn)
            } catch {
                writing.problem = error.localizedDescription
            }
        }
    }

    /// Start answering a question that's been picked.
    func answer(_ question: Question, on id: UUID) async throws {
        try await store.backend.send(.pick(id, question: question.text))
        let entry = try await store.backend.entry(id)
        offer = nil
        slip = nil
        path.append(.write(Writing(backend: store.backend, resuming: entry)))
    }

    // MARK: Opening one

    func open(_ post: Post) {
        guard post.isOpen, post.isMine else {
            path.append(.post(post.id))
            return
        }
        Task {
            do {
                let entry = try await store.backend.entry(post.id)
                path.append(.write(Writing(backend: store.backend, resuming: entry)))
            } catch {
                store.problem = error.localizedDescription
            }
        }
    }

    func edit(_ post: Post, _ entry: Entry?) {
        switch post.kind {
        case .standard: path.append(.edit(post.id))
        case .quote: slip = .quote(post)
        case .link: slip = .link(post)
        case .recap: slip = entry.map(Slip.recap)
        }
    }

    /// The post being written, if one is.
    var writing: Writing? {
        for case .write(let writing) in path.reversed() { return writing }
        return nil
    }

    /// A finished post: back to its feed, where it's now on top.
    func finished(_ writing: Writing, _ id: UUID) {
        path.removeAll()
        feed = writing.audience == .family ? .family : .journal
        store.summarize(id)
    }
}

/// A set of questions and what was asked for to get it.
struct QuestionOffer {
    var entryID: UUID
    var kind: String?
    var audience: Audience?
    var questions: [Question]
}
