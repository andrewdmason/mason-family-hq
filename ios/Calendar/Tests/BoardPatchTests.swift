import Foundation
import Testing
@testable import FamilyCalendar

// Saving and deleting show at once: the store patches the rows that changed
// into the board (Shared/BoardPatch.swift) and works the rest out off the
// main thread, so the card closes and the grid moves without waiting.

@MainActor
private func demoStore() -> CalendarStore {
    CalendarStore(demo: DemoCalendar.make())
}

/// A timed event of the demo's that doesn't repeat and isn't a drive.
@MainActor
private func plainEvent(_ store: CalendarStore) -> EventItem {
    store.board.items.first {
        !$0.event.allDay && !$0.event.isDrive && !CalendarRules.repeats($0.event) && store.board.isEditable($0.event)
    }!
}

@MainActor
private func untilBuilt(_ store: CalendarStore) async {
    for _ in 0..<500 where !store.isBoardCurrent {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
@Suite struct OptimisticSaves {
    @Test func aMoveShowsBeforeTheBoardIsRebuilt() async {
        let store = demoStore()
        let item = plainEvent(store)
        let before = store.cardDraft(for: item)
        var after = before
        after.event.start = before.event.start.addingTimeInterval(86_400 + 3600)
        after.event.end = before.event.end.addingTimeInterval(86_400 + 3600)
        store.save(CardSave(event: item.event, before: before, after: after)) { Issue.record("reported \($0)") }

        let moved = store.board.item(item.id)
        #expect(moved?.event.start == after.event.start)
        #expect(moved?.day == Day(after.event.start))
        #expect(store.board.events(on: Day(after.event.start), showHidden: true).contains { $0.id == item.id })
        #expect(!store.board.events(on: item.day, showHidden: true).contains { $0.id == item.id })

        // The whole board, worked out again, agrees.
        await untilBuilt(store)
        #expect(store.isBoardCurrent)
        let rebuilt = Board.build(store.snapshot, me: DemoCalendar.me)
        #expect(store.board.item(item.id) == rebuilt.item(item.id))
    }

    /// The Mac card keeps a move as it's clicked, with the card still open:
    /// read straight back, it must already be on the new calendar with the
    /// old owner going along, or the card would put the old faces back.
    @Test func aCalendarMoveShowsItsNewFacesAtOnce() async {
        let store = demoStore()
        let item = plainEvent(store)
        let kid = store.board.members.first { $0.role == .kid && $0.email != item.event.memberEmail }!
        let before = store.cardDraft(for: item)
        var after = before
        after.event.memberEmail = kid.email
        after.going = CalendarRules.goingAfterMove(before.going, from: item.event.memberEmail, to: kid.email)
        store.save(CardSave(event: item.event, before: before, after: after)) { Issue.record("reported \($0)") }

        let moved = store.board.item(item.id)!
        #expect(moved.event.memberEmail == kid.email)
        #expect(moved.color == kid.color)
        #expect(Set(moved.attendees) == Set(after.going))
        #expect(store.cardDraft(for: moved) == after)

        await untilBuilt(store)
        #expect(Set(store.board.item(item.id)!.attendees) == Set(after.going))
    }

    /// Sebastian PT: Andrew's Google event, with Jenny's and Sebastian's
    /// copies of it, moved onto Sebastian's calendar. The website deletes the
    /// copies; if they stayed here, Sebastian's would be taken for the event
    /// and the card's next change would be sent to a row that's gone.
    @Test func aMovedGoogleEventLosesItsOtherCopies() async {
        var snapshot = DemoCalendar.make()
        let start = Day.today().at(minutes: 16 * 60)
        func copy(_ member: String) -> CalEvent {
            CalEvent(
                memberEmail: member, title: "Sebastian PT", start: start, end: start.addingTimeInterval(3600),
                sourceType: .google, externalID: "google:pt-shared", organizerEmail: DemoCalendar.andrew
            )
        }
        let andrews = copy(DemoCalendar.andrew)
        let copies = [copy(DemoCalendar.jenny), copy(DemoCalendar.sebastian)]
        snapshot.events += [andrews] + copies
        let store = CalendarStore(demo: snapshot)
        let item = store.board.item(andrews.id)!

        let before = store.cardDraft(for: item)
        var after = before
        after.event.memberEmail = DemoCalendar.sebastian
        after.going = CalendarRules.goingAfterMove(before.going, from: DemoCalendar.andrew, to: DemoCalendar.sebastian)
        store.save(CardSave(event: item.event, before: before, after: after)) { Issue.record("reported \($0)") }

        #expect(store.board.item(andrews.id)?.event.memberEmail == DemoCalendar.sebastian)
        await untilBuilt(store)
        let shown = store.board.items.filter { $0.event.title == "Sebastian PT" }
        #expect(shown.map(\.id) == [andrews.id])
        #expect(!store.snapshot.events.contains { e in copies.contains { $0.id == e.id } })
    }

    /// Jenny's copy of an invite from outside the family, with Andrew's own
    /// copy on his calendar. Taking Andrew off "Who's going" is his no to the
    /// invite: shown at once on both copies, so his copy stops having him
    /// going and the card reads him as off it.
    @Test func takingYourselfOffSomeoneElsesInviteSticks() async {
        var snapshot = DemoCalendar.make()
        let start = Day.today().at(minutes: 9 * 60)
        func copy(_ member: String) -> CalEvent {
            CalEvent(
                memberEmail: member, title: "Generator repair", start: start, end: start.addingTimeInterval(7 * 3600),
                sourceType: .google, externalID: "google:repair", organizerEmail: "matt@else.io",
                guests: [
                    GoogleGuest(email: "matt@else.io", responseStatus: "accepted"),
                    GoogleGuest(email: DemoCalendar.jenny, responseStatus: "accepted"),
                    GoogleGuest(email: DemoCalendar.andrew, responseStatus: "accepted"),
                ]
            )
        }
        let jennys = copy(DemoCalendar.jenny)
        let andrews = copy(DemoCalendar.andrew)
        snapshot.events += [jennys, andrews]
        let store = CalendarStore(demo: snapshot)
        let item = store.board.items.first { $0.event.title == "Generator repair" }!
        #expect(item.attendees.contains(DemoCalendar.andrew))

        let before = store.cardDraft(for: item)
        var after = before
        after.going.removeAll { $0 == DemoCalendar.andrew }
        store.save(CardSave(event: item.event, before: before, after: after)) { Issue.record("reported \($0)") }

        #expect(store.snapshot.events.filter { $0.externalID == "google:repair" }.allSatisfy {
            CalendarRules.guestAnswer(DemoCalendar.andrew, in: $0) == "declined"
        })
        await untilBuilt(store)
        let shown = store.board.items.first { $0.event.title == "Generator repair" }!
        #expect(!shown.attendees.contains(DemoCalendar.andrew))
        #expect(!store.cardDraft(for: shown).going.contains(DemoCalendar.andrew))
    }

    /// A week of someone else's repeating invite on Andrew's own calendar:
    /// taking himself off declines that week, and no other, and leaves it on
    /// his calendar to say yes to again.
    @Test func takingYourselfOffYourOwnInviteDeclinesThatWeekOnly() async throws {
        var snapshot = DemoCalendar.make()
        let start = Day.today().at(minutes: 12 * 60)
        let weeks = (0..<3).map { week in
            CalEvent(
                memberEmail: DemoCalendar.andrew, title: "Team lunch", start: start.addingTimeInterval(Double(week) * 7 * 86_400),
                end: start.addingTimeInterval(Double(week) * 7 * 86_400 + 3600),
                sourceType: .google, externalID: "google:lunch_\(week)", organizerEmail: "vera@else.io", recurringEventID: "lunch",
                guests: [
                    GoogleGuest(email: "vera@else.io", responseStatus: "accepted"),
                    GoogleGuest(email: DemoCalendar.andrew, responseStatus: "accepted"),
                ]
            )
        }
        snapshot.events += weeks
        let store = CalendarStore(demo: snapshot)
        func answers() -> [String?] {
            weeks.map { week in
                store.snapshot.events.first { $0.id == week.id }.flatMap { CalendarRules.guestAnswer(DemoCalendar.andrew, in: $0) }
            }
        }
        let item = try #require(store.board.item(weeks[1].id))
        let before = store.cardDraft(for: item)
        #expect(before.inviteGoing == true)
        var after = before
        after.inviteGoing = false
        store.save(CardSave(event: item.event, before: before, after: after)) { Issue.record("reported \($0)") }
        #expect(answers() == ["accepted", "declined", "accepted"])

        await untilBuilt(store)
        let declined = try #require(store.board.item(weeks[1].id))
        #expect(declined.event.memberEmail == DemoCalendar.andrew)
        let off = store.cardDraft(for: declined)
        #expect(off.inviteGoing == false)
        var on = off
        on.inviteGoing = true
        store.save(CardSave(event: declined.event, before: off, after: on)) { Issue.record("reported \($0)") }
        #expect(answers() == ["accepted", "accepted", "accepted"])
    }

    @Test func aDeleteGoesAtOnce() async {
        let store = demoStore()
        let item = plainEvent(store)
        store.delete(item.event) { Issue.record("reported \($0)") }
        #expect(store.board.item(item.id) == nil)
        #expect(store.board.rows[item.id] == nil)
        await untilBuilt(store)
        #expect(store.board.item(item.id) == nil)
    }

    @Test func aSeriesEditChangesEveryOccurrenceAtOnce() async {
        let store = demoStore()
        let item = store.board.items.first { $0.event.recurringEventID == "demo-crossfit" }!
        let count = store.board.items.filter { $0.event.recurringEventID == "demo-crossfit" }.count
        #expect(count > 1)
        let before = store.cardDraft(for: item)
        var after = before
        after.event.title = "Morning CrossFit"
        store.save(CardSave(event: item.event, before: before, after: after, series: true)) { Issue.record("reported \($0)") }

        let series = store.board.items.filter { $0.event.recurringEventID == "demo-crossfit" }
        #expect(series.count == count)
        #expect(series.allSatisfy { $0.event.title == "Morning CrossFit" })
        await untilBuilt(store)
        #expect(store.board.items.filter { $0.event.title == "Morning CrossFit" }.count == count)
    }

    @Test func aNewEventShowsAtOnce() {
        let store = demoStore()
        let item = plainEvent(store)
        var draft = store.cardDraft(for: item)
        draft.event.title = "Dentist"
        draft.going = []
        draft.duties = [:]
        draft.repeats = nil
        store.save(CardSave(event: nil, before: draft, after: draft)) { Issue.record("reported \($0)") }
        #expect(store.board.items.contains { $0.event.title == "Dentist" && $0.day == Day(draft.event.start) })
    }
}

@Suite struct BoardPatching {
    @Test func patchingMatchesBuildingForTheRowsThatChanged() {
        let snapshot = DemoCalendar.make()
        let board = Board.build(snapshot, me: DemoCalendar.me)
        var events = snapshot.events
        let at = events.firstIndex { !$0.allDay && !$0.isDrive }!
        events[at].start = events[at].start.addingTimeInterval(2 * 86_400)
        events[at].end = events[at].end?.addingTimeInterval(2 * 86_400)
        events[at].title = "Moved"

        var patched = board
        patched.patch(events: events, going: snapshot.going, me: DemoCalendar.me)
        var changed = snapshot
        changed.events = events
        let built = Board.build(changed, me: DemoCalendar.me)

        let id = events[at].id
        #expect(patched.item(id)?.event == built.item(id)?.event)
        #expect(patched.item(id)?.day == built.item(id)?.day)
        #expect(patched.items.map(\.id) == built.items.map(\.id))
        #expect(Set(patched.byDay.keys) == Set(built.byDay.keys))
    }

    @Test func nothingChangedLeavesTheBoardAlone() {
        let snapshot = DemoCalendar.make()
        let board = Board.build(snapshot, me: DemoCalendar.me)
        var patched = board
        patched.patch(events: snapshot.events, going: snapshot.going, me: DemoCalendar.me)
        #expect(patched.items == board.items)
    }
}

@MainActor
@Suite(.serialized) struct OpeningTheCopy {
    @Test func theSavedCopyIsReadAndWorkedOutOffTheMainThread() async throws {
        let user = UUID()
        let saved = DemoCalendar.make()
        let file = CalendarShared.copy(user)
        try JSONEncoder().encode(saved).write(to: file, options: .atomic)
        let who = CalendarShared.who
        defer {
            try? FileManager.default.removeItem(at: file)
            CalendarShared.who = who
        }

        let store = CalendarStore()
        store.open(for: user, email: DemoCalendar.me)
        // Nothing yet: it's being read.
        #expect(!store.loaded)
        for _ in 0..<500 where !store.loaded {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.loaded)
        #expect(store.isBoardCurrent)
        #expect(store.board.items == Board.build(saved, me: DemoCalendar.me).items)
    }
}
