import AppKit
import Contacts
import SwiftUI

/// People from outside the family on an event, under the family's faces in
/// "Who's going": a chip each, with their answer, and **+ Invite** to add
/// someone by name or email. On the family's own events the chips are the
/// draft's, to add to and take off (Google sends the invite or the
/// cancellation when the card closes); on an event someone else organized they're
/// only shown, the first few and then "+N more".
struct GuestsRow: View {
    @Binding var guests: [GoogleGuest]
    /// The family's own event on Google: people can be invited and taken off.
    let canInvite: Bool
    /// "Sebastian's calendar", or "your calendar": who Google sends it from.
    let sender: String
    let family: [Member]
    /// People invited to the family's events before, nearest first: worked
    /// out when the field is open, not each time the card draws.
    let pastGuests: () -> [GoogleGuest]

    @Environment(\.openURL) private var openURL
    @State private var inviting = false
    @State private var query = ""
    @State private var note: String?
    @State private var showAll = false
    @FocusState private var typing: Bool
    private var contacts: MacContacts { .shared }

    private static let collapsed = 6

    var body: some View {
        if canInvite || !guests.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                FlowLayout(spacing: 6) {
                    ForEach(shown, id: \.email) { guest in chip(guest) }
                    if hidden > 0 {
                        Button("+\(hidden) more") { showAll = true }
                            .buttonStyle(.plain)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(CalendarStyle.accent)
                            .padding(.horizontal, 8)
                            .frame(height: 26)
                    }
                    if canInvite, !inviting {
                        Button { open() } label: {
                            Label("Invite", systemImage: "plus")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 9)
                                .frame(height: 26)
                                .background(Color.primary.opacity(0.05), in: .capsule)
                                .overlay(Capsule().strokeBorder(CalendarStyle.line))
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(CalendarStyle.accent)
                        .help("Invite someone from outside the family")
                    }
                }
                if inviting { field }
                if let note {
                    Text(note)
                        .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            .animation(.snappy(duration: 0.2), value: inviting)
            .animation(.snappy(duration: 0.2), value: guests)
            .animation(.snappy(duration: 0.2), value: note)
        }
    }

    private var shown: [GoogleGuest] {
        canInvite || showAll ? guests : Array(guests.prefix(Self.collapsed))
    }

    private var hidden: Int { guests.count - shown.count }

    // MARK: A chip

    private func chip(_ guest: GoogleGuest) -> some View {
        HStack(spacing: 5) {
            GuestFace(guest: guest, size: 20)
            Text(guest.name)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .strikethrough(guest.declined, color: .secondary)
        }
        .padding(.leading, 3)
        .padding(.trailing, 9)
        .frame(height: 26)
        .background(Color.primary.opacity(0.05), in: .capsule)
        .opacity(guest.declined ? 0.5 : 1)
        .help("\(guest.email) · \(Self.answer(guest))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(guest.name), \(Self.answer(guest))")
        .contextMenu {
            Button("Email \(guest.firstName)", systemImage: "envelope") {
                if let url = URL(string: "mailto:\(guest.email)") { openURL(url) }
            }
            Button("Copy Email Address", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(guest.email, forType: .string)
            }
            if canInvite {
                Divider()
                Button("Remove \(guest.firstName)", systemImage: "person.badge.minus", role: .destructive) {
                    remove(guest)
                }
            }
        }
    }

    static func answer(_ guest: GoogleGuest) -> String {
        switch guest.responseStatus {
        case "accepted": "Going"
        case "tentative": "Maybe"
        case "declined": "Not going"
        default: "Hasn't answered"
        }
    }

    // MARK: Inviting

    private struct Suggestion: Identifiable, Hashable {
        var email: String
        var name: String?
        var past: Bool
        var id: String { email }
    }

    private var suggestions: [Suggestion] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let taken = Set(guests.map { $0.email.lowercased() } + family.map { $0.email.lowercased() })
        var out: [Suggestion] = []
        func add(_ s: Suggestion) {
            guard !taken.contains(s.email), !CalendarRules.isCalendarAddress(s.email),
                  !out.contains(where: { $0.email == s.email }) else { return }
            out.append(s)
        }
        let past = pastGuests().filter { q.isEmpty || Self.matches($0.name, $0.email, q) }
        for guest in past.prefix(q.isEmpty ? 5 : 4) {
            add(Suggestion(email: guest.email.lowercased(), name: guest.displayName ?? contacts.person(guest.email)?.name, past: true))
        }
        if !q.isEmpty {
            for person in contacts.matches(q).prefix(8) {
                add(Suggestion(email: person.email, name: person.name.isEmpty ? nil : person.name, past: false))
            }
        }
        return Array(out.prefix(6))
    }

    /// Any word of the name, or the email, starting with what's typed.
    static func matches(_ name: String, _ email: String, _ query: String) -> Bool {
        let name = name.lowercased()
        return name.hasPrefix(query) || email.lowercased().hasPrefix(query)
            || name.split(separator: " ").contains { $0.hasPrefix(query) }
    }

    private var field: some View {
        let found = suggestions
        let typed = query.trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.caption).foregroundStyle(.tertiary)
                TextField("Name or email", text: $query)
                    .textFieldStyle(.plain)
                    .focused($typing)
                    .onSubmit { submit(found.first) }
                    .onExitCommand { close() }
                Button("Done") { close() }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(CalendarStyle.line))
            ForEach(found) { suggestion in
                Button { add(suggestion.email, name: suggestion.name) } label: {
                    HStack(spacing: 8) {
                        GuestFace(guest: GoogleGuest(email: suggestion.email, responseStatus: "needsAction", displayName: suggestion.name), size: 22, badge: false)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(suggestion.name ?? suggestion.email).font(.callout).lineLimit(1)
                            if suggestion.name != nil {
                                Text(suggestion.email).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        if suggestion.past {
                            Image(systemName: "clock.arrow.circlepath").font(.caption2).foregroundStyle(.tertiary)
                                .help("Invited to the family's events before")
                        }
                    }
                    .padding(.vertical, 2)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if found.isEmpty, CalendarRules.isEmail(typed) {
                Button { add(typed, name: nil) } label: {
                    Label("Invite \(typed.lowercased())", systemImage: "envelope").font(.callout).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(CalendarStyle.accent)
            }
            Text(senderNote)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }

    private var senderNote: String {
        var words = "Google emails the invite from \(sender) once the card closes."
        if contacts.status == .denied || contacts.status == .restricted {
            words += " Contacts aren't searched: Family Calendar isn't allowed to read them (System Settings › Privacy & Security › Contacts)."
        }
        return words
    }

    private func open() {
        note = nil
        query = ""
        inviting = true
        typing = true
        Task { await contacts.ask() }
    }

    private func close() {
        inviting = false
        query = ""
        typing = false
    }

    /// Return: the first suggestion, else what's typed if it's an address.
    private func submit(_ first: Suggestion?) {
        let typed = query.trimmingCharacters(in: .whitespaces)
        if CalendarRules.isEmail(typed), first?.email != typed.lowercased() {
            add(typed, name: contacts.person(typed)?.name)
        } else if let first {
            add(first.email, name: first.name)
        } else if !typed.isEmpty {
            note = "“\(typed)” isn't anyone in Contacts or an email address."
        }
    }

    private func add(_ email: String, name: String?) {
        let email = email.trimmingCharacters(in: .whitespaces).lowercased()
        if let member = family.first(where: { $0.email.lowercased() == email }) {
            note = "\(member.firstName) is family: click \(member.firstName)'s face above."
            return
        }
        guard CalendarRules.isEmail(email), !CalendarRules.isCalendarAddress(email) else {
            note = "“\(email)” isn't an email address."
            return
        }
        note = nil
        if !guests.contains(where: { $0.email.lowercased() == email }) {
            let named = name?.trimmingCharacters(in: .whitespaces)
            guests.append(GoogleGuest(email: email, responseStatus: "needsAction", displayName: named?.isEmpty == false ? named : nil))
        }
        query = ""
        typing = true
    }

    private func remove(_ guest: GoogleGuest) {
        guests.removeAll { $0.email.caseInsensitiveCompare(guest.email) == .orderedSame }
    }
}

/// A guest's face: their Contacts photo when the Mac has one, else their
/// initials, with a small mark for their answer.
struct GuestFace: View {
    let guest: GoogleGuest
    var size: CGFloat = 20
    var badge = true
    private var contacts: MacContacts { .shared }

    var body: some View {
        Group {
            if let photo = contacts.photo(guest.email) {
                Image(nsImage: photo).resizable().scaledToFill()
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

/// The Mac's Contacts, read when the invite field first opens (which is when
/// the Mac asks whether Family Calendar may), for names to search and faces
/// for the chips. Nothing is written to Contacts, and nothing leaves the Mac
/// but the address of whoever is invited.
@MainActor @Observable
final class MacContacts {
    static let shared = MacContacts()

    struct Person: Hashable, Sendable {
        var name: String
        var email: String
        var id: String
    }

    private(set) var status = CNContactStore.authorizationStatus(for: .contacts)
    private(set) var people: [Person] = []
    private var byEmail: [String: Person] = [:]
    private var photos: [String: NSImage] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var loading = false

    private init() {
        // Already allowed: read them now, for the chips' faces.
        if status == .authorized { Task { await load() } }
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
        guard status == .authorized, people.isEmpty, !loading else { return }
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
        return people.filter { GuestsRow.matches($0.name, $0.email, q) }
    }

    /// Their photo from Contacts, once read; asked for the first time it's
    /// wanted, so the chip shows initials until it comes.
    func photo(_ email: String) -> NSImage? {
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
            if let data, let image = NSImage(data: data) { photos[key] = image }
        }
        return nil
    }
}

extension View {
    /// A tooltip when there's something to say.
    @ViewBuilder
    func help(ifAny text: String?) -> some View {
        if let text { help(text) } else { self }
    }
}
