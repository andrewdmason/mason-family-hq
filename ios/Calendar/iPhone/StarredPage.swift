import SwiftUI

// Up Next on the phone, the Mac sidebar's lists in one sheet: the tray in
// the top bar (badged with how many conflicts there are) opens the clashes
// on your calendar and the kids' in the next 30 days with the events you've
// flagged, then the big days you've starred and the trips you're going on,
// however far ahead, each with its icon, when it is and how long until,
// then the trips the calendar suggests. A conflict is one tap, to its day
// and time on the calendar, where it's sorted out; a swipe keeps both, or
// unflags. A tap on an icon picks another. The rules are Shared/Pending.swift,
// Shared/Flags.swift, Shared/Stars.swift and Shared/Icons.swift; the Mac's
// version is its sidebar (Mac/SidebarPending.swift, Mac/SidebarStarred.swift).

/// From the tray: conflicts, what's starred, the suggested trips, and a
/// new trip.
struct UpNextSheet: View {
    let me: String?
    @Environment(CalendarStore.self) private var store
    @Environment(CalendarNav.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var path: [TripRef] = []
    @State private var making: Trip?
    @State private var picking: IconSubject?

    private var report: (String) -> Void { { nav.problem = $0 } }

    var body: some View {
        let today = Day.today()
        let conflicts = store.conflictList(today: today)
        let entries = store.starredList(today: today)
        let suggestions = store.board.suggestions.sorted { $0.start < $1.start }
        NavigationStack(path: $path) {
            List {
                if !conflicts.isEmpty {
                    Section("Conflicts") {
                        ForEach(conflicts) { entry in
                            switch entry {
                            case .clash(let clash):
                                ClashRow(clash: clash)
                                    .contentShape(.rect)
                                    .onTapGesture { go(clash) }
                                    .swipeActions {
                                        Button("Keep Both", systemImage: "checkmark.circle") {
                                            withAnimation { store.keep(clash.pair, report: report) }
                                        }
                                        .tint(CalendarStyle.olive)
                                    }
                            case .flag(let item):
                                FlaggedRow(item: item, me: me)
                                    .contentShape(.rect)
                                    .onTapGesture {
                                        nav.reveal(item.day, minutes: item.event.allDay ? nil : CalendarRules.minutes(item.event.start, in: item.calendar()))
                                    }
                                    .swipeActions {
                                        Button("Unflag", systemImage: "exclamationmark.triangle") {
                                            withAnimation { store.toggleFlag(item, report: report) }
                                        }
                                        .tint(CalendarStyle.amber)
                                    }
                            }
                        }
                    }
                }
                Section("Starred") {
                if entries.isEmpty {
                    Text("Star the big days to keep them here, counting down: long-press an event and choose Star, or tap the star on its card. Trips you're going on are starred for you.")
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                }
                ForEach(entries) { entry in
                    switch entry {
                    case .event(let item):
                        StarredEventRow(item: item, today: today, me: me) { picking = .event(item) }
                            .contentShape(.rect)
                            .onTapGesture { nav.show(item, in: store) }
                            .swipeActions {
                                Button("Unstar", systemImage: "star.slash") {
                                    withAnimation { store.toggleStar(item, report: report) }
                                }
                                .tint(CalendarStyle.olive)
                            }
                    case .trip(let view):
                        StarredTripRow(view: view, today: today) { picking = .trip(view.id) }
                            .contentShape(.rect)
                            .onTapGesture { path.append(TripRef(id: view.id)) }
                            .swipeActions {
                                Button("Unstar", systemImage: "star.slash") {
                                    withAnimation { store.setStar(view.trip, false, report: report) }
                                }
                                .tint(CalendarStyle.olive)
                            }
                    }
                }
                }
                if !suggestions.isEmpty {
                    Section("Suggested trips") {
                        ForEach(suggestions) { s in
                            NavigationLink(value: SuggestionRef(key: s.key)) { SuggestionListRow(suggestion: s) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Up Next")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: TripRef.self) { ref in
                TripPage(id: ref.id, me: me)
            }
            .navigationDestination(for: SuggestionRef.self) { ref in
                SuggestionPage(key: ref.key) { trip in making = trip }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Trip", systemImage: "plus") {
                        making = Trip(name: "", start: today, end: today.adding(days: 2), travelers: me.map { [$0] } ?? [])
                    }
                }
            }
            .sheet(item: $making) { trip in
                TripForm(trip: trip, isNew: true) { made in
                    // In a suggestion's place, when it was made from one.
                    path = [TripRef(id: made.id)]
                }
            }
            .sheet(item: $picking) { subject in
                StoredIconSheet(subject: subject)
            }
        }
        .presentationBackground { CalendarStyle.ground.opacity(0.82).background(.ultraThinMaterial) }
    }
}

extension UpNextSheet {
    /// A clash: to its day, with where they overlap in view (a Tight one's:
    /// where the first ends).
    private func go(_ clash: PendingConflict) {
        let a = clash.a.event, b = clash.b.event
        let from = clash.tight != nil ? (a.end ?? a.start) : max(a.start, b.start)
        nav.reveal(clash.a.day, minutes: a.allDay && b.allDay ? nil : CalendarRules.minutes(from, in: clash.a.calendar()))
    }
}

/// "Tue, Dec 8": a row's day.
private func rowDate(_ day: Day) -> String {
    day.at(minutes: 12 * 60).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
}

/// One clash, as the Mac's sidebar has it: whose, the two titles, and the
/// time they share (a Tight one: the drive and the time there is for it).
private struct ClashRow: View {
    let clash: PendingConflict
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let (a, b) = (clash.a, clash.b)
        HStack(spacing: 12) {
            Avatar(member: store.board.member(clash.pair.member), size: 34)
            VStack(alignment: .leading, spacing: 2) {
                (Text(a.title) + Text(" & ").foregroundStyle(.secondary) + Text(b.title))
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                HStack(spacing: 5) {
                    if clash.tight != nil {
                        Text("Tight")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CalendarStyle.amber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(CalendarStyle.amber.opacity(0.15), in: .capsule)
                    }
                    Text(overlap).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(clash.tight == nil ? "Conflict" : "Tight"): \(a.title) and \(b.title), \(overlap)")
        .accessibilityAddTraits(.isButton)
    }

    /// "Thu, Dec 10 · 5:30pm – 6pm", or "Wed, Dec 2 · 22 min drive, 15 min".
    private var overlap: String {
        if let tight = clash.tight {
            return "\(rowDate(clash.b.day)) · \(Travel.length(tight.drive)) drive, \(tight.gap) min"
        }
        let calendar = clash.a.calendar()
        let date = rowDate(clash.a.day)
        if clash.a.event.allDay || clash.b.event.allDay { return date }
        let from = max(clash.a.event.start, clash.b.event.start)
        let ends = [clash.a.event, clash.b.event].map { $0.end ?? $0.start.addingTimeInterval(2 * 3600) }
        let to = min(ends[0], ends[1])
        return "\(date) · \(CalendarRules.shortClock(from, in: calendar)) – \(CalendarRules.shortClock(to, in: calendar))"
    }
}

/// An event you flagged: the ⚠️, its title, when, and the face of whoever's
/// it is when it isn't yours.
private struct FlaggedRow: View {
    let item: EventItem
    let me: String?
    @Environment(CalendarStore.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15))
                .foregroundStyle(CalendarStyle.amber)
                .frame(width: 34, height: 34)
                .background(CalendarStyle.amber.opacity(0.14), in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.semibold)).lineLimit(2)
                Text(when).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if item.event.memberEmail != me {
                Avatar(member: store.board.member(item.event.memberEmail), size: 22)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Flagged: \(item.title), \(when)")
        .accessibilityAddTraits(.isButton)
    }

    /// "Tue, Dec 8 · 9am – 10am"; just the day for an all-day event.
    private var when: String {
        let date: String
        if let last = item.through, last != item.day {
            date = TripFormat.dates(item.day, last)
        } else {
            date = rowDate(item.day)
        }
        return item.event.allDay ? date : "\(date) · \(CalendarRules.timeRange(item.event, in: item.calendar()))"
    }
}

/// A row's icon: a tap picks another.
private struct IconButton: View {
    let symbol: String
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(CalendarStyle.olive)
                .frame(width: 34, height: 34)
                .background(CalendarStyle.olive.opacity(0.1), in: .rect(cornerRadius: 9, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change Icon")
    }
}

/// A starred event: its icon, the words, the day and how long until, and
/// the face of whoever's it is when it isn't yours.
private struct StarredEventRow: View {
    let item: EventItem
    let today: Day
    let me: String?
    let pick: () -> Void
    @Environment(CalendarStore.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            IconButton(symbol: store.icon(of: item)?.symbol ?? Icons.eventSymbol, pick: pick)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.semibold)).lineLimit(1)
                Text(when).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if item.event.memberEmail != me {
                Avatar(member: store.board.member(item.event.memberEmail), size: 22)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// "Sat, Dec 6 · in 7 days"; "Dec 20 – 23 · now" for days that have
    /// begun; "Today · 7pm" for later today.
    private var when: String {
        let e = item.event
        if !e.allDay, item.day == today {
            return "Today · \(CalendarRules.shortClock(e.start, in: item.calendar()))"
        }
        let date: String
        if let last = item.through, last != item.day {
            date = TripFormat.dates(item.day, last)
        } else {
            date = item.day.at(minutes: 12 * 60).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return "\(date) · \(Stars.countdown(from: today, to: item.day))"
    }
}

/// A trip: its icon, name, days and how long until, and what's still to book.
private struct StarredTripRow: View {
    let view: TripView
    let today: Day
    let pick: () -> Void

    var body: some View {
        let trip = view.trip
        HStack(spacing: 12) {
            IconButton(symbol: Icons.icon(of: trip)?.symbol ?? Icons.tripSymbol, pick: pick)
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.name.isEmpty ? "Untitled trip" : trip.name).font(.body.weight(.semibold)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            // Who's going is on its page: the row keeps room for when.
            if let label = view.openLabel {
                Text(label)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(CalendarStyle.amber, in: .capsule)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var subtitle: String {
        let trip = view.trip
        let when = TripFormat.dates(trip.start, trip.end)
        if trip.contains(today) { return "\(when) · Day \(trip.dayNumber(today)) of \(trip.length)" }
        return "\(when) · \(Stars.countdown(from: today, to: trip.start))"
    }
}

// MARK: Picking an icon

/// The icons in their groups, searched by plain words, the one picked
/// marked; Use Guess goes back to what the title suggests.
struct IconGrid: View {
    let picked: String?
    let guess: IconChoice?
    let fallback: String
    let pick: (String?) -> Void
    @State private var query = ""

    var body: some View {
        let found = Icons.search(query)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button { pick(nil) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: guess?.symbol ?? fallback)
                            .font(.system(size: 17))
                            .foregroundStyle(CalendarStyle.olive)
                            .frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(guess.map { "Use Guess: \($0.name)" } ?? "Use the Default").font(.body.weight(.medium))
                            Text("From the title, changing with it").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if picked == nil { Image(systemName: "checkmark").foregroundStyle(CalendarStyle.olive).fontWeight(.semibold) }
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                if found.isEmpty {
                    Text("No icon for “\(query)”").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 30)
                }
                ForEach(IconGroup.allCases) { group in
                    let icons = found.filter { $0.group == group }
                    if !icons.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.label.uppercased()).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], spacing: 8) {
                                ForEach(icons) { icon in
                                    let selected = icon.id == picked
                                    Button { pick(icon.id) } label: {
                                        Image(systemName: icon.symbol)
                                            .font(.system(size: 20))
                                            .foregroundStyle(selected ? Color.white : CalendarStyle.olive)
                                            .frame(width: 46, height: 44)
                                            .background(
                                                selected ? AnyShapeStyle(CalendarStyle.olive) : AnyShapeStyle(Color.primary.opacity(0.05)),
                                                in: .rect(cornerRadius: 10, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(icon.name)
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ski, recital, bday…")
        .navigationTitle("Icon")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The picker for a trip or event as it is in the store, saved at once.
struct StoredIconSheet: View {
    let subject: IconSubject
    @Environment(CalendarStore.self) private var store
    @Environment(CalendarNav.self) private var nav
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let report: (String) -> Void = { nav.problem = $0 }
        NavigationStack {
            Group {
                switch subject {
                case .trip(let id):
                    if let trip = store.board.trip(id)?.trip {
                        IconGrid(picked: trip.icon, guess: Icons.guess(trip.name, in: IconGroup.forTrips), fallback: Icons.tripSymbol) { icon in
                            store.setIcon(icon, of: trip, report: report)
                            dismiss()
                        }
                    }
                case .event(let item):
                    IconGrid(picked: store.pickedIcon(item), guess: Icons.guess(store.board.opened(item).event.title), fallback: Icons.eventSymbol) { icon in
                        store.setIcon(icon, of: item, report: report)
                        dismiss()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground { CalendarStyle.ground.opacity(0.82).background(.ultraThinMaterial) }
    }
}

/// The Icon row in a trip's form: the trip's icon, picked or guessed as its
/// name is typed, a tap for the picker.
struct TripIconRow: View {
    @Binding var trip: Trip

    var body: some View {
        let guess = Icons.guess(trip.name, in: IconGroup.forTrips)
        let shown = Icons.choice(trip.icon) ?? guess
        NavigationLink {
            TripIconPage(trip: $trip, guess: guess)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: shown?.symbol ?? Icons.tripSymbol)
                    .foregroundStyle(CalendarStyle.olive)
                    .frame(width: 28)
                Text("Icon")
                Spacer()
                Text(trip.icon == nil ? (guess.map { "\($0.name), from the name" } ?? "Suitcase") : (shown?.name ?? ""))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The picker pushed from a trip's form: a pick goes back to the form.
private struct TripIconPage: View {
    @Binding var trip: Trip
    let guess: IconChoice?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        IconGrid(picked: trip.icon, guess: guess, fallback: Icons.tripSymbol) { icon in
            trip.icon = icon
            dismiss()
        }
    }
}
