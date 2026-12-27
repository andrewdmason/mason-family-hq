import AppKit
import MasonKit
import SwiftUI

// The family journal on the Mac. One window: the kinds of post you can start
// across the top, and what's been written below, like Tumblr's dashboard. Each
// post opens as a page of its own.
//
// Everything goes through the website's journal API, so posts, questions and
// summaries are the ones at family.mason.io.
//
// Launch arguments: `--demo` (a made-up journal, no sign-in) and
// `--website=<url>` (another server).

@main
struct JournalMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private var model: AppModel { delegate.model }

    var body: some Scene {
        Window("Journal", id: "main") {
            RootView()
                .environment(model)
                .tint(Style.accent)
                .frame(minWidth: 680, minHeight: 520)
        }
        .defaultSize(width: 900, height: 860)
        .commands { JournalCommands(model: model) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    /// One window: closing it is leaving.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if DEBUG
        DebugRender.start()
        #endif
    }

    /// What's being written is saved before the app goes. Quitting waits for
    /// the website a few seconds and no longer.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let writing = model.writing else { return .terminateNow }
        var hasAnswered = false
        func answer() {
            guard !hasAnswered else { return }
            hasAnswered = true
            sender.reply(toApplicationShouldTerminate: true)
        }
        Task {
            await writing.leave()
            answer()
        }
        Task {
            try? await Task.sleep(for: .seconds(5))
            answer()
        }
        return .terminateLater
    }
}

struct JournalCommands: Commands {
    let model: AppModel
    private var session: Session { .shared }
    private var canPost: Bool { (Launch.isDemo || session.isSignedIn) && model.path.isEmpty && model.slip == nil }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            ForEach(Array(Template.allCases.enumerated()), id: \.element) { at, template in
                Button("New \(template.label)") { model.start(template) }
                    .keyboardShortcut(
                        at == 0 ? "n" : KeyEquivalent(Character("\(at + 1)")), modifiers: at == 0 ? .command : [.command, .option])
                    .disabled(!canPost)
            }
            if !model.store.recurring.isEmpty {
                Divider()
                ForEach(model.store.recurring) { kind in
                    Button("New \(kind.label.capitalized)") { model.slip = .question(kind) }.disabled(!canPost)
                }
            }
        }
        CommandGroup(before: .toolbar) {
            ForEach(Array(Feed.allCases.enumerated()), id: \.element) { at, feed in
                Button(feed.title) {
                    model.path = []
                    model.feed = feed
                }
                .keyboardShortcut(KeyEquivalent(Character("\(at + 1)")))
                .disabled(model.slip != nil)
            }
            Button("Refresh") { Task { await model.store.refresh() } }
                .keyboardShortcut("r")
            Divider()
        }
        CommandGroup(after: .appInfo) {
            if session.isSignedIn {
                Button("Sign Out") {
                    Task {
                        await model.writing?.leave()
                        await session.signOut()
                        await PhotoStore.shared.forget()
                    }
                }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var session = Session.shared

    var body: some View {
        Group {
            if Launch.isDemo || (session.checked && session.isSignedIn) {
                JournalWindow()
            } else if !session.checked {
                Color.clear
            } else {
                SignInView(appName: "Journal", symbol: "book.closed.fill").frame(maxWidth: 420)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Style.paper.ignoresSafeArea() }
        .onChange(of: session.userID, initial: true) { _, user in model.open(for: user) }
    }
}

struct JournalWindow: View {
    @Environment(AppModel.self) private var model
    @State private var isTargeted = false

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            HomePage()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .post(let id): PostPage(id: id)
                    case .write(let writing): WritingPage(writing: writing)
                    case .edit(let id): EditPage(id: id)
                    }
                }
        }
        .toolbar(removing: .title)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Template.photo.color, style: StrokeStyle(lineWidth: 3, dash: [10, 7]))
                    .background(Template.photo.color.opacity(0.06))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { files, _ in
            if case .write(let writing) = model.path.last {
                let files = files.filter(MediaFile.canTake)
                Task { await model.add(files, to: writing) }
                return !files.isEmpty
            }
            guard model.path.isEmpty else { return false }
            model.startPhotoPost(files)
            return true
        } isTargeted: { over in
            if case .write = model.path.last { isTargeted = over } else { isTargeted = over && model.path.isEmpty }
        }
        .background {
            WindowPaste(canPaste: { model.isOnFeed && Pasted.isOn(.general) }, paste: { model.start(Pasted(.general)) })
        }
        .fileImporter(
            isPresented: $model.isPickingPhotos, allowedContentTypes: MediaFile.types, allowsMultipleSelection: true
        ) { result in
            if let files = try? result.get(), !files.isEmpty { model.startPhotoPost(files) }
        }
        .sheet(item: $model.slip) { slip in
            SlipSheet(slip: slip)
        }
        .overlay {
            if let viewing = model.viewing {
                PhotoViewer(photos: viewing.photos, index: viewing.index) { model.viewing = nil }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.viewing == nil)
        .overlay(alignment: .bottom) { ProblemNote() }
        .confirmationDialog(
            "Delete this post?", isPresented: .init(get: { model.deleting != nil }, set: { if !$0 { model.deleting = nil } }),
            presenting: model.deleting
        ) { post in
            Button("Delete", role: .destructive) {
                Task { if await model.store.delete(post.id) { model.path = [] } }
            }
        } message: { _ in
            Text("Its words and photos go with it. This can’t be undone.")
        }
        .task(id: ObjectIdentifier(model.store)) { await model.store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.store.refresh() }
        }
    }
}

/// Something that didn't go through, at the foot of the window until it's read.
struct ProblemNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let problem = model.store.problem {
            HStack(spacing: 10) {
                Text(problem).font(.system(size: 13, weight: .medium)).lineLimit(3)
                Button { model.store.problem = nil } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(20)
            .task(id: problem) {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { model.store.problem = nil }
            }
        }
    }
}
