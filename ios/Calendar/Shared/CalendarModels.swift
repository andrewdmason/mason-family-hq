import Foundation

// The calendar's rows as the phone keeps them: the website's types
// (src/lib/calendar/types.ts), read straight from Supabase and saved in the
// local copy. Emails are lowercased on the way in, so they compare plainly.

enum SourceType: String, Codable, Sendable {
    case teamsnap, ics, manual, google
}

enum TeamsnapRsvp: String, Codable, Sendable {
    case going, maybe, notGoing = "not_going", noReply = "no_reply"
}

/// An answer to a Google invite, as Google has it.
enum InviteAnswer: String, Sendable {
    case accepted, tentative, declined
}

enum DutyKind: String, Codable, Sendable, CaseIterable {
    case dropoff, pickup

    var label: String { self == .dropoff ? "Drop-off" : "Pick-up" }
}

/// One guest on a Google event, as of the last sync.
struct GoogleGuest: Codable, Hashable, Sendable {
    var email: String
    var responseStatus: String
    var displayName: String?

    /// Their answer: "accepted", "tentative", "declined", or "needsAction"
    /// for one who hasn't said.
    var declined: Bool { responseStatus == "declined" }

    /// The name to show: Google's, else the email's name ("grandma.mason"
    /// as "Grandma Mason"), else the email.
    var name: String {
        if let displayName, !displayName.trimmingCharacters(in: .whitespaces).isEmpty { return displayName }
        let local = email.split(separator: "@").first.map(String.init) ?? email
        let words = local.split(whereSeparator: { ".-_+".contains($0) }).map { $0.capitalized }
        return words.isEmpty ? email : words.joined(separator: " ")
    }

    /// "Grandma" from "Grandma Mason".
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }

    /// One or two letters for a face without a photo.
    var initials: String {
        let words = name.split(separator: " ").filter { $0.first?.isLetter == true }
        let letters = words.prefix(2).compactMap(\.first).map(String.init).joined()
        return (letters.isEmpty ? String(email.prefix(1)) : letters).uppercased()
    }
}

struct CalEvent: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberEmail: String
    var sourceID: UUID?
    var title: String
    var notes: String?
    var location: String?
    var start: Date
    var end: Date?
    var allDay: Bool
    var sourceType: SourceType
    var externalID: String?
    var googleEventID: String?
    var organizerEmail: String?
    var teamsnapOpponent: String?
    var teamsnapArrival: Date?
    var teamsnapIsGame: Bool?
    var teamsnapRsvp: TeamsnapRsvp?
    /// RFC 5545 rule body when the event repeats.
    var rrule: String?
    var recurringEventID: String?
    var guests: [GoogleGuest]?
    /// Whether Google lets the event's guests invite more people (its
    /// guestsCanInviteOthers): on unless the organizer turned it off.
    var guestsCanInvite = true
    var dismissed: Bool
    var ownerNotGoing: Bool
    /// Set on a drive block: the kid's event it drives to or from.
    var driveSourceEventID: UUID?
    var driveDuty: DutyKind?
    /// One-way minutes from home, once worked out.
    var driveMinutes: Int?
    /// The timezone its place is in ("America/Costa_Rica"), once the website
    /// has geocoded the location.
    var locationZone: String?
    /// The link to join by when the event is on a call (Zoom, Meet, Teams…),
    /// found by the database wherever it was written: Google's conference
    /// field, the location or the notes. Only ever read.
    var joinURL: String?
    /// Set on a kid's school day (School, 00237): which school, and which
    /// day ("2026-12-02"). No view draws these; see `School`.
    var schoolID: UUID?
    var schoolDay: String?
    /// The day's times were changed by hand, not the school's hours.
    var schoolTimesOwn = false

    var isDrive: Bool { driveSourceEventID != nil }
    var isSchool: Bool { schoolID != nil }

    init(
        id: UUID = UUID(), memberEmail: String, sourceID: UUID? = nil, title: String, notes: String? = nil,
        location: String? = nil, start: Date, end: Date? = nil, allDay: Bool = false, sourceType: SourceType = .manual,
        externalID: String? = nil, googleEventID: String? = nil, organizerEmail: String? = nil,
        teamsnapOpponent: String? = nil, teamsnapArrival: Date? = nil, teamsnapIsGame: Bool? = nil,
        teamsnapRsvp: TeamsnapRsvp? = nil, rrule: String? = nil, recurringEventID: String? = nil,
        guests: [GoogleGuest]? = nil, dismissed: Bool = false, ownerNotGoing: Bool = false,
        driveSourceEventID: UUID? = nil, driveDuty: DutyKind? = nil, driveMinutes: Int? = nil,
        locationZone: String? = nil, joinURL: String? = nil,
        schoolID: UUID? = nil, schoolDay: String? = nil, schoolTimesOwn: Bool = false
    ) {
        self.id = id
        self.memberEmail = memberEmail
        self.sourceID = sourceID
        self.title = title
        self.notes = notes
        self.location = location
        self.start = start
        self.end = end
        self.allDay = allDay
        self.sourceType = sourceType
        self.externalID = externalID
        self.googleEventID = googleEventID
        self.organizerEmail = organizerEmail
        self.teamsnapOpponent = teamsnapOpponent
        self.teamsnapArrival = teamsnapArrival
        self.teamsnapIsGame = teamsnapIsGame
        self.teamsnapRsvp = teamsnapRsvp
        self.rrule = rrule
        self.recurringEventID = recurringEventID
        self.guests = guests
        self.dismissed = dismissed
        self.ownerNotGoing = ownerNotGoing
        self.driveSourceEventID = driveSourceEventID
        self.driveDuty = driveDuty
        self.driveMinutes = driveMinutes
        self.locationZone = locationZone
        self.joinURL = joinURL
        self.schoolID = schoolID
        self.schoolDay = schoolDay
        self.schoolTimesOwn = schoolTimesOwn
    }

    static let columns =
        "id, member_email, calendar_source_id, title, description, location, start_time, end_time, all_day, source_type, external_id, google_event_id, organizer_email, teamsnap_opponent, teamsnap_arrival_time, teamsnap_is_game, teamsnap_rsvp, rrule, google_recurring_event_id, google_attendees, guests_can_invite, dismissed, owner_not_going, drive_source_event_id, drive_duty, drive_minutes, location_time_zone, join_url, school_id, school_day, school_times_own"

    enum CodingKeys: String, CodingKey {
        case id, title, location, rrule, dismissed
        case memberEmail = "member_email"
        case sourceID = "calendar_source_id"
        case notes = "description"
        case start = "start_time"
        case end = "end_time"
        case allDay = "all_day"
        case sourceType = "source_type"
        case externalID = "external_id"
        case googleEventID = "google_event_id"
        case organizerEmail = "organizer_email"
        case teamsnapOpponent = "teamsnap_opponent"
        case teamsnapArrival = "teamsnap_arrival_time"
        case teamsnapIsGame = "teamsnap_is_game"
        case teamsnapRsvp = "teamsnap_rsvp"
        case recurringEventID = "google_recurring_event_id"
        case guests = "google_attendees"
        case guestsCanInvite = "guests_can_invite"
        case ownerNotGoing = "owner_not_going"
        case driveSourceEventID = "drive_source_event_id"
        case driveDuty = "drive_duty"
        case driveMinutes = "drive_minutes"
        case locationZone = "location_time_zone"
        case joinURL = "join_url"
        case schoolID = "school_id"
        case schoolDay = "school_day"
        case schoolTimesOwn = "school_times_own"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        memberEmail = try c.decode(String.self, forKey: .memberEmail).lowercased()
        sourceID = try c.decodeIfPresent(UUID.self, forKey: .sourceID)
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        location = try c.decodeIfPresent(String.self, forKey: .location)
        start = try Instant.decode(c, .start)
        end = try Instant.decodeIfPresent(c, .end)
        allDay = try c.decodeIfPresent(Bool.self, forKey: .allDay) ?? false
        sourceType = try c.decode(SourceType.self, forKey: .sourceType)
        externalID = try c.decodeIfPresent(String.self, forKey: .externalID)
        googleEventID = try c.decodeIfPresent(String.self, forKey: .googleEventID)
        organizerEmail = try c.decodeIfPresent(String.self, forKey: .organizerEmail)?.lowercased()
        teamsnapOpponent = try c.decodeIfPresent(String.self, forKey: .teamsnapOpponent)
        teamsnapArrival = try Instant.decodeIfPresent(c, .teamsnapArrival)
        teamsnapIsGame = try c.decodeIfPresent(Bool.self, forKey: .teamsnapIsGame)
        teamsnapRsvp = try c.decodeIfPresent(TeamsnapRsvp.self, forKey: .teamsnapRsvp)
        rrule = try c.decodeIfPresent(String.self, forKey: .rrule)
        recurringEventID = try c.decodeIfPresent(String.self, forKey: .recurringEventID)
        guests = try? c.decodeIfPresent([GoogleGuest].self, forKey: .guests)
        guestsCanInvite = try c.decodeIfPresent(Bool.self, forKey: .guestsCanInvite) ?? true
        dismissed = try c.decodeIfPresent(Bool.self, forKey: .dismissed) ?? false
        ownerNotGoing = try c.decodeIfPresent(Bool.self, forKey: .ownerNotGoing) ?? false
        driveSourceEventID = try c.decodeIfPresent(UUID.self, forKey: .driveSourceEventID)
        driveDuty = try c.decodeIfPresent(DutyKind.self, forKey: .driveDuty)
        driveMinutes = try c.decodeIfPresent(Int.self, forKey: .driveMinutes)
        locationZone = try c.decodeIfPresent(String.self, forKey: .locationZone)
        joinURL = try c.decodeIfPresent(String.self, forKey: .joinURL)
        schoolID = try c.decodeIfPresent(UUID.self, forKey: .schoolID)
        schoolDay = try c.decodeIfPresent(String.self, forKey: .schoolDay)
        schoolTimesOwn = try c.decodeIfPresent(Bool.self, forKey: .schoolTimesOwn) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(memberEmail, forKey: .memberEmail)
        try c.encodeIfPresent(sourceID, forKey: .sourceID)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(location, forKey: .location)
        try c.encode(Instant.string(start), forKey: .start)
        try c.encodeIfPresent(end.map(Instant.string), forKey: .end)
        try c.encode(allDay, forKey: .allDay)
        try c.encode(sourceType, forKey: .sourceType)
        try c.encodeIfPresent(externalID, forKey: .externalID)
        try c.encodeIfPresent(googleEventID, forKey: .googleEventID)
        try c.encodeIfPresent(organizerEmail, forKey: .organizerEmail)
        try c.encodeIfPresent(teamsnapOpponent, forKey: .teamsnapOpponent)
        try c.encodeIfPresent(teamsnapArrival.map(Instant.string), forKey: .teamsnapArrival)
        try c.encodeIfPresent(teamsnapIsGame, forKey: .teamsnapIsGame)
        try c.encodeIfPresent(teamsnapRsvp, forKey: .teamsnapRsvp)
        try c.encodeIfPresent(rrule, forKey: .rrule)
        try c.encodeIfPresent(recurringEventID, forKey: .recurringEventID)
        try c.encodeIfPresent(guests, forKey: .guests)
        try c.encode(guestsCanInvite, forKey: .guestsCanInvite)
        try c.encode(dismissed, forKey: .dismissed)
        try c.encode(ownerNotGoing, forKey: .ownerNotGoing)
        try c.encodeIfPresent(driveSourceEventID, forKey: .driveSourceEventID)
        try c.encodeIfPresent(driveDuty, forKey: .driveDuty)
        try c.encodeIfPresent(driveMinutes, forKey: .driveMinutes)
        try c.encodeIfPresent(locationZone, forKey: .locationZone)
        try c.encodeIfPresent(joinURL, forKey: .joinURL)
        try c.encodeIfPresent(schoolID, forKey: .schoolID)
        try c.encodeIfPresent(schoolDay, forKey: .schoolDay)
        try c.encode(schoolTimesOwn, forKey: .schoolTimesOwn)
    }
}

/// Postgres timestamps as they come over the wire ("2026-11-18T17:00:00+00:00",
/// with or without fractional seconds).
enum Instant {
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parse(_ text: String) -> Date? {
        plain.date(from: text) ?? fractional.date(from: text)
    }

    static func string(_ date: Date) -> String { fractional.string(from: date) }

    static func decode<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) throws -> Date {
        let text = try c.decode(String.self, forKey: key)
        guard let date = parse(text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "not a timestamp: \(text)")
        }
        return date
    }

    static func decodeIfPresent<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) throws -> Date? {
        guard let text = try c.decodeIfPresent(String.self, forKey: key) else { return nil }
        return parse(text)
    }
}

enum MemberRole: String, Codable, Sendable {
    case owner, parent, kid

    var isParent: Bool { self != .kid }
}

struct Member: Identifiable, Hashable, Codable, Sendable {
    var email: String
    var name: String?
    var role: MemberRole
    /// "#rrggbb"; the website's hash colour when none is set.
    var color: String
    /// The Google calendar new events for this member go into, once set up.
    var primaryCalendarID: String?
    /// Where their photo sits in the member-photos bucket, when they have one.
    var photoPath: String?

    var id: String { email }

    /// "Sebastian" from "Sebastian Mason"; the email's name when there's none.
    var firstName: String {
        let full = name?.trimmingCharacters(in: .whitespaces) ?? ""
        if let first = full.split(separator: " ").first { return String(first) }
        return email.split(separator: "@").first.map(String.init)?.capitalized ?? email
    }

    var initial: String { String(firstName.prefix(1)).uppercased() }
}

struct CalSource: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberEmail: String?
    var sourceType: SourceType
    var teamName: String?
    /// The TeamSnap player this source answers for, once linked.
    var teamsnapPlayerID: Int?
    var googleCalendarID: String?
    var nickname: String?
    var isActive: Bool

    /// What the website calls it: the nickname, else the TeamSnap team.
    var name: String? { nickname ?? teamName }
}

/// Who's doing a drop-off or pick-up. Exactly one of the three carries it.
struct DutyState: Hashable, Codable, Sendable {
    var assignee: String?
    var isNa: Bool
    var caregiver: String?

    static let notNeeded = DutyState(assignee: nil, isNa: true, caregiver: nil)
    static func parent(_ email: String) -> DutyState { DutyState(assignee: email, isNa: false, caregiver: nil) }
    static func caregiver(_ name: String) -> DutyState { DutyState(assignee: nil, isNa: false, caregiver: name) }
}

struct Logistics: Hashable, Codable, Sendable {
    var homeAddress: String?
    var bufferMinutes: Int = 5
}

/// Two of one member's events that overlap on purpose ("Keep both"): a row
/// of calendar_conflict_keeps, the family's, so the pair stops warning on
/// every device. Events are named by `CalendarRules.conflictName`, `a` before
/// `b`; if either has moved since, the pair warns again.
struct ConflictKeep: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var memberEmail: String
    var a: String
    var b: String
    var aStart: Date
    var bStart: Date
    var createdBy: String?

    static let columns = "id, member_email, event_a, event_b, a_start, b_start, created_by_email"

    enum CodingKeys: String, CodingKey {
        case id
        case memberEmail = "member_email"
        case a = "event_a", b = "event_b"
        case aStart = "a_start", bStart = "b_start"
        case createdBy = "created_by_email"
    }

    init(id: UUID = UUID(), memberEmail: String, a: String, b: String, aStart: Date, bStart: Date, createdBy: String? = nil) {
        self.id = id
        self.memberEmail = memberEmail
        self.a = a
        self.b = b
        self.aStart = aStart
        self.bStart = bStart
        self.createdBy = createdBy
    }
}

/// Something the signed-in member has hidden from their own view: one event,
/// or every occurrence of a repeating one. A row of calendar_event_hides.
struct EventHide: Identifiable, Hashable, Codable, Sendable {
    enum Scope: String, Codable, Sendable {
        case event, series
    }

    var id: UUID
    var scope: Scope
    /// What's hidden: `CalendarRules.hideTarget` of the event, or the Google
    /// series' id.
    var target: String
    // The event as it was when hidden, for the list in Settings.
    var title: String
    var ownerEmail: String?
    var start: Date?
    var rrule: String?

    static let columns = "id, scope, target, title, owner_email, start_time, rrule"

    enum CodingKeys: String, CodingKey {
        case id, scope, target, title, rrule
        case ownerEmail = "owner_email"
        case start = "start_time"
    }

    init(
        id: UUID = UUID(), scope: Scope, target: String, title: String, ownerEmail: String? = nil,
        start: Date? = nil, rrule: String? = nil
    ) {
        self.id = id
        self.scope = scope
        self.target = target
        self.title = title
        self.ownerEmail = ownerEmail
        self.start = start
        self.rrule = rrule
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        scope = try c.decode(Scope.self, forKey: .scope)
        target = try c.decode(String.self, forKey: .target)
        title = try c.decode(String.self, forKey: .title)
        ownerEmail = try c.decodeIfPresent(String.self, forKey: .ownerEmail)?.lowercased()
        start = try Instant.decodeIfPresent(c, .start)
        rrule = try c.decodeIfPresent(String.self, forKey: .rrule)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(scope, forKey: .scope)
        try c.encode(target, forKey: .target)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(ownerEmail, forKey: .ownerEmail)
        try c.encodeIfPresent(start.map(Instant.string), forKey: .start)
        try c.encodeIfPresent(rrule, forKey: .rrule)
    }
}

/// Everything the calendar shows, as last read: the local copy the app opens on.
struct CalendarSnapshot: Codable, Sendable {
    var members: [Member] = []
    var sources: [CalSource] = []
    var events: [CalEvent] = []
    /// Event id → the members marked going.
    var going: [UUID: [String]] = [:]
    /// Event id → its drop-off and pick-up, where the day has a row of its
    /// own. A day of a repeating event without one follows `weekly`; see
    /// `shownDuties`.
    var duties: [UUID: [DutyKind: DutyState]] = [:]
    /// The weekly drop-offs and pick-ups on repeating events.
    var weekly: [WeeklyDuty] = []
    /// School's settings (Settings → School).
    var schools: [School] = []
    var logistics = Logistics()
    /// What the signed-in member has hidden from their own view.
    var hides: [EventHide] = []
    /// Trips ending no more than 60 days ago, with their pieces and items.
    var trips: [Trip] = []
    /// Suggested trips the signed-in member said no to, by key.
    var tripDismissals: [String] = []
    /// Conflicts the family kept on purpose.
    var keeps: [ConflictKeep] = []
    /// What the signed-in member has starred, and said about trips.
    var stars: [EventStar] = []
    /// What the signed-in member has flagged.
    var flags: [EventFlag] = []
    /// The icons picked for events, the family's: the event's name (as a
    /// star names it) → the icon's id.
    var eventIcons: [String: String] = [:]
    /// Whether the signed-in member sees travel time (their own setting,
    /// synced), the times set by hand on events, and the drives straight
    /// from one event's place to the next (`Travel`).
    var showTravel = true
    var travel: [TravelOverride] = []
    var legs: [DriveLeg] = []
    var fetchedAt: Date?
}

extension CalendarSnapshot {
    /// Every event's drop-off and pick-up as they show: its own, else the
    /// weekly choice for its weekday.
    var shownDuties: [UUID: [DutyKind: DutyState]] {
        Schools.shown(WeeklyDuties.shown(duties, events: events, weekly: weekly), events: events, schools: schools)
    }

    /// A copy saved before a field existed still opens, with that field empty.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        members = try c.decodeIfPresent([Member].self, forKey: .members) ?? []
        sources = try c.decodeIfPresent([CalSource].self, forKey: .sources) ?? []
        events = try c.decodeIfPresent([CalEvent].self, forKey: .events) ?? []
        going = try c.decodeIfPresent([UUID: [String]].self, forKey: .going) ?? [:]
        duties = try c.decodeIfPresent([UUID: [DutyKind: DutyState]].self, forKey: .duties) ?? [:]
        weekly = (try? c.decodeIfPresent([WeeklyDuty].self, forKey: .weekly)) ?? []
        schools = (try? c.decodeIfPresent([School].self, forKey: .schools)) ?? []
        logistics = try c.decodeIfPresent(Logistics.self, forKey: .logistics) ?? Logistics()
        hides = try c.decodeIfPresent([EventHide].self, forKey: .hides) ?? []
        trips = (try? c.decodeIfPresent([Trip].self, forKey: .trips)) ?? []
        tripDismissals = (try? c.decodeIfPresent([String].self, forKey: .tripDismissals)) ?? []
        keeps = (try? c.decodeIfPresent([ConflictKeep].self, forKey: .keeps)) ?? []
        stars = (try? c.decodeIfPresent([EventStar].self, forKey: .stars)) ?? []
        flags = (try? c.decodeIfPresent([EventFlag].self, forKey: .flags)) ?? []
        eventIcons = (try? c.decodeIfPresent([String: String].self, forKey: .eventIcons)) ?? [:]
        showTravel = (try? c.decodeIfPresent(Bool.self, forKey: .showTravel)) ?? true
        travel = (try? c.decodeIfPresent([TravelOverride].self, forKey: .travel)) ?? []
        legs = (try? c.decodeIfPresent([DriveLeg].self, forKey: .legs)) ?? []
        fetchedAt = try c.decodeIfPresent(Date.self, forKey: .fetchedAt)
    }
}

/// An event's own fields as the card edits them: the website's ManualEventInput.
/// All day, `start` is on its first day and `end` on its last (both at a
/// time that doesn't show): Spring Break is Mon 5 to Fri 9.
struct EventDraft: Hashable, Sendable {
    var title = ""
    var memberEmail: String
    var start: Date
    var end: Date
    var allDay = false
    var location = ""
    var notes = ""
}

/// How an event repeats: one of the card's choices, or a rule made elsewhere
/// that they can't say, which is kept as it is.
struct Repeat: Hashable, Sendable {
    enum Every: Hashable, Sendable {
        case day, weekday, week, twoWeeks, month, year
        /// An RRULE body without its end ("FREQ=WEEKLY;BYDAY=MO,WE"); empty
        /// when the event repeats but its rule hasn't been read.
        case other(String)

        static let choices: [Every] = [.day, .weekday, .week, .twoWeeks, .month, .year]
    }

    var every: Every
    /// The last day it happens on; nil when it goes on for good.
    var until: Day?
}

/// Everything the event card holds while it's open: the event's own fields,
/// how it repeats, and the family's side of it. Nothing is sent until the
/// card's ✓.
struct CardDraft: Hashable, Sendable {
    var event: EventDraft
    var repeats: Repeat?
    /// The other family members going along, not counting whose it is.
    var going: [String] = []
    /// Whether the one whose calendar it's on is going (only a kid can not be).
    var holderGoing = true
    /// On an invite someone outside the family sent to a parent: whether
    /// they're going, which is their own answer to it (a no declines that
    /// one occurrence). Nil on every other event.
    var inviteGoing: Bool?
    /// The TeamSnap answer, on a TeamSnap event.
    var rsvp: TeamsnapRsvp?
    var duties: [DutyKind: DutyState] = [:]
    /// A new event to star once it's made (the card's star, or `*` in the
    /// applet's line). An event already made is starred straight away instead.
    var starred = false
    /// The people from outside the family invited to it, by email: Google
    /// sends them the invite (or the cancellation) when the card saves.
    var guests: [GoogleGuest] = []

    /// Who's invited here and wasn't, and who's been taken off.
    func guestChanges(from base: CardDraft) -> (added: [GoogleGuest], removed: [String]) {
        let was = Set(base.guests.map { $0.email.lowercased() })
        let now = Set(guests.map { $0.email.lowercased() })
        return (
            guests.filter { !was.contains($0.email.lowercased()) },
            base.guests.map(\.email).filter { !now.contains($0.lowercased()) }
        )
    }

    /// This draft carried onto a fresh read of the event: whatever was
    /// changed here stays as changed, and the rest follows the read.
    func rebased(from base: CardDraft, onto fresh: CardDraft) -> CardDraft {
        var out = fresh
        if event.title != base.event.title { out.event.title = event.title }
        if event.memberEmail != base.event.memberEmail { out.event.memberEmail = event.memberEmail }
        if event.location != base.event.location { out.event.location = event.location }
        if event.notes != base.event.notes { out.event.notes = event.notes }
        if event.start != base.event.start || event.end != base.event.end || event.allDay != base.event.allDay {
            out.event.start = event.start
            out.event.end = event.end
            out.event.allDay = event.allDay
        }
        if repeats != base.repeats { out.repeats = repeats }
        if holderGoing != base.holderGoing { out.holderGoing = holderGoing }
        if inviteGoing != base.inviteGoing { out.inviteGoing = inviteGoing }
        if rsvp != base.rsvp { out.rsvp = rsvp }
        for member in Set(going).symmetricDifference(base.going) {
            out.going.removeAll { $0 == member }
            if going.contains(member) { out.going.append(member) }
        }
        for duty in DutyKind.allCases where duties[duty] != base.duties[duty] {
            out.duties[duty] = duties[duty]
        }
        // Guests as read, with whoever was invited or taken off here still so.
        let (added, removed) = guestChanges(from: base)
        let gone = Set(removed.map { $0.lowercased() })
        out.guests.removeAll { gone.contains($0.email.lowercased()) }
        for guest in added where !out.guests.contains(where: { $0.email.caseInsensitiveCompare(guest.email) == .orderedSame }) {
            out.guests.append(guest)
        }
        return out
    }
}

/// A card's ✓: the event as it was when the card opened (nil for a new one),
/// the draft then and now, and whether the edit is to every occurrence of a
/// repeating event.
struct CardSave: Sendable {
    var event: CalEvent?
    var before: CardDraft
    var after: CardDraft
    var series = false
}

/// An event Google made itself (from a Gmail confirmation) that just refused a
/// change: the offer to swap it for an ordinary copy, and the save to make
/// once it has been, if it was the card's.
struct Conversion: Identifiable, Sendable {
    let id = UUID()
    var event: CalEvent
    var save: CardSave?
}
