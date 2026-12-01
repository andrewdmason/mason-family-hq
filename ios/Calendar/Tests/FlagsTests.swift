import Foundation
import Testing
@testable import FamilyCalendar

// Flagged events, the member's own ⚠️ (Shared/Flags.swift), and the
// Conflicts list they join: clashes 30 days out, flags however far ahead.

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
    _ n: Int, _ member: String = andrew, in days: Int = 1, _ from: Int = 9 * 60, _ to: Int = 10 * 60,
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

private func flag(_ n: Int) -> EventFlag { EventFlag(target: id(n).uuidString.lowercased()) }

private func board(_ events: [CalEvent], flags: [EventFlag] = [], hides: [EventHide] = []) -> Board {
    var s = CalendarSnapshot()
    s.members = [
        Member(email: jenny, name: "Jenny Mason", role: .parent, color: "#db2777"),
        Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb"),
        Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706"),
    ]
    s.events = events
    s.flags = flags
    s.hides = hides
    return Board.build(s, me: andrew, in: pacific)
}

private func listed(_ board: Board) -> [String] {
    board.conflictList(me: andrew, now: now, today: today).map { entry in
        switch entry {
        case .clash(let clash): "\(clash.a.event.title) & \(clash.b.event.title)"
        case .flag(let item): item.event.title
        }
    }
}

@Suite struct Flagging {
    @Test func aFlaggedEventHasTheAlertButNoClash() {
        let b = board([event(1), event(2, in: 2)], flags: [flag(1)])
        let item = b.items.first { $0.id == id(1) }!
        #expect(item.flagged && item.alert && !item.conflict)
        #expect(item.alertLabel == "Flagged")
        #expect(b.items.first { $0.id == id(2) }!.alert == false)
    }

    @Test func anyoneElsesEventCanBeFlagged() {
        let b = board([event(1, jenny)], flags: [flag(1)])
        #expect(listed(b) == ["Event 1"])
    }

    @Test func oneOccurrenceOfARepeatingEvent() {
        let first = event(1, in: 1) { $0.googleEventID = "practice_20261130" }
        let second = event(2, in: 8) { $0.googleEventID = "practice_20261207" }
        let b = board([first, second], flags: [EventFlag(target: "practice_20261130")])
        #expect(b.items.filter(\.flagged).map(\.id) == [id(1)])
    }

    @Test func flagsShowAtOnce() {
        var b = board([event(1), event(2, in: 2)])
        b.markFlags([id(2).uuidString.lowercased()])
        #expect(b.items.filter(\.flagged).map(\.id) == [id(2)])
        #expect(b.byDay.values.flatMap { $0 }.contains { $0.id == id(2) && $0.flagged })
        b.markFlags([])
        #expect(b.items.allSatisfy { !$0.flagged })
    }
}

@Suite struct ConflictsList {
    @Test func clashesThirtyDaysOutAndFlagsHoweverFar() {
        let b = board([
            event(1, in: 20), event(2, in: 20, 9 * 60 + 30, 11 * 60), // a clash in 20 days
            event(3, in: 40), event(4, in: 40, 9 * 60 + 30, 11 * 60), // one in 40 days
            event(5, in: 90), // flagged, three months out
            event(6, in: 3), // flagged, sooner
        ], flags: [flag(5), flag(6)])
        #expect(listed(b) == ["Event 6", "Event 1 & Event 2", "Event 5"])
    }

    @Test func aFlagLeavesWhenItsOverOrHidden() {
        let over = event(1, in: 0, 6 * 60, 7 * 60) // ended an hour before `now`
        let on = event(2, in: 0, 7 * 60, 9 * 60) // started, not over
        let hidden = event(3, in: 2)
        let hide = EventHide(scope: .event, target: id(3).uuidString.lowercased(), title: "Event 3")
        let b = board([over, on, hidden], flags: [flag(1), flag(2), flag(3)], hides: [hide])
        #expect(listed(b) == ["Event 2"])
    }

    @Test func aFlaggedClashIsListedBothWays() {
        let b = board([event(1), event(2, in: 1, 9 * 60 + 30, 11 * 60)], flags: [flag(1)])
        #expect(listed(b) == ["Event 1 & Event 2", "Event 1"])
    }
}
