import AppKit
import SwiftUI

/// People from outside the family on an event, under the family's faces in
/// "Who's going": a chip each, with their answer, and **+ Invite** to add
/// someone by name or email. On the family's own events the chips are the
/// draft's, to add to and take off (Google sends the invite or the
/// cancellation when the card closes). On an invite someone else sent, its
/// organizer comes first, the rest show the first few and then "+N more",
/// and people can be added when the organizer lets guests invite (as Google
/// Calendar's "Add Invitees") but only the organizer can take anyone off.
struct GuestsRow: View {
    @Binding var guests: [GoogleGuest]
    /// People can be invited: the family's own event on Google, or someone
    /// else's that lets guests invite.
    let canInvite: Bool
    /// The organizer of an invite someone else sent: shown first and named
    /// as the organizer. Nil on the family's own events.
    var organizer: String? = nil
    /// The people already on someone else's event, whom only its organizer
    /// can take off. Empty on the family's own, where anyone can be.
    var locked: Set<String> = []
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
    private var contacts: GuestContacts { .shared }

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

    private var theirs: Bool { organizer != nil }

    /// The family's own: everyone. Someone else's: the first few, and anyone
    /// just added, so they can be seen (and taken back off) before saving.
    private var shown: [GoogleGuest] {
        guard theirs, !showAll else { return guests }
        let first = Array(guests.prefix(Self.collapsed))
        return first + guests.dropFirst(Self.collapsed).filter { !isLocked($0) }
    }

    private func isLocked(_ guest: GoogleGuest) -> Bool {
        let email = guest.email.lowercased()
        return locked.contains(email) || email == organizer?.lowercased()
    }

    private func isOrganizer(_ guest: GoogleGuest) -> Bool {
        guest.email.caseInsensitiveCompare(organizer ?? "") == .orderedSame
    }

    /// "Vera": whoever can take people off someone else's event.
    private var organizerName: String {
        guests.first(where: isOrganizer)?.firstName
            ?? organizer.map { GoogleGuest(email: $0, responseStatus: "accepted", displayName: nil).firstName } ?? "The organizer"
    }

    private var hidden: Int { guests.count - shown.count }

    // MARK: A chip

    private func chip(_ guest: GoogleGuest) -> some View {
        GuestChipLabel(guest: guest, organizer: isOrganizer(guest))
            .help(isOrganizer(guest) ? "\(guest.email) · Organizer" : "\(guest.email) · \(guest.answerLabel)")
        .contextMenu {
            Button("Email \(guest.firstName)", systemImage: "envelope") {
                if let url = URL(string: "mailto:\(guest.email)") { openURL(url) }
            }
            Button("Copy Email Address", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(guest.email, forType: .string)
            }
            if canInvite, !isLocked(guest) {
                Divider()
                Button("Remove \(guest.firstName)", systemImage: "person.badge.minus", role: .destructive) {
                    remove(guest)
                }
            }
        }
    }

    // MARK: Inviting

    private var suggestions: [GuestSuggestion] {
        contacts.suggestions(query, guests: guests, family: family, past: pastGuests)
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
                        GuestFace(guest: suggestion.guest, size: 22, badge: false)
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
        if theirs { words += " Only \(organizerName) can take people off." }
        if contacts.refused {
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
    private func submit(_ first: GuestSuggestion?) {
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

extension View {
    /// A tooltip when there's something to say.
    @ViewBuilder
    func help(ifAny text: String?) -> some View {
        if let text { help(text) } else { self }
    }
}
