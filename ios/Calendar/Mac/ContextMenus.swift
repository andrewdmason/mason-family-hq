import AppKit
import SwiftUI

// The right-click menus, the same wherever the thing is drawn: an event
// anywhere (the grid, the all-day chips and bars, the family's lines and
// pins, the applet's list, a trip's events), a day (empty grid, a day's
// name, the month in the sidebar and the applet), and a trip, a suggested
// trip and a trip's bookings. Each offers what a click or the thing's own
// card does, plus copying it.
//
// What a menu can't undo it doesn't do at once: Delete deletes an event
// that Undo brings back, offering Undo; Delete… opens the card of one that
// can't simply be (repeating, someone else's invite, outside guests) with
// its delete question up; and Delete Trip… asks first.

// MARK: Copying an event

/// Events copied from a menu or with ⌘C, to paste on a day or a time:
/// one, or several picked out together.
struct CopiedEvent {
    var drafts: [CardDraft]
    var title: String

    init(draft: CardDraft, title: String) {
        drafts = [draft]
        self.title = title
    }

    init(drafts: [CardDraft]) {
        self.drafts = drafts
        title = "\(drafts.count) Events"
    }

    /// "Paste “Piano”", "Paste 3 Events".
    var pasteLabel: String { drafts.count == 1 ? "Paste “\(title)”" : "Paste \(title)" }
}

extension CalendarStore {
    /// A copy of an event, added at once as the applet's typed line adds
    /// one, starting on `day` at `minutes` (nil: its own time of day). Says
    /// which day it went on.
    @discardableResult
    func addCopy(_ copied: CardDraft, on day: Day, at minutes: Int?, report: @escaping (String) -> Void) -> Day {
        // An all-day event's dates are read in the Mac's own clock, as the card's are.
        let calendar = copied.event.allDay ? Calendar.current
            : minutes.map { board.calendar(on: day, atMinutes: $0) } ?? board.calendar(on: day)
        var draft = EventCopy.pasted(copied, on: day, at: minutes, in: calendar)
        let holder = draft.event.memberEmail
        // Nobody else can be going to an event that's only in Family HQ.
        let onGoogle = isDemo || sourceForNewEvent(holder) != nil
        draft.going = onGoogle ? draft.going.filter { $0 != holder } : []
        save(CardSave(event: nil, before: draft, after: draft), report: report)
        return Day(draft.event.start, in: calendar)
    }

    /// Copies pasted together: the earliest on `day`, the rest keeping
    /// their days (and at `minutes`, their times) after it
    /// (`EventCopy.placements`). Says the first day one went on.
    @discardableResult
    func addCopies(_ copied: [CardDraft], on day: Day, at minutes: Int?, report: @escaping (String) -> Void) -> Day {
        let places = EventCopy.placements(copied.map(\.event), on: day, at: minutes, in: minutes.map { board.calendar(on: day, atMinutes: $0) } ?? board.calendar(on: day))
        let landed = zip(copied, places).map { draft, place in addCopy(draft, on: place.day, at: place.minutes, report: report) }
        nameUndo(copied.count == 1 ? "Paste “\(copied[0].event.title)”" : "Paste \(copied.count) Events")
        return landed.min() ?? day
    }
}

extension AppModel {
    /// Copy an event: its words to the clipboard, and the event itself to
    /// paste. One that can't be changed here (TeamSnap's, a feed's) pastes
    /// onto the signed-in member's own calendar.
    func copy(_ item: EventItem) {
        let opened = store.board.opened(item)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(EventCopy.text(opened.event, in: opened.calendar()), forType: .string)
        copied = CopiedEvent(draft: copyDraft(opened), title: opened.title)
    }

    /// An event as it pastes: one that can't be changed here pastes onto
    /// the signed-in member's own calendar.
    func copyDraft(_ opened: EventItem) -> CardDraft {
        var draft = store.cardDraft(for: opened)
        if !store.board.isEditable(opened.event), let me {
            draft.event.memberEmail = me
            draft.going = []
        }
        return draft
    }

    /// The copied event pasted in the window on `day`, at `minutes` (nil:
    /// its own time), shown there.
    func paste(on day: Day, at minutes: Int?) {
        guard let copied else { return }
        let window = window
        let landed = store.addCopies(copied.drafts, on: day, at: minutes) { window.report($0) }
        if !daysInView.contains(landed) { window.day = landed }
    }

    /// A new event's card in the window on `day`, at the hour a new event
    /// starts at (the next one, today).
    func newEvent(on day: Day) {
        guard let me else { return }
        let calendar = store.board.newEventCalendar(on: day, now: Clock.now())
        let start = CalendarRules.minutes(CalendarRules.newEventTimes(on: day, now: Clock.now(), in: calendar).start, in: calendar)
        window.compose(for: me, on: day, from: start, to: min(start + 60, 24 * 60), reveal: true, in: store)
    }

    /// The window on a day, in Day or in Week.
    func show(_ day: Day, as view: WindowView) {
        showWindow()
        withAnimation(.snappy) {
            window.day = day
            prefs.view = view
        }
    }
}

// MARK: An event

/// What an event's menu does where it's drawn.
struct EventMenuActions {
    /// Open the event's card. `deleting`: with its delete question up.
    var open: (EventItem, _ deleting: Bool) -> Void
    var report: (String) -> Void
    /// An event deleted at once, its Undo to offer.
    var offerUndo: (UndoOffer) -> Void = { _ in }
    /// Open a trip's card in the window.
    var showTrip: (UUID) -> Void
    /// In the window's grid, where events are picked out: on one of several
    /// picked out, the menu is theirs (`SelectionMenu`).
    var picks = false
}

/// The menu on an event: open it (or its drive's event), star it, flag it, join,
/// map, show its trip, say who's going, copy it, duplicate it, hide it,
/// delete it.
struct EventMenu: View {
    /// The event as drawn: a drive block, or the event itself.
    let item: EventItem
    let actions: EventMenuActions
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        if actions.picks, model.window.inGroup(item, in: store.board) {
            SelectionMenu()
        } else {
            single
        }
    }

    @ViewBuilder
    private var single: some View {
        let board = store.board
        let drive = item.event.isDrive
        // A drive's menu is its event's, less what changes the event.
        let opened = board.opened(item)
        let event = opened.event
        let editable = !drive && board.isEditable(event)
        let place = CalendarRules.isPlace(event.location) ? CalendarRules.placeText(event.location) : nil

        Button(drive ? "Open “\(opened.title)”" : "Open", systemImage: "arrow.up.forward.app") { actions.open(item, false) }
        StarButton(starred: store.isStarred(opened)) {
            withAnimation(.snappy) { store.toggleStar(opened, report: actions.report) }
        }
        if !drive, store.isStarred(opened) {
            Button("Change Icon…", systemImage: "square.grid.3x3") { model.window.pickIcon(.event(opened)) }
        }
        FlagButton(flagged: store.isFlagged(opened)) {
            withAnimation(.snappy) { store.toggleFlag(opened, report: actions.report) }
        }
        if let join = event.joinURL, let url = URL(string: join) {
            Button("Join \(CalendarRules.joinName(join))", systemImage: "video") { openURL(url) }
        }
        if let place, let url = Self.maps(place) {
            Button("Open in Maps", systemImage: "map") { openURL(url) }
        }
        if let trip = trip(of: opened) {
            Button("Show “\(trip.trip.name)”", systemImage: "suitcase") { actions.showTrip(trip.id) }
        }
        if !drive, store.showTravel, Travel.applies(event) {
            Menu {
                TravelChoices(item: opened, report: actions.report)
            } label: {
                Label("Travel Time", systemImage: "car")
            }
        }

        if !drive, hasAttendance(opened) {
            Divider()
            attendance(opened)
        }

        Divider()
        Button("Copy", systemImage: "doc.on.doc") { model.copy(item) }
        if let join = event.joinURL {
            Button("Copy Link", systemImage: "link") { Self.copy(join) }
        }
        if let place {
            Button("Copy Address", systemImage: "mappin.and.ellipse") { Self.copy(place) }
        }
        if editable {
            Button("Duplicate", systemImage: "plus.square.on.square") {
                // An all-day event's day is its stored date, not the evening before here.
                let day = event.allDay ? CalendarRules.day(of: event) : Day(event.start, in: opened.calendar())
                store.addCopy(store.cardDraft(for: opened), on: day, at: nil, report: actions.report)
            }
        }

        if !drive, board.canHide(item) {
            Divider()
            HideMenu(item: item, report: actions.report)
        }
        if editable {
            Divider()
            if store.deleteAsks(event) {
                Button("Delete…", systemImage: "trash", role: .destructive) { actions.open(item, true) }
            } else {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    model.deleteNow(opened, report: actions.report, offer: actions.offerUndo)
                }
            }
        }
    }

    /// Who's going, as the card's faces say it: the TeamSnap answer, a kid
    /// going or sitting it out, and the signed-in member going along.
    @ViewBuilder
    private func attendance(_ opened: EventItem) -> some View {
        let board = store.board
        let event = opened.event
        let holder = board.member(event.memberEmail)
        let draft = store.cardDraft(for: opened)
        if board.hasRsvp(event) {
            Menu("RSVP\(holder.map { " for \($0.firstName)" } ?? "")") {
                ForEach([TeamsnapRsvp.going, .maybe, .notGoing], id: \.self) { answer in
                    Toggle(Self.label(answer), isOn: Binding(get: { draft.rsvp == answer }, set: { on in
                        guard on else { return }
                        change(opened) {
                            $0.rsvp = answer
                            $0.holderGoing = answer != .notGoing
                        }
                    }))
                }
            }
        } else if board.hasOwnerGoing(event), let holder {
            Toggle("\(holder.firstName) Is Going", isOn: Binding(get: { draft.holderGoing }, set: { on in
                change(opened) { $0.holderGoing = on }
            }))
        } else if let going = draft.inviteGoing, let holder {
            // Someone else's invite: their answer to it, for this one only.
            Toggle(holder.email == model.me ? "I'm Going" : "\(holder.firstName) Is Going", isOn: Binding(get: { going }, set: { on in
                change(opened) { $0.inviteGoing = on }
            }))
        }
        if let me = goingAlong(opened, draft) {
            Toggle("I'm Going", isOn: Binding(get: { draft.going.contains(me) }, set: { on in
                change(opened) { draft in
                    var going = Set(draft.going)
                    if on { going.insert(me) } else { going.remove(me) }
                    draft.going = board.members.map(\.email).filter(going.contains)
                }
            }))
        }
    }

    private func hasAttendance(_ opened: EventItem) -> Bool {
        let board = store.board
        let event = opened.event
        return board.hasRsvp(event) || (board.hasOwnerGoing(event) && board.member(event.memberEmail) != nil)
            || board.answersInvite(event) || goingAlong(opened, store.cardDraft(for: opened)) != nil
    }

    /// The signed-in member, when they can say they're going along. As the
    /// card's faces: only to someone else's event on a calendar (not one
    /// only in Family HQ), and not with whoever's it is sitting it out.
    private func goingAlong(_ opened: EventItem, _ draft: CardDraft) -> String? {
        guard let me = model.me, me != opened.event.memberEmail, opened.event.sourceType != .manual,
              draft.holderGoing, store.board.member(me) != nil else { return nil }
        return me
    }

    /// A change from the menu, saved at once as the card's ✓ would save it:
    /// to this one event, never the series.
    private func change(_ item: EventItem, _ edit: (inout CardDraft) -> Void) {
        let before = store.cardDraft(for: item)
        var after = before
        edit(&after)
        guard after != before else { return }
        store.save(CardSave(event: item.event, before: before, after: after), report: actions.report)
    }

    /// The trip this event is a booking of.
    private func trip(of item: EventItem) -> TripView? {
        store.board.trips.first { view in
            view.trip.pieces.contains { p in
                p.eventID == item.id || (p.eventGoogleID != nil && p.eventGoogleID == item.event.googleEventID)
            }
        }
    }

    private static func label(_ answer: TeamsnapRsvp) -> String {
        switch answer {
        case .going: "Going"
        case .maybe: "Maybe"
        case .notGoing: "Not Going"
        case .noReply: "No Reply"
        }
    }

    static func maps(_ place: String) -> URL? {
        var maps = URLComponents(string: "https://maps.apple.com/")!
        maps.queryItems = [URLQueryItem(name: "q", value: place)]
        return maps.url
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension WindowState {
    /// An event's menu in the window: its card hangs off `anchor`.
    func eventMenu(anchor: String, model: AppModel) -> EventMenuActions {
        EventMenuActions(
            open: { [weak self] item, deleting in self?.open(item, anchor: anchor, in: model.store, deleting: deleting) },
            report: { [weak self] in self?.report($0) },
            offerUndo: { [weak self] in self?.offerUndo($0) },
            showTrip: { [weak model] in model?.showTrip($0) },
            picks: true
        )
    }
}

extension WindowState {
    /// An event's menu off the grid, in a trip's card: its card opens off
    /// where the event is drawn, going to its day first.
    func eventMenuAway(model: AppModel) -> EventMenuActions {
        EventMenuActions(
            open: { [weak self] item, deleting in
                guard let self else { return }
                self.closeTripCard()
                if !model.daysInView.contains(item.day) { self.day = item.day }
                let anchor = GridAnchor.home(item)
                // Once the grid has the day drawn.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.open(item, anchor: anchor, in: model.store, deleting: deleting)
                }
            },
            report: { [weak self] in self?.report($0) },
            offerUndo: { [weak self] in self?.offerUndo($0) },
            showTrip: { [weak model] in model?.showTrip($0) }
        )
    }
}

/// Star or Unstar, in a menu. An event's shows the shortcut it has with
/// its card open.
struct StarButton: View {
    let starred: Bool
    var shortcut = true
    let action: () -> Void

    var body: some View {
        let button = Button(starred ? "Unstar" : "Star", systemImage: starred ? "star.slash" : "star", action: action)
        if shortcut {
            button.keyboardShortcut("l", modifiers: [.command, .shift])
        } else {
            button
        }
    }
}

/// Flag or Unflag (⇧⌘F): the member's own ⚠️, which puts the event in
/// their Conflicts list until it's over.
struct FlagButton: View {
    let flagged: Bool
    let action: () -> Void

    var body: some View {
        Button(flagged ? "Unflag" : "Flag", systemImage: "exclamationmark.triangle", action: action)
            .keyboardShortcut("f", modifiers: [.command, .shift])
    }
}

// MARK: A day

/// The menu on a day in the window: a new event on it, the copied one
/// pasted there, and the day or its week to look at. `minutes`: the time
/// right-clicked on the grid, nil for a whole day (a new event at the hour
/// a new one starts, a paste at its own time).
struct DayMenu: View {
    let day: Day
    var minutes: Int?
    /// Whether to offer the day on its own, and its week.
    var showDay = true
    var showWeek = true
    @Environment(AppModel.self) private var model

    var body: some View {
        let at = minutes.map { CalendarRules.clock(Day.today().at(minutes: $0)) }
        let on = at.map { "at \($0)" } ?? "on \(MacStyle.shortDate(day))"
        if model.me != nil {
            Button("New Event \(on)", systemImage: "plus") {
                if let minutes, let me = model.me {
                    model.window.compose(for: me, on: day, from: minutes, to: min(minutes + 60, 24 * 60), in: model.store)
                } else {
                    model.newEvent(on: day)
                }
            }
        }
        if let copied = model.copied {
            Button("\(copied.pasteLabel) \(on)", systemImage: "doc.on.clipboard") { model.paste(on: day, at: minutes) }
        }
        if showDay || showWeek || !model.daysInView.contains(.today()) { Divider() }
        if showDay {
            Button("Show \(MacStyle.shortDate(day))", systemImage: "calendar.day.timeline.left") { model.show(day, as: .day) }
        }
        if showWeek {
            Button("Show Week", systemImage: "calendar") { model.show(day, as: .week) }
        }
        if !model.daysInView.contains(.today()) {
            Button("Go to Today", systemImage: "arrow.uturn.backward") { withAnimation(.snappy) { model.window.day = .today() } }
        }
    }
}

// MARK: A trip

/// The menu on a trip, on its band or its row in the sidebar: open it,
/// star it, change it, add to its plan, go to its first day, delete it.
struct TripMenu: View {
    let view: TripView
    /// Where its card hangs: the band or the row.
    let anchor: String
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let trip = view.trip
        let window = model.window
        let subject = TripCardRequest.Subject.trip(trip.id)
        Button("Open", systemImage: "suitcase") { window.openTripCard(subject, anchor: anchor) }
        let starred = store.isStarred(trip)
        StarButton(starred: starred, shortcut: false) {
            withAnimation(.snappy) { store.setStar(trip, !starred) { window.report($0) } }
        }
        Button("Change Icon…", systemImage: "square.grid.3x3") { window.pickIcon(.trip(trip.id)) }
        Button("Edit Trip…", systemImage: "pencil") {
            window.readyForTripDialog(subject)
            window.editTrip = trip
        }
        Menu("Add to the Plan") {
            ForEach(PieceKind.allCases) { kind in
                Button(kind.label, systemImage: kind.symbol) {
                    window.readyForTripDialog(subject)
                    window.piece = PieceEdit(piece: TripEditing.blank(kind, trip: trip, on: trip.start, leg: nil), isNew: true)
                }
            }
            Divider()
            Button("From the Calendar…", systemImage: "calendar") {
                window.readyForTripDialog(subject)
                window.attaching = trip.id
            }
        }
        Divider()
        Button("Go to \(TripFormat.day(trip.start))", systemImage: "arrow.right.to.line") {
            withAnimation(.snappy) { window.day = trip.start }
        }
        Button("Copy", systemImage: "doc.on.doc") {
            EventMenu.copy("\(trip.name)\n\(TripFormat.dates(trip.start, trip.end))")
        }
        Divider()
        Button("Delete Trip…", systemImage: "trash", role: .destructive) { window.deletingTrip = trip.id }
    }
}

/// The menu on a suggested trip: why, make it one, or not.
struct SuggestionMenu: View {
    let suggestion: TripSuggestion
    let anchor: String
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let window = model.window
        Button("Show Why", systemImage: "questionmark.circle") {
            window.openTripCard(.suggestion(suggestion.key), anchor: anchor)
        }
        Button("Make a Trip…", systemImage: "suitcase") {
            window.readyForTripDialog(.suggestion(suggestion.key))
            window.newTrip = suggestion.trip.withSuggestion(suggestion)
        }
        Divider()
        Button("Not a Trip", systemImage: "xmark") {
            if window.tripCard?.subject == .suggestion(suggestion.key) { window.closeTripCard() }
            store.dismiss(suggestion) { window.report($0) }
        }
    }
}

extension WindowState {
    /// Ready for a trip dialog opened from a menu: one about the trip whose
    /// card is open shows in its card; any other, over the window.
    func readyForTripDialog(_ subject: TripCardRequest.Subject) {
        closeCard()
        if tripCard?.subject != subject { tripCard = nil }
        closeTripDialog()
    }
}

extension View {
    /// A trip's delete, asked first: for the window, whose trip menus offer it.
    func confirmsTripDelete(_ model: AppModel) -> some View {
        modifier(ConfirmTripDelete(model: model))
    }
}

private struct ConfirmTripDelete: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        let window = model.window
        let trip = window.deletingTrip.flatMap { model.store.board.trip($0)?.trip }
        content.confirmationDialog(
            "Delete “\(trip?.name ?? "")”?",
            isPresented: Binding(get: { window.deletingTrip != nil }, set: { if !$0 { window.deletingTrip = nil } }),
            presenting: trip
        ) { trip in
            Button("Delete Trip", role: .destructive) {
                if window.openTrip == trip.id { window.closeTripCard() }
                model.store.deleteTrip(trip.id) { window.report($0) }
            }
        } message: { _ in
            Text("Its bookings and list go with it. The events stay on the calendar.")
        }
    }
}
