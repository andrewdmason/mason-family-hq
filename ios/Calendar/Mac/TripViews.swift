import AppKit
import SwiftUI

// Trips on the Mac: the band across a trip's days at the top of the week,
// the trip's card (what's still to book, day by day, its own list) in a
// popover off the band or its sidebar row, a suggested trip's card, the
// sidebar's Trips list, and the editors for a trip and its pieces, which
// open inside the card. The rules are Shared/Trips.swift.

// MARK: Glass

extension EnvironmentValues {
    /// A dialog shown inside a trip's card, in the card's place: ‹ goes back
    /// to the card, and the card's popover is the glass.
    @Entry var inTripCard = false
}

/// A dialog floating over the calendar as the event card does: glass, with
/// ✕ (Escape) and ✓ (⌘Return) in its header and the trash when there's
/// something to remove. Inside a trip's card it's the card's page, with ‹
/// back to the trip where the ✕ would be.
struct GlassDialog<Content: View>: View {
    let title: String
    var symbol: String?
    var width: CGFloat = 460
    var canSave = true
    var saveLabel = "Save"
    var remove: (() -> Void)?
    let close: () -> Void
    var save: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @Environment(\.inTripCard) private var inCard

    var body: some View {
        if inCard {
            dialog
        } else {
            dialog
                .paperGlass(26)
                .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
        }
    }

    private var dialog: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                GlassCircleButton(symbol: inCard ? "chevron.left" : "xmark", label: inCard ? "Back" : "Close", action: close)
                    .keyboardShortcut(.cancelAction)
                if let symbol {
                    Image(systemName: symbol).foregroundStyle(CalendarStyle.olive)
                }
                Text(title)
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let remove {
                    GlassCircleButton(symbol: "trash", label: "Remove", action: remove)
                        .foregroundStyle(.red)
                }
                if let save {
                    GlassCircleButton(symbol: "checkmark", tint: canSave ? CalendarStyle.olive.opacity(0.5) : nil, label: saveLabel, action: save)
                        .disabled(!canSave)
                        .opacity(canSave ? 1 : 0.5)
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 54)
            content()
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 18)
        }
        .frame(width: width)
    }
}

/// A field on glass: plain text on a soft fill, no box.
struct GlassFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8, style: .continuous))
    }
}

extension TextFieldStyle where Self == GlassFieldStyle {
    static var glass: GlassFieldStyle { GlassFieldStyle() }
}

/// A trip dialog opened with no card to open it in (a new trip from the
/// sidebar's +, ⇧⌘N), centred over the calendar.
struct TripOverlays: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let window = model.window
        let shown = window.hasTripDialog && window.tripCard == nil
        ZStack {
            if shown {
                Color.black.opacity(0.1)
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture { window.closeTripDialog() }
                    .transition(.opacity)
                TripDialog()
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.2), value: shown)
    }
}

/// Whichever trip dialog is open: a new trip, a trip being edited, a piece,
/// attaching an event.
private struct TripDialog: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let window = model.window
        if let trip = window.newTrip {
            NewTripSheet(trip: trip, close: window.closeTripDialog)
        } else if let trip = window.editTrip {
            EditTripSheet(trip: trip, close: window.closeTripDialog)
        } else if let edit = window.piece {
            PieceEditor(edit: edit, close: window.closeTripDialog).id(edit.id)
        } else if let id = window.attaching {
            AttachSheet(tripID: id, close: window.closeTripDialog)
        }
    }
}

// MARK: The card

extension View {
    /// The trip's or suggestion's card in a popover off this, when it's the
    /// one `anchor` names.
    func tripCard(_ anchor: String, edge: Edge) -> some View {
        modifier(TripCardPopover(anchor: anchor, edge: edge))
    }

    /// The card of an event folded into this band (`band`: the trip's id or
    /// the suggestion's key), opened from the trip's card or its own.
    func foldedEventCards(_ band: String) -> some View {
        modifier(FoldedEventCards(anchor: GridAnchor.fold(band)))
    }
}

private struct FoldedEventCards: ViewModifier {
    let anchor: String
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let window = model.window
        content.popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), arrowEdge: .bottom) { card in
            EventPopover(request: card).foregroundStyle(Color.primary)
        }
    }
}

private struct TripCardPopover: ViewModifier {
    let anchor: String
    let edge: Edge
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let window = model.window
        content.popover(item: Binding(
            get: { window.tripCard?.anchor == anchor ? window.tripCard : nil },
            set: { if $0 == nil, window.tripCard?.anchor == anchor { window.closeTripCard() } }
        ), arrowEdge: edge) { request in
            TripCard(request: request)
                // Not the band's white (or a dashed band's olive): the card's
                // own ink. `Color.primary`, not `.primary`, which is only the
                // first level of whatever style it's in: the band's white.
                .foregroundStyle(Color.primary)
                .environment(model)
                .environment(model.store)
                .tint(CalendarStyle.accent)
        }
    }
}

/// A trip's card, or a suggestion's, as an event's card opens: what it is
/// at a glance, and the editors for it in its place, ‹ back to it.
struct TripCard: View {
    let request: TripCardRequest
    @Environment(AppModel.self) private var model

    var body: some View {
        let window = model.window
        Group {
            if window.hasTripDialog {
                TripDialog().environment(\.inTripCard, true)
            } else {
                switch request.subject {
                case .trip(let id): TripDetails(id: id).frame(width: 400)
                case .suggestion(let key): SuggestionCard(key: key).frame(width: 370)
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: window.hasTripDialog)
    }
}

// MARK: The band

/// The trips across the days in view, a band each, above the all-day events:
/// the signed-in member's own trips solid, the rest of the family's faint,
/// and suggested ones dashed with a way to say yes.
struct TripBands: View {
    let days: [Day]
    let metrics: GridMetrics
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private struct Row: Identifiable {
        var id: String
        var range: ClosedRange<Int>
        var view: TripView?
        var suggestion: TripSuggestion?
    }

    private var rows: [Row] {
        let board = store.board
        var rows: [Row] = board.trips.compactMap { view in
            Trips.runs(view.trip, across: days).map { Row(id: view.id.uuidString, range: $0, view: view) }
        }
        rows += board.suggestions.compactMap { s in
            Trips.runs(s.trip, across: days).map { Row(id: s.key, range: $0, suggestion: s) }
        }
        return rows
    }

    var body: some View {
        let lanes = Trips.lanes(rows, range: \.range)
        if !lanes.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(lanes.indices, id: \.self) { lane in
                    ZStack(alignment: .leading) {
                        ForEach(lanes[lane]) { row in
                            let x = metrics.x(row.range.lowerBound) + 3
                            let width = metrics.dayWidth * CGFloat(row.range.count) - 6
                            Group {
                                if let view = row.view {
                                    TripBand(view: view, days: days, range: row.range, dayWidth: metrics.dayWidth)
                                } else if let s = row.suggestion {
                                    SuggestionBand(suggestion: s, days: days)
                                }
                            }
                            .frame(width: width, height: 22)
                            .offset(x: x)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
        }
    }
}

/// A trip across its days. Where the stay changes (a lodge, then a beach
/// hotel) the band splits on the day of the move, and the new part says
/// where you sleep from there.
///
/// A click anywhere on the band opens its card, right there. When it
/// started in an earlier week, ‹ at its left goes back to its first day.
private struct TripBand: View {
    let view: TripView
    let days: [Day]
    let range: ClosedRange<Int>
    let dayWidth: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    /// A part of the band: from a day (an index into `days`), and the stay
    /// it starts with, nil for the first, which says the trip.
    private struct Part: Identifiable {
        var from: Int
        var stay: String?
        var id: Int { from }
    }

    /// The parts: one for the trip, then one from each day the stay changes.
    private var parts: [Part] {
        let trip = view.trip
        let me = model.me.flatMap { trip.travelers.contains($0) ? $0 : nil }
        let runs = Trips.stayRuns(of: trip, for: me, home: CalendarRules.familyZone)
        var parts = [Part(from: range.lowerBound, stay: nil)]
        // The first stay is just the trip; each one after it is a move.
        for run in runs.dropFirst() {
            guard let at = days.firstIndex(of: run.start), at > range.lowerBound, at <= range.upperBound else { continue }
            parts.append(Part(from: at, stay: run.name))
        }
        return parts
    }

    private var subject: TripCardRequest.Subject { .trip(view.id) }

    var body: some View {
        let trip = view.trip
        let mine = model.me.map(trip.travelers.contains) ?? false
        let selected = model.window.openTrip == trip.id
        let parts = parts
        let width = dayWidth * CGFloat(range.count) - 6
        // Where each part starts across the band: a day's edge, less the band's inset.
        let edges = parts.map { $0.from == range.lowerBound ? 0 : dayWidth * CGFloat($0.from - range.lowerBound) - 3 } + [width]
        HStack(spacing: 2) {
            ForEach(parts.indices, id: \.self) { i in
                let partWidth = max(edges[i + 1] - edges[i] - (i < parts.count - 1 ? 2 : 0), 0)
                part(parts[i], last: i == parts.count - 1, width: partWidth, mine: mine)
                    .frame(width: partWidth)
            }
        }
        .foregroundStyle(mine ? Color.white : CalendarStyle.accent)
        .frame(maxHeight: .infinity)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(CalendarStyle.accent, lineWidth: 2).padding(-2)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .onTapGesture { model.window.openTripCard(subject, anchor: TripAnchor.band(subject)) }
        .contextMenu { TripMenu(view: view, anchor: TripAnchor.band(subject)) }
        .foldedEventCards(trip.id.uuidString)
        .help(help(parts))
    }

    /// The trip's name and day in the first part, the stay in the others,
    /// and the status at the end of the last.
    private func part(_ part: Part, last: Bool, width: CGFloat, mine: Bool) -> some View {
        let trip = view.trip
        let today = Day.today()
        return HStack(spacing: 6) {
            if let stay = part.stay {
                Image(systemName: "bed.double.fill").font(.system(size: 10))
                Text(stay).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
            } else {
                if trip.start < days[range.lowerBound] {
                    // It started in an earlier week: ‹ goes back to its first day.
                    BackToStart(start: trip.start, mine: mine)
                }
                Image(systemName: "suitcase.fill").font(.system(size: 10, weight: .semibold))
                Text(trip.name).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                // The day it is on the trip.
                if trip.contains(today), days.contains(today), width > 220 {
                    Text("Day \(trip.dayNumber(today)) of \(trip.length)").font(.system(size: 11)).opacity(0.75).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if last {
                // The name first: the status says less as the band narrows.
                let fit: TripStatus.Fit = width >= 300 ? .faces : width >= 170 ? .label : .count
                Button {
                    model.window.openTripCard(subject, anchor: TripAnchor.band(subject))
                } label: {
                    TripStatus(view: view, fit: fit, onBand: true, mine: mine)
                }
                .buttonStyle(StatusButtonStyle(mine: mine))
                .tripCard(TripAnchor.band(subject), edge: .bottom)
                .help("Open \(trip.name)")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, last ? 3 : 8)
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(mine ? AnyShapeStyle(CalendarStyle.olive) : AnyShapeStyle(CalendarStyle.olive.opacity(0.14)))
        }
    }

    /// "Costa Rica · Nov 21 – 28 · from Wed 25: Four Seasons · 4 still to book".
    private func help(_ parts: [Part]) -> String {
        let trip = view.trip
        var words = ["\(trip.name) · \(TripFormat.dates(trip.start, trip.end))"]
        for part in parts where part.stay != nil {
            words.append("from \(TripFormat.day(days[part.from])): \(part.stay!)")
        }
        if view.toBook > 0 { words.append("\(view.toBook) still to book") }
        return words.joined(separator: " · ")
    }
}

/// What a trip has still to do, as its band and sidebar row say it: an
/// amber "3 to book" (or just "3"), or a tick when it's all done.
struct TripStatus: View {
    enum Fit {
        /// The count alone.
        case count
        /// "3 to book".
        case label
        /// "3 to book" and who's going.
        case faces
    }

    let view: TripView
    var fit: Fit = .count
    var onBand = false
    var mine = false

    var body: some View {
        HStack(spacing: 5) {
            if let label = view.openLabel {
                Text(fit == .count ? "\(view.open.isEmpty ? view.openItems.count : view.toBook)" : label)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(CalendarStyle.amber, in: .capsule)
                    .lineLimit(1)
                    .fixedSize()
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: onBand ? 11 : 12))
                    .foregroundStyle(onBand ? (mine ? Color.white : CalendarStyle.accent) : CalendarStyle.accent)
            }
            if fit == .faces {
                Faces(emails: view.trip.travelers, size: 15, limit: 4, ring: .clear).fixedSize()
            }
        }
    }
}

/// The status on a band, as a button: a soft lift under the pointer.
private struct StatusButtonStyle: ButtonStyle {
    var mine: Bool
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background {
                Capsule().fill((mine ? Color.white : CalendarStyle.accent).opacity(configuration.isPressed ? 0.3 : hover ? 0.18 : 0))
            }
            .contentShape(.capsule)
            .onHover { hover = $0 }
    }
}

/// A trip the calendar suggests, dashed. A click opens its card (what
/// it's from, and the yes or no), as the ? at its end does.
private struct SuggestionBand: View {
    let suggestion: TripSuggestion
    let days: [Day]
    @Environment(AppModel.self) private var model

    private var subject: TripCardRequest.Subject { .suggestion(suggestion.key) }

    var body: some View {
        let selected = model.window.tripCard?.subject == subject
        HStack(spacing: 6) {
            if let first = days.first, suggestion.start < first {
                BackToStart(start: suggestion.start, mine: false)
            }
            Image(systemName: "suitcase").font(.system(size: 10, weight: .semibold))
            Text("\(suggestion.name)?").font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
            Text(suggestion.reason).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Button {
                model.window.openTripCard(subject, anchor: TripAnchor.band(subject))
            } label: {
                Image(systemName: "questionmark.circle.fill").font(.system(size: 12))
            }
            .buttonStyle(StatusButtonStyle(mine: false))
            .tripCard(TripAnchor.band(subject), edge: .bottom)
            .help("Why this is suggested, and make it a trip")
        }
        .foregroundStyle(CalendarStyle.accent)
        .padding(.leading, 8)
        .padding(.trailing, 3)
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.1) : .clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(CalendarStyle.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .contentShape(.rect)
        .onTapGesture { model.window.openTripCard(subject, anchor: TripAnchor.band(subject)) }
        .contextMenu { SuggestionMenu(suggestion: suggestion, anchor: TripAnchor.band(subject)) }
        .foldedEventCards(suggestion.key)
        .help("\(suggestion.name)? · \(suggestion.reason)")
    }
}

/// ‹ at the left of a band that started in an earlier week: back to its
/// first day.
private struct BackToStart: View {
    let start: Day
    let mine: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            withAnimation(.snappy) { model.window.day = start }
        } label: {
            Image(systemName: "chevron.left").font(.system(size: 9, weight: .bold)).frame(width: 12, height: 14)
        }
        .buttonStyle(StatusButtonStyle(mine: mine))
        .help("Back to \(TripFormat.day(start)), its first day")
    }
}

// MARK: The Trips list

/// The sidebar's trips: the ones still to come with what's open on each,
/// the ones the calendar suggests, and a way to make one. A click on one
/// goes to its first day and opens its card off the row.
struct SidebarTrips: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let board = store.board
        let today = Day.today()
        let upcoming = board.trips.filter { $0.trip.end >= today }
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                SidebarHeading("Trips")
                Spacer()
                Button("New Trip", systemImage: "plus") {
                    model.window.closeTripCard()
                    model.window.newTrip = Trip(name: "", start: today, end: today.adding(days: 2), travelers: model.me.map { [$0] } ?? [])
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("New trip (⇧⌘N)")
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 2)
            .contentShape(.rect)
            .contextMenu {
                Button("New Trip…", systemImage: "plus") {
                    model.window.closeTripCard()
                    model.window.newTrip = Trip(name: "", start: today, end: today.adding(days: 2), travelers: model.me.map { [$0] } ?? [])
                }
            }

            if upcoming.isEmpty && board.suggestions.isEmpty {
                Text("No trips coming up. Make one for a vacation or a tournament weekend, and the calendar keeps track of what's booked.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
            // Trips and suggested ones in one list, by when they start.
            ForEach(listed(upcoming, board.suggestions)) { entry in
                let subject = entry.subject
                Button { open(subject, from: entry.start) } label: {
                    switch entry {
                    case .trip(let view):
                        TripRow(view: view, today: today, selected: model.window.tripCard?.subject == subject)
                    case .suggestion(let s):
                        SuggestionRow(suggestion: s, selected: model.window.tripCard?.subject == subject)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    switch entry {
                    case .trip(let view): TripMenu(view: view, anchor: TripAnchor.row(subject))
                    case .suggestion(let s): SuggestionMenu(suggestion: s, anchor: TripAnchor.row(subject))
                    }
                }
                .tripCard(TripAnchor.row(subject), edge: .trailing)
            }
        }
    }

    /// A trip in the list, or a suggested one.
    private enum Entry: Identifiable {
        case trip(TripView)
        case suggestion(TripSuggestion)

        var id: String { TripAnchor.row(subject) }
        var start: Day {
            switch self {
            case .trip(let view): view.trip.start
            case .suggestion(let s): s.start
            }
        }
        var subject: TripCardRequest.Subject {
            switch self {
            case .trip(let view): .trip(view.id)
            case .suggestion(let s): .suggestion(s.key)
            }
        }
    }

    private func listed(_ trips: [TripView], _ suggestions: [TripSuggestion]) -> [Entry] {
        (trips.map(Entry.trip) + suggestions.map(Entry.suggestion)).sorted { $0.start < $1.start }
    }

    /// Off to its first day, with its card open off the row; a second click
    /// puts the card away.
    private func open(_ subject: TripCardRequest.Subject, from start: Day) {
        let window = model.window
        if window.tripCard?.subject == subject {
            window.closeTripCard()
            return
        }
        withAnimation(.snappy) { window.day = start }
        window.openTripCard(subject, anchor: TripAnchor.row(subject))
    }
}

/// A sidebar section's name: "TRIPS".
struct SidebarHeading: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}

/// A trip the calendar suggests, among the trips: its name asked ("Kona?")
/// beside an empty suitcase, when, and a ? where a trip has its status, as
/// its band has.
private struct SuggestionRow: View {
    let suggestion: TripSuggestion
    let selected: Bool
    @State private var hover = false

    var body: some View {
        let s = suggestion
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "suitcase").foregroundStyle(CalendarStyle.accent).frame(width: 18).padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(s.name)?").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                Text("\(TripFormat.dates(s.start, s.end)) · Suggested").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "questionmark.circle")
                .font(.system(size: 12))
                .foregroundStyle(CalendarStyle.accent)
                .padding(.top, 1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.16) : hover ? Color.primary.opacity(0.05) : .clear)
        }
        .contentShape(.rect)
        .onHover { hover = $0 }
        .help("Show what this is suggested from")
    }
}

/// A suggested trip's card: why it's suggested (the events it came from, a
/// click on one shows it on the calendar), who'd go, and the yes or no.
/// "Make a Trip" turns the card into the new trip's form.
struct SuggestionCard: View {
    let key: String
    /// Off only for a picture of it, which can't draw a scroll view.
    var scrolls = true
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var all = false
    @State private var height: CGFloat = 300

    /// How many events show before "N more".
    private let shown = 10

    var body: some View {
        if let s = store.board.suggestions.first(where: { $0.key == key }) {
            if scrolls {
                ScrollView {
                    content(s).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(height, 600))
            } else {
                content(s)
            }
        } else {
            // Made into a trip, or said no to.
            Color.clear.frame(width: 1, height: 1).onAppear { model.window.closeTripCard() }
        }
    }

    private func content(_ s: TripSuggestion) -> some View {
        let folded = store.board.items.filter { $0.foldedInto == s.key && !s.because.contains($0.id) }
        let items = (s.because.compactMap { store.board.item($0) } + folded).sorted { $0.event.start < $1.event.start }
        let list = all ? items : Array(items.prefix(shown))
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(s.name)?").font(.system(size: 22, weight: .semibold, design: .serif))
                    Spacer()
                    GlassCircleButton(symbol: "xmark", label: "Close", size: 26) { model.window.closeTripCard() }
                        .keyboardShortcut(.cancelAction)
                }
                Text("\(TripFormat.dates(s.start, s.end)) · \(s.trip.length) day\(s.trip.length == 1 ? "" : "s")")
                    .font(.callout).foregroundStyle(.secondary)
                Text(s.reason).font(.callout)
                if !s.travelers.isEmpty {
                    HStack(spacing: 8) {
                        Faces(emails: s.travelers, size: 20, limit: 6)
                        Text(ListFormatter.localizedString(byJoining: s.travelers.compactMap { store.board.member($0)?.firstName }))
                            .font(.callout)
                    }
                    .padding(.top, 2)
                }
            }
            HStack(spacing: 8) {
                Button("Make a Trip") { model.window.newTrip = s.trip.withSuggestion(s) }
                    .buttonStyle(.glassProminent)
                    .tint(CalendarStyle.olive)
                Button("Not a Trip") {
                    model.window.closeTripCard()
                    store.dismiss(s) { model.window.report($0) }
                }
                .buttonStyle(.glass)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("SUGGESTED FROM").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).padding(.bottom, 4)
                if items.isEmpty {
                    Text("The events it came from aren't on the calendar any more.")
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
                ForEach(list) { item in
                    Button { show(item) } label: { BecauseLine(item: item) }
                        .buttonStyle(.plain)
                        .contextMenu { EventMenu(item: item, actions: model.window.eventMenuAway(model: model)) }
                        .help("\(item.event.title)\(item.event.location.map { " · \($0)" } ?? ""). Show it on the calendar.")
                }
                if items.count > shown {
                    Button(all ? "Fewer" : "\(items.count - shown) more") { all.toggle() }
                        .buttonStyle(.link)
                        .font(.system(size: 11))
                        .padding(.leading, 6)
                        .padding(.top, 2)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Off to the event's day, with its card open in this one's place.
    private func show(_ item: EventItem) {
        model.window.closeTripCard()
        model.window.day = item.day
        let anchor = GridAnchor.home(item)
        // Once the grid has the week drawn.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [model, store] in
            model.window.open(item, anchor: anchor, in: store)
        }
    }
}

/// One event a suggestion came from: its day, time where it is, and what it is.
private struct BecauseLine: View {
    let item: EventItem
    @State private var hover = false

    var body: some View {
        let e = item.event
        HStack(spacing: 6) {
            Circle().fill(CalendarStyle.muted(item.color)).frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 0) {
                Text(e.title).font(.system(size: 11.5)).lineLimit(1)
                Text("\(TripFormat.day(item.day)) · \(e.allDay ? allDay : TripFormat.time(e.start, in: item.zone ?? e.locationZone.flatMap(TimeZone.init(identifier:))))")
                    .font(.system(size: 10.5, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(hover ? Color.primary.opacity(0.06) : .clear, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { hover = $0 }
    }

    /// "All day", or "3 days" for one that runs longer.
    private var allDay: String {
        let utc = CalendarRules.utc
        guard let end = item.event.end else { return "All day" }
        let days = Day(item.event.start, in: utc).days(to: Day(end.addingTimeInterval(-1), in: utc), in: utc) + 1
        return days > 1 ? "\(days) days" : "All day"
    }
}

/// A trip to come in the sidebar: its name, when, and what's still to book.
private struct TripRow: View {
    let view: TripView
    let today: Day
    let selected: Bool
    @State private var hover = false

    var body: some View {
        let trip = view.trip
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "suitcase.fill").foregroundStyle(CalendarStyle.olive).frame(width: 18).padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(trip.name.isEmpty ? "Untitled trip" : trip.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            status.padding(.top, 1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? CalendarStyle.olive.opacity(0.16) : hover ? Color.primary.opacity(0.05) : .clear)
        }
        .contentShape(.rect)
        .onHover { hover = $0 }
        .help(view.openLabel.map { "\(trip.name) · \($0)" } ?? "\(trip.name) · all booked")
    }

    private var subtitle: String {
        let trip = view.trip
        let when = TripFormat.dates(trip.start, trip.end)
        if trip.contains(today) { return "\(when) · Day \(trip.dayNumber(today)) of \(trip.length)" }
        let days = today.days(to: trip.start, in: CalendarRules.utc)
        return "\(when) · in \(days) day\(days == 1 ? "" : "s")"
    }

    /// The count still to book (or to do, once it's all booked), as the band
    /// says it, or a tick when there's nothing left.
    private var status: some View { TripStatus(view: view) }
}

// MARK: Making a trip

/// A new trip's name, days and travelers. From a suggestion, its flights
/// and stays come along when it's made.
struct NewTripSheet: View {
    @State var trip: Trip
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let suggestion = suggestionKey.flatMap { key in store.board.suggestions.first { $0.key == key } }
        GlassDialog(
            title: suggestion == nil ? "New Trip" : "Make a Trip", symbol: "suitcase.fill",
            canSave: !trip.name.trimmingCharacters(in: .whitespaces).isEmpty && !trip.travelers.isEmpty,
            saveLabel: "Make Trip", close: close, save: { make(suggestion) }
        ) {
          VStack(alignment: .leading, spacing: 14) {
            TripFields(trip: $trip)
            if let suggestion, !suggestion.eventIDs.isEmpty {
                Label(
                    "\(suggestion.eventIDs.count) flight\(suggestion.eventIDs.count == 1 ? "" : "s") and stays on the calendar will be attached.",
                    systemImage: "paperclip"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
          }
        }
    }

    private var suggestionKey: String? { trip.suggestionKey }

    private func make(_ suggestion: TripSuggestion?) {
        var made = trip
        made.name = made.name.trimmingCharacters(in: .whitespaces)
        if suggestionKey != nil { made.notes = nil }
        let report: (String) -> Void = { model.window.report($0) }
        if var s = suggestion {
            s.name = made.name
            s.start = made.start
            s.end = made.end
            s.travelers = made.travelers
            let created = store.accept(s, report: report)
            made.id = created.id
        } else {
            store.createTrip(made, report: report)
        }
        // The new trip's card, off its sidebar row if it was made from one,
        // else off its band.
        let row = model.window.tripCard.map { TripAnchor.isRow($0.anchor) } ?? false
        close()
        model.window.day = made.start
        model.showTrip(made.id, row: row, after: 0.35)
    }
}

/// A trip's name, first and last day, and who's going.
private struct TripFields: View {
    @Binding var trip: Trip
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let utc = CalendarRules.utc
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Name").foregroundStyle(.secondary)
                TextField("Costa Rica, Manteca tournament…", text: $trip.name)
                    .textFieldStyle(.glass)
                    .font(.system(size: 15))
            }
            GridRow {
                Text("Days").foregroundStyle(.secondary)
                HStack {
                    DatePicker("", selection: dayBinding(\.start), displayedComponents: .date).labelsHidden()
                    Text("to").foregroundStyle(.secondary)
                    DatePicker("", selection: dayBinding(\.end), in: trip.start.start(in: utc)..., displayedComponents: .date).labelsHidden()
                    let nights = trip.start.days(to: trip.end, in: utc)
                    Text(nights == 0 ? "a day" : "\(nights) night\(nights == 1 ? "" : "s")").foregroundStyle(.secondary)
                }
                .environment(\.timeZone, utc.timeZone)
            }
            GridRow(alignment: .top) {
                Text("Who").foregroundStyle(.secondary)
                TravelerToggles(selected: $trip.travelers)
            }
        }
    }

    private func dayBinding(_ key: WritableKeyPath<Trip, Day>) -> Binding<Date> {
        let utc = CalendarRules.utc
        return Binding(
            get: { trip[keyPath: key].at(minutes: 12 * 60, in: utc) },
            set: { date in
                trip[keyPath: key] = Day(date, in: utc)
                if trip.end < trip.start { trip.end = trip.start }
            }
        )
    }
}

/// The family as faces to tick on and off.
private struct TravelerToggles: View {
    @Binding var selected: [String]
    var allowed: [String]?
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let members = store.board.members.filter { allowed?.contains($0.email) ?? true }
        HStack(spacing: 10) {
            ForEach(members) { member in
                let on = selected.contains(member.email)
                Button {
                    if on { selected.removeAll { $0 == member.email } } else { selected.append(member.email) }
                } label: {
                    VStack(spacing: 3) {
                        Avatar(member: member, size: 30)
                            .overlay(Circle().strokeBorder(on ? CalendarStyle.accent : .clear, lineWidth: 2).padding(-3))
                            .opacity(on ? 1 : 0.35)
                        Text(member.firstName).font(.system(size: 11)).foregroundStyle(on ? .primary : .secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: The trip, in the side panel

/// One trip, in its card: its days and travelers, what's still to book,
/// day by day where everyone goes and sleeps, and its own list.
struct TripDetails: View {
    let id: UUID
    /// Off only for a picture of it (`--render-trip`), which can't draw a scroll view.
    var scrolls = true
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var newItem = ""
    @State private var confirmDelete = false
    @State private var height: CGFloat = 400

    var body: some View {
        if let view = store.board.trip(id) {
            Group {
                if scrolls {
                    ScrollView {
                        content(view).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    }
                    .scrollIndicators(.never)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: min(height, 640))
                } else {
                    content(view)
                }
            }
            .confirmationDialog("Delete “\(view.trip.name)”?", isPresented: $confirmDelete) {
                Button("Delete Trip", role: .destructive) {
                    model.window.closeTripCard()
                    store.deleteTrip(id) { model.window.report($0) }
                }
            } message: {
                Text("Its bookings and list go with it. The events stay on the calendar.")
            }
        } else {
            // Deleted, or gone in a refresh.
            Color.clear.frame(width: 1, height: 1).onAppear { model.window.closeTripCard() }
        }
    }

    private var report: (String) -> Void { { model.window.report($0) } }

    private func content(_ view: TripView) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            header(view)
            plan(view)
            list(view)
            Button("Delete Trip", role: .destructive) { confirmDelete = true }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                .font(.callout)
                .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header

    private func header(_ view: TripView) -> some View {
        let trip = view.trip
        let today = Day.today()
        let nights = trip.start.days(to: trip.end, in: CalendarRules.utc)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(trip.name).font(.system(size: 24, weight: .semibold, design: .serif))
                Spacer()
                Button("Edit") { model.window.editTrip = trip }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                GlassCircleButton(symbol: "xmark", label: "Close", size: 26) { model.window.closeTripCard() }
                    .keyboardShortcut(.cancelAction)
            }
            Text("\(TripFormat.dates(trip.start, trip.end)) · \(trip.length) day\(trip.length == 1 ? "" : "s")\(nights > 0 ? ", \(nights) night\(nights == 1 ? "" : "s")" : "")")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Faces(emails: trip.travelers, size: 22, limit: 6)
                Text(ListFormatter.localizedString(byJoining: trip.travelers.compactMap { store.board.member($0)?.firstName }))
                    .font(.callout)
                if let place = view.placeName {
                    Text("· \(place)").font(.callout).foregroundStyle(.secondary)
                }
            }
            sameDays(view)
            if trip.contains(today) {
                Label("Day \(trip.dayNumber(today)) of \(trip.length)", systemImage: "location.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CalendarStyle.accent)
            } else if trip.start > today {
                let days = today.days(to: trip.start, in: CalendarRules.utc)
                Text("In \(days) day\(days == 1 ? "" : "s")").font(.system(size: 12, weight: .semibold)).foregroundStyle(CalendarStyle.accent)
            }
        }
    }

    /// What's on the calendar over the trip's days and folded into its band
    /// ("Spring Break (No School)"): a click opens it.
    @ViewBuilder
    private func sameDays(_ view: TripView) -> some View {
        let pieces = Set(view.trip.pieces.compactMap(\.eventID))
        let folded = store.board.items.filter { $0.foldedInto == id.uuidString && !$0.tripStay && !pieces.contains($0.id) }
        if !folded.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(folded) { item in
                    Button {
                        model.window.closeTripCard()
                        let anchor = GridAnchor.home(item)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [model, store] in
                            model.window.open(item, anchor: anchor, in: store)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(CalendarStyle.muted(item.color)).frame(width: 7, height: 7)
                            Text(item.event.title).font(.callout).lineLimit(1)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("Also these days: open it")
                    .contextMenu { EventMenu(item: item, actions: model.window.eventMenuAway(model: model)) }
                }
            }
            .padding(.top, 2)
        }
    }

    // MARK: The plan

    /// The trip's bookings in order (the flight out, each hotel, a car, the
    /// flight home) with what's still to book in its place among them, under
    /// the day each starts. The day by day of everything else is the
    /// calendar's to show.
    private func plan(_ view: TripView) -> some View {
        let trip = view.trip
        let open = view.open
        let steps = PlanStep.steps(of: view)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle("The plan", count: open.isEmpty ? nil : view.toBook)
                Spacer()
                Menu {
                    ForEach(PieceKind.allCases) { kind in
                        Button(kind.label, systemImage: kind.symbol) { add(kind, to: trip, on: trip.start) }
                    }
                    Divider()
                    Button("From the Calendar…", systemImage: "calendar") { model.window.attaching = trip.id }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .controlSize(.small)
            }
            if open.isEmpty {
                Label("Everyone has a way there, a bed every night and a way home.", systemImage: "checkmark.seal.fill")
                    .font(.callout)
                    .foregroundStyle(CalendarStyle.accent)
                    .padding(.bottom, 2)
            }
            ForEach(Array(steps.enumerated()), id: \.element.id) { n, step in
                if n == 0 || steps[n - 1].day != step.day {
                    Text(TripFormat.day(step.day).uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, n == 0 ? 2 : 6)
                }
                switch step.kind {
                case .piece(let piece):
                    // Planned but not booked: amber, as what's still to book is.
                    PieceRow(piece: piece, trip: trip)
                        .padding(10)
                        .background(piece.booked ? CalendarStyle.card.opacity(0.62) : CalendarStyle.amber.opacity(0.11),
                                    in: .rect(cornerRadius: 12, style: .continuous))
                case .gap(let slots):
                    SlotRow(slots: slots, view: view)
                }
            }
        }
    }

    // MARK: The trip's own list

    private func list(_ view: TripView) -> some View {
        let trip = view.trip
        return VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Our list", count: view.openItems.isEmpty ? nil : view.openItems.count)
            ForEach(trip.items.sorted { $0.position < $1.position }) { item in
                HStack(spacing: 8) {
                    Toggle(isOn: Binding(
                        get: { item.done },
                        set: { var i = item; i.done = $0; store.saveItem(i, report: report) }
                    )) {
                        Text(item.title).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                    }
                    .toggleStyle(.checkbox)
                    Spacer()
                    Button {
                        store.deleteItem(item, report: report)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Remove")
                }
                .contentShape(.rect)
                .contextMenu {
                    Button(item.done ? "Mark Not Done" : "Mark Done", systemImage: item.done ? "circle" : "checkmark.circle") {
                        var i = item
                        i.done.toggle()
                        store.saveItem(i, report: report)
                    }
                    Button("Copy", systemImage: "doc.on.doc") { EventMenu.copy(item.title) }
                    Divider()
                    Button("Remove", systemImage: "trash", role: .destructive) { store.deleteItem(item, report: report) }
                }
            }
            TextField("Add to the list: dog sitter, registration…", text: $newItem)
                .textFieldStyle(.glass)
                .onSubmit {
                    let title = newItem.trimmingCharacters(in: .whitespaces)
                    guard !title.isEmpty else { return }
                    let item = TripItem(tripID: trip.id, title: title, position: (trip.items.map(\.position).max() ?? -1) + 1)
                    store.saveItem(item, report: report)
                    newItem = ""
                }
        }
    }

    private func sectionTitle(_ title: String, count: Int? = nil) -> some View {
        HStack(spacing: 6) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
            if let count {
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(CalendarStyle.amber, in: .capsule)
            }
        }
    }

    private func add(_ kind: PieceKind, to trip: Trip, on day: Day) {
        model.window.piece = PieceEdit(piece: TripEditing.blank(kind, trip: trip, on: day, leg: nil), isNew: true)
    }
}

/// An open slot, and the ways to close it.
private struct SlotRow: View {
    /// One slot, or nights in a row open the same way.
    let slots: [TripSlot]
    let view: TripView

    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private var slot: TripSlot { slots[0] }

    var body: some View {
        let trip = view.trip
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: TripFormat.symbol(slot))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CalendarStyle.amber)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(TripFormat.title(slots)).font(.system(size: 13, weight: .semibold))
                Text(TripFormat.subtitle(slot, of: trip, board: store.board)).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 6)
            Menu {
                ways
            } label: {
                Text("Sort Out")
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .controlSize(.small)
            .fixedSize()
        }
        .padding(10)
        .background(CalendarStyle.amber.opacity(0.11), in: .rect(cornerRadius: 12, style: .continuous))
        .contentShape(.rect)
        .contextMenu { ways }
    }

    /// The ways to close the slot: Sort Out's menu, and the row's right-click.
    @ViewBuilder
    private var ways: some View {
        let trip = view.trip
        if case .planned(let piece) = slot.state {
            Button("Mark “\(piece.displayTitle)” Booked", systemImage: "checkmark") {
                var booked = piece
                booked.booked = true
                store.savePiece(booked, report: report)
            }
            Divider()
        }
        Button("From the Calendar…", systemImage: "calendar") { model.window.attaching = trip.id }
        if case .night(let day) = slot.kind {
            Button("Add a Stay…", systemImage: "bed.double.fill") {
                var stay = TripEditing.blank(.stay, trip: trip, on: day, leg: nil, for: slot.travelers)
                // For all the nights in the row.
                if slots.count > 1, let out = stay.end {
                    stay.end = out.addingTimeInterval(Double(slots.count - 1) * 86_400)
                }
                model.window.piece = PieceEdit(piece: stay, isNew: true)
            }
            Button("Staying with Family or Friends", systemImage: "house.fill") {
                if let p = TripEditing.withFamily(slot, view: view) { store.savePiece(p, report: report) }
            }
        } else {
            let day = TripFormat.day(of: slot, in: view)
            Button("Add a Flight…", systemImage: "airplane") {
                model.window.piece = PieceEdit(piece: TripEditing.blank(.flight, trip: trip, on: day, leg: slot.leg, for: slot.travelers), isNew: true)
            }
            Button("Add Other Travel…", systemImage: "tram.fill") {
                model.window.piece = PieceEdit(piece: TripEditing.blank(.train, trip: trip, on: day, leg: slot.leg, for: slot.travelers), isNew: true)
            }
            Button("We're Driving", systemImage: "car.fill") {
                store.savePieces(TripEditing.driving(slot, view: view), report: report)
            }
        }
    }

    private var report: (String) -> Void { { model.window.report($0) } }

}

/// One step of a trip's plan: a booking, or a gap still to book.
private struct PlanStep: Identifiable {
    enum Kind {
        case piece(TripPiece)
        /// One slot, or nights in a row open the same way.
        case gap([TripSlot])
    }

    var kind: Kind
    var day: Day
    /// Where it sits: when it starts; a gap at its place in the day.
    var at: Date
    var id: String

    /// The bookings and the gaps, in order. A booking planned but not booked
    /// is the booking (it says so); a gap is only what has nothing yet.
    static func steps(of view: TripView) -> [PlanStep] {
        let trip = view.trip
        let home = CalendarRules.familyZone
        var local = Calendar(identifier: .gregorian)
        local.timeZone = home
        var steps: [PlanStep] = trip.pieces.map { piece in
            let day = Trips.startDay(piece, home: home) ?? trip.start
            return PlanStep(kind: .piece(piece), day: day, at: piece.start ?? day.at(minutes: 12 * 60, in: local), id: piece.id.uuidString)
        }
        for group in view.openGroups {
            guard let slot = group.first, case .open = slot.state else { continue }
            let day = TripFormat.day(of: slot, in: view)
            // Getting there before all else that day, a bed after it, home last.
            let minutes = switch slot.kind {
            case .there: -1
            case .move: 12 * 60
            case .night: 23 * 60
            case .home: 24 * 60 + 1
            }
            steps.append(PlanStep(kind: .gap(group), day: day, at: day.at(minutes: 0, in: local).addingTimeInterval(Double(minutes) * 60), id: slot.id))
        }
        return steps.sorted { ($0.day, $0.at) < ($1.day, $1.at) }
    }
}

/// A booking in the trip's plan: what it is, where and when, and its
/// confirmation code to copy. A click opens it.
private struct PieceRow: View {
    let piece: TripPiece
    let trip: Trip
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: piece.kind.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(piece.booked ? CalendarStyle.olive : CalendarStyle.amber)
                .frame(width: 22, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(piece.displayTitle).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    if !piece.booked {
                        Text("not booked").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(CalendarStyle.amber)
                    }
                }
                let line = description
                if !line.isEmpty { Text(line).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2) }
                if let travelers = piece.travelers {
                    Text("For \(TripFormat.people(travelers, of: trip, board: store.board))").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 4)
            if let code = piece.confirmation, !code.isEmpty {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        copied = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 9.5, weight: .semibold))
                        Text(copied ? "Copied" : code).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(CalendarStyle.olive.opacity(0.13), in: .rect(cornerRadius: 6, style: .continuous))
                    .foregroundStyle(CalendarStyle.accent)
                }
                .buttonStyle(.plain)
                .help("Copy the confirmation code")
            }
        }
        .contentShape(.rect)
        .onTapGesture { model.window.piece = PieceEdit(piece: piece, isNew: false) }
        .contextMenu { menu }
    }

    /// Open it, mark it booked or not, copy its code, show its event, remove it.
    @ViewBuilder
    private var menu: some View {
        let window = model.window
        Button("Edit…", systemImage: "pencil") { window.piece = PieceEdit(piece: piece, isNew: false) }
        Button(piece.booked ? "Mark Not Booked" : "Mark Booked", systemImage: piece.booked ? "circle" : "checkmark") {
            var changed = piece
            changed.booked.toggle()
            store.savePiece(changed) { window.report($0) }
        }
        if let item = piece.eventID.flatMap({ store.board.item($0) }) {
            Button("Show on Calendar", systemImage: "calendar") {
                window.eventMenuAway(model: model).open(item, false)
            }
        }
        if let code = piece.confirmation, !code.isEmpty {
            Divider()
            Button("Copy Confirmation Code", systemImage: "doc.on.doc") { EventMenu.copy(code) }
        }
        Divider()
        Button("Remove from Trip", systemImage: "trash", role: .destructive) {
            store.deletePiece(piece) { window.report($0) }
        }
    }

    private var description: String { TripFormat.detail(piece) }
}

// MARK: Editing a trip

struct EditTripSheet: View {
    @State var trip: Trip
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        GlassDialog(
            title: "Edit Trip", symbol: "suitcase.fill",
            canSave: !trip.name.trimmingCharacters(in: .whitespaces).isEmpty && !trip.travelers.isEmpty,
            close: close,
            save: {
                store.updateTrip(trip) { model.window.report($0) }
                close()
            }
        ) {
          VStack(alignment: .leading, spacing: 14) {
            TripFields(trip: $trip)
            VStack(alignment: .leading, spacing: 4) {
                Text("Notes").foregroundStyle(.secondary)
                TextEditor(text: Binding(get: { trip.notes ?? "" }, set: { trip.notes = $0.isEmpty ? nil : $0 }))
                    .font(.body)
                    .frame(height: 70)
                    .scrollContentBackground(.hidden)
                    .padding(5)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8, style: .continuous))
            }
          }
        }
    }
}

// MARK: Attaching an event

/// The travelers' events around the trip, to make one a piece: picking one
/// reads it (`TripPrefill`) and opens the piece's editor.
struct AttachSheet: View {
    let tripID: UUID
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let board = store.board
        let trip = board.trip(tripID)?.trip
        let candidates = trip.map { board.candidates(for: $0) } ?? []
        // Flights and stays first, then the rest by time.
        let sorted = candidates.sorted { a, b in
            let (ka, kb) = (TripPrefill.kind(of: a.event) == .other ? 1 : 0, TripPrefill.kind(of: b.event) == .other ? 1 : 0)
            if ka != kb { return ka < kb }
            return a.event.start < b.event.start
        }
        GlassDialog(title: "Attach from the Calendar", symbol: "paperclip", width: 500, close: close) {
          VStack(alignment: .leading, spacing: 10) {
            Text("Events of the travelers from the day before the trip to the day after. The details are read from the event, for you to check.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if sorted.isEmpty {
                Text("Nothing on the calendar around these days.").foregroundStyle(.secondary).padding(.vertical, 20)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(sorted) { item in
                        let kind = TripPrefill.kind(of: item.event)
                        Button {
                            guard let trip else { return }
                            var piece = TripPrefill.piece(from: item.event, tripID: trip.id)
                            piece.leg = TripPrefill.role(of: piece, in: trip, home: CalendarRules.familyZone)
                            if kind == .other { piece.kind = .other }
                            // Straight on to the piece's editor, in this one's place.
                            model.window.attaching = nil
                            model.window.piece = PieceEdit(piece: piece, isNew: true)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: kind == .other ? "calendar" : kind.symbol)
                                    .foregroundStyle(kind == .other ? .secondary : CalendarStyle.olive)
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.event.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                    Text(when(item)).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if kind != .other {
                                    Text(kind.label).font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 7)
                            .padding(.horizontal, 10)
                            .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 10, style: .continuous))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 340)
          }
        }
    }

    private func when(_ item: EventItem) -> String {
        let day = TripFormat.day(item.day)
        let time = item.event.allDay ? "all day" : TripFormat.time(item.event.start, in: item.zone ?? .current)
        return [day, time, item.event.location].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: Editing a piece

/// A flight, stay or rental car: what it is, when and where, its
/// confirmation code and the rest, who it's for, and whether it's booked.
struct PieceEditor: View {
    @State var edit: PieceEdit
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    /// The event just unlinked, to put back with Undo until it's saved.
    @State private var unlinked: (id: UUID, googleID: String?, title: String)?

    private var piece: Binding<TripPiece> { $edit.piece }

    var body: some View {
        let trip = store.board.trip(edit.piece.tripID)?.trip
        let p = edit.piece
        GlassDialog(
            title: edit.isNew ? "Add \(p.kind.label)" : p.displayTitle, symbol: p.kind.symbol, width: 500,
            saveLabel: edit.isNew ? "Add" : "Save",
            remove: edit.isNew ? nil : {
                store.deletePiece(edit.piece) { model.window.report($0) }
                close()
            },
            close: close,
            save: {
                var saved = edit.piece
                saved.title = saved.title.trimmingCharacters(in: .whitespaces)
                if !saved.kind.isTravel { saved.leg = nil }
                store.savePiece(saved) { model.window.report($0) }
                close()
            }
        ) {
          VStack(alignment: .leading, spacing: 12) {
            if let eventID = p.eventID, let event = store.board.rows[eventID] {
                LinkedEvent(event: event, timed: !p.dayOnly, canLeave: !edit.isNew, unlink: unlink, leave: close)
            } else if let gone = unlinked {
                HStack(spacing: 6) {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    Text("No longer follows “\(gone.title)”.").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Button("Undo") {
                        edit.piece.eventID = gone.id
                        edit.piece.eventGoogleID = gone.googleID
                        unlinked = nil
                    }
                    .buttonStyle(.link)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                GridRow {
                    label("Kind")
                    Picker("", selection: piece.kind) {
                        ForEach(PieceKind.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                GridRow {
                    label("Name")
                    TextField(p.kind == .stay ? "Hotel Arenal Kioro" : "Flight to San José", text: piece.title)
                        .textFieldStyle(.glass)
                }
                if p.kind.isTravel {
                    GridRow {
                        label("Fills")
                        Picker("", selection: piece.leg) {
                            Text("Getting there").tag(LegRole?.some(.out))
                            Text("Moving on").tag(LegRole?.some(.between))
                            Text("Getting home").tag(LegRole?.some(.back))
                            Text("Nothing in particular").tag(LegRole?.none)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    GridRow {
                        label("From")
                        place(piece.fromPlace, zone: piece.fromZone, prompt: "SFO", trip: trip)
                    }
                    GridRow {
                        label("To")
                        place(piece.toPlace, zone: piece.toZone, prompt: "San José", trip: trip)
                    }
                } else if p.kind == .stay {
                    GridRow {
                        label("Where")
                        place(piece.toPlace, zone: piece.toZone, prompt: "La Fortuna", trip: trip)
                    }
                }
                if !p.dayOnly {
                    GridRow {
                        label(p.kind == .stay ? "Check in" : p.kind == .car ? "Pickup" : "Leaves")
                        time(\.start, zone: p.kind == .stay ? p.endZone : p.startZone)
                    }
                    GridRow {
                        label(p.kind == .stay ? "Check out" : p.kind == .car ? "Return" : "Arrives")
                        time(\.end, zone: p.endZone)
                    }
                }
                GridRow {
                    label("Confirmation")
                    TextField("Code", text: Binding(
                        get: { edit.piece.confirmation ?? "" },
                        set: { edit.piece.confirmation = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.glass)
                    .font(.system(.body, design: .monospaced))
                }
                ForEach(p.kind.fields, id: \.key) { field in
                    GridRow {
                        label(field.label)
                        TextField("", text: Binding(
                            get: { edit.piece.details[field.key] ?? "" },
                            set: { edit.piece.details[field.key] = $0.isEmpty ? nil : $0 }
                        ))
                        .textFieldStyle(.glass)
                    }
                }
                GridRow {
                    label("Notes")
                    TextField("", text: Binding(
                        get: { edit.piece.details["notes"] ?? "" },
                        set: { edit.piece.details["notes"] = $0.isEmpty ? nil : $0 }
                    ), axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.glass)
                }
                if let trip, trip.travelers.count > 1 {
                    GridRow(alignment: .top) {
                        label("For")
                        TravelerToggles(selected: Binding(
                            get: { edit.piece.travelers ?? trip.travelers },
                            set: { edit.piece.travelers = Set($0) == Set(trip.travelers) ? nil : $0 }
                        ), allowed: trip.travelers)
                    }
                }
                GridRow {
                    label("")
                    Toggle("Booked", isOn: piece.booked)
                        .help("Off: planned, not locked in yet")
                }
            }
          }
        }
    }

    /// Stop following the event: its times become the piece's own to edit.
    private func unlink() {
        guard let id = edit.piece.eventID else { return }
        unlinked = (id, edit.piece.eventGoogleID, store.board.rows[id]?.title ?? "the event")
        edit.piece.eventID = nil
        edit.piece.eventGoogleID = nil
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
    }

    /// A place and the zone its times are in.
    private func place(_ place: Binding<String?>, zone: Binding<String?>, prompt: String, trip: Trip?) -> some View {
        HStack {
            TextField(prompt, text: Binding(get: { place.wrappedValue ?? "" }, set: { place.wrappedValue = $0.isEmpty ? nil : $0 }))
                .textFieldStyle(.glass)
                .onSubmit {
                    // An airport code sets its zone.
                    if let code = place.wrappedValue?.uppercased(), let airport = TripPrefill.airports[code] { zone.wrappedValue = airport.zone }
                }
            Picker("", selection: zone) {
                Text("Home time").tag(String?.none)
                ForEach(TripFormat.zones(for: trip, keeping: [edit.piece.fromZone, edit.piece.toZone].compactMap { $0 }), id: \.self) { id in
                    Text(CalendarRules.clockName(TimeZone(identifier: id) ?? .current)).tag(String?.some(id))
                }
            }
            .labelsHidden()
            .frame(width: 150)
            .help("The clock its times are in")
        }
    }

    /// A date and time, in the zone of that end. While the piece follows an
    /// event, the event's time, to read: a picker there would be overwritten.
    @ViewBuilder private func time(_ key: WritableKeyPath<TripPiece, Date?>, zone: TimeZone?) -> some View {
        if edit.piece.eventID != nil, let date = edit.piece[keyPath: key] {
            HStack(spacing: 6) {
                Text(TripFormat.moment(date, in: zone))
                Image(systemName: "link").font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            .help("From the calendar event. Unlink it to set this here.")
        } else {
            picker(key, zone: zone)
        }
    }

    private func picker(_ key: WritableKeyPath<TripPiece, Date?>, zone: TimeZone?) -> some View {
        DatePicker("", selection: Binding(
            get: { edit.piece[keyPath: key] ?? edit.piece.start ?? Date() },
            set: { edit.piece[keyPath: key] = $0 }
        ), displayedComponents: [.date, .hourAndMinute])
        .labelsHidden()
        .environment(\.timeZone, zone ?? CalendarRules.familyZone)
        .fixedSize()
    }
}

/// The calendar event a booking follows, at the top of its editor: what it
/// is and when, a click to read it, and a way to stop following it.
private struct LinkedEvent: View {
    let event: CalEvent
    /// Whether the piece has times (that come from the event).
    let timed: Bool
    /// Whether closing the editor to show the event loses nothing.
    let canLeave: Bool
    let unlink: () -> Void
    let leave: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var reading = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "calendar")
                .font(.system(size: 14))
                .foregroundStyle(CalendarStyle.accent)
                .frame(width: 20)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("From your calendar").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Button { reading = true } label: {
                    HStack(spacing: 4) {
                        Text(event.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Read the event")
                .popover(isPresented: $reading, arrowEdge: .bottom) { reader }
                Text(timed ? "Its times follow the event. Change them there, or unlink." : "It stays with the event if that moves.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Menu {
                if canLeave { Button("Show on Calendar", systemImage: "calendar", action: show) }
                Button("Unlink from Event", systemImage: "link.badge.minus", action: unlink)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .controlSize(.small)
            .fixedSize()
            .help("More")
        }
        .padding(10)
        .background(CalendarStyle.card.opacity(0.62), in: .rect(cornerRadius: 12, style: .continuous))
        .contentShape(.rect)
        .contextMenu {
            Button("Read the Event", systemImage: "text.alignleft") { reading = true }
            if canLeave { Button("Show on Calendar", systemImage: "calendar", action: show) }
            Divider()
            Button("Unlink from Event", systemImage: "link.badge.minus", action: unlink)
        }
    }

    /// The event as it came: when, where, and the notes the details were read from.
    private var reader: some View {
        let zone = event.locationZone.flatMap(TimeZone.init(identifier:))
        return VStack(alignment: .leading, spacing: 8) {
            Text(event.title).font(.system(size: 14, weight: .semibold))
            Text(when(zone)).font(.callout).foregroundStyle(.secondary)
            if let place = event.location, !place.isEmpty {
                Label(place, systemImage: "mappin.and.ellipse").font(.callout).textSelection(.enabled)
            }
            if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                Divider()
                ScrollView {
                    Text(notes).font(.system(size: 12)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 260)
            }
            if canLeave {
                Button("Show on Calendar", systemImage: "calendar", action: show)
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
    }

    private func when(_ zone: TimeZone?) -> String {
        if event.allDay {
            let utc = CalendarRules.utc
            let first = Day(event.start, in: utc)
            let last = event.end.map { Day($0.addingTimeInterval(-1), in: utc) } ?? first
            return TripFormat.dates(first, last) + " · all day"
        }
        let start = TripFormat.moment(event.start, in: zone)
        guard let end = event.end else { return start }
        return "\(start) – \(TripFormat.moment(end, in: zone))"
    }

    /// Off to the event's day, with its card open, closing the editor.
    private func show() {
        reading = false
        guard let item = store.board.item(event.id) else { return }
        leave()
        model.window.day = item.day
        let anchor = GridAnchor.home(item)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [model, store] in
            model.window.open(item, anchor: anchor, in: store)
        }
    }
}

// MARK: The applet's line

/// At the top of the applet's day: the trip you're on ("Day 4 of 9 ·
/// Costa Rica · 2:14 pm, 12:14 pm at home") with what's next, or one coming
/// within two weeks with things still to book.
struct AppletTripLine: View {
    let now: Date
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    static func trip(on board: Board, me: String?, now: Date) -> TripView? {
        let today = Day(now)
        let mine = board.trips.filter { v in me.map(v.trip.travelers.contains) ?? true }
        if let on = mine.first(where: { $0.trip.contains(today) }) { return on }
        return mine.first { v in
            v.trip.start > today && today.days(to: v.trip.start, in: CalendarRules.utc) <= 14 && v.openCount > 0
        }
    }

    var body: some View {
        if let view = Self.trip(on: store.board, me: model.me, now: now) {
            let trip = view.trip
            let today = Day(now)
            Button {
                model.window.day = trip.contains(today) ? today : trip.start
                model.showWindow()
                // Once the window's up with the band drawn.
                model.showTrip(trip.id, after: 0.6)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "suitcase.fill").foregroundStyle(CalendarStyle.olive).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headline(view, today: today)).font(.system(size: 13, weight: .semibold))
                        if let detail = detail(view, today: today) {
                            Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    if let code = next(view)?.confirmation {
                        Text(code).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(CalendarStyle.olive.opacity(0.13), in: .rect(cornerRadius: 5))
                            .foregroundStyle(CalendarStyle.accent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Open the trip")
            .contextMenu {
                Button("Open in Calendar", systemImage: "macwindow") {
                    model.window.day = trip.contains(today) ? today : trip.start
                    model.showWindow()
                    model.showTrip(trip.id, after: 0.6)
                }
                if let code = next(view)?.confirmation, !code.isEmpty {
                    Button("Copy Confirmation Code", systemImage: "doc.on.doc") { EventMenu.copy(code) }
                }
            }
            Rectangle().fill(CalendarStyle.line).frame(height: 1)
        }
    }

    private func headline(_ view: TripView, today: Day) -> String {
        let trip = view.trip
        guard trip.contains(today) else {
            let days = today.days(to: trip.start, in: CalendarRules.utc)
            return ["\(trip.name) in \(days) day\(days == 1 ? "" : "s")", view.openLabel].compactMap { $0 }.joined(separator: " · ")
        }
        var parts = ["Day \(trip.dayNumber(today)) of \(trip.length)", trip.name]
        if let me = model.me, let zone = view.zone(for: me, on: today),
           zone.secondsFromGMT(for: now) != CalendarRules.familyZone.secondsFromGMT(for: now) {
            parts.append("\(TripFormat.time(now, in: zone)) (\(TripFormat.time(now, in: CalendarRules.familyZone)) home)")
        }
        return parts.joined(separator: " · ")
    }

    /// The next way of getting somewhere, or tonight's bed.
    private func next(_ view: TripView) -> TripPiece? {
        view.trip.pieces.filter { $0.kind.isTravel && ($0.start ?? .distantPast) > now }.min { ($0.start ?? now) < ($1.start ?? now) }
    }

    private func detail(_ view: TripView, today: Day) -> String? {
        let trip = view.trip
        guard trip.contains(today) else {
            return view.open.prefix(3).map { $0.title() }.joined(separator: ", ")
        }
        var parts: [String] = []
        if let next = next(view), let start = next.start {
            let day = Trips.startDay(next, home: CalendarRules.familyZone)
            let when = day == today ? TripFormat.time(start, in: next.startZone) : "\(day.map(TripFormat.day) ?? "") \(TripFormat.time(start, in: next.startZone))"
            parts.append("Next: \(next.displayTitle), \(when)")
        }
        let tonight = trip.pieces.first { $0.kind == .stay && Trips.nights($0, home: CalendarRules.familyZone).contains(today) }
        if let tonight { parts.append("Tonight: \(tonight.displayTitle)") } else if today != trip.end { parts.append("Tonight: nowhere yet") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
