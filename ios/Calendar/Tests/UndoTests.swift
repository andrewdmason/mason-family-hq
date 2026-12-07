import Foundation
import Testing
@testable import FamilyCalendar

// ⌘Z and ⇧⌘Z (CalendarStore's Undo): each change records the change that
// takes it back, and taking it back records the redo. The demo store sends
// nothing, so what's checked is what shows.

@MainActor
private func undoStore(_ snapshot: CalendarSnapshot = DemoCalendar.make()) -> CalendarStore {
    let store = CalendarStore(demo: snapshot)
    // One step per `step`, as one click is in the app.
    store.undo.groupsByEvent = false
    return store
}

/// One click's worth of changes, as one step.
@MainActor
private func step(_ store: CalendarStore, _ change: () -> Void) {
    store.undo.beginUndoGrouping()
    change()
    store.undo.endUndoGrouping()
}

@MainActor
private func plain(_ store: CalendarStore, skipping: Set<UUID> = []) -> EventItem {
    store.board.items.first {
        !$0.event.allDay && !$0.event.isDrive && !CalendarRules.repeats($0.event) && store.board.isEditable($0.event)
            && !skipping.contains($0.event.id) && $0.event.organizerEmail == nil
    }!
}

private let noReport: (String) -> Void = { Issue.record("reported \($0)") }

@MainActor
private func moved(_ store: CalendarStore, _ item: EventItem, by minutes: Int) -> CardSave {
    let before = store.cardDraft(for: item)
    var after = before
    CalendarRules.moveStart(&after.event, to: item.event.start.addingTimeInterval(Double(minutes) * 60))
    return CardSave(event: item.event, before: before, after: after)
}

@MainActor
@Suite struct Undo {
    @Test func aMoveUndoesAndRedoes() {
        let store = undoStore()
        let item = plain(store)
        let start = item.event.start
        step(store) { store.save(moved(store, item, by: 60), report: noReport) }
        #expect(store.undo.undoActionName == "Move “\(item.event.title)”")
        #expect(store.snapshot.events.first { $0.id == item.id }?.start == start.addingTimeInterval(3600))

        store.undo.undo()
        #expect(store.snapshot.events.first { $0.id == item.id }?.start == start)
        #expect(store.undo.redoActionName == "Move “\(item.event.title)”")

        store.undo.redo()
        #expect(store.snapshot.events.first { $0.id == item.id }?.start == start.addingTimeInterval(3600))
        #expect(store.undo.canUndo)
    }

    @Test func aRenameIsNamedSo() {
        let store = undoStore()
        let item = plain(store)
        let before = store.cardDraft(for: item)
        var after = before
        after.event.title = "Something else"
        step(store) { store.save(CardSave(event: item.event, before: before, after: after), report: noReport) }
        #expect(store.undo.undoActionName == "Rename “\(item.event.title)”")
        store.undo.undo()
        #expect(store.snapshot.events.first { $0.id == item.id }?.title == item.event.title)
    }

    @Test func anAddIsTakenAwayAndComesBack() {
        let store = undoStore()
        let draft = CardDraft(event: EventDraft(
            title: "Undo test haircut", memberEmail: DemoCalendar.me,
            start: Date().addingTimeInterval(86_400), end: Date().addingTimeInterval(86_400 + 3600)
        ))
        step(store) { store.save(CardSave(event: nil, before: draft, after: draft), report: noReport) }
        #expect(store.undo.undoActionName == "Add “Undo test haircut”")
        #expect(store.snapshot.events.contains { $0.title == "Undo test haircut" })

        store.undo.undo()
        #expect(!store.snapshot.events.contains { $0.title == "Undo test haircut" })

        store.undo.redo()
        #expect(store.snapshot.events.filter { $0.title == "Undo test haircut" }.count == 1)
        #expect(store.undo.undoActionName == "Add “Undo test haircut”")
    }

    @Test func aDeleteIsMadeAgainAndEarlierStepsFollowIt() {
        let store = undoStore()
        let item = plain(store)
        let start = item.event.start
        step(store) { store.save(moved(store, item, by: 30), report: noReport) }
        let movedEvent = store.snapshot.events.first { $0.id == item.id }!
        step(store) { store.delete(movedEvent, report: noReport) }
        #expect(!store.snapshot.events.contains { $0.id == item.id })
        #expect(store.undo.undoActionName == "Delete “\(item.event.title)”")

        // Back, under a new id, where it had been moved to.
        store.undo.undo()
        let again = store.snapshot.events.filter { $0.title == item.event.title && $0.start == start.addingTimeInterval(1800) }
        #expect(again.count == 1)

        // The move before the delete still takes back: on the event made again.
        store.undo.undo()
        #expect(store.snapshot.events.first { $0.id == again.first?.id }?.start == start)

        // And forward again, to the delete.
        store.undo.redo()
        store.undo.redo()
        #expect(!store.snapshot.events.contains { $0.title == item.event.title && $0.start == start.addingTimeInterval(1800) })
    }

    @Test func anInviteFromOutsideIsntMadeAgain() {
        var snapshot = DemoCalendar.make()
        var invite = CalEvent(
            memberEmail: DemoCalendar.me, title: "Their meeting",
            start: Date().addingTimeInterval(86_400), end: Date().addingTimeInterval(86_400 + 3600)
        )
        invite.sourceType = .google
        invite.googleEventID = "outside"
        invite.organizerEmail = "someone@elsewhere.com"
        snapshot.events.append(invite)
        let store = undoStore(snapshot)
        step(store) { store.delete(invite, report: noReport) }
        #expect(store.undo.undoActionName != "Delete “Their meeting”")
        store.undo.undo()
        #expect(!store.snapshot.events.contains { $0.title == "Their meeting" })
    }

    @Test func severalDeletedInOneClickAreOneStep() {
        let store = undoStore()
        let a = plain(store)
        let b = plain(store, skipping: [a.event.id])
        step(store) {
            store.delete(a.event, report: noReport)
            store.delete(b.event, report: noReport)
            store.nameUndo("Delete 2 Events")
        }
        #expect(store.undo.undoActionName == "Delete 2 Events")
        store.undo.undo()
        #expect(store.snapshot.events.contains { $0.title == a.event.title && $0.start == a.event.start })
        #expect(store.snapshot.events.contains { $0.title == b.event.title && $0.start == b.event.start })
        #expect(store.undo.redoActionName == "Delete 2 Events")
        #expect(!store.undo.canUndo)
    }

    @Test func aStarAndAHideTakeBack() {
        let store = undoStore()
        let item = plain(store)
        let starred = store.isStarred(item)
        step(store) { store.toggleStar(item, report: noReport) }
        #expect(store.isStarred(item.event) == !starred)
        store.undo.undo()
        #expect(store.isStarred(item.event) == starred)

        step(store) { store.hide(item.event, series: false, report: noReport) }
        #expect(store.undo.undoActionName == "Hide “\(item.event.title)”")
        #expect(store.snapshot.hides.count == 1)
        store.undo.undo()
        #expect(store.snapshot.hides.isEmpty)
        store.undo.redo()
        #expect(store.snapshot.hides.count == 1)
    }

    @Test func aTripDeletedComesBackWhole() {
        let store = undoStore()
        let today = Day.today()
        var trip = Trip(name: "Kona", start: today, end: today.adding(days: 3), travelers: [DemoCalendar.me])
        trip.items = [TripItem(tripID: trip.id, title: "Sunscreen")]
        step(store) { store.createTrip(trip, report: noReport) }
        step(store) { store.deleteTrip(trip.id, report: noReport) }
        #expect(!store.snapshot.trips.contains { $0.id == trip.id })
        store.undo.undo()
        #expect(store.snapshot.trips.first { $0.id == trip.id }?.items.map(\.title) == ["Sunscreen"])
        store.undo.undo()
        #expect(!store.snapshot.trips.contains { $0.id == trip.id })
    }

    @Test func signingOutForgetsIt() {
        let store = undoStore()
        step(store) { store.save(moved(store, plain(store), by: 15), report: noReport) }
        store.forget()
        #expect(!store.undo.canUndo)
    }
}
