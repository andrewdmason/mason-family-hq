import Foundation

// Travel time (migration 00241): how long it takes to get to and from every
// event away from home, drawn as a striped band before and after it. Only the
// apps draw it; nothing is written to Google, where drop-off and pick-up
// blocks stay the only travel that's a real event.
//
// - Every timed event somewhere away from home gets a band each way, for
//   everyone shown: its home↔event drive time, as the website worked it out
//   (`CalEvent.driveMinutes`). One with no drive time yet gets none. Calls,
//   events at home, all-day events and drives get none.
// - A leg a drop-off or pick-up block already drives gets no band: the block
//   is that travel.
// - One person's two away events too close together to go home in between
//   (lunch downtown, then a meeting nearby) have one band between them, the
//   drive straight from one place to the other (`DriveLeg`, worked out by the
//   website for the pairs coming up), in place of the drive home and the
//   drive out. Until it's worked out, the two home bands stand.
// - A reminder to set off ("Leave for SFO") is the drive itself, so it gets
//   no band, and nor does the way to what it's for.
// - Travel time set by hand on an event (`TravelOverride`) beats the worked
//   out time: None treats it as at home (the neighbours'), minutes as the
//   drive each way. It can be one way, the drive there and not back (a
//   lesson someone else brings them home from), with either time. It's the
//   family's: getting there takes as long whoever's going.
// - Two of a person's events with less time between them than the drive are
//   a Tight conflict, listed with the clashes. Real clashes (the events
//   overlap) are the clashes' own; a pair kept on purpose doesn't warn.
// - Each member says whether they see any of it (`showTravel`, Settings),
//   synced so the iPhone follows.

/// Travel time set by hand on an event: a row of calendar_event_travel.
struct TravelOverride: Hashable, Codable, Sendable {
    enum Scope: String, Codable, Sendable {
        case event, series
    }

    var scope: Scope
    /// An event as `CalendarRules.hideTarget` names it, or a series' Google id.
    var target: String
    /// 0 is None; nil is the worked-out time (a row only for `oneWay`).
    var minutes: Int?
    /// Only the drive there, not back (migration 00242).
    var oneWay = false

    static let columns = "scope, target, minutes, one_way"
    /// Before migration 00242.
    static let olderColumns = "scope, target, minutes"

    enum CodingKeys: String, CodingKey {
        case scope, target, minutes
        case oneWay = "one_way"
    }
}

extension TravelOverride {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scope = try c.decode(Scope.self, forKey: .scope)
        target = try c.decode(String.self, forKey: .target)
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
        oneWay = try c.decodeIfPresent(Bool.self, forKey: .oneWay) ?? false
    }
}

/// The drive straight from one place to another, by the locations as the
/// events have them: a row of calendar_drive_legs. No minutes when no route
/// was found.
struct DriveLeg: Hashable, Codable, Sendable {
    var from: String
    var to: String
    var minutes: Int?

    static let columns = "from_location, to_location, minutes"

    enum CodingKeys: String, CodingKey {
        case from = "from_location", to = "to_location", minutes
    }
}

/// One stretch of travel drawn beside an event.
struct TravelLeg: Hashable, Sendable {
    var minutes: Int
    /// Straight from another event, not from home: that event's title.
    var from: String?
}

/// The travel either side of one person's event.
struct EventTravel: Hashable, Sendable {
    /// Getting there: from home, or straight from the event before.
    var before: TravelLeg?
    /// Getting home.
    var after: TravelLeg?

    var isEmpty: Bool { before == nil && after == nil }
}

/// Two of one person's events with less time between them than it takes to
/// get from one to the other.
struct TightPair: Hashable, Sendable, Identifiable {
    var member: String
    var a: UUID
    var b: UUID
    /// The drive, and the time there is for it, in minutes.
    var drive: Int
    var gap: Int

    var id: String { "tight|\(a.uuidString)|\(b.uuidString)" }
    var pair: ConflictPair { ConflictPair(member: member, a: a, b: b) }
}

/// The calendar's travel, worked out with the board.
struct TravelPlan: Sendable {
    /// Member → event → the travel either side of it, for that member.
    var legs: [String: [UUID: EventTravel]] = [:]
    var tight: [TightPair] = []

    func travel(_ member: String?, _ id: UUID) -> EventTravel? {
        member.flatMap { legs[$0]?[id] }
    }
}

enum Travel {
    /// How long after a reminder to leave the event it's for can start.
    static let leavingReach = 6 * 60
    /// The least time at home worth driving back for.
    static let homeStay = 30
    /// The times a menu offers, besides Auto and None.
    static let choices = [15, 30, 45, 60]

    /// Whether an event can have travel at all: a timed event (not a drive)
    /// somewhere, not only on a call.
    static func applies(_ event: CalEvent) -> Bool {
        !event.allDay && !event.isDrive && CalendarRules.isPlace(event.location)
            && !CalendarRules.isRemote(location: event.location, joinURL: event.joinURL)
    }

    /// The time set by hand on an event: its own, else its series'.
    static func override(for event: CalEvent, in overrides: [TravelOverride]) -> TravelOverride? {
        let own = CalendarRules.hideTarget(event)
        if let mine = overrides.first(where: { $0.scope == .event && $0.target == own }) { return mine }
        guard CalendarRules.repeats(event), let series = event.recurringEventID else { return nil }
        return overrides.first { $0.scope == .series && $0.target == series }
    }

    /// Where a menu's choice is kept: a repeating Google event's for all of
    /// it (travel to the weekly lesson is the same every week), else the
    /// event's own.
    static func scope(for event: CalEvent) -> (scope: TravelOverride.Scope, target: String) {
        if CalendarRules.repeats(event), let series = event.recurringEventID { return (.series, series) }
        return (.event, CalendarRules.hideTarget(event))
    }

    /// The worked-out time, before any set by hand: nil at home, or not
    /// worked out yet.
    static func auto(_ event: CalEvent, homeAddress: String?) -> Int? {
        guard applies(event), !CalendarRules.isHome(event.location, homeAddress: homeAddress) else { return nil }
        return event.driveMinutes
    }

    /// Where an event puts whoever's at it, for travel: at home, away (with
    /// the drive each way when it's known), or nowhere in particular (a
    /// call, no place), which leaves the travel around it alone.
    enum Place: Equatable {
        case home
        /// `oneWay`: only the drive there, not home again.
        case away(minutes: Int?, location: String, oneWay: Bool)
    }

    static func place(of event: CalEvent, overrides: [TravelOverride], homeAddress: String?) -> Place? {
        guard applies(event), let location = event.location?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }
        let set = override(for: event, in: overrides)
        let oneWay = set?.oneWay ?? false
        if let minutes = set?.minutes { return minutes == 0 ? .home : .away(minutes: minutes, location: location, oneWay: oneWay) }
        if CalendarRules.isHome(location, homeAddress: homeAddress) { return .home }
        return .away(minutes: event.driveMinutes, location: location, oneWay: oneWay)
    }

    /// Everyone's travel, and the Tight pairs. `items` are the board's
    /// events; `notGoing` says the one whose calendar it's on isn't (not
    /// going, declined, deleted), so it's not in their day.
    static func plan(
        items: [EventItem], rows: [UUID: CalEvent], overrides: [TravelOverride], legs: [DriveLeg],
        homeAddress: String?, keeps: [ConflictKeep], notGoing: (CalEvent) -> Bool
    ) -> TravelPlan {
        var straight: [String: Int] = [:]
        for leg in legs { if let m = leg.minutes { straight[leg.from + "\u{0}" + leg.to] = m } }
        var dropped = Set<UUID>(), picked = Set<UUID>()
        for row in rows.values {
            guard let source = row.driveSourceEventID else { continue }
            if row.driveDuty == .pickup { picked.insert(source) } else { dropped.insert(source) }
        }
        let kept = Set(keeps.map { CalendarRules.keepKey($0.memberEmail, $0.a, $0.aStart, $0.b, $0.bStart) })

        struct Stop {
            var item: EventItem
            var place: Place
            var start: Date
            var end: Date
            /// It's the setting off itself: "Leave for SFO".
            var leaving: Bool { TripPrefill.isLeaving(item.event.title) }
        }
        var days: [String: [Stop]] = [:]
        for item in items {
            let e = item.event
            guard !e.allDay, !e.isDrive, !item.isBar, !item.inBand,
                  let place = place(of: e, overrides: overrides, homeAddress: homeAddress) else { continue }
            let start = CalendarRules.blockStart(e)
            let stop = Stop(item: item, place: place, start: start, end: e.end ?? start.addingTimeInterval(30 * 60))
            if !notGoing(e), !CalendarRules.ownerDeclined(e) { days[e.memberEmail, default: []].append(stop) }
            for person in item.attendees where person != e.memberEmail { days[person, default: []].append(stop) }
        }

        var plan = TravelPlan()
        for (person, stops) in days {
            let stops = stops.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
            var out: [UUID: EventTravel] = [:]
            for stop in stops {
                guard !stop.leaving, case .away(let minutes?, _, let oneWay) = stop.place else { continue }
                let id = stop.item.id
                out[id] = EventTravel(
                    before: dropped.contains(id) ? nil : TravelLeg(minutes: minutes),
                    after: picked.contains(id) || oneWay ? nil : TravelLeg(minutes: minutes)
                )
            }
            func tight(_ a: Stop, _ b: Stop, drive: Int, gap: Int) {
                guard drive > gap else { return }
                let (x, y) = (a.item.event, b.item.event)
                let (nx, ny) = (CalendarRules.conflictName(x), CalendarRules.conflictName(y))
                let key = nx < ny ? CalendarRules.keepKey(person, nx, x.start, ny, y.start)
                    : CalendarRules.keepKey(person, ny, y.start, nx, x.start)
                guard !kept.contains(key) else { return }
                plan.tight.append(TightPair(member: person, a: x.id, b: y.id, drive: drive, gap: gap))
            }
            // Each stop against the one before it that ends last: an event
            // inside a longer one is no break in it.
            var last: Stop?
            for b in stops {
                defer { if last == nil || b.end > last!.end { last = b } }
                guard let a = last else { continue }
                let gap = Int(b.start.timeIntervalSince(a.end) / 60)
                if gap < 0 {
                    // They overlap: a clash of the clashes' own, and no
                    // travel between them to draw.
                    out[a.item.id]?.after = nil
                    out[b.item.id]?.before = nil
                    continue
                }
                if a.leaving {
                    // The reminder said when to go.
                    if gap <= leavingReach { out[b.item.id]?.before = nil }
                    continue
                }
                if b.leaving { continue }
                switch (a.place, b.place) {
                case (.away(let am, let al, _), .away(let bm, let bl, _)):
                    // Not long enough between them to go home: they stay
                    // (the same place) or go straight on (another).
                    guard let am, let bm, gap < am + bm + homeStay else { continue }
                    if al.lowercased() == bl.lowercased() {
                        out[a.item.id]?.after = nil
                        out[b.item.id]?.before = nil
                        continue
                    }
                    guard let drive = straight[al + "\u{0}" + bl] else { continue }
                    out[a.item.id]?.after = nil
                    out[b.item.id]?.before = dropped.contains(b.item.id) ? nil : TravelLeg(minutes: drive, from: a.item.event.title)
                    tight(a, b, drive: drive, gap: gap)
                case (.away(let am?, _, false), .home):
                    // One way: they're not the ones driving home from it.
                    tight(a, b, drive: am, gap: gap)
                case (.home, .away(let bm?, _, _)):
                    tight(a, b, drive: bm, gap: gap)
                default:
                    break
                }
            }
            let shown = out.filter { !$0.value.isEmpty }
            if !shown.isEmpty { plan.legs[person] = shown }
        }
        let starts = Dictionary(items.map { ($0.id, $0.event.start) }, uniquingKeysWith: { a, _ in a })
        plan.tight.sort { x, y in
            let (sx, sy) = (starts[x.a] ?? .distantPast, starts[y.a] ?? .distantPast)
            return sx == sy ? x.id < y.id : sx < sy
        }
        return plan
    }

    /// "18 min", "1h 5m".
    static func length(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        let (h, m) = (minutes / 60, minutes % 60)
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}

extension Board {
    /// The travel either side of an event, for `member`.
    func travel(_ member: String?, _ id: UUID) -> EventTravel? { travelPlan.travel(member, id) }
}

enum TravelWords {
    /// What a band says: "18 min", "7 min from Lunch with Sam" where there's room.
    static func label(_ leg: TravelLeg, room: CGFloat) -> String {
        let time = Travel.length(leg.minutes)
        guard let from = leg.from, room >= 130 else { return time }
        return "\(time) from \(from)"
    }

    /// For VoiceOver: "Drive there, 18 minutes, leave 3:42 PM", "From Lunch
    /// with Sam, 7 minutes", "Drive home, 18 minutes".
    static func spoken(_ leg: TravelLeg, after: Bool, event item: EventItem) -> String {
        let time = "\(leg.minutes) minutes"
        if after { return "Drive home, \(time)" }
        let leave = CalendarRules.blockStart(item.event).addingTimeInterval(-Double(leg.minutes) * 60)
        let clock = CalendarRules.shortClock(leave, in: item.calendar())
        return "\(leg.from.map { "From \($0)" } ?? "Drive there"), \(time), leave \(clock)"
    }

    /// The Auto choice: "Auto (18 min)", "Auto (at home)", "Auto (not worked out yet)".
    static func auto(_ minutes: Int?, atHome: Bool) -> String {
        if atHome { return "Auto (at home)" }
        return minutes.map { "Auto (\(Travel.length($0)))" } ?? "Auto (not worked out yet)"
    }

    /// What an event's travel is set to, for its card: "18 min each way",
    /// "18 min there", "No travel time", "45 min each way, set by hand".
    static func summary(auto: Int?, set: Int?, atHome: Bool, oneWay: Bool = false) -> String {
        let way = oneWay ? "there" : "each way"
        if let set { return set == 0 ? "No travel time" : "\(Travel.length(set)) \(way), set by hand" }
        if atHome { return "At home, no travel time" }
        return auto.map { "\(Travel.length($0)) \(way)" } ?? "Travel time not worked out yet"
    }
}
