import Foundation
import Testing
@testable import FamilyCalendar

// The website's calendar rules, ported in Shared/CalendarRules.swift and
// CalendarBoard.swift. The cases follow src/lib/calendar/calendar-utils.ts,
// grid-layout.ts, conflicts.ts and recurrence.ts.

private let pacific: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private let day = Day(year: 2026, month: 11, day: 18)

private func event(
    _ n: Int, _ member: String = "seb@x.io", from: Int = 9 * 60, to: Int? = 10 * 60, allDay: Bool = false,
    _ more: (inout CalEvent) -> Void = { _ in }
) -> CalEvent {
    var e = CalEvent(
        id: id(n), memberEmail: member, title: "Event \(n)",
        start: allDay ? CalendarRules.allDayInstant(day) : day.at(minutes: from, in: pacific),
        end: allDay ? nil : to.map { day.at(minutes: $0, in: pacific) }, allDay: allDay
    )
    more(&e)
    return e
}

@Suite struct Days {
    @Test func allDayIsReadInUTC() {
        // Midnight UTC is still the 17th in California; the event is on the 18th.
        let e = event(1, allDay: true)
        #expect(CalendarRules.day(of: e, in: pacific) == day)
        #expect(Day(e.start, in: pacific) == Day(year: 2026, month: 11, day: 17))
    }

    @Test func timedIsReadInThePhonesZone() {
        #expect(CalendarRules.day(of: event(1, from: 23 * 60, to: nil), in: pacific) == day)
    }

    @Test func weeksStartOnMonday() {
        #expect(day.weekdayIndex(in: pacific) == 2) // a Wednesday
        #expect(day.weekStart(in: pacific) == Day(year: 2026, month: 11, day: 16))
        let grid = day.monthGrid(in: pacific)
        #expect(grid.count == 6)
        #expect(grid[0][0] == Day(year: 2026, month: 10, day: 26))
        #expect(grid[0][6] == Day(year: 2026, month: 11, day: 1))
    }

    @Test func addingDaysCrossesDaylightSaving() {
        let before = Day(year: 2026, month: 10, day: 31)
        #expect(before.adding(days: 1, in: pacific) == Day(year: 2026, month: 11, day: 1))
        #expect(before.adding(days: 2, in: pacific) == Day(year: 2026, month: 11, day: 2))
        #expect(before.days(to: day, in: pacific) == 18)
    }

    @Test func postgresTimestampsParse() {
        #expect(Instant.parse("2026-11-18T17:00:00+00:00") != nil)
        #expect(Instant.parse("2026-11-18T17:00:00.123456+00:00") != nil)
        #expect(Instant.parse("2026-11-18T00:00:00.000Z") == CalendarRules.allDayInstant(day))
    }
}

@Suite struct DaysAway {
    private let home = TimeZone(identifier: "America/Los_Angeles")!
    private let costaRica = "America/Costa_Rica"
    private let me = "andrew@x.io"

    /// An event with a place, at Pacific minutes on a day `offset` from the 18th.
    private func placed(_ n: Int, day offset: Int = 0, from: Int = 9 * 60, in zone: String?, _ member: String = "andrew@x.io") -> CalEvent {
        let on = day.adding(days: offset, in: pacific)
        return CalEvent(
            id: id(n), memberEmail: member, title: "Event \(n)", location: "Somewhere",
            start: on.at(minutes: from, in: pacific), end: on.at(minutes: from + 60, in: pacific), locationZone: zone
        )
    }

    private func board(_ events: [CalEvent], in calendar: Calendar = pacific) -> Board {
        var snapshot = CalendarSnapshot()
        snapshot.members = [Member(email: me, name: "Andrew", role: .owner, color: "#2563eb")]
        snapshot.events = events
        return Board.build(snapshot, me: me, in: calendar)
    }

    @Test func aDayOfPlacesElsewhereIsAway() {
        let away = CalendarRules.awayZones([placed(1, in: costaRica), placed(2, from: 11 * 60, in: costaRica)], home: home)
        #expect(away[day]?.identifier == costaRica)
        #expect(away.count == 1)
    }

    @Test func aDayAtHomeIsNot() {
        #expect(CalendarRules.awayZones([placed(1, in: "America/Los_Angeles"), placed(2, in: nil)], home: home).isEmpty)
        // Another name for the same clock is still home.
        #expect(CalendarRules.awayZones([placed(1, in: "US/Pacific")], home: home).isEmpty)
    }

    @Test func mostOfTheDaysPlacesDecide() {
        let stray = placed(1, in: "America/New_York")
        let local = [placed(2, in: "America/Los_Angeles"), placed(3, in: "America/Los_Angeles")]
        #expect(CalendarRules.awayZones([stray] + local, home: home).isEmpty)
        // A practice left on the calendar at home doesn't undo a day of tours.
        let tours = [placed(4, in: costaRica), placed(5, in: costaRica)]
        #expect(CalendarRules.awayZones(tours + [local[0]], home: home)[day]?.identifier == costaRica)
    }

    @Test func emptyDaysInsideATripAreAwayToo() {
        let away = CalendarRules.awayZones([placed(1, in: costaRica), placed(2, day: 3, in: costaRica)], home: home)
        #expect(away.count == 4)
        #expect(away[day.adding(days: 2, in: pacific)]?.identifier == costaRica)
        // Too far apart to be one trip.
        #expect(CalendarRules.awayZones([placed(1, in: costaRica), placed(2, day: 6, in: costaRica)], home: home).count == 2)
        // A day at home between them isn't bridged.
        let between = placed(3, day: 1, in: "America/Los_Angeles")
        let split = CalendarRules.awayZones([placed(1, in: costaRica), between, placed(2, day: 2, in: costaRica)], home: home)
        #expect(split[day.adding(days: 1, in: pacific)] == nil)
    }

    @Test func allDayDrivesAndPlacelessEventsDontCount() {
        var allDay = placed(1, in: costaRica)
        allDay.allDay = true
        var drive = placed(2, in: costaRica)
        drive.driveSourceEventID = id(9)
        var cleared = placed(3, in: costaRica)
        cleared.location = nil
        #expect(CalendarRules.awayZones([allDay, drive, cleared], home: home).isEmpty)
    }

    @Test func onlyADayOffHomeTimeSaysSo() {
        // Opened on the trip, where the device keeps Costa Rica's time.
        var there = pacific
        there.timeZone = TimeZone(identifier: costaRica)!
        // A day back home is drawn in home time, and that needs no saying.
        let atHome = board([placed(1, in: "America/Los_Angeles")], in: there)
        #expect(atHome.away[day]?.identifier == "America/Los_Angeles")
        #expect(atHome.zoneNote(on: day, in: there) == nil)
        #expect(atHome.zonePlace(on: day, in: there) == nil)
        // A day of the trip is the one that's marked, though it's the device's own time.
        let onTrip = board([placed(1, in: costaRica)], in: there)
        #expect(onTrip.away[day] == nil)
        #expect(onTrip.zoneNote(on: day, in: there) == "Costa Rica time · 2h ahead")
        #expect(onTrip.zonePlace(on: day, in: there) == "Costa Rica")
        // At home, a day at home says nothing either.
        #expect(board([placed(1, in: "America/Los_Angeles")]).zoneNote(on: day, in: pacific) == nil)
    }

    @Test func homeIsNeverSuggestedAsATripFromAway() {
        // Opened in Costa Rica: the weeks back in LA look away from the
        // device's clock, but they're home, so they're no trip. Far enough
        // out that they're still to come whenever this runs.
        var there = pacific
        there.timeZone = TimeZone(identifier: costaRica)!
        let la = (0..<6).map { placed(10 + $0, day: 400 + $0, in: "America/Los_Angeles") }
        let cr = (0..<3).map { placed(20 + $0, day: 420 + $0, in: costaRica) }
        let built = board(la + cr, in: there)
        #expect(built.suggestions.map(\.name) == ["Costa Rica"])
    }

    @Test func aDayAwayReadsInItsOwnTime() {
        // 8:45 Pacific is 10:45 in Costa Rica; dinner has no place but is that day.
        let tubing = placed(1, from: 8 * 60 + 45, in: costaRica)
        let dinner = placed(2, from: 17 * 60, in: nil)
        let built = board([tubing, dinner])
        let item = built.item(tubing.id)!
        #expect(item.zone?.identifier == costaRica)
        #expect(CalendarRules.timeRange(item.event, in: item.calendar(in: pacific)) == "10:45 AM – 11:45 AM")
        #expect(built.item(dinner.id)?.zone?.identifier == costaRica)
        #expect(built.zoneNote(on: day, in: pacific) == "Costa Rica time · 2h ahead")
        let layout = DayLayout.build(day: day, board: built, shown: built.members, me: me, showHidden: false, in: pacific)
        #expect(layout.columns[0].blocks.map(\.start) == [10 * 60 + 45, 19 * 60])
    }

    @Test func aLateEventMovesToTheDayItsOnThere() {
        // 11 PM Pacific on a day away is 1 AM the next day there, also away.
        let late = placed(1, from: 23 * 60, in: costaRica)
        let next = placed(2, day: 1, in: costaRica)
        let built = board([placed(3, in: costaRica), late, next])
        #expect(built.item(late.id)?.day == day.adding(days: 1, in: pacific))
    }

    @Test func someoneElsesTripLeavesMyDaysAlone() {
        let hers = placed(1, in: "America/New_York", "jenny@x.io")
        var snapshot = CalendarSnapshot()
        snapshot.members = [
            Member(email: me, name: "Andrew", role: .owner, color: "#2563eb"),
            Member(email: "jenny@x.io", name: "Jenny", role: .parent, color: "#db2777"),
        ]
        snapshot.events = [hers]
        #expect(Board.build(snapshot, me: me, in: pacific).away.isEmpty)
        // Going along makes it mine.
        snapshot.going[hers.id] = [me]
        #expect(Board.build(snapshot, me: me, in: pacific).away[day]?.identifier == "America/New_York")
    }

    @Test func theNoteSaysHowFar() {
        let at = day.at(minutes: 12 * 60, in: pacific)
        #expect(CalendarRules.zoneNote(TimeZone(identifier: "America/New_York")!, home: home, at: at) == "Eastern time · 3h ahead")
        #expect(CalendarRules.zoneNote(TimeZone(identifier: "Pacific/Honolulu")!, home: home, at: at) == "Hawaii time · 2h behind")
        #expect(CalendarRules.zoneNote(TimeZone(identifier: "Asia/Kolkata")!, home: home, at: at) == "Kolkata time · 13h 30m ahead")
    }

    @Test func theZoneComesFromTheTable() throws {
        let row = #"{"id":"00000000-0000-0000-0000-000000000001","member_email":"a@x.io","title":"Tubing","start_time":"2026-11-18T16:45:00+00:00","source_type":"google","location_time_zone":"America/Costa_Rica"}"#
        #expect(try JSONDecoder().decode(CalEvent.self, from: Data(row.utf8)).locationZone == costaRica)
        #expect(CalEvent.columns.contains("location_time_zone"))
    }
}

@Suite struct SharedEvents {
    @Test func rowsOfOneGoogleEventCollapse() {
        let mine = event(1, "jenny@x.io") { $0.externalID = "google:abc"; $0.organizerEmail = "jenny@x.io" }
        let copy = event(2, "andrew@x.io") { $0.externalID = "google:abc"; $0.organizerEmail = "jenny@x.io" }
        let logical = CalendarRules.logical([copy, mine], going: [:], memberOrder: ["andrew@x.io", "jenny@x.io"])
        #expect(logical.events.map(\.id) == [id(1)]) // the organizer's row owns it
        #expect(logical.attendees[id(1)] == ["andrew@x.io"])
    }

    @Test func aMaterializedRowOwnsItFirst() {
        let ours = event(1, "seb@x.io") { $0.googleEventID = "abc" }
        let guest = event(2, "jenny@x.io") { $0.externalID = "google:abc"; $0.organizerEmail = "jenny@x.io" }
        let logical = CalendarRules.logical([guest, ours], going: [:], memberOrder: ["jenny@x.io", "seb@x.io"])
        #expect(logical.events.map(\.id) == [id(1)])
    }

    @Test func memberOrderSettlesTheRest() {
        let a = event(1, "seb@x.io") { $0.externalID = "google:abc" }
        let b = event(2, "jenny@x.io") { $0.externalID = "google:abc" }
        let logical = CalendarRules.logical([a, b], going: [:], memberOrder: ["jenny@x.io", "seb@x.io"])
        #expect(logical.events.map(\.id) == [id(2)])
    }

    /// An invite Andrew said no to stays on his Google calendar, declined:
    /// his copy doesn't have him going.
    @Test func aDeclinedCopyIsntGoing() {
        func row(_ n: Int, _ member: String, andrew answer: String) -> CalEvent {
            event(n, member) {
                $0.externalID = "google:abc"
                $0.organizerEmail = "matt@else.io"
                $0.guests = [
                    GoogleGuest(email: "matt@else.io", responseStatus: "accepted"),
                    GoogleGuest(email: "jenny@x.io", responseStatus: "accepted"),
                    GoogleGuest(email: "andrew@x.io", responseStatus: answer),
                ]
            }
        }
        let order = ["jenny@x.io", "andrew@x.io"]
        let going = CalendarRules.logical([row(1, "jenny@x.io", andrew: "accepted"), row(2, "andrew@x.io", andrew: "accepted")], going: [:], memberOrder: order)
        #expect(going.attendees[id(1)] == ["andrew@x.io"])
        let declined = CalendarRules.logical([row(1, "jenny@x.io", andrew: "declined"), row(2, "andrew@x.io", andrew: "declined")], going: [:], memberOrder: order)
        #expect(declined.events.map(\.id) == [id(1)])
        #expect(declined.attendees[id(1)] == [])
    }

    @Test func goingAddsAttendeesButNotTheOwner() {
        let e = event(1, "seb@x.io")
        let logical = CalendarRules.logical([e], going: [id(1): ["seb@x.io", "jenny@x.io"]], memberOrder: [])
        #expect(logical.attendees[id(1)] == ["jenny@x.io"])
    }
}

@Suite struct Hidden {
    private let team = CalSource(id: id(900), memberEmail: "seb@x.io", sourceType: .teamsnap, teamsnapPlayerID: 7, isActive: true)

    @Test func dismissedAndNotGoingAreHidden() {
        #expect(CalendarRules.isHidden(event(1) { $0.dismissed = true }, source: nil))
        #expect(CalendarRules.isHidden(event(1) { $0.ownerNotGoing = true }, source: nil))
        #expect(!CalendarRules.isHidden(event(1), source: nil))
    }

    @Test func teamsnapNotGoingNeedsALinkedPlayer() {
        let declined = event(1) { $0.teamsnapRsvp = .notGoing }
        #expect(CalendarRules.isHidden(declined, source: team))
        var unlinked = team
        unlinked.teamsnapPlayerID = nil
        #expect(!CalendarRules.isHidden(declined, source: unlinked))
        #expect(!CalendarRules.isHidden(event(1) { $0.teamsnapRsvp = .maybe }, source: team))
    }
}

@Suite struct Blocks {
    @Test func arrivalTimeStartsTheBlockEarly() {
        let e = event(1, from: 10 * 60, to: 12 * 60) { $0.teamsnapArrival = day.at(minutes: 9 * 60 + 15, in: pacific) }
        #expect(CalendarRules.startMinutes(e, in: pacific) == 9 * 60 + 15)
        let late = event(1, from: 10 * 60, to: 12 * 60) { $0.teamsnapArrival = day.at(minutes: 11 * 60, in: pacific) }
        #expect(CalendarRules.startMinutes(late, in: pacific) == 10 * 60)
    }

    @Test func ends() {
        #expect(CalendarRules.endMinutes(event(1, from: 540, to: nil), in: pacific) == 570) // no end: half an hour
        #expect(CalendarRules.endMinutes(event(1, from: 540, to: 545), in: pacific) == 555) // at least a quarter
        #expect(CalendarRules.endMinutes(event(1, from: 23 * 60, to: 30), in: pacific) == 1440) // past midnight
    }

    @Test func overlapsShareLanes() {
        let placed = CalendarRules.pack([
            Span(id: id(1), start: 540, end: 600),
            Span(id: id(2), start: 570, end: 630),
            Span(id: id(3), start: 600, end: 660),
            Span(id: id(4), start: 700, end: 760),
        ])
        let by = Dictionary(uniqueKeysWithValues: placed.map { ($0.span.id, $0) })
        #expect(by[id(1)]?.lane == 0)
        #expect(by[id(2)]?.lane == 1)
        #expect(by[id(3)]?.lane == 0) // the first lane is free again at 10
        #expect([id(1), id(2), id(3)].allSatisfy { by[$0]?.lanes == 2 })
        #expect(by[id(4)]?.lanes == 1) // its own cluster
    }

    @Test func backToBackIsNotAConflict() {
        let a = event(1, from: 540, to: 600)
        let b = event(2, from: 600, to: 660)
        let c = event(3, from: 630, to: 700)
        let other = event(4, "jenny@x.io", from: 540, to: 700)
        #expect(CalendarRules.conflicts([a, b, c, other]) == [id(2), id(3)])
        #expect(CalendarRules.conflicts([event(1, allDay: true), a]).isEmpty)
        // No end counts as two hours.
        #expect(CalendarRules.conflicts([event(1, from: 540, to: nil), event(2, from: 650, to: 700)]) == [id(1), id(2)])
    }
}

@Suite struct Words {
    @Test func home() {
        let address = "2909 Avalon Ave, Berkeley, CA 94705"
        #expect(CalendarRules.isHome("Home", homeAddress: nil))
        #expect(CalendarRules.isHome("Our house!", homeAddress: nil))
        #expect(CalendarRules.isHome("2909 Avalon Ave.", homeAddress: address))
        #expect(!CalendarRules.isHome("2909 Telegraph Ave", homeAddress: address))
        #expect(!CalendarRules.isHome(nil, homeAddress: address))
    }

    @Test func repeats() {
        #expect(CalendarRules.repeatText("FREQ=WEEKLY") == "Weekly")
        #expect(CalendarRules.repeatText("FREQ=WEEKLY;BYDAY=MO") == "Weekly")
        #expect(CalendarRules.repeatText("FREQ=WEEKLY;BYDAY=MO,WE") == "Weekly on Mon, Wed")
        #expect(CalendarRules.repeatText("FREQ=WEEKLY;INTERVAL=2") == "Every 2 weeks")
        #expect(CalendarRules.repeatText("FREQ=MONTHLY;UNTIL=20260630T235959Z") == "Monthly until Jun 30, 2026")
        #expect(CalendarRules.repeatText("FREQ=DAILY;COUNT=5") == "Every day, 5 times")
        #expect(CalendarRules.repeatText("FREQ=MONTHLY;INTERVAL=3") == "Every 3 months")
        #expect(CalendarRules.repeatText("BYDAY=MO") == "Repeats")
    }

    @Test func times() {
        #expect(CalendarRules.timeRange(event(1, from: 15 * 60, to: 16 * 60 + 30), in: pacific) == "3:00 PM – 4:30 PM")
        #expect(CalendarRules.timeRange(event(1, from: 0, to: nil), in: pacific) == "12:00 AM")
        #expect(CalendarRules.timeRange(event(1, allDay: true), in: pacific) == "All day")
        #expect(CalendarRules.shortClock(day.at(minutes: 12 * 60, in: pacific), in: pacific) == "12 PM")
    }

    @Test func colours() {
        // The website's memberColor: a 32-bit hash into its palette.
        #expect(CalendarRules.hashColor("ab") == "#d97706") // 97·31 + 98 = 3105, and 3105 mod 6 is 3
        let muted = RGB(hex: "#ffffff").muted
        #expect(abs(muted.r - (0.6 + 0.4 * 111 / 255)) < 0.001)
    }
}

@Suite struct NewEvents {
    @Test func startsOnTheNextHourToday() {
        let now = day.at(minutes: 14 * 60 + 20, in: pacific)
        let today = CalendarRules.newEventTimes(on: day, now: now, in: pacific)
        #expect(CalendarRules.minutes(today.start, in: pacific) == 15 * 60)
        #expect(today.end.timeIntervalSince(today.start) == 3600)
        let other = CalendarRules.newEventTimes(on: day.adding(days: 3, in: pacific), now: now, in: pacific)
        #expect(CalendarRules.minutes(other.start, in: pacific) == 9 * 60)
    }

    @Test func movingTheStartKeepsTheLength() {
        var draft = EventDraft(memberEmail: "seb@x.io", start: day.at(minutes: 540, in: pacific), end: day.at(minutes: 630, in: pacific))
        CalendarRules.moveStart(&draft, to: day.at(minutes: 600, in: pacific))
        #expect(CalendarRules.minutes(draft.end, in: pacific) == 690)
        CalendarRules.moveEnd(&draft, to: day.at(minutes: 500, in: pacific))
        #expect(CalendarRules.minutes(draft.end, in: pacific) == 615)
    }

    @Test func whoeverHadAnEventStaysGoingWhenItMoves() {
        #expect(CalendarRules.goingAfterMove([], from: "andrew@x.io", to: "seb@x.io") == ["andrew@x.io"])
        // The new owner comes off the list; the old one isn't listed twice.
        #expect(CalendarRules.goingAfterMove(["seb@x.io", "jenny@x.io", "andrew@x.io"], from: "andrew@x.io", to: "seb@x.io") == ["jenny@x.io", "andrew@x.io"])
        #expect(CalendarRules.goingAfterMove(["jenny@x.io"], from: "seb@x.io", to: "seb@x.io") == ["jenny@x.io"])
    }

    @Test func allDayGoesAsMidnightUTCToTheMidnightAfter() {
        var draft = EventDraft(memberEmail: "seb@x.io", start: day.at(minutes: 540, in: pacific), end: day.at(minutes: 600, in: pacific))
        draft.title = " Science fair "
        draft.allDay = true
        let body = CalendarAPI.body(draft, sourceID: nil, in: pacific)
        #expect(body["startTime"] as? String == "2026-11-18T00:00:00.000Z")
        #expect(body["endTime"] as? String == "2026-11-19T00:00:00.000Z")
        #expect(body["title"] as? String == "Science fair")
        #expect(body["location"] is NSNull)
    }

    @Test func aMultiDayAllDayEventKeepsItsLastDay() {
        // Sat Nov 21 to Sun Nov 22: stored ending the midnight after Sunday.
        var weekend = event(1, allDay: true)
        weekend.start = CalendarRules.allDayInstant(Day(year: 2026, month: 11, day: 21))
        weekend.end = CalendarRules.allDayInstant(Day(year: 2026, month: 11, day: 23))
        #expect(CalendarRules.lastAllDay(of: weekend) == Day(year: 2026, month: 11, day: 22))
        #expect(CalendarRules.lastAllDay(of: event(2, allDay: true)) == day)

        // Opened in the card and saved untouched, it's still two days.
        var draft = EventDraft(
            memberEmail: "seb@x.io", start: Day(year: 2026, month: 11, day: 21).at(minutes: 540, in: pacific),
            end: Day(year: 2026, month: 11, day: 22).at(minutes: 600, in: pacific), allDay: true
        )
        #expect(CalendarAPI.body(draft, sourceID: nil, in: pacific)["endTime"] as? String == "2026-11-23T00:00:00.000Z")

        // Moving the first day keeps its length; a last day before the first is the first.
        CalendarRules.moveStart(&draft, to: Day(year: 2026, month: 11, day: 28).at(minutes: 540, in: pacific))
        #expect(Day(draft.end, in: pacific) == Day(year: 2026, month: 11, day: 29))
        CalendarRules.moveEnd(&draft, to: Day(year: 2026, month: 11, day: 20).at(minutes: 600, in: pacific), in: pacific)
        #expect(Day(draft.end, in: pacific) == Day(year: 2026, month: 11, day: 28))
        CalendarRules.moveEnd(&draft, to: Day(year: 2026, month: 12, day: 1).at(minutes: 0, in: pacific), in: pacific)
        #expect(CalendarAPI.body(draft, sourceID: nil, in: pacific)["endTime"] as? String == "2026-12-02T00:00:00.000Z")
    }
}

@Suite struct TheCard {
    @Test func theChoicesAreTheRulesGoogleKeeps() {
        #expect(CalendarRules.rrule(Repeat(every: .day), allDay: false) == "FREQ=DAILY")
        #expect(CalendarRules.rrule(Repeat(every: .weekday), allDay: false) == "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR")
        #expect(CalendarRules.rrule(Repeat(every: .twoWeeks), allDay: false) == "FREQ=WEEKLY;INTERVAL=2")
        // A rule the choices can't say goes back as it came; one never read, not at all.
        #expect(CalendarRules.rrule(Repeat(every: .other("FREQ=MONTHLY;BYDAY=3FR")), allDay: false) == "FREQ=MONTHLY;BYDAY=3FR")
        #expect(CalendarRules.rrule(Repeat(every: .other("")), allDay: false) == nil)
    }

    @Test func aRuleReadsBackAsItsChoice() {
        #expect(CalendarRules.repeats(from: "FREQ=DAILY").every == .day)
        #expect(CalendarRules.repeats(from: "FREQ=WEEKLY;BYDAY=FR").every == .week)
        #expect(CalendarRules.repeats(from: "FREQ=WEEKLY;WKST=SU;BYDAY=TU,MO,WE,TH,FR").every == .weekday)
        #expect(CalendarRules.repeats(from: "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO").every == .twoWeeks)
        #expect(CalendarRules.repeats(from: "FREQ=MONTHLY").every == .month)
        #expect(CalendarRules.repeats(from: "FREQ=YEARLY").every == .year)
        // Kept whole, less its end.
        let twice = CalendarRules.repeats(from: "FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20270101T075959Z", in: pacific)
        #expect(twice.every == .other("FREQ=WEEKLY;BYDAY=TU,TH"))
        #expect(twice.until == Day(year: 2026, month: 12, day: 31))
        #expect(CalendarRules.repeats(from: "FREQ=DAILY;COUNT=5").every == .other("FREQ=DAILY;COUNT=5"))
        #expect(CalendarRules.repeatLabel(.other("FREQ=WEEKLY;BYDAY=TU,TH")) == "Weekly on Tue, Thu")
    }

    @Test func theLastDayIsTheWholeOfItHere() {
        // An evening event on the last day is already tomorrow in UTC: the
        // end is that day's last second in Pacific, not UTC's.
        let rule = Repeat(every: .week, until: Day(year: 2026, month: 12, day: 31))
        #expect(CalendarRules.rrule(rule, allDay: false, in: pacific) == "FREQ=WEEKLY;UNTIL=20270101T075959Z")
        #expect(CalendarRules.rrule(rule, allDay: true, in: pacific) == "FREQ=WEEKLY;UNTIL=20261231")
        #expect(CalendarRules.repeats(from: "FREQ=WEEKLY;UNTIL=20261231", in: pacific).until == rule.until)
        #expect(CalendarRules.untilDay("20260701T065959Z", in: pacific) == Day(year: 2026, month: 6, day: 30))
    }

    @Test func howLongItRuns() {
        let start = Date(timeIntervalSince1970: 0)
        #expect(CalendarRules.length(from: start, to: start.addingTimeInterval(90 * 60)) == "1h 30min")
        #expect(CalendarRules.length(from: start, to: start.addingTimeInterval(45 * 60)) == "45min")
        #expect(CalendarRules.length(from: start, to: start.addingTimeInterval(120 * 60)) == "2h")
    }

    @Test func aReadUnderAnOpenCardKeepsWhatWasChanged() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var base = CardDraft(event: EventDraft(title: "Recital", memberEmail: "seb@x.io", start: start, end: start.addingTimeInterval(3600)))
        base.going = ["jenny@x.io"]
        base.duties = [.dropoff: .parent("jenny@x.io")]

        var draft = base
        draft.event.title = "Spring recital"
        draft.going = ["jenny@x.io", "andrew@x.io"]
        draft.duties[.pickup] = .parent("andrew@x.io")

        // Meanwhile, elsewhere: it moved an hour, Jenny dropped out, and the
        // drop-off changed hands.
        var fresh = base
        fresh.event.start = start.addingTimeInterval(3600)
        fresh.event.end = start.addingTimeInterval(7200)
        fresh.event.location = "Hertz Hall"
        fresh.going = []
        fresh.duties[.dropoff] = .caregiver("Marina")

        let merged = draft.rebased(from: base, onto: fresh)
        #expect(merged.event.title == "Spring recital")
        #expect(merged.event.start == fresh.event.start)
        #expect(merged.event.location == "Hertz Hall")
        #expect(merged.going == ["andrew@x.io"])
        #expect(merged.duties == [.dropoff: .caregiver("Marina"), .pickup: .parent("andrew@x.io")])
        // Nothing changed here: the card is just the fresh read.
        #expect(base.rebased(from: base, onto: fresh) == fresh)
    }

    @Test func theRuleGoesOnlyWhenItsBeingSet() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let draft = EventDraft(title: "Lesson", memberEmail: "seb@x.io", start: start, end: start.addingTimeInterval(1800))
        #expect(CalendarAPI.body(draft, sourceID: nil)["rrule"] == nil)
        #expect(CalendarAPI.body(draft, sourceID: nil, rule: .some("FREQ=WEEKLY"))["rrule"] as? String == "FREQ=WEEKLY")
        #expect(CalendarAPI.body(draft, sourceID: nil, rule: .some(nil))["rrule"] is NSNull)
    }
}

@Suite struct TheBoard {
    private let jenny = Member(email: "jenny@x.io", name: "Jenny Mason", role: .parent, color: "#db2777")
    private let seb = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#16a34a")

    private func snapshot(_ events: [CalEvent]) -> CalendarSnapshot {
        var s = CalendarSnapshot()
        s.members = [jenny, seb]
        s.events = events
        s.logistics = Logistics(homeAddress: "2909 Avalon Ave, Berkeley", bufferMinutes: 5)
        return s
    }

    @Test func driveBlocksTakeTheKidsColourAndOpenTheKidsEvent() {
        let practice = event(1, "seb@x.io", from: 16 * 60, to: 17 * 60) { $0.location = "Field" }
        let drive = event(2, "jenny@x.io", from: 15 * 60 + 30, to: 16 * 60) {
            $0.driveSourceEventID = id(1)
            $0.driveDuty = .dropoff
        }
        let board = Board.build(snapshot([practice, drive]), in: pacific)
        let block = board.item(id(2))!
        #expect(block.color == "#16a34a")
        #expect(board.opened(block).id == id(1))
    }

    @Test func dutiesShowOnlyWhereADriveApplies() {
        var s = snapshot([
            event(1, "seb@x.io") { $0.location = "Field" },
            event(2, "seb@x.io") { $0.location = "Home" },
            event(3, "jenny@x.io") { $0.location = "Field" },
            event(4, "seb@x.io", allDay: true),
        ])
        s.duties[id(1)] = [.dropoff: .parent("jenny@x.io"), .pickup: .caregiver("Marina")]
        let board = Board.build(s, in: pacific)
        #expect(board.item(id(1))?.duties == [.dropoff: .person(initial: "J", color: "#db2777"), .pickup: .person(initial: "M", color: "#64748b")])
        #expect(board.item(id(2))?.duties == nil) // at home
        #expect(board.item(id(3))?.duties == nil) // a parent's
        #expect(board.item(id(4))?.duties == nil) // all day
        #expect(board.hasDrives(board.item(id(1))!.event))
        #expect(!board.hasDrives(board.item(id(2))!.event))
        #expect(board.hasOwnerGoing(board.item(id(1))!.event))
        #expect(!board.hasOwnerGoing(board.item(id(3))!.event))
    }

    @Test func theLabelGoesInFrontForTeamsAndFeeds() {
        var s = snapshot([event(1, "seb@x.io") { $0.sourceID = id(900); $0.sourceType = .teamsnap }])
        s.sources = [CalSource(id: id(900), memberEmail: "seb@x.io", sourceType: .teamsnap, teamName: "FSB 10U", nickname: "FSB", isActive: true)]
        #expect(Board.build(s, in: pacific).item(id(1))?.title == "FSB: Event 1")
    }

    @Test func aDayPutsTheSignedInMemberFirstAndFusesTheirDrives() {
        let game = event(1, "seb@x.io", from: 10 * 60, to: 12 * 60) { $0.location = "Field" }
        let out = event(2, "jenny@x.io", from: 9 * 60 + 20, to: 10 * 60) { $0.driveSourceEventID = id(1); $0.driveDuty = .dropoff }
        let back = event(3, "jenny@x.io", from: 12 * 60, to: 12 * 60 + 25) { $0.driveSourceEventID = id(1); $0.driveDuty = .pickup }
        let lunch = event(4, "jenny@x.io", from: 13 * 60, to: 14 * 60)
        var s = snapshot([game, out, back, lunch])
        s.going[id(1)] = ["jenny@x.io"]
        let board = Board.build(s, in: pacific)
        let layout = DayLayout.build(day: day, board: board, shown: board.members, me: "seb@x.io", showHidden: false, in: pacific)
        #expect(layout.columns.map(\.member.email) == ["seb@x.io", "jenny@x.io"])
        #expect(layout.columns[0].blocks.map(\.id) == [id(1)])
        let jennys = layout.columns[1].blocks
        #expect(jennys.map(\.id) == [id(1), id(4)]) // the two drives are part of the game's block
        #expect(jennys[0].kind == .attending(eventStart: 600, eventEnd: 720))
        #expect(jennys[0].start == 560)
        #expect(jennys[0].end == 745)
        // Seb's own game is a card in his wide column; Jenny's lunch isn't.
        #expect(layout.inWideColumn == [id(1)])
    }

    @Test func aWeekDrawsOneLinePerEventStripedForEveryoneAtIt() {
        let dad = Member(email: "dad@x.io", name: "Andrew Mason", role: .parent, color: "#2563eb")
        let game = event(1, "seb@x.io", from: 10 * 60, to: 12 * 60) { $0.location = "Field" }
        let out = event(2, "jenny@x.io", from: 9 * 60 + 20, to: 10 * 60) { $0.driveSourceEventID = id(1); $0.driveDuty = .dropoff }
        let lunch = event(3, "jenny@x.io", from: 13 * 60, to: 14 * 60)
        let mine = event(4, "dad@x.io", from: 15 * 60, to: 16 * 60)
        let oscar = Member(email: "oscar@x.io", name: "Oscar Mason", role: .kid, color: "#d97706")
        let party = event(5, "oscar@x.io", from: 17 * 60, to: 18 * 60)
        var s = snapshot([game, out, lunch, mine, party])
        s.members += [dad, oscar]
        s.going[id(1)] = ["jenny@x.io"]
        s.going[id(4)] = ["seb@x.io"]
        s.going[id(5)] = ["jenny@x.io", "seb@x.io"]
        let board = Board.build(s, in: pacific)
        let shown = board.members.filter { $0.email != "oscar@x.io" }
        let layout = DayLayout.build(day: day, board: board, shown: shown, me: "dad@x.io", showHidden: false, in: pacific)
        let lines = layout.weekLines
        // Mine, that Seb's going to, is a card of mine, not a line; nor is
        // Jenny's drive. Seb's game, that Jenny's going to, is one line, not two.
        #expect(lines.map(\.id) == [id(1), id(3), id(5)])
        #expect(lines[0].members.map(\.email) == ["jenny@x.io", "seb@x.io"])
        #expect(lines[0].lane == 0)
        #expect(lines[0].owned) // Seb's own
        #expect((lines[0].from, lines[0].to) == (600, 720)) // the game, not the drive before it
        #expect(lines[1].members.map(\.email) == ["jenny@x.io"])
        // Oscar's party, with Oscar not shown: Jenny and Seb going along
        // share a line, and it's none of theirs.
        #expect(lines[2].members.map(\.email) == ["jenny@x.io", "seb@x.io"])
        #expect(!lines[2].owned)
    }

    @Test func anEventMovesOnlyToSomeoneWhoCanHoldIt() {
        var board = Board()
        let jenny = Member(email: "jenny@x.io", role: .parent, color: "#db2777", primaryCalendarID: "jenny")
        let oscar = Member(email: "oscar@x.io", role: .kid, color: "#d97706")
        board.members = [jenny, oscar]
        let google = event(1) { $0.sourceType = .google }
        #expect(board.canHold(jenny, google))
        #expect(!board.canHold(oscar, google)) // no Google calendar to put it on
        #expect(board.canHold(oscar, event(2))) // app-only: anyone's
        #expect(!board.canHold(jenny, event(3, "jenny@x.io"))) // already hers
        #expect(!board.canHold(jenny, event(4) { $0.sourceType = .teamsnap }))
    }

    /// Moving someone else's invite would copy it, with their guests on it,
    /// and decline the original.
    @Test func someoneElsesInviteStaysWhereItWasSent() {
        var board = Board()
        let andrew = Member(email: "andrew@x.io", name: "Andrew", role: .owner, color: "#2563eb", primaryCalendarID: "andrew")
        let jenny = Member(email: "jenny@x.io", name: "Jenny", role: .parent, color: "#db2777", primaryCalendarID: "jenny")
        board.members = [andrew, jenny]
        func lunch(_ organizer: String?, guests: [GoogleGuest]) -> CalEvent {
            event(1, "andrew@x.io") {
                $0.sourceType = .google
                $0.organizerEmail = organizer
                $0.guests = guests
            }
        }
        let guests = ["vera@tabletop.com", "andrew@x.io"].map { GoogleGuest(email: $0, responseStatus: "accepted") }
        let veras = lunch("vera@tabletop.com", guests: guests)
        #expect(!board.canHold(jenny, veras))
        #expect(board.answersInvite(veras))
        #expect(board.deletingDeclines(veras) == "It's Vera's invite, so deleting it declines it for Andrew.")
        var weekly = veras
        weekly.recurringEventID = "series"
        #expect(board.deletingDeclines(weekly)?.hasSuffix("Deleting them all declines every one.") == true)
        // The family's own event, outside guests and all, moves as before.
        let ours = lunch("andrew@x.io", guests: guests)
        #expect(board.canHold(jenny, ours))
        #expect(!board.answersInvite(ours))
        #expect(board.deletingDeclines(ours) == nil)
        // Added from a link, with no guest list: nobody's invite.
        #expect(board.canHold(jenny, lunch("vera@tabletop.com", guests: [])))
    }

    @Test func hiddenEventsStayOutUnlessAskedFor() {
        let board = Board.build(snapshot([event(1) { $0.ownerNotGoing = true }, event(2)]), in: pacific)
        #expect(board.events(on: day, showHidden: false).map(\.id) == [id(2)])
        #expect(board.events(on: day, showHidden: true).count == 2)
    }
}

@Suite struct Series {
    @Test func aRepeatingEventsSeriesIsItsCalendarsOccurrences() {
        let calendar = UUID()
        let mine = event(1) { $0.sourceType = .google; $0.recurringEventID = "weekly"; $0.sourceID = calendar }
        let next = event(2) { $0.sourceType = .google; $0.recurringEventID = "weekly"; $0.sourceID = calendar }
        let guestCopy = event(3, "dad@x.io") { $0.sourceType = .google; $0.recurringEventID = "weekly"; $0.sourceID = UUID() }
        let other = event(4) { $0.sourceType = .google; $0.recurringEventID = "monthly"; $0.sourceID = calendar }
        let oneOff = event(5) { $0.sourceID = calendar }
        let all = [mine, next, guestCopy, other, oneOff]

        #expect(CalendarRules.repeats(mine))
        #expect(CalendarRules.series(of: mine, in: all).map(\.id) == [mine.id, next.id])
    }

    @Test func anEventThatDoesntRepeatIsItsOwnSeries() {
        let oneOff = event(1)
        let appOnly = event(2) { $0.recurringEventID = "weekly"; $0.sourceType = .manual }
        #expect(!CalendarRules.repeats(oneOff))
        #expect(!CalendarRules.repeats(appOnly))
        #expect(CalendarRules.series(of: appOnly, in: [oneOff, appOnly]).map(\.id) == [appOnly.id])
    }
}

@Suite struct Hiding {
    private let jenny = Member(email: "jenny@x.io", name: "Jenny Mason", role: .parent, color: "#db2777")
    private let dad = Member(email: "dad@x.io", name: "Andrew Mason", role: .owner, color: "#2563eb")
    private let seb = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#16a34a")

    private func snapshot(_ events: [CalEvent], hides: [EventHide]) -> CalendarSnapshot {
        var s = CalendarSnapshot()
        s.members = [jenny, dad, seb]
        s.events = events
        s.hides = hides
        return s
    }

    private func walk(_ n: Int, _ member: String = "jenny@x.io", _ more: (inout CalEvent) -> Void = { _ in }) -> CalEvent {
        event(n, member) {
            $0.sourceType = .google
            $0.recurringEventID = "walks"
            $0.googleEventID = "walks_\(n)"
            more(&$0)
        }
    }

    private func shown(_ s: CalendarSnapshot, me: String? = "dad@x.io") -> [UUID] {
        Board.build(s, me: me, in: pacific).events(on: day, showHidden: false).map(\.id).sorted { $0.uuidString < $1.uuidString }
    }

    @Test func hidingOneEventLeavesTheRestOfItsSeries() {
        let s = snapshot([walk(1), walk(2)], hides: [EventHide(scope: .event, target: "walks_1", title: "Walk")])
        #expect(shown(s) == [id(2)])
        // Asked for, it's back, marked as the member's own doing.
        let board = Board.build(s, me: "dad@x.io", in: pacific)
        #expect(board.events(on: day, showHidden: true).count == 2)
        #expect(board.item(id(1))?.hiddenByMe == true)
        #expect(board.item(id(2))?.hiddenByMe == false)
    }

    @Test func hidingASeriesHidesEveryOccurrence() {
        let other = event(3, "jenny@x.io") { $0.sourceType = .google; $0.recurringEventID = "pilates" }
        let s = snapshot([walk(1), walk(2), other], hides: [EventHide(scope: .series, target: "walks", title: "Walk")])
        #expect(shown(s) == [id(3)])
    }

    @Test func anEventWithNoGoogleIdIsHiddenByItsRow() {
        let practice = event(1) { $0.sourceType = .teamsnap }
        #expect(CalendarRules.hideTarget(practice) == id(1).uuidString.lowercased())
        let s = snapshot([practice, event(2)], hides: [EventHide(scope: .event, target: CalendarRules.hideTarget(practice), title: "Practice")])
        #expect(shown(s) == [id(2)])
    }

    @Test func aHiddenSeriesShowsWhereTheMemberIsInvolved() {
        // Going along to one, driving to another, and one moved onto their
        // own calendar: each shows; the plain one stays hidden.
        var s = snapshot(
            [walk(1), walk(2), walk(3, "seb@x.io") { $0.location = "Park" }, walk(4, "dad@x.io")],
            hides: [EventHide(scope: .series, target: "walks", title: "Walk")]
        )
        s.going[id(2)] = ["dad@x.io"]
        s.duties[id(3)] = [.pickup: .parent("dad@x.io")]
        #expect(shown(s) == [id(2), id(3), id(4)])
        // On Jenny's phone it's her own two that show, not the others' ones.
        #expect(shown(s, me: "jenny@x.io") == [id(1), id(2)])
    }

    @Test func hidingJustTheOneHoldsEvenWhenInvolved() {
        var s = snapshot([walk(1)], hides: [EventHide(scope: .event, target: "walks_1", title: "Walk")])
        s.going[id(1)] = ["dad@x.io"]
        #expect(shown(s).isEmpty)
    }

    @Test func aSharedEventIsHiddenWhicheverCopyOwnsIt() {
        // The same Google event on two calendars is one event, hidden once.
        let hers = event(1, "jenny@x.io") { $0.sourceType = .google; $0.externalID = "google:dinner" }
        let sebs = event(2, "seb@x.io") { $0.sourceType = .google; $0.externalID = "google:dinner" }
        let s = snapshot([hers, sebs], hides: [EventHide(scope: .event, target: "dinner", title: "Dinner")])
        #expect(shown(s).isEmpty)
    }

    @Test func driveBlocksGoWithTheirEvent() {
        let lesson = walk(1, "seb@x.io") { $0.location = "Pool" }
        let drive = event(2, "jenny@x.io", from: 8 * 60, to: 9 * 60) {
            $0.driveSourceEventID = id(1)
            $0.driveDuty = .dropoff
        }
        var s = snapshot([lesson, drive], hides: [EventHide(scope: .series, target: "walks", title: "Lesson")])
        s.duties[id(1)] = [.dropoff: .parent("jenny@x.io")]
        #expect(shown(s).isEmpty)
        // Jenny is the one driving, so on her phone the same hide gives way.
        #expect(shown(s, me: "jenny@x.io") == [id(1), id(2)])
    }

    @Test func whatALongPressOffers() {
        let ownWalk = walk(3, "dad@x.io")
        let drive = event(4, "dad@x.io") { $0.driveSourceEventID = id(1) }
        let declined = event(5, "seb@x.io") { $0.ownerNotGoing = true }
        let board = Board.build(snapshot([walk(1), event(2, "jenny@x.io"), ownWalk, drive, declined], hides: []), me: "dad@x.io", in: pacific)
        func item(_ n: Int) -> EventItem { board.item(id(n))! }
        #expect(board.canHide(item(1)) && board.canHideSeries(item(1)))
        #expect(board.canHide(item(2)) && !board.canHideSeries(item(2))) // doesn't repeat
        #expect(board.canHide(item(3)) && !board.canHideSeries(item(3))) // their own: one at a time
        #expect(!board.canHide(item(4))) // a drive goes with its event
        #expect(!board.canHide(item(5))) // already out of sight
    }

    @Test func aHiddenEventStillConflicts() {
        let s = snapshot(
            [event(1, "seb@x.io"), event(2, "seb@x.io")],
            hides: [EventHide(scope: .event, target: CalendarRules.hideTarget(event(1, "seb@x.io")), title: "Event 1")]
        )
        #expect(Board.build(s, me: "dad@x.io", in: pacific).item(id(2))?.conflict == true)
    }

    @Test func aCopySavedBeforeHidingStillOpens() throws {
        var saved = CalendarSnapshot()
        saved.events = [event(1)]
        saved.going[id(1)] = ["dad@x.io"]
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as! [String: Any]
        old["hides"] = nil
        let snapshot = try JSONDecoder().decode(CalendarSnapshot.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(snapshot.hides.isEmpty)
        #expect(snapshot.events.map(\.id) == [id(1)])
        #expect(snapshot.going[id(1)] == ["dad@x.io"])
    }

    @Test func aHideGoesToAndFromTheTable() throws {
        let hide = EventHide(
            id: id(9), scope: .series, target: "walks", title: "Walk", ownerEmail: "jenny@x.io",
            start: day.at(minutes: 9 * 60, in: pacific), rrule: "FREQ=WEEKLY"
        )
        let row = try JSONSerialization.jsonObject(with: JSONEncoder().encode(hide)) as! [String: Any]
        #expect(Set(row.keys) == ["id", "scope", "target", "title", "owner_email", "start_time", "rrule"])
        #expect(row["scope"] as? String == "series")
        #expect(try JSONDecoder().decode(EventHide.self, from: JSONEncoder().encode(hide)) == hide)
    }
}

@Suite struct TheWidget {
    private let jenny = Member(email: "jenny@x.io", name: "Jenny Mason", role: .parent, color: "#db2777")
    private let seb = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#16a34a")
    private let oscar = Member(email: "oscar@x.io", name: "Oscar Mason", role: .kid, color: "#d97706")

    @Test func peopleFollowThisPhonesOrderAndHiding() {
        let all = [jenny, seb, oscar]
        #expect(CalendarShared.shown(all, order: [], hidden: []).map(\.email) == ["jenny@x.io", "seb@x.io", "oscar@x.io"])
        #expect(CalendarShared.shown(all, order: ["oscar@x.io"], hidden: ["seb@x.io"]).map(\.email) == ["oscar@x.io", "jenny@x.io"])
    }

    @Test func theHoursInViewStartAnHourBeforeNow() {
        var snapshot = CalendarSnapshot()
        snapshot.members = [jenny, seb]
        snapshot.events = [event(1, "seb@x.io", from: 16 * 60, to: 17 * 60), event(2, "jenny@x.io", from: 12 * 60, to: 13 * 60)]
        func model(_ minutes: Int) -> TodayWidgetModel {
            TodayWidgetModel(snapshot: snapshot, me: "seb@x.io", photos: [:], now: day.at(minutes: minutes, in: pacific), in: pacific)
        }
        #expect(model(15 * 60 + 20).firstHour == 14)
        #expect(model(20).firstHour == 0) // not before midnight
        #expect(model(23 * 60).firstHour == 16) // nor past it
        #expect(model(15 * 60).layout.columns.map(\.member.email) == ["seb@x.io", "jenny@x.io"])
    }
}

@Suite struct Places {
    @Test func aPlaceIsItsNameOverTheRest() {
        let school = CalendarRules.placeParts("Crowden School, 1475 Rose St, Berkeley, CA 94702, USA")
        #expect(school.name == "Crowden School")
        #expect(school.rest == "1475 Rose St, Berkeley, CA 94702, USA")
        // A bare address leads with its street.
        #expect(CalendarRules.placeParts("2909 Avalon Ave, Berkeley").name == "2909 Avalon Ave")
        #expect(CalendarRules.placeParts("Hertz Hall").rest == nil)
        // Google's own events can break an address over lines.
        #expect(CalendarRules.placeParts("Field 3\n100 Park Rd").rest == "100 Park Rd")
    }

    @Test func recentPlacesAreEachOnceNearestFirst() {
        let now = day.at(minutes: 12 * 60, in: pacific)
        func at(_ n: Int, _ offset: Int, _ place: String?, _ more: (inout CalEvent) -> Void = { _ in }) -> CalEvent {
            event(n) {
                $0.start = now.addingTimeInterval(Double(offset) * 86_400)
                $0.location = place
                more(&$0)
            }
        }
        let places = CalendarRules.recentPlaces([
            at(1, -20, "Pool"),
            at(2, -3, "School"),
            at(3, 1, "Field"),
            at(4, 9, "school"),
            at(5, -1, nil),
            at(6, 0, "  "),
            at(7, 0, "Garage") { $0.driveSourceEventID = id(3) },
            at(8, 0, "Gone") { $0.dismissed = true },
            at(9, 0, "Click to join meeting: https://app.example.com/schedule.php?owner=1"),
            at(10, 0, "TBD"),
        ], now: now)
        // The school once, as the nearer event spells it; no drive blocks,
        // dismissed events, blanks, links or placeholders.
        #expect(places == ["Field", "School", "Pool"])
        #expect(CalendarRules.recentPlaces([at(1, 0, "A"), at(2, 1, "B")], now: now, limit: 1) == ["A"])
    }

    // The same cases as the website's scripts/verify-calendar-place.mts.
    @Test func aLinkInTheLocationIsNotThePlace() {
        #expect(CalendarRules.placeText("Crowden School, 1475 Rose St") == "Crowden School, 1475 Rose St")
        #expect(CalendarRules.placeText("https://us02web.zoom.us/j/8123?pwd=abc") == nil)
        #expect(CalendarRules.placeText("Click to join meeting: https://book.example.com/m/42") == nil)
        #expect(CalendarRules.placeText("Zoom Meeting - https://zoom.us/j/1") == nil)
        #expect(CalendarRules.placeText("Room 4, Crowden School — https://zoom.us/j/1") == "Room 4, Crowden School")
        #expect(CalendarRules.placeText("Room 4, zoom.us/j/123") == "Room 4")
        #expect(CalendarRules.placeText("St. Mary's Hall\n2501 Grove St") == "St. Mary's Hall\n2501 Grove St")
        #expect(CalendarRules.placeText("  ") == nil)
        #expect(CalendarRules.placeText(nil) == nil)

        #expect(CalendarRules.isPlace("Field 3"))
        #expect(CalendarRules.isPlace("Room 4 https://zoom.us/j/1"))
        for nowhere in ["TBD", "n/a", "Zoom", "Online", "Phone call", "https://meet.google.com/abc-defg-hij"] {
            #expect(!CalendarRules.isPlace(nowhere), "\(nowhere)")
        }
        #expect(!CalendarRules.isPlace(nil))
    }

    @Test func anEventOnACallNeedsNoDrive() {
        let zoom = "https://zoom.us/j/1"
        #expect(CalendarRules.isRemote(location: zoom, joinURL: zoom))
        // The link was in the notes.
        #expect(CalendarRules.isRemote(location: nil, joinURL: zoom))
        #expect(CalendarRules.isRemote(location: "TBD", joinURL: zoom))
        #expect(CalendarRules.isRemote(location: "Zoom", joinURL: nil))
        // In person, with a remote option.
        #expect(!CalendarRules.isRemote(location: "Crowden School", joinURL: zoom))
        #expect(!CalendarRules.isRemote(location: "TBD", joinURL: nil))
        #expect(!CalendarRules.isRemote(location: nil, joinURL: nil))
    }

    @Test func aJoinLinkIsCalledByItsService() {
        #expect(CalendarRules.joinName("https://us02web.zoom.us/j/8123") == "Zoom")
        #expect(CalendarRules.joinName("https://meet.google.com/abc-defg-hij") == "Google Meet")
        #expect(CalendarRules.joinName("https://teams.microsoft.com/l/meetup-join/19%3a") == "Microsoft Teams")
        #expect(CalendarRules.joinName("https://teams.live.com/meet/9334") == "Microsoft Teams")
        #expect(CalendarRules.joinName("https://acme.webex.com/meet/bob") == "Webex")
        #expect(CalendarRules.joinName("https://facetime.apple.com/join#v=1") == "FaceTime")
        #expect(CalendarRules.joinName("https://www.book.example.com/m/42") == "book.example.com")
        #expect(CalendarRules.joinName("https://notzoom.us/j/1") == "notzoom.us")
        #expect(CalendarRules.joinName("https://app.acuityscheduling.com/schedule.php?owner=1&action=zoom&uniqueID=c4") == "Zoom")
        #expect(CalendarRules.joinName("https://app.acuityscheduling.com/schedule.php?owner=1&action=appt") == "app.acuityscheduling.com")
    }

    @Test func aCompactViewSaysThePlaceOrTheCall() {
        let zoom = "https://zoom.us/j/1"
        func line(_ location: String?, _ joinURL: String?) -> String? {
            CalendarRules.whereLine(event(1) { $0.location = location; $0.joinURL = joinURL }).map { "\($0.call ? "call" : "place"): \($0.text)" }
        }
        #expect(line("Field 3", nil) == "place: Field 3")
        #expect(line(zoom, zoom) == "call: Zoom")
        #expect(line("Room 4 " + zoom, zoom) == "place: Room 4")
        #expect(line(nil, "https://meet.google.com/abc") == "call: Google Meet")
        #expect(line("TBD", nil) == "place: TBD")
        #expect(line("Zoom", nil) == "call: Zoom")
        #expect(line(nil, nil) == nil)
    }

    @Test func typingNarrowsThem() {
        let places = ["Crowden School, 1475 Rose St", "Temescal Pool", "Park Day School"]
        #expect(CalendarRules.matching(places, " school ") == ["Crowden School, 1475 Rose St", "Park Day School"])
        #expect(CalendarRules.matching(places, "rose") == ["Crowden School, 1475 Rose St"])
        #expect(CalendarRules.matching(places, "") == places)
    }
}

// People from outside the family: src/lib/calendar/guest-list.ts, and the
// same cases in scripts/verify-calendar-guests.mts.
@Suite struct OutsideGuests {
    private let family: Set<String> = ["andrew@x.io", "jenny@x.io", "seb@x.io"]

    private func guest(_ email: String, _ answer: String = "needsAction", _ name: String? = nil) -> GoogleGuest {
        GoogleGuest(email: email, responseStatus: answer, displayName: name)
    }

    @Test func addresses() {
        #expect(CalendarRules.isEmail("grandma@example.com"))
        #expect(CalendarRules.isEmail(" coach.b@club.org "))
        for no in ["grandma", "grandma@", "@example.com", "Jo <jo@example.com>", "a@b", "a b@c.com", ""] {
            #expect(!CalendarRules.isEmail(no), "\(no)")
        }
        #expect(CalendarRules.isCalendarAddress("c_1@resource.calendar.google.com"))
        #expect(!CalendarRules.isCalendarAddress("grandma@example.com"))
    }

    @Test func whichEventsAreTheFamilysOwn() {
        func ours(_ type: SourceType, _ organizer: String?) -> Bool {
            CalendarRules.familyOrganized(event(1) { $0.sourceType = type; $0.organizerEmail = organizer }, family: family)
        }
        #expect(ours(.google, nil))
        #expect(ours(.google, "jenny@x.io"))
        #expect(ours(.google, "fam@group.calendar.google.com"))
        #expect(!ours(.google, "boss@work.com"))
        #expect(ours(.teamsnap, nil))
        #expect(ours(.ics, nil))
        #expect(!ours(.manual, nil))
        #expect(!CalendarRules.familyOrganized(event(1) { $0.sourceType = .google; $0.driveSourceEventID = id(2) }, family: family))
    }

    @Test func someoneElsesInviteTakesMoreWhenItsOrganizerLetsGuestsInvite() {
        func invites(_ type: SourceType, _ organizer: String?, allowed: Bool = true) -> Bool {
            CalendarRules.invitesOutsiders(event(1) {
                $0.sourceType = type
                $0.organizerEmail = organizer
                $0.guestsCanInvite = allowed
            }, family: family)
        }
        #expect(invites(.google, "boss@work.com"))
        #expect(!invites(.google, "boss@work.com", allowed: false))
        #expect(invites(.google, "jenny@x.io", allowed: false)) // the family's own, whatever Google says
        #expect(invites(.teamsnap, nil))
        #expect(!invites(.manual, nil))
        #expect(!CalendarRules.invitesOutsiders(event(1) { $0.sourceType = .google; $0.organizerEmail = "boss@work.com"; $0.driveSourceEventID = id(2) }, family: family))
    }

    @Test func someoneElsesOrganizerComesFirst() {
        var e = event(1) {
            $0.sourceType = .google
            $0.organizerEmail = "vera@tabletop.com"
            $0.guests = [
                guest("vera@tabletop.com", "accepted"), guest("andrew@x.io", "accepted"),
                guest("chenvid@gmail.com"), guest("nabeelo@gmail.com"),
            ]
        }
        #expect(CalendarRules.outsideGuests(e, family: family).map(\.email) == ["vera@tabletop.com", "chenvid@gmail.com", "nabeelo@gmail.com"])
        #expect(CalendarRules.outsideOrganizer(e, family: family)?.responseStatus == "accepted")
        // Not on the guest list: made from the address, still first.
        e.guests = [guest("chenvid@gmail.com")]
        #expect(CalendarRules.outsideGuests(e, family: family).map(\.email) == ["vera@tabletop.com", "chenvid@gmail.com"])
        #expect(CalendarRules.outsideOrganizer(e, family: family)?.name == "Vera")
        // Still no mark on the grid: it's not the family's event.
        #expect(CalendarRules.guestMark(e, family: family) == nil)
        // The family's own events never have one.
        e.organizerEmail = "jenny@x.io"
        #expect(CalendarRules.outsideOrganizer(e, family: family) == nil)
        #expect(CalendarRules.outsideGuests(e, family: family).map(\.email) == ["chenvid@gmail.com"])
    }

    @Test func whetherGuestsCanInviteReadsAsTheWebsiteKeepsIt() throws {
        let base = #"{"id":"00000000-0000-0000-0000-000000000001","member_email":"andrew@x.io","title":"Lunch","start_time":"2026-11-30T20:00:00Z","source_type":"google""#
        let unsaid = try JSONDecoder().decode(CalEvent.self, from: Data((base + "}").utf8))
        #expect(unsaid.guestsCanInvite)
        let no = try JSONDecoder().decode(CalEvent.self, from: Data((base + #","guests_can_invite":false}"#).utf8))
        #expect(!no.guestsCanInvite)
        #expect(CalEvent.columns.contains("guests_can_invite"))
    }

    @Test func theFamilyRoomsAndOrganizerArentGuests() {
        let e = event(1) {
            $0.sourceType = .google
            $0.organizerEmail = "andrew@x.io"
            $0.guests = [
                guest("Andrew@x.io", "accepted"), guest("jenny@x.io", "accepted"),
                guest("grandma@example.com", "accepted", "Grandma"), guest("room@resource.calendar.google.com"),
                guest("coach@club.org", "declined"),
            ]
        }
        #expect(CalendarRules.outsideGuests(e, family: family).map(\.email) == ["grandma@example.com", "coach@club.org"])
        let mark = CalendarRules.guestMark(e, family: family)
        #expect(mark?.count == 1)
        #expect(mark?.allDeclined == false)
        #expect(CalendarRules.guestSummary(CalendarRules.outsideGuests(e, family: family)) == "Grandma (yes), Coach (no)")
    }

    @Test func theMarkFadesWhenEveryoneSaysNoAndIsntOnOthersEvents() {
        var e = event(1) { $0.sourceType = .google; $0.guests = [guest("coach@club.org", "declined")] }
        #expect(CalendarRules.guestMark(e, family: family)?.allDeclined == true)
        e.organizerEmail = "boss@work.com"
        #expect(CalendarRules.guestMark(e, family: family) == nil)
        e.organizerEmail = nil
        e.guests = [guest("jenny@x.io", "accepted")]
        #expect(CalendarRules.guestMark(e, family: family) == nil)
    }

    @Test func pastGuestsNearestFirstOnceEach() {
        let now = day.at(minutes: 12 * 60, in: pacific)
        let near = event(1) { $0.sourceType = .google; $0.guests = [guest("grandma@example.com")] }
        let far = event(2) {
            $0.sourceType = .google
            $0.start = $0.start.addingTimeInterval(-30 * 86_400)
            $0.guests = [guest("grandma@example.com", "accepted", "Grandma"), guest("coach@club.org")]
        }
        let others = event(3) { $0.sourceType = .google; $0.organizerEmail = "boss@work.com"; $0.guests = [guest("boss2@work.com")] }
        let past = CalendarRules.pastGuests([far, near, others], family: family, now: now)
        #expect(past.map(\.email) == ["grandma@example.com", "coach@club.org"])
        #expect(past.first?.displayName == "Grandma")
    }

    @Test func aGuestsNameFromTheirEmail() {
        #expect(guest("grandma.mason@example.com").name == "Grandma Mason")
        #expect(guest("x@y.com", "needsAction", "Coach B").initials == "CB")
        #expect(guest("jo_lee@y.com").firstName == "Jo")
    }

    @Test func savingMergesAsTheWebsiteDoes() {
        let current = [guest("jenny@x.io", "accepted"), guest("Coach@club.org", "tentative")]
        let added = CalendarRules.mergedGuests(current, adding: [guest(" Grandma@Example.com ", "accepted", "Grandma")], removing: [])
        #expect(added?.map(\.email) == ["jenny@x.io", "Coach@club.org", "grandma@example.com"])
        #expect(added?.last?.responseStatus == "needsAction")
        #expect(CalendarRules.mergedGuests(current, adding: [guest("coach@club.org")], removing: [])?.count == 2)
        #expect(CalendarRules.mergedGuests(current, adding: [], removing: ["COACH@club.org"])?.map(\.email) == ["jenny@x.io"])
        #expect(CalendarRules.mergedGuests([guest("a@b.co")], adding: [], removing: ["a@b.co"]) == nil)
    }

    @Test func aReadUnderTheCardKeepsWhoWasInvitedThere() {
        let base = CardDraft(event: EventDraft(title: "Dinner", memberEmail: "andrew@x.io", start: Date(), end: Date()), guests: [guest("a@b.co")])
        var mine = base
        mine.guests = [guest("c@d.co")]
        var fresh = base
        fresh.guests = [guest("a@b.co", "accepted"), guest("e@f.co")]
        #expect(mine.rebased(from: base, onto: fresh).guests.map(\.email) == ["e@f.co", "c@d.co"])
    }
}

// Drop-off and pick-up that repeat every week (WeeklyDuties.swift); the
// website's side is src/lib/calendar/duty-weekly.ts.
@Suite struct WeeklyDrives {
    private let jenny = Member(email: "jenny@x.io", name: "Jenny Mason", role: .parent, color: "#db2777")
    private let seb = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#16a34a")

    /// Day n of a weekly "School" series, n weeks after Wednesday the 18th.
    private func school(_ n: Int, week: Int = 0, series: String = "school", member: String = "seb@x.io") -> CalEvent {
        event(n, member, from: 8 * 60, to: 15 * 60) {
            $0.title = "School"
            $0.location = "Crowden School"
            $0.recurringEventID = series
            $0.start = $0.start.addingTimeInterval(Double(week) * 7 * 86_400)
            $0.end = $0.end?.addingTimeInterval(Double(week) * 7 * 86_400)
        }
    }

    private func wednesdays(_ state: DutyState, duty: DutyKind = .dropoff, series: String = "school") -> WeeklyDuty {
        WeeklyDuty(seriesID: series, memberEmail: "seb@x.io", weekday: 3, duty: duty, state: state)
    }

    @Test func weekdaysAreAtHomeMondayFirst() {
        #expect(WeeklyDuties.weekday(of: day.at(minutes: 8 * 60, in: pacific)) == 3) // Wednesday
        // 11:30pm Sunday in California is Monday in UTC; it's still Sunday.
        let sunday = Day(year: 2026, month: 11, day: 22).at(minutes: 23 * 60 + 30, in: pacific)
        #expect(WeeklyDuties.weekday(of: sunday) == 7)
        #expect(WeeklyDuties.name(1) == "Monday")
        #expect(WeeklyDuties.name(7) == "Sunday")
    }

    @Test func aDayWithoutItsOwnFollowsTheWeeklyChoice() {
        let events = [school(1), school(2, week: 1), school(3, week: 2)]
        let own: [UUID: [DutyKind: DutyState]] = [id(2): [.dropoff: .caregiver("Marina")]]
        let shown = WeeklyDuties.shown(own, events: events, weekly: [wednesdays(.parent("jenny@x.io"))])
        #expect(shown[id(1)]?[.dropoff] == .parent("jenny@x.io"))
        #expect(shown[id(2)]?[.dropoff] == .caregiver("Marina")) // its own wins
        #expect(shown[id(3)]?[.dropoff] == .parent("jenny@x.io"))
        #expect(shown[id(1)]?[.pickup] == nil)
    }

    @Test func onlyItsSeriesItsKidAndItsWeekday() {
        let other = school(1, series: "piano")
        let thursday = event(2, "seb@x.io", from: (24 + 8) * 60, to: (24 + 15) * 60) { $0.recurringEventID = "school" }
        let sister = school(3, member: "oscar@x.io")
        let oneOff = event(4, "seb@x.io", from: 8 * 60, to: 15 * 60)
        let weekly = [wednesdays(.parent("jenny@x.io"))]
        for e in [other, thursday, sister, oneOff] {
            #expect(WeeklyDuties.choices(for: e, in: weekly).isEmpty)
        }
        #expect(WeeklyDuties.choices(for: school(5), in: weekly) == [.dropoff: .parent("jenny@x.io")])
    }

    @Test func standing() {
        let jen = DutyState.parent("jenny@x.io")
        #expect(WeeklyDuties.standing(shown: jen, weekly: jen, repeats: false) == .none)
        #expect(WeeklyDuties.standing(shown: jen, weekly: nil, repeats: true) == .unset)
        #expect(WeeklyDuties.standing(shown: jen, weekly: jen, repeats: true) == .following)
        #expect(WeeklyDuties.standing(shown: .notNeeded, weekly: jen, repeats: true) == .differs(weekly: jen))
        #expect(WeeklyDuties.standing(shown: nil, weekly: jen, repeats: true) == .differs(weekly: jen))
    }

    @Test func makingOneFollowsTheDayItWasMadeFromAndLeavesHandSetDays() {
        let events = [school(1), school(2, week: 1), school(3, week: 2)]
        let jen = DutyState.parent("jenny@x.io")
        // Week 1 was following Jenny; week 2 was set to Marina by hand; the
        // first day is where Dad is now picked.
        let own: [UUID: [DutyKind: DutyState]] = [
            id(1): [.dropoff: .parent("dad@x.io")], id(2): [.dropoff: jen], id(3): [.dropoff: .caregiver("Marina")],
        ]
        let after = WeeklyDuties.following(own, events: events, from: events[0], duty: .dropoff, old: jen, made: true)
        let weekly = WeeklyDuties.setting([wednesdays(jen)], for: events[0], duty: .dropoff, to: .parent("dad@x.io"))
        #expect(weekly == [wednesdays(.parent("dad@x.io"))])
        let shown = WeeklyDuties.shown(after, events: events, weekly: weekly)
        #expect(shown[id(1)]?[.dropoff] == .parent("dad@x.io"))
        #expect(shown[id(2)]?[.dropoff] == .parent("dad@x.io"))
        #expect(shown[id(3)]?[.dropoff] == .caregiver("Marina"))
    }

    @Test func stoppingLeavesHandSetDaysAndClearsTheRest() {
        let events = [school(1), school(2, week: 1)]
        let jen = DutyState.parent("jenny@x.io")
        let own: [UUID: [DutyKind: DutyState]] = [id(1): [.dropoff: jen], id(2): [.dropoff: .notNeeded]]
        let after = WeeklyDuties.following(own, events: events, from: events[0], duty: .dropoff, old: jen, made: false)
        let weekly = WeeklyDuties.setting([wednesdays(jen), wednesdays(jen, duty: .pickup)], for: events[0], duty: .dropoff, to: nil)
        #expect(weekly == [wednesdays(jen, duty: .pickup)])
        let shown = WeeklyDuties.shown(after, events: events, weekly: weekly)
        #expect(shown[id(1)]?[.dropoff] == nil)
        #expect(shown[id(2)]?[.dropoff] == .notNeeded)
    }

    @Test func theBoardShowsTheWeeklyChoiceOnDaysWithoutARow() {
        var s = CalendarSnapshot()
        s.members = [jenny, seb]
        s.events = [school(1), school(2, week: 3)]
        s.logistics = Logistics(homeAddress: "2909 Avalon Ave, Berkeley", bufferMinutes: 5)
        s.weekly = [wednesdays(.parent("jenny@x.io"))]
        let board = Board.build(s, in: pacific)
        #expect(board.item(id(2))?.duties?[.dropoff] == .person(initial: "J", color: "#db2777"))
        #expect(board.item(id(2))?.duties?[.pickup] == .unset)
    }
}

// School (School.swift): set up once, changed a day at a time; the website's
// side is src/lib/calendar/school-days.ts.
@Suite struct SchoolRules {
    private let andrew = Member(email: "andrew@x.io", name: "Andrew Mason", role: .owner, color: "#2563eb")
    private let jenny = Member(email: "jenny@x.io", name: "Jenny Mason", role: .parent, color: "#db2777")
    private let oscar = Member(email: "oscar@x.io", name: "Oscar Mason", role: .kid, color: "#ea580c")
    private let seb = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#16a34a")
    private let schoolID = id(900)

    /// Mon–Fri 8–3; Andrew drops off Tuesdays and Thursdays, Jenny the rest.
    private var school: School {
        var s = School(id: schoolID)
        s.kids = ["oscar@x.io", "seb@x.io"]
        s.location = "Crowden School"
        for weekday in 1...5 {
            s.hours[weekday] = .usual
            s.plan[weekday] = [
                .dropoff: [2, 4].contains(weekday) ? .parent("andrew@x.io") : .parent("jenny@x.io"),
                .pickup: .parent("jenny@x.io"),
            ]
        }
        s.lastDay = Day(year: 2027, month: 6, day: 10)
        s.daysOff = [SchoolDayOff(first: Day(year: 2026, month: 12, day: 21), last: Day(year: 2027, month: 1, day: 1), label: "Winter break")]
        return s
    }

    /// A kid's hidden school day on Wednesday the 18th, 8 to 3.
    private func schoolDay(_ n: Int, _ kid: String, from: Int = 8 * 60, to: Int = 15 * 60) -> CalEvent {
        event(n, kid, from: from, to: to) {
            $0.title = "School"
            $0.schoolID = schoolID
            $0.schoolDay = day.description
        }
    }

    @Test func weekdaysRunMondayToSunday() {
        #expect(Day(year: 2026, month: 11, day: 30).weekday == 1)
        #expect(day.weekday == 3)
        #expect(Day(year: 2026, month: 12, day: 6).weekday == 7)
    }

    @Test func schoolDaysAreInTheYearOnWeekdaysWithHoursAndNotOff() {
        #expect(school.hours(on: day) == .usual)
        #expect(school.hours(on: Day(year: 2026, month: 11, day: 21)) == nil) // Saturday
        let breakDay = Day(year: 2026, month: 12, day: 22)
        #expect(school.hours(on: breakDay) == nil)
        #expect(school.isDayOff(breakDay))
        #expect(!school.isDayOff(Day(year: 2026, month: 12, day: 26))) // Saturday in the break: no school anyway
        #expect(school.hours(on: Day(year: 2027, month: 6, day: 14)) == nil) // after the last day
        #expect(!school.isDayOff(Day(year: 2027, month: 6, day: 14)))
    }

    @Test func takingOneDayOutOfABreakSplitsIt() {
        let split = school.removingDayOff(Day(year: 2026, month: 12, day: 23), in: pacific)
        #expect(split.map(\.first.description) == ["2026-12-21", "2026-12-24"])
        #expect(split.map(\.last.description) == ["2026-12-22", "2027-01-01"])
        #expect(split.allSatisfy { $0.label == "Winter break" })
        // A day already off isn't added twice; a new one is, in order.
        #expect(school.addingDayOff(Day(year: 2026, month: 12, day: 22)).count == 1)
        let added = school.addingDayOff(Day(year: 2026, month: 11, day: 27))
        #expect(added.map(\.first.description) == ["2026-11-27", "2026-12-21"])
    }

    @Test func aDayShowsThePlanUntilAKidDiffers() {
        let events = [schoolDay(1, "oscar@x.io"), schoolDay(2, "seb@x.io")]
        let plain = Schools.day(day, schools: [school], events: events, duties: [:], calendar: pacific)
        #expect(plain?.kids.map(\.dropoff) == [.parent("jenny@x.io"), .parent("jenny@x.io")])
        #expect(plain?.joined(.dropoff) == true)
        #expect(plain?.differs == false)

        // Oscar's dentist: Jenny gets him at 1.
        let early = [schoolDay(1, "oscar@x.io", to: 13 * 60), schoolDay(2, "seb@x.io")]
        let own: [UUID: [DutyKind: DutyState]] = [id(1): [.pickup: .parent("jenny@x.io")], id(2): [.pickup: .parent("andrew@x.io")]]
        let dentist = Schools.day(day, schools: [school], events: early, duties: own, calendar: pacific)
        #expect(dentist?.kids.map(\.pickupTime) == [13 * 60, 15 * 60])
        #expect(dentist?.joined(.pickup) == false)
        #expect(dentist?.joined(.dropoff) == true)
        #expect(dentist?.differs == true)
    }

    @Test func aDayOffHasNoKids() {
        let off = Schools.day(Day(year: 2026, month: 12, day: 22), schools: [school], events: [], duties: [:], calendar: pacific)
        #expect(off?.off == true)
        #expect(off?.kids.isEmpty == true)
        #expect(Schools.day(Day(year: 2026, month: 11, day: 21), schools: [school], events: [], duties: [:]) == nil)
    }

    @Test func schoolDaysWithoutARowShowThePlan() {
        let events = [schoolDay(1, "oscar@x.io"), event(3, "oscar@x.io")]
        let shown = Schools.shown([id(3): [.dropoff: .notNeeded]], events: events, schools: [school])
        #expect(shown[id(1)]?[.dropoff] == .parent("jenny@x.io"))
        #expect(shown[id(1)]?[.pickup] == .parent("jenny@x.io"))
        #expect(shown[id(3)]?[.dropoff] == .notNeeded)
        let own = Schools.shown([id(1): [.dropoff: .caregiver("Marina")]], events: events, schools: [school])
        #expect(own[id(1)]?[.dropoff] == .caregiver("Marina"))
    }

    @Test func theFirstSchoolComesFromTheKidsSchoolSeries() {
        let now = day.at(minutes: 6 * 60, in: pacific)
        let events = [
            event(1, "oscar@x.io", from: 8 * 60, to: 15 * 60) { $0.title = "School"; $0.recurringEventID = "osc"; $0.location = "Crowden" },
            event(2, "seb@x.io", from: 8 * 60, to: 15 * 60) { $0.title = "School"; $0.recurringEventID = "seb" },
            event(3, "seb@x.io") { $0.title = "Piano"; $0.recurringEventID = "piano" },
        ]
        let weekly = [
            WeeklyDuty(seriesID: "osc", memberEmail: "oscar@x.io", weekday: 3, duty: .dropoff, state: .parent("andrew@x.io")),
            WeeklyDuty(seriesID: "seb", memberEmail: "seb@x.io", weekday: 3, duty: .dropoff, state: .parent("jenny@x.io")),
            WeeklyDuty(seriesID: "seb", memberEmail: "seb@x.io", weekday: 3, duty: .pickup, state: .notNeeded),
        ]
        let (seed, retire) = Schools.seed(events: events, weekly: weekly, members: [andrew, jenny, oscar, seb], now: now, calendar: pacific)
        #expect(Set(retire) == ["osc", "seb"])
        #expect(seed.kids == ["oscar@x.io", "seb@x.io"])
        #expect(seed.location == "Crowden")
        #expect(seed.hours[3] == .usual)
        #expect(seed.plan[3]?[.dropoff] == .parent("andrew@x.io")) // the first kid's wins
        #expect(seed.plan[3]?[.pickup] == .notNeeded)

        let blank = Schools.seed(events: [], weekly: [], members: [andrew, oscar, seb], now: now)
        #expect(blank.retire.isEmpty)
        #expect(blank.school.kids == ["oscar@x.io", "seb@x.io"])
        #expect(blank.school.hours.keys.sorted() == [1, 2, 3, 4, 5])
    }

    @Test func schoolDaysAreLeftOffTheBoardButStillClash() {
        var snapshot = CalendarSnapshot()
        snapshot.members = [andrew, jenny, oscar]
        snapshot.schools = [school]
        snapshot.events = [
            schoolDay(1, "oscar@x.io"),
            event(2, "oscar@x.io", from: 13 * 60, to: 14 * 60) { $0.title = "Dentist" },
        ]
        let board = Board.build(snapshot, me: "andrew@x.io", in: pacific)
        #expect(board.events(on: day, showHidden: true).map(\.event.title) == ["Dentist"])
        #expect(board.conflictPairs.count == 1)
        #expect(board.item(id(1))?.event.isSchool == true)
    }

    @Test func aSchoolReadsAndWritesAsTheWebsiteKeepsIt() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000900","name":"School","location":"Crowden","member_emails":["Oscar@x.io"],
         "first_day":null,"last_day":"2027-06-10","hours":{"1":{"start":"08:00","end":"15:00"}},
         "plan":{"1":{"dropoff":{"assignee":"jenny@x.io","isNa":false,"caregiver":null}}},
         "days_off":[{"first":"2026-12-21","last":"2027-01-01","label":"Winter break"}]}
        """
        let s = try JSONDecoder().decode(School.self, from: Data(json.utf8))
        #expect(s.kids == ["oscar@x.io"])
        #expect(s.hours[1] == .usual)
        #expect(s.plan[1]?[.dropoff] == .parent("jenny@x.io"))
        #expect(s.lastDay == Day(year: 2027, month: 6, day: 10))
        #expect(s.daysOff.first?.label == "Winter break")
        let again = try JSONDecoder().decode(School.self, from: JSONEncoder().encode(s))
        #expect(again == s)
        let hours = s.body["hours"] as? [String: [String: String]]
        #expect(hours?["1"] == ["start": "08:00", "end": "15:00"])
    }

    @Test func aDayChangeSaysOnlyWhatChanged() {
        let change = SchoolDayChange(kids: ["oscar@x.io"], drivers: [.pickup: .state(.parent("jenny@x.io"))], times: [.pickup: .at(13 * 60)])
        let body = change.body
        #expect(body["kids"] as? [String] == ["oscar@x.io"])
        #expect(body["pickupTime"] as? String == "13:00")
        #expect((body["pickup"] as? [String: Any])?["assignee"] as? String == "jenny@x.io")
        #expect(body["dropoff"] == nil)
        #expect(SchoolDayChange(drivers: [.dropoff: .plan], times: [.dropoff: .plan]).body["dropoffTime"] as? String == "plan")
        #expect(SchoolDayChange(off: true).body["off"] as? Bool == true)
    }
}

@Suite struct SchoolDriveColour {
    @Test func aSchoolRunIsSchoolsColourNotAKids() {
        let kid = Member(email: "seb@x.io", name: "Sebastian Mason", role: .kid, color: "#ea580c")
        let parent = Member(email: "andrew@x.io", name: "Andrew Mason", role: .owner, color: "#2563eb")
        var snapshot = CalendarSnapshot()
        snapshot.members = [parent, kid]
        snapshot.events = [
            event(1, "seb@x.io", from: 8 * 60, to: 15 * 60) { $0.title = "Bentley"; $0.schoolID = id(900); $0.schoolDay = day.description },
            event(2, "andrew@x.io", from: 7 * 60 + 35, to: 8 * 60 + 15) { $0.driveSourceEventID = id(1); $0.driveDuty = .dropoff },
            event(3, "seb@x.io", from: 16 * 60, to: 17 * 60) { $0.title = "Piano"; $0.location = "Somewhere" },
            event(4, "andrew@x.io", from: 15 * 60 + 35, to: 16 * 60) { $0.driveSourceEventID = id(3); $0.driveDuty = .dropoff },
        ]
        let board = Board.build(snapshot, me: "andrew@x.io", in: pacific)
        #expect(board.item(id(2))?.color == CalendarRules.schoolColor)
        #expect(board.item(id(4))?.color == "#ea580c")
    }
}
