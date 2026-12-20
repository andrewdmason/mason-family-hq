import Foundation

// The website's calendar rules, ported: which day an event is on, which rows
// are one event, what's hidden, how overlaps sit side by side, what conflicts.
// Keep in step with src/lib/calendar/calendar-utils.ts, grid-layout.ts,
// conflicts.ts, recurrence.ts and the `display` function of
// src/components/calendar/calendar-client.tsx. Tested in Tests/.

/// A wall-clock date, with no time or zone.
struct Day: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    var year: Int
    var month: Int
    var day: Int

    static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// The day `date` falls on in `calendar`'s zone.
    init(_ date: Date, in calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        year = c.year ?? 1970
        month = c.month ?? 1
        day = c.day ?? 1
    }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    static func today(in calendar: Calendar = .current) -> Day { Day(Date(), in: calendar) }

    /// Midnight at the start of this day in `calendar`'s zone.
    func start(in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    /// A time on this day, `minutes` after midnight.
    func at(minutes: Int, in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: minutes / 60, minute: minutes % 60))
            ?? start(in: calendar)
    }

    func adding(days: Int, in calendar: Calendar = .current) -> Day {
        // From noon, so a daylight-saving change can't land on the wrong day.
        let noon = at(minutes: 12 * 60, in: calendar)
        return Day(calendar.date(byAdding: .day, value: days, to: noon) ?? noon, in: calendar)
    }

    func adding(months: Int, in calendar: Calendar = .current) -> Day {
        let noon = at(minutes: 12 * 60, in: calendar)
        return Day(calendar.date(byAdding: .month, value: months, to: noon) ?? noon, in: calendar)
    }

    func days(to other: Day, in calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: at(minutes: 12 * 60, in: calendar), to: other.at(minutes: 12 * 60, in: calendar)).day ?? 0
    }

    /// 0 for Monday … 6 for Sunday: the website's weeks start on Monday.
    func weekdayIndex(in calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: at(minutes: 12 * 60, in: calendar)) + 5) % 7
    }

    /// The Monday of this day's week.
    func weekStart(in calendar: Calendar = .current) -> Day {
        adding(days: -weekdayIndex(in: calendar), in: calendar)
    }

    var monthStart: Day { Day(year: year, month: month, day: 1) }

    /// The six Monday-first weeks that cover this day's month.
    func monthGrid(in calendar: Calendar = .current) -> [[Day]] {
        let first = monthStart.weekStart(in: calendar)
        return (0..<6).map { week in (0..<7).map { first.adding(days: week * 7 + $0, in: calendar) } }
    }
}

/// A block on the time axis, in minutes after the day's midnight.
struct Span: Hashable, Sendable {
    var id: UUID
    var start: Int
    var end: Int
}

struct Placed: Hashable, Sendable {
    var span: Span
    var lane: Int
    var lanes: Int
}

/// "#rrggbb" as numbers, for mixing.
struct RGB: Hashable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        let value = UInt32(text, radix: 16) ?? 0x64748B
        r = Double((value >> 16) & 0xFF) / 255
        g = Double((value >> 8) & 0xFF) / 255
        b = Double(value & 0xFF) / 255
    }

    func mixed(_ share: Double, with other: RGB) -> RGB {
        RGB(r: r * share + other.r * (1 - share), g: g * share + other.g * (1 - share), b: b * share + other.b * (1 - share))
    }

    /// The Day view's earthy version of a member colour: 60% the colour, the
    /// rest a warm grey (the website's `mutedColor`).
    var muted: RGB { mixed(0.6, with: RGB(hex: "#6f6a5f")) }
}

/// Two of one member's events that overlap: `a` starts first.
struct ConflictPair: Hashable, Sendable, Identifiable {
    var member: String
    var a: UUID
    var b: UUID

    var id: String { "\(a.uuidString)|\(b.uuidString)" }
}

/// Logical events: one row per real event, with who else is going.
struct LogicalEvents: Sendable {
    var events: [CalEvent]
    var attendees: [UUID: [String]]
}

enum CalendarRules {
    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static let caregivers = ["Marina", "Elias"]
    static let caregiverColor = "#64748b"
    /// School's drive blocks: one run for all the kids, so no one kid's colour.
    static let schoolColor = "#0f766e"
    static let familyColor = "#8a8a80"

    // MARK: Days

    /// The day an event belongs to. All-day events are stored at midnight UTC
    /// of their date and must be read back in UTC; timed ones in the phone's
    /// zone.
    static func day(of event: CalEvent, in calendar: Calendar = .current) -> Day {
        event.allDay ? Day(event.start, in: utc) : Day(event.start, in: calendar)
    }

    /// The instant an all-day event on `day` is stored at.
    static func allDayInstant(_ day: Day) -> Date { day.start(in: utc) }

    /// An all-day event's end as stored: the midnight (UTC) after its last
    /// day, which is never before its first.
    static func allDayEnd(_ first: Day, _ last: Day) -> Date {
        allDayInstant(max(first, last).adding(days: 1, in: utc))
    }

    /// The last day of an all-day event: the day before its end, or its
    /// first when it has none.
    static func lastAllDay(of event: CalEvent) -> Day {
        let first = day(of: event)
        guard let end = event.end else { return first }
        return max(first, Day(end.addingTimeInterval(-1), in: utc))
    }

    // MARK: Which rows are one event

    private static func googleID(_ e: CalEvent) -> String? {
        if let id = e.googleEventID { return id }
        if let ext = e.externalID, ext.hasPrefix("google:") { return String(ext.dropFirst("google:".count)) }
        return nil
    }

    /// Collapse rows that are the same underlying event (a shared Google event
    /// read from several members' calendars, or our materialized event and its
    /// guest copies) into one, owned by one member with the others attending.
    /// Anyone marked going attends too. A member's copy they've declined
    /// (an invite they said no to, which Google keeps on their calendar)
    /// doesn't have them going. `memberOrder` settles ownership when nothing
    /// else does.
    static func logical(_ events: [CalEvent], going: [UUID: [String]], memberOrder: [String]) -> LogicalEvents {
        var order: [String] = []
        var groups: [String: [CalEvent]] = [:]
        for e in events {
            let key = googleID(e).map { "g:\($0)" } ?? "s:\(e.id)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(e)
        }
        let rank = Dictionary(memberOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var owners: [CalEvent] = []
        var attendees: [UUID: [String]] = [:]
        for key in order {
            let rows = groups[key] ?? []
            let owner = rows.first { $0.googleEventID != nil }
                ?? rows.first { $0.organizerEmail != nil && $0.memberEmail == $0.organizerEmail }
                ?? rows.enumerated().min { a, b in
                    let (ra, rb) = (rank[a.element.memberEmail] ?? 999, rank[b.element.memberEmail] ?? 999)
                    return ra == rb ? a.offset < b.offset : ra < rb
                }!.element
            var along: [String] = []
            for r in rows where r.memberEmail != owner.memberEmail && !along.contains(r.memberEmail)
                && guestAnswer(r.memberEmail, in: r) != "declined" {
                along.append(r.memberEmail)
            }
            for m in going[owner.id] ?? [] where m != owner.memberEmail && !along.contains(m) {
                along.append(m)
            }
            owners.append(owner)
            attendees[owner.id] = along
        }
        return LogicalEvents(events: owners, attendees: attendees)
    }

    // MARK: Hidden

    /// Out of sight unless asked for: deleted off a Google calendar, a kid's
    /// event they're not going to, or a TeamSnap event the linked player
    /// answered "not going".
    static func isHidden(_ event: CalEvent, source: CalSource?) -> Bool {
        if event.dismissed || event.ownerNotGoing { return true }
        return source?.sourceType == .teamsnap && source?.teamsnapPlayerID != nil && event.teamsnapRsvp == .notGoing
    }

    // MARK: Hidden by the member themselves

    // Not the website's: only the phone has this, for now. A member hides an
    // event, or a whole repeating series, from their own view (long-press).

    /// What a hide of this one event is kept under: its Google id when it has
    /// one, so every member's copy of a shared event is the one event, else
    /// its row's id.
    static func hideTarget(_ event: CalEvent) -> String {
        googleID(event) ?? event.id.uuidString.lowercased()
    }

    /// Whether the event is `me`'s business: it's on their calendar, they're
    /// going along, or they're doing its drop-off or pick-up.
    static func isInvolved(_ me: String?, in event: CalEvent, attendees: [String], duties: [DutyKind: DutyState]?) -> Bool {
        guard let me else { return false }
        return event.memberEmail == me || attendees.contains(me)
            || duties?.values.contains { $0.assignee == me } == true
    }

    /// The hides that cover this event: of it alone, and of its series.
    static func hides(covering event: CalEvent, in hides: [EventHide]) -> [EventHide] {
        let target = hideTarget(event)
        let series = repeats(event) ? event.recurringEventID : nil
        return hides.filter {
            switch $0.scope {
            case .event: $0.target == target
            case .series: $0.target == series
            }
        }
    }

    /// The logical events `me` has hidden. Hiding one event always hides it.
    /// A hidden series gives way, occurrence by occurrence, wherever `me` is
    /// involved, so a pick-up they've been given can't go unseen. A drive
    /// block is hidden with the event it's for.
    static func hiddenByMember(
        _ logical: LogicalEvents, hides: [EventHide], me: String?, duties: [UUID: [DutyKind: DutyState]],
        rows: [UUID: CalEvent]
    ) -> Set<UUID> {
        guard !hides.isEmpty else { return [] }
        var hidden: Set<UUID> = []
        var byTarget: [String: UUID] = [:]
        for event in logical.events where !event.isDrive {
            byTarget[hideTarget(event)] = event.id
            let covering = Self.hides(covering: event, in: hides)
            if covering.contains(where: { $0.scope == .event }) {
                hidden.insert(event.id)
            } else if !covering.isEmpty,
                      !isInvolved(me, in: event, attendees: logical.attendees[event.id] ?? [], duties: duties[event.id]) {
                hidden.insert(event.id)
            }
        }
        for drive in logical.events {
            guard let source = drive.driveSourceEventID.flatMap({ rows[$0] }),
                  let event = byTarget[hideTarget(source)], hidden.contains(event)
            else { continue }
            hidden.insert(drive.id)
        }
        return hidden
    }

    // MARK: Days away

    private static func calendar(in zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// The days drawn in another place's time, and which place's: a trip.
    /// A day is away when most of `events` with a place on it (as many counts)
    /// are in one zone whose clock isn't the phone's. Up to `gap` days in a
    /// row with nothing placed, between two days away in the same zone, are
    /// part of the trip too. Pass the events that say where the phone's owner
    /// will be: theirs, not hidden, one per real event.
    ///
    /// Where you sleep settles a day: a placed event over a night (a hotel,
    /// twelve hours or more past midnight) makes each night it covers a day
    /// in its zone, whatever else is on it. The day you fly to Kona and
    /// check in is a day in Hawaii, and so is each one at the hotel after.
    static func awayZones(_ events: [CalEvent], home: TimeZone, gap: Int = 3) -> [Day: TimeZone] {
        var placed: [Day: [String: Int]] = [:]
        var noon: [Day: Date] = [:]
        var slept: [Day: String] = [:]
        for e in events where !e.allDay && !e.isDrive && e.location != nil {
            guard let name = e.locationZone, let zone = TimeZone(identifier: name) else { continue }
            let local = calendar(in: zone)
            // Counted on the day it's on where it is.
            let day = Day(e.start, in: local)
            placed[day, default: [:]][name, default: 0] += 1
            noon[day] = e.start
            // Its nights: each day from its first to the one before it ends.
            if let end = e.end, end.timeIntervalSince(e.start) >= 12 * 3600 {
                var night = day
                let out = Day(end, in: local)
                while night < out {
                    slept[night] = name
                    noon[night] = noon[night] ?? night.at(minutes: 12 * 60, in: local)
                    night = night.adding(days: 1, in: utc)
                }
            }
        }

        var away: [Day: TimeZone] = [:]
        for day in Set(placed.keys).union(slept.keys) {
            let name: String
            if let night = slept[day] {
                name = night
            } else {
                let counts = placed[day] ?? [:]
                let total = counts.values.reduce(0, +)
                // The busiest zone, by name when two tie, so it doesn't flicker.
                guard let (busiest, count) = counts.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }),
                      count * 2 >= total else { continue }
                name = busiest
            }
            guard let zone = TimeZone(identifier: name), let at = noon[day],
                  zone.secondsFromGMT(for: at) != home.secondsFromGMT(for: at)
            else { continue }
            away[day] = zone
        }

        // The days of a trip with nothing placed on them.
        let days = Set(placed.keys).union(slept.keys).sorted()
        for (before, after) in zip(days, days.dropFirst()) {
            guard let zone = away[before], away[after]?.identifier == zone.identifier else { continue }
            let between = before.days(to: after, in: utc) - 1
            guard (1...max(gap, 1)).contains(between), gap > 0 else { continue }
            for step in 1...between { away[before.adding(days: step, in: utc)] = zone }
        }
        return away
    }

    /// The trip zone `date` is drawn in: one whose day, at that moment, is a
    /// day away in it. Nil is the phone's own time.
    static func zone(at date: Date, away: [Day: TimeZone]) -> TimeZone? {
        var tried: Set<String> = []
        for zone in away.values where tried.insert(zone.identifier).inserted {
            if away[Day(date, in: calendar(in: zone))]?.identifier == zone.identifier { return zone }
        }
        return nil
    }

    /// The clock the family keeps at home: the website's FAMILY_TZ
    /// (src/lib/calendar/drive-time.ts). Days in it go unmarked.
    static let familyZone = TimeZone(identifier: "America/Los_Angeles")!

    /// A calendar on the family's clock.
    static var familyCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = familyZone
        return calendar
    }

    /// "Costa Rica", from "America/Costa_Rica".
    static func zonePlace(_ zone: TimeZone) -> String {
        zone.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? zone.identifier
    }

    /// The US clocks by what people call them, not by the city they're keyed by.
    private static let usClocks: [String: String] = [
        "America/Los_Angeles": "Pacific", "America/Vancouver": "Pacific", "America/Tijuana": "Pacific",
        "America/Denver": "Mountain", "America/Boise": "Mountain", "America/Edmonton": "Mountain",
        "America/Phoenix": "Arizona",
        "America/Chicago": "Central", "America/Winnipeg": "Central",
        "America/New_York": "Eastern", "America/Detroit": "Eastern", "America/Toronto": "Eastern",
        "America/Indiana/Indianapolis": "Eastern", "America/Kentucky/Louisville": "Eastern",
        "America/Anchorage": "Alaska", "Pacific/Honolulu": "Hawaii",
    ]

    /// "Mountain time" for Denver's clock, "Costa Rica time" for one with no
    /// common name: a zone as people say it.
    static func clockName(_ zone: TimeZone) -> String {
        "\(clockPlace(zone)) time"
    }

    /// "Mountain", "Costa Rica": the clock's name alone, for tight places.
    static func clockPlace(_ zone: TimeZone) -> String {
        usClocks[zone.identifier] ?? zonePlace(zone)
    }

    /// One of the US clocks: a trip in it is named for where it goes, not
    /// for its clock.
    static func isUSClock(_ zone: TimeZone) -> Bool { usClocks[zone.identifier] != nil }

    /// A US clock's common name ("Mountain time"), else the place ("Costa
    /// Rica"): where a trip is, when all that's known is its clock.
    static func clockOrPlace(_ zone: TimeZone) -> String {
        usClocks[zone.identifier] != nil ? clockName(zone) : zonePlace(zone)
    }

    /// "Costa Rica time · 2h ahead": what a day away says about its clock.
    static func zoneNote(_ zone: TimeZone, home: TimeZone, at date: Date) -> String {
        let place = clockName(zone)
        let minutes = (zone.secondsFromGMT(for: date) - home.secondsFromGMT(for: date)) / 60
        guard minutes != 0 else { return place }
        let (h, m) = (abs(minutes) / 60, abs(minutes) % 60)
        let length = m == 0 ? "\(h)h" : h == 0 ? "\(m)m" : "\(h)h \(m)m"
        return "\(place) · \(length) \(minutes > 0 ? "ahead" : "behind")"
    }

    // MARK: Blocks on the axis

    /// Where a block begins: a TeamSnap arrival time earlier than the start
    /// pulls it up, so the block covers the whole commitment.
    static func blockStart(_ e: CalEvent) -> Date {
        if let arrival = e.teamsnapArrival, arrival < e.start { return arrival }
        return e.start
    }

    static func minutes(_ date: Date, in calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func startMinutes(_ e: CalEvent, in calendar: Calendar = .current) -> Int {
        minutes(blockStart(e), in: calendar)
    }

    /// Half an hour when there's no end; to midnight when it runs past it; at
    /// least a quarter of an hour.
    static func endMinutes(_ e: CalEvent, in calendar: Calendar = .current) -> Int {
        let s = startMinutes(e, in: calendar)
        guard let end = e.end else { return s + 30 }
        let em = minutes(end, in: calendar)
        return em <= s ? 24 * 60 : max(em, s + 15)
    }

    static func span(_ e: CalEvent, in calendar: Calendar = .current) -> Span {
        Span(id: e.id, start: startMinutes(e, in: calendar), end: endMinutes(e, in: calendar))
    }

    /// Side-by-side lanes for a column: chained overlaps form a cluster, each
    /// block takes the first lane free at its start, and everything in a
    /// cluster shares its lane count so widths line up.
    static func pack(_ spans: [Span]) -> [Placed] {
        let sorted = spans.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        var out: [Placed] = []
        var cluster: [(span: Span, lane: Int)] = []
        var clusterEnd = -1

        func flush() {
            let lanes = cluster.reduce(0) { max($0, $1.lane + 1) }
            out += cluster.map { Placed(span: $0.span, lane: $0.lane, lanes: lanes) }
            cluster = []
            clusterEnd = -1
        }

        for span in sorted {
            if !cluster.isEmpty, span.start >= clusterEnd { flush() }
            var laneEnds: [Int: Int] = [:]
            for c in cluster { laneEnds[c.lane] = max(laneEnds[c.lane] ?? -1, c.span.end) }
            var lane = 0
            while let end = laneEnds[lane], end > span.start { lane += 1 }
            cluster.append((span, lane))
            clusterEnd = max(clusterEnd, span.end)
        }
        flush()
        return out
    }

    // MARK: Conflicts

    /// Whether an event with times is drawn as a bar across days rather than
    /// as a block of hours: a stay or a rental car of 12 hours or more (a
    /// night's stay is 3 PM to 11 AM), or anything a whole day or longer.
    static func isLong(_ e: CalEvent, kind: PieceKind?) -> Bool {
        guard !e.allDay, !e.isDrive, let end = e.end else { return false }
        let hours = end.timeIntervalSince(e.start) / 3600
        return hours >= 24 || (hours >= 12 && (kind == .stay || kind == .car))
    }

    /// The last day of an event drawn as a bar, in `calendar`: an all-day one
    /// of two days or more, or a long one (`isLong`) that ends on a later day.
    static func lastDay(of e: CalEvent, in calendar: Calendar, long: Bool) -> Day? {
        guard let end = e.end else { return nil }
        let first = day(of: e, in: calendar)
        let last: Day
        if e.allDay {
            last = Day(end.addingTimeInterval(-1), in: utc)
        } else {
            guard long else { return nil }
            last = Day(end.addingTimeInterval(-1), in: calendar)
        }
        return last > first ? last : nil
    }

    /// Events that clash with another of the same member's: every id in
    /// `conflictPairs`.
    static func conflicts(_ events: [CalEvent], keeps: [ConflictKeep] = []) -> Set<UUID> {
        Set(conflictPairs(events, keeps: keeps).flatMap { [$0.a, $0.b] })
    }

    /// Each pair of one member's events that overlap, earlier first. All-day
    /// events don't count, nor an invite the member said no to in Google, nor
    /// a pair the family kept on purpose. An event with no end is taken as
    /// two hours; back-to-back is fine. The website's conflicts.ts.
    static func conflictPairs(_ events: [CalEvent], keeps: [ConflictKeep] = []) -> [ConflictPair] {
        var byMember: [String: [CalEvent]] = [:]
        for e in events where !e.allDay && !ownerDeclined(e) {
            byMember[e.memberEmail, default: []].append(e)
        }
        let kept = Set(keeps.map { keepKey($0.memberEmail, $0.a, $0.aStart, $0.b, $0.bStart) })
        func end(_ e: CalEvent) -> Date { e.end ?? e.start.addingTimeInterval(2 * 3600) }
        var pairs: [ConflictPair] = []
        for (member, list) in byMember {
            let sorted = list.sorted { ($0.start, end($0)) < ($1.start, end($1)) }
            for i in sorted.indices {
                for j in sorted.indices[(i + 1)...] {
                    let (x, y) = (sorted[i], sorted[j])
                    if y.start >= end(x) { break }
                    let (nx, ny) = (conflictName(x), conflictName(y))
                    let key = nx < ny ? keepKey(member, nx, x.start, ny, y.start) : keepKey(member, ny, y.start, nx, x.start)
                    if kept.contains(key) { continue }
                    pairs.append(ConflictPair(member: member, a: x.id, b: y.id))
                }
            }
        }
        let starts = Dictionary(events.map { ($0.id, $0.start) }, uniquingKeysWith: { a, _ in a })
        return pairs.sorted { a, b in
            let (sa, sb) = (starts[a.a] ?? .distantPast, starts[b.a] ?? .distantPast)
            return sa == sb ? a.id < b.id : sa < sb
        }
    }

    static func keepKey(_ member: String, _ a: String, _ aStart: Date, _ b: String, _ bStart: Date) -> String {
        "\(member)|\(a)|\(Int(aStart.timeIntervalSince1970))|\(b)|\(Int(bStart.timeIntervalSince1970))"
    }

    /// What a kept conflict names an event by: as a hide does, its Google id
    /// when it has one (every member's copy is the one event), else its row's.
    static func conflictName(_ event: CalEvent) -> String { hideTarget(event) }

    /// A Google invite its owner said no to.
    static func ownerDeclined(_ event: CalEvent) -> Bool {
        guestAnswer(event.memberEmail, in: event) == "declined"
    }

    /// `email`'s answer on the event's Google guest list, if they're on it:
    /// "needsAction", "accepted", "tentative" or "declined".
    static func guestAnswer(_ email: String, in event: CalEvent) -> String? {
        event.guests?.first { $0.email.caseInsensitiveCompare(email) == .orderedSame }?.responseStatus
    }

    /// Whether `me` has yet to answer the event as a Google invite: they're
    /// a guest who hasn't said, on someone else's event.
    static func awaitsAnswer(from me: String, _ event: CalEvent) -> Bool {
        guard !event.isDrive, let organizer = event.organizerEmail,
              organizer.caseInsensitiveCompare(me) != .orderedSame else { return false }
        return guestAnswer(me, in: event) == "needsAction"
    }

    // MARK: People from outside the family

    // The website's rules, in src/lib/calendar/guest-list.ts.

    /// A plain address Google would take: "jo@example.com", not "Jo <jo@…>".
    static func isEmail(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces)
            .wholeMatch(of: /[^\s@,;<>()"']+@[^\s@,;<>()"']+\.[^\s@,;<>()"']{2,}/) != nil
    }

    /// A calendar that stands for a room or a shared calendar, never a person.
    static func isCalendarAddress(_ email: String) -> Bool {
        let e = email.lowercased()
        return e.hasSuffix("resource.calendar.google.com") || e.hasSuffix("group.calendar.google.com")
    }

    /// Whether it's one of the family's own events on Google: people can be
    /// invited to it and taken off it, and the grid marks it when they are.
    /// A TeamSnap or school event the website puts on a family calendar
    /// counts; one only in Family HQ has no Google event to invite to.
    static func familyOrganized(_ event: CalEvent, family: Set<String>) -> Bool {
        guard !event.isDrive else { return false }
        switch event.sourceType {
        case .teamsnap, .ics: return true
        case .google:
            guard let organizer = event.organizerEmail?.lowercased() else { return true }
            return family.contains(organizer) || organizer.hasSuffix("group.calendar.google.com")
        default: return false
        }
    }

    /// Whether people can be invited to it from here: the family's own, and
    /// an invite someone else sent whose organizer lets guests invite more
    /// people, as Google Calendar offers "Add Invitees" then. On someone
    /// else's, only the organizer can take anyone off (familyOrganized).
    static func invitesOutsiders(_ event: CalEvent, family: Set<String>) -> Bool {
        if familyOrganized(event, family: family) { return true }
        return !event.isDrive && event.sourceType == .google && event.guestsCanInvite
    }

    /// The organizer of an invite someone outside the family sent, as a
    /// guest: Google's entry for them when they're on the guest list, else
    /// one made from the address. Nil on the family's own events.
    static func outsideOrganizer(_ event: CalEvent, family: Set<String>) -> GoogleGuest? {
        guard let organizer = event.organizerEmail?.lowercased(), !family.contains(organizer),
              !isCalendarAddress(organizer), !familyOrganized(event, family: family) else { return nil }
        return event.guests?.first { $0.email.lowercased() == organizer }
            ?? GoogleGuest(email: organizer, responseStatus: "accepted", displayName: nil)
    }

    /// Whether it's an invite someone outside the family sent, with a guest
    /// list. It can't move to another family calendar: a move makes a copy
    /// and deletes the original, which Google takes as declining it. The
    /// website's isOutsideInvite.
    static func isOutsideInvite(_ event: CalEvent, family: Set<String>) -> Bool {
        event.sourceType == .google && !(event.guests ?? []).isEmpty && outsideOrganizer(event, family: family) != nil
    }

    /// The people on the event's Google guest list who aren't family (nor a
    /// room), as Google has them in order. On an invite someone outside the
    /// family sent, its organizer comes first; on the family's own events the
    /// organizer is family and shows among the faces instead.
    static func outsideGuests(_ event: CalEvent, family: Set<String>) -> [GoogleGuest] {
        let organizer = event.organizerEmail?.lowercased()
        let rest = (event.guests ?? []).filter { guest in
            let email = guest.email.lowercased()
            return !family.contains(email) && email != organizer && !isCalendarAddress(email)
        }
        return (outsideOrganizer(event, family: family).map { [$0] } ?? []) + rest
    }

    /// What the calendar shows on a family event with people from outside
    /// invited: how many haven't said no, and whether they all have (the mark
    /// then fades rather than going). Nil when there's nothing to show,
    /// including on an event someone else organized, whose guests are theirs.
    static func guestMark(_ event: CalEvent, family: Set<String>) -> (count: Int, allDeclined: Bool)? {
        guard familyOrganized(event, family: family) else { return nil }
        let guests = outsideGuests(event, family: family)
        guard !guests.isEmpty else { return nil }
        let coming = guests.filter { !$0.declined }.count
        return (coming, coming == 0)
    }

    /// "Grandma (yes), Coach B (hasn't answered)": the mark's words when the
    /// pointer is over it.
    static func guestSummary(_ guests: [GoogleGuest]) -> String {
        guests.map { "\($0.name) (\(answerWords($0.responseStatus)))" }.joined(separator: ", ")
    }

    static func answerWords(_ status: String) -> String {
        switch status {
        case "accepted": "yes"
        case "tentative": "maybe"
        case "declined": "no"
        default: "hasn't answered"
        }
    }

    /// A guest list with people invited and taken off: the website's
    /// mergeGuests (src/lib/calendar/guest-list.ts), so what shows at once is
    /// what Google will have.
    static func mergedGuests(_ list: [GoogleGuest]?, adding: [GoogleGuest], removing: [String]) -> [GoogleGuest]? {
        let gone = Set(removing.map { $0.lowercased() })
        var out = (list ?? []).filter { !gone.contains($0.email.lowercased()) }
        for guest in adding {
            let email = guest.email.trimmingCharacters(in: .whitespaces).lowercased()
            guard !gone.contains(email), !out.contains(where: { $0.email.lowercased() == email }) else { continue }
            out.append(GoogleGuest(email: email, responseStatus: "needsAction", displayName: guest.displayName))
        }
        return out.isEmpty ? nil : out
    }

    /// The people from outside the family invited to the family's events
    /// before: each once, those on events nearest `now` first, with the name
    /// Google last gave them. What the invite field suggests before Contacts.
    static func pastGuests(_ events: [CalEvent], family: Set<String>, now: Date = Date()) -> [GoogleGuest] {
        var nearest: [String: (guest: GoogleGuest, distance: TimeInterval)] = [:]
        for event in events where familyOrganized(event, family: family) {
            let distance = abs(event.start.timeIntervalSince(now))
            for guest in outsideGuests(event, family: family) {
                let key = guest.email.lowercased()
                if let seen = nearest[key], seen.distance <= distance {
                    if seen.guest.displayName == nil, guest.displayName != nil { nearest[key]?.guest.displayName = guest.displayName }
                    continue
                }
                var named = guest
                if named.displayName == nil { named.displayName = nearest[key]?.guest.displayName }
                nearest[key] = (named, distance)
            }
        }
        return nearest.values.sorted { a, b in
            a.distance == b.distance ? a.guest.email < b.guest.email : a.distance < b.distance
        }.map(\.guest)
    }

    // MARK: Places

    /// A location as the two lines it's shown on: the name, or the street
    /// of a bare address, then the rest. "Crowden School, 1475 Rose St,
    /// Berkeley" is "Crowden School" over "1475 Rose St, Berkeley".
    static func placeParts(_ location: String) -> (name: String, rest: String?) {
        let text = location.split(whereSeparator: \.isNewline).joined(separator: ", ")
            .trimmingCharacters(in: .whitespaces)
        guard let comma = text.range(of: ", ") else { return (text, nil) }
        let rest = text[comma.upperBound...].trimmingCharacters(in: .whitespaces)
        return (String(text[..<comma.lowerBound]), rest.isEmpty ? nil : rest)
    }

    /// The places the family's events are at, for the location card: each
    /// once, those of the events nearest `now` first (last week's and next
    /// week's before last month's). Written two ways, a place counts once,
    /// as its nearest event has it. What isn't somewhere is left out.
    static func recentPlaces(_ events: [CalEvent], now: Date = Date(), limit: Int = 8) -> [String] {
        var nearest: [String: (place: String, distance: TimeInterval)] = [:]
        for event in events where !event.isDrive && !event.dismissed {
            guard isPlace(event.location), let place = placeText(event.location) else { continue }
            let key = place.lowercased()
            let distance = abs(event.start.timeIntervalSince(now))
            if let had = nearest[key], had.distance <= distance { continue }
            nearest[key] = (place, distance)
        }
        return nearest.values
            .sorted { ($0.distance, $0.place) < ($1.distance, $1.place) }
            .prefix(limit)
            .map(\.place)
    }

    // MARK: Places and calls
    //
    // Where an event is, as opposed to how it's joined. A calendar's location
    // holds more than places: a call's link ("Click to join meeting:
    // https://…"), the word "Zoom", "TBD". The link to join by is found by the
    // database wherever it was written (CalEvent.joinURL); what's here is the
    // other half. The website has the same rules in src/lib/calendar/place.ts.

    /// A link in a location, with or without its scheme ("zoom.us/j/123").
    private static let link = try! NSRegularExpression(
        pattern: #"(?:https?://|www\.)\S+|\S+\.[a-z]{2,}/\S*"#, options: .caseInsensitive)
    /// Words that make the text beside a link its label, not a place.
    private static let linkLabel = try! NSRegularExpression(
        pattern: #"\b(?:join|click|meeting|zoom|teams|webex|online|virtual|video|call|link|here)\b"#,
        options: .caseInsensitive)
    private static let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:|/()[]–—-"))
    /// Not decided yet: nowhere to look up, but still somewhere to be driven.
    private static let undecided: Set<String> = ["tbd", "tba", "tbc", "n/a", "none", "unknown"]
    /// Not in person.
    private static let remote: Set<String> = [
        "online", "virtual", "remote", "zoom", "zoom call", "zoom meeting", "google meet", "meet", "teams",
        "microsoft teams", "facetime", "webex", "video call", "phone", "phone call",
    ]

    /// The location without its link: "Room 4" of "Room 4 — https://zoom.us/j/1",
    /// nothing of "Click to join meeting: https://…". A location with no
    /// link in it comes back as written.
    static func placeText(_ location: String?) -> String? {
        guard let location else { return nil }
        let all = NSRange(location.startIndex..., in: location)
        guard link.firstMatch(in: location, range: all) != nil else {
            let text = location.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        let text = link.stringByReplacingMatches(in: location, range: all, withTemplate: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: edges)
        let labels = linkLabel.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        return text.isEmpty || labels ? nil : text
    }

    /// Whether the location names somewhere: a thing to map and drive to.
    /// Not a link, "Zoom" or "TBD".
    static func isPlace(_ location: String?) -> Bool {
        guard let text = placeText(location)?.lowercased() else { return false }
        return !undecided.contains(text) && !remote.contains(text)
    }

    /// Whether an event happens on a call and nowhere else, so there's no
    /// drop-off or pick-up: it says so ("Zoom"), or it has a link to join and
    /// no place. A call with a place as well (a class with a remote option)
    /// isn't.
    static func isRemote(location: String?, joinURL: String?) -> Bool {
        if let text = placeText(location)?.lowercased(), remote.contains(text) { return true }
        return joinURL != nil && !isPlace(location)
    }

    private static let services: [(host: String, name: String)] = [
        ("zoom.us", "Zoom"), ("zoomgov.com", "Zoom"), ("meet.google.com", "Google Meet"),
        ("teams.microsoft.com", "Microsoft Teams"), ("teams.live.com", "Microsoft Teams"), ("webex.com", "Webex"),
        ("facetime.apple.com", "FaceTime"), ("whereby.com", "Whereby"), ("gotomeet.me", "GoTo Meeting"),
        ("gotomeeting.com", "GoTo Meeting"), ("goto.com", "GoTo Meeting"), ("join.skype.com", "Skype"),
        ("bluejeans.com", "BlueJeans"), ("chime.aws", "Amazon Chime"), ("meet.jit.si", "Jitsi"), ("doxy.me", "Doxy.me"),
    ]

    /// A booking service's redirect to the call it made names the call in its
    /// query: Acuity's is schedule.php?…&action=zoom (migration 00231).
    private static let redirects = ["zoom": "Zoom", "meet": "Google Meet", "teams": "Microsoft Teams"]

    /// What a join link is called: "Zoom", "Google Meet"; for a link to
    /// anything else, its site ("book.example.com").
    static func joinName(_ joinURL: String) -> String {
        guard let url = URL(string: joinURL), let host = url.host()?.lowercased() else { return "Link" }
        if host == "acuityscheduling.com" || host.hasSuffix(".acuityscheduling.com"),
           let action = URLComponents(url: url, resolvingAgainstBaseURL: false)?
               .queryItems?.first(where: { $0.name == "action" })?.value?.lowercased(),
           let call = redirects[action] {
            return call
        }
        if let service = services.first(where: { host == $0.host || host.hasSuffix("." + $0.host) }) { return service.name }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The one line a compact view has for where an event is: the place, else
    /// the call it's on, else whatever the location says ("TBD").
    static func whereLine(_ event: CalEvent) -> (text: String, call: Bool)? {
        let text = placeText(event.location)
        if isPlace(event.location), let text { return (text, false) }
        if let joinURL = event.joinURL { return (joinName(joinURL), true) }
        return text.map { ($0, remote.contains($0.lowercased())) }
    }

    /// The recent places that match what's been typed, by any word in them.
    static func matching(_ places: [String], _ query: String) -> [String] {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return places }
        return places.filter { $0.lowercased().contains(query) }
    }

    // MARK: Home

    /// Whether an event is at home, which needs no drop-off or pick-up:
    /// "Home"-style names, or the family's address matched on its street
    /// number and name.
    static func isHome(_ location: String?, homeAddress: String?) -> Bool {
        guard let location else { return false }
        func norm(_ s: String) -> String {
            let cleaned = s.lowercased().unicodeScalars.map { c -> Character in
                (c.isASCII && (CharacterSet.alphanumerics.contains(c) || c == " ")) ? Character(c) : " "
            }
            return String(cleaned).split(separator: " ").joined(separator: " ")
        }
        let loc = norm(location)
        if ["home", "house", "our house"].contains(loc) { return true }
        if let homeAddress {
            let street = norm(homeAddress).split(separator: " ").prefix(2).joined(separator: " ")
            if street.count >= 6, loc.hasPrefix(street) { return true }
        }
        return false
    }

    // MARK: Colour

    private static let palette = ["#2563eb", "#db2777", "#16a34a", "#d97706", "#7c3aed", "#0891b2"]

    /// The colour a member gets when none is set: the website's hash of the
    /// email into a fixed palette.
    static func hashColor(_ email: String) -> String {
        var hash: Int32 = 0
        for unit in email.utf16 { hash = hash &* 31 &+ Int32(truncatingIfNeeded: unit) }
        return palette[Int(abs(Int64(hash)) % Int64(palette.count))]
    }

    // MARK: Words

    /// "3:00 PM – 4:30 PM", the start alone with no end, "All day".
    static func timeRange(_ e: CalEvent, in calendar: Calendar = .current) -> String {
        if e.allDay { return "All day" }
        guard let end = e.end else { return clock(e.start, in: calendar) }
        return "\(clock(e.start, in: calendar)) – \(clock(end, in: calendar))"
    }

    /// "3:00 PM".
    static func clock(_ date: Date, in calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0
        return String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, c.minute ?? 0, h < 12 ? "AM" : "PM")
    }

    /// "3 PM", "3:15 PM": shorter, for tight rows.
    static func shortClock(_ date: Date, in calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0
        let hour = h % 12 == 0 ? 12 : h % 12
        let half = h < 12 ? "AM" : "PM"
        return (c.minute ?? 0) == 0 ? "\(hour) \(half)" : String(format: "%d:%02d %@", hour, c.minute ?? 0, half)
    }

    /// The grid's hour labels: "12 AM", "9 AM", "Noon", "3 PM".
    static func hourLabel(_ hour: Int) -> String {
        let h = hour % 24
        if h == 0 { return "12 AM" }
        if h == 12 { return "Noon" }
        return h < 12 ? "\(h) AM" : "\(h - 12) PM"
    }

    /// The title with its calendar's name in front ("FSB: Practice"), the way
    /// the website's cards show it: always for TeamSnap and ICS calendars,
    /// otherwise only when the owner has more than one calendar.
    static func calendarLabel(_ event: CalEvent, source: CalSource?, activeSourcesOfOwner: Int) -> String? {
        guard let source, let name = source.name, !name.isEmpty else { return nil }
        if source.sourceType == .teamsnap || source.sourceType == .ics || activeSourcesOfOwner > 1 { return name }
        return nil
    }

    /// Every occurrence of the repeating event `event` is one of, itself
    /// included: the rows on the same calendar from the same Google series.
    /// Just the event when it doesn't repeat.
    static func series(of event: CalEvent, in events: [CalEvent]) -> [CalEvent] {
        guard event.sourceType == .google, let series = event.recurringEventID else { return [event] }
        return events.filter { $0.id == event.id || ($0.recurringEventID == series && $0.sourceID == event.sourceID) }
    }

    /// Whether deleting can offer the whole series as well as the one event.
    static func repeats(_ event: CalEvent) -> Bool {
        event.sourceType == .google && event.recurringEventID != nil
    }

    private static let weekdayNames = ["MO": "Mon", "TU": "Tue", "WE": "Wed", "TH": "Thu", "FR": "Fri", "SA": "Sat", "SU": "Sun"]
    private static let weekdayOrder = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

    /// "Weekly", "Every 2 weeks", "Weekly on Mon, Wed", "Monthly until Jun 30,
    /// 2026", with a best-effort reading of anything fancier.
    static func repeatText(_ rrule: String) -> String {
        var parts: [String: String] = [:]
        for piece in rrule.split(separator: ";") {
            guard let eq = piece.firstIndex(of: "="), eq != piece.startIndex else { continue }
            parts[piece[..<eq].uppercased()] = String(piece[piece.index(after: eq)...])
        }
        let interval = Int(parts["INTERVAL"] ?? "1") ?? 1
        let until = parts["UNTIL"].flatMap(untilText)

        if let nice = niceRepeat(parts, interval: interval) {
            if parts["UNTIL"] == nil { return nice }
            if let until { return "\(nice) until \(until)" }
        }

        guard let freq = parts["FREQ"]?.lowercased() else { return "Repeats" }
        let noun = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"][freq]
        var base = noun.map { interval > 1 ? "Every \(interval) \($0)s" : "Every \($0)" } ?? "Repeats"
        if let count = parts["COUNT"] { base += ", \(count) times" }
        if let until { base += " until \(until)" }
        return base
    }

    private static func niceRepeat(_ parts: [String: String], interval: Int) -> String? {
        guard let freq = parts["FREQ"], parts["COUNT"] == nil,
              parts.keys.allSatisfy({ ["FREQ", "INTERVAL", "UNTIL", "BYDAY", "WKST"].contains($0) })
        else { return nil }
        let byDay = parts["BYDAY"].map { $0.split(separator: ",").map(String.init) } ?? []
        guard byDay.allSatisfy({ weekdayNames[$0] != nil }) else { return nil }
        switch (freq, interval) {
        case ("DAILY", 1) where byDay.isEmpty: return "Daily"
        case ("WEEKLY", 1):
            if byDay.count <= 1 { return "Weekly" }
            return "Weekly on " + byDay.compactMap { weekdayNames[$0] }.joined(separator: ", ")
        case ("WEEKLY", 2) where byDay.count <= 1: return "Every 2 weeks"
        case ("MONTHLY", 1) where byDay.isEmpty: return "Monthly"
        case ("YEARLY", 1) where byDay.isEmpty: return "Yearly"
        default: return nil
        }
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "20260630T235959Z" → "Jun 30, 2026".
    private static func untilText(_ value: String) -> String? {
        guard let day = untilDay(value), (1...12).contains(day.month) else { return nil }
        return "\(months[day.month - 1]) \(day.day), \(day.year)"
    }

    /// The last day an UNTIL allows: a bare date as it is ("20260630"), an
    /// instant ("20260701T065959Z") as the day it falls on here.
    static func untilDay(_ value: String, in calendar: Calendar = .current) -> Day? {
        let digits = value.prefix(8)
        guard digits.count == 8, digits.allSatisfy(\.isNumber),
              let y = Int(digits.prefix(4)), let m = Int(digits.dropFirst(4).prefix(2)), let d = Int(digits.suffix(2))
        else { return nil }
        let clock = value.dropFirst(8)
        guard clock.hasPrefix("T"), clock.hasSuffix("Z"), clock.count == 8,
              let h = Int(clock.dropFirst().prefix(2)), let min = Int(clock.dropFirst(3).prefix(2)), let sec = Int(clock.dropFirst(5).prefix(2)),
              let instant = utc.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: sec))
        else { return Day(year: y, month: m, day: d) }
        return Day(instant, in: calendar)
    }

    // MARK: Repeating, as the card edits it

    /// "Every week": what the card calls each way of repeating.
    static func repeatLabel(_ every: Repeat.Every) -> String {
        switch every {
        case .day: "Every day"
        case .weekday: "Every weekday"
        case .week: "Every week"
        case .twoWeeks: "Every 2 weeks"
        case .month: "Every month"
        case .year: "Every year"
        case .other(let body): body.isEmpty ? "Repeats" : repeatText(body)
        }
    }

    private static func ruleParts(_ rrule: String) -> [(key: String, value: String)] {
        rrule.split(separator: ";").compactMap { piece in
            guard let eq = piece.firstIndex(of: "="), eq != piece.startIndex else { return nil }
            return (piece[..<eq].uppercased(), String(piece[piece.index(after: eq)...]))
        }
    }

    /// An RRULE body as the card's choice. Anything the choices can't say is
    /// kept whole, less its end, which the card edits on its own.
    static func repeats(from rrule: String, in calendar: Calendar = .current) -> Repeat {
        let parts = ruleParts(rrule)
        let until = parts.first { $0.key == "UNTIL" }.flatMap { untilDay($0.value, in: calendar) }
        let rest = parts.filter { $0.key != "UNTIL" }
        let body = rest.map { "\($0.key)=\($0.value)" }.joined(separator: ";")
        var named: [String: String] = [:]
        for part in rest where part.key != "WKST" { named[part.key] = part.value }
        let freq = named.removeValue(forKey: "FREQ")
        let interval = Int(named.removeValue(forKey: "INTERVAL") ?? "1") ?? 1
        let byDay = named.removeValue(forKey: "BYDAY").map { Set($0.split(separator: ",").map(String.init)) } ?? []
        var every = Repeat.Every.other(body)
        if named.isEmpty {
            switch (freq, interval) {
            case ("DAILY", 1) where byDay.isEmpty: every = .day
            case ("WEEKLY", 1) where byDay == ["MO", "TU", "WE", "TH", "FR"]: every = .weekday
            case ("WEEKLY", 1) where byDay.count <= 1 && byDay.allSatisfy { weekdayNames[$0] != nil }: every = .week
            case ("WEEKLY", 2) where byDay.count <= 1 && byDay.allSatisfy { weekdayNames[$0] != nil }: every = .twoWeeks
            case ("MONTHLY", 1) where byDay.isEmpty: every = .month
            case ("YEARLY", 1) where byDay.isEmpty: every = .year
            default: break
            }
        }
        return Repeat(every: every, until: until)
    }

    /// The card's choice as an RRULE body, anchored to the event's own start
    /// by Google. The end is the whole of its last day here: a bare date for
    /// an all-day event, else that day's last second as a UTC instant, which
    /// is what Google wants for each. Nil when there's no rule to send.
    static func rrule(_ rule: Repeat, allDay: Bool, in calendar: Calendar = .current) -> String? {
        var body: String
        switch rule.every {
        case .day: body = "FREQ=DAILY"
        case .weekday: body = "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"
        case .week: body = "FREQ=WEEKLY"
        case .twoWeeks: body = "FREQ=WEEKLY;INTERVAL=2"
        case .month: body = "FREQ=MONTHLY"
        case .year: body = "FREQ=YEARLY"
        case .other(let kept):
            guard !kept.isEmpty else { return nil }
            body = kept
        }
        guard let until = rule.until else { return body }
        if allDay {
            body += String(format: ";UNTIL=%04d%02d%02d", until.year, until.month, until.day)
        } else {
            let last = until.adding(days: 1, in: calendar).start(in: calendar).addingTimeInterval(-1)
            let c = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: last)
            body += String(
                format: ";UNTIL=%04d%02d%02dT%02d%02d%02dZ",
                c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0
            )
        }
        return body
    }

    /// "1h 30min", "45min", "2h": how long an event runs.
    static func length(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int((end.timeIntervalSince(start) / 60).rounded()))
        let (h, m) = (minutes / 60, minutes % 60)
        if h == 0 { return "\(m)min" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)min"
    }

    // MARK: Changing hands

    /// Who's going along once an event moves to another member's calendar:
    /// whoever had it is assumed to still be going, and the new owner drops
    /// off the list (the owner is implicit).
    static func goingAfterMove(_ going: [String], from previous: String, to owner: String) -> [String] {
        var list = going.filter { $0 != owner }
        if previous != owner, !list.contains(previous) { list.append(previous) }
        return list
    }

    // MARK: New events

    /// Where a new event starts: the next round hour when the day is today,
    /// 9:00 otherwise; an hour long.
    static func newEventTimes(on day: Day, now: Date = Date(), in calendar: Calendar = .current) -> (start: Date, end: Date) {
        var startMinute = 9 * 60
        if day == Day(now, in: calendar) {
            startMinute = min((minutes(now, in: calendar) / 60 + 1) * 60, 23 * 60)
        }
        let start = day.at(minutes: startMinute, in: calendar)
        return (start, start.addingTimeInterval(3600))
    }

    /// Moving the start keeps the length (a quarter of an hour at least).
    static func moveStart(_ draft: inout EventDraft, to start: Date) {
        let length = max(draft.end.timeIntervalSince(draft.start), 15 * 60)
        draft.start = start
        draft.end = start.addingTimeInterval(length)
    }

    /// An end at or before the start snaps to a quarter of an hour after it.
    /// All day, it's a last day, never before the first.
    static func moveEnd(_ draft: inout EventDraft, to end: Date, in calendar: Calendar = .current) {
        if draft.allDay {
            let first = Day(draft.start, in: calendar)
            draft.end = max(first, Day(end, in: calendar)).at(minutes: 10 * 60, in: calendar)
            return
        }
        draft.end = end <= draft.start ? draft.start.addingTimeInterval(15 * 60) : end
    }
}
