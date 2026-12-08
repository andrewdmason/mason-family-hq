import Foundation
import Testing
@testable import FamilyCalendar

// Deleting from the Mac card (CalendarStore.deleteAsks): an event Undo
// brings back goes at once, with Undo offered by the step's name; one that
// repeats, is someone else's invite, or has people from outside the family
// invited asks first.

@MainActor
private func demoStore(_ change: (inout CalendarSnapshot) -> Void = { _ in }) -> CalendarStore {
    var snapshot = DemoCalendar.make()
    change(&snapshot)
    let store = CalendarStore(demo: snapshot)
    store.undo.groupsByEvent = false
    return store
}

/// A demo event of Andrew's that doesn't repeat and that the family made.
private func plainID(_ snapshot: CalendarSnapshot) -> UUID {
    snapshot.events.first {
        $0.memberEmail == DemoCalendar.andrew && !$0.allDay && !$0.isDrive && !$0.isSchool
            && !CalendarRules.repeats($0) && $0.organizerEmail == nil && ($0.guests ?? []).isEmpty
    }!.id
}

private let noReport: (String) -> Void = { Issue.record("reported \($0)") }

@MainActor
@Suite struct DeleteAsks {
    @Test func anEventUndoBringsBackGoesAtOnce() throws {
        let store = demoStore()
        let id = plainID(store.snapshot)
        let event = try #require(store.snapshot.events.first { $0.id == id })
        #expect(!store.deleteAsks(event))

        store.undo.beginUndoGrouping()
        let step = store.delete(event, report: noReport)
        store.undo.endUndoGrouping()
        // The Undo offered takes back exactly this step.
        #expect(step == "Delete “\(event.title)”")
        #expect(store.undo.undoActionName == step)
        #expect(!store.snapshot.events.contains { $0.id == id })

        store.undo.undo()
        #expect(store.snapshot.events.contains { $0.title == event.title && $0.start == event.start })
    }

    @Test func aRepeatingEventAsks() throws {
        let store = demoStore()
        let event = try #require(store.snapshot.events.first { CalendarRules.repeats($0) && store.board.isEditable($0) })
        #expect(store.deleteAsks(event))
    }

    @Test func outsideGuestsAsk() throws {
        // Undo would make it again, inviting them all over again.
        var id = UUID()
        let store = demoStore { snapshot in
            id = plainID(snapshot)
            let i = snapshot.events.firstIndex { $0.id == id }!
            snapshot.events[i].sourceType = .google
            snapshot.events[i].organizerEmail = DemoCalendar.andrew
            snapshot.events[i].guests = [
                GoogleGuest(email: DemoCalendar.andrew, responseStatus: "accepted"),
                GoogleGuest(email: "pat@example.com", responseStatus: "needsAction"),
            ]
        }
        let event = try #require(store.snapshot.events.first { $0.id == id })
        #expect(store.deleteAsks(event))
    }

    @Test func someoneElsesInviteAsksAndCantBeUndone() throws {
        var id = UUID()
        let store = demoStore { snapshot in
            id = plainID(snapshot)
            let i = snapshot.events.firstIndex { $0.id == id }!
            snapshot.events[i].sourceType = .google
            snapshot.events[i].organizerEmail = "pat@example.com"
            snapshot.events[i].guests = [
                GoogleGuest(email: "pat@example.com", responseStatus: "accepted"),
                GoogleGuest(email: DemoCalendar.andrew, responseStatus: "accepted"),
            ]
        }
        let event = try #require(store.snapshot.events.first { $0.id == id })
        #expect(store.deleteAsks(event))
        // Nothing to offer: no step records how to take it back.
        #expect(store.delete(event, report: noReport) == nil)
    }
}
