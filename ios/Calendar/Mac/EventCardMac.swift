import AppKit
import SwiftUI

/// An event, opened, or a new one being made: the phone's card
/// (iPhone/EventCard.swift) on the Mac, beside the applet or hanging off an
/// event in the window. Every row is the thing itself and the way to change
/// it, and there's no Save. An event that's there keeps each change as it's
/// made, so the calendar behind shows it at once: a click (who's going, whose
/// calendar, the drives) straight away, typing and the When page after a
/// pause. A new event is added when the card is put away, however that
/// happens (✕, Escape, Return in the title, a click elsewhere, another event
/// opened). A new event with no title isn't kept, and an existing one
/// emptied keeps its old title.
///
/// What it asks (this one or all of them, stop repeating) it asks in the
/// card itself, so it works the same in a popover and in the menubar panel.
/// Deleting doesn't ask when Undo brings the event back: it goes, and Undo
/// is offered where the card was. When it can't simply come back (it
/// repeats, it's someone else's invite, people outside the family are
/// invited), the trash button turns into the delete itself, in the header. A change to a repeating event's own words or times is the one thing
/// that can't be kept without asking, so it waits, and putting the card away
/// asks first.
struct EventCardMac: View {
    let request: CardRequest
    let me: String?
    /// As tall as what's on it, up to this.
    var maxHeight: CGFloat = 620
    /// Goes up when Escape is pressed outside the card's own fields.
    var escapes = 0
    /// Goes up when whoever holds the card wants to put it away while it has
    /// a question to ask first (see `asksFirst`): the card asks it.
    var leaves = 0
    let report: (String) -> Void
    let close: () -> Void
    /// A new event was added, on this day.
    var added: (Day) -> Void = { _ in }
    /// Whether putting the card away now needs a question answered first (a
    /// repeating event changed: this one or all of them?). Otherwise whoever
    /// holds it can just put it away, and what was changed is kept.
    var asksFirst: (Bool) -> Void = { _ in }
    /// Opens the trip a booking belongs to: where there's a trip card to open
    /// (the window), its "Part of …" line.
    var openTrip: ((UUID) -> Void)?
    /// An event deleted without asking: its Undo, for whoever holds the
    /// card to offer once the card has gone.
    var offerUndo: (UndoOffer) -> Void = { _ in }
    /// Hands whoever holds the card what to do as they put it away from
    /// outside (a click elsewhere, another event opened, the applet put
    /// away): keep what's still to be kept. A popover dismissed by a click
    /// elsewhere can't be counted on to say so itself.
    var onPutAway: (@escaping () -> Void) -> Void = { _ in }

    @Environment(CalendarStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var draft: CardDraft
    /// The event as last read: what the draft is compared with, and sent as
    /// changes to.
    @State private var base: CardDraft
    @State private var asking: Question?
    /// Why a click did nothing.
    @State private var note: String?
    @State private var placing = false
    /// The When page open in the card's place.
    @State private var settingWhen = false
    @State private var placeText = ""
    @State private var placeSession = UUID()
    @State private var suggestions: [PlaceSuggestion] = []
    @State private var search: Task<Void, Never>?
    @State private var lookup: Task<Void, Never>?
    @State private var contentHeight: CGFloat = 300
    /// Put away by the card itself, its changes sent or nothing to send.
    @State private var leaving = false
    /// Typing waiting for a pause before it's sent, and whether the card's
    /// been put away (so what it had is kept once, however that happened).
    @State private var outbox = Outbox()
    /// The window the card is in, to tell a click elsewhere from one on it.
    @State private var host: NSWindow?
    /// Watching for a click elsewhere while the card has a question to ask
    /// before it can be put away.
    @State private var outside: Any?
    @FocusState private var focus: Field?

    private enum Field { case title, place, notes }

    private enum Question { case scope, stop, delete }

    private static let headerHeight: CGFloat = 54

    init(
        request: CardRequest, me: String?, maxHeight: CGFloat = 620, escapes: Int = 0, leaves: Int = 0,
        report: @escaping (String) -> Void, close: @escaping () -> Void, added: @escaping (Day) -> Void = { _ in },
        asksFirst: @escaping (Bool) -> Void = { _ in }, openTrip: ((UUID) -> Void)? = nil,
        offerUndo: @escaping (UndoOffer) -> Void = { _ in },
        onPutAway: @escaping (@escaping () -> Void) -> Void = { _ in }
    ) {
        self.request = request
        self.me = me
        self.maxHeight = maxHeight
        self.escapes = escapes
        self.leaves = leaves
        self.report = report
        self.close = close
        self.added = added
        self.asksFirst = asksFirst
        self.openTrip = openTrip
        self.offerUndo = offerUndo
        self.onPutAway = onPutAway
        _draft = State(initialValue: request.draft)
        _base = State(initialValue: request.draft)
        // Delete… from a right-click: the question is up as it opens.
        _asking = State(initialValue: request.deleting && request.itemID != nil ? .delete : nil)
    }

    // MARK: What it's showing

    private var item: EventItem? { request.itemID.flatMap { store.board.item($0) } }
    private var isNew: Bool { request.itemID == nil }
    /// The trip's zone, when the event was opened on a day away.
    private var zone: TimeZone? { base.event.allDay ? nil : store.board.zone(at: base.event.start) }
    private var clock: Calendar {
        var calendar = Calendar.current
        if let zone { calendar.timeZone = zone }
        return calendar
    }
    private var zoneNote: String? {
        zone.map { CalendarRules.zoneNote($0, home: .current, at: draft.event.start) }
    }
    private var editable: Bool { isNew || item.map { store.board.isEditable($0.event) } == true }
    private var holder: Member? { store.board.member(draft.event.memberEmail) }
    private var titleIsEmpty: Bool { draft.event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var changed: Bool { draft != base }

    /// What putting the card away keeps: the changes, with the old title back
    /// if it was emptied. Nil: nothing to keep (a new event with no title, an
    /// event no longer on the calendar, or no changes).
    private var keeping: CardDraft? {
        if isNew { return titleIsEmpty ? nil : draft }
        guard item != nil, changed else { return nil }
        var kept = draft
        if titleIsEmpty { kept.event.title = base.event.title }
        return kept == base ? nil : kept
    }

    /// How what's kept goes to the calendar: for a repeating event, to this
    /// one or the whole series, or a question that decides it.
    private enum Plan: Equatable {
        case send(series: Bool)
        case ask(Question)
    }

    private var plan: Plan {
        guard let kept = keeping, let event = item?.event, CalendarRules.repeats(event) else { return .send(series: false) }
        if kept.repeats != base.repeats {
            // How it repeats is the whole series' business.
            return kept.repeats == nil ? .ask(.stop) : .send(series: true)
        }
        var fields = kept.event
        fields.memberEmail = base.event.memberEmail
        // Who's invited is asked about too: one Sunday's dinner, or every week's.
        let (invited, uninvited) = kept.guestChanges(from: base)
        let guestsChanged = !invited.isEmpty || !uninvited.isEmpty
        return fields != base.event || guestsChanged ? .ask(.scope) : .send(series: false)
    }

    /// Putting the card away now needs a question answered first.
    private var mustAsk: Bool {
        if case .ask = plan { true } else { false }
    }

    /// Whether the event is, or would be, on a Google calendar: what can
    /// repeat, and what can have others going along.
    private var onGoogle: Bool {
        if let item { return item.event.sourceType == .google }
        return store.isDemo || store.sourceForNewEvent(draft.event.memberEmail) != nil
    }

    private var joinURL: String? { item?.event.joinURL }

    var body: some View {
        if isNew || item != nil {
            card
        } else {
            // Deleted, or gone in a refresh.
            Color.clear.frame(height: 1).onAppear {
                if !leaving, changed { report("“\(base.event.title)” is no longer on the calendar.") }
                close()
            }
        }
    }

    private var card: some View {
        Group {
            if settingWhen {
                WhenPageMac(
                    draft: $draft, clock: clock, zoneNote: zoneNote, canRepeat: onGoogle,
                    repeatChoices: repeatChoices, back: { settingWhen = false }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                main.transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: settingWhen)
        .animation(.snappy(duration: 0.2), value: asking)
        .animation(.snappy(duration: 0.2), value: note)
        .animation(.snappy(duration: 0.2), value: placing)
        .onAppear {
            onPutAway { putAway() }
            if isNew {
                focus = .title
            } else {
                // An event opened to look at: nothing's being typed in yet.
                Task {
                    focus = nil
                    if let window = NSApp.keyWindow, window.firstResponder is NSText { window.makeFirstResponder(nil) }
                }
            }
        }
        .background(WindowReader(window: $host))
        // A click away from the popover puts it away, keeping what was
        // changed, unless there's a question to ask first: then the click
        // asks it.
        .interactiveDismissDisabled(mustAsk)
        .onChange(of: mustAsk, initial: true) { asksFirst(mustAsk) }
        .onChange(of: mustAsk && asking == nil && host != nil, initial: true) { _, watch in watchOutside(watch) }
        .onChange(of: draft) { keepAsYouGo() }
        .onDisappear {
            asksFirst(false)
            watchOutside(false)
            putAway()
        }
        .onExitCommand { cancel() }
        .onChange(of: escapes) { cancel() }
        // Whoever holds the card is putting it away while it has a question:
        // the question is on the card's own page.
        .onChange(of: leaves) {
            settingWhen = false
            finish()
        }
        // The event read again under the open card: what was changed here
        // stays, the rest follows.
        .onChange(of: item) { _, item in
            guard let item else { return }
            let fresh = store.cardDraft(for: item)
            draft = draft.rebased(from: base, onto: fresh)
            base = fresh
        }
    }

    private var main: some View {
        VStack(spacing: 0) {
            header
            if asking == .delete {
                Text(deleteNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .transition(.opacity)
            } else if let asking {
                question(asking)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    titleRow
                    tripRow
                    divider
                    if editable { whenRows } else if let item { lockedWhen(item.event) }
                    whereRows
                    travelRow
                    familyRows
                    notesRow
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, max(200, maxHeight - Self.headerHeight - (asking == nil ? 0 : asking == .delete ? 36 : 96))))
        }
    }

    // MARK: ✕

    private var header: some View {
        HStack(spacing: 8) {
            GlassCircleButton(symbol: "xmark", label: asking == .delete ? "Don't Delete" : "Close") { cancel() }
            Spacer()
            if asking == .delete {
                deleteButtons
                    .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .trailing)))
            } else {
                if item != nil { flagButton }
                starButton
                if let item, editable {
                    GlassCircleButton(symbol: "trash", label: "Delete") { trash(item) }
                        .foregroundStyle(.red)
                        .accessibilityHint(store.deleteAsks(item.event) ? "Asks before deleting “\(item.event.title)”" : "Deletes “\(item.event.title)”; Undo brings it back")
                        .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.headerHeight)
    }

    /// The trash button: gone at once when Undo can bring it back, else the
    /// delete waits in the header to be clicked again.
    private func trash(_ item: EventItem) {
        if store.deleteAsks(item.event) {
            asking = .delete
        } else {
            delete(series: false)
        }
    }

    /// The delete itself, where the trash button was: red, and for a
    /// repeating event, this one or all of them. ✕, Escape or a click
    /// elsewhere backs out.
    @ViewBuilder
    private var deleteButtons: some View {
        HStack(spacing: 6) {
            if item.map({ CalendarRules.repeats($0.event) }) == true {
                Button("Delete All", role: .destructive) { delete(series: true) }
                    .buttonStyle(.glass)
                    .foregroundStyle(.red)
                Button("Delete This One", role: .destructive) { delete(series: false) }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            } else {
                Button("Delete", systemImage: "trash", role: .destructive) { delete(series: false) }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            }
        }
        .controlSize(.large)
    }

    /// The star (⇧⌘L): an event that's there is starred or unstarred at
    /// once, with nothing to save; a new one is starred when it's added.
    private var starButton: some View {
        let starred = item.map { store.isStarred($0) } ?? draft.starred
        return GlassCircleButton(symbol: starred ? "star.fill" : "star", label: starred ? "Unstar" : "Star") {
            if let item {
                withAnimation(.snappy) { store.toggleStar(item, report: report) }
            } else {
                draft.starred.toggle()
            }
        }
        .foregroundStyle(starred ? AnyShapeStyle(CalendarStyle.olive) : AnyShapeStyle(.primary))
        .keyboardShortcut("l", modifiers: [.command, .shift])
    }

    /// The flag (⇧⌘F), on an event that's there: flagged or unflagged at
    /// once, with nothing to save.
    @ViewBuilder
    private var flagButton: some View {
        if let item, !item.event.isDrive {
            let flagged = store.isFlagged(item)
            GlassCircleButton(
                symbol: flagged ? "exclamationmark.triangle.fill" : "exclamationmark.triangle",
                label: flagged ? "Unflag" : "Flag"
            ) {
                withAnimation(.snappy) { store.toggleFlag(item, report: report) }
            }
            .foregroundStyle(flagged ? AnyShapeStyle(CalendarStyle.amber) : AnyShapeStyle(.primary))
            .keyboardShortcut("f", modifiers: [.command, .shift])
        }
    }

    /// ✕, or Escape: back out of whatever's open in the card, then put it
    /// away, keeping what was changed.
    private func cancel() {
        if settingWhen {
            settingWhen = false
        } else if asking != nil {
            asking = nil
        } else if placing {
            placing = false
        } else {
            finish()
        }
    }

    private func leave() {
        outbox.hold()
        outbox.done = true
        leaving = true
        close()
    }

    /// Put the card away, keeping what was changed: at once, or once the
    /// question it needs is answered.
    private func finish() {
        focus = nil
        switch plan {
        case .ask(let question): asking = question
        case .send(let series): send(series: series)
        }
    }

    /// Keep what was changed and close. The website hears in the background;
    /// whatever it refuses is put back and the calendar says so.
    private func send(series: Bool) {
        outbox.hold()
        if !outbox.done, let kept = keeping {
            save(kept, series: series)
            if isNew { added(Day(kept.event.start)) }
        }
        outbox.done = true
        leave()
    }

    /// Put away from outside: another event opened, the applet put away, a
    /// click elsewhere. What's still to be kept is kept, once.
    private func putAway() {
        guard !leaving, !outbox.done else { return }
        outbox.hold()
        outbox.done = true
        guard let kept = keeping else { return }
        switch plan {
        case .send(let series): save(kept, series: series)
        case .ask: report("Changes to “\(base.event.title)” weren't saved: it repeats, and it wasn't said whether they're for this event or all of them.")
        }
    }

    /// An event that's there keeps each change as it's made. A click goes at
    /// once, taking any typing with it; typing on its own waits for a pause,
    /// and goes then even if the card has been put away meanwhile. Words or
    /// times changed on a repeating event wait for the card to be put away,
    /// which asks whether they're for this one or all of them; so does an
    /// emptied title, which may be about to be typed over.
    private func keepAsYouGo() {
        guard !isNew, item != nil, !leaving, !outbox.done else { return }
        outbox.hold()
        let fieldsGo: Bool? = if case .send(let series) = plan, !titleIsEmpty { series } else { nil }
        // The family's side as clicked, the words and times as they were.
        let clicked = draft.withFields(of: base)
        if clicked != base {
            if let series = fieldsGo { save(draft, series: series) } else { save(clicked, series: false) }
        } else if draft != base, let series = fieldsGo {
            // Read now: the card may be gone by the time the pause is over.
            let change = saveFor(draft, series: series)
            let (store, report) = (store, report)
            outbox.typing = Task {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                store.save(change, report: report)
                base = base.withFields(of: change.after)
            }
        }
    }

    /// Send `kept`: what it changes from the event as last kept.
    private func save(_ kept: CardDraft, series: Bool) {
        let change = saveFor(kept, series: series)
        guard isNew || change.after != change.before else { return }
        store.save(change, report: report)
        if !isNew { base = change.after }
    }

    private func saveFor(_ kept: CardDraft, series: Bool) -> CardSave {
        var after = kept
        if titleIsEmpty { after.event.title = base.event.title }
        // Drivers picked for an event that turned out not to need driving to.
        if !needsDrives { after.duties = base.duties }
        return CardSave(event: item?.event, before: base, after: after, series: series)
    }

    /// While the card has a question to ask before it can be put away, a
    /// click anywhere else in the app asks it, and goes no further.
    private func watchOutside(_ watch: Bool) {
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        guard watch, let host else { return }
        outside = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak host] event in
            MainActor.assumeIsolated {
                guard let host, event.window !== host else { return event }
                finish()
                return nil
            }
        }
    }

    /// Delete it (`series`: and every other in its series), offering Undo
    /// when Undo brings it back as it was: not when people from outside the
    /// family would be invited all over again (⌘Z still can).
    private func delete(series: Bool) {
        guard let event = item?.event else { return }
        let quiet = store.board.outsideGuests(event).isEmpty
        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let step = store.delete(event, series: series, report: report)
        leave()
        if let step, quiet {
            let name = title.isEmpty ? "Untitled" : title
            offerUndo(UndoOffer(message: series ? "Deleted “\(name)” and its series" : "Deleted “\(name)”", step: step))
        }
    }

    /// What the card needs answered before it goes on, asked in the card.
    @ViewBuilder
    private func question(_ question: Question) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            switch question {
            case .scope:
                Text("This is a repeating event").font(.callout.weight(.semibold))
                answers {
                    Button("Cancel") { asking = nil }
                    Button("All Events") { send(series: true) }
                    Button("This Event Only") { send(series: false) }.buttonStyle(.borderedProminent)
                }
            case .stop:
                Text("Stop repeating?").font(.callout.weight(.semibold))
                Text("This event stays. The others in the series come off Google Calendar, past ones too.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                answers {
                    Button("Cancel") { asking = nil }
                    Button("Stop Repeating", role: .destructive) { send(series: true) }
                }
            case .delete:
                // Asked in the header (`deleteButtons`).
                EmptyView()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CalendarStyle.card, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(CalendarStyle.line))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func answers(@ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            buttons()
        }
        .controlSize(.regular)
        .tint(CalendarStyle.olive)
    }

    /// Under the delete in the header: why it asked.
    private var deleteNote: String {
        guard let event = item?.event else { return "" }
        let google = event.sourceType == .google
        if let declines = store.board.deletingDeclines(event) { return declines }
        if CalendarRules.repeats(event) {
            return google ? "It repeats. Delete All takes the whole series off Google Calendar, past ones too." : "It repeats. Delete All takes the whole series, past ones too."
        }
        let guests = store.board.outsideGuests(event).count
        if guests > 0 {
            return "Google tells \(guests == 1 ? "its guest" : "its \(guests) guests") from outside the family that it's off."
        }
        return google ? "It comes off Google Calendar, and can't be undone." : "It can't be undone."
    }

    // MARK: Rows

    private var divider: some View {
        Rectangle().fill(CalendarStyle.line).frame(height: 1)
    }

    /// A row: its icon in the column down the left, then what it holds.
    private func row(
        _ symbol: String?, alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder _ content: () -> some View
    ) -> some View {
        HStack(alignment: alignment, spacing: 10) {
            Image(systemName: symbol ?? "circle")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .opacity(symbol == nil ? 0 : 1)
                .frame(width: 20)
                .accessibilityHidden(true)
            content()
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
    }

    private func caption(_ title: String, badge: String? = nil) -> some View {
        HStack {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CalendarStyle.amber)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(CalendarStyle.amber.opacity(0.15), in: .capsule)
            }
        }
    }

    // MARK: What

    private var titleRow: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(CalendarStyle.muted(holder?.color ?? item?.color ?? CalendarRules.familyColor))
                .frame(width: 5)
            VStack(alignment: .leading, spacing: 5) {
                Group {
                    if editable {
                        TextField("Title", text: $draft.event.title, axis: .vertical)
                            .textFieldStyle(.plain)
                            .focused($focus, equals: .title)
                            // Return in the title puts the card away.
                            .onSubmit { finish() }
                    } else {
                        Text(item?.title ?? draft.event.title)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Color.primary)
                .opacity(draft.inviteGoing ?? draft.holderGoing ? 1 : 0.5)
                if item?.conflict == true {
                    HStack(spacing: 6) {
                        ConflictMark()
                        Text("Overlaps").font(.footnote).foregroundStyle(CalendarStyle.amber)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 2)
        .padding(.bottom, 12)
    }

    // MARK: When

    /// When: the times, the day, how it repeats, said in a line or two. A
    /// click turns the card to its When page, where they're all set. On a
    /// day away they're in the trip's time.
    @ViewBuilder
    private var whenRows: some View {
        let event = draft.event
        Button {
            focus = nil
            settingWhen = true
        } label: {
            row("clock", alignment: .top) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !event.allDay {
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Text(CalendarRules.clock(event.start, in: clock))
                                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary).accessibilityLabel("to")
                                Text(CalendarRules.clock(event.end, in: clock))
                                Text(CalendarRules.length(from: event.start, to: event.end)).foregroundStyle(.secondary)
                            }
                            .font(.body.weight(.medium))
                        }
                        Text(event.allDay ? "\(dateText) · All day" : dateText)
                            .font(event.allDay ? .body.weight(.medium) : .body)
                        if let repeatText {
                            Label(repeatText, systemImage: "repeat").font(.callout).foregroundStyle(.secondary)
                        }
                        if !event.allDay, let zoneNote {
                            Text(zoneNote).font(.footnote.weight(.medium)).foregroundStyle(CalendarStyle.accent)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 5)
                }
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .help("Set the date, time, all-day and repeat")
        divider
    }

    /// "Wed, Dec 2", with the day it ends on when that's another one.
    private var dateText: String {
        let event = draft.event
        let style = Date.FormatStyle(timeZone: clock.timeZone).weekday(.abbreviated).month(.abbreviated).day()
        let sameYear = clock.isDate(event.start, equalTo: Date(), toGranularity: .year)
        func words(_ date: Date) -> String { date.formatted(sameYear ? style : style.year()) }
        if Day(event.end, in: clock) != Day(event.start, in: clock) { return "\(words(event.start)) → \(words(event.end))" }
        return words(event.start)
    }

    /// "Every week", "Every week until Dec 31, 2026"; nil when it happens once.
    private var repeatText: String? {
        guard let rule = draft.repeats else { return nil }
        let every = CalendarRules.repeatLabel(rule.every)
        guard let until = rule.until else { return every }
        return "\(every) until \(until.at(minutes: 12 * 60).formatted(.dateTime.month(.abbreviated).day().year()))"
    }

    /// The card's ways of repeating, and the event's own when it's one they
    /// can't say.
    private var repeatChoices: [Repeat.Every] {
        var choices = Repeat.Every.choices
        if let every = draft.repeats?.every, !choices.contains(every) { choices.append(every) }
        return choices
    }

    /// When, for an event that can't be changed here.
    @ViewBuilder
    private func lockedWhen(_ event: CalEvent) -> some View {
        let day = CalendarRules.day(of: event, in: clock)
        row("clock") {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.at(minutes: 12 * 60).formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.body.weight(.medium))
                Text([CalendarRules.timeRange(event, in: clock), event.rrule.map(CalendarRules.repeatText)].compactMap { $0 }.joined(separator: " · "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !event.allDay, let zoneNote {
                    Text(zoneNote).font(.footnote.weight(.medium)).foregroundStyle(CalendarStyle.accent)
                }
                if let arrival = event.teamsnapArrival, arrival < event.start {
                    Text("Arrive by \(CalendarRules.clock(arrival, in: clock))")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(CalendarStyle.accent)
                }
                if let opponent = event.teamsnapOpponent {
                    Text("vs. \(opponent)").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        divider
    }

    // MARK: Where

    /// Where: with none, a click starts a search. With one, a click opens
    /// Maps, since where it is gets looked up far more than changed; changing
    /// it is under the ⋯.
    @ViewBuilder
    private var whereRows: some View {
        let location = draft.event.location.trimmingCharacters(in: .whitespacesAndNewlines)
        let somewhere = CalendarRules.isPlace(location)
        let place = somewhere || joinURL == nil ? CalendarRules.placeText(location) : nil
        if let joinURL {
            row("video") {
                Button("Join \(CalendarRules.joinName(joinURL))") {
                    if let url = URL(string: joinURL) { openURL(url) }
                }
                .buttonStyle(.plain)
                .foregroundStyle(CalendarStyle.accent)
                Spacer(minLength: 0)
                Button {
                    copy(joinURL)
                } label: {
                    Image(systemName: "doc.on.doc").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Copy link")
            }
            divider
        }
        if placing {
            placeSearch
            divider
        } else if editable, place == nil {
            Button {
                startPlacing()
            } label: {
                row("mappin.and.ellipse") {
                    Text("Location").foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            divider
        } else if let place {
            row("mappin.and.ellipse") {
                if somewhere {
                    Button {
                        var maps = URLComponents(string: "https://maps.apple.com/")!
                        maps.queryItems = [URLQueryItem(name: "q", value: place)]
                        if let url = maps.url { openURL(url) }
                    } label: {
                        placeLabel(place)
                    }
                    .buttonStyle(.plain)
                    .help("Open in Maps")
                } else {
                    Text(place).frame(maxWidth: .infinity, alignment: .leading)
                }
                if editable {
                    Menu {
                        Button("Change", systemImage: "pencil") { startPlacing() }
                        Button("Copy Address", systemImage: "doc.on.doc") { copy(place) }
                        Button("Remove", systemImage: "trash", role: .destructive) { setPlace("", from: nil) }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 24, height: 18).contentShape(.rect)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("Location options")
                }
            }
            divider
        }
    }

    /// How long it takes to get there and back, and a menu to set it by
    /// hand: at once, as the star is, not with the card's ✓.
    @ViewBuilder
    private var travelRow: some View {
        if let item, !isNew, !placing, store.showTravel, Travel.applies(store.board.opened(item).event) {
            let time = store.travelTime(item)
            row("car") {
                Menu {
                    TravelChoices(item: item, report: report)
                } label: {
                    HStack(spacing: 4) {
                        Text(TravelWords.summary(auto: time.auto, set: time.set, atHome: time.atHome, oneWay: time.oneWay))
                            .foregroundStyle(time.set == nil && time.auto == nil ? .secondary : .primary)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Travel time: the drive there and back, drawn either side of the event")
            }
            divider
        }
    }

    /// A place on two lines: its name, then the rest of its address.
    private func placeLabel(_ location: String) -> some View {
        let parts = CalendarRules.placeParts(location)
        return VStack(alignment: .leading, spacing: 1) {
            Text(parts.name).foregroundStyle(CalendarStyle.accent)
            if let rest = parts.rest {
                Text(rest).font(.callout).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    /// The field to type a place in, with the family's own places and what
    /// the website finds under it. Return keeps the words as typed.
    private var placeSearch: some View {
        let query = placeText.trimmingCharacters(in: .whitespaces)
        let recents = CalendarRules.recentPlaces(Array(store.board.rows.values))
        let own = query.isEmpty ? Array(recents.prefix(5)) : Array(CalendarRules.matching(recents, query).prefix(3))
        let listed = Set(own.map { $0.lowercased() })
        let found = query.isEmpty ? [] : suggestions.filter { !listed.contains($0.location.lowercased()) }.prefix(5)
        return row("mappin.and.ellipse", alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Search for a place", text: $placeText)
                    .textFieldStyle(.plain)
                    .focused($focus, equals: .place)
                    .onSubmit {
                        setPlace(query, from: nil)
                        placing = false
                    }
                    .onChange(of: placeText) { lookUp(query: placeText.trimmingCharacters(in: .whitespaces)) }
                ForEach(own, id: \.self) { place in
                    placeRow(CalendarRules.placeParts(place).name, CalendarRules.placeParts(place).rest, symbol: "clock.arrow.circlepath") {
                        setPlace(place, from: nil)
                        placing = false
                    }
                }
                ForEach(Array(found)) { suggestion in
                    placeRow(suggestion.label, suggestion.secondary, symbol: "mappin") {
                        setPlace(suggestion.location, from: suggestion)
                        placing = false
                    }
                }
            }
        }
    }

    private func placeRow(_ name: String, _ rest: String?, symbol: String, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.caption).foregroundStyle(.tertiary).frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(.callout).lineLimit(1)
                    if let rest { Text(rest).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func startPlacing() {
        placeText = CalendarRules.placeText(draft.event.location.trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
        placeSession = UUID()
        suggestions = []
        placing = true
        focus = .place
    }

    /// What the website finds for what's typed, once the typing pauses.
    private func lookUp(query: String) {
        search?.cancel()
        guard query.count >= 2 else {
            suggestions = []
            return
        }
        let session = placeSession
        search = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let found = await store.places(query, session: session)
            if !Task.isCancelled { suggestions = found }
        }
    }

    /// The place chosen. A suggestion comes without its street number or
    /// zip, so it's shown as it is at once and swapped for the full address
    /// when that arrives, unless the location has moved on.
    private func setPlace(_ location: String, from place: PlaceSuggestion?) {
        lookup?.cancel()
        // A call's link that was written in the location goes to the notes
        // rather than away with it, where it's still found to join by.
        let had = draft.event.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if let joinURL, CalendarRules.placeText(had) != had, !draft.event.notes.contains(joinURL) {
            draft.event.notes = draft.event.notes.isEmpty ? joinURL : draft.event.notes + "\n\n" + joinURL
        }
        draft.event.location = location
        guard let place else { return }
        let session = placeSession
        lookup = Task {
            guard let full = await store.fullAddress(of: place, session: session), !Task.isCancelled else { return }
            if draft.event.location == location { draft.event.location = full }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: The family's rows

    /// The faces in "Who's going": the family. Nobody on a drive block.
    private var roster: [Member] {
        item?.event.isDrive == true ? [] : store.board.members
    }

    private var answersTeamsnap: Bool { draft.rsvp != nil }

    private var holderCanSitOut: Bool {
        !isNew && !answersTeamsnap && holder?.role == .kid
    }

    /// Whether drop-off and pick-up apply to the event as drafted: a kid's
    /// timed event away from home, in person.
    private var needsDrives: Bool {
        let location = draft.event.location.trimmingCharacters(in: .whitespacesAndNewlines)
        return draft.holderGoing && !draft.event.allDay && item?.event.isDrive != true && holder?.role == .kid
            && !CalendarRules.isHome(location.isEmpty ? nil : location, homeAddress: store.board.logistics.homeAddress)
            && !CalendarRules.isRemote(location: location, joinURL: joinURL)
            && !store.board.parents.isEmpty
    }

    /// Whether people from outside the family can be invited: the family's
    /// own event on Google (or one that will be), with whoever's it is going.
    private var canInvite: Bool {
        guard draft.holderGoing, item?.event.isDrive != true else { return false }
        if let item { return store.board.invitesOutsiders(item.event) }
        return onGoogle
    }

    /// The organizer of an invite someone outside the family sent; nil on
    /// the family's own events.
    private var outsideOrganizer: String? {
        item.flatMap { CalendarRules.outsideOrganizer($0.event, family: store.board.family)?.email }
    }

    /// Under the faces once whoever's calendar it's on is taken off someone
    /// else's invite: what saving does.
    private var declining: String? {
        guard draft.inviteGoing == false, let event = item?.event, let holder else { return nil }
        if CalendarRules.ownerDeclined(event) { return "\(holder.firstName) declined this invite." }
        let from = CalendarRules.outsideOrganizer(event, family: store.board.family).map { "\($0.firstName)'s" } ?? "the"
        let which = CalendarRules.repeats(event) ? ", for this one only" : ""
        return "Declines \(from) invite for \(holder.firstName)\(which)."
    }

    /// On someone else's event, the people already invited: only its
    /// organizer can take them off.
    private var lockedGuests: Set<String> {
        guard let item, outsideOrganizer != nil else { return [] }
        return Set(store.board.outsideGuests(item.event).map { $0.email.lowercased() })
    }

    /// Whose calendar Google sends the invite from: whoever's event it is.
    private var sender: String {
        guard let holder, holder.email != me else { return "your calendar" }
        return "\(holder.firstName)'s calendar"
    }

    private func canHold(_ member: Member) -> Bool {
        guard editable, member.email != draft.event.memberEmail else { return false }
        guard let event = item?.event else { return true }
        // Someone else's invite stays where it was sent.
        guard !CalendarRules.isOutsideInvite(event, family: store.board.family) else { return false }
        return event.sourceType == .manual || member.primaryCalendarID != nil
    }

    @ViewBuilder
    private var familyRows: some View {
        let roster = roster
        if answersTeamsnap || !roster.isEmpty || needsDrives {
            if answersTeamsnap {
                row("checkmark.circle", alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        caption("Attendance", badge: draft.rsvp == .noReply ? "Needs RSVP" : nil)
                        Picker("RSVP", selection: Binding(
                            get: { draft.rsvp ?? .noReply },
                            set: { answer in
                                draft.rsvp = answer
                                draft.holderGoing = answer != .notGoing
                            }
                        )) {
                            Text("Going").tag(TeamsnapRsvp.going)
                            Text("Maybe").tag(TeamsnapRsvp.maybe)
                            Text("Not going").tag(TeamsnapRsvp.notGoing)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            }
            if !roster.isEmpty {
                row("person.2", alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        caption("Who's going")
                        HStack(spacing: 10) {
                            ForEach(roster) { member in face(member) }
                        }
                        GuestsRow(
                            guests: $draft.guests, canInvite: canInvite, organizer: outsideOrganizer, locked: lockedGuests,
                            sender: sender,
                            family: store.board.members,
                            pastGuests: { CalendarRules.pastGuests(Array(store.board.rows.values), family: store.board.family) }
                        )
                        if !draft.holderGoing, let holder {
                            Text("\(holder.firstName) isn't going, so it's off everyone's calendar.")
                                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        if let declining {
                            Text(declining)
                                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        if let note {
                            Text(note)
                                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                .transition(.opacity)
                        }
                    }
                }
            }
            if needsDrives {
                ForEach(DutyKind.allCases, id: \.self) { duty in
                    driveRow(duty)
                }
                if let warning = unconnected {
                    row(nil) { Text(warning).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
            divider
        }
    }

    /// One face in "Who's going". A click is going or not; whoever's calendar
    /// it's on wears the calendar badge, and a right-click on anyone else's
    /// face offers to move it to theirs.
    @ViewBuilder
    private func face(_ member: Member) -> some View {
        let holds = member.email == draft.event.memberEmail
        // With the kid whose event it is not going, nobody is.
        let going = holds ? draft.inviteGoing ?? draft.holderGoing : draft.holderGoing && draft.going.contains(member.email)
        Button {
            note = nil
            if holds {
                toggleHolder(member)
            } else if onGoogle || item?.event.sourceType != .manual {
                setGoing(member.email, !going)
            } else {
                note = "It's only in Family HQ, not on a Google calendar, so nobody can be added to it."
            }
        } label: {
            PersonChoice(member: member, name: member.firstName, color: member.color, selected: going, holder: holds)
        }
        .buttonStyle(.plain)
        .disabled(!holds && !draft.holderGoing)
        .accessibilityLabel("\(member.firstName), \(going ? "going" : "not going")\(holds ? ", on their calendar" : "")")
        .contextMenu {
            if canHold(member) {
                Button("Move to \(member.firstName)'s Calendar", systemImage: "calendar") { move(to: member) }
            }
        }
    }

    private func setGoing(_ email: String, _ going: Bool) {
        var list = Set(draft.going)
        if going { list.insert(email) } else { list.remove(email) }
        draft.going = store.board.members.map(\.email).filter(list.contains)
    }

    private func toggleHolder(_ holder: Member) {
        if answersTeamsnap {
            draft.rsvp = draft.holderGoing ? .notGoing : .going
            draft.holderGoing.toggle()
        } else if holderCanSitOut {
            draft.holderGoing.toggle()
        } else if let going = draft.inviteGoing {
            draft.inviteGoing = !going
        } else if store.board.members.contains(where: canHold) {
            note = "It's on \(holder.firstName)'s calendar, so \(holder.firstName) counts as going. To take \(holder.firstName) off it, right-click someone else's face and move it to theirs."
        } else {
            note = "It's \(holder.firstName)'s event, so \(holder.firstName) counts as going."
        }
    }

    /// Onto someone else's calendar. Whoever had it stays on as going.
    private func move(to member: Member) {
        note = nil
        let previous = draft.event.memberEmail
        draft.event.memberEmail = member.email
        draft.holderGoing = true
        let going = Set(CalendarRules.goingAfterMove(draft.going, from: previous, to: member.email))
        draft.going = onGoogle || item != nil ? store.board.members.map(\.email).filter(going.contains) : []
        // Only a Google calendar holds a repeating event.
        if !onGoogle { draft.repeats = nil }
    }

    private func driveRow(_ duty: DutyKind) -> some View {
        let current = draft.duties[duty]
        func choose(_ state: DutyState) {
            // Clicking the one that's chosen clears it.
            draft.duties[duty] = current == state ? nil : state
        }
        return row("car", alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                caption(duty.label)
                HStack(spacing: 10) {
                    ForEach(store.board.parents) { parent in
                        Button { choose(.parent(parent.email)) } label: {
                            PersonChoice(member: parent, name: parent.firstName, color: parent.color, selected: current?.assignee == parent.email)
                        }
                    }
                    ForEach(CalendarRules.caregivers, id: \.self) { name in
                        Button { choose(.caregiver(name)) } label: {
                            PersonChoice(member: nil, name: name, color: CalendarRules.caregiverColor, selected: current?.caregiver == name)
                        }
                    }
                    Button { choose(.notNeeded) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "minus")
                                .font(.caption.weight(.bold))
                                .frame(width: 30, height: 30)
                                .background(Color.primary.opacity(current?.isNa == true ? 0.16 : 0.06), in: .circle)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(current?.isNa == true ? 0.7 : 0), lineWidth: 2))
                                .padding(3)
                            Text("Not needed").font(.caption2).foregroundStyle(.secondary)
                        }
                        .opacity(current == nil || current?.isNa == true ? 1 : 0.45)
                    }
                }
                .buttonStyle(.plain)
                weeklyLine(duty)
            }
        }
    }

    /// The event as saved, when this drive can repeat every week on it: a
    /// day of a repeating event, still on the same calendar.
    private var weeklyEvent: CalEvent? {
        guard let event = item?.event, WeeklyDuties.canRepeat(event), draft.repeats != nil,
              draft.event.memberEmail == event.memberEmail else { return nil }
        return event
    }

    /// Under a drive on a repeating event: whether the day follows the
    /// weekly choice, and the links that make, stop or go back to it. They
    /// save straight away, apart from the card.
    @ViewBuilder
    private func weeklyLine(_ duty: DutyKind) -> some View {
        if let event = weeklyEvent {
            let current = draft.duties[duty]
            let weekly = store.weeklyDuties(for: event)[duty]
            let day = WeeklyDuties.name(WeeklyDuties.weekday(of: event.start))
            HStack(spacing: 8) {
                switch WeeklyDuties.standing(shown: current, weekly: weekly, repeats: true) {
                case .none:
                    EmptyView()
                case .unset:
                    if let current {
                        weeklyLink("Every \(day)") { makeWeekly(duty, current, on: event) }
                    }
                case .following:
                    Label("Every \(day)", systemImage: "repeat").foregroundStyle(.secondary)
                    weeklyLink("Stop") {
                        // This day keeps what it shows, as its own, saved
                        // now like any click (the weekly choice is gone
                        // from the store by then, so it isn't sent as null).
                        store.setWeekly(duty, to: nil, on: event, report: report)
                        base.duties[duty] = nil
                        save(draft.withFields(of: base), series: false)
                    }
                case .differs(let weekly):
                    Text("Just this \(day) · every \(day) is \(dutyName(weekly))").foregroundStyle(.secondary)
                    weeklyLink("Back to every \(day)") { draft.duties[duty] = weekly }
                    if let current {
                        weeklyLink("Make it every \(day)") { makeWeekly(duty, current, on: event) }
                    }
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func weeklyLink(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .foregroundStyle(CalendarStyle.accent)
    }

    private func makeWeekly(_ duty: DutyKind, _ state: DutyState, on event: CalEvent) {
        store.setWeekly(duty, to: state, on: event, report: report)
        // Already said: putting the card away needn't send this day again.
        base.duties[duty] = state
    }

    /// "Jenny", "Marina", "not needed" for a drive's state.
    private func dutyName(_ state: DutyState) -> String {
        if state.isNa { return "not needed" }
        if let caregiver = state.caregiver { return caregiver }
        if let email = state.assignee, let parent = store.board.member(email) { return parent.firstName }
        return "someone else"
    }

    /// A parent given a drive whose Google calendar isn't connected: the
    /// drive shows here but can't reach their real calendar.
    private var unconnected: String? {
        let names = store.board.parents
            .filter { parent in parent.primaryCalendarID == nil && draft.duties.values.contains { $0.assignee == parent.email } }
            .map(\.firstName)
        guard !names.isEmpty else { return nil }
        return "\(names.joined(separator: " and ")) \(names.count == 1 ? "has" : "have") no Google calendar connected, so the drive shows here but won't reach their own calendar yet."
    }

    // MARK: Notes, and where it's from

    @ViewBuilder
    private var notesRow: some View {
        let notes = draft.event.notes
        if editable {
            row("text.alignleft", alignment: .top) {
                TextField("Notes", text: $draft.event.notes, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(2...12)
                    .focused($focus, equals: .notes)
            }
        } else if !notes.isEmpty {
            row("text.alignleft", alignment: .top) {
                Text(Self.linked(notes))
                    .tint(CalendarStyle.accent)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Notes with their web addresses made into links.
    private static func linked(_ text: String) -> AttributedString {
        var out = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return out }
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = match.url, let found = Range(match.range, in: text), let range = Range(found, in: out) else { continue }
            out[range].link = url
            out[range].underlineStyle = .single
        }
        return out
    }

    /// The trip this event is a booking of: a flight, a stay.
    private var trip: TripView? {
        guard let item else { return nil }
        return store.board.trips.first { view in
            view.trip.pieces.contains { p in
                p.eventID == item.id || (p.eventGoogleID != nil && p.eventGoogleID == item.event.googleEventID)
            }
        }
    }

    /// "Part of Costa Rica ›", to the trip's card.
    @ViewBuilder
    private var tripRow: some View {
        if let openTrip, let trip, !isNew {
            Button {
                // Opening the trip puts the card away, keeping what was
                // changed; a question about that comes first.
                if case .ask(let question) = plan { asking = question; return }
                openTrip(trip.id)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "suitcase.fill").font(.system(size: 11)).foregroundStyle(CalendarStyle.olive)
                    Text("Part of \(trip.trip.name)").font(.system(size: 12.5, weight: .medium))
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                }
                .padding(.leading, 15)
                .padding(.bottom, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(CalendarStyle.accent)
            .help("Open \(trip.trip.name)")
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let item {
            let from = item.sourceName ?? (editable ? nil : item.isTeamsnap ? "TeamSnap" : "a subscribed calendar")
            if let from {
                divider
                Label(editable ? from : "From \(from)", systemImage: item.isTeamsnap ? "baseball" : "calendar")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 10)
            }
        }
    }
}

/// Someone to pick: their face, ringed in their colour when chosen, faded
/// when not. `holder` adds the calendar badge: the event is on their calendar.
struct PersonChoice: View {
    let member: Member?
    let name: String
    let color: String
    let selected: Bool
    var holder = false

    var body: some View {
        VStack(spacing: 3) {
            Group {
                if let member {
                    Avatar(member: member, size: 30)
                } else {
                    Text(String(name.prefix(1)))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(CalendarStyle.muted(color), in: .circle)
                }
            }
            .padding(3)
            .overlay(Circle().strokeBorder(CalendarStyle.muted(color).opacity(selected ? 1 : 0), lineWidth: 2))
            .overlay(alignment: .bottomTrailing) {
                if holder {
                    Image(systemName: "calendar")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 15, height: 15)
                        .background(CalendarStyle.muted(color), in: .circle)
                        .overlay(Circle().strokeBorder(CalendarStyle.ground, lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }
            }
            Text(name)
                .font(.caption2.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
                .lineLimit(1)
        }
        .opacity(selected ? 1 : 0.45)
        .animation(.snappy, value: selected)
        .animation(.snappy, value: holder)
        .contentShape(.rect)
    }
}

/// The window a view is in, once it's in one.
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView { Probe(found: { window = $0 }) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        let found: (NSWindow?) -> Void

        init(found: @escaping (NSWindow?) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let window = window
            Task { @MainActor in found(window) }
        }
    }
}

/// What an open card has yet to send.
@MainActor
private final class Outbox {
    /// Typing, sent after a pause.
    var typing: Task<Void, Never>?
    /// The card's been put away and what it had is kept: nothing more goes.
    var done = false

    /// Typing still waiting isn't sent on its own: it's going with
    /// something else, or not at all.
    func hold() {
        typing?.cancel()
        typing = nil
    }
}

private extension CardDraft {
    /// This draft with `other`'s words and times, and how it repeats; whose
    /// calendar it's on, who's going and the drives stay this draft's.
    func withFields(of other: CardDraft) -> CardDraft {
        var out = self
        out.event = other.event
        out.event.memberEmail = event.memberEmail
        out.repeats = other.repeats
        return out
    }
}
