import SwiftUI

// The sidebar's Starred list, under what's waiting on you: the events you've
// starred and the trips you're going on (or starred), however far ahead,
// each with when it is and how long until. A click goes to its day with its
// card open off the row. The rules are Shared/Stars.swift.

/// The small filled star a starred event has wherever it's drawn, in the
/// colour of the words beside it.
struct StarMark: View {
    var size: CGFloat = 9

    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: size, weight: .semibold))
            .accessibilityLabel("Starred")
    }
}

extension Text {
    /// A starred event's words, a small star in front (`size`, smaller than
    /// the words): for where a title is one run of text with other runs.
    static func starred(_ starred: Bool, _ title: String, size: CGFloat = 8.5) -> Text {
        guard starred else { return Text(title) }
        let star = Text(Image(systemName: "star.fill")).font(.system(size: size, weight: .semibold)).baselineOffset(size * 0.12)
        return Text("\(star) \(title)")
    }
}

struct SidebarStarred: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let today = Day.today()
        let entries = store.starredList(today: today)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                SidebarHeading("Starred")
                if !entries.isEmpty { SidebarCount(count: entries.count) }
                Spacer()
                Button("New Trip", systemImage: "plus") { newTrip(today) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("New trip (⇧⌘N)")
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 2)
            .contentShape(.rect)
            .contextMenu {
                Button("New Trip…", systemImage: "plus") { newTrip(today) }
            }

            if entries.isEmpty {
                Text("Star the big days to keep them here, counting down: right-click an event and choose Star, or press ⇧⌘L with it open. Trips you're going on are starred for you.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
            ForEach(entries) { entry in
                switch entry {
                case .event(let item): StarredEventRow(item: item, today: today)
                case .trip(let view): StarredTripRow(view: view, today: today)
                }
            }
        }
    }

    private func newTrip(_ today: Day) {
        model.window.closeTripCard()
        model.window.newTrip = Trip(name: "", start: today, end: today.adding(days: 2), travelers: model.me.map { [$0] } ?? [])
    }
}

/// A trip in the list, as the Trips list had it: what's still to book on
/// the right. A click goes to its first day and opens its card off the row;
/// one on its icon picks another.
private struct StarredTripRow: View {
    let view: TripView
    let today: Day
    @Environment(AppModel.self) private var model

    var body: some View {
        let subject = TripCardRequest.Subject.trip(view.id)
        let anchor = TripAnchor.row(subject)
        TripRow(view: view, today: today, selected: model.window.tripCard?.subject == subject)
            .onTapGesture { open(subject, anchor) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open(subject, anchor) }
            .contextMenu { TripMenu(view: view, anchor: anchor) }
            .tripCard(anchor, edge: .trailing)
    }

    /// Off to its first day, with its card open off the row; a second click
    /// puts the card away.
    private func open(_ subject: TripCardRequest.Subject, _ anchor: String) {
        let window = model.window
        if window.tripCard?.subject == subject {
            window.closeTripCard()
            return
        }
        withAnimation(.snappy) { window.day = view.trip.start }
        window.openTripCard(subject, anchor: anchor)
    }
}

/// A starred event: its icon (a click picks another), the words, then the
/// day and how long until, and the face of whoever's it is at the right
/// when it isn't yours.
private struct StarredEventRow: View {
    let item: EventItem
    let today: Day
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var hover = false

    var body: some View {
        let window = model.window
        let anchor = "starred.\(item.id.uuidString)"
        let selected = window.card?.itemID == item.id && window.cardAnchor == anchor
        let mine = item.event.memberEmail == model.me
        HStack(alignment: .top, spacing: 8) {
            IconWell(subject: .event(item), symbol: store.icon(of: item)?.symbol ?? Icons.eventSymbol)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(when).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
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
        .accessibilityAddTraits(.isButton)
    }

    /// "Sat, Dec 6 · in 7 days"; "Dec 20 – 23 · now" for days that have
    /// begun; "Today · 7pm" for later today.
    private var when: String {
        let e = item.event
        if !e.allDay, item.day == today {
            return "Today · \(MacStyle.compactClock(e.start, in: item.calendar()))"
        }
        let date: String
        if let last = item.through, last != item.day {
            date = TripFormat.dates(item.day, last)
        } else {
            date = MacStyle.shortDate(item.day)
        }
        return "\(date) · \(Stars.countdown(from: today, to: item.day))"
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
}
