import Foundation
import MasonKit
import Observation
import SwiftUI

/// The window's two views.
enum WindowView: String, CaseIterable, Identifiable {
    case week, day

    var id: String { rawValue }
    var title: String { self == .week ? "Week" : "Day" }
}

/// How the calendar looks on this Mac: who shows and in what order, as on
/// the phone, kept here so it changes nobody else's.
@MainActor
@Observable
final class Prefs {
    /// Members not shown, by email.
    var hidden: Set<String> { didSet { defaults.set(Array(hidden), forKey: "calendar.hidden") } }
    /// The order people go in, by email; anyone not listed follows in family order.
    var order: [String] { didSet { defaults.set(order, forKey: "calendar.order") } }
    /// Show events that are hidden by default (declined, not going, or
    /// hidden by this member).
    var showHidden: Bool { didSet { defaults.set(showHidden, forKey: "calendar.showHidden") } }
    /// The view the window was last on.
    var view: WindowView { didSet { defaults.set(view.rawValue, forKey: "calendar.windowView") } }
    /// The window's left sidebar (the month and the trips) is showing.
    var sidebar: Bool { didSet { defaults.set(sidebar, forKey: "calendar.sidebar") } }
    /// The applet lists the day as stops and the time between (an
    /// experiment, on unless switched off from the applet's gear).
    var gaps: Bool { didSet { defaults.set(gaps, forKey: "calendar.appletGaps") } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = CalendarShared.defaults) {
        self.defaults = defaults
        hidden = Set(defaults.stringArray(forKey: "calendar.hidden") ?? [])
        order = defaults.stringArray(forKey: "calendar.order") ?? []
        showHidden = defaults.bool(forKey: "calendar.showHidden")
        view = WindowView(rawValue: defaults.string(forKey: "calendar.windowView") ?? "") ?? .week
        sidebar = defaults.object(forKey: "calendar.sidebar") as? Bool ?? true
        gaps = defaults.object(forKey: "calendar.appletGaps") as? Bool ?? true
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--view"), args.count > at + 1, let asked = WindowView(rawValue: args[at + 1]) {
            view = asked
        }
    }

    /// Everyone, in this Mac's order.
    func ordered(_ members: [Member]) -> [Member] {
        CalendarShared.shown(members, order: order, hidden: [])
    }

    /// The members who show.
    func shown(_ members: [Member]) -> [Member] {
        CalendarShared.shown(members, order: order, hidden: hidden)
    }

    /// The members who show beside the signed-in one: everyone shown but them.
    func others(_ members: [Member], me: String?) -> [Member] {
        shown(members).filter { $0.email != me }
    }
}

/// The event card: an event opened, or a new one being made.
struct CardRequest: Identifiable, Equatable {
    let id = UUID()
    /// The event; nil for a new one.
    var itemID: UUID?
    /// The event as the card opens on it.
    var draft: CardDraft
    /// Opened from Delete… in a right-click menu: the card opens with its
    /// delete up in the header, to click.
    var deleting = false

    static func == (a: CardRequest, b: CardRequest) -> Bool { a.id == b.id }
}

/// A block being dragged on the window's grid: a new event being drawn, or
/// one being moved or having its end pulled.
struct GridDrag: Equatable {
    enum Kind: Equatable {
        case create
        case move(UUID)
        case resize(UUID)
    }

    var kind: Kind
    var day: Day
    /// Minutes after the day's midnight.
    var start: Int
    var end: Int

    var event: UUID? {
        switch kind {
        case .create: nil
        case .move(let id), .resize(let id): id
        }
    }
}

/// A change to a repeating event made by dragging, waiting on "this one or
/// all of them": one event's, or the events picked out moved together.
struct PendingSave: Identifiable {
    let id = UUID()
    var saves: [CardSave]

    init(save: CardSave) { saves = [save] }
    init(saves: [CardSave]) { self.saves = saves }
}

/// What the pointer is over on the grid: someone else's event, to say what it is.
struct Peek: Equatable {
    var item: EventItem
    /// Where the line is, in the grid's space.
    var x: CGFloat
    var y: CGFloat
}

/// Where the window is: the day in view, and what's open over it.
@MainActor
@Observable
final class WindowState {
    var day = Day.today()
    var card: CardRequest?
    /// Which drawing of the event the card hangs off: one event can be a card
    /// in one column and a line in another.
    var cardAnchor = ""
    /// What the open card keeps as it's put away from outside (see
    /// `EventCardMac.onPutAway`).
    @ObservationIgnored var keepCard: (() -> Void)?
    /// A new event's block, while its card is open.
    var ghost: GridDrag?
    var drag: GridDrag?
    var peek: Peek?
    var pending: PendingSave?
    var monthOpen = false
    var problem: String?
    /// An event just deleted, with its Undo at the foot of the window.
    var undoOffer: UndoOffer?
    /// An hour for the grid to scroll into view: a new event made from the
    /// menu, which may be out of sight.
    var reveal: Int?
    /// The trip or suggested trip whose card is open, and what it hangs off.
    var tripCard: TripCardRequest?
    /// A new trip being made, by hand or from a suggestion.
    var newTrip: Trip?
    /// A piece of a trip open in its editor.
    var piece: PieceEdit?
    /// The trip whose travelers' events are listed to attach one.
    var attaching: UUID?
    /// A trip's name, days and travelers being changed.
    var editTrip: Trip?
    /// A trip whose delete, from its right-click menu, is being asked about.
    var deletingTrip: UUID?
    /// A trip or event whose icon is being picked, from Change Icon….
    var iconFor: IconSubject?
    /// The School week open off the toolbar's School button.
    var schoolWeek: SchoolWeekRequest?
    /// The events picked out on the grid, by event (a drive's is the event
    /// it's for): the one whose card is open, or several ⌘- or ⇧-clicked,
    /// for the batch menu and keys (Selection.swift).
    var selection: Set<UUID> = []
    /// The clash last picked from the sidebar's Conflicts: its two events
    /// stay picked out on its day, and flash as they come into view.
    var clashFocus: ClashFocus?
    /// The events picked out, being dragged together: how far.
    var groupMove: GroupMove?
    /// The events picked out, their delete being asked about.
    var deletingSelection = false

    /// A trip dialog is up: a new trip, a trip being edited, a piece,
    /// attaching, an icon being picked.
    var hasTripDialog: Bool { newTrip != nil || editTrip != nil || piece != nil || attaching != nil || iconFor != nil }

    func closeTripDialog() {
        newTrip = nil
        editTrip = nil
        piece = nil
        attaching = nil
        iconFor = nil
    }

    /// The trip whose card is open.
    var openTrip: UUID? {
        if case .trip(let id) = tripCard?.subject { id } else { nil }
    }

    /// A trip's card or a suggestion's, off a band or a sidebar row.
    func openTripCard(_ subject: TripCardRequest.Subject, anchor: String) {
        closeCard()
        closeTripDialog()
        tripCard = TripCardRequest(subject: subject, anchor: anchor)
    }

    /// The card put away, and whatever was open in it.
    func closeTripCard() {
        tripCard = nil
        closeTripDialog()
    }

    /// `deleting`: with the card asking whether to delete it.
    func open(_ item: EventItem, anchor: String, in store: CalendarStore, deleting: Bool = false) {
        closeTripCard()
        putAwayCard()
        peek = nil
        ghost = nil
        let opened = store.board.opened(item)
        // A kid's school day (from a conflict in the sidebar): its week, with
        // School open off the toolbar and that day picked out.
        if opened.event.isSchool {
            card = nil
            day = opened.day
            schoolWeek = SchoolWeekRequest(week: opened.day.weekStart(), day: opened.day)
            return
        }
        cardAnchor = anchor
        selection = [opened.id]
        card = CardRequest(itemID: opened.id, draft: store.cardDraft(for: opened), deleting: deleting)
    }

    /// A new event on `member`'s calendar, its card hanging off a block
    /// drawn where it will go.
    func compose(for member: String, on day: Day, from start: Int, to end: Int, reveal: Bool = false, in store: CalendarStore) {
        putAwayCard()
        peek = nil
        selection = []
        if reveal { self.reveal = start / 60 }
        let calendar = store.board.calendar(on: day, atMinutes: start)
        ghost = GridDrag(kind: .create, day: day, start: start, end: end)
        cardAnchor = "new"
        card = CardRequest(itemID: nil, draft: CardDraft(event: EventDraft(
            memberEmail: member, start: day.at(minutes: start, in: calendar), end: day.at(minutes: end, in: calendar)
        )))
    }

    func closeCard() {
        putAwayCard()
        card = nil
        ghost = nil
    }

    /// The open card told it's being put away, so it keeps what it still has.
    private func putAwayCard() {
        let keep = keepCard
        keepCard = nil
        keep?()
    }

    func report(_ problem: String) {
        self.problem = problem
        Task {
            try? await Task.sleep(for: .seconds(5))
            if self.problem == problem { self.problem = nil }
        }
    }

    /// "Deleted “Dentist”  Undo" at the foot of the window, for a few seconds.
    func offerUndo(_ offer: UndoOffer) {
        undoOffer = offer
        Task {
            try? await Task.sleep(for: UndoOffer.shown)
            if undoOffer == offer { undoOffer = nil }
        }
    }
}

/// An event just deleted without asking, and the button that brings it
/// back: "Deleted “Dentist”  Undo". ⌘Z does the same.
struct UndoOffer: Equatable, Identifiable {
    let id = UUID()
    var message: String
    /// The Edit menu's name for the step, so Undo takes back that one and
    /// nothing done since.
    var step: String

    static let shown: Duration = .seconds(6)
}

/// A trip's card, or a suggested trip's, in a popover off what was clicked:
/// its band at the top of the week or its row in the sidebar.
struct TripCardRequest: Equatable, Identifiable {
    enum Subject: Equatable {
        case trip(UUID)
        /// A suggestion, by its key.
        case suggestion(String)
    }

    var subject: Subject
    var anchor: String
    var id: String { anchor }
}

/// What a trip's card hangs off.
enum TripAnchor {
    static func band(_ subject: TripCardRequest.Subject) -> String { "band-\(key(subject))" }
    static func row(_ subject: TripCardRequest.Subject) -> String { "row-\(key(subject))" }
    static func isRow(_ anchor: String) -> Bool { anchor.hasPrefix("row-") }

    private static func key(_ subject: TripCardRequest.Subject) -> String {
        switch subject {
        case .trip(let id): id.uuidString
        case .suggestion(let key): "suggested-\(key)"
        }
    }
}

/// A piece of a trip in its editor: one being added or one already there.
struct PieceEdit: Identifiable {
    let id = UUID()
    var piece: TripPiece
    var isNew: Bool
}

/// The menubar applet: the line being typed, the day chosen, the card open
/// beside it.
@MainActor
@Observable
final class AppletState {
    var line = ""
    /// The day picked from the strip; nil is today, moving on to tomorrow
    /// once today is over.
    var chosen: Day?
    /// The week (or month) the strip shows, by any day in it.
    var shownWeek = Day.today()
    var monthOpen = false
    var card: CardRequest?
    /// What the open card keeps as it's put away from outside (see
    /// `EventCardMac.onPutAway`).
    @ObservationIgnored var keepCard: (() -> Void)?
    /// The open card has a question to ask before it can be put away (a
    /// repeating event changed). Otherwise putting it away keeps its changes.
    var cardAsks = false
    var problem: String?
    /// An event just deleted, with its Undo at the foot of the applet.
    var undoOffer: UndoOffer?
    /// Goes up each time the applet opens, so the line takes the cursor.
    var opened = 0
    /// Goes up when Escape is pressed with a card open, for the card to hear.
    var escapes = 0
    /// Goes up when the applet is being put away while its card has a
    /// question to ask first.
    var leaves = 0

    /// Back to how it opens: today, nothing typed, no card.
    func reset() {
        line = ""
        chosen = nil
        shownWeek = .today()
        monthOpen = false
        showCard(nil)
        cardAsks = false
    }

    /// Another card in the open one's place, or none: the open one keeps
    /// what it still has first.
    func showCard(_ request: CardRequest?) {
        let keep = keepCard
        keepCard = nil
        keep?()
        card = request
    }

    /// The day before or after the one the strip has picked.
    func step(_ days: Int) {
        pick((chosen ?? .today()).adding(days: days))
    }

    /// Show a day, the strip moving to its week.
    func pick(_ day: Day) {
        chosen = day == .today() ? nil : day
        shownWeek = day
    }

    func report(_ problem: String) {
        self.problem = problem
        Task {
            try? await Task.sleep(for: .seconds(5))
            if self.problem == problem { self.problem = nil }
        }
    }

    /// "Deleted “Dentist”  Undo" at the foot of the applet, for a few seconds.
    func offerUndo(_ offer: UndoOffer) {
        undoOffer = offer
        Task {
            try? await Task.sleep(for: UndoOffer.shown)
            if undoOffer == offer { undoOffer = nil }
        }
    }
}

/// Everything the window and the applet share: one calendar, one sign-in,
/// so a change made in one shows in the other at once.
@MainActor
@Observable
final class AppModel {
    let store: CalendarStore
    let prefs = Prefs()
    let session = Session.shared
    let window = WindowState()
    let applet = AppletState()
    /// A newer build published with scripts/release-mac.sh Calendar: offered
    /// in the applet, swapped in on a click.
    let update = MacUpdate(name: "Family Calendar", slug: "calendar")

    /// What the app delegate does for the views.
    @ObservationIgnored var showWindow: () -> Void = {}
    @ObservationIgnored var showSettings: () -> Void = {}
    /// A new event's card in the window, as File ▸ New Event does.
    @ObservationIgnored var newEvent: () -> Void = {}
    @ObservationIgnored var hideApplet: () -> Void = {}
    /// Put the applet away, unless its card has changes to ask about first.
    @ObservationIgnored var dismissApplet: () -> Void = {}
    @ObservationIgnored var quitCompletely: () -> Void = {}
    /// ⌃⌥Space couldn't be taken: another app has it.
    var shortcutTaken = false
    /// The event last copied from a right-click, to paste on a day or a
    /// time from the window's or the applet's menus.
    var copied: CopiedEvent?

    @ObservationIgnored private var lastUser: UUID?
    @ObservationIgnored private var lastSync = Date.distantPast
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var updateTimer: Timer?

    init() {
        store = CalendarStore.isDemoLaunch ? CalendarStore(demo: DemoCalendar.make()) : CalendarStore()
    }

    /// Whose Mac it is, by email.
    var me: String? { store.isDemo ? DemoCalendar.me : session.email?.lowercased() }

    /// The days the window shows: its week, or its day.
    var daysInView: [Day] {
        prefs.view == .week ? (0..<7).map { window.day.weekStart().adding(days: $0) } : [window.day]
    }

    /// A trip's card off its band, from somewhere else (the event card, the
    /// applet, a trip just made): the window goes to the trip first if it
    /// isn't in view, and the card opens once the band is drawn. `row`: off
    /// its sidebar row instead.
    func showTrip(_ id: UUID, row: Bool = false, after delay: Double = 0.2) {
        guard let trip = store.board.trip(id)?.trip else { return }
        let window = window
        window.closeCard()
        window.closeTripCard()
        let days = daysInView
        if !row, let first = days.first, let last = days.last, trip.end < first || trip.start > last {
            window.day = trip.start
        }
        let subject = TripCardRequest.Subject.trip(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            window.openTripCard(subject, anchor: row ? TripAnchor.row(subject) : TripAnchor.band(subject))
        }
    }

    /// Signed in as one of the family (or the demo): there's a calendar to show.
    var ready: Bool { store.isDemo || (session.isSignedIn && session.role != nil) }

    func start() {
        guard !store.isDemo else { return }
        followSession()
        MacUpdate.clearOldCopies()
        // Quit hides the window and keeps the menubar item; an update has to go.
        update.quit = { [weak self] in self?.quitCompletely() }
        // It may run for weeks without being opened: look for a new build
        // now and then, as well as each time the applet opens.
        checkForUpdate()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkForUpdate() }
        }
        // The menubar item is up all day: keep what it shows fresh.
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.store.refresh() }
        }
    }

    func checkForUpdate() {
        guard !store.isDemo else { return }
        Task { await update.check() }
    }

    private func followSession() {
        // Only the sign-in is watched; what follows from it happens outside.
        let (user, email) = withObservationTracking {
            (session.userID, session.email)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followSession() }
        }
        sessionChanged(user: user, email: email)
    }

    private func sessionChanged(user: UUID?, email: String?) {
        guard user != lastUser else { return }
        // Another member signing in starts from nothing of the last one's.
        if lastUser != nil { store.forget() }
        lastUser = user
        if let user {
            store.open(for: user, email: email)
            Task { await sync(force: true) }
        }
    }

    /// Have the website pull from Google and the rest, then read again; at
    /// most once a minute unless asked.
    func sync(force: Bool = false) async {
        guard !store.isDemo, session.isSignedIn else { return }
        guard force || Date().timeIntervalSince(lastSync) > 60 else { return }
        lastSync = Date()
        await store.sync()
    }
}
