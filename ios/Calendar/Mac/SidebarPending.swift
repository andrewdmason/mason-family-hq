import SwiftUI

// The sidebar's two to-do lists, under the month: what's waiting for your
// answer (Google invites, the kids' TeamSnap RSVPs, and the trips the
// calendar suggests), and the clashes on your calendar and the kids'. Each
// list is gone when there's nothing in it. Answering takes a row away;
// clicking a row opens the event's card (or the suggestion's) off it. A
// clash is one click, to its day on the calendar, where it's sorted out.
// An event you flagged (Shared/Flags.swift) is in Conflicts too, however
// far ahead, until you unflag it or it's over.

/// "Thu, Nov 26 · 5:30 – 6:30pm": when, for a row.
private func when(_ item: EventItem) -> String {
    let date = MacStyle.shortDate(item.day)
    return item.event.allDay ? date : "\(date) · \(CalendarRules.timeRange(item.event, in: item.calendar()))"
}

private func pendingAnchor(_ item: EventItem) -> String { "pending.\(item.id.uuidString)" }

/// "Weekly on Tue · 10:30 AM – 11:30 AM": how a repeating invite repeats,
/// for its one row; "Repeats from Tue, Dec 15 · …" when the rule isn't known.
private func repeating(_ item: EventItem) -> String {
    let how = item.event.rrule.map(CalendarRules.repeatText) ?? "Repeats from \(MacStyle.shortDate(item.day))"
    return item.event.allDay ? how : "\(how) · \(CalendarRules.timeRange(item.event, in: item.calendar()))"
}

struct SidebarAwaiting: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        if let me = model.me {
            let entries = Self.entries(store.board, me: me)
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    PendingHeading(text: "Needs a response", count: entries.count)
                    ForEach(entries) { entry in
                        switch entry {
                        case .answer(let item): AwaitingRow(item: item, me: me)
                        case .suggestion(let s): SuggestionAwaitingRow(suggestion: s)
                        }
                    }
                }
            }
        }
    }

    /// An invite or RSVP to answer, or a trip the calendar suggests.
    private enum Entry: Identifiable {
        case answer(EventItem)
        case suggestion(TripSuggestion)

        var id: String {
            switch self {
            case .answer(let item): item.id.uuidString
            case .suggestion(let s): s.key
            }
        }

        var day: Day {
            switch self {
            case .answer(let item): item.day
            case .suggestion(let s): s.start
            }
        }
    }

    /// Earliest first; on one day, the answers before the suggestions.
    private static func entries(_ board: Board, me: String) -> [Entry] {
        let answers = board.awaitingAnswer(me: me).map(Entry.answer)
        let suggestions = board.suggestions.map(Entry.suggestion)
        return (answers + suggestions).enumerated()
            .sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }
            .map(\.element)
    }
}

/// A trip the calendar thinks is there ("Kona?" beside an empty suitcase):
/// when, why, and the yes or no under it. The row opens the suggestion's card
/// off itself; Make Trip opens the new trip's form, and the trip it makes is
/// starred for whoever's going.
private struct SuggestionAwaitingRow: View {
    let suggestion: TripSuggestion
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var hover = false

    var body: some View {
        let s = suggestion
        let window = model.window
        let subject = TripCardRequest.Subject.suggestion(s.key)
        let anchor = TripAnchor.row(subject)
        let selected = window.tripCard?.subject == subject
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "suitcase")
                    .font(.system(size: 13))
                    .foregroundStyle(CalendarStyle.accent)
                    .frame(width: 22)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(s.name)?").font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                    Text(TripFormat.dates(s.start, s.end)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    Text("Suggested trip").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
            .onTapGesture { open(subject, anchor) }
            .tripCard(anchor, edge: .trailing)
            .contextMenu { SuggestionMenu(suggestion: s, anchor: anchor) }
            .help(s.reason)
            HStack(spacing: 6) {
                Button("Make Trip") {
                    window.readyForTripDialog(subject)
                    window.newTrip = s.trip.withSuggestion(s)
                }
                .controlSize(.small)
                .buttonStyle(.glassProminent)
                .tint(CalendarStyle.olive)
                Button("Not a Trip") {
                    withAnimation(.snappy) {
                        if window.tripCard?.subject == subject { window.closeTripCard() }
                        store.dismiss(s) { window.report($0) }
                    }
                }
                .controlSize(.small)
                .buttonStyle(.glass)
            }
            .padding(.leading, 30)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.16) : hover ? Color.primary.opacity(0.05) : .clear)
        }
        .onHover { hover = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
    }

    /// To its first day, with its card open off the row; a second click puts it away.
    private func open(_ subject: TripCardRequest.Subject, _ anchor: String) {
        let window = model.window
        if window.tripCard?.subject == subject {
            window.closeTripCard()
            return
        }
        withAnimation(.snappy) { window.day = suggestion.start }
        window.openTripCard(subject, anchor: anchor)
    }
}

private struct AwaitingRow: View {
    let item: EventItem
    let me: String
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    @State private var hover = false

    var body: some View {
        let e = item.event
        let teamsnap = store.board.hasRsvp(e)
        // A repeating invite is one row, answered for the whole series.
        let series = !teamsnap && Board.isSeriesInvite(e, me: me)
        // An invite shows who sent it; a TeamSnap event, whose it is.
        let face = teamsnap ? e.memberEmail : (e.organizerEmail ?? e.memberEmail)
        let window = model.window
        let anchor = pendingAnchor(item)
        let selected = window.card?.itemID == item.id && window.cardAnchor == anchor
        VStack(alignment: .leading, spacing: 6) {
            // The row opens the event's card off itself, as a trip's row does.
            HStack(alignment: .top, spacing: 8) {
                Avatar(member: store.board.member(face), size: 22).padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                    if series {
                        Label(repeating(item), systemImage: "repeat")
                            .labelStyle(RepeatLabel())
                            .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    } else {
                        Text(when(item)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(from(teamsnap: teamsnap)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
            .onTapGesture { open(anchor) }
            .popover(item: Binding(
                get: { window.cardAnchor == anchor ? window.card : nil },
                set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
            ), arrowEdge: .trailing) { card in
                EventPopover(request: card)
            }
            .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
            HStack(spacing: 6) {
                if teamsnap {
                    answer("Going", prominent: true) { store.rsvp(item, .going, report: model.window.report) }
                    answer("Maybe") { store.rsvp(item, .maybe, report: model.window.report) }
                    answer("Not Going") { store.rsvp(item, .notGoing, report: model.window.report) }
                } else {
                    answer("Accept", prominent: true) { store.answer(item, .accepted, series: series, report: model.window.report) }
                    answer("Maybe") { store.answer(item, .tentative, series: series, report: model.window.report) }
                    answer("Decline") { store.answer(item, .declined, series: series, report: model.window.report) }
                }
            }
            .help(series ? "Answers every occurrence" : "")
            .padding(.leading, 30)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.16) : hover ? Color.primary.opacity(0.05) : .clear)
        }
        .onHover { hover = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
    }

    /// To its day, with its card open off the row; a second click puts it away.
    private func open(_ anchor: String) {
        let window = model.window
        if window.card?.itemID == item.id, window.cardAnchor == anchor {
            window.closeCard()
            return
        }
        withAnimation(.snappy) { window.day = item.day }
        window.open(item, anchor: anchor, in: store)
    }

    /// "From Jenny", "From oscar@school.org", "TeamSnap · Oscar".
    private func from(teamsnap: Bool) -> String {
        let board = store.board
        if teamsnap {
            let kid = board.member(item.event.memberEmail)?.firstName ?? ""
            return item.sourceName.map { "\($0) · \(kid)" } ?? "TeamSnap · \(kid)"
        }
        guard let organizer = item.event.organizerEmail else { return "" }
        let name = board.member(organizer)?.firstName
            ?? item.event.guests?.first { $0.email.caseInsensitiveCompare(organizer) == .orderedSame }?.displayName
            ?? organizer
        return "From \(name)"
    }

    /// An answer, in glass as the app's other choices are: the yes in olive.
    @ViewBuilder
    private func answer(_ label: String, prominent: Bool = false, _ action: @escaping () -> Void) -> some View {
        let button = Button(label) { withAnimation(.snappy) { action() } }.controlSize(.small)
        if prominent {
            button.buttonStyle(.glassProminent).tint(CalendarStyle.olive)
        } else {
            button.buttonStyle(.glass)
        }
    }
}

struct SidebarConflicts: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        if let me = model.me {
            let entries = store.board.conflictList(me: me)
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    PendingHeading(text: "Conflicts", count: entries.count)
                    ForEach(entries) { entry in
                        switch entry {
                        case .clash(let clash): ConflictRow(clash: clash)
                        case .flag(let item): FlaggedRow(item: item)
                        }
                    }
                }
            }
        }
    }
}

/// One clash, as one thing to click: whose, the two titles, and when. A
/// click takes the window to that day with the clash in view, to sort out
/// on the calendar; a right-click can keep both.
private struct ConflictRow: View {
    let clash: PendingConflict
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var hover = false

    var body: some View {
        let (a, b) = (clash.a, clash.b)
        Button(action: go) {
            HStack(alignment: .top, spacing: 8) {
                Avatar(member: store.board.member(clash.pair.member), size: 22).padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    // "CrossFit & Dentist", the & quieter, over two lines at most.
                    (Text(a.title) + Text(" & ").foregroundStyle(.secondary) + Text(b.title))
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 5) {
                        if clash.tight != nil {
                            Text("Tight")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(CalendarStyle.amber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(CalendarStyle.amber.opacity(0.15), in: .capsule)
                        }
                        Text(overlap).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hover ? Color.primary.opacity(0.05) : .clear)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu {
            Button("Show on the Calendar", systemImage: "calendar") { go() }
            let away = model.window.eventMenuAway(model: model)
            Button("Open “\(a.title)”", systemImage: "arrow.up.forward.app") { away.open(a, false) }
            Button("Open “\(b.title)”", systemImage: "arrow.up.forward.app") { away.open(b, false) }
            Divider()
            Button("Keep Both", systemImage: "checkmark.circle") {
                withAnimation(.snappy) { store.keep(clash.pair, report: model.window.report) }
            }
        }
        .accessibilityLabel("\(clash.tight == nil ? "Conflict" : "Tight"): \(a.title) and \(b.title), \(overlap)")
        .help(clash.tight.map { "\(Travel.length($0.drive)) drive from “\(a.title)” to “\(b.title)”, with \($0.gap) min between them" } ?? "")
    }

    /// "Thu, Dec 10 · 5:30 – 6pm": the day, and the time the two share. A
    /// Tight one: the day, the drive and the time there is for it, "Wed,
    /// Dec 2 · 22 min drive, 15 min".
    private var overlap: String {
        if let tight = clash.tight {
            return "\(MacStyle.shortDate(clash.b.day)) · \(Travel.length(tight.drive)) drive, \(tight.gap) min"
        }
        let calendar = clash.a.calendar()
        let from = max(clash.a.event.start, clash.b.event.start)
        let ends = [clash.a.event, clash.b.event].map { $0.end ?? $0.start.addingTimeInterval(2 * 3600) }
        let to = min(ends[0], ends[1])
        let date = MacStyle.shortDate(clash.a.day)
        return "\(date) · \(MacStyle.compactClock(from, in: calendar)) – \(MacStyle.compactClock(to, in: calendar))"
    }

    /// To the day, scrolled to where they overlap (a Tight one's: where the
    /// first ends).
    private func go() {
        let window = model.window
        window.closeCard()
        window.closeTripCard()
        let calendar = clash.a.calendar()
        let from = clash.tight != nil ? (clash.a.event.end ?? clash.a.event.start) : max(clash.a.event.start, clash.b.event.start)
        withAnimation(.snappy) { window.day = clash.a.day }
        window.reveal = CalendarRules.minutes(from, in: calendar) / 60
    }
}

/// An event you flagged: the ⚠️, its title, and when, with the face of
/// whoever's it is when it isn't yours. A click goes to its day with its
/// card open off the row; its right-click menu is the event's, Unflag in it.
private struct FlaggedRow: View {
    let item: EventItem
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var hover = false

    var body: some View {
        let window = model.window
        let anchor = "flagged.\(item.id.uuidString)"
        let selected = window.card?.itemID == item.id && window.cardAnchor == anchor
        let mine = item.event.memberEmail == model.me
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CalendarStyle.amber)
                .frame(width: 22, height: 22)
                .background(CalendarStyle.amber.opacity(0.15), in: .circle)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                Text(when(item)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if !mine {
                Avatar(member: store.board.member(item.event.memberEmail), size: 16)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.16) : hover ? Color.primary.opacity(0.05) : .clear)
        }
        .contentShape(.rect)
        .onHover { hover = $0 }
        .onTapGesture { open(anchor) }
        .popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), arrowEdge: .trailing) { card in
            EventPopover(request: card)
        }
        .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
        .help(mine ? item.title : "\(store.board.member(item.event.memberEmail)?.firstName ?? ""): \(item.title)")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Flagged: \(item.title), \(when(item))")
        .accessibilityAddTraits(.isButton)
    }

    /// To its day, scrolled to it, with its card open off the row; a second
    /// click puts the card away.
    private func open(_ anchor: String) {
        let window = model.window
        if window.card?.itemID == item.id, window.cardAnchor == anchor {
            window.closeCard()
            return
        }
        window.closeTripCard()
        withAnimation(.snappy) { window.day = item.day }
        if !item.event.allDay {
            window.reveal = CalendarRules.minutes(item.event.start, in: item.calendar()) / 60
        }
        window.open(item, anchor: anchor, in: store)
    }
}

/// A small ↻ before the words, close to them.
private struct RepeatLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 9, weight: .semibold))
            configuration.title
        }
    }
}

/// "NEEDS A RESPONSE  3".
private struct PendingHeading: View {
    let text: String
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            SidebarHeading(text)
            SidebarCount(count: count)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }
}

/// How many are in a sidebar list, beside its name.
struct SidebarCount: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
    }
}
