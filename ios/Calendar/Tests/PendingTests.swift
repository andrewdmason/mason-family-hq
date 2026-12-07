import Foundation
import Testing
@testable import FamilyCalendar

// The Mac sidebar's lists: what waits on an answer (Shared/Pending.swift),
// and conflicts kept on purpose or declined (CalendarRules.conflictPairs, as
// the website's conflicts.ts).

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
    _ n: Int, _ member: String, on day: Day = today, _ from: Int = 9 * 60, _ to: Int = 10 * 60,
    _ more: (inout CalEvent) -> Void = { _ in }
) -> CalEvent {
    var e = CalEvent(
        id: id(n), memberEmail: member, title: "Event \(n)",
        start: day.at(minutes: from, in: pacific), end: day.at(minutes: to, in: pacific)
    )
    more(&e)
    return e
}

/// Jenny's invite to Andrew, read from her calendar.
private func invite(_ n: Int, on day: Day = today, answer: String = "needsAction") -> CalEvent {
    event(n, jenny, on: day, 13 * 60, 14 * 60) {
        $0.sourceType = .google
        $0.googleEventID = "g\(n)"
        $0.organizerEmail = jenny
        $0.guests = [
            GoogleGuest(email: jenny, responseStatus: "accepted"),
            GoogleGuest(email: andrew, responseStatus: answer),
        ]
    }
}

private func board(_ events: [CalEvent], keeps: [ConflictKeep] = []) -> Board {
    var s = CalendarSnapshot()
    s.members = [
        Member(email: jenny, name: "Jenny Mason", role: .parent, color: "#db2777"),
        Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb"),
        Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706"),
    ]
    s.events = events
    s.keeps = keeps
    return Board.build(s, me: andrew, in: pacific)
}

@Suite struct Awaiting {
    @Test func unansweredInvitesToMe() {
        let b = board([
            invite(1),
            invite(2, answer: "accepted"),
            invite(3, on: today.adding(days: 60, in: pacific)), // however far ahead
            invite(4, on: today.adding(days: -1, in: pacific)), // over
        ])
        #expect(b.awaitingAnswer(me: andrew, now: now).map(\.id) == [id(1), id(3)])
        // Jenny organized them: nothing waits on her.
        #expect(b.awaitingAnswer(me: jenny, now: now).isEmpty)
    }

    @Test func aRepeatingInviteIsOneRow() {
        // Jenny's weekly invite: its next waiting occurrence stands for it.
        func weekly(_ n: Int, in weeks: Int, answer: String = "needsAction") -> CalEvent {
            var e = invite(n, on: today.adding(days: 7 * weeks, in: pacific), answer: answer)
            e.googleEventID = "weekly_\(n)"
            e.recurringEventID = "weekly"
            e.rrule = "FREQ=WEEKLY;BYDAY=TU"
            return e
        }
        let b = board([
            weekly(1, in: 3), weekly(2, in: 1, answer: "accepted"), weekly(3, in: 2), weekly(4, in: -1),
            invite(5, on: today.adding(days: 30, in: pacific)),
        ])
        #expect(b.awaitingAnswer(me: andrew, now: now).map(\.id) == [id(3), id(5)])
        #expect(Board.isSeriesInvite(weekly(3, in: 2), me: andrew))
        #expect(!Board.isSeriesInvite(invite(5), me: andrew))
    }

    @Test func kidsTeamsnapWithinTwoWeeks() {
        func game(_ n: Int, in days: Int, _ rsvp: TeamsnapRsvp?) -> CalEvent {
            event(n, oscar, on: today.adding(days: days, in: pacific), 17 * 60, 18 * 60) {
                $0.sourceType = .teamsnap
                $0.teamsnapRsvp = rsvp
            }
        }
        let b = board([game(1, in: 1, nil), game(2, in: 3, .noReply), game(3, in: 2, .going), game(4, in: 20, .noReply)])
        #expect(b.awaitingAnswer(me: andrew, now: now).map(\.id) == [id(1), id(2)])
    }
}

@Suite struct Conflicts {
    @Test func pairsAreTheMembersAndKids() {
        let b = board([
            event(1, andrew, 9 * 60, 10 * 60), event(2, andrew, 9 * 60 + 30, 11 * 60),
            event(3, oscar, 15 * 60, 16 * 60), event(4, oscar, 15 * 60, 17 * 60),
            event(5, jenny, 9 * 60, 10 * 60), event(6, jenny, 9 * 60, 10 * 60),
        ])
        let pairs = b.pendingConflicts(me: andrew, now: now).map(\.pair)
        #expect(pairs == [ConflictPair(member: andrew, a: id(1), b: id(2)), ConflictPair(member: oscar, a: id(3), b: id(4))])
    }

    @Test func aKeptPairStopsWarningUntilOneMoves() {
        let a = event(1, andrew, 9 * 60, 10 * 60)
        let b = event(2, andrew, 9 * 60 + 30, 11 * 60)
        let keep = ConflictKeep(
            memberEmail: andrew, a: CalendarRules.conflictName(a), b: CalendarRules.conflictName(b),
            aStart: a.start, bStart: b.start
        )
        #expect(CalendarRules.conflicts([a, b], keeps: [keep]).isEmpty)
        #expect(board([a, b], keeps: [keep]).pendingConflicts(me: andrew, now: now).isEmpty)
        var moved = b
        moved.start = moved.start.addingTimeInterval(15 * 60)
        #expect(CalendarRules.conflicts([a, moved], keeps: [keep]) == [id(1), id(2)])
        // A third event over them still warns with each.
        let c = event(3, andrew, 9 * 60 + 45, 10 * 60 + 15)
        #expect(CalendarRules.conflictPairs([a, b, c], keeps: [keep]).count == 2)
    }

    @Test func aDeclinedInviteDoesntClash() {
        let mine = event(1, andrew, 13 * 60, 14 * 60)
        var declined = invite(2, answer: "declined")
        declined.memberEmail = andrew
        #expect(CalendarRules.conflicts([mine, declined]).isEmpty)
        declined.guests?[1].responseStatus = "tentative"
        #expect(CalendarRules.conflicts([mine, declined]) == [id(1), id(2)])
    }
}

@Suite struct SettledAtOnce {
    @Test func notGoingOrDeclinedDropsThePairBeforeARebuild() {
        let kid = event(1, oscar, 15 * 60, 16 * 60)
        let other = event(2, oscar, 15 * 60, 17 * 60)
        var b = board([kid, other, event(3, andrew), event(4, andrew)])
        #expect(b.conflictPairs.count == 2)
        var gone = kid
        gone.ownerNotGoing = true
        b.patch(events: [gone, other, event(3, andrew), event(4, andrew)], going: [:], me: andrew, in: pacific)
        b.dropSettledConflicts()
        #expect(b.conflictPairs == [ConflictPair(member: andrew, a: id(3), b: id(4))])
        #expect(b.items.first { $0.id == id(2) }?.conflict == false)
        #expect(b.items.first { $0.id == id(3) }?.conflict == true)
    }
}
