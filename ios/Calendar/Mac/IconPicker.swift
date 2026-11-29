import SwiftUI

// Picking a trip's or starred event's icon (Shared/Icons.swift): a click on
// the icon of a Starred row opens the picker off it; Change Icon… in a right-
// click menu opens it over the window; the trip sheets have a well of their
// own. The family's: whoever picks, everyone sees it.

/// What an icon is being picked for.
enum IconSubject: Hashable {
    case trip(UUID)
    case event(EventItem)
}

/// The icons in their groups, found by plain words, the one picked marked.
/// "Use Guess" goes back to what the title suggests.
struct IconPicker: View {
    /// The id picked, nil for the guess.
    let picked: String?
    /// What the title suggests, shown on Use Guess.
    let guess: IconChoice?
    /// Drawn when there's no guess either: the suitcase or the star.
    let fallback: String
    let pick: (String?) -> Void
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        let found = Icons.search(query)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search: ski, recital, bday…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onSubmit { if let first = found.first { pick(first.id) } }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8, style: .continuous))
            .padding(10)

            ScrollView {
                if found.isEmpty {
                    Text("No icon for “\(query)”").foregroundStyle(.secondary).padding(.vertical, 30)
                }
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(IconGroup.allCases) { group in
                        let icons = found.filter { $0.group == group }
                        if !icons.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                SidebarHeading(group.label).padding(.horizontal, 4)
                                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 8), spacing: 4) {
                                    ForEach(icons) { icon in
                                        IconCell(icon: icon, selected: icon.id == picked) { pick(icon.id) }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
            .frame(height: 300)

            Divider()
            Button { pick(nil) } label: {
                HStack(spacing: 8) {
                    Image(systemName: guess?.symbol ?? fallback)
                        .foregroundStyle(CalendarStyle.olive)
                        .frame(width: 18)
                    Text(guess.map { "Use Guess: \($0.name)" } ?? "Use the Default")
                    Spacer()
                    if picked == nil { Image(systemName: "checkmark").foregroundStyle(CalendarStyle.olive) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .help("The icon the title suggests, changing with it")
        }
        .frame(width: 300)
        .onAppear { searching = true }
    }
}

private struct IconCell: View {
    let icon: IconChoice
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon.symbol)
                .font(.system(size: 15))
                .foregroundStyle(selected ? Color.white : CalendarStyle.olive)
                .frame(width: 32, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? AnyShapeStyle(CalendarStyle.olive) : AnyShapeStyle(Color.primary.opacity(hover ? 0.08 : 0)))
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(icon.name)
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The picker for a trip or event as it is in the store: what's picked,
/// the guess, and a pick saved at once.
struct StoredIconPicker: View {
    let subject: IconSubject
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let report: (String) -> Void = { model.window.report($0) }
        switch subject {
        case .trip(let id):
            if let trip = store.board.trip(id)?.trip ?? store.snapshot.trips.first(where: { $0.id == id }) {
                IconPicker(picked: trip.icon, guess: Icons.guess(trip.name, in: IconGroup.forTrips), fallback: Icons.tripSymbol) { icon in
                    withAnimation(.snappy) { store.setIcon(icon, of: trip, report: report) }
                    done()
                }
            }
        case .event(let item):
            IconPicker(picked: store.pickedIcon(item), guess: Icons.guess(store.board.opened(item).event.title), fallback: Icons.eventSymbol) { icon in
                withAnimation(.snappy) { store.setIcon(icon, of: item, report: report) }
                done()
            }
        }
    }
}

/// A Starred row's icon: a click opens the picker off it.
struct IconWell: View {
    let subject: IconSubject
    let symbol: String
    @State private var open = false
    @State private var hover = false

    var body: some View {
        Button { open.toggle() } label: {
            Image(systemName: symbol)
                .foregroundStyle(CalendarStyle.olive)
                .frame(width: 20, height: 18)
                .background {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(hover || open ? 0.08 : 0))
                        .padding(-2)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Change Icon")
        .accessibilityLabel("Change Icon")
        .popover(isPresented: $open, arrowEdge: .trailing) {
            StoredIconPicker(subject: subject) { open = false }
        }
    }
}

/// Change Icon… from a right-click menu: the picker over the window (in a
/// trip's card when it's that trip's).
struct IconDialog: View {
    let subject: IconSubject
    let close: () -> Void
    @Environment(CalendarStore.self) private var store

    var body: some View {
        GlassDialog(title: title, symbol: "square.grid.3x3", width: 340, close: close) {
            StoredIconPicker(subject: subject, done: close)
        }
    }

    private var title: String {
        switch subject {
        case .trip(let id): "Icon for “\(store.board.trip(id)?.trip.name ?? "Trip")”"
        case .event(let item): "Icon for “\(store.board.opened(item).title)”"
        }
    }
}

/// The well in the New and Edit Trip sheets: the trip's icon, picked or
/// guessed as its name is typed, a click for the picker.
struct TripIconField: View {
    @Binding var trip: Trip
    @State private var open = false

    var body: some View {
        let guess = Icons.guess(trip.name, in: IconGroup.forTrips)
        let shown = Icons.choice(trip.icon) ?? guess
        Button { open.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: shown?.symbol ?? Icons.tripSymbol)
                    .font(.system(size: 15))
                    .foregroundStyle(CalendarStyle.olive)
                    .frame(width: 30, height: 26)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 7, style: .continuous))
                Text(trip.icon == nil ? (guess.map { "\($0.name), from the name" } ?? "Suitcase") : (shown?.name ?? ""))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Change Icon")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            IconPicker(picked: trip.icon, guess: guess, fallback: Icons.tripSymbol) { icon in
                trip.icon = icon
                open = false
            }
        }
    }
}

extension WindowState {
    /// Change Icon… from a menu: one for the trip whose card is open shows
    /// in its card; any other, over the window.
    func pickIcon(_ subject: IconSubject) {
        switch subject {
        case .trip(let id):
            readyForTripDialog(.trip(id))
        case .event:
            closeCard()
            tripCard = nil
            closeTripDialog()
        }
        iconFor = subject
    }
}
