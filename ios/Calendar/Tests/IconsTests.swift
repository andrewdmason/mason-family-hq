import Foundation
import Testing
@testable import FamilyCalendar

// Icons for trips and starred events (Shared/Icons.swift): the list, the
// guess from a title, the picker's search, and how they're stored.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private let today = Day(year: 2026, month: 11, day: 29)

private func trip(_ name: String, icon: String? = nil) -> Trip {
    Trip(id: id(1), name: name, start: today, end: today.adding(days: 3, in: CalendarRules.utc), travelers: [], icon: icon)
}

@Suite struct IconList {
    @Test func everyIconHasItsOwnIdAndEveryGroupHasSome() {
        #expect(Icons.all.count >= 120)
        #expect(Set(Icons.all.map(\.id)).count == Icons.all.count)
        for group in IconGroup.allCases {
            #expect(Icons.all.contains { $0.group == group }, "\(group.label) is empty")
        }
        for icon in Icons.all {
            #expect(!icon.symbol.isEmpty && !icon.keywords.isEmpty, "\(icon.id)")
        }
    }

    @Test func anIdThisAppDoesntKnowIsNoIcon() {
        #expect(Icons.choice("skiing")?.symbol == "figure.skiing.downhill")
        #expect(Icons.choice("from-a-newer-app") == nil)
        #expect(Icons.choice(nil) == nil)
    }
}

@Suite struct IconGuesses {
    private func guess(_ title: String, trip: Bool = false) -> String? {
        Icons.guess(title, in: trip ? IconGroup.forTrips : nil)?.id
    }

    @Test func theStarredListAsItIs() {
        #expect(guess("Andrew's Recital") == "music")
        #expect(guess("San Francisco Ballet - The Nutcracker") == "dance")
        #expect(guess("Big Sky Skiing", trip: true) == "skiing")
        #expect(guess("Deer Valley / Ski Week", trip: true) == "skiing")
        #expect(guess("Kona Village / Spring Break", trip: true) == "beach")
    }

    @Test func aWordThatSaysSomethingBeatsAGenericOne() {
        #expect(guess("Flight to Maui") == "beach")
        #expect(guess("Drive to Tahoe", trip: true) == "skiing")
        #expect(guess("Warriors game") == "basketball")
        #expect(guess("Family dinner") == "dinner")
        #expect(guess("Grocery run") == "groceries")
        // Only generic words: the generic one's icon.
        #expect(guess("Flight home") == "airplane")
    }

    @Test func theFirstOfTwoAndTheLongerOfTwoAtTheSameWord() {
        #expect(guess("Piano recital") == "piano")
        #expect(guess("Soccer tournament in Tahoe") == "soccer")
        #expect(guess("Park City", trip: true) == "skiing")
        #expect(guess("College visit") == "campus")
    }

    @Test func pluralsAndPossessivesAndCase() {
        #expect(guess("Swim lessons") == "swimming")
        #expect(guess("BIRTHDAYS") == "birthday")
        #expect(guess("Oscar’s birthday") == "birthday")
        #expect(guess("ISEE test") == "test")
    }

    @Test func wholeWordsOnly() {
        // "sky" isn't a keyword, "ski" isn't in "skin", "bee" isn't in "beekeeping".
        #expect(guess("Sky lanterns") == nil)
        #expect(guess("Skin check") == nil)
        #expect(guess("Sat brunch") == "dinner")
    }

    @Test func aTripsGuessIsTravelOrOutdoors() {
        #expect(guess("Manteca tournament", trip: true) == "trophy")
        #expect(guess("Recital weekend in LA", trip: true) == nil)
        #expect(guess("Grandma's birthday", trip: true) == nil)
        #expect(guess("Grandma's birthday") == "birthday")
    }

    @Test func nothingToGoOn() {
        #expect(guess("") == nil)
        #expect(guess("Untitled") == nil)
        #expect(guess("…") == nil)
    }
}

@Suite struct IconSearch {
    @Test func plainWordsFindIcons() {
        #expect(Icons.search("ski").map(\.id).first == "skiing")
        #expect(Icons.search("bday").map(\.id) == ["birthday"])
        #expect(Icons.search("Recital").map(\.id).contains("music"))
        // Every word has to find something in the icon.
        #expect(Icons.search("ski beach").isEmpty)
        // A group's name finds the group.
        #expect(Icons.search("health").count >= 8)
    }

    @Test func nothingTypedIsEverything() {
        #expect(Icons.search("").count == Icons.all.count)
        #expect(Icons.search("  ").count == Icons.all.count)
    }
}

@Suite struct IconStorage {
    @Test func aPickedIconBeatsTheGuess() {
        #expect(Icons.icon(of: trip("Big Sky Skiing"))?.id == "skiing")
        #expect(Icons.icon(of: trip("Big Sky Skiing", icon: "snow"))?.id == "snow")
        // One a newer app picked: the guess, till this one knows it.
        #expect(Icons.icon(of: trip("Big Sky Skiing", icon: "unknown"))?.id == "skiing")
        #expect(Icons.icon(of: trip("Somewhere")) == nil)
        #expect(Icons.icon(stored: "music", title: "Ski Week")?.id == "music")
        #expect(Icons.icon(stored: nil, title: "Ski Week")?.id == "skiing")
    }

    @Test func anEventsIconIsFoundUnderEitherName() {
        var event = CalEvent(id: id(4), memberEmail: "a@x.io", title: "Recital", start: Date(), end: Date())
        let row = id(4).uuidString.lowercased()
        #expect(Icons.stored(for: event, in: [row: "piano"]) == "piano")
        event.googleEventID = "g4"
        #expect(Icons.stored(for: event, in: [row: "piano"]) == "piano")
        #expect(Icons.stored(for: event, in: ["g4": "music", row: "piano"]) == "music")
        #expect(Icons.stored(for: event, in: ["g5": "music"]) == nil)
    }

    @Test func aNewEventsIconMovesOntoItsGoogleId() {
        var made = CalEvent(id: id(4), memberEmail: "a@x.io", title: "Recital", start: Date(), end: Date())
        let row = id(4).uuidString.lowercased()
        #expect(Icons.settled([row: "piano"], events: [made]).isEmpty)
        made.googleEventID = "g4"
        let moves = Icons.settled([row: "piano"], events: [made])
        #expect(moves.count == 1)
        #expect(moves.first?.from == row && moves.first?.to == "g4")
        #expect(Icons.settled(["g4": "piano"], events: [made]).isEmpty)
    }

    /// A trip's row leaves the icon out when there's none, so a trip can be
    /// saved before the column exists.
    @Test func aTripRowSendsAnIconOnlyWhenThereIsOne() throws {
        let none = try JSONSerialization.jsonObject(with: JSONEncoder().encode(TripRows.TripRow(trip("Kona")))) as? [String: Any]
        #expect(none?["icon"] == nil)
        let some = try JSONSerialization.jsonObject(with: JSONEncoder().encode(TripRows.TripRow(trip("Kona", icon: "beach")))) as? [String: Any]
        #expect(some?["icon"] as? String == "beach")
        #expect(TripRows.TripRow(trip("Kona", icon: "beach")).trip?.icon == "beach")
    }

    @Test func aCopySavedBeforeIconsStillOpens() throws {
        var old = CalendarSnapshot()
        old.trips = [trip("Kona")]
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json["eventIcons"] = nil
        var trips = json["trips"] as! [[String: Any]]
        trips[0]["icon"] = nil
        json["trips"] = trips
        let read = try JSONDecoder().decode(CalendarSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(read.trips.count == 1)
        #expect(read.trips.first?.icon == nil)
        #expect(read.eventIcons.isEmpty)
    }
}
