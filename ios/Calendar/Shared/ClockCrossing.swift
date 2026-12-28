import Foundation

/// A flight from one clock to another. A day away is in one zone, the one of
/// where you sleep that night (`Trips.zones`, `CalendarRules.awayZones`), but
/// on the day you fly that's wrong for half of it: until the flight leaves
/// you're still on the clock you woke up in. A noon flight out of SFO is at
/// noon, though tonight's bed is in Montana.
struct ClockCrossing: Hashable, Sendable {
    /// Departure and arrival.
    var start: Date
    var end: Date
    var from: TimeZone
    var to: TimeZone

    /// The day it leaves, where it leaves from.
    var firstDay: Day { Self.day(start, from) }
    /// The day it lands, where it lands.
    var lastDay: Day { Self.day(end, to) }
    /// The day it's on, when it leaves and lands on the same one.
    var day: Day? { firstDay == lastDay ? firstDay : nil }

    private static func day(_ date: Date, _ zone: TimeZone) -> Day {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return Day(date, in: calendar)
    }

    /// The zone `date` is in on the day of a flight: until the day's next
    /// one leaves, where it leaves from; once one has left, where it lands
    /// (a car waiting at the airport is on that clock). Nil on a day with no
    /// flight. `crossings` are by departure.
    static func zone(at date: Date, crossings: [ClockCrossing]) -> TimeZone? {
        if let next = crossings.first(where: { $0.start >= date }), day(date, next.from) == next.firstDay { return next.from }
        if let last = crossings.last(where: { $0.start < date }), day(date, last.to) == last.lastDay { return last.to }
        return nil
    }

    /// `me`'s flights between two clocks, by departure: the ones on their
    /// calendar (`events`, theirs already) and the ones on their trips.
    static func all(events: [CalEvent], trips: [Trip], me: String?) -> [ClockCrossing] {
        let own = events
            .filter { !$0.allDay && !$0.isDrive && TripPrefill.kind(of: $0) == .flight }
            .map { TripPrefill.piece(from: $0, tripID: $0.id) }
        let booked = trips.flatMap { trip in
            me.map { Trips.pieces(of: trip, for: $0) } ?? trip.pieces
        }
        .filter { $0.kind == .flight && $0.booked && !$0.dayOnly }

        var seen: Set<ClockCrossing> = []
        return (own + booked).compactMap { piece -> ClockCrossing? in
            guard let start = piece.start, let end = piece.end, end > start,
                  let from = piece.fromZone.flatMap(TimeZone.init(identifier:)),
                  let to = piece.toZone.flatMap(TimeZone.init(identifier:)),
                  from.secondsFromGMT(for: start) != to.secondsFromGMT(for: start)
            else { return nil }
            return ClockCrossing(start: start, end: end, from: from, to: to)
        }
        // The same flight twice (Gmail's copy, the trip's) is one.
        .filter { seen.insert($0).inserted }
        .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }
}
