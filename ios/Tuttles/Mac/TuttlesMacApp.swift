import MasonKit
import SwiftUI

// Tuttles on the Mac: the kids' homework tutor at a desk. The same chats,
// study sets, classes, Vocab, Math and house as the iPhone (Shared/), and Reading, in one
// window: a sidebar where the phone has its slide-out menu, and the chat
// beside it. There's no camera or voice here; homework is dragged, pasted or
// picked in.

@main
struct TuttlesMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Tuttles", id: "main") {
            MacRoot()
                .tint(TuttlesLook.accent)
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 1120, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Chat") { NotificationCenter.default.post(name: .newChat, object: nil) }
                    .keyboardShortcut("n")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// One window: closing it is leaving.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if DEBUG
        DebugRender.start()
        DebugRenderProps.start()
        DebugSnapshot.start()
        #endif
    }
}

/// What the app was launched with, for trying it out: `--demo` (canned chats,
/// no sign-in), `--open=<n>` (the nth canned chat), `--class=<id>`, `--study`,
/// `--classes`. Values ride on the flag with an `=`: the Mac takes a bare
/// word after a flag for a file to open, and opens no window.
enum Launch {
    static func value(_ name: String) -> String? {
        let flag = "--\(name)="
        return CommandLine.arguments.first { $0.hasPrefix(flag) }.map { String($0.dropFirst(flag.count)) }
    }
}

extension Notification.Name {
    static let newChat = Notification.Name("tuttles.newChat")
}

struct MacRoot: View {
    @State private var session = Session.shared
    @State private var store = ChatStore()

    var body: some View {
        Group {
            if store.isDemo || (session.checked && session.isSignedIn) {
                MacShell()
                    .environment(store)
            } else if !session.checked {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { TuttlesBackdrop() }
            } else {
                SignInView(appName: "Tuttles", symbol: "pencil.and.scribble")
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { TuttlesBackdrop() }
            }
        }
        .animation(.default, value: session.isSignedIn)
        .task(id: session.userID) {
            guard store.isDemo || session.userID != nil else { return }
            store.loadSaved()
            await store.refreshAll()
        }
    }
}

extension ChatStore {
    /// The chats, classes and study sets, all asked for at once.
    func refreshAll() async {
        async let threads: Void = refreshThreads()
        async let classes: Void = refreshClasses()
        async let study: Void = refreshStudy()
        _ = await (threads, classes, study)
    }
}

/// The window: the sidebar, and one thing open beside it (a chat, usually).
/// Picking in the sidebar swaps what's open; anything opened from there (a
/// class's assignment, a set's quiz) goes on top, with a back button.
struct MacShell: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var root: Route = MacShell.launch.root
    @State private var path: [Route] = MacShell.launch.path
    @State private var showingMemory = false
    /// The sidebar, and whether it's out: a Math run has the whole window (SideMenuState.running).
    @State private var menu = SideMenuState(isOpen: true)
    @State private var columns = NavigationSplitViewVisibility.all

    /// The family's day when the app was last in front: a kid's next one starts back at Today.
    @State private var lastDay = MathStore.day()

    /// Today, or with `--demo --open=<n>`, the nth canned chat; `--chat` is a new one.
    private static var launch: (root: Route, path: [Route]) {
        if let n = Launch.value("open").flatMap(Int.init), DemoChats.threads.indices.contains(n) {
            return (.chat(DemoChats.threads[n].id, isNew: false), [])
        }
        if let id = Launch.value("class").flatMap(Int.init) { return (.classes, [.classPage(id)]) }
        if CommandLine.arguments.contains("--study") { return (.study, []) }
        if CommandLine.arguments.contains("--classes") { return (.classes, []) }
        // `--mine`: a parent's own, rather than the kids'.
        let mine = CommandLine.arguments.contains("--mine")
        if CommandLine.arguments.contains("--vocab") { return (mine ? .myVocab : .vocab, []) }
        if CommandLine.arguments.contains("--reading") { return (mine ? .myReading : .reading, []) }
        if CommandLine.arguments.contains("--formulas") { return (mine ? .myFormulas : .formulas, []) }
        if CommandLine.arguments.contains("--times") { return (mine ? .myTimes : .times, []) }
        if CommandLine.arguments.contains("--sections") { return (mine ? .mySections : .sections, []) }
        if CommandLine.arguments.contains("--section-review") { return (.sectionReview, []) }
        if CommandLine.arguments.contains("--math") { return (mine ? .myMath : .math, []) }
        if CommandLine.arguments.contains("--house") { return (mine ? .myHouse : .house, []) }
        if CommandLine.arguments.contains("--chat") { return (.chat(UUID(), isNew: true), []) }
        return (.today, [])
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            MacSidebar(current: root, showingMemory: $showingMemory) { open($0) }
                .navigationSplitViewColumnWidth(min: 220, ideal: 264, max: 360)
        } detail: {
            NavigationStack(path: $path) {
                screen(root)
                    .id(root)
                    .navigationDestination(for: Route.self) { screen($0) }
            }
            .environment(\.navigate, TuttlesNavigate { path.append($0) })
        }
        .celebratesRaises(menu)
        .environment(menu)
        .onChange(of: menu.running) { _, running in
            withAnimation(.snappy(duration: 0.3)) { columns = running ? .detailOnly : .all }
        }
        .sheet(isPresented: $showingMemory) {
            MemorySheet(memory: store.classes?.memory, name: store.classes?.student.name ?? "")
                .frame(minWidth: 460, minHeight: 420)
        }
        .onChange(of: store.viewer) {
            // A view starts at its home: the Parent Dashboard for a parent, or Today for a kid.
            open(store.asParent ? .dashboard : .today)
        }
        .onAppear {
            if store.asParent, ![Route.dashboard, .week, .sectionReview, .mySections, .myVocab, .myReading, .myFormulas, .myTimes, .myMath, .myHouse].contains(root) {
                // For a parent the kids' Vocab and Math are on the dashboard, and their houses a page off it (`--house`).
                path = root == .house ? [.house] : []
                root = .dashboard
            }
            store.play(own: root.isMine)
        }
        .onReceive(NotificationCenter.default.publisher(for: .newChat)) { _ in
            open(.chat(UUID(), isNew: true))
        }
        // Back at the Mac after a while: catch up on what the phone did meanwhile.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await store.refreshAll() }
                Task { await store.practiceSendWaiting() }
                if lastDay != MathStore.day() {
                    lastDay = MathStore.day()
                    // Not out from under a run or a passage left open overnight.
                    if !store.asParent, !menu.running, !menu.locked { open(.today) }
                }
            }
        }
    }

    @ViewBuilder private func screen(_ route: Route) -> some View {
        switch route {
        case .chat(let id, let isNew, let start, let courseID, let briefing, let quiz):
            MacChatView(store: store, threadID: id, isNew: isNew,
                        title: briefing?.title ?? quiz.map { "Quiz: \($0.setTitle)" } ?? store.threads.first { $0.id == id }?.title,
                        courseID: courseID, briefing: briefing, quizStart: quiz, start: start)
        case .studySet(let id):
            StudySetView(setID: id, path: $path).macPage()
        case .topic(let topic, let week):
            TopicView(topic: topic, week: week, path: $path).macPage()
        case .classPage(let id):
            ClassPageView(courseID: id, path: $path).macPage()
        case .today:
            TodayView()
        case .classes:
            ClassesListView(path: $path).macPage()
        case .study:
            StudyListView(path: $path).macPage()
        case .week:
            ParentHomeView(path: $path).macPage()
        case .vocab, .myVocab:
            VocabHomeView(path: $path)
        case .vocabList(let kid, let name):
            VocabListView(kid: kid, name: name)
        case .vocabProgress:
            VocabProgressView()
        case .reading, .myReading:
            ReadingHomeView()
        case .formulaProgress(let progress):
            FormulaProgressView(progress: progress)
        case .formulas, .myFormulas:
            FormulasHomeView()
        case .times, .myTimes:
            TimesHomeView()
        case .sections, .mySections:
            SectionsHomeView()
        case .sectionReview:
            ParentSectionsView().macPage()
        case .sectionResult(let kid, let section):
            ParentSectionView(kid: kid, id: section)
        case .reviewQueue(let kid):
            ReviewQueueView(kid: kid)
        case .math, .myMath:
            MathHomeView()
        case .house, .myHouse:
            HouseHomeView()
        case .dashboard:
            ParentDashboardView().macPage()
        }
    }

    /// Swap what's open for something picked in the sidebar.
    private func open(_ route: Route) {
        guard route != root || !path.isEmpty else { return }
        // Before the place opens, so it loads as whose it is.
        store.play(own: route.isMine)
        root = route
        path = []
    }
}
