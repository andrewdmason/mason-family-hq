import Foundation
import simd

// The museum, in the square south of the turning circle: three halls of
// plinths, and what's on them is what the family has done. Words: a trophy
// for bosses beaten in Vocab and a book for words known by heart. Numbers:
// a cup for days the Math goal's been reached and a flame for days in a row.
// Finds: the less common things found about the town, one of each. A plinth
// fills the first time anyone in the family has done what it's for, and says
// who has; until then it has a card on it saying what it's waiting for.
//
// Nothing's bought here and nothing's lost: it only ever fills up. What
// each of them has done comes from their own house as the street has it
// (HouseState.feats and .found), so it needs nothing new from the website.

enum HouseMuseum {
    struct Exhibit: Equatable, Identifiable {
        let id: String
        /// "words", "numbers" or "finds".
        let hall: String
        let title: String
        /// What it's waiting for, said to whoever's looking at the empty plinth.
        let need: String
        /// What stands on the plinth once it's won (HouseTownProps).
        let model: String
        /// What has to have been done: how many of what ("words", "bosses", "mathDays", "streak"), or which find.
        let feat: String
        let count: Int
    }

    static let exhibits: [Exhibit] = {
        var out: [Exhibit] = []
        for (n, name) in [(1, "The First Boss"), (2, "Two Bosses Down"), (3, "Three Bosses Down"), (5, "Five Bosses Down"), (8, "Eight Bosses Down")] {
            out.append(Exhibit(id: "bosses\(n)", hall: "words", title: name, need: "Beat \(n == 1 ? "a boss" : "\(n) bosses") in Vocab.", model: "exhibit:boss", feat: "bosses", count: n))
        }
        for n in [15, 50, 100, 200, 400] {
            out.append(Exhibit(id: "words\(n)", hall: "words", title: "\(n) Words by Heart", need: "Know \(n) words by heart in Vocab.", model: "exhibit:book", feat: "words", count: n))
        }
        for n in [1, 5, 10, 20, 40] {
            out.append(Exhibit(id: "math\(n)", hall: "numbers", title: n == 1 ? "The First Goal" : "\(n) Goal Days", need: "Reach the day's goal in Math \(n == 1 ? "once" : "\(n) times").",
                               model: n >= 20 ? "exhibit:medal" : "exhibit:cup", feat: "mathDays", count: n))
        }
        for n in [3, 7, 14, 21, 30] {
            out.append(Exhibit(id: "streak\(n)", hall: "numbers", title: "\(n) Days Running", need: "Practise \(n) days in a row.", model: n >= 14 ? "exhibit:star" : "exhibit:flame", feat: "streak", count: n))
        }
        // The finds worth a plinth: everything caught or dug up, and the two rarest of the rest.
        let shown = HouseFinds.kinds.filter { $0.sort == .bug || $0.sort == .dig } + HouseFinds.kinds.filter { ["clover", "koi"].contains($0.id) }
        for kind in shown {
            out.append(Exhibit(id: "find:\(kind.id)", hall: "finds", title: kind.name, need: "Nobody's found one yet. \(kind.sort.title).", model: "find:\(kind.id)", feat: "find:\(kind.id)", count: 1))
        }
        return out
    }()

    /// Whether somebody's done what an exhibit's for, from their house as it stands.
    static func has(_ exhibit: Exhibit, _ state: HouseState) -> Bool {
        if exhibit.feat.hasPrefix("find:") { return (state.found[String(exhibit.feat.dropFirst(5))] ?? 0) >= exhibit.count }
        return (state.feats[exhibit.feat] ?? 0) >= exhibit.count
    }

    /// "Sebastian", "Sebastian and Dad", "Sebastian, Oscar and Mom".
    static func names(_ who: [String]) -> String {
        switch who.count {
        case 0: return ""
        case 1: return who[0]
        default: return who.dropLast().joined(separator: ", ") + " and " + who[who.count - 1]
        }
    }
}
