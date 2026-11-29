import Foundation
import Testing
@testable import FamilyCalendar

// Starred events and trips, for the Mac sidebar's Starred list
// (Shared/Stars.swift), and the star in the applet's typed line.

private let pacific: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

private let andrew = "andrew@x.io"
private let jenny = "jenny@x.io"
private let oscar = "oscar@x.io"
private let today = Day(year: 2026, month: 11, day: 29)
private let now = today.at(minutes: 8 * 60, in: pacific)

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private func event(
    _ n: Int, _ member: String = andrew, in days: Int, _ from: Int = 16 * 60, _ to: Int = 17 * 60,
    _ more: (inout CalEvent) -> Void = { _ in }
) -> CalEvent {
    let day = today.adding(days: days, in: pacific)
    var e = CalEvent(
        id: id(n), memberEmail: member, title: "Event \(n)",
        start: day.at(minutes: from, in: pacific), end: day.at(minutes: to, in: pacific)
    )
    more(&e)
    return e
}

private func trip(_ n: Int, in days: Int, for travelers: [String], name: String = "Trip") -> Trip {
    Trip(id: id(n), name: name, start: today.adding(days: days, in: pacific), end: today.adding(days: days + 3, in: pacific), travelers: travelers)
}

private func board(_ events: [CalEvent], trips: [Trip] = []) -> Board {
    var s = CalendarSnapshot()
    s.members = [
        Member(email: jenny, name: "Jenny Mason", role: .parent, color: "#db2777"),
        Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb"),
        Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706"),
    ]
    s.events = events
    s.trips = trips
    return Board.build(s, me: andrew, in: pacific)
}

private func star(_ n: Int) -> EventStar { EventStar(target: id(n).uuidString.lowercased()) }

private func listed(_ board: Board, _ stars: [EventStar]) -> [String] {
    board.starred(
        names: Stars.names(of: stars), isStarred: { Stars.isStarred($0, me: andrew, stars: stars) }, now: now, today: today
    ).map { entry in
        switch entry {
        case .event(let item): item.event.title
        case .trip(let view): view.trip.name
        }
    }
}

@Suite struct StarredTrips {
    @Test func aTripIsStarredForItsTravelers() {
        let costaRica = trip(1, in: 3, for: [andrew, jenny])
        #expect(Stars.isStarred(costaRica, me: andrew, stars: []))
        #expect(!Stars.isStarred(costaRica, me: oscar, stars: []))
        #expect(!Stars.isStarred(costaRica, me: nil, stars: []))
    }

    @Test func whatAMemberSaidAboutATripSticks() {
        let costaRica = trip(1, in: 3, for: [andrew])
        // Unstarred by a traveler; starred by someone not going.
        #expect(!Stars.isStarred(costaRica, me: andrew, stars: [EventStar(tripID: costaRica.id, starred: false)]))
        #expect(Stars.isStarred(costaRica, me: oscar, stars: [EventStar(tripID: costaRica.id, starred: true)]))
        // Someone added as a traveler later gets it starred.
        var joined = costaRica
        joined.travelers.append(jenny)
        #expect(Stars.isStarred(joined, me: jenny, stars: []))
    }
}

@Suite struct StarredList {
    @Test func starredEventsAndTripsInOrderOfWhenTheyStart() {
        let b = board(
            [
                event(1, in: 20) { $0.title = "Recital" },
                event(2, oscar, in: 2) { $0.title = "ISEE test" },
                event(3, in: 1) { $0.title = "Not starred" },
                event(4, in: 5, 9 * 60, 10 * 60) { $0.title = "Morning" },
            ],
            trips: [trip(10, in: 5, for: [andrew], name: "Costa Rica"), trip(11, in: 1, for: [jenny], name: "Jenny's")]
        )
        // A trip comes before an event on its first day; one he's not on isn't there.
        #expect(listed(b, [star(1), star(2), star(4)]) == ["ISEE test", "Costa Rica", "Morning", "Recital"])
    }

    @Test func whatsOverLeavesTheList() {
        let b = board(
            [
                event(1, in: -1) { $0.title = "Yesterday" },
                // Over at 7am, before now.
                event(2, in: 0, 6 * 60, 7 * 60) { $0.title = "Earlier" },
                event(3, in: 0, 7 * 60, 9 * 60) { $0.title = "Going on" },
            ],
            trips: [trip(10, in: -5, for: [andrew], name: "Over"), trip(11, in: -2, for: [andrew], name: "On it")]
        )
        #expect(listed(b, [star(1), star(2), star(3)]) == ["On it", "Going on"])
    }

    @Test func daysThatHaveBegunStayUntilTheirLastDay() {
        let spring = event(1, in: -2) {
            $0.title = "Spring break"
            $0.allDay = true
            $0.start = CalendarRules.allDayInstant(today.adding(days: -2, in: pacific))
            $0.end = CalendarRules.allDayInstant(today.adding(days: 3, in: pacific))
        }
        #expect(listed(board([spring]), [star(1)]) == ["Spring break"])
    }

    @Test func aStarIsOnOneOccurrenceOfARepeatingEvent() {
        let week = event(1, in: 2) { $0.googleEventID = "piano_20261201"; $0.title = "Piano" }
        let next = event(2, in: 9) { $0.googleEventID = "piano_20261208"; $0.title = "Piano" }
        let stars = [EventStar(target: "piano_20261208")]
        #expect(listed(board([week, next]), stars).count == 1)
        #expect(Stars.isStarred(next, starred: Stars.names(of: stars)))
        #expect(!Stars.isStarred(week, starred: Stars.names(of: stars)))
    }

    @Test func aDriveIsNeverStarred() {
        let drive = event(1, in: 2) { $0.driveSourceEventID = id(2) }
        #expect(!Stars.isStarred(drive, starred: [id(1).uuidString.lowercased()]))
    }
}

@Suite struct StarNames {
    @Test func aNewEventsStarIsUnderItsRowUntilGoogleHasIt() {
        let made = event(1, in: 3) { $0.googleEventID = "g1" }
        let star = star(1)
        // Found under the row's id meanwhile, and moved onto the Google id.
        #expect(Stars.isStarred(made, starred: Stars.names(of: [star])))
        let moves = Stars.settled([star], events: [made])
        #expect(moves.count == 1)
        #expect(moves.first?.name == "g1")
        // Nothing to move once it's there, or for an event with no Google id.
        #expect(Stars.settled([EventStar(target: "g1")], events: [made]).isEmpty)
        #expect(Stars.settled([star], events: [event(1, in: 3)]).isEmpty)
    }

    @Test func countdowns() {
        func says(_ days: Int) -> String { Stars.countdown(from: today, to: today.adding(days: days, in: CalendarRules.utc)) }
        #expect(says(-1) == "now")
        #expect(says(0) == "today")
        #expect(says(1) == "tomorrow")
        #expect(says(7) == "in 7 days")
        #expect(says(13) == "in 13 days")
        #expect(says(14) == "in 2 weeks")
        #expect(says(36) == "in 5 weeks")
        #expect(says(59) == "in 8 weeks")
        #expect(says(61) == "in 2 months")
        #expect(says(150) == "in 5 months")
    }
}

@Suite struct QuickEntryStar {
    private func read(_ line: String) -> QuickEntry {
        QuickEntry.parse(line, QuickEntry.Context(
            now: today.at(minutes: 10 * 60, in: pacific), calendar: pacific, day: today,
            people: [.init(name: "Jenny", email: jenny)], me: andrew
        ))
    }

    @Test func aStarOnItsOwnOrAtAWordsEnd() {
        for line in ["Recital dec 6 4pm *", "* Recital dec 6 4pm", "Recital* dec 6 4pm", "Recital dec 6 4pm starred"] {
            let entry = read(line)
            #expect(entry.starred, "\(line)")
            #expect(entry.title == "Recital", "\(line)")
            #expect(entry.start == Day(year: 2026, month: 12, day: 6).at(minutes: 16 * 60, in: pacific), "\(line)")
        }
        #expect(read("Recital dec 6 4pm *").draft(me: andrew).starred)
    }

    @Test func aStarDoesntRunIntoThePlace() {
        let entry = read("ISEE test at Crowden School dec 13 8am *")
        #expect(entry.starred)
        #expect(entry.location == "Crowden School")
    }

    @Test func aStarInsideAWordIsJustAWord() {
        let entry = read("Review 5*3 tomorrow")
        #expect(!entry.starred)
        #expect(entry.title == "Review 5*3")
        #expect(!read("Dentist tomorrow 3pm").draft(me: andrew).starred)
    }
}
