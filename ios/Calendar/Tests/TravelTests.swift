import Foundation
import Testing
@testable import FamilyCalendar

// Travel time (Shared/Travel.swift): the bands either side of events away
// from home, the drive straight between two close together, and the Tight
// conflicts.

private let pacific: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

private let andrew = "andrew@x.io"
private let jenny = "jenny@x.io"
private let oscar = "oscar@x.io"
private let today = Day(year: 2026, month: 12, day: 1)
private let now = today.at(minutes: 7 * 60, in: pacific)
private let home = "2909 Avalon Ave, Berkeley, CA"

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private func event(
    _ n: Int, _ from: Int, _ to: Int, at place: String?, drive: Int? = nil, by member: String = andrew,
    _ more: (inout CalEvent) -> Void = { _ in }
) -> CalEvent {
    var e = CalEvent(
        id: id(n), memberEmail: member, title: "Event \(n)", location: place,
        start: today.at(minutes: from, in: pacific), end: today.at(minutes: to, in: pacific), driveMinutes: drive
    )
    more(&e)
    return e
}

private func h(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

private func board(
    _ events: [CalEvent], going: [UUID: [String]] = [:], travel: [TravelOverride] = [], legs: [DriveLeg] = [],
    keeps: [ConflictKeep] = [], show: Bool = true
) -> Board {
    var s = CalendarSnapshot()
    s.members = [
        Member(email: jenny, name: "Jenny Mason", role: .parent, color: "#db2777"),
        Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb"),
        Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706"),
    ]
    s.events = events
    s.going = going
    s.logistics = Logistics(homeAddress: home)
    s.travel = travel
    s.legs = legs
    s.keeps = keeps
    s.showTravel = show
    return Board.build(s, me: andrew, in: pacific)
}

@Suite struct TravelBands {
    @Test func anAwayEventHasTheDriveThereAndBack() {
        let b = board([event(1, h(10), h(11), at: "Rockridge Dental", drive: 12)])
        #expect(b.travel(andrew, id(1)) == EventTravel(before: TravelLeg(minutes: 12), after: TravelLeg(minutes: 12)))
    }

    @Test func noBandsAtHomeOnACallWithoutADriveTimeOrAllDay() {
        let b = board([
            event(1, h(9), h(10), at: "Home", drive: 12),
            event(2, h(11), h(12), at: "Zoom", drive: 12),
            event(3, h(13), h(14), at: "Somewhere new"),
            event(4, h(15), h(16), at: "2909 Avalon Ave", drive: 4),
            event(5, 0, 0, at: "Tahoe", drive: 200) { $0.allDay = true; $0.end = nil },
        ])
        for n in 1...5 { #expect(b.travel(andrew, id(n)) == nil) }
    }

    @Test func switchedOffShowsNothing() {
        let b = board([event(1, h(10), h(11), at: "Rockridge Dental", drive: 12)], show: false)
        #expect(b.travel(andrew, id(1)) == nil)
    }

    @Test func everyoneGoingHasTheirOwnBands() {
        let party = event(1, h(14), h(16), at: "Studio Grow", drive: 6, by: oscar)
        let b = board([party], going: [id(1): [jenny]])
        #expect(b.travel(oscar, id(1))?.before?.minutes == 6)
        #expect(b.travel(jenny, id(1))?.after?.minutes == 6)
        #expect(b.travel(andrew, id(1)) == nil)
    }

    @Test func aKidNotGoingHasNone() {
        let b = board([event(1, h(14), h(16), at: "Studio Grow", drive: 6, by: oscar) { $0.ownerNotGoing = true }])
        #expect(b.travel(oscar, id(1)) == nil)
    }

    @Test func aDriveBlockIsThatLegsTravel() {
        let practice = event(1, h(17), h(18), at: "Bushrod Park", drive: 11, by: oscar)
        let dropoff = event(2, h(16, 40), h(17), at: nil, by: andrew) {
            $0.driveSourceEventID = id(1)
            $0.driveDuty = .dropoff
        }
        let b = board([practice, dropoff])
        #expect(b.travel(oscar, id(1)) == EventTravel(before: nil, after: TravelLeg(minutes: 11)))
    }

    @Test func setByHand() {
        let dentist = event(1, h(10), h(11), at: "Rockridge Dental", drive: 12)
        let target = CalendarRules.hideTarget(dentist)
        let longer = board([dentist], travel: [TravelOverride(scope: .event, target: target, minutes: 45)])
        #expect(longer.travel(andrew, id(1))?.before?.minutes == 45)
        let none = board([dentist], travel: [TravelOverride(scope: .event, target: target, minutes: 0)])
        #expect(none.travel(andrew, id(1)) == nil)
        // A time set by hand stands in for one not worked out yet.
        let unknown = board([event(2, h(10), h(11), at: "Somewhere new")], travel: [
            TravelOverride(scope: .event, target: id(2).uuidString.lowercased(), minutes: 20),
        ])
        #expect(unknown.travel(andrew, id(2))?.after?.minutes == 20)
    }

    @Test func oneWayIsOnlyTheDriveThere() {
        let lesson = event(1, h(17, 30), h(19), at: "SF Conservatory", drive: 25)
        let target = CalendarRules.hideTarget(lesson)
        let auto = board([lesson], travel: [TravelOverride(scope: .event, target: target, minutes: nil, oneWay: true)])
        #expect(auto.travel(andrew, id(1)) == EventTravel(before: TravelLeg(minutes: 25), after: nil))
        let set = board([lesson], travel: [TravelOverride(scope: .event, target: target, minutes: 40, oneWay: true)])
        #expect(set.travel(andrew, id(1)) == EventTravel(before: TravelLeg(minutes: 40), after: nil))
    }

    @Test func oneWayDoesntWarnAboutGettingHome() {
        let lesson = event(1, h(17, 30), h(19), at: "SF Conservatory", drive: 25)
        let dinner = event(2, h(19, 5), h(20), at: "Home")
        let both = board([lesson, dinner])
        #expect(both.travelPlan.tight.count == 1)
        let oneWay = board([lesson, dinner], travel: [
            TravelOverride(scope: .event, target: CalendarRules.hideTarget(lesson), minutes: nil, oneWay: true),
        ])
        #expect(oneWay.travelPlan.tight.isEmpty)
    }

    @Test func aSeriesTimeCoversEveryOccurrenceUnlessOneHasItsOwn() {
        func lesson(_ n: Int) -> CalEvent {
            event(n, h(16), h(17), at: "Piano Studio", drive: 10) {
                $0.sourceType = .google
                $0.googleEventID = "piano_\(n)"
                $0.recurringEventID = "piano"
                $0.rrule = "FREQ=WEEKLY"
            }
        }
        let overrides = [
            TravelOverride(scope: .series, target: "piano", minutes: 0),
            TravelOverride(scope: .event, target: "piano_2", minutes: 25),
        ]
        #expect(Travel.override(for: lesson(1), in: overrides)?.minutes == 0)
        #expect(Travel.override(for: lesson(2), in: overrides)?.minutes == 25)
        #expect(Travel.scope(for: lesson(1)).scope == .series)
        #expect(Travel.scope(for: lesson(1)).target == "piano")
    }
}

@Suite struct TravelBetween {
    private let lunch = "Commis, Oakland"
    private let haircut = "Temescal Barbers, Oakland"

    @Test func closeTogetherIsOneDriveBetween() {
        let b = board(
            [event(1, h(12), h(13), at: lunch, drive: 12), event(2, h(13, 20), h(14), at: haircut, drive: 8)],
            legs: [DriveLeg(from: lunch, to: haircut, minutes: 7)]
        )
        #expect(b.travel(andrew, id(1)) == EventTravel(before: TravelLeg(minutes: 12), after: nil))
        #expect(b.travel(andrew, id(2)) == EventTravel(before: TravelLeg(minutes: 7, from: "Event 1"), after: TravelLeg(minutes: 8)))
        #expect(b.travelPlan.tight.isEmpty)
    }

    @Test func untilTheDriveBetweenIsWorkedOutTheHomeBandsStand() {
        let b = board([event(1, h(12), h(13), at: lunch, drive: 12), event(2, h(13, 20), h(14), at: haircut, drive: 8)])
        #expect(b.travel(andrew, id(1))?.after?.minutes == 12)
        #expect(b.travel(andrew, id(2))?.before?.minutes == 8)
    }

    @Test func timeToGoHomeInBetweenKeepsTheHomeBands() {
        let b = board(
            [event(1, h(9), h(10), at: lunch, drive: 12), event(2, h(13), h(14), at: haircut, drive: 8)],
            legs: [DriveLeg(from: lunch, to: haircut, minutes: 7)]
        )
        #expect(b.travel(andrew, id(1))?.after?.minutes == 12)
        #expect(b.travel(andrew, id(2))?.before == TravelLeg(minutes: 8))
    }

    @Test func theSamePlaceHasNoTravelBetween() {
        let b = board([event(1, h(9), h(10), at: lunch, drive: 12), event(2, h(10, 15), h(11), at: lunch, drive: 12)])
        #expect(b.travel(andrew, id(1)) == EventTravel(before: TravelLeg(minutes: 12), after: nil))
        #expect(b.travel(andrew, id(2)) == EventTravel(before: nil, after: TravelLeg(minutes: 12)))
    }

    @Test func theSamePlaceDaysApartHasItsUsualTravel() {
        let monday = event(1, h(8, 20), h(15), at: "Park Day School", drive: 12)
        var tuesday = event(2, h(8, 20), h(15), at: "Park Day School", drive: 12)
        tuesday.start.addTimeInterval(86_400)
        tuesday.end?.addTimeInterval(86_400)
        let b = board([monday, tuesday])
        #expect(b.travel(andrew, id(1))?.after?.minutes == 12)
        #expect(b.travel(andrew, id(2))?.before?.minutes == 12)
    }

    @Test func overlappingEventsHaveNoTravelBetween() {
        let b = board([event(1, h(9), h(11), at: lunch, drive: 12), event(2, h(10), h(12), at: haircut, drive: 8)])
        #expect(b.travel(andrew, id(1))?.after == nil)
        #expect(b.travel(andrew, id(2))?.before == nil)
    }
}

@Suite struct TightConflicts {
    private let coffee = "Blue Bottle, Oakland"
    private let dinner = "Oliveto, Oakland"

    @Test func tooLittleTimeForTheDriveBetween() {
        let b = board(
            [event(1, h(16, 45), h(17, 45), at: coffee, drive: 20), event(2, h(18), h(20), at: dinner, drive: 11)],
            legs: [DriveLeg(from: coffee, to: dinner, minutes: 22)]
        )
        #expect(b.travelPlan.tight == [TightPair(member: andrew, a: id(1), b: id(2), drive: 22, gap: 15)])
        let listed = b.pendingConflicts(me: andrew, now: now)
        #expect(listed.map(\.tight?.drive) == [22])
    }

    @Test func fromHomeAndBackHome() {
        let b = board([
            event(1, h(9), h(10), at: "Home"),
            event(2, h(10, 5), h(11), at: dinner, drive: 11),
            event(3, h(11, 10), h(12), at: "Home"),
        ])
        #expect(b.travelPlan.tight.map(\.drive) == [11, 11])
        #expect(b.travelPlan.tight.map(\.gap) == [5, 10])
    }

    @Test func enoughTimeIsNotTight() {
        let b = board([event(1, h(9), h(10), at: "Home"), event(2, h(10, 15), h(11), at: dinner, drive: 11)])
        #expect(b.travelPlan.tight.isEmpty)
    }

    @Test func keptOnPurposeDoesntWarn() {
        let a = event(1, h(9), h(10), at: "Home")
        let b = event(2, h(10, 5), h(11), at: dinner, drive: 11)
        let (na, nb) = (CalendarRules.conflictName(a), CalendarRules.conflictName(b))
        let keep = na < nb
            ? ConflictKeep(memberEmail: andrew, a: na, b: nb, aStart: a.start, bStart: b.start)
            : ConflictKeep(memberEmail: andrew, a: nb, b: na, aStart: b.start, bStart: a.start)
        #expect(board([a, b], keeps: [keep]).travelPlan.tight.isEmpty)
    }

    @Test func onlyMineAndTheKidsAreListed() {
        let b = board([
            event(1, h(9), h(10), at: "Home", by: jenny),
            event(2, h(10, 5), h(11), at: dinner, drive: 11, by: jenny),
        ])
        #expect(b.travelPlan.tight.count == 1)
        #expect(b.pendingConflicts(me: andrew, now: now).isEmpty)
    }

    @Test func switchedOffListsNone() {
        let b = board([event(1, h(9), h(10), at: "Home"), event(2, h(10, 5), h(11), at: dinner, drive: 11)], show: false)
        #expect(b.pendingConflicts(me: andrew, now: now).isEmpty)
    }
}

// When to leave, as the applet's list and the widget say it: a line of its
// own above the event (Shared/Agenda.swift, Shared/Rundown.swift).
@Suite struct LeavingForIt {
    private func day(_ b: Board) -> Rundown {
        let list = Agenda.build(board: b, me: andrew, shown: b.members, showHidden: false, now: now, in: pacific)
        return Rundown.build(list, board: b, me: andrew, now: now, in: pacific)
    }

    @Test func travelTimeSaysWhenToLeaveAndHowLongTheDriveIs() {
        let row = day(board([event(1, h(17, 30), h(18, 15), at: "Rockridge Music School", drive: 28)])).agenda.rows[0]
        #expect(row.leave == today.at(minutes: h(17, 2), in: pacific))
        #expect(row.leaveDrive == "28 min drive")
    }

    @Test func nothingToLeaveForAtHome() {
        let row = day(board([event(1, h(17, 30), h(18, 15), at: nil)])).agenda.rows[0]
        #expect(row.leave == nil && row.leaveDrive == nil)
    }

    @Test func theirOwnDriveToItIsWhenTheyLeave() {
        let lesson = event(1, h(15, 30), h(16, 15), at: "Temescal Pool", drive: 8, by: oscar)
        let dropoff = event(2, h(15, 17), h(15, 30), at: nil) {
            $0.driveSourceEventID = id(1)
            $0.driveDuty = .dropoff
        }
        let row = day(board([lesson, dropoff], going: [id(1): [andrew]])).agenda.rows[0]
        #expect(row.leave == today.at(minutes: h(15, 17), in: pacific))
        #expect(row.leaveDrive == "8 min drive")
    }

    @Test func theStopStartsWhenTheyLeave() {
        let parts = day(board([event(1, h(17, 30), h(18, 15), at: "Rockridge Music School", drive: 28)])).parts
        let stop = parts.first { $0.kind == .stop }
        #expect(stop?.start == today.at(minutes: h(17, 2), in: pacific))
        #expect(stop?.end == today.at(minutes: h(18, 15), in: pacific))
    }
}
