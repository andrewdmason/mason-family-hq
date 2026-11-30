import Foundation

/// School (`calendar_schools`, migration 00237): set up once in Settings,
/// changed a day at a time from the icon in the day's header. The website
/// makes one hidden event per kid per school day from it, which carries the
/// day's drivers and times; no view draws those, only their drive blocks.
/// The website's rules are in src/lib/calendar/school-days.ts.
struct School: Hashable, Sendable, Identifiable {
    /// Nil until it's first saved.
    var id: UUID?
    var name = "School"
    var location: String?
    /// The kids who go there, in family order.
    var kids: [String] = []
    /// The school year; either may be open.
    var firstDay: Day?
    var lastDay: Day?
    /// By weekday, 1 = Monday … 7 = Sunday. A weekday that isn't here has no school.
    var hours: [Int: SchoolHours] = [:]
    /// Who drives, by weekday and duty. Not there is nobody yet.
    var plan: [Int: [DutyKind: DutyState]] = [:]
    var daysOff: [SchoolDayOff] = []

    static let columns = "id, name, location, member_emails, first_day, last_day, hours, plan, days_off"
}

/// A school day's hours, as clock times at home.
struct SchoolHours: Hashable, Codable, Sendable {
    /// Minutes after midnight.
    var start: Int
    var end: Int

    static let usual = SchoolHours(start: 8 * 60, end: 15 * 60)

    init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    enum CodingKeys: String, CodingKey { case start, end }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = Self.minutes(try c.decode(String.self, forKey: .start)) ?? 8 * 60
        end = Self.minutes(try c.decode(String.self, forKey: .end)) ?? 15 * 60
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.clock(start), forKey: .start)
        try c.encode(Self.clock(end), forKey: .end)
    }

    /// "08:00" → 480.
    static func minutes(_ clock: String) -> Int? {
        let parts = clock.split(separator: ":").prefix(2).compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// 480 → "08:00".
    static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

/// A day off, or a run of them ("Winter break").
struct SchoolDayOff: Hashable, Sendable, Identifiable, Codable {
    var first: Day
    var last: Day
    var label: String?

    init(first: Day, last: Day, label: String? = nil) {
        self.first = first
        self.last = last
        self.label = label
    }

    var id: String { "\(first)…\(last)" }

    func covers(_ day: Day) -> Bool { first <= day && day <= last }

    enum CodingKeys: String, CodingKey { case first, last, label }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let first = Day(iso: try c.decode(String.self, forKey: .first)),
              let last = Day(iso: try c.decode(String.self, forKey: .last)) else {
            throw DecodingError.dataCorruptedError(forKey: .first, in: c, debugDescription: "Not a date")
        }
        self.first = first
        self.last = last
        label = try c.decodeIfPresent(String.self, forKey: .label)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(first.description, forKey: .first)
        try c.encode(last.description, forKey: .last)
        try c.encodeIfPresent(label, forKey: .label)
    }
}

extension Day {
    /// 1 = Monday … 7 = Sunday.
    var weekday: Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let sundayFirst = utc.component(.weekday, from: at(minutes: 12 * 60, in: utc))
        return sundayFirst == 1 ? 7 : sundayFirst - 1
    }
}

extension School: Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, location, hours, plan
        case kids = "member_emails"
        case firstDay = "first_day"
        case lastDay = "last_day"
        case daysOff = "days_off"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "School"
        location = try c.decodeIfPresent(String.self, forKey: .location)
        kids = (try c.decodeIfPresent([String].self, forKey: .kids) ?? []).map { $0.lowercased() }
        firstDay = try c.decodeIfPresent(String.self, forKey: .firstDay).flatMap(Day.init(iso:))
        lastDay = try c.decodeIfPresent(String.self, forKey: .lastDay).flatMap(Day.init(iso:))
        let rawHours = (try? c.decodeIfPresent([String: SchoolHours].self, forKey: .hours)) ?? [:]
        hours = Dictionary(rawHours.compactMap { k, v in Int(k).map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
        let rawPlan = (try? c.decodeIfPresent([String: [String: DutyState]].self, forKey: .plan)) ?? [:]
        var plan: [Int: [DutyKind: DutyState]] = [:]
        for (k, duties) in rawPlan {
            guard let weekday = Int(k) else { continue }
            for (d, state) in duties {
                guard let duty = DutyKind(rawValue: d) else { continue }
                plan[weekday, default: [:]][duty] = state
            }
        }
        self.plan = plan
        daysOff = (try? c.decodeIfPresent([SchoolDayOff].self, forKey: .daysOff)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(location, forKey: .location)
        try c.encode(kids, forKey: .kids)
        try c.encodeIfPresent(firstDay?.description, forKey: .firstDay)
        try c.encodeIfPresent(lastDay?.description, forKey: .lastDay)
        try c.encode(Dictionary(uniqueKeysWithValues: hours.map { (String($0), $1) }), forKey: .hours)
        try c.encode(
            Dictionary(uniqueKeysWithValues: plan.map { k, v in
                (String(k), Dictionary(uniqueKeysWithValues: v.map { ($0.rawValue, $1) }))
            }),
            forKey: .plan
        )
        try c.encode(daysOff, forKey: .daysOff)
    }

    /// What `school-save` takes.
    var body: [String: Any] {
        var plan: [String: Any] = [:]
        for (weekday, duties) in self.plan {
            var day: [String: Any] = [:]
            for (duty, state) in duties { day[duty.rawValue] = CalendarAPI.body(state) }
            plan[String(weekday)] = day
        }
        return [
            "id": id.map { $0.uuidString.lowercased() as Any } ?? NSNull(),
            "name": name,
            "location": location.map { $0 as Any } ?? NSNull(),
            "memberEmails": kids,
            "firstDay": firstDay.map { $0.description as Any } ?? NSNull(),
            "lastDay": lastDay.map { $0.description as Any } ?? NSNull(),
            "hours": Dictionary(uniqueKeysWithValues: hours.map {
                (String($0), ["start": SchoolHours.clock($1.start), "end": SchoolHours.clock($1.end)])
            }),
            "plan": plan,
            "daysOff": daysOff.map { d -> [String: Any] in
                ["first": d.first.description, "last": d.last.description, "label": d.label.map { $0 as Any } ?? NSNull()]
            },
        ]
    }
}

// MARK: Which days

extension School {
    func inYear(_ day: Day) -> Bool {
        if let firstDay, day < firstDay { return false }
        if let lastDay, day > lastDay { return false }
        return true
    }

    func isOff(_ day: Day) -> Bool { daysOff.contains { $0.covers(day) } }

    /// The hours on a school day: in the year, a weekday with hours, not a day off.
    func hours(on day: Day) -> SchoolHours? {
        guard inYear(day), !isOff(day) else { return nil }
        return hours[day.weekday]
    }

    /// A day that would be a school day but is off: the header says "No school".
    func isDayOff(_ day: Day) -> Bool {
        inYear(day) && isOff(day) && hours[day.weekday] != nil
    }

    func planned(_ duty: DutyKind, on day: Day) -> DutyState? { plan[day.weekday]?[duty] }

    /// The days off with `day` added, unless one has it already.
    func addingDayOff(_ day: Day) -> [SchoolDayOff] {
        guard !isOff(day) else { return daysOff }
        return (daysOff + [SchoolDayOff(first: day, last: day)]).sorted { $0.first < $1.first }
    }

    /// The days off with `day` taken out: a run that has it splits around it.
    func removingDayOff(_ day: Day, in calendar: Calendar = CalendarRules.familyCalendar) -> [SchoolDayOff] {
        var out: [SchoolDayOff] = []
        for d in daysOff {
            guard d.covers(day) else {
                out.append(d)
                continue
            }
            if d.first < day { out.append(SchoolDayOff(first: d.first, last: day.adding(days: -1, in: calendar), label: d.label)) }
            if day < d.last { out.append(SchoolDayOff(first: day.adding(days: 1, in: calendar), last: d.last, label: d.label)) }
        }
        return out
    }
}

// MARK: A day, as its popover shows it

/// One school day: each kid's times and drivers, as they show.
struct SchoolDay: Equatable, Sendable {
    struct Kid: Equatable, Sendable, Identifiable {
        var email: String
        /// The kid's hidden school-day event, once the website has made it.
        var eventID: UUID?
        /// Minutes after midnight at home.
        var dropoffTime: Int
        var pickupTime: Int
        var dropoff: DutyState?
        var pickup: DutyState?

        var id: String { email }

        func time(_ duty: DutyKind) -> Int { duty == .dropoff ? dropoffTime : pickupTime }
        func state(_ duty: DutyKind) -> DutyState? { duty == .dropoff ? dropoff : pickup }
    }

    var school: School
    var day: Day
    /// No school: a day off.
    var off: Bool
    var kids: [Kid]

    var hours: SchoolHours { school.hours[day.weekday] ?? .usual }

    /// Every kid has the same time and driver for this duty.
    func joined(_ duty: DutyKind) -> Bool {
        guard let first = kids.first else { return true }
        return kids.allSatisfy { $0.time(duty) == first.time(duty) && $0.state(duty) == first.state(duty) }
    }

    /// The plan's time for a duty.
    func plannedTime(_ duty: DutyKind) -> Int { duty == .dropoff ? hours.start : hours.end }

    /// Something differs from the plan: a kid's time or driver.
    var differs: Bool {
        guard !off else { return false }
        return kids.contains { kid in
            DutyKind.allCases.contains { duty in
                kid.time(duty) != plannedTime(duty) || kid.state(duty) != school.planned(duty, on: day)
            }
        }
    }
}

enum Schools {
    /// The school a day belongs to, and how it stands: nil when no school
    /// has school (or a day off) that day.
    static func day(
        _ day: Day, schools: [School], events: [CalEvent], duties: [UUID: [DutyKind: DutyState]],
        calendar: Calendar = CalendarRules.familyCalendar
    ) -> SchoolDay? {
        guard let school = schools.first(where: { $0.hours(on: day) != nil || $0.isDayOff(day) }) else { return nil }
        if school.hours(on: day) == nil {
            return SchoolDay(school: school, day: day, off: true, kids: [])
        }
        let hours = school.hours[day.weekday] ?? .usual
        let iso = day.description
        let rows = events.filter { $0.schoolID == school.id && $0.schoolDay == iso }
        let kids = school.kids.map { email -> SchoolDay.Kid in
            let row = rows.first { $0.memberEmail == email }
            let own = row.flatMap { duties[$0.id] } ?? [:]
            func minutes(_ date: Date?) -> Int? {
                guard let date else { return nil }
                let c = calendar.dateComponents([.hour, .minute], from: date)
                return (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
            return SchoolDay.Kid(
                email: email, eventID: row?.id,
                dropoffTime: minutes(row?.start) ?? hours.start,
                pickupTime: minutes(row?.end) ?? hours.end,
                dropoff: own[.dropoff] ?? school.planned(.dropoff, on: day),
                pickup: own[.pickup] ?? school.planned(.pickup, on: day)
            )
        }
        return SchoolDay(school: school, day: day, off: false, kids: kids)
    }

    /// Drivers as they show, school days included: a school day with no row
    /// of its own (further out than the plan is filled in) shows the plan.
    static func shown(
        _ duties: [UUID: [DutyKind: DutyState]], events: [CalEvent], schools: [School]
    ) -> [UUID: [DutyKind: DutyState]] {
        guard !schools.isEmpty else { return duties }
        let byID = Dictionary(schools.compactMap { s in s.id.map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        var out = duties
        for e in events {
            guard let sid = e.schoolID, let school = byID[sid], let iso = e.schoolDay, let day = Day(iso: iso) else { continue }
            for duty in DutyKind.allCases where out[e.id]?[duty] == nil {
                if let state = school.planned(duty, on: day) { out[e.id, default: [:]][duty] = state }
            }
        }
        return out
    }

    /// A first School from what's there: kids' repeating events called
    /// "School", their hours by weekday and their weekly drives (PR 687).
    /// `retire` is those series, deleted when it's first saved. With none,
    /// every kid, Monday to Friday, 8 to 3.
    static func seed(
        events: [CalEvent], weekly: [WeeklyDuty], members: [Member], now: Date = Date(),
        calendar: Calendar = CalendarRules.familyCalendar
    ) -> (school: School, retire: [String]) {
        let kids = members.filter { $0.role == .kid }.map(\.email)
        let found = events.filter { e in
            e.recurringEventID != nil && !e.allDay && !e.isDrive && e.schoolID == nil
                && kids.contains(e.memberEmail) && e.end ?? e.start > now
                && e.title.range(of: "school", options: .caseInsensitive) != nil
        }
        .sorted { $0.start < $1.start }
        let series = found.compactMap(\.recurringEventID).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard !series.isEmpty else {
            var school = School()
            school.kids = kids
            for weekday in 1...5 { school.hours[weekday] = .usual }
            return (school, [])
        }
        var school = School()
        school.kids = kids.filter { kid in found.contains { $0.memberEmail == kid } }
        school.location = found.lazy.compactMap(\.location).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        for e in found {
            let weekday = Day(e.start, in: calendar).weekday
            guard school.hours[weekday] == nil, let end = e.end else { continue }
            let s = calendar.dateComponents([.hour, .minute], from: e.start)
            let f = calendar.dateComponents([.hour, .minute], from: end)
            school.hours[weekday] = SchoolHours(
                start: (s.hour ?? 8) * 60 + (s.minute ?? 0), end: (f.hour ?? 15) * 60 + (f.minute ?? 0)
            )
        }
        // The first kid's weekly drives win where the kids' differ.
        for kid in school.kids {
            for w in weekly where series.contains(w.seriesID) && w.memberEmail == kid {
                if school.plan[w.weekday]?[w.duty] == nil { school.plan[w.weekday, default: [:]][w.duty] = w.state }
            }
        }
        return (school, series)
    }
}

/// What `school-day` takes: one day's change, for some kids or all of them.
struct SchoolDayChange: Sendable {
    enum Driver: Sendable, Equatable {
        case state(DutyState)
        /// Back to the plan.
        case plan
    }

    enum Time: Sendable, Equatable {
        case at(Int)
        case plan
    }

    /// Nil: every kid.
    var kids: [String]?
    var drivers: [DutyKind: Driver] = [:]
    var times: [DutyKind: Time] = [:]
    var off: Bool?

    var body: [String: Any] {
        var out: [String: Any] = [:]
        if let kids { out["kids"] = kids }
        for (duty, driver) in drivers {
            switch driver {
            case .plan: out[duty.rawValue] = "plan"
            case .state(let s): out[duty.rawValue] = CalendarAPI.body(s)
            }
        }
        for (duty, time) in times {
            let key = duty == .dropoff ? "dropoffTime" : "pickupTime"
            switch time {
            case .plan: out[key] = "plan"
            case .at(let m): out[key] = SchoolHours.clock(m)
            }
        }
        if let off { out["off"] = off }
        return out
    }
}
