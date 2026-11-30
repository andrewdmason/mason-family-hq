import Contacts
import SwiftUI

// People from outside the family, as both the Mac's card and the phone's
// draw them: a face, rows of chips, and the device's Contacts to find them
// in. Each card has its own row of chips and way to invite (Mac/GuestViews,
// iPhone/GuestViews).

/// Someone the invite field offers.
struct GuestSuggestion: Identifiable, Hashable {
    var email: String
    var name: String?
    /// Invited to the family's events before, rather than found in Contacts.
    var past: Bool
    var id: String { email }

    var guest: GoogleGuest { GoogleGuest(email: email, responseStatus: "needsAction", displayName: name) }
}

extension GoogleGuest {
    /// "Going", "Maybe", "Not going", "Hasn't answered".
    var answerLabel: String {
        switch responseStatus {
        case "accepted": "Going"
        case "tentative": "Maybe"
        case "declined": "Not going"
        default: "Hasn't answered"
        }
    }
}

/// People from outside the family invited to one of the family's events: a
/// pair of people and how many haven't said no ("👥 2"), just the people
/// where the card is narrow, faded when every one of them has said no. On the
/// Mac the pointer over the card names them, with their answers.
struct GuestMark: View {
    struct Mark: Equatable {
        var count: Int
        var allDeclined: Bool
        var names: String
    }

    let mark: Mark
    let compact: Bool

    static func of(_ item: EventItem, in board: Board) -> Mark? {
        let family = board.family
        guard let mark = CalendarRules.guestMark(item.event, family: family) else { return nil }
        let names = CalendarRules.guestSummary(CalendarRules.outsideGuests(item.event, family: family))
        return Mark(count: mark.count, allDeclined: mark.allDeclined, names: names)
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "person.2.fill").font(.system(size: 8.5))
            if !compact, !mark.allDeclined {
                Text("\(mark.count)").font(.system(size: 10, weight: .medium)).monospacedDigit()
            }
        }
        .opacity(mark.allDeclined ? 0.45 : 1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mark.allDeclined ? "Everyone invited said no" : "\(mark.count) invited")
    }
}

/// A guest as a chip: their face with its answer, then their name, struck
/// through and faded once they've said no.
struct GuestChipLabel: View {
    let guest: GoogleGuest
    var face: CGFloat = 20
    var height: CGFloat = 26
    var font: Font = .caption.weight(.medium)
    /// The event's organizer, said after their name.
    var organizer = false

    var body: some View {
        HStack(spacing: 5) {
            GuestFace(guest: guest, size: face)
            Text(guest.name)
                .font(font)
                .lineLimit(1)
                .strikethrough(guest.declined, color: .secondary)
            if organizer {
                Text("organizer").font(font).fontWeight(.regular).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.leading, 3)
        .padding(.trailing, height * 0.35)
        .frame(height: height)
        .background(Color.primary.opacity(0.05), in: .capsule)
        .opacity(guest.declined ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(organizer ? "\(guest.name), organizer" : "\(guest.name), \(guest.answerLabel)")
    }
}

/// A guest's face: their Contacts photo when the Mac has one, else their
/// initials, with a small mark for their answer.
struct GuestFace: View {
    let guest: GoogleGuest
    var size: CGFloat = 20
    var badge = true
    private var contacts: GuestContacts { .shared }

    var body: some View {
        Group {
            if let photo = contacts.photo(guest.email) {
                Image(platformImage: photo).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.35)
                    Text(guest.initials)
                        .font(.system(size: size * (guest.initials.count > 1 ? 0.38 : 0.46), weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .overlay(alignment: .bottomTrailing) {
            if badge, let mark = Self.mark(guest.responseStatus) {
                Image(systemName: mark.symbol)
                    .font(.system(size: size * 0.3, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.5, height: size * 0.5)
                    .background(mark.color, in: .circle)
                    .overlay(Circle().strokeBorder(CalendarStyle.card, lineWidth: 1.2))
                    .offset(x: size * 0.12, y: size * 0.12)
            }
        }
    }

    static func mark(_ status: String) -> (symbol: String, color: Color)? {
        switch status {
        case "accepted": ("checkmark", CalendarStyle.olive)
        case "tentative": ("questionmark", CalendarStyle.amber)
        case "declined": ("xmark", .secondary)
        default: nil
        }
    }
}

/// Chips in rows, as many to a row as fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

/// The device's Contacts, read when the invite field first opens (which is
/// when the Mac or the phone asks whether Calendar may), for names to search
/// and faces for the chips. Nothing is written to Contacts, and nothing
/// leaves the device but the address of whoever is invited.
@MainActor @Observable
final class GuestContacts {
    static let shared = GuestContacts()

    struct Person: Hashable, Sendable {
        var name: String
        var email: String
        var id: String
    }

    private(set) var status = CNContactStore.authorizationStatus(for: .contacts)
    private(set) var people: [Person] = []
    private var byEmail: [String: Person] = [:]
    private var photos: [String: PlatformImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var loading = false

    private init() {
        // Already allowed: read them now, for the chips' faces.
        if allowed { Task { await load() } }
    }

    /// Whether they can be read: all of them, or (on the phone) the ones
    /// picked to share.
    var allowed: Bool {
        #if os(iOS)
        status == .authorized || status == .limited
        #else
        status == .authorized
        #endif
    }

    /// Not allowed, and asking again won't help: Settings has the switch.
    var refused: Bool { status == .denied || status == .restricted }

    /// Any word of the name, or the email, starting with what's typed.
    nonisolated static func matches(_ name: String, _ email: String, _ query: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix(query) || email.lowercased().hasPrefix(query)
            || name.split(separator: " ").contains { $0.hasPrefix(query) }
    }

    /// Who the invite field offers for what's typed: people invited to the
    /// family's events before (the five nearest when nothing's typed), then
    /// Contacts, each once, leaving out the family and whoever's already on.
    func suggestions(_ query: String, guests: [GoogleGuest], family: [Member], past: () -> [GoogleGuest]) -> [GuestSuggestion] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let taken = Set(guests.map { $0.email.lowercased() } + family.map { $0.email.lowercased() })
        var out: [GuestSuggestion] = []
        func add(_ s: GuestSuggestion) {
            guard !taken.contains(s.email), !CalendarRules.isCalendarAddress(s.email),
                  !out.contains(where: { $0.email == s.email }) else { return }
            out.append(s)
        }
        let before = past().filter { q.isEmpty || Self.matches($0.name, $0.email, q) }
        for guest in before.prefix(q.isEmpty ? 5 : 4) {
            add(GuestSuggestion(email: guest.email.lowercased(), name: guest.displayName ?? person(guest.email)?.name, past: true))
        }
        if !q.isEmpty {
            for found in matches(q).prefix(8) {
                add(GuestSuggestion(email: found.email, name: found.name.isEmpty ? nil : found.name, past: false))
            }
        }
        return Array(out.prefix(6))
    }

    /// Asks the first time, then reads.
    func ask() async {
        if status == .notDetermined {
            _ = try? await CNContactStore().requestAccess(for: .contacts)
            status = CNContactStore.authorizationStatus(for: .contacts)
        }
        await load()
    }

    private func load() async {
        guard allowed, people.isEmpty, !loading else { return }
        loading = true
        let found = await Task.detached(priority: .utility) { Self.index() }.value
        people = found
        byEmail = Dictionary(found.map { ($0.email, $0) }, uniquingKeysWith: { a, _ in a })
        loading = false
    }

    nonisolated private static func index() -> [Person] {
        let keys: [CNKeyDescriptor] = [
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            CNContactEmailAddressesKey as CNKeyDescriptor,
        ]
        var out: [Person] = []
        try? CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            for address in contact.emailAddresses {
                out.append(Person(name: name, email: (address.value as String).lowercased(), id: contact.identifier))
            }
        }
        return out
    }

    func person(_ email: String) -> Person? { byEmail[email.lowercased()] }

    /// Contacts whose name (any word of it) or email starts with `query`.
    func matches(_ query: String) -> [Person] {
        let q = query.lowercased()
        guard !q.isEmpty else { return [] }
        return people.filter { Self.matches($0.name, $0.email, q) }
    }

    /// Their photo from Contacts, once read; asked for the first time it's
    /// wanted, so the chip shows initials until it comes.
    func photo(_ email: String) -> PlatformImage? {
        let key = email.lowercased()
        if let image = photos[key] { return image }
        guard let person = byEmail[key], !asked.contains(key) else { return nil }
        asked.insert(key)
        let id = person.id
        Task {
            let data = await Task.detached(priority: .utility) { () -> Data? in
                let keys = [CNContactThumbnailImageDataKey as CNKeyDescriptor]
                return try? CNContactStore().unifiedContact(withIdentifier: id, keysToFetch: keys).thumbnailImageData
            }.value
            if let data, let image = PlatformImage(data: data) { photos[key] = image }
        }
        return nil
    }
}
