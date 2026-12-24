import MasonKit
import SwiftUI

/// The sidebar: a new chat at the top, Classes, Study, Vocab, Reading, Math and the
/// house under it, then the chats, with whoever's signed in along the bottom. It's the iPhone's
/// slide-out menu (iPhone/SideMenu.swift), always out.
struct MacSidebar: View {
    /// What's open, to highlight it.
    let current: Route
    @Binding var showingMemory: Bool
    let open: (Route) -> Void
    @Environment(ChatStore.self) private var store

    /// A row that can be the one open.
    private enum Item: Hashable {
        case dashboard, week, today, classes, study, sections, sectionReview, mySections, vocab, reading, formulas, times, math, house, myVocab, myReading, myFormulas, myTimes, myMath, myHouse
        case thread(UUID)
    }

    private var selection: Binding<Item?> {
        Binding {
            switch current {
            case .dashboard, .formulaProgress, .reviewQueue: .dashboard
            case .week: .week
            case .today: .today
            case .classes, .classPage: .classes
            case .study, .studySet: .study
            case .sections: .sections
            case .sectionReview, .sectionResult: .sectionReview
            case .mySections: .mySections
            case .vocab, .vocabList, .vocabProgress: .vocab
            case .myVocab: .myVocab
            case .reading: .reading
            case .myReading: .myReading
            case .formulas: .formulas
            case .myFormulas: .myFormulas
            case .times: .times
            case .myTimes: .myTimes
            case .math: .math
            case .house: .house
            case .myMath: .myMath
            case .myHouse: .myHouse
            case .chat(let id, _, _, _, _, _): .thread(id)
            case .topic: nil
            }
        } set: { item in
            switch item {
            case .dashboard: open(.dashboard)
            case .week: open(.week)
            case .today: open(.today)
            case .classes: open(.classes)
            case .study: open(.study)
            case .sections: open(.sections)
            case .sectionReview: open(.sectionReview)
            case .mySections: open(.mySections)
            case .vocab: open(.vocab)
            case .myVocab: open(.myVocab)
            case .reading: open(.reading)
            case .myReading: open(.myReading)
            case .formulas: open(.formulas)
            case .myFormulas: open(.myFormulas)
            case .times: open(.times)
            case .myTimes: open(.myTimes)
            case .math: open(.math)
            case .house: open(.house)
            case .myMath: open(.myMath)
            case .myHouse: open(.myHouse)
            case .thread(let id): open(.chat(id, isNew: false))
            case nil: break
            }
        }
    }

    var body: some View {
        List(selection: selection) {
            Section {
                if store.asParent {
                    place("Dashboard", "chart.bar.xaxis").tag(Item.dashboard)
                    place("Practice Tests", "pencil.and.list.clipboard").tag(Item.sectionReview)
                    place("This week", "calendar").tag(Item.week)
                } else {
                    place("Today", "checkmark.circle").tag(Item.today)
                    place("Classes", "books.vertical").tag(Item.classes)
                    place("Study", "checklist").tag(Item.study)
                    place("Practice Tests", "pencil.and.list.clipboard").tag(Item.sections)
                    place("Vocab", "character.book.closed").tag(Item.vocab)
                    place("Reading", "text.book.closed").tag(Item.reading)
                    place("Formulas", "function").tag(Item.formulas)
                    place("Times Tables", "multiply.square").tag(Item.times)
                    place("Math", "figure.run").tag(Item.math)
                    place("Tuttle Town", "house").tag(Item.house)
                }
            }
            if store.asParent {
                // A parent's own practice, apart from the kids'.
                Section("Yours") {
                    place("Practice Tests", "pencil.and.list.clipboard").tag(Item.mySections)
                    place("Vocab", "character.book.closed").tag(Item.myVocab)
                    place("Reading", "text.book.closed").tag(Item.myReading)
                    place("Formulas", "function").tag(Item.myFormulas)
                    place("Times Tables", "multiply.square").tag(Item.myTimes)
                    place("Math", "figure.run").tag(Item.myMath)
                    place("Tuttle Town", "house").tag(Item.myHouse)
                }
            }
            Section(store.asParent ? "Your chats" : "Chats") {
                if !store.threadsLoaded {
                    ForEach(0..<4, id: \.self) { _ in
                        Text("Loading a chat title").redacted(reason: .placeholder)
                    }
                    .selectionDisabled()
                }
                if let error = store.listError {
                    Text(error).foregroundStyle(.secondary).selectionDisabled()
                } else if store.threadsLoaded, threads.isEmpty {
                    Text("No chats yet")
                        .foregroundStyle(.secondary)
                        .selectionDisabled()
                }
                ForEach(threads) { thread in
                    Text(thread.title ?? "New chat")
                        .lineLimit(1)
                        .tag(Item.thread(thread.id))
                        .contextMenu {
                            if !store.asParent, let classes = store.classes?.classes {
                                Picker("Class", selection: Binding(
                                    get: { thread.courseId },
                                    set: { id in Task { await store.setCourse(thread, to: id) } }
                                )) {
                                    Text("No class").tag(Int?.none)
                                    ForEach(classes) { Text($0.shortName).tag(Optional($0.id)) }
                                }
                            }
                            Button("Archive", systemImage: "archivebox") {
                                Task { await store.archive(thread) }
                            }
                        }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Button { open(.chat(UUID(), isNew: true)) } label: {
                Label("New chat", systemImage: "square.and.pencil")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(TuttlesLook.accent).interactive(), in: .capsule)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .help("New chat (⌘N)")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                MacUpdateButton()
                MacAccountMenu(showMemory: $showingMemory)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .animation(.default, value: store.threads.count)
    }

    /// One of the places at the top, its icon in the app's red rather than the Mac's blue.
    private func place(_ title: String, _ systemImage: String) -> some View {
        Label { Text(title) } icon: { Image(systemName: systemImage).foregroundStyle(TuttlesLook.accent) }
    }

    /// A parent's are their briefings and the chats they've started; a kid's, their chats.
    private var threads: [TutorThread] { store.asParent ? store.parentChats : store.kidThreads }
}

/// Who's using Tuttles, at the foot of the sidebar: a parent switches between
/// their own view and each kid's here, as on the phone.
struct MacAccountMenu: View {
    @Binding var showMemory: Bool
    @Environment(ChatStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Menu {
            if store.isParent {
                Picker("View", selection: $store.viewer) {
                    ForEach(store.kids) { kid in
                        Label(kid.name, systemImage: "person.fill").tag(ChatStore.Viewer.kid(kid.id))
                    }
                    // The parent as themselves: the Parent Dashboard and their own practice.
                    Label(store.myName, systemImage: "person.crop.circle").tag(ChatStore.Viewer.parent)
                }
                .pickerStyle(.inline)
            }
            // Tuttles keeps a memory of the kids only: as a parent there's none to show.
            if !store.asParent {
                Button("What Tuttles knows about you", systemImage: "brain.head.profile") { showMemory = true }
            }
            Section(Session.shared.email ?? "Signed in") {
                Button("Sign out", role: .destructive) { Task { await Session.shared.signOut() } }
            }
        } label: {
            HStack(spacing: 10) {
                Text(store.initials)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(TuttlesLook.accent.gradient, in: .circle)
                VStack(alignment: .leading, spacing: 0) {
                    Text(who).font(.callout.weight(.medium)).lineLimit(1)
                    if let kid = store.actingKid {
                        Text("\(kid.name) is using Tuttles").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
        .accessibilityLabel("Account")
    }

    private var who: String {
        store.actingKid?.name ?? Session.shared.name ?? Session.shared.email ?? "Tuttles"
    }
}
