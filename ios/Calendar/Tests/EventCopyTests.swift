import Foundation
import Testing
@testable import FamilyCalendar

// Copying an event from a right-click, and pasting or duplicating it
// (Shared/EventCopy.swift).

private let pacific: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()

private let tuesday = Day(year: 2026, month: 11, day: 17)

private func timed(from: Int = 16 * 60, to: Int = 16 * 60 + 45, _ more: (inout CalEvent) -> Void = { _ in }) -> CalEvent {
    var e = CalEvent(
        memberEmail: "seb@x.io", title: "Piano",
        start: tuesday.at(minutes: from, in: pacific), end: tuesday.at(minutes: to, in: pacific)
    )
    more(&e)
    return e
}

@Suite struct CopyingAnEvent {
    @Test func saysWhatWhenAndWhere() {
        let e = timed { $0.location = "Music Center" }
        #expect(EventCopy.text(e, in: pacific) == "Piano\nTue, Nov 17 · 4:00 PM – 4:45 PM\nMusic Center")
    }

    @Test func keepsTheLinkToJoinButNotTheLinkInTheLocation() {
        let e = timed {
            $0.location = "Room 4 — https://zoom.us/j/1"
            $0.joinURL = "https://zoom.us/j/1"
        }
        #expect(EventCopy.text(e, in: pacific) == "Piano\nTue, Nov 17 · 4:00 PM – 4:45 PM\nRoom 4\nhttps://zoom.us/j/1")
    }

    @Test func allDayReadsItsDays() {
        let one = CalEvent(memberEmail: "seb@x.io", title: "Off", start: CalendarRules.allDayInstant(tuesday), allDay: true)
        #expect(EventCopy.when(one, in: pacific) == "Tue, Nov 17 · All day")
        var three = one
        three.end = CalendarRules.allDayInstant(tuesday.adding(days: 3))
        #expect(EventCopy.when(three, in: pacific) == "Tue, Nov 17 – Thu, Nov 19 · All day")
    }
}

@Suite struct PastingAnEvent {
    private func draft(_ event: CalEvent) -> CardDraft {
        CardDraft(
            event: EventDraft(
                title: event.title, memberEmail: event.memberEmail, start: event.start,
                end: event.end ?? event.start, allDay: event.allDay, location: event.location ?? ""
            ),
            repeats: Repeat(every: .week), going: ["jo@x.io"], holderGoing: false, rsvp: .maybe,
            duties: [.dropoff: .notNeeded]
        )
    }

    @Test func movesToTheTimeKeepingItsLength() {
        let friday = Day(year: 2026, month: 11, day: 20)
        let out = EventCopy.pasted(draft(timed()), on: friday, at: 9 * 60 + 30, in: pacific)
        #expect(out.event.start == friday.at(minutes: 9 * 60 + 30, in: pacific))
        #expect(out.event.end == friday.at(minutes: 10 * 60 + 15, in: pacific))
        #expect(out.event.title == "Piano")
    }

    @Test func withNoTimeKeepsItsOwn() {
        let out = EventCopy.pasted(draft(timed()), on: tuesday.adding(days: 1), at: nil, in: pacific)
        #expect(out.event.start == tuesday.adding(days: 1).at(minutes: 16 * 60, in: pacific))
    }

    @Test func leavesTheSeriesTheRsvpAndTheDrivesBehind() {
        let out = EventCopy.pasted(draft(timed()), on: tuesday, at: nil, in: pacific)
        #expect(out.repeats == nil)
        #expect(out.rsvp == nil)
        #expect(out.duties.isEmpty)
        #expect(out.holderGoing)
        #expect(out.going == ["jo@x.io"])
    }

    @Test func allDayStaysAllDayAcrossAsManyDays() {
        let copied = CardDraft(event: EventDraft(
            title: "Camp", memberEmail: "seb@x.io",
            start: tuesday.at(minutes: 9 * 60, in: pacific), end: tuesday.adding(days: 2).at(minutes: 10 * 60, in: pacific),
            allDay: true
        ))
        let monday = Day(year: 2026, month: 11, day: 23)
        let out = EventCopy.pasted(copied, on: monday, at: 15 * 60, in: pacific)
        #expect(out.event.allDay)
        #expect(Day(out.event.start, in: pacific) == monday)
        #expect(Day(out.event.end, in: pacific) == monday.adding(days: 2))
    }
}
