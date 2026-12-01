import Foundation

// Flagged events: the signed-in member's own ⚠️ on an event they need to
// deal with and can't yet (something to move, say), whatever the reason.
// It's drawn as a clash's ⚠️ is, and the event joins their Conflicts list
// until they unflag it or it's over. Personal: each member's own flags.
// One occurrence only, of a repeating event. Migration 00245.

/// A row of calendar_flags: one event flagged.
struct EventFlag: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    /// The event, as `CalendarRules.hideTarget` names it.
    var target: String

    static let columns = "id, target"

    init(id: UUID = UUID(), target: String) {
        self.id = id
        self.target = target
    }
}

enum Flags {
    /// The events flagged, by name.
    static func names(of flags: [EventFlag]) -> Set<String> { Set(flags.map(\.target)) }

    /// Named as a star is: its own name, or its row's id. Never a drive.
    static func isFlagged(_ event: CalEvent, flagged names: Set<String>) -> Bool {
        !names.isEmpty && Stars.isStarred(event, starred: names)
    }
}

extension EventItem {
    /// The ⚠️: a clash, or the member's own flag.
    var alert: Bool { conflict || flagged }

    /// What the ⚠️ says to VoiceOver.
    var alertLabel: String { conflict ? "Overlaps another event" : "Flagged" }
}

/// A row of the Conflicts list: a clash, or an event the member flagged.
enum ConflictEntry: Identifiable, Hashable, Sendable {
    case clash(PendingConflict)
    case flag(EventItem)

    var id: String {
        switch self {
        case .clash(let clash): "clash.\(clash.id)"
        case .flag(let item): "flag.\(item.id.uuidString)"
        }
    }

    /// When it starts, which the list is in order of; an all-day event's
    /// first day from its start.
    var start: Date {
        switch self {
        case .clash(let clash): clash.a.event.start
        case .flag(let item): item.event.start
        }
    }
}

extension Board {
    /// Every item's flag, from the member's flags as they are now: at once,
    /// rather than when the board is next worked out.
    mutating func markFlags(_ names: Set<String>) {
        var changed = false
        for i in items.indices {
            let flagged = Flags.isFlagged(items[i].event, flagged: names)
            if items[i].flagged != flagged {
                items[i].flagged = flagged
                changed = true
            }
        }
        if changed { byDay = Board.days(items) }
    }

    /// The events `me` has flagged that haven't ended, however far ahead:
    /// nothing hidden, no drives.
    func flagged(now: Date = Date(), today: Day = .today()) -> [EventItem] {
        items.filter { item in
            let e = item.event
            guard item.flagged, !item.hidden, !e.isDrive else { return false }
            if e.allDay { return (item.through ?? CalendarRules.lastAllDay(of: e)) >= today }
            return (e.end ?? e.start) > now
        }
    }

    /// The Conflicts list: the clashes on `me`'s calendar and the kids' in
    /// the next `days` days, and everything `me` has flagged however far
    /// ahead, earliest first.
    func conflictList(me: String, now: Date = Date(), today: Day = .today(), days: Int = Board.conflictDays) -> [ConflictEntry] {
        let clashes = pendingConflicts(me: me, now: now, days: days).map(ConflictEntry.clash)
        let flags = flagged(now: now, today: today).map(ConflictEntry.flag)
        guard !flags.isEmpty else { return clashes }
        return (clashes + flags).sorted { x, y in
            x.start == y.start ? x.id < y.id : x.start < y.start
        }
    }

    /// How far ahead the Conflicts list looks for clashes.
    static let conflictDays = 30
}
