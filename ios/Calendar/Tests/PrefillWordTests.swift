import Foundation
import Testing
@testable import FamilyCalendar

// What an event looks like is read from its words as words (TripPrefill.has):
// "inn" isn't in "dinner", but it's in "Holiday Inn" and "inn," and at the end.

private func event(_ title: String, location: String? = nil, notes: String? = nil) -> CalEvent {
    var e = CalEvent(memberEmail: "andrew@x.io", title: title, start: Date(timeIntervalSince1970: 1_790_000_000))
    e.location = location
    e.notes = notes
    return e
}

@Suite struct PrefillWords {
    @Test func aWordInsideAnotherDoesNotCount() {
        #expect(TripPrefill.kind(of: event("Team dinner")) == .other)
        #expect(TripPrefill.kind(of: event("Brainstorm")) == .other)
        #expect(TripPrefill.kind(of: event("Busy afternoon")) == .other)
    }

    @Test func aWordAtEitherEndOrBesidePunctuationCounts() {
        #expect(TripPrefill.kind(of: event("Holiday Inn")) == .stay)
        #expect(TripPrefill.kind(of: event("Inn, two nights")) == .stay)
        #expect(TripPrefill.kind(of: event("Dinner", location: "The Lodge")) == .stay)
        #expect(TripPrefill.kind(of: event("Bus to camp")) == .bus)
        #expect(TripPrefill.kind(of: event("Caltrain")) == .train)
        #expect(TripPrefill.kind(of: event("Pick up", notes: "Hertz, SJO")) == .car)
    }

    @Test func aWordFoundInsideAnotherFirstIsStillFoundLater() {
        // "inn" in "dinner" first, then the word itself.
        #expect(TripPrefill.kind(of: event("Dinner at the inn")) == .stay)
    }
}
