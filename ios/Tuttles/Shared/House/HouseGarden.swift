import Foundation
import simd

// The garden: four plots by every front path, two either side of it. A seed
// goes in (bought, or one found about the town), and grows a stage for each
// day it's watered: a sprout the day it's planted, half grown after another
// day's water, ready after a third. Anyone can water anyone's, once a day
// for each plot, and a plant somebody else has watered comes up gold: a
// flower with golden petals, a vegetable twice the size that pays twice as
// much. Vegetables are picked for coins; flowers are picked as a bunch to
// give somebody, or left to be looked at until they're over.
//
// Nothing dies for want of water, and nothing has to be done: it only waits
// (Andrew, 2026-11-26: no needs or mood meters).
//
// A kid's four plots are their own. At Mom & Dad's the two on the left of
// the path are Dad's and the two on the right Mom's, each kept with their
// own purse. What's in a plot is kept in the house of whoever planted it
// (HouseState.garden); somebody else's watering comes through the town
// (HouseTownLog.swift) and is added to it the next time its owner looks.

enum HouseGarden {
    struct Kind: Equatable {
        let id: String
        /// As it's said of a plot of them: "tulips", "the pumpkin".
        let name: String
        let title: String
        let flower: Bool
        /// What a seed costs.
        let seed: Int
        /// What picking it pays: nothing, for a flower.
        let pays: Int
        let blurb: String
    }

    static let kinds: [Kind] = [
        Kind(id: "tulip", name: "tulips", title: "Tulips", flower: true, seed: 20, pays: 0, blurb: "Up in three days. Stand very straight."),
        Kind(id: "daisy", name: "daisies", title: "Daisies", flower: true, seed: 20, pays: 0, blurb: "Cheerful. They can't help it."),
        Kind(id: "sunflower", name: "sunflowers", title: "Sunflowers", flower: true, seed: 40, pays: 0, blurb: "Taller than you by Thursday."),
        Kind(id: "rose", name: "roses", title: "Roses", flower: true, seed: 60, pays: 0, blurb: "Worth the thorns."),
        Kind(id: "carrot", name: "carrots", title: "Carrots", flower: false, seed: 30, pays: 60, blurb: "Most of a carrot is a secret."),
        Kind(id: "tomato", name: "tomatoes", title: "Tomatoes", flower: false, seed: 40, pays: 85, blurb: "A fruit. Don't start."),
        Kind(id: "strawberry", name: "strawberries", title: "Strawberries", flower: false, seed: 50, pays: 110, blurb: "Count them before your brother does."),
        Kind(id: "pumpkin", name: "pumpkin", title: "Pumpkin", flower: false, seed: 80, pays: 180, blurb: "One, and it means it."),
    ]

    static func kind(_ id: String) -> Kind? { kinds.first { $0.id == id } }

    /// How many plots a house has, and what each is kept as.
    static let plots = 4
    static func plot(_ n: Int) -> String { "bed.\(n)" }

    /// How many days a flower's out for, from the day it went in, before it's over.
    static let lasts = 10

    /// How far on a plant is: 1 a sprout, 2 half grown, 3 ready. `also`, the days somebody else has watered it
    /// that its owner's house hasn't heard of yet.
    static func stage(_ plant: HousePlant, today: String, also: [String] = []) -> Int {
        let days = Set(plant.watered + also).filter { $0 > plant.planted && $0 <= today }
        return min(3, 1 + days.count)
    }

    /// Whether it's had today's water: the day it's planted, it has.
    static func watered(_ plant: HousePlant, today: String, also: [String] = []) -> Bool {
        plant.planted == today || plant.watered.contains(today) || also.contains(today)
    }

    /// Whether anyone else has ever watered it.
    static func gold(_ plant: HousePlant, also friends: [String] = []) -> Bool { !plant.friends.isEmpty || !friends.isEmpty }

    /// A flower that's been out its time.
    static func over(_ plant: HousePlant, today: String) -> Bool {
        guard kind(plant.kind)?.flower == true else { return false }
        return days(from: plant.planted, to: today) > lasts
    }

    /// What picking it pays now: twice as much for one that came up gold.
    static func pays(_ plant: HousePlant, also friends: [String] = []) -> Int {
        (kind(plant.kind)?.pays ?? 0) * (gold(plant, also: friends) ? 2 : 1)
    }

    /// What stands in the plot: the prop for the plant as it is today (HouseTownProps).
    static func model(_ plant: HousePlant, today: String, also: [String] = [], friends: [String] = []) -> String {
        let s = stage(plant, today: today, also: also)
        return "plant:\(plant.kind):\(s)" + (gold(plant, also: friends) && s >= 2 ? ":gold" : "")
    }

    /// How many days it is from one day to another, by the calendar ("2026-12-01").
    static func days(from a: String, to b: String) -> Int {
        guard a != b, let from = number(a), let to = number(b) else { return 0 }
        return to - from
    }

    /// A day as a count of days, for taking one from another. (Worked out by hand: it's asked for a great deal.)
    private static func number(_ day: String) -> Int? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        // Days since a long time ago, as the calendar has gone since 1582.
        let (y, m, d) = (parts[1] <= 2 ? parts[0] - 1 : parts[0], parts[1], parts[2])
        let era = (y >= 0 ? y : y - 399) / 400, yoe = y - era * 400
        let doy = (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1
        return era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy
    }
}
