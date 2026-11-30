import SwiftUI
import UIKit

/// People from outside the family on an event, under the family's faces in
/// "Who's going" on the phone's card: a chip each, with their answer, and
/// **+ Invite**, which opens a card to find someone by name or email. On the
/// family's own events the chips are the draft's (Google sends the invite or
/// the cancellation when the card closes); holding one emails them, copies
/// their address or removes them. On an invite someone else sent, its
/// organizer comes first, the rest show the first few and then "+N more",
/// and people can be added when the organizer lets guests invite (as Google
/// Calendar's "Add Invitees") but only the organizer can take anyone off.
/// The Mac's is Mac/GuestViews.swift.
struct GuestsSection: View {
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
    /// out when the invite card opens, not each time this draws.
    let pastGuests: () -> [GoogleGuest]

    @Environment(\.openURL) private var openURL
    @State private var inviting = false
    @State private var showAll = false

    private static let collapsed = 6

    var body: some View {
        if canInvite || !guests.isEmpty {
            FlowLayout(spacing: 7) {
                ForEach(shown, id: \.email) { guest in chip(guest) }
                if hidden > 0 {
                    Button("+\(hidden) more") { showAll = true }
                        .buttonStyle(.plain)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(CalendarStyle.accent)
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                }
                if canInvite {
                    Button { inviting = true } label: {
                        Label("Invite", systemImage: "plus")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(Color.primary.opacity(0.05), in: .capsule)
                            .overlay(Capsule().strokeBorder(CalendarStyle.line))
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(CalendarStyle.accent)
                    .accessibilityHint("Invites someone from outside the family")
                }
            }
            .animation(.snappy, value: guests)
            .sheet(isPresented: $inviting) {
                InviteCard(guests: guests, family: family, sender: sender, remover: theirs ? organizerName : nil, pastGuests: pastGuests) { guest in
                    if !guests.contains(where: { $0.email.caseInsensitiveCompare(guest.email) == .orderedSame }) {
                        guests.append(guest)
                    }
                }
            }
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

    private func chip(_ guest: GoogleGuest) -> some View {
        GuestChipLabel(guest: guest, face: 24, height: 32, font: .footnote.weight(.medium), organizer: isOrganizer(guest))
            .contentShape(.contextMenuPreview, .capsule)
            .contextMenu {
                Section(isOrganizer(guest) ? "\(guest.email) · Organizer" : "\(guest.email) · \(guest.answerLabel)") {
                    Button("Email \(guest.firstName)", systemImage: "envelope") {
                        if let url = URL(string: "mailto:\(guest.email)") { openURL(url) }
                    }
                    Button("Copy Email Address", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = guest.email
                    }
                }
                if canInvite, !isLocked(guest) {
                    Button("Remove \(guest.firstName)", systemImage: "person.badge.minus", role: .destructive) {
                        guests.removeAll { $0.email.caseInsensitiveCompare(guest.email) == .orderedSame }
                    }
                }
            }
    }
}

/// Someone to invite, found: a card over the event's, as the location's is,
/// with a field for a name or an email and people under it. Before anything
/// is typed those are the people invited to the family's events before;
/// typing narrows them and adds Contacts (asked for the first time this
/// opens). A tap on someone invites them and closes the card; return takes
/// the first, or an address as typed.
struct InviteCard: View {
    let guests: [GoogleGuest]
    let family: [Member]
    let sender: String
    /// "Vera": on someone else's event, the one person who can take people off.
    var remover: String? = nil
    let pastGuests: () -> [GoogleGuest]
    let invite: (GoogleGuest) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var note: String?
    @State private var past: [GoogleGuest] = []
    @FocusState private var typing: Bool
    private var contacts: GuestContacts { .shared }

    private var query: String { text.trimmingCharacters(in: .whitespaces) }

    private var found: [GuestSuggestion] {
        contacts.suggestions(query, guests: guests, family: family, past: { past })
    }

    /// The address as typed, offered when no one found is exactly it.
    private var asTyped: String? {
        guard CalendarRules.isEmail(query), !found.contains(where: { $0.email == query.lowercased() }) else { return nil }
        return query.lowercased()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            field
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(found) { suggestion in
                        row(suggestion.guest, detail: suggestion.name == nil ? nil : suggestion.email, past: suggestion.past) {
                            pick(suggestion.guest)
                        }
                    }
                    if let asTyped {
                        Button { pick(GoogleGuest(email: asTyped, responseStatus: "needsAction", displayName: contacts.person(asTyped)?.name)) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "envelope").foregroundStyle(.secondary).frame(width: 32)
                                Text("Invite \(asTyped)").foregroundStyle(CalendarStyle.accent)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    if let note {
                        Text(note).font(.footnote).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                    Text(senderNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground { CalendarStyle.ground.opacity(0.82).background(.ultraThinMaterial) }
        .animation(.snappy, value: found)
        .onAppear {
            past = pastGuests()
            typing = true
            Task { await contacts.ask() }
        }
    }

    private var senderNote: String {
        var words = "Google emails the invite from \(sender) once the event's card closes."
        if let remover { words += " Only \(remover) can take people off." }
        if contacts.refused {
            words += " Contacts aren't searched: Calendar isn't allowed to read them (Settings › Apps › Calendar › Contacts)."
        }
        return words
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Cancel")
            Spacer()
            Text("Invite").font(.headline)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Name or email", text: $text)
                .focused($typing)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(submit)
            if !text.isEmpty {
                Button {
                    text = ""
                    typing = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func row(_ guest: GoogleGuest, detail: String?, past: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                GuestFace(guest: guest, size: 32, badge: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(guest.displayName ?? guest.email).foregroundStyle(.primary).lineLimit(1)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                if past {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .accessibilityLabel("Invited before")
                }
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Return: the address as typed, else the first one found.
    private func submit() {
        if let asTyped {
            pick(GoogleGuest(email: asTyped, responseStatus: "needsAction", displayName: contacts.person(asTyped)?.name))
        } else if let first = found.first, !query.isEmpty {
            pick(first.guest)
        } else if !query.isEmpty {
            note = "“\(query)” isn't anyone in Contacts or an email address."
            typing = true
        }
    }

    private func pick(_ guest: GoogleGuest) {
        let email = guest.email.lowercased()
        if let member = family.first(where: { $0.email.lowercased() == email }) {
            note = "\(member.firstName) is family: tap \(member.firstName)'s face on the event instead."
            return
        }
        guard CalendarRules.isEmail(email), !CalendarRules.isCalendarAddress(email) else {
            note = "“\(email)” isn't an email address."
            return
        }
        var named = guest
        named.email = email
        if named.displayName?.trimmingCharacters(in: .whitespaces).isEmpty == true { named.displayName = nil }
        invite(named)
        dismiss()
    }
}
