import Foundation

/// A made-up family week with no sign-in or network: `--demo`, for the
/// simulator and screenshots. `--me <first name>` chooses whose phone it is.
enum DemoCalendar {
    static let jenny = "jenny@demo.mason.io"
    static let andrew = "andrew@demo.mason.io"
    static let sebastian = "sebastian@demo.mason.io"
    static let oscar = "oscar@demo.mason.io"

    static var me: String {
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--me"), args.count > at + 1 {
            return "\(args[at + 1].lowercased())@demo.mason.io"
        }
        return sebastian
    }

    private static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
    }

    /// The time of day to pretend it is, for a look at another hour of the
    /// made-up week: `--demo --now 14:45`. Otherwise the real one.
    static func now(_ real: Date = Date()) -> Date {
        let args = CommandLine.arguments
        guard args.contains("--demo"), let at = args.firstIndex(of: "--now"), args.count > at + 1 else { return real }
        let parts = args[at + 1].split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? Day(real).at(minutes: parts[0] * 60 + parts[1]) : real
    }

    static func make(today: Day = .today()) -> CalendarSnapshot {
        var snapshot = CalendarSnapshot()
        snapshot.members = [
            Member(email: jenny, name: "Jenny Mason", role: .parent, color: "#db2777", primaryCalendarID: "jenny"),
            Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb", primaryCalendarID: "andrew"),
            Member(email: sebastian, name: "Sebastian Mason", role: .kid, color: "#16a34a", primaryCalendarID: "sebastian"),
            Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706", primaryCalendarID: "oscar"),
        ]
        let fsb = CalSource(id: id(901), memberEmail: sebastian, sourceType: .teamsnap, teamName: "FSB 10U", teamsnapPlayerID: 7, nickname: "FSB", isActive: true)
        let school = CalSource(id: id(902), memberEmail: oscar, sourceType: .ics, nickname: "School", isActive: true)
        var sources = [fsb, school]
        for (n, email) in [jenny, andrew, sebastian, oscar].enumerated() {
            sources.append(CalSource(id: id(910 + n), memberEmail: email, sourceType: .google, googleCalendarID: email, isActive: true))
        }
        snapshot.sources = sources
        snapshot.logistics = Logistics(homeAddress: "2909 Avalon Ave, Berkeley, CA", bufferMinutes: 5)

        var next = 1
        func add(
            _ member: String, _ title: String, day offset: Int, _ from: Int, _ to: Int?, at location: String? = nil,
            source: CalSource? = nil, allDay: Bool = false, _ more: (inout CalEvent) -> Void = { _ in }
        ) -> UUID {
            let day = today.adding(days: offset)
            var event = CalEvent(
                id: id(next), memberEmail: member, sourceID: source?.id, title: title, location: location,
                start: allDay ? CalendarRules.allDayInstant(day) : day.at(minutes: from),
                end: allDay ? nil : to.map { day.at(minutes: $0) }, allDay: allDay,
                sourceType: source?.sourceType ?? .google
            )
            more(&event)
            next += 1
            snapshot.events.append(event)
            return event.id
        }
        func h(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

        for offset in -7...10 {
            let weekday = today.adding(days: offset).weekdayIndex()
            let school = weekday < 5
            if school {
                _ = add(andrew, "Take kids to school", day: offset, h(7, 55), h(8, 10))
                _ = add(andrew, "CrossFit", day: offset, h(9), h(10), at: "CrossFit Oakland, 2500 Embarcadero") {
                    $0.rrule = "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"
                    $0.recurringEventID = "demo-crossfit"
                }
                _ = add(sebastian, "School", day: offset, h(8, 20), h(15), at: "Park Day School")
                _ = add(oscar, "School", day: offset, h(8, 20), h(14, 30), at: "Park Day School", source: nil)
            }
            if weekday == 1 || weekday == 3 {
                _ = add(sebastian, "Guitar practice", day: offset, h(19), h(19, 30), at: "Home") {
                    $0.rrule = "FREQ=WEEKLY;BYDAY=TU,TH"
                    $0.recurringEventID = "demo-guitar"
                }
                _ = add(jenny, "Pilates", day: offset, h(12), h(13), at: "The Pilates Room")
            }
            if weekday == 2 {
                let practice = add(sebastian, "Practice: 10U Field Practice", day: offset, h(16, 45), h(18, 15), at: "College of Alameda, 555 Ralph Appezzato Pkwy", source: fsb) {
                    $0.teamsnapArrival = today.adding(days: offset).at(minutes: h(16, 30))
                    $0.teamsnapIsGame = false
                    $0.teamsnapRsvp = .going
                    $0.driveMinutes = 18
                }
                snapshot.duties[practice] = [.dropoff: .parent(andrew), .pickup: .caregiver("Marina")]
                _ = add(andrew, "Drop off Sebastian @ 4:30pm (18 min drive)", day: offset, h(16, 7), h(16, 43)) {
                    $0.driveSourceEventID = practice
                    $0.driveDuty = .dropoff
                }
                let ballers = add(oscar, "Ballers Field Practice", day: offset, h(17), h(19), at: "Bushrod Park, 560 59th St, Oakland")
                snapshot.duties[ballers] = [.dropoff: .notNeeded]
                _ = add(jenny, "Team lunch", day: offset, h(12), h(13), at: "Sequoia Diner")
                _ = add(jenny, "Design review", day: offset, h(12, 30), h(13, 30))
                let dinner = add(jenny, "Dinner with the Lees", day: offset, h(19), h(21), at: "Pizzaiolo, 5008 Telegraph Ave")
                snapshot.going[dinner] = [andrew]
            }
            if weekday == 4 {
                // Andrew takes Oscar and stays: his drives fuse onto the lesson.
                let swim = add(oscar, "Swim lesson", day: offset, h(15, 30), h(16, 15), at: "Temescal Pool")
                snapshot.going[swim] = [andrew]
                snapshot.duties[swim] = [.dropoff: .parent(andrew), .pickup: .parent(andrew)]
                _ = add(andrew, "Drop off Oscar @ 3:30pm (8 min drive)", day: offset, h(15, 17), h(15, 30)) {
                    $0.driveSourceEventID = swim
                    $0.driveDuty = .dropoff
                }
                _ = add(andrew, "Pick up Oscar @ 4:15pm (8 min drive)", day: offset, h(16, 15), h(16, 28)) {
                    $0.driveSourceEventID = swim
                    $0.driveDuty = .pickup
                }
                _ = add(andrew, "Tutoring consultation", day: offset, h(13), h(13, 30))
            }
            if weekday == 5 {
                let game = add(sebastian, "Game vs Piedmont", day: offset, h(10), h(12), at: "Witter Field, Piedmont", source: fsb) {
                    $0.teamsnapArrival = today.adding(days: offset).at(minutes: h(9, 15))
                    $0.teamsnapIsGame = true
                    $0.teamsnapOpponent = "Piedmont"
                    $0.teamsnapRsvp = .noReply
                }
                snapshot.going[game] = [jenny, andrew, oscar]
                _ = add(oscar, "Max's birthday party", day: offset, h(14), h(16), at: "Studio Grow, Berkeley")
            }
            if weekday == 6 {
                _ = add(jenny, "Farmers market", day: offset, h(9, 30), h(10, 30), at: "Temescal Farmers Market")
            }
        }
        // Jenny's invite Andrew hasn't answered, and a clash on his Monday:
        // the sidebar's lists on the Mac.
        _ = add(jenny, "Grace gathering", day: 0, h(13, 30), h(15, 30), at: "Grace Church, Berkeley") {
            $0.googleEventID = "demo-grace"
            $0.organizerEmail = jenny
            $0.guests = [
                GoogleGuest(email: jenny, responseStatus: "accepted", displayName: "Jenny Mason"),
                GoogleGuest(email: andrew, responseStatus: "needsAction", displayName: "Andrew Mason"),
            ]
        }
        _ = add(andrew, "Dentist", day: 1, h(9, 30), h(10, 15), at: "Rockridge Dental")
        // People from outside the family: invited to Andrew's dinner (the
        // grid's 👥 and the card's chips), and on a meeting someone else
        // organized (shown on the card, not counted on the grid).
        _ = add(andrew, "Dinner with Grandma & Grandpa", day: 2, h(18), h(20), at: "Oliveto, 5655 College Ave") {
            $0.organizerEmail = andrew
            $0.guests = [
                GoogleGuest(email: "grandma.mason@example.com", responseStatus: "accepted", displayName: "Grandma Mason"),
                GoogleGuest(email: "grandpa.mason@example.com", responseStatus: "needsAction"),
                GoogleGuest(email: "aunt.kate@example.com", responseStatus: "declined", displayName: "Kate Lee"),
            ]
        }
        _ = add(andrew, "Quarterly planning", day: 3, h(10), h(11)) {
            $0.organizerEmail = "dana@work.example.com"
            $0.guests = ["dana", "sam", "priya", "lee", "ahmed", "jo", "kim", "ray", "tess"].map {
                GoogleGuest(email: "\($0)@work.example.com", responseStatus: "accepted")
            } + [GoogleGuest(email: andrew, responseStatus: "accepted")]
        }
        // Stands in for an event Google made from an email, which it won't
        // let anyone change: adding someone, or editing it, offers the swap.
        _ = add(andrew, "Flight to San José (UA 2312)", day: 1, h(11), h(17, 20), at: "San Francisco SFO") {
            $0.externalID = "gmail:demo"
        }
        // A trip: days whose places are two hours ahead, drawn in their own
        // time. The times here are the phone's, so tubing reads 10:45 there.
        for (offset, title, from, to, place) in [
            (12, "River tubing, Club Rio", h(8, 45), h(10, 15), "Club Rio, The Springs Resort & Spa"),
            (12, "Rock wall, Club Rio", h(11), h(12), "Club Rio, The Springs Resort & Spa"),
            (14, "Hanging bridges tour", h(7), h(9, 30), "Místico Arenal Hanging Bridges Park"),
        ] {
            let tour = add(andrew, title, day: offset, from, to, at: place) { $0.locationZone = "America/Costa_Rica" }
            snapshot.going[tour] = [jenny, sebastian, oscar]
        }
        _ = add(jenny, "Dinner at the lodge", day: 13, h(16, 30), h(18))
        // A kid's event on a call: the link, written in the location, is a
        // row to join by, not a place, and there's no drive to arrange.
        let zoom = "https://us02web.zoom.us/j/81234567890?pwd=demo"
        _ = add(sebastian, "Math tutoring", day: 0, h(17), h(17, 45), at: "Join Zoom Meeting: \(zoom)") { $0.joinURL = zoom }
        _ = add(oscar, "Minimum day", day: 0, 0, nil, source: school, allDay: true)
        _ = add(jenny, "Grandma visiting", day: 2, 0, nil, allDay: true)
        _ = add(sebastian, "Science fair", day: 5, 0, nil, allDay: true)

        // Trips. Costa Rica, as a trip: the flight there and the first lodge
        // booked, the second lodge planned for one night of two, no flight home.
        let everyone = [jenny, andrew, sebastian, oscar]
        let costaRica = Trip(
            id: id(801), name: "Costa Rica", start: today.adding(days: 11), end: today.adding(days: 17),
            travelers: everyone, createdBy: andrew
        )
        let flight = add(andrew, "Flight to San José (UA 1590)", day: 11, h(7, 5), h(13, 40), at: "San Francisco SFO") {
            $0.notes = "Your trip confirmation: K7QX2P\nUA 1590 SFO → SJO, seats 23A–23D"
        }
        snapshot.going[flight] = [jenny, sebastian, oscar]
        let lodge = add(andrew, "Stay at Arenal Kioro", day: 11, 0, nil, at: "Hotel Arenal Kioro, La Fortuna, Costa Rica", allDay: true) {
            $0.end = CalendarRules.allDayInstant(today.adding(days: 14))
            $0.notes = "Booking reference: 4821-9907\nFront desk +506 2479 1700"
            $0.locationZone = "America/Costa_Rica"
        }
        var trip = costaRica
        for event in snapshot.events where event.id == flight || event.id == lodge {
            var piece = TripPrefill.piece(from: event, tripID: trip.id)
            piece.id = id(event.id == flight ? 811 : 812)
            piece.leg = TripPrefill.role(of: piece, in: trip, home: CalendarRules.familyZone)
            trip.pieces.append(piece)
        }
        var cr = Calendar(identifier: .gregorian)
        cr.timeZone = TimeZone(identifier: "America/Costa_Rica")!
        trip.pieces.append(TripPiece(
            id: id(813), tripID: trip.id, kind: .stay, booked: false, title: "Tabacón Resort",
            start: today.adding(days: 14).at(minutes: h(15), in: cr), end: today.adding(days: 17).at(minutes: h(11), in: cr),
            toPlace: "Tabacón Thermal Resort, La Fortuna", toZone: "America/Costa_Rica",
            details: ["address": "Tabacón Thermal Resort & Spa, La Fortuna, Costa Rica"]
        ))
        trip.items = [
            TripItem(id: id(821), tripID: trip.id, title: "Tell Marina we're away", done: true, position: 0),
            TripItem(id: id(822), tripID: trip.id, title: "Airport parking", position: 1),
        ]
        // A stub: a travel ball weekend with only its dates, nothing booked.
        let manteca = Trip(
            id: id(802), name: "Manteca tournament", start: today.adding(days: 25), end: today.adding(days: 27),
            travelers: [andrew, sebastian], createdBy: andrew
        )
        snapshot.trips = [trip, manteca]
        // A long all-day event the calendar suggests as a trip.
        let tahoe = add(jenny, "Tahoe with the Lees", day: 33, 0, nil, allDay: true) {
            $0.end = CalendarRules.allDayInstant(today.adding(days: 36))
        }
        snapshot.going[tahoe] = [andrew, sebastian, oscar]
        // The big days Andrew has starred: his own, and one of a kid's.
        let recital = add(andrew, "Piano recital", day: 8, h(16), h(17, 30), at: "Hertz Hall")
        snapshot.going[recital] = [jenny, sebastian, oscar]
        let isee = add(sebastian, "ISEE test", day: 19, h(8, 30), h(11, 45), at: "Crowden School")
        snapshot.stars = [recital, isee].map { star in
            EventStar(target: star.uuidString.lowercased())
        }
        // One Andrew has flagged: it has to move, and he can't move it yet.
        let checkup = add(andrew, "Dentist checkup", day: 4, h(14), h(15), at: "Piedmont Dental")
        snapshot.flags = [EventFlag(target: checkup.uuidString.lowercased())]
        // Travel time: two of Andrew's today close enough together to go
        // straight from one to the other, and a coffee on Wednesday that
        // leaves too little time to get to dinner (a Tight conflict).
        let lunch = "Commis, 3859 Piedmont Ave, Oakland"
        let barber = "Temescal Alley Barbers, Oakland"
        let coffee = "Blue Bottle, 300 Webster St, Oakland"
        _ = add(andrew, "Lunch with Sam", day: 0, h(12), h(13), at: lunch)
        _ = add(andrew, "Haircut", day: 0, h(13, 20), h(14), at: barber)
        _ = add(andrew, "Coffee with Priya", day: 2, h(16, 45), h(17, 45), at: coffee)
        snapshot.legs = [
            DriveLeg(from: lunch, to: barber, minutes: 7),
            DriveLeg(from: coffee, to: "Oliveto, 5655 College Ave", minutes: 22),
        ]
        // Every away place's drive from home, as the website works it out.
        let drives = [
            "CrossFit Oakland": 14, "Park Day School": 12, "Pizzaiolo": 9, "Bushrod Park": 11, "Temescal": 8,
            "Rockridge Dental": 10, "Oliveto": 11, "Witter Field": 16, "Studio Grow": 6, "Grace Church": 7,
            "The Pilates Room": 9, "Sequoia Diner": 13, "San Francisco SFO": 38, "Hertz Hall": 8, "Crowden School": 6,
            "Commis": 12, "Blue Bottle": 20,
        ]
        for i in snapshot.events.indices {
            let e = snapshot.events[i]
            guard e.driveMinutes == nil, Travel.applies(e), e.locationZone == nil, let place = e.location,
                  let minutes = drives.first(where: { place.hasPrefix($0.key) })?.value else { continue }
            snapshot.events[i].driveMinutes = minutes
        }
        snapshot.fetchedAt = Date()
        return snapshot
    }

    // MARK: Places

    /// What the website would suggest, so the location card can be tried
    /// with no network: name, the street autocomplete gives, the full address.
    private static let somewhere: [(name: String, street: String, full: String)] = [
        ("Crowden School", "Rose Street, Berkeley, CA, USA", "1475 Rose St, Berkeley, CA 94702, USA"),
        ("Cheese Board Pizza", "Shattuck Avenue, Berkeley, CA, USA", "1512 Shattuck Ave, Berkeley, CA 94709, USA"),
        ("Chabot Space & Science Center", "Skyline Boulevard, Oakland, CA, USA", "10000 Skyline Blvd, Oakland, CA 94619, USA"),
        ("The Tabletop Library", "Claremont Avenue, Berkeley, CA, USA", "2916 Claremont Ave, Berkeley, CA 94705, USA"),
        ("Tilden Park Merry-Go-Round", "Central Park Drive, Orinda, CA, USA", "Central Park Dr, Orinda, CA 94563, USA"),
        ("Temescal Pool", "45th Street, Oakland, CA, USA", "371 45th St, Oakland, CA 94609, USA"),
        ("Hertz Hall", "Berkeley, CA, USA", "Hertz Hall, Berkeley, CA 94720, USA"),
    ]

    static func places(_ query: String) -> [PlaceSuggestion] {
        let query = query.lowercased()
        return somewhere.enumerated()
            .filter { $0.element.name.lowercased().contains(query) }
            .map { n, place in
                PlaceSuggestion(
                    placeId: "demo-\(n)", label: place.name, secondary: place.street,
                    location: "\(place.name), \(place.street)"
                )
            }
    }

    static func fullAddress(of place: PlaceSuggestion) -> String? {
        guard let found = somewhere.first(where: { $0.name == place.label }) else { return nil }
        return found.full.hasPrefix(found.name) ? found.full : "\(found.name), \(found.full)"
    }
}
