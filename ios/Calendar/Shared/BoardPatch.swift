import Foundation

extension Board {
    /// The board with `events` in place of the rows it was built from, at
    /// once and without working the whole calendar out again: an edited row
    /// takes its new times, title and day, a deleted one goes, and a new one
    /// (or one put back) comes in. What depends on the rest of the calendar
    /// (conflicts, which rows are one event, days away, suggestions) stays
    /// as it was until `Board.build` catches up, a moment later. Who's going
    /// along follows `going` where it changed from `wasGoing`, so an event
    /// moved to someone else's calendar shows its new faces at once.
    mutating func patch(
        events: [CalEvent], going: [UUID: [String]], wasGoing: [UUID: [String]] = [:], me: String?,
        in calendar: Calendar = .current
    ) {
        let was = rows
        // As it was: the clocks the days are in wait for `Board.build`.
        let board = self
        let now = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        rows = now
        let colors = Dictionary(members.map { ($0.email, $0.color) }, uniquingKeysWith: { a, _ in a })
        let order = Dictionary(members.enumerated().map { ($1.email, $0) }, uniquingKeysWith: { a, _ in a })
        func color(_ e: CalEvent) -> String {
            if let source = e.driveSourceEventID, now[source]?.isSchool == true { return CalendarRules.schoolColor }
            let owner = e.driveSourceEventID.flatMap { now[$0]?.memberEmail } ?? e.memberEmail
            return colors[owner] ?? CalendarRules.hashColor(owner)
        }
        func zone(_ e: CalEvent) -> TimeZone? { e.allDay ? nil : board.zone(at: e.start) }
        func day(_ e: CalEvent, _ zone: TimeZone?) -> Day {
            var local = calendar
            if let zone { local.timeZone = zone }
            return CalendarRules.day(of: e, in: local)
        }

        var changed = false
        var kept: [EventItem] = []
        kept.reserveCapacity(items.count)
        for var item in items {
            guard let row = now[item.id] else {
                changed = true
                continue
            }
            if row != item.event {
                let left = Set(wasGoing[item.id] ?? []).subtracting(going[item.id] ?? [])
                let joined = (going[item.id] ?? []).filter { !(wasGoing[item.id] ?? []).contains($0) }
                if row.memberEmail != item.event.memberEmail || !left.isEmpty || !joined.isEmpty {
                    var people = item.attendees.filter { !left.contains($0) }
                    for email in joined where !people.contains(email) { people.append(email) }
                    item.attendees = people
                        .filter { $0 != row.memberEmail && order[$0] != nil }
                        .sorted { (order[$0] ?? 0) < (order[$1] ?? 0) }
                }
                item.event = row
                item.zone = zone(row)
                item.endZone = board.endZone(of: row)
                item.day = day(row, item.zone)
                item.color = color(row)
                changed = true
            }
            kept.append(item)
        }

        for row in events where was[row.id] == nil {
            let source = row.sourceID.flatMap { sources[$0] }
            let owned = sources.values.filter { $0.isActive && $0.memberEmail == row.memberEmail }.count
            let attendees = (going[row.id] ?? [])
                .filter { $0 != row.memberEmail && order[$0] != nil }
                .sorted { (order[$0] ?? 0) < (order[$1] ?? 0) }
            let at = zone(row)
            kept.append(EventItem(
                event: row,
                day: day(row, at),
                zone: at,
                endZone: board.endZone(of: row),
                attendees: attendees,
                color: color(row),
                label: CalendarRules.calendarLabel(row, source: source, activeSourcesOfOwner: owned),
                sourceName: source?.name,
                hidden: CalendarRules.isHidden(row, source: source),
                involved: CalendarRules.isInvolved(me, in: row, attendees: attendees, duties: nil),
                isTeamsnap: row.sourceType == .teamsnap
            ))
            changed = true
        }

        guard changed else { return }
        items = kept.sorted { a, b in
            let (sa, sb) = (CalendarRules.blockStart(a.event), CalendarRules.blockStart(b.event))
            if sa != sb { return sa < sb }
            return a.event.title < b.event.title
        }
        byDay = Board.days(items)
    }
}
