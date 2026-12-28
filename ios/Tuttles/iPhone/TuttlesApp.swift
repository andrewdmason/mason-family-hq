import MasonKit
import SwiftUI

// Tuttles on the iPhone: a homework tutor for the kids. It opens on what they have to do
// today for the ISEE (Shared/TodayView.swift), with a new chat a tap away in the menu; classes, study and earlier chats are in the menu that
// slides in from the left (SideMenu.swift). The tutor guides rather
// than answers (src/lib/tuttles/prompt.ts), and parents read every chat on the
// website at /tuttles.

@main
struct TuttlesApp: App {
    // (Before it's done opening, or a tap on a reminder that opened it goes unheard.)
    init() { VocabNudges.shared.listen() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(TuttlesLook.accent)
                // Sebastian's copy comes from family.mason.io/install/tuttles
                // (he's under 13, so no TestFlight); this offers each new build.
                .appUpdateBanner(slug: "tuttles", appName: "Tuttles", tint: TuttlesLook.accent)
        }
    }
}

struct RootView: View {
    @State private var session = Session.shared
    @State private var store = ChatStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if store.isDemo || (session.checked && session.isSignedIn) {
                ChatsView()
                    .environment(store)
            } else if !session.checked {
                ProgressView()
            } else {
                SignInView(appName: "Tuttles", symbol: "pencil.and.scribble")
            }
        }
        .animation(.default, value: session.isSignedIn)
        // The menu behind what the app opens on loads now: it's
        // ready by the time anyone slides it open.
        .task(id: session.userID) {
            guard store.isDemo || session.userID != nil else { return }
            store.loadSaved()
            async let threads: Void = store.refreshThreads()
            async let classes: Void = store.refreshClasses()
            async let study: Void = store.refreshStudy()
            _ = await (threads, classes, study)
        }
        // Vocab answered with no connection goes up the next time the app's
        // opened somewhere with one, whatever screen it's on.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, session.userID != nil {
                Task { await store.vocabSendWaiting() }
                Task { await store.practiceSendWaiting() }
            }
            if phase == .background { store.practiceSendLeaving() }
            // Vocab left part way: a reminder in an hour. Come back to: the ones it's had are cleared.
            if phase != .inactive { store.remindOfVocab() }
        }
    }
}

/// The screen underneath it all: one thing open (a chat, usually), with the
/// menu (SideMenu.swift) a swipe or a tap to the left. Picking from the menu
/// swaps what's open; anything opened from there pushes on top as before.
struct ChatsView: View {
    @Environment(ChatStore.self) private var store
    @State private var root: Route = ChatsView.launch.root
    @State private var path: [Route] = ChatsView.launch.path
    @State private var menu = SideMenuState(isOpen: ChatsView.launch.menuOpen)
    @State private var showingMemory = false
    /// Tuttle Town picked from the menu: slid up over what's open, with an X,
    /// as from Vocab or Math, so a drag steers whoever's walking rather than
    /// pulling the menu out.
    @State private var town: Route?
    @GestureState private var dragX: CGFloat = 0

    /// The family's day when the app was last in front: a kid's next one starts back at Today.
    @State private var lastDay = MathStore.day()
    @Environment(\.scenePhase) private var scenePhase

    /// Today, or with `--demo --open <n>`, the nth canned chat; `--chat` is a new one, and `--list` opens the menu.
    private static var launch: (root: Route, path: [Route], menuOpen: Bool) {
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--open"), args.count > at + 1, let n = Int(args[at + 1]),
           DemoChats.threads.indices.contains(n) {
            return (.chat(DemoChats.threads[n].id, isNew: false), [], false)
        }
        if let at = args.firstIndex(of: "--class"), args.count > at + 1, let id = Int(args[at + 1]) {
            return (.classes, [.classPage(id)], false)
        }
        // `--mine`: a parent's own, rather than the kids'.
        let mine = args.contains("--mine")
        if args.contains("--vocab") { return (mine ? .myVocab : .vocab, [], false) }
        if args.contains("--reading") { return (mine ? .myReading : .reading, [], false) }
        if args.contains("--formulas") { return (mine ? .myFormulas : .formulas, [], false) }
        if args.contains("--times") { return (mine ? .myTimes : .times, [], false) }
        if args.contains("--sections") { return (mine ? .mySections : .sections, [], false) }
        if args.contains("--section-review") { return (.sectionReview, [], false) }
        if args.contains("--math") { return (mine ? .myMath : .math, [], false) }
        if args.contains("--house") { return (mine ? .myHouse : .house, [], false) }
        if args.contains("--dashboard") { return (.dashboard, [], false) }
        if args.contains("--chat") { return (.chat(UUID(), isNew: true), [], false) }
        return (.today, [], args.contains("--list"))
    }

    var body: some View {
        GeometryReader { screen in
        GeometryReader { geo in
            let width = min(geo.size.width - 64, 340)
            let x = min(max((menu.isOpen ? width : 0) + dragX, 0), width)
            let progress = x / width
            ZStack(alignment: .topLeading) {
                SideMenu(current: root, showingMemory: $showingMemory) { open($0) }
                    .padding(.top, screen.safeAreaInsets.top)
                    .padding(.bottom, screen.safeAreaInsets.bottom)
                    // An iPhone Duo puts the status bar and camera down the side.
                    .padding(.leading, screen.safeAreaInsets.leading)
                    .frame(width: width)
                    .offset(x: (x - width) / 4)
                    .accessibilityHidden(!menu.isOpen)

                stack
                    .background(Color(.systemBackground))
                    .clipShape(.rect(cornerRadius: 44 * progress))
                    .shadow(color: .black.opacity(0.14 * progress), radius: 24)
                    .overlay {
                        // While the menu's open, a tap on what's showing goes back to it.
                        if progress > 0 {
                            Color.black.opacity(0.04 * progress)
                                .clipShape(.rect(cornerRadius: 44 * progress))
                                .contentShape(.rect)
                                .onTapGesture { setMenu(false) }
                                .accessibilityLabel("Close menu")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .offset(x: x)
            }
            .simultaneousGesture(drag(width: width), including: canDrag ? .all : .subviews)
        }
        // The chat runs the full height of the screen, as a card when the menu's
        // out; the menu keeps clear of the status bar, camera and home indicator,
        // wherever they are.
        .ignoresSafeArea(.container)
        }
        .background(Color(.secondarySystemBackground).ignoresSafeArea())
        .cover(isPresented: Binding(get: { town != nil }, set: { if !$0 { town = nil } }),
               // Back to whoever's place is underneath (a parent's own Math, or the dashboard).
               onDismiss: { store.play(own: root.isMine) }) {
            HouseHomeView(close: { town = nil })
        }
        .celebratesRaises(menu)
        .environment(menu)
        .sheet(isPresented: $showingMemory) {
            MemorySheet(memory: store.classes?.memory, name: store.classes?.student.name ?? "")
        }
        .onChange(of: store.viewer) { old, _ in
            // On a fresh simulator the demo selects its first kid after
            // launch. Preserve an explicit runner preview through that change.
            if store.isDemo, old == .unchosen, CommandLine.arguments.contains("--math") { return }
            // A view starts at its home: the Parent Dashboard for a parent, or Today for a kid.
            // The menu stays out, so the next pick is a tap away.
            open(store.asParent ? .dashboard : .today, closingMenu: false)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, lastDay != MathStore.day() else { return }
            lastDay = MathStore.day()
            // Not out from under a call or a passage left open overnight.
            if !store.asParent, !menu.locked, !menu.running, town == nil { open(.today) }
        }
        .onAppear {
            if store.asParent, ![Route.dashboard, .week, .sectionReview, .mySections, .myVocab, .myReading, .myFormulas, .myTimes, .myMath, .myHouse].contains(root) {
                // For a parent the kids' Vocab and Math are on the dashboard, and their houses a page off it (`--house`).
                path = root == .house ? [.house] : []
                root = .dashboard
            }
            store.play(own: root.isMine)
        }
        .onChange(of: VocabNudges.shared.tapped, initial: true) { _, tapped in
            guard tapped else { return }
            guard !store.asParent else { return VocabNudges.shared.tapped = false }
            town = nil
            showingMemory = false
            lastDay = MathStore.day()
            open(.vocab)
            // (A page pushed on top of Vocab goes too.)
            path = []
        }
        .onChange(of: menu.isOpen) {
            guard menu.isOpen else { return }
            // Opening the menu: put the keyboard away, and catch up on the chat
            // just had (its new title) and anything new from Canvas.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            Task {
                async let threads: Void = store.refreshThreads()
                async let classes: Void = store.refreshClasses()
                async let study: Void = store.refreshStudy()
                _ = await (threads, classes, study)
            }
        }
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            screen(root, isRoot: true)
                .id(root)
                .navigationDestination(for: Route.self) { screen($0, isRoot: false) }
        }
        .environment(\.navigate, TuttlesNavigate { path.append($0) })
        // Nothing underneath is touchable while the menu's out.
        .allowsHitTesting(!menu.isOpen)
    }

    @ViewBuilder private func screen(_ route: Route, isRoot: Bool) -> some View {
        switch route {
        case .chat(let id, let isNew, let start, let courseID, let briefing, let quiz):
            ChatView(store: store, threadID: id, isNew: isNew,
                     title: briefing?.title ?? quiz.map { "Quiz: \($0.setTitle)" } ?? store.threads.first { $0.id == id }?.title,
                     courseID: courseID, briefing: briefing, quizStart: quiz, start: start, menuButton: isRoot)
        case .studySet(let id):
            StudySetView(setID: id, path: $path).menuButton(isRoot)
        case .topic(let topic, let week):
            TopicView(topic: topic, week: week, path: $path).menuButton(isRoot)
        case .classPage(let id):
            ClassPageView(courseID: id, path: $path).menuButton(isRoot)
        case .today:
            TodayView().menuButton(isRoot)
        case .classes:
            ClassesListView(path: $path).menuButton(isRoot)
        case .study:
            StudyListView(path: $path).menuButton(isRoot)
        case .week:
            ParentHomeView(path: $path).menuButton(isRoot)
        case .vocab, .myVocab:
            VocabHomeView(path: $path).menuButton(isRoot)
        case .vocabList(let kid, let name):
            VocabListView(kid: kid, name: name).menuButton(isRoot)
        case .vocabProgress:
            VocabProgressView().menuButton(isRoot)
        case .reading, .myReading:
            ReadingHomeView().menuButton(isRoot)
        case .formulaProgress(let progress):
            FormulaProgressView(progress: progress)
        case .formulas, .myFormulas:
            FormulasHomeView().menuButton(isRoot)
        case .times, .myTimes:
            TimesHomeView().menuButton(isRoot)
        case .sections, .mySections:
            SectionsHomeView().menuButton(isRoot)
        case .sectionReview:
            ParentSectionsView().menuButton(isRoot)
        case .sectionResult(let kid, let section):
            ParentSectionView(kid: kid, id: section).menuButton(isRoot)
        case .reviewQueue(let kid):
            ReviewQueueView(kid: kid).menuButton(isRoot)
        case .math, .myMath:
            MathHomeView().menuButton(isRoot)
        case .house, .myHouse:
            HouseHomeView().menuButton(isRoot)
        case .dashboard:
            ParentDashboardView().menuButton(isRoot)
        }
    }

    /// Swap what's open for something picked in the menu, and close it.
    private func open(_ route: Route, closingMenu: Bool = true) {
        if route == .house || route == .myHouse {
            // Whose town it is, before it opens; what's underneath stays as it was.
            store.play(own: route.isMine)
            town = route
            if closingMenu { setMenu(false) }
            return
        }
        if route != root || !path.isEmpty {
            var noAnimation = Transaction()
            noAnimation.disablesAnimations = true
            withTransaction(noAnimation) {
                // Before the place opens, so it loads as whose it is.
                store.play(own: route.isMine)
                root = route
                path = []
            }
        }
        if closingMenu { setMenu(false) }
    }

    private func setMenu(_ open: Bool) {
        withAnimation(.snappy(duration: 0.3)) { menu.isOpen = open }
    }

    /// The menu drags out from what's open (when nothing is pushed on top,
    /// where a swipe means back) and drags back in from anywhere.
    private var canDrag: Bool { menu.isOpen || (path.isEmpty && !menu.locked) }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($dragX) { value, state, _ in
                let t = value.translation
                guard abs(t.width) > abs(t.height) * 1.5 else { return }
                state = menu.isOpen ? min(0, t.width) : max(0, t.width)
            }
            .onEnded { value in
                let t = value.translation
                guard abs(t.width) > abs(t.height) * 1.5 else { return }
                let flung = value.predictedEndTranslation.width
                if menu.isOpen {
                    if t.width < -width / 3 || flung < -width / 2 { setMenu(false) } else { setMenu(true) }
                } else {
                    if t.width > width / 3 || flung > width / 2 { setMenu(true) } else { setMenu(false) }
                }
            }
    }
}

/// Who's signed in, as their initials, and the way out.
struct AccountMenu: View {
    @Binding var showMemory: Bool
    @Environment(ChatStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Menu {
            if store.isParent {
                // The phone as one of the kids, in the kid's own chats, or as
                // the parent: the Parent Dashboard and their own practice.
                Picker("View", selection: $store.viewer) {
                    ForEach(store.kids) { kid in
                        Label(kid.name, systemImage: "person.fill").tag(ChatStore.Viewer.kid(kid.id))
                    }
                    Label(store.myName, systemImage: "person.crop.circle").tag(ChatStore.Viewer.parent)
                }
            }
            // Tuttles keeps a memory of the kids only: as a parent there's none to show.
            if !store.asParent {
                Button("What Tuttles knows about you", systemImage: "brain.head.profile") { showMemory = true }
            }
            Section(Session.shared.email ?? "Signed in") {
                Button("Sign out", role: .destructive) { Task { await Session.shared.signOut() } }
            }
        } label: {
            Text(store.initials)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(.label))
                .frame(width: 48, height: 48)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .accessibilityLabel("Account")
    }
}
