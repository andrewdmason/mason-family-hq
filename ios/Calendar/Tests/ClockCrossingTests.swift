import Foundation
import Testing
@testable import FamilyCalendar

// The day of a flight to another clock (Shared/ClockCrossing.swift): each
// event reads in the time of where you are by then. The trip is a ski week
// out of SFO, as it was on the calendar.

private let pacific = TimeZone(identifier: "America/Los_Angeles")!
private let mountain = TimeZone(identifier: "America/Denver")!
private let andrew = "andrew@x.io"

private func calendar(_ zone: TimeZone) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zone
    return c
}

private let base = calendar(pacific)
private func d(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }
private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, _ zone: TimeZone = pacific) -> Date {
    d(day).at(minutes: hour * 60 + minute, in: calendar(zone))
}

private func event(_ title: String, _ start: Date, _ end: Date, at place: String? = nil, in zone: TimeZone? = nil, drive: Int? = nil) -> CalEvent {
    CalEvent(
        memberEmail: andrew, title: title, location: place, start: start, end: end,
        driveMinutes: drive, locationZone: zone?.identifier
    )
}

private let sfo = "San Francisco International Airport (SFO)"
private let bzn = "Bozeman Yellowstone International Airport (BZN)"
private let leave = event("🚗 Leave for SFO (UA 562 at 12:00)", at(28, 10), at(28, 10, 30), at: sfo, in: pacific, drive: 46)
private let deadline = event("Last day for free changes", at(28, 10, 30), at(28, 11))
private let out = event("✈️ UA 562 SFO → BZN", at(28, 12), at(28, 14, 18), at: sfo, in: pacific, drive: 44)
private let hotel = event("One&Only Moonlight Basin – Big Sky", at(28, 15, 0, mountain), at(31, 11, 0, mountain), at: "77 Roosevelt Road, Big Sky, MT", in: mountain)
private let pickup = event("O&O SUV pickup at BZN", at(28, 15, 15, mountain), at(28, 16, 35, mountain), at: bzn, in: mountain)
private let lesson = event("Ski lesson", at(29, 9, 0, mountain), at(29, 12, 0, mountain), at: "Madison Base", in: mountain)
private let back = event("✈️ UA 1702 BZN → SFO", at(31, 16, 20, mountain), at(31, 17, 59), at: bzn, in: mountain)
private let party = event("New Year's Eve", at(31, 20), at(31, 23))

private func board(trips: [Trip] = []) -> Board {
    var s = CalendarSnapshot()
    s.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
    s.events = [leave, deadline, out, hotel, pickup, lesson, back, party]
    s.trips = trips
    s.logistics = Logistics(homeAddress: "2909 Avalon Ave, Berkeley, CA")
    s.showTravel = true
    return Board.build(s, me: andrew, in: base)
}

/// The trip as it was saved, its flight attached to the reminder.
private func trip(eventGone: Bool = false) -> Trip {
    var t = Trip(name: "Big Sky", start: d(28), end: d(31), travelers: [andrew])
    var flight = TripPiece(
        tripID: t.id, kind: .flight, leg: .out, eventID: eventGone ? UUID() : leave.id, title: leave.title,
        start: leave.start, end: leave.end, fromZone: pacific.identifier, confirmation: "EZ2G3L"
    )
    flight.details["seat"] = "3A"
    let stay = TripPiece(tripID: t.id, kind: .stay, eventID: hotel.id, title: hotel.title, start: hotel.start, end: hotel.end, toZone: mountain.identifier)
    t.pieces = [flight, stay]
    return t
}

@Suite struct ClockCrossings {
    private func starts(_ e: CalEvent, on board: Board) -> String {
        CalendarRules.clock(e.start, in: board.item(e.id)!.calendar(in: base))
    }

    @Test func theDayYouLeaveIsOnHomesClockUntilTheFlight() {
        for b in [board(), board(trips: [trip()])] {
            #expect(starts(leave, on: b) == "10:00 AM")
            #expect(starts(deadline, on: b) == "10:30 AM")
            #expect(starts(out, on: b) == "12:00 PM")
            // From there on it's Montana's, a car booked for just before it lands included.
            #expect(starts(hotel, on: b) == "3:00 PM")
            #expect(starts(pickup, on: b) == "3:15 PM")
            #expect(starts(lesson, on: b) == "9:00 AM")
        }
    }

    @Test func theDayYouComeBackIsOnHomesClockAfterIt() {
        let b = board(trips: [trip()])
        #expect(starts(back, on: b) == "4:20 PM")
        #expect(starts(party, on: b) == "8:00 PM")
    }

    @Test func aFlightReadsEachEndOnItsOwnClock() {
        let b = board()
        #expect(b.item(out.id)!.timeRange(in: base) == "12:00 PM – 3:18 PM")
        #expect(b.item(back.id)!.timeRange(in: base) == "4:20 PM – 5:59 PM")
        let span = b.item(out.id)!.span(in: base)
        #expect(span.start == 12 * 60)
        #expect(span.end == 15 * 60 + 18)
    }

    @Test func theDaySaysBothClocks() {
        let b = board(trips: [trip()])
        #expect(b.zoneNote(on: d(28), in: base) == "Pacific, then Mountain time")
        #expect(b.zonePlace(on: d(28), in: base) == "Pacific → Mountain")
        #expect(b.zoneNote(on: d(29), in: base) == "Mountain time · 1h ahead")
        #expect(b.zoneNote(on: d(31), in: base) == "Mountain, then Pacific time")
        #expect(b.zoneNote(on: d(27), in: base) == nil)
    }

    @Test func aTimeOnTheGridIsOnThatHoursClock() {
        let b = board()
        #expect(b.calendar(on: d(28), atMinutes: 9 * 60, in: base).timeZone == pacific)
        #expect(b.calendar(on: d(28), atMinutes: 17 * 60, in: base).timeZone == mountain)
        #expect(b.calendar(on: d(28), at: at(28, 8, 6), in: base).timeZone == pacific)
        #expect(b.calendar(on: d(28), at: at(28, 13), in: base).timeZone == mountain)
        #expect(b.calendar(on: d(29), atMinutes: 9 * 60, in: base).timeZone == mountain)
    }

    @Test func aDayTripThereAndBackEndsAtHome() {
        let there = ClockCrossing(start: at(28, 7), end: at(28, 9), from: pacific, to: mountain)
        let home = ClockCrossing(start: at(28, 18), end: at(28, 20), from: mountain, to: pacific)
        func zone(_ hour: Int) -> TimeZone? { ClockCrossing.zone(at: at(28, hour), crossings: [there, home]) }
        #expect(zone(6) == pacific)
        #expect(zone(12) == mountain)
        #expect(zone(21) == pacific)
        #expect(ClockCrossing.zone(at: at(30, 12), crossings: [there, home]) == nil)
    }

    @Test func aReminderToLeaveHasNoDriveOfItsOwn() {
        let b = board()
        #expect(b.travel(andrew, leave.id) == nil)
        // Nor is there a second time to leave, for the flight.
        #expect(b.travel(andrew, out.id)?.before == nil)
    }

    @Test func aReminderToLeaveIsntAFlight() {
        #expect(TripPrefill.kind(of: leave) == .other)
        #expect(TripPrefill.kind(of: out) == .flight)
        let piece = TripPrefill.piece(from: out, tripID: UUID())
        #expect(piece.fromZone == pacific.identifier)
        #expect(piece.toZone == mountain.identifier)
    }

    @Test func aTripsFlightAttachedToTheReminderIsTheFlight() {
        for gone in [false, true] {
            let saved = trip(eventGone: gone)
            let view = board(trips: [saved]).trips[0]
            let flight = view.trip.pieces.first { $0.kind == .flight }!
            #expect(flight.id == saved.pieces[0].id)
            #expect(flight.eventID == out.id)
            #expect(flight.start == out.start)
            #expect(flight.end == out.end)
            #expect(flight.leg == .out)
            #expect(flight.confirmation == "EZ2G3L")
            #expect(flight.details["seat"] == "3A")
        }
    }
}
