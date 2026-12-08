import Foundation
import Testing
@testable import FamilyCalendar

// A clash clicked in the Mac sidebar's Conflicts (Shared/Pending.swift,
// ClashFocus): the grid goes to its day with both events picked out and
// flashing. Whatever the two are (events, drives, a Tight pair), both are
// drawn on that day for the flash to land on.

private let pacific: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

private let andrew = "andrew@x.io"
private let oscar = "oscar@x.io"
private let today = Day(year: 2026, month: 12, day: 21)
private let now = today.at(minutes: 8 * 60, in: pacific)

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private func event(
    _ n: Int, _ member: String, on day: Day = today, _ from: Int, _ to: Int, _ more: (inout CalEvent) -> Void = { _ in }
) -> CalEvent {
    var e = CalEvent(
        id: id(n), memberEmail: member, title: "Event \(n)",
        start: day.at(minutes: from, in: pacific), end: day.at(minutes: to, in: pacific)
    )
    more(&e)
    return e
}

private func board(_ events: [CalEvent]) -> Board {
    var s = CalendarSnapshot()
    s.members = [
        Member(email: andrew, name: "Andrew Mason", role: .owner, color: "#2563eb"),
        Member(email: oscar, name: "Oscar Mason", role: .kid, color: "#d97706"),
    ]
    s.events = events
    return Board.build(s, me: andrew, in: pacific)
}

/// Every event drawn in the grid on `day`, by id: the signed-in member's
/// cards, drives and the events they go along to, and the rest of the
/// family's lines (Week) or pins (Day).
private func drawn(_ board: Board, on day: Day, me: String, in calendar: Calendar = .current) -> Set<UUID> {
    let layout = DayLayout.build(day: day, board: board, shown: board.members, me: me, showHidden: false, bars: true, in: calendar)
    return Set(layout.columns.flatMap(\.blocks).map(\.id))
}

@MainActor
@Suite struct ClashFocusOnTheGrid {
    @Test func everyDemoClashIsDrawnOnItsDayWithBothSidesFlashing() throws {
        let store = CalendarStore(demo: DemoCalendar.make())
        let board = store.board
        // Andrew's, the kids' with them: the demo's own clashes and its Tight pair.
        let clashes = board.pendingConflicts(me: DemoCalendar.andrew, now: Day.today().at(minutes: 0))
        #expect(!clashes.isEmpty)
        #expect(clashes.contains { $0.tight != nil }, "the demo's Tight pair")
        for clash in clashes {
            let focus = ClashFocus(clash, in: board, at: Date())
            #expect(focus.day == clash.day)
            #expect(focus.picks.isSubset(of: focus.marked))
            let shown = drawn(board, on: focus.day, me: DemoCalendar.andrew)
            for side in [clash.a, clash.b] {
                // Drawn as itself, or (a drive fused onto it) as the event it's for.
                let drawing = [side.id, board.opened(side).id].first { shown.contains($0) }
                #expect(drawing != nil, "\(side.title) isn't on \(focus.day)")
                if let drawing, let item = board.item(drawing) {
                    #expect(focus.flash(item) == focus.at, "\(side.title) doesn't flash")
                }
            }
        }
    }

    @Test func aTightPairIsOnTheDayTheFirstEnds() throws {
        // The demo's coffee that leaves too little time to get to dinner.
        let store = CalendarStore(demo: DemoCalendar.make())
        let tight = try #require(store.board.pendingConflicts(me: DemoCalendar.andrew, now: Day.today().at(minutes: 0)).first { $0.tight != nil })
        let end = try #require(tight.a.event.end)
        #expect(tight.moment == end)
        #expect(tight.day == Day(end, in: tight.a.calendar()))
    }

    @Test func aClashPastMidnightIsOnTheDayTheyOverlap() throws {
        // A late one from Sunday into Monday, and Monday's early start.
        let b = board([
            event(1, andrew, on: today.adding(days: -1, in: pacific), 23 * 60, 23 * 60 + 59) {
                $0.end = today.at(minutes: 90, in: pacific)
            },
            event(2, andrew, 60, 120),
        ])
        let clash = try #require(b.pendingConflicts(me: andrew, now: today.adding(days: -1, in: pacific).at(minutes: 8 * 60, in: pacific)).first)
        #expect(clash.moment == today.at(minutes: 60, in: pacific))
        #expect(Day(clash.moment, in: pacific) == today)
    }

    @Test func aDriveIsPickedOutAsTheEventItsFor() throws {
        // Andrew's drive to Oscar's game clashes with his own call.
        let game = event(1, oscar, 10 * 60, 12 * 60) { $0.title = "Game" }
        let drive = event(2, andrew, 9 * 60 + 30, 10 * 60) {
            $0.title = "Drive Oscar"
            $0.driveSourceEventID = id(1)
            $0.driveDuty = .dropoff
        }
        let call = event(3, andrew, 9 * 60 + 45, 10 * 60 + 15) { $0.title = "Call" }
        let b = board([game, drive, call])
        let clash = try #require(b.pendingConflicts(me: andrew, now: now).first)
        let focus = ClashFocus(clash, in: b, at: now)
        // Picked out as a click would: the drive as the game.
        #expect(focus.picks == [id(1), id(3)])
        // The drive's own block flashes, and so does the game it's for.
        #expect(focus.marked == [id(1), id(2), id(3)])
        #expect(drawn(b, on: focus.day, me: andrew, in: pacific).isSuperset(of: [id(2), id(3)]))
    }

    @Test func theFlashIsOnlyJustAfterItsPicked() {
        #expect(ClashFocus.isFresh(now, now: now.addingTimeInterval(1)))
        #expect(!ClashFocus.isFresh(now, now: now.addingTimeInterval(5)))
    }
}
