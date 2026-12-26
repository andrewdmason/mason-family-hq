import SwiftUI

/// A finished post, to read.
struct PostPage: View {
    let id: UUID
    @Environment(AppModel.self) private var model
    @State private var entry: Entry?
    @State private var isAdding = false
    @State private var isUploading = false

    init(id: UUID, entry: Entry? = nil) {
        self.id = id
        _entry = State(initialValue: entry)
    }

    /// The feed's copy is there at once and stays the freshest.
    private var post: Post? { model.store.post(id) ?? entry?.post }

    var body: some View {
        Page {
            if let post {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        PostHeader(post: post)
                        if let category = post.category { CategoryLabel(category) }
                        if post.kind == .standard || post.kind == .recap, let title = post.title, !title.isEmpty {
                            Text(title).font(Style.serif(38, .semibold)).foregroundStyle(Style.ink).textSelection(.enabled)
                        }
                    }
                    if !post.photos.isEmpty {
                        Mosaic(photos: post.photos, height: 430) { model.viewing = (post.photos, $0) }
                            .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    }
                    if post.isMakingPhoto { Drawing().clipShape(.rect(cornerRadius: 14, style: .continuous)) }
                    content(post)
                }
                .frame(maxWidth: Style.pageWidth, alignment: .leading)
                .padding(.horizontal, 48)
                .padding(.top, 24)
                .padding(.bottom, 90)
            }
        }
        .background { Style.paper.ignoresSafeArea() }
        .toolbar {
            if isUploading { ToolbarItem { ProgressView().controlSize(.small) } }
            if let post, post.isMine || entry?.canManagePhotos == true {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Post", systemImage: "ellipsis") {
                        PostMenu(post: post, entry: entry) { isAdding = true }
                    }
                    .menuIndicator(.hidden)
                }
            }
        }
        .fileImporter(isPresented: $isAdding, allowedContentTypes: MediaFile.types, allowsMultipleSelection: true) { result in
            if let files = try? result.get() { Task { await add(files) } }
        }
        // Again when the post changes: an edit, a photo, a new audience.
        .task(id: post) { await load() }
        .task { await model.store.viewed(id) }
    }

    private func load() async {
        do {
            entry = try await model.store.backend.entry(id)
        } catch is CancellationError {
        } catch {
            if entry == nil { model.store.problem = error.localizedDescription }
        }
    }

    private func add(_ files: [URL]) async {
        isUploading = true
        for file in files {
            do {
                try await model.store.backend.addPhoto(to: id, MediaFile.read(file).media)
            } catch {
                model.store.problem = error.localizedDescription
            }
        }
        await model.store.refresh()
        isUploading = false
    }

    // MARK: The words

    @ViewBuilder
    private func content(_ post: Post) -> some View {
        switch post.kind {
        case .standard:
            if let entry {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(entry.blocks) { block in
                        CommentedBlock(entry: entry, block: block.index, reload: load) {
                            if block.isQuestion { QuestionWords(block.content) } else { PostText(block.content) }
                        }
                    }
                }
            }
        case .quote: single { QuoteWords(post: post, size: 36) }
        case .link:
            single {
                VStack(alignment: .leading, spacing: 18) {
                    if let note = post.link?.note, !note.isEmpty { PostText(note, size: 20) }
                    LinkCard(post: post, opens: true)
                }
            }
        case .recap: single { if let recap = entry?.recap { PostText(recap) } }
        }
    }

    /// The other kinds are one block, with any comments under it.
    @ViewBuilder
    private func single(@ViewBuilder _ words: () -> some View) -> some View {
        if let entry {
            CommentedBlock(entry: entry, block: 0, reload: load, content: words)
        } else {
            words()
        }
    }
}

/// Something the interviewer asked.
struct QuestionWords: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Style.serif(18).italic())
            .lineSpacing(5)
            .foregroundStyle(Style.ink.opacity(0.65))
            .textSelection(.enabled)
            .padding(.leading, 18)
            .overlay(alignment: .leading) {
                Capsule().fill(Template.question.color.opacity(0.6)).frame(width: 3)
            }
            .padding(.top, 6)
    }
}

/// A stretch of a post with the family's comments under it.
struct CommentedBlock<Content: View>: View {
    let entry: Entry
    let block: Int
    let reload: () async -> Void
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var model
    @State private var isOver = false
    @State private var isWriting = false
    @State private var editing: Entry.Comment?

    private var comments: [Entry.Comment] { entry.comments.filter { $0.block == block } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .topTrailing) {
                    if entry.canComment {
                        Button { isWriting = true } label: {
                            Image(systemName: "plus.bubble")
                                .font(.system(size: 16))
                                .foregroundStyle(Style.accent)
                                .frame(width: 32, height: 28)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help("Comment here")
                        .accessibilityLabel("Comment here")
                        .opacity(isOver && !isWriting ? 1 : 0)
                        .offset(x: 38)
                    }
                }
            ForEach(comments) { comment in
                if editing?.id == comment.id {
                    CommentField(text: comment.content, save: { await save(.editComment(comment.id, $0)) }) { editing = nil }
                } else {
                    bubble(comment)
                }
            }
            if isWriting {
                CommentField(save: { await save(.comment(entry.post.id, block: block, $0)) }) { isWriting = false }
            }
        }
        // Reaches the button beside it, so the pointer can get there.
        .padding(.trailing, entry.canComment ? 40 : 0)
        .contentShape(.rect)
        .onHover { isOver = $0 }
        .padding(.trailing, entry.canComment ? -40 : 0)
        .animation(.easeOut(duration: 0.12), value: isOver)
    }

    private func save(_ change: Change) async -> Bool {
        guard await model.store.make(change) else { return false }
        await reload()
        return true
    }

    private func bubble(_ comment: Entry.Comment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Initial(name: comment.author, size: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(comment.author).font(.system(size: 12, weight: .semibold)).foregroundStyle(Style.ink)
                Text(comment.content).font(Style.serif(15)).lineSpacing(3).foregroundStyle(Style.ink.opacity(0.85)).textSelection(.enabled)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Style.accent.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
        .contextMenu {
            if comment.isMine { Button("Edit") { editing = comment } }
            if comment.isMine || entry.canModerate {
                Button("Delete", role: .destructive) { Task { await save(.deleteComment(comment.id)) } }
            }
        }
    }
}

private struct CommentField: View {
    @State var text = ""
    let save: (String) async -> Bool
    let close: () -> Void
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            PaperField(prompt: "Add a comment", text: $text, font: Style.serif(15))
                .focused($isFocused)
                .onSubmit(send)
                .onExitCommand(perform: close)
                .padding(.vertical, 6)
            Button("Post", action: send)
                .buttonStyle(PillStyle())
                .disabled(words.isEmpty || isSaving)
        }
        .padding(.leading, 14)
        .padding(6)
        .background(Style.card, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Style.rule) }
        .onAppear { isFocused = true }
    }

    private func send() {
        guard !words.isEmpty, !isSaving else { return }
        isSaving = true
        Task {
            if await save(words) { close() }
            isSaving = false
        }
    }
}
