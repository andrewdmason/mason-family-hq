import Foundation

/// What a duty shows as on a card: nobody yet, not needed, or whoever's doing it.
enum DutyChip: Hashable, Sendable {
    case unset
    case notNeeded
    case person(initial: String, color: String)
}

/// One event as the views draw it: the row that owns it, who else is going,
/// and everything the website's `display` works out for a card.
struct EventItem: Identifiable, Hashable, Sendable {
    var event: CalEvent
    var day: Day
    /// The trip's zone, when its day is drawn in another place's time.
    var zone: TimeZone?
    /// The zone it ends in, when that's another: a flight's far end.
    var endZone: TimeZone?
    /// The other family members going, in family order.
    var attendees: [String]
    /// "#rrggbb": the kid's on a drive block, else the owner's.
    var color: String
    /// The calendar's name, when it goes in front of the title.
    var label: String?
    /// The calendar or team it's from, for the event sheet, when that has a
    /// name; whose it is, the sheet already shows.
    var sourceName: String?
    var conflict = false
    /// Flagged by the signed-in member (Shared/Flags.swift): drawn with the
    /// same ⚠️ as a clash.
    var flagged = false
    /// Out of sight unless Settings asks for hidden events: declined or not
    /// going, or hidden by the signed-in member themselves.
    var hidden = false
    /// Hidden by the signed-in member (a long-press), which they can undo.
    var hiddenByMe = false
    /// On the signed-in member's calendar, or they're going or driving.
    var involved = false
    /// Drop-off and pick-up, when the event is one that needs driving to.
    var duties: [DutyKind: DutyChip]?
    var isTeamsnap = false
    /// The last day of one drawn as a bar across days rather than on one:
    /// an all-day event of two days or more, or a stay or rental car (or
    /// anything a day or longer) with times. Nil for the rest.
    var through: Day?
    /// What a bar is, for its icon: a stay or a car, else nothing in particular.
    var barKind: PieceKind?
    /// A trip's stay (attached to it, or a hotel within its dates for its
    /// people): the trip's band and panel say it, so the week doesn't.
    var tripStay = false
    /// The trip or suggested trip whose band a bar is folded into, rather
    /// than drawn across the week as well: a trip's stays, an all-day event
    /// over the same days ("Spring Break"), what a suggestion is from. A
    /// trip's id, or a suggestion's key; its card says what's folded in.
    var foldedInto: String?

    var id: UUID { event.id }

    /// Whether a trip's band (or a suggestion's) says it, so the day doesn't:
    /// a trip's stay, or a bar folded into the band.
    var inBand: Bool { tripStay || foldedInto != nil }

    /// Whether it's drawn as a bar across its days.
    var isBar: Bool { through != nil }

    /// Whether a bar covers `day`.
    func covers(_ day: Day) -> Bool { through.map { self.day <= day && day <= $0 } ?? false }

    /// The calendar its times are read in: the trip's, on a day away.
    func calendar(in base: Calendar = .current) -> Calendar {
        guard let zone else { return base }
        var calendar = base
        calendar.timeZone = zone
        return calendar
    }

    /// The calendar its end is read in: where it lands, for a flight to
    /// another clock, else the one its start is in.
    func endCalendar(in base: Calendar = .current) -> Calendar {
        var calendar = calendar(in: base)
        if let endZone { calendar.timeZone = endZone }
        return calendar
    }

    /// "3:00 PM – 4:30 PM", each end on its own clock.
    func timeRange(in base: Calendar = .current) -> String {
        guard endZone != nil, !event.allDay, let end = event.end else {
            return CalendarRules.timeRange(event, in: calendar(in: base))
        }
        return "\(CalendarRules.clock(event.start, in: calendar(in: base))) – \(CalendarRules.clock(end, in: endCalendar(in: base)))"
    }

    /// Where it sits on its day's hours, each end on its own clock.
    func span(in base: Calendar = .current) -> Span {
        let there = calendar(in: base), landed = endCalendar(in: base)
        var span = CalendarRules.span(event, in: there)
        guard endZone != nil, let end = event.end else { return span }
        // Landing on another day runs to midnight; one that lands by the
        // clock before it left (a short hop west) is still a sliver.
        span.end = Day(end, in: landed) > Day(event.start, in: there)
            ? 24 * 60 : min(max(CalendarRules.minutes(end, in: landed), span.start + 15), 24 * 60)
        return span
    }

    /// "FSB: Practice".
    var title: String { label.map { "\($0): \(event.title)" } ?? event.title }

    /// A drive that still needs someone.
    var needsDriver: Bool {
        guard let duties, event.location != nil else { return false }
        return duties.values.contains(.unset)
    }
}

/// The calendar worked out from the local copy: the website client's pipeline
/// (calendar-client.tsx) from raw rows to what's on screen.
struct Board: Sendable {
    var members: [Member] = []
    var sources: [UUID: CalSource] = [:]
    /// Every logical event, hidden ones included, by start.
    var items: [EventItem] = []
    var byDay: [Day: [EventItem]] = [:]
    /// Every row as read, for following a drive block back to its event.
    var rows: [UUID: CalEvent] = [:]
    var logistics = Logistics()
    /// What the signed-in member has hidden from their own view.
    var hides: [EventHide] = []
    /// The days drawn in another place's time (a trip), and which place's.
    var away: [Day: TimeZone] = [:]
    /// The signed-in member's flights to another clock, by departure: what
    /// changes whose time it is partway through a day.
    var crossings: [ClockCrossing] = []
    /// Every trip, worked out (what's open, which day is in which time), by start.
    var trips: [TripView] = []
    /// Trips the calendar thinks are there, waiting for a yes.
    var suggestions: [TripSuggestion] = []
    /// Each pair of one member's events that clash, earliest first.
    var conflictPairs: [ConflictPair] = []
    /// Travel time either side of everyone's events, and the pairs too
    /// close together for the drive (`Travel`). Empty when the signed-in
    /// member has it switched off.
    var travelPlan = TravelPlan()

    /// The calendar `day` is drawn in: the trip's zone on a day away.
    func calendar(on day: Day, in base: Calendar = .current) -> Calendar {
        guard let zone = away[day] else { return base }
        var calendar = base
        calendar.timeZone = zone
        return calendar
    }

    /// The calendar for a time of day on `day`'s grid: on a day with a
    /// flight, home's before it leaves and the other end's after.
    func calendar(on day: Day, atMinutes minutes: Int, in base: Calendar = .current) -> Calendar {
        for crossing in crossings {
            for zone in [crossing.from, crossing.to] {
                var calendar = base
                calendar.timeZone = zone
                let date = day.at(minutes: minutes, in: calendar)
                if ClockCrossing.zone(at: date, crossings: crossings)?.identifier == zone.identifier { return calendar }
            }
        }
        return calendar(on: day, in: base)
    }

    /// The calendar `day` is in at `moment`: where the member is by then.
    func calendar(on day: Day, at moment: Date, in base: Calendar = .current) -> Calendar {
        guard let zone = ClockCrossing.zone(at: moment, crossings: crossings) else { return calendar(on: day, in: base) }
        var local = base
        local.timeZone = zone
        return local
    }

    /// The calendar a new event on `day` is timed in: now's, today, else the morning's.
    func newEventCalendar(on day: Day, now: Date, in base: Calendar = .current) -> Calendar {
        let current = calendar(on: day, at: now, in: base)
        return day == Day(now, in: current) ? current : calendar(on: day, atMinutes: 9 * 60, in: base)
    }

    /// The zone a moment is drawn in: on the day of a flight, where the
    /// member is by then; else the trip's, on a day away. Nil is the
    /// device's own time.
    func zone(at date: Date) -> TimeZone? {
        ClockCrossing.zone(at: date, crossings: crossings) ?? CalendarRules.zone(at: date, away: away)
    }

    /// The zone an event ends in, when that isn't the one it starts in: a
    /// flight's far end.
    func endZone(of event: CalEvent) -> TimeZone? {
        guard !event.allDay, let end = event.end,
              let crossing = crossings.first(where: { $0.start == event.start && $0.end == end }),
              TripPrefill.kind(of: event) == .flight
        else { return nil }
        return crossing.to
    }

    /// The clocks a day goes through, in order, when a flight changes them
    /// partway: "Pacific", "Mountain". Empty on any other day.
    private func clocks(on day: Day) -> [String] {
        var names: [String] = []
        for crossing in crossings where crossing.day == day {
            for name in [crossing.from, crossing.to].map(CalendarRules.clockPlace) where names.last != name { names.append(name) }
        }
        return names
    }

    /// "Costa Rica time · 2h ahead", on a day drawn in a clock that isn't the
    /// family's at home. A day in home time says nothing, wherever the device
    /// is: opened on a trip, the days back home aren't the ones to mark. The
    /// day of a flight says both: "Pacific, then Mountain time".
    func zoneNote(on day: Day, in base: Calendar = .current, home: TimeZone = CalendarRules.familyZone) -> String? {
        let clocks = clocks(on: day)
        if clocks.count > 1 { return "\(clocks.joined(separator: ", then ")) time" }
        let calendar = calendar(on: day, in: base)
        let noon = day.at(minutes: 12 * 60, in: calendar)
        guard calendar.timeZone.secondsFromGMT(for: noon) != home.secondsFromGMT(for: noon) else { return nil }
        return CalendarRules.zoneNote(calendar.timeZone, home: home, at: noon)
    }

    /// Just the place of that note ("Costa Rica", "Mountain"), for where the whole of it won't fit.
    func zonePlace(on day: Day, in base: Calendar = .current, home: TimeZone = CalendarRules.familyZone) -> String? {
        let clocks = clocks(on: day)
        if clocks.count > 1 { return clocks.joined(separator: " → ") }
        return zoneNote(on: day, in: base, home: home).map { _ in CalendarRules.clockPlace(calendar(on: day, in: base).timeZone) }
    }

    func trip(_ id: UUID?) -> TripView? {
        guard let id else { return nil }
        return trips.first { $0.id == id }
    }

    /// The trips on a day, the signed-in member's first.
    func trips(on day: Day, me: String?) -> [TripView] {
        trips.filter { $0.trip.contains(day) }.sorted { a, b in
            let (ma, mb) = (me.map(a.trip.travelers.contains) ?? false, me.map(b.trip.travelers.contains) ?? false)
            return ma && !mb
        }
    }

    /// Events that could be pieces of a trip: its travelers' events from the
    /// day before it to the day after, not drives, not attached already.
    func candidates(for trip: Trip) -> [EventItem] {
        let attached = Set(trip.pieces.compactMap(\.eventID))
        let first = trip.start.adding(days: -1, in: CalendarRules.utc), last = trip.end.adding(days: 1, in: CalendarRules.utc)
        return items.filter { item in
            !item.event.isDrive && !item.hidden && !attached.contains(item.id) && item.day >= first && item.day <= last
                && (trip.travelers.contains(item.event.memberEmail) || !Set(item.attendees).isDisjoint(with: trip.travelers))
        }
    }

    func member(_ email: String?) -> Member? {
        guard let email else { return nil }
        return members.first { $0.email == email }
    }

    var parents: [Member] { members.filter { $0.role.isParent } }

    /// Everyone in the family by email, lowercased: who isn't an outside guest.
    var family: Set<String> { Set(members.map { $0.email.lowercased() }) }

    /// The people from outside the family on the event's guest list.
    func outsideGuests(_ event: CalEvent) -> [GoogleGuest] {
        CalendarRules.outsideGuests(event, family: family)
    }

    /// Whether people can be invited to the event from here.
    func invitesOutsiders(_ event: CalEvent) -> Bool {
        CalendarRules.invitesOutsiders(event, family: family)
    }

    /// Whether it's one of the family's own events: people can be taken off.
    func familyOrganized(_ event: CalEvent) -> Bool {
        CalendarRules.familyOrganized(event, family: family)
    }

    func item(_ id: UUID) -> EventItem? { items.first { $0.id == id } }

    /// The items by day, as the views draw them: a kid's school day (School)
    /// is never drawn, though it counts for conflicts and its drive blocks
    /// show.
    static func days(_ items: [EventItem]) -> [Day: [EventItem]] {
        Dictionary(grouping: items.filter { !$0.event.isSchool }, by: \.day)
    }

    /// The event a tap opens: a drive block opens the kid's event it's for,
    /// except a school day's, which opens as itself (the Mac shows the day's
    /// School popover for it).
    func opened(_ item: EventItem) -> EventItem {
        guard let source = item.event.driveSourceEventID, let kid = self.item(source), !kid.event.isSchool else { return item }
        return kid
    }

    /// A day's events, hidden ones left out unless asked for.
    func events(on day: Day, showHidden: Bool) -> [EventItem] {
        (byDay[day] ?? []).filter { showHidden || !$0.hidden }
    }

    /// The bars across `days` (stays, cars, long all-day events), each with
    /// the run of `days` it covers, earliest and longest first.
    func bars(across days: [Day], showHidden: Bool) -> [(item: EventItem, run: ClosedRange<Int>)] {
        guard let first = days.first, let last = days.last else { return [] }
        return items
            .filter { $0.isBar && !$0.tripStay && $0.foldedInto == nil && !$0.event.isDrive && (showHidden || !$0.hidden) && $0.day <= last && ($0.through ?? $0.day) >= first }
            .compactMap { item in
                let inside = days.indices.filter { item.covers(days[$0]) }
                guard let a = inside.first, let b = inside.last else { return nil }
                return (item, a...b)
            }
            .sorted { ($0.item.day, $1.item.through ?? $1.item.day, $0.item.event.title) < ($1.item.day, $0.item.through ?? $0.item.day, $1.item.event.title) }
    }

    /// Whether the kid's own going / not going applies: a kid's event that
    /// isn't TeamSnap's (which has its own RSVP) or a drive.
    func hasOwnerGoing(_ event: CalEvent) -> Bool {
        !event.isDrive && event.sourceType != .teamsnap && member(event.memberEmail)?.role == .kid
    }

    /// Whether drop-off and pick-up apply: a kid's timed event away from
    /// home, in person (not one on a call).
    func hasDrives(_ event: CalEvent) -> Bool {
        !event.allDay && !event.isDrive && member(event.memberEmail)?.role == .kid
            && !CalendarRules.isHome(event.location, homeAddress: logistics.homeAddress)
            && !CalendarRules.isRemote(location: event.location, joinURL: event.joinURL)
            && !parents.isEmpty
    }

    /// Whether the event can be edited here: Google and app-only events.
    func isEditable(_ event: CalEvent) -> Bool {
        !event.isDrive && (event.sourceType == .manual || event.sourceType == .google)
    }

    /// Whether the event can move to `member`'s calendar: an event that can
    /// be edited, and for a Google one a member with a Google calendar set up.
    /// Never someone else's invite.
    func canHold(_ member: Member, _ event: CalEvent) -> Bool {
        guard isEditable(event), member.email != event.memberEmail,
              !CalendarRules.isOutsideInvite(event, family: family) else { return false }
        return event.sourceType == .manual || member.primaryCalendarID != nil
    }

    /// Whether going or not, for whoever's calendar it's on, is their answer
    /// to an invite from outside the family: a parent on its guest list. (A
    /// kid sits out any event of theirs: `hasOwnerGoing`.)
    func answersInvite(_ event: CalEvent) -> Bool {
        CalendarRules.isOutsideInvite(event, family: family)
            && CalendarRules.guestAnswer(event.memberEmail, in: event) != nil
            && member(event.memberEmail).map { $0.role != .kid } == true
    }

    /// What deleting it does when it's someone else's invite ("It's Vera's
    /// invite, so deleting it declines it for Andrew."); nil when it isn't.
    func deletingDeclines(_ event: CalEvent) -> String? {
        guard CalendarRules.isOutsideInvite(event, family: family),
              CalendarRules.guestAnswer(event.memberEmail, in: event) != nil,
              let organizer = CalendarRules.outsideOrganizer(event, family: family) else { return nil }
        let holder = member(event.memberEmail)?.firstName ?? event.memberEmail
        let declines = "It's \(organizer.firstName)'s invite, so deleting it declines it for \(holder)."
        return CalendarRules.repeats(event) ? "\(declines) Deleting them all declines every one." : declines
    }

    /// Whether TeamSnap takes an RSVP for it: a TeamSnap event.
    func hasRsvp(_ event: CalEvent) -> Bool {
        event.sourceType == .teamsnap && !event.isDrive
    }

    /// Whether a long-press can hide it: not a drive (those go with their
    /// event), and not something already out of sight for another reason.
    func canHide(_ item: EventItem) -> Bool {
        !item.event.isDrive && !item.hidden
    }

    /// Whether hiding can offer every occurrence as well as this one: a real
    /// repeating series, and not one the member is part of, where a hidden
    /// series would show anyway.
    func canHideSeries(_ item: EventItem) -> Bool {
        canHide(item) && CalendarRules.repeats(item.event) && !item.involved
    }

    /// `me` is whose phone it is: their own hides apply, and give way where
    /// they're involved.
    static func build(_ snapshot: CalendarSnapshot, me: String? = nil, in calendar: Calendar = .current) -> Board {
        var board = Board()
        board.members = snapshot.members
        board.logistics = snapshot.logistics
        board.hides = snapshot.hides
        board.sources = Dictionary(snapshot.sources.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        board.rows = Dictionary(snapshot.events.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        let order = snapshot.members.map(\.email)
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let colors = Dictionary(snapshot.members.map { ($0.email, $0.color) }, uniquingKeysWith: { a, _ in a })
        let roles = Dictionary(snapshot.members.map { ($0.email, $0.role) }, uniquingKeysWith: { a, _ in a })
        var activeSources: [String: Int] = [:]
        for s in snapshot.sources where s.isActive {
            if let m = s.memberEmail { activeSources[m, default: 0] += 1 }
        }

        let logical = CalendarRules.logical(snapshot.events, going: snapshot.going, memberOrder: order)
        func hidden(_ e: CalEvent) -> Bool {
            CalendarRules.isHidden(e, source: e.sourceID.flatMap { board.sources[$0] })
        }
        // An event the member has only hidden from themselves is still on,
        // so it still counts as a conflict for whoever's it is.
        // Stays and cars that run overnight are bars across their days: what
        // each is, from the trip it's attached to, else from its own words.
        var attachedKind: [UUID: PieceKind] = [:]
        var attachedGoogle: [String: PieceKind] = [:]
        for trip in snapshot.trips {
            for piece in trip.pieces {
                if let id = piece.eventID { attachedKind[id] = piece.kind }
                if let g = piece.eventGoogleID { attachedGoogle[g] = piece.kind }
            }
        }
        func barKind(_ e: CalEvent) -> PieceKind? {
            attachedKind[e.id] ?? e.googleEventID.flatMap { attachedGoogle[$0] } ?? TripPrefill.kind(of: e)
        }
        let long = Set(logical.events.filter { CalendarRules.isLong($0, kind: barKind($0)) }.map(\.id))
        // A four-night hotel isn't a clash with everything in those four days.
        board.conflictPairs = CalendarRules.conflictPairs(
            logical.events.filter { !hidden($0) && !long.contains($0.id) }, keeps: snapshot.keeps
        )
        let conflicts = Set(board.conflictPairs.flatMap { [$0.a, $0.b] })
        let shownDuties = snapshot.shownDuties
        let mine = CalendarRules.hiddenByMember(
            logical, hides: snapshot.hides, me: me, duties: shownDuties, rows: board.rows
        )

        // Where the phone's owner will be: their own events say. With nobody
        // signed in (a preview), everyone's do.
        let placing = logical.events.filter { e in
            !hidden(e) && !mine.contains(e.id) && (me == nil || CalendarRules.isInvolved(
                me, in: e, attendees: logical.attendees[e.id] ?? [], duties: shownDuties[e.id]
            ))
        }
        board.away = CalendarRules.awayZones(placing, home: calendar.timeZone)
        // A trip knows better than the guess: its days are in the time of
        // where its travelers sleep, home's included.
        let byGoogleID = Dictionary(
            snapshot.events.compactMap { e in e.googleEventID.map { ($0, e) } }, uniquingKeysWith: { a, _ in a }
        )
        board.trips = snapshot.trips
            .map { Trips.view(Trips.resolved($0, rows: board.rows, byGoogleID: byGoogleID), home: CalendarRules.familyZone) }
            .sorted { ($0.trip.start, $0.trip.name) < ($1.trip.start, $1.trip.name) }
        let inferred = board.away
        board.away = Trips.away(board.trips, me: me, inferred: inferred, home: calendar.timeZone)
        board.crossings = ClockCrossing.all(events: placing, trips: board.trips.map(\.trip), me: me)

        func chip(_ state: DutyState?) -> DutyChip {
            guard let state else { return .unset }
            if state.isNa { return .notNeeded }
            if let caregiver = state.caregiver {
                return .person(initial: String(caregiver.prefix(1)).uppercased(), color: CalendarRules.caregiverColor)
            }
            if let email = state.assignee, let member = board.member(email) {
                return .person(initial: member.initial, color: member.color)
            }
            return .unset
        }

        let flagNames = Flags.names(of: snapshot.flags)
        board.items = logical.events.map { e in
            let source = e.sourceID.flatMap { board.sources[$0] }
            let isHidden = hidden(e)
            let kid = e.driveSourceEventID.flatMap { board.rows[$0]?.memberEmail }
            // A school run is all the kids': School's colour, not one kid's.
            let school = e.driveSourceEventID.flatMap { board.rows[$0] }?.isSchool == true
            let color = school ? CalendarRules.schoolColor
                : kid.flatMap { colors[$0] } ?? colors[e.memberEmail] ?? CalendarRules.hashColor(e.memberEmail)
            var duties: [DutyKind: DutyChip]?
            if !e.allDay, !isHidden, !e.isDrive, roles[e.memberEmail] == .kid,
               !CalendarRules.isHome(e.location, homeAddress: snapshot.logistics.homeAddress),
               !CalendarRules.isRemote(location: e.location, joinURL: e.joinURL) {
                let saved = shownDuties[e.id] ?? [:]
                duties = [.dropoff: chip(saved[.dropoff]), .pickup: chip(saved[.pickup])]
            }
            // On a day away, a timed event is on the day it's on there.
            let zone = e.allDay ? nil : board.zone(at: e.start)
            var local = calendar
            if let zone { local.timeZone = zone }
            let through = CalendarRules.lastDay(of: e, in: local, long: long.contains(e.id))
            let first = CalendarRules.day(of: e, in: local)
            // A stay the trip has, or a hotel booking inside the dates of a
            // trip its people are on: the trip's band and panel say it. A
            // booking says so in its title and covers a night; an activity
            // at a resort (its place says "resort") is neither.
            let people = Set([e.memberEmail] + (logical.attendees[e.id] ?? []))
            let attached = (attachedKind[e.id] ?? e.googleEventID.flatMap { attachedGoogle[$0] }) == .stay
            let booking = TripPrefill.isStayTitle(e.title) && (e.allDay || long.contains(e.id))
            let tripStay = attached || (booking && snapshot.trips.contains { trip in
                trip.start <= (through ?? first) && first <= trip.end && !people.isDisjoint(with: trip.travelers)
            })
            return EventItem(
                event: e,
                day: CalendarRules.day(of: e, in: local),
                zone: zone,
                endZone: board.endZone(of: e),
                attendees: (logical.attendees[e.id] ?? [])
                    .filter { rank[$0] != nil }
                    .sorted { (rank[$0] ?? 0) < (rank[$1] ?? 0) },
                color: color,
                label: CalendarRules.calendarLabel(e, source: source, activeSourcesOfOwner: activeSources[e.memberEmail] ?? 0),
                sourceName: source?.name,
                conflict: conflicts.contains(e.id),
                flagged: Flags.isFlagged(e, flagged: flagNames),
                hidden: isHidden || mine.contains(e.id),
                hiddenByMe: mine.contains(e.id),
                involved: CalendarRules.isInvolved(
                    me, in: e, attendees: logical.attendees[e.id] ?? [], duties: shownDuties[e.id]
                ),
                duties: duties,
                isTeamsnap: e.sourceType == .teamsnap,
                through: through,
                barKind: through == nil ? nil : barKind(e).flatMap { [.stay, .car].contains($0) ? $0 : nil },
                tripStay: tripStay
            )
        }
        .sorted { a, b in
            let (sa, sb) = (CalendarRules.blockStart(a.event), CalendarRules.blockStart(b.event))
            if sa != sb { return sa < sb }
            return a.event.title < b.event.title
        }
        board.byDay = Board.days(board.items)
        // A trip is days away from home, not from wherever the device's
        // clock is: in Costa Rica, a week back in LA isn't a trip.
        let home = CalendarRules.familyZone
        let awayFromHome = calendar.timeZone.identifier == home.identifier
            ? inferred : CalendarRules.awayZones(placing, home: home)
        board.suggestions = Trips.suggestions(
            events: board.items, away: awayFromHome, trips: snapshot.trips, dismissed: Set(snapshot.tripDismissals),
            me: me, today: Day.today(in: calendar), home: CalendarRules.familyZone
        )
        Trips.fold(&board.items, trips: board.trips.map(\.trip), suggestions: board.suggestions)
        board.byDay = Board.days(board.items)
        if snapshot.showTravel {
            board.travelPlan = Travel.plan(
                items: board.items, rows: board.rows, overrides: snapshot.travel, legs: snapshot.legs,
                homeAddress: snapshot.logistics.homeAddress, keeps: snapshot.keeps, notGoing: hidden
            )
        }
        return board
    }
}

/// A column of the Day view: one member's events, and the ones they're going
/// along to.
struct DayColumn: Identifiable, Sendable {
    var member: Member
    var isMe: Bool
    var allDay: [EventItem] = []
    var blocks: [DayBlock] = []

    var id: String { member.email }
}

/// A block in a column, placed in its lane.
struct DayBlock: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        /// The member's own event.
        case own
        /// Their drive to or from a kid's event.
        case drive
        /// Someone else's event they're going to, with their drives to and
        /// from it fused on: the event itself runs `eventStart` to `eventEnd`.
        case attending(eventStart: Int, eventEnd: Int)
    }

    var item: EventItem
    var kind: Kind
    var start: Int
    var end: Int
    var lane: Int
    var lanes: Int

    var id: UUID { item.id }
}

struct DayLayout: Sendable {
    var day: Day
    var columns: [DayColumn]

    var isEmpty: Bool { columns.allSatisfy { $0.allDay.isEmpty && $0.blocks.isEmpty } }

    /// The events the first, wide column shows as cards. Someone else going
    /// along to one of these has their face on its card there, so their own
    /// column doesn't draw it again.
    var inWideColumn: Set<UUID> {
        Set((columns.first?.blocks ?? []).filter { $0.kind != .drive }.map(\.id))
    }

    /// The columns' order: the signed-in member first, then the rest as shown.
    static func order(_ shown: [Member], me: String?) -> [Member] {
        var members = shown
        if let me, let at = members.firstIndex(where: { $0.email == me }) {
            members.insert(members.remove(at: at), at: 0)
        }
        return members
    }

    /// The website's Day view (day-view.tsx): a column per shown member with
    /// the signed-in one first, each member's own events packed into lanes,
    /// and the events they attend drawn in their column too, taking in their
    /// own drive legs.
    /// `bars`: whether bars are drawn across the days by the caller (the
    /// Mac), so they're left out of the columns here, and a trip's stays
    /// with them (its band says where it sleeps).
    static func build(
        day: Day, board: Board, shown: [Member], me: String?, showHidden: Bool, bars: Bool = false,
        in calendar: Calendar = .current
    ) -> DayLayout {
        let items = board.events(on: day, showHidden: showHidden).filter { !$0.inBand && (!bars || !$0.isBar) }
        let timed = items.filter { !$0.event.allDay }
        let members = order(shown, me: me)

        let columns = members.map { member -> DayColumn in
            var column = DayColumn(member: member, isMe: member.email == me)
            column.allDay = items.filter { $0.event.allDay && $0.event.memberEmail == member.email }
            let own = timed.filter { $0.event.memberEmail == member.email }
            let attended = timed.filter { $0.event.memberEmail != member.email && $0.attendees.contains(member.email) }

            var claimed: Set<UUID> = []
            var blocks: [UUID: (EventItem, DayBlock.Kind, Span)] = [:]
            for item in attended {
                let legs = own.filter { $0.event.driveSourceEventID == item.id }
                let top = legs.first { $0.event.driveDuty == .dropoff }
                let bottom = legs.first { $0.event.driveDuty == .pickup }
                let event = item.span(in: calendar)
                let start = top.map { CalendarRules.startMinutes($0.event, in: $0.calendar(in: calendar)) } ?? event.start
                let end = bottom.map { CalendarRules.endMinutes($0.event, in: $0.calendar(in: calendar)) } ?? event.end
                for leg in [top, bottom].compactMap({ $0 }) { claimed.insert(leg.id) }
                blocks[item.id] = (
                    item, .attending(eventStart: event.start, eventEnd: event.end),
                    Span(id: item.id, start: min(start, event.start), end: max(end, event.end))
                )
            }
            for item in own where !claimed.contains(item.id) {
                blocks[item.id] = (item, item.event.isDrive ? .drive : .own, item.span(in: calendar))
            }
            let placed = CalendarRules.pack(blocks.values.map(\.2))
            column.blocks = placed.compactMap { p in
                guard let (item, kind, _) = blocks[p.span.id] else { return nil }
                return DayBlock(item: item, kind: kind, start: p.span.start, end: p.span.end, lane: p.lane, lanes: p.lanes)
            }
            .sorted { ($0.start, $0.lane) < ($1.start, $1.lane) }
            return column
        }
        return DayLayout(day: day, columns: columns)
    }

    /// Week on the Mac: the rest of the family's events as thin lines, one
    /// per event. Several of them at the same event (one's own and another
    /// going along, or two going along) share a single line, in the lane of
    /// the first of them, striped in all their colours. Drives aren't lines,
    /// and nor is anything already a card in the wide column.
    var weekLines: [WeekLine] {
        let wide = inWideColumn
        var lines: [WeekLine] = []
        var at: [UUID: Int] = [:]
        for (lane, column) in columns.dropFirst().enumerated() {
            for block in column.blocks where block.kind != .drive && !wide.contains(block.id) {
                let owns = block.kind == .own
                if let index = at[block.id] {
                    lines[index].members.append(column.member)
                    lines[index].owned = lines[index].owned || owns
                    continue
                }
                // The event itself, not the drives either side of it.
                let (from, to): (Int, Int) = {
                    if case .attending(let start, let end) = block.kind { return (start, end) }
                    return (block.start, block.end)
                }()
                at[block.id] = lines.count
                lines.append(WeekLine(item: block.item, from: from, to: to, lane: lane, members: [column.member], owned: owns))
            }
        }
        return lines
    }
}

/// One of the family's thin lines down a Week day (DayLayout.weekLines).
struct WeekLine: Identifiable, Sendable {
    var item: EventItem
    /// When the event runs, in minutes into the day.
    var from: Int
    var to: Int
    /// The lane it's drawn in: the first of `members`', counted from the
    /// first member after the signed-in one.
    var lane: Int
    /// Who's at it, in lane order: one colour each.
    var members: [Member]
    /// Whether it's one of theirs (solid), not only theirs to go along to
    /// (hollow).
    var owned: Bool

    var id: UUID { item.id }
}
