import MasonKit
import SwiftUI

// What both apps share of getting around: the look, the places there are to
// go, and the screens that are the same on the iPhone and the Mac.

enum TuttlesLook {
    /// Hydrant red, from the app icon.
    static let accent = Color(red: 0.84, green: 0.15, blue: 0.12)
}

/// The red "New chat" capsule.
struct NewChatCapsule: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("New chat", systemImage: "square.and.pencil")
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
        }
        .glassEffect(.regular.tint(TuttlesLook.accent).interactive(), in: .capsule)
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

/// The "New chat" button, floating at the bottom of a list where a thumb can reach it.
struct NewChatButton: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                NewChatCapsule(action: action)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
    }
}

extension View {
    func newChatButton(action: @escaping () -> Void) -> some View {
        modifier(NewChatButton(action: action))
    }
}

/// Whether the menu is out, shared with the screens that open it: the
/// iPhone's slide-out menu (iPhone/SideMenu.swift), and on the Mac the sidebar.
@MainActor
@Observable
final class SideMenuState {
    var isOpen: Bool
    /// In a call, or in the house: no sliding the menu open.
    var locked = false
    /// In a Math run: on the Mac, the run has the whole window and the sidebar goes.
    var running = false

    init(isOpen: Bool = false) { self.isOpen = isOpen }
}

enum Route: Hashable {
    /// `isNew`: a chat with nothing in it yet, whose id is made here. A new
    /// chat can be about an assignment (`start`) or begun from a class page,
    /// or be a quiz on a study set (`quiz`).
    case chat(UUID, isNew: Bool, start: ChatStart? = nil, courseID: Int? = nil, briefing: BriefingTopic? = nil,
              quiz: QuizStart? = nil)
    /// A study set's page (Study.swift).
    case studySet(String)
    case classPage(Int)
    /// Parent view: one of the kid's topics this week.
    case topic(WeekPayload.Topic, WeekPayload.ClassWeek)
    /// What a kid has to do today for the ISEE, and how far they've got
    /// (TodayView.swift): what the app opens on for a kid.
    case today
    /// From the menu: the class list, the study sets, and a parent's This week.
    case classes
    case study
    case week
    /// ISEE vocabulary practice (Vocab.swift), for a kid. (How the kids are
    /// doing at it is on the parents' dashboard.)
    case vocab
    /// Every word: their own, or one of the kids' (with their name) from the parents' view.
    case vocabList(kid: UUID?, name: String?)
    /// How a kid is doing, off their path: today, the words mastered, the ones giving trouble.
    case vocabProgress
    /// ISEE reading comprehension practice, a passage at a time
    /// (Shared/Reading), for a kid.
    case reading
    /// The ISEE's math formulas: a sheet of them and a quiz on it (Shared/Formulas), for a kid.
    case formulas
    /// How well one of the kids knows each formula, from the parents' dashboard.
    case formulaProgress(FormulaProgress)
    /// The times tables, taught a few facts at a time (Shared/Times), for a kid.
    case times
    /// Practice test sections, one a day (Shared/Sections), for a kid; and for a parent, the kids' to go over with them.
    case sections
    case sectionReview
    case sectionResult(kid: String, section: String)
    /// Every question a kid has missed on them that a parent hasn't gone over with them yet, from the parents' dashboard.
    case reviewQueue(kid: String)
    /// ISEE math practice as an endless runner (Shared/Math), for a kid.
    /// iPhone only.
    case math
    /// The house each kid builds with what Vocab and Math pay (Shared/House),
    /// and for the parents the kids' houses, opened from the dashboard.
    /// iPhone only.
    case house
    /// The Parent Dashboard: how each kid is doing at Vocab and Math, today
    /// and over the last four weeks, and the way to their words and houses
    /// (ParentDashboard.swift).
    case dashboard
    /// A parent's own Vocab, Reading, Formulas, Times tables, Math and house, in their menu under "Yours".
    /// The same screens as the kids', played as themselves
    /// (ChatStore.playingAsSelf).
    case myVocab
    case myReading
    case myFormulas
    case myTimes
    case mySections
    case myMath
    case myHouse

    /// One of a parent's own places. Whatever's opened from one (All words,
    /// the house from Math) is theirs too: it goes by what's at the bottom.
    var isMine: Bool {
        switch self {
        case .myVocab, .myReading, .myFormulas, .myTimes, .mySections, .myMath, .myHouse: true
        default: false
        }
    }

    /// The chat this route opens, if it's one.
    var chatID: UUID? {
        if case .chat(let id, _, _, _, _, _) = self { return id }
        return nil
    }
}

/// The class list, from the menu.
struct ClassesListView: View {
    @Binding var path: [Route]
    @Environment(ChatStore.self) private var store

    var body: some View {
        PageList {
            if let classes = store.classes?.classes, !classes.isEmpty {
                Section {
                    ForEach(classes) { info in
                        NavigationLink(value: Route.classPage(info.id)) {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 3).fill(info.tint).frame(width: 6, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(info.shortName).font(.body.weight(.medium))
                                    if let unit = info.unit {
                                        Text(unit.name).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                let newFeedback = info.feedback.filter(\.isNew).count
                                if newFeedback > 0 {
                                    Text("\(newFeedback) new")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(TuttlesLook.accent, in: .capsule)
                                }
                            }
                        }
                    }
                }
            } else if !store.classesLoaded {
                ClassesPlaceholder()
            }
        }
        .overlay {
            if store.classesLoaded, store.classes?.classes.isEmpty ?? true {
                ContentUnavailableView("No classes yet", systemImage: "books.vertical",
                                       description: Text("Once Canvas is connected, your classes show up here."))
            }
        }
        .navigationTitle("Classes")
        .refreshable { await store.refreshClasses() }
        .animation(.default, value: store.classes?.classes.count)
    }
}

extension View {
    /// While a parent's phone is being used as a kid, the kid's name sits under
    /// the title, so nobody chats as them by mistake.
    @ViewBuilder func kidUsing(_ kid: FamilyKid?) -> some View {
        if let kid {
            navigationSubtitle("\(kid.name) is using Tuttles")
        } else {
            self
        }
    }
}

extension ChatStore {
    /// Whoever the app is being used as: the kid it's being used as, or whoever's
    /// signed in ("AM" for Andrew Mason).
    var initials: String {
        guard let name = actingKid?.name ?? Session.shared.name else {
            return Session.shared.email?.first.map { String($0).uppercased() } ?? "?"
        }
        let words = name.split(separator: " ")
        let letters = [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}
