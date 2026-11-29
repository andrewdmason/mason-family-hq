import Foundation

// Starred events: the big ones the signed-in member has flagged (a recital,
// the ISEE test date), listed in the Mac sidebar with a countdown, with the
// trips they're going on. Personal: each member's own stars. A trip is
// starred for its travelers unless they've said otherwise. Migration 00234.

/// A row of calendar_stars: one event starred, or what a member said about
/// one trip.
struct EventStar: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    /// The event, as `CalendarRules.hideTarget` names it.
    var target: String?
    var tripID: UUID?
    /// False only for a trip: a traveler who unstarred it.
    var starred: Bool

    static let columns = "id, target, trip_id, starred"

    enum CodingKeys: String, CodingKey {
        case id, target, starred
        case tripID = "trip_id"
    }

    init(id: UUID = UUID(), target: String? = nil, tripID: UUID? = nil, starred: Bool = true) {
        self.id = id
        self.target = target
        self.tripID = tripID
        self.starred = starred
    }
}

/// A row of the sidebar's Starred list: an event or a trip.
enum StarredEntry: Identifiable, Hashable, Sendable {
    case event(EventItem)
    case trip(TripView)

    var id: String {
        switch self {
        case .event(let item): "event.\(item.id.uuidString)"
        case .trip(let view): "trip.\(view.id.uuidString)"
        }
    }

    /// The day it starts, which the list is in order of.
    var day: Day {
        switch self {
        case .event(let item): item.day
        case .trip(let view): view.trip.start
        }
    }
}

enum Stars {
    /// The names a star on `event` can be under: its own name (its Google
    /// id, else its row's id) and its row's id, which is what a star made
    /// with a new event is under until the event's Google id is known.
    static func names(_ event: CalEvent) -> [String] {
        let own = CalendarRules.hideTarget(event)
        let row = event.id.uuidString.lowercased()
        return own == row ? [own] : [own, row]
    }

    static func isStarred(_ event: CalEvent, starred names: Set<String>) -> Bool {
        !event.isDrive && self.names(event).contains(where: names.contains)
    }

    /// The events starred, by name.
    static func names(of stars: [EventStar]) -> Set<String> {
        Set(stars.filter(\.starred).compactMap(\.target))
    }

    /// Whether `me` has the trip starred: what they said about it, else
    /// whether they're going.
    static func isStarred(_ trip: Trip, me: String?, stars: [EventStar]) -> Bool {
        if let said = stars.first(where: { $0.tripID == trip.id }) { return said.starred }
        guard let me else { return false }
        return trip.travelers.contains(me)
    }

    /// "today", "tomorrow", "in 5 days", "in 3 weeks", "in 4 months"; "now"
    /// for something that started before today and is still on.
    static func countdown(from today: Day, to day: Day) -> String {
        let days = today.days(to: day, in: CalendarRules.utc)
        switch days {
        case ..<0: return "now"
        case 0: return "today"
        case 1: return "tomorrow"
        case 2..<14: return "in \(days) days"
        case 14..<60: return "in \(days / 7) weeks"
        default:
            let months = max(2, Int((Double(days) / 30.44).rounded()))
            return "in \(months) months"
        }
    }

    /// Stars on a row's id whose event now has a Google id, which is the name
    /// that lasts: each with the name it should have.
    static func settled(_ stars: [EventStar], events: [CalEvent]) -> [(star: EventStar, name: String)] {
        let rows = Dictionary(events.map { ($0.id.uuidString.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        return stars.compactMap { star in
            guard let target = star.target, let event = rows[target] else { return nil }
            let name = CalendarRules.hideTarget(event)
            return name == target ? nil : (star, name)
        }
    }
}

extension Board {
    /// The sidebar's Starred list: the events starred that haven't ended
    /// (nothing hidden, no drives) and the trips starred that haven't, in
    /// order of when they start, a trip before an event on its first day.
    /// However far ahead.
    func starred(names: Set<String>, isStarred trip: (Trip) -> Bool, now: Date = Date(), today: Day = .today()) -> [StarredEntry] {
        let events = items.filter { item in
            let e = item.event
            guard !item.hidden, !e.isDrive, Stars.isStarred(e, starred: names) else { return false }
            if e.allDay { return (item.through ?? CalendarRules.lastAllDay(of: e)) >= today }
            return (e.end ?? e.start) > now
        }
        let starts = Dictionary(events.map { ($0.id, $0.event.allDay ? Date.distantPast : $0.event.start) }, uniquingKeysWith: { a, _ in a })
        let trips = trips.filter { $0.trip.end >= today && trip($0.trip) }
        return (trips.map(StarredEntry.trip) + events.map(StarredEntry.event)).sorted { a, b in
            if a.day != b.day { return a.day < b.day }
            switch (a, b) {
            case (.trip(let x), .trip(let y)): return x.trip.name < y.trip.name
            case (.trip, .event): return true
            case (.event, .trip): return false
            case (.event(let x), .event(let y)):
                let (sx, sy) = (starts[x.id] ?? .distantPast, starts[y.id] ?? .distantPast)
                return sx != sy ? sx < sy : x.event.title < y.event.title
            }
        }
    }
}
