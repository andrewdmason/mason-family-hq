import Foundation
import Testing
@testable import FamilyCalendar

// Trips (Shared/Trips.swift): what's still to book, which time each day is
// in, what the calendar suggests, and what an event says about itself.

private func zone(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
private let home = zone("America/Los_Angeles")
private let costaRica = zone("America/Costa_Rica")

private func calendar(_ tz: TimeZone) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = tz
    return c
}

private func d(_ day: Int) -> Day { Day(year: 2026, month: 11, day: day) }
private func at(_ day: Int, _ hour: Int, _ tz: TimeZone = home) -> Date { d(day).at(minutes: hour * 60, in: calendar(tz)) }

private let andrew = "andrew@x.io", jenny = "jenny@x.io"

/// Costa Rica, Nov 22–29: two of us, seven nights.
private func trip(_ pieces: [TripPiece] = []) -> Trip {
    var t = Trip(name: "Costa Rica", start: d(22), end: d(29), travelers: [andrew, jenny])
    t.pieces = pieces.map { var p = $0; p.tripID = t.id; return p }
    return t
}

private func flight(_ day: Int, _ hour: Int, leg: LegRole? = nil, to: TimeZone = costaRica, hours: Double = 6, for who: [String]? = nil) -> TripPiece {
    let start = at(day, hour)
    return TripPiece(
        tripID: UUID(), kind: .flight, leg: leg, start: start, end: start.addingTimeInterval(hours * 3600),
        fromZone: "America/Los_Angeles", toZone: to.identifier, travelers: who
    )
}

private func stay(_ from: Int, _ to: Int, _ name: String = "Arenal Kioro", booked: Bool = true, for who: [String]? = nil) -> TripPiece {
    TripPiece(
        tripID: UUID(), kind: .stay, booked: booked, title: name, start: at(from, 15, costaRica), end: at(to, 11, costaRica),
        toPlace: name, toZone: costaRica.identifier, travelers: who
    )
}

@Suite struct TripSlots {
    @Test func aStubHasEverythingOpen() {
        let view = Trips.view(trip(), home: home)
        // Getting there, seven nights, getting home: for both, as one slot each.
        #expect(view.open.count == 9)
        #expect(view.open.allSatisfy { Set($0.travelers) == [andrew, jenny] })
        #expect(view.open.first?.kind == .there)
        #expect(view.open.last?.kind == .home)
    }

    @Test func bookedPiecesCloseTheirSlots() {
        let view = Trips.view(trip([flight(22, 7), stay(22, 29), flight(29, 14, to: home)]), home: home)
        #expect(view.open.isEmpty)
    }

    @Test func aPlannedStayLeavesItsNightsOpenButSaysSo() {
        let view = Trips.view(trip([flight(22, 7), stay(22, 26), stay(26, 29, "Tabacón", booked: false), flight(29, 14)]), home: home)
        let nights = view.open.filter { if case .night = $0.kind { return true }; return false }
        #expect(nights.count == 3)
        #expect(nights.allSatisfy { if case .planned = $0.state { return true }; return false })
    }

    @Test func movingBetweenStaysNeedsAWay() {
        let pieces = [flight(22, 7), stay(22, 25, "Hotel, 1 Royal Mile, Edinburgh EH1, UK"), stay(25, 29, "Hotel, 2 Strand, London WC2, UK"), flight(29, 14)]
        let open = Trips.view(trip(pieces), home: home).open
        #expect(open.count == 1)
        guard case .move(let day, let from, let to) = open.first?.kind else {
            Issue.record("expected a move")
            return
        }
        #expect(day == d(25))
        #expect(from == "Edinburgh")
        #expect(to == "London")
        var train = TripPiece(tripID: UUID(), kind: .train, start: at(25, 10, costaRica), fromZone: costaRica.identifier)
        train.leg = .between
        #expect(Trips.view(trip(pieces + [train]), home: home).open.isEmpty)
    }

    @Test func someoneFlyingHomeEarlyNeedsNoBedAfter() {
        // Andrew flies back on the 26th; Jenny stays to the end.
        let pieces = [flight(22, 7), stay(22, 29), flight(26, 9, leg: .back, to: home, for: [andrew]), flight(29, 14, leg: .back, to: home, for: [jenny])]
        let view = Trips.view(trip(pieces), home: home)
        #expect(view.open.isEmpty)
        #expect(view.spans[andrew] == d(22)...d(26))
        #expect(view.spans[jenny] == d(22)...d(29))
    }

    @Test func slotsAreSaidPerPerson() {
        let pieces = [flight(22, 7), stay(22, 29), flight(29, 14, leg: .back, to: home, for: [jenny])]
        let open = Trips.view(trip(pieces), home: home).open
        #expect(open.count == 1)
        #expect(open.first?.kind == .home)
        #expect(open.first?.travelers == [andrew])
    }

    @Test func aRedEyeCoversItsNight() {
        // Out on the evening of the 22nd, landing the next morning.
        let pieces = [flight(22, 21, hours: 14), stay(23, 29), flight(29, 14)]
        #expect(Trips.view(trip(pieces), home: home).open.isEmpty)
    }

    @Test func drivingOneDayEachWayNeedsNoTimes() {
        var weekend = Trip(name: "Manteca", start: d(5), end: d(7), travelers: [andrew])
        var drive = TripPiece(tripID: weekend.id, kind: .drive, start: at(5, 12), details: ["day_only": "true"])
        drive.leg = .out
        var back = drive
        back.id = UUID()
        back.leg = .back
        back.start = at(7, 12)
        weekend.pieces = [drive, back, TripPiece(tripID: weekend.id, kind: .stay, title: "Staying with Grandma", start: at(5, 15), end: at(7, 11))]
        #expect(Trips.view(weekend, home: home).open.isEmpty)
    }
}

@Suite struct TripTime {
    @Test func daysAreInTheZoneOfTheNightsStay() {
        let view = Trips.view(trip([flight(22, 7), stay(22, 29)]), home: home)
        #expect(view.zone(for: andrew, on: d(22))?.identifier == costaRica.identifier)
        // The last day is in the zone of the night before.
        #expect(view.zone(for: andrew, on: d(29))?.identifier == costaRica.identifier)
        #expect(view.placeName == "Costa Rica")
    }

    @Test func aTripOverridesTheGuessAndHomeTimeWins() {
        // The guess had the 23rd away; a trip in home's own time says it isn't.
        var weekend = Trip(name: "Manteca", start: d(23), end: d(24), travelers: [andrew])
        weekend.pieces = [TripPiece(tripID: weekend.id, kind: .stay, start: at(23, 15), end: at(24, 11), toZone: home.identifier)]
        let view = Trips.view(weekend, home: home)
        let away = Trips.away([view], me: andrew, inferred: [d(23): costaRica, d(30): costaRica], home: home)
        #expect(away[d(23)] == nil)
        #expect(away[d(30)]?.identifier == costaRica.identifier)
        // Someone else's trip leaves my days alone.
        #expect(Trips.away([view], me: jenny, inferred: [d(23): costaRica], home: home)[d(23)] != nil)
    }
}

@Suite struct TripPrefillReading {
    private func event(_ title: String, location: String? = nil, notes: String? = nil, allDay: Bool = false) -> CalEvent {
        CalEvent(memberEmail: andrew, title: title, notes: notes, location: location, start: at(22, 7), end: at(22, 13), allDay: allDay)
    }

    @Test func aGmailFlight() {
        let e = event("Flight to San José (UA 1590)", location: "San Francisco SFO", notes: "Confirmation: K7QX2P")
        let p = TripPrefill.piece(from: e, tripID: UUID())
        #expect(p.kind == .flight)
        #expect(p.details["airline"] == "United")
        #expect(p.details["flight_number"] == "UA 1590")
        #expect(p.fromPlace == "SFO")
        #expect(p.fromZone == "America/Los_Angeles")
        #expect(p.toPlace == "San José")
        #expect(p.toZone == "America/Costa_Rica")
        #expect(p.confirmation == "K7QX2P")
    }

    @Test func aFlightNamedByCodes() {
        let p = TripPrefill.piece(from: event("BA 1435 EDI to LHR"), tripID: UUID())
        #expect(p.kind == .flight)
        #expect(p.fromPlace == "EDI")
        #expect(p.details["to_airport"] == "LHR")
        #expect(p.toZone == "Europe/London")
    }

    @Test func confirmationCodes() {
        #expect(TripPrefill.confirmation(in: "Record locator: ABC12D") == "ABC12D")
        #expect(TripPrefill.confirmation(in: "Booking reference 4821-9907") == "4821-9907")
        #expect(TripPrefill.confirmation(in: "PNR: QWERTY") == "QWERTY")
        #expect(TripPrefill.confirmation(in: "Your confirmation number is below") == nil)
    }

    @Test func aStayAndACar() {
        var hotel = event("Stay at Hotel Arenal Kioro", location: "La Fortuna, Costa Rica", notes: "Reservation number: 77120\nCall +506 2479 1700", allDay: true)
        hotel.end = CalendarRules.allDayInstant(d(25))
        hotel.start = CalendarRules.allDayInstant(d(22))
        hotel.locationZone = "America/Costa_Rica"
        let p = TripPrefill.piece(from: hotel, tripID: UUID())
        #expect(p.kind == .stay)
        #expect(p.toPlace == "Hotel Arenal Kioro")
        #expect(p.confirmation == "77120")
        #expect(p.details["phone"] == "+506 2479 1700")
        #expect(Trips.nights(p, home: home) == [d(22), d(23), d(24)])
        #expect(TripPrefill.kind(of: event("Hertz pickup", location: "SJO")) == .car)
        #expect(TripPrefill.kind(of: event("Team dinner")) == .other)
    }

    @Test func theLegFollowsTheDay() {
        let t = trip()
        #expect(TripPrefill.role(of: flight(22, 7), in: t, home: home) == .out)
        #expect(TripPrefill.role(of: flight(25, 7), in: t, home: home) == .between)
        #expect(TripPrefill.role(of: flight(29, 7), in: t, home: home) == .back)
    }
}

@Suite struct TripSuggestions {
    private func item(_ e: CalEvent) -> EventItem {
        EventItem(event: e, day: CalendarRules.day(of: e, in: calendar(home)), attendees: [], color: "#000000", involved: true)
    }

    @Test func daysAwaySuggestATripUnlessOneIsThere() {
        let away = [d(22): costaRica, d(23): costaRica, d(24): costaRica]
        let found = Trips.suggestions(events: [], away: away, trips: [], dismissed: [], me: andrew, today: d(1), home: home)
        #expect(found.count == 1)
        #expect(found.first?.name == "Costa Rica")
        #expect(found.first?.start == d(22))
        #expect(found.first?.end == d(24))
        #expect(Trips.suggestions(events: [], away: away, trips: [trip()], dismissed: [], me: andrew, today: d(1), home: home).isEmpty)
        let key = found[0].key
        #expect(Trips.suggestions(events: [], away: away, trips: [], dismissed: [key], me: andrew, today: d(1), home: home).isEmpty)
    }

    @Test func daysInHomeTimeAreNeverATrip() {
        // Measured from a Mac still on Costa Rica time, home looks like away.
        let away = [d(28): home, d(29): home, d(30): home]
        #expect(Trips.suggestions(events: [], away: away, trips: [], dismissed: [], me: andrew, today: d(1), home: home).isEmpty)
    }

    @Test func aLongAllDayEventAndAPairOfFlights() {
        var tahoe = CalEvent(memberEmail: andrew, title: "Tahoe", start: CalendarRules.allDayInstant(d(10)), allDay: true)
        tahoe.end = CalendarRules.allDayInstant(d(13))
        let out = CalEvent(memberEmail: andrew, title: "Flight to Edinburgh (UA 162)", location: "SFO", start: at(20, 18), end: at(21, 8))
        let back = CalEvent(memberEmail: andrew, title: "Flight to San Francisco (UA 925)", location: "LHR", start: at(28, 12), end: at(28, 22))
        let found = Trips.suggestions(events: [tahoe, out, back].map(item), away: [:], trips: [], dismissed: [], me: andrew, today: d(1), home: home)
        #expect(found.map(\.name) == ["Tahoe", "Edinburgh"])
        #expect(found[0].end == d(12))
        #expect(found[1].start == d(20))
        #expect(found[1].end == d(28))
        #expect(found[1].eventIDs == [out.id, back.id])
        #expect(found[0].because == [tahoe.id])
        #expect(found[1].because == [out.id, back.id])
    }

    @Test func daysAwaySayWhichEventsPutThemThere() {
        let away = [d(22): costaRica, d(23): costaRica]
        let zipline = CalEvent(memberEmail: andrew, title: "Zipline", location: "Arenal", start: at(23, 9, costaRica), locationZone: costaRica.identifier)
        let tubing = CalEvent(memberEmail: andrew, title: "Tubing", location: "Arenal", start: at(22, 9, costaRica), locationZone: costaRica.identifier)
        let call = CalEvent(memberEmail: andrew, title: "Call", location: "Zoom", start: at(22, 15), locationZone: home.identifier)
        let found = Trips.suggestions(events: [zipline, tubing, call].map(item), away: away, trips: [], dismissed: [], me: andrew, today: d(1), home: home)
        #expect(found.first?.because == [tubing.id, zipline.id])
    }
}

@Suite struct TripWording {
    @Test func clocksGoByWhatPeopleCallThem() {
        #expect(CalendarRules.clockName(zone("America/Denver")) == "Mountain time")
        #expect(CalendarRules.clockName(costaRica) == "Costa Rica time")
        let noon = d(28).at(minutes: 12 * 60, in: calendar(home))
        #expect(CalendarRules.zoneNote(zone("America/Denver"), home: home, at: noon) == "Mountain time · 1h ahead")
        #expect(TripFormat.zoneName(zone("America/Denver"), at: noon) == "Mountain time")
    }

    @Test func aMomentReadsWithItsDay() {
        // 3 PM in Big Sky is 2 PM at home.
        let checkIn = at(28, 14)
        // The clock puts a narrow space before PM.
        let said = TripFormat.moment(checkIn, in: zone("America/Denver")).replacingOccurrences(of: "\u{202F}", with: " ")
        #expect(said == "Sat, Nov 28, 3:00 PM")
    }

    @Test func oneZonePerClockName() {
        let zones = TripFormat.zones(for: nil)
        let names = zones.compactMap(TimeZone.init(identifier:)).map(CalendarRules.clockName)
        #expect(names.count == Set(names).count)
        #expect(zones.first == home.identifier)
        // A piece's own zone stays, even when another already has its name.
        #expect(TripFormat.zones(for: nil, keeping: ["America/Boise"]).contains("America/Boise"))
    }
}

@Suite struct BarsAcrossDays {
    private func board(_ events: [CalEvent]) -> Board {
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = events
        return Board.build(snapshot, me: andrew, in: calendar(home))
    }

    @Test func aStayRunsAcrossItsNightsAndClashesWithNothing() {
        let stay = CalEvent(memberEmail: andrew, title: "Montage Deer Valley stay", location: "Park City",
                            start: at(13, 14), end: at(17, 10))
        let flight = CalEvent(memberEmail: andrew, title: "Flight to Salt Lake City (DL 4134)", location: "Oakland OAK",
                              start: at(13, 13), end: at(13, 15))
        let lesson = CalEvent(memberEmail: andrew, title: "Ski lesson", start: at(14, 9), end: at(14, 12))
        let built = board([stay, flight, lesson])
        let item = built.item(stay.id)!
        #expect(item.through == d(17))
        #expect(item.barKind == .stay)
        #expect(!item.conflict)
        #expect(built.item(flight.id)?.conflict == false)
        #expect(built.item(lesson.id)?.conflict == false)
        // Out of the day's hours where the caller draws bars, in them where it doesn't.
        let mac = DayLayout.build(day: d(13), board: built, shown: built.members, me: andrew, showHidden: false, bars: true)
        #expect(!mac.columns[0].blocks.contains { $0.item.id == stay.id })
        let phone = DayLayout.build(day: d(13), board: built, shown: built.members, me: andrew, showHidden: false)
        #expect(phone.columns[0].blocks.contains { $0.item.id == stay.id })
        // Across a week from Wednesday the 11th: Saturday to Wednesday is runs 2 to 6.
        let week = (11...17).map { d($0) }
        #expect(built.bars(across: week, showHidden: false).first { $0.item.id == stay.id }?.run == 2...6)
    }

    @Test func aLongAllDayEventIsABarAndAShortTimedOneIsNot() {
        var tickets = CalEvent(memberEmail: andrew, title: "Lift tickets", start: CalendarRules.allDayInstant(d(14)), allDay: true)
        tickets.end = CalendarRules.allDayInstant(d(17))
        let dinner = CalEvent(memberEmail: andrew, title: "Dinner", start: at(14, 18), end: at(14, 20))
        // Long, but not a stay or a car, and under a day: still hours.
        let shift = CalEvent(memberEmail: andrew, title: "Night shift", start: at(14, 20), end: at(15, 8))
        let built = board([tickets, dinner, shift])
        #expect(built.item(tickets.id)?.through == d(16))
        #expect(built.item(dinner.id)?.through == nil)
        #expect(built.item(shift.id)?.through == nil)
    }
}

@Suite struct WhereItSleeps {
    @Test func theBandSplitsWhereTheStayChanges() {
        let t = trip([
            stay(22, 24, "The Springs"), stay(24, 25, "The Springs"),
            stay(25, 29, "Stay at FOUR SEASONS RESORT PENINSULA PAPAGAYO, COSTA RICA"),
        ])
        let runs = Trips.stayRuns(of: t, for: andrew, home: home)
        #expect(runs.map(\.start) == [d(22), d(25)])
        // Two bookings at one place are one stay; a shouted name is calmed.
        #expect(runs.map(\.name) == ["The Springs", "Four Seasons Resort Peninsula Papagayo, Costa Rica"])
    }

    @Test func onlyTheMembersOwnStays() {
        let t = trip([stay(22, 29, "Lodge"), stay(25, 29, "Beach house", for: [jenny])])
        #expect(Trips.stayRuns(of: t, for: andrew, home: home).map(\.name) == ["Lodge"])
    }

    @Test func aStayNameLosesItsWrapping() {
        var p = stay(22, 25, "Montage Deer Valley stay")
        #expect(TripFormat.stayName(p) == "Montage Deer Valley")
        p.title = "Stay at Arenal Kioro"
        #expect(TripFormat.stayName(p) == "Arenal Kioro")
    }

    @Test func aTripsStayIsOffTheWeek() {
        let event = CalEvent(memberEmail: andrew, title: "Montage Deer Valley stay", location: "Park City",
                             start: at(13, 14), end: at(17, 10))
        var t = Trip(name: "Deer Valley", start: d(13), end: d(17), travelers: [andrew])
        var piece = TripPiece(tripID: t.id, kind: .stay, start: event.start, end: event.end)
        piece.eventID = event.id
        t.pieces = [piece]
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = [event]
        snapshot.trips = [t]
        let built = Board.build(snapshot, me: andrew, in: calendar(home))
        #expect(built.item(event.id)?.tripStay == true)
        #expect(built.bars(across: (11...17).map { d($0) }, showHidden: false).isEmpty)
        let mac = DayLayout.build(day: d(13), board: built, shown: built.members, me: andrew, showHidden: false, bars: true)
        #expect(mac.columns[0].blocks.isEmpty && mac.columns[0].allDay.isEmpty)
    }

    @Test func aHotelInsideATripIsOffTheWeekUnattachedToo() {
        // Made by hand on the trip, so not linked; the calendar has it all-day.
        var hotel = CalEvent(memberEmail: andrew, title: "Stay at FOUR SEASONS RESORT PENINSULA PAPAGAYO, COSTA RICA",
                             start: CalendarRules.allDayInstant(d(25)), allDay: true)
        hotel.end = CalendarRules.allDayInstant(d(29))
        var tickets = CalEvent(memberEmail: andrew, title: "Lift tickets", start: CalendarRules.allDayInstant(d(25)), allDay: true)
        tickets.end = CalendarRules.allDayInstant(d(27))
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = [hotel, tickets]
        snapshot.trips = [trip()]
        let built = Board.build(snapshot, me: andrew, in: calendar(home))
        #expect(built.item(hotel.id)?.tripStay == true)
        // Not a stay: still a bar.
        #expect(built.item(tickets.id)?.tripStay == false)
        #expect(built.bars(across: (23...29).map { d($0) }, showHidden: false).map(\.item.id) == [tickets.id])
        // Nor on the phone's day, which draws no bars: the band says it.
        #expect(built.item(hotel.id)?.inBand == true)
        let phone = DayLayout.build(day: d(25), board: built, shown: built.members, me: andrew, showHidden: false)
        #expect(!phone.columns.flatMap(\.allDay).contains { $0.id == hotel.id })
    }

    @Test func anActivityAtAResortStaysOnTheWeek() {
        let golf = CalEvent(memberEmail: andrew, title: "Golf lesson (9-hole private)", location: "Four Seasons Papagayo",
                            start: at(26, 8, costaRica), end: at(26, 10, costaRica))
        let dinner = CalEvent(memberEmail: andrew, title: "Dinner: Las Ventanas", location: "The Springs Resort & Spa",
                              start: at(24, 18, costaRica), end: at(24, 20, costaRica))
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = [golf, dinner]
        snapshot.trips = [trip()]
        let built = Board.build(snapshot, me: andrew, in: calendar(home))
        #expect(built.item(golf.id)?.tripStay == false)
        #expect(built.item(dinner.id)?.tripStay == false)
        let mac = DayLayout.build(day: d(26), board: built, shown: built.members, me: andrew, showHidden: false, bars: true)
        #expect(mac.columns[0].blocks.contains { $0.item.id == golf.id })
    }
}

/// A week in Kona next spring, as it's on the calendar: the school's Spring
/// Break, a flight out, the hotel, the flight back twice (Gmail's copy and
/// one made by hand) and a birthday in the middle.
@Suite struct OneBandAStretch {
    private let hawaii = zone("Pacific/Honolulu")
    private func a(_ day: Int) -> Day { Day(year: 2027, month: 4, day: day) }
    private func at(_ day: Int, _ minutes: Int, _ tz: TimeZone) -> Date { a(day).at(minutes: minutes, in: calendar(tz)) }

    private func allDay(_ title: String, _ from: Int, through: Int, _ who: String = andrew) -> CalEvent {
        var e = CalEvent(memberEmail: who, title: title, start: CalendarRules.allDayInstant(a(from)), allDay: true)
        e.end = CalendarRules.allDayInstant(a(through + 1))
        return e
    }

    private var springBreak: CalEvent { allDay("Bentley Spring Break (No School)", 5, through: 9) }
    private let out = CalEvent(memberEmail: andrew, title: "Flight to Kona (UA 694)", location: "San Francisco International Airport (SFO)",
                               start: Day(year: 2027, month: 4, day: 5).at(minutes: 10 * 60 + 5, in: calendar(home)),
                               end: Day(year: 2027, month: 4, day: 5).at(minutes: 15 * 60 + 39, in: calendar(home)),
                               locationZone: "America/Los_Angeles")

    private func week() -> (events: [CalEvent], stay: CalEvent, back: CalEvent, spring: CalEvent) {
        let stay = CalEvent(memberEmail: andrew, title: "Kona Village, A Rosewood Resort",
                            location: "Kona Village, A Rosewood Resort, 72-300 Maheawalu Drive, Kailua-Kona, HI 96740",
                            start: at(5, 15 * 60, hawaii), end: at(9, 12 * 60, hawaii), locationZone: hawaii.identifier)
        let back = CalEvent(memberEmail: andrew, title: "Flight to San Francisco (UA 1722)", location: "Kona International Airport (KOA)",
                            start: at(9, 12 * 60 + 10, hawaii), end: at(9, 20 * 60 + 17, hawaii), locationZone: hawaii.identifier)
        let copy = CalEvent(memberEmail: andrew, title: "Flight to San Francisco (UA 1722)", location: "Kona KOA",
                            start: back.start, end: back.end, locationZone: hawaii.identifier)
        let birthday = allDay("Evan birthday", 8, through: 8)
        let spring = springBreak
        return ([spring, out, stay, back, copy, birthday], stay, back, spring)
    }

    private func board(_ events: [CalEvent], trips: [Trip] = []) -> Board {
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: andrew, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = events
        snapshot.trips = trips
        return Board.build(snapshot, me: andrew, in: calendar(home))
    }

    @Test func theFlightsTheHotelAndSpringBreakAreOneSuggestionNamedForKona() {
        let (events, stay, _, spring) = week()
        let built = board(events)
        #expect(built.suggestions.count == 1)
        let s = built.suggestions[0]
        #expect(s.name == "Kona")
        #expect(s.start == a(5))
        #expect(s.end == a(9))
        // Out, the hotel, and the flight back once.
        #expect(s.eventIDs.count == 3)
        #expect(s.eventIDs.contains(out.id) && s.eventIDs.contains(stay.id))
        #expect(s.because.contains(spring.id))
        #expect(s.reason.hasPrefix("Flights to Kona and back"))
        #expect(s.keys.count >= 3)
    }

    @Test func itsBarsFoldIntoItsBand() {
        let (events, stay, _, spring) = week()
        let built = board(events)
        let key = built.suggestions.first?.key
        #expect(key != nil)
        #expect(built.item(stay.id)?.foldedInto == key)
        #expect(built.item(spring.id)?.foldedInto == key)
        #expect(built.bars(across: (5...11).map(a), showHidden: false).isEmpty)
    }

    @Test func aHotelsNightsAreDaysWhereItIs() {
        let (events, _, _, _) = week()
        let away = board(events).away
        for day in 5...9 { #expect(away[a(day)]?.identifier == hawaii.identifier) }
        #expect(away[a(10)] == nil)
    }

    @Test func anAllDayEventOverATripsDaysFoldsIntoTheTrip() {
        let kona = Trip(name: "Kona", start: a(5), end: a(9), travelers: [andrew])
        let semester = allDay("Spring semester", 1, through: 28)
        let spring = springBreak
        let built = board([spring, semester], trips: [kona])
        #expect(built.item(spring.id)?.foldedInto == kona.id.uuidString)
        #expect(built.item(semester.id)?.foldedInto == nil)
    }

    @Test func flightsIntoHomeAreSomeoneVisiting() {
        let pittsburgh = zone("America/New_York")
        let lands = CalEvent(memberEmail: andrew, title: "Flight to San Francisco (UA 583)", location: "Pittsburgh PIT",
                             start: at(5, 8 * 60, pittsburgh), end: at(5, 10 * 60 + 56, home), locationZone: pittsburgh.identifier)
        let leaves = CalEvent(memberEmail: andrew, title: "Flight to Pittsburgh (UA 1123)", location: "San Francisco SFO",
                              start: at(20, 12 * 60 + 39, home), end: at(20, 20 * 60 + 35, pittsburgh), locationZone: home.identifier)
        #expect(board([lands, leaves]).suggestions.isEmpty)
    }

    @Test func aMuchLongerEventIsntPartOfTheStretch() {
        let (events, _, _, _) = week()
        let semester = allDay("Spring semester", 1, through: 28)
        let built = board(events + [semester])
        #expect(built.suggestions.count == 1)
        #expect(built.suggestions[0].because.contains(semester.id) == false)
        #expect(built.item(semester.id)?.foldedInto == nil)
    }

    @Test func aTownFromAnAddress() {
        #expect(Trips.town("Kona Village, A Rosewood Resort, 72-300 Maheawalu Drive, Kailua-Kona, HI 96740") == "Kailua-Kona")
        #expect(Trips.town("1 Main St, Truckee, CA 96161, USA") == "Truckee")
        #expect(Trips.town("Park City") == nil)
    }
}

@Suite struct TripBandLanes {
    @Test func tripsOneAfterAnotherShareALane() {
        // Big Sky Mon–Thu and All State Sat–Sun: one lane; one over both: a second.
        let lanes = Trips.lanes([0...3, 5...6], range: { $0 })
        #expect(lanes.count == 1)
        #expect(Trips.lanes([0...3, 5...6, 2...5], range: { $0 }).count == 2)
    }

    @Test func aBarAfterATripSharesItsLane() {
        // All State on Mon, Mom visiting Tue–Sun: one line.
        #expect(Trips.lanes([0...0, 1...6], range: { $0 }).count == 1)
    }

    @Test func whatComesFirstTakesTheTopLane() {
        // A trip Wed–Thu, then a stay all week: the trip stays on top.
        let lanes = Trips.lanes([2...3, 0...6], range: { $0 })
        #expect(lanes == [[2...3], [0...6]])
    }
}
