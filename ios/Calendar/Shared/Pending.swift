import Foundation

// What waits on the signed-in member, for the Mac sidebar: invites and
// TeamSnap RSVPs to answer, and clashes to sort out.

/// One clash, with both of its events as drawn.
struct PendingConflict: Identifiable, Hashable, Sendable {
    var pair: ConflictPair
    var a: EventItem
    var b: EventItem

    var id: String { pair.id }
}

extension Board {
    /// Google invites to `me` they haven't answered, however far ahead, then
    /// the kids' TeamSnap events with no RSVP in the next `teamsnapDays`
    /// days: earliest first. Nothing already over, and nothing hidden.
    func awaitingAnswer(me: String, now: Date = Date(), teamsnapDays: Int = 14) -> [EventItem] {
        let horizon = now.addingTimeInterval(TimeInterval(teamsnapDays) * 86_400)
        return items.filter { item in
            let e = item.event
            guard !item.hidden, !e.isDrive, (e.end ?? e.start) > now else { return false }
            if CalendarRules.awaitsAnswer(from: me, e) { return true }
            return hasRsvp(e) && member(e.memberEmail)?.role == .kid
                && (e.teamsnapRsvp ?? .noReply) == .noReply && e.start < horizon
        }
    }

    /// The clashes on `me`'s calendar and the kids', that haven't ended and
    /// start in the next `days` days: earliest first.
    func pendingConflicts(me: String, now: Date = Date(), days: Int = 14) -> [PendingConflict] {
        let horizon = now.addingTimeInterval(TimeInterval(days) * 86_400)
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return conflictPairs.compactMap { pair in
            guard pair.member == me || member(pair.member)?.role == .kid,
                  let a = byID[pair.a], let b = byID[pair.b] else { return nil }
            let ends = max(a.event.end ?? a.event.start, b.event.end ?? b.event.start)
            guard ends > now, a.event.start < horizon else { return nil }
            return PendingConflict(pair: pair, a: a, b: b)
        }
    }
}

extension Board {
    /// Clashes that a change has settled, gone at once rather than when the
    /// board is next worked out: a pair one of whose events is now not
    /// going, declined, hidden or deleted. Only ever takes away; a change
    /// that makes a new clash shows when `Board.build` catches up.
    mutating func dropSettledConflicts() {
        func settled(_ id: UUID) -> Bool {
            guard let row = rows[id] else { return true }
            return CalendarRules.isHidden(row, source: row.sourceID.flatMap { sources[$0] })
                || CalendarRules.ownerDeclined(row)
        }
        let before = conflictPairs.count
        conflictPairs.removeAll { settled($0.a) || settled($0.b) }
        guard conflictPairs.count != before else { return }
        let still = Set(conflictPairs.flatMap { [$0.a, $0.b] })
        var cleared = false
        for i in items.indices where items[i].conflict && !still.contains(items[i].id) {
            items[i].conflict = false
            cleared = true
        }
        if cleared { byDay = Dictionary(grouping: items, by: \.day) }
    }
}
