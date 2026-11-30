import Foundation
import simd

// Things to find about the town. Every day a few turn up for each of them,
// in the woods and on the verges: some lying in the grass to be picked up,
// some flying about (a net catches those), some buried (a shovel), and, once
// the town has its pond, some in the water (a rod). Where they are and what
// they are is worked out from who it is and the day, so it's the same on
// every device and nothing has to be sent anywhere; what's been picked up
// is kept with the house (HouseState.done, .found, .pockets).
//
// There are a few every day whatever happens, and more for the day's
// practice: three when Vocab's ten minutes are done and three when Math's
// goal is reached. So the town is fullest for whoever's done both, and
// picking something up takes a few seconds, not a few minutes.
//
// What's found is counted in a book, can be given to somebody (left at
// their door, HouseVisit.swift), and the less common ones go on show in the
// museum for the whole family (HouseMuseum.swift).

enum HouseFinds {
    enum Sort: String, CaseIterable {
        case ground, bug, dig, fish, beach

        /// The tool it takes, if it takes one.
        var tool: String? {
            switch self {
            case .ground, .beach: nil
            case .bug: "net"
            case .dig: "shovel"
            case .fish: "rod"
            }
        }

        var title: String {
            switch self {
            case .ground: "Lying about"
            case .bug: "Flying about"
            case .dig: "Buried"
            case .fish: "In the pond"
            case .beach: "On the beach"
            }
        }
    }

    struct Kind: Equatable, Identifiable {
        let id: String
        let name: String
        let blurb: String
        let sort: Sort
        /// How often it turns up, against the others of its sort.
        let weight: Int
    }

    static let kinds: [Kind] = [
        Kind(id: "acorn", name: "Acorn", blurb: "A whole oak, folded very small.", sort: .ground, weight: 10),
        Kind(id: "pinecone", name: "Pine Cone", blurb: "Closed. It thinks it might rain.", sort: .ground, weight: 9),
        Kind(id: "feather", name: "Feather", blurb: "Somebody's flying around without it.", sort: .ground, weight: 8),
        Kind(id: "clover", name: "Four-Leaf Clover", blurb: "Lucky. You looked down at the right moment.", sort: .ground, weight: 3),
        Kind(id: "mushroom", name: "Mushroom", blurb: "Wasn't here yesterday. Don't eat it.", sort: .ground, weight: 6),
        Kind(id: "shell", name: "Shell", blurb: "A long way from the sea. It won't say how.", sort: .ground, weight: 4),
        Kind(id: "baseball", name: "Lost Baseball", blurb: "Hit out of somebody's yard. A long way out.", sort: .ground, weight: 5),
        Kind(id: "marble", name: "Marble", blurb: "A small planet somebody dropped.", sort: .ground, weight: 4),
        Kind(id: "bottlecap", name: "Bottle Cap", blurb: "From a drink they don't make any more.", sort: .ground, weight: 5),
        Kind(id: "oldkey", name: "Old Key", blurb: "Fits something. Not anything of yours.", sort: .ground, weight: 2),
        Kind(id: "butterfly", name: "Butterfly", blurb: "Never goes anywhere in a straight line.", sort: .bug, weight: 8),
        Kind(id: "ladybird", name: "Ladybird", blurb: "Count the spots. That's not its age.", sort: .bug, weight: 8),
        Kind(id: "beetle", name: "Beetle", blurb: "Polished itself this morning.", sort: .bug, weight: 6),
        Kind(id: "dragonfly", name: "Dragonfly", blurb: "A helicopter, from before helicopters.", sort: .bug, weight: 4),
        Kind(id: "firefly", name: "Firefly", blurb: "On, off. On, off. Saying something.", sort: .bug, weight: 2),
        Kind(id: "bone", name: "Old Bone", blurb: "Charlie buried this. Charlie denies it.", sort: .dig, weight: 8),
        Kind(id: "oldcoin", name: "Old Coin", blurb: "Worth a great deal, once. One coin, now.", sort: .dig, weight: 6),
        Kind(id: "arrowhead", name: "Arrowhead", blurb: "Somebody was here a long time before the street.", sort: .dig, weight: 4),
        Kind(id: "geode", name: "Geode", blurb: "A dull rock with a secret in the middle.", sort: .dig, weight: 3),
        Kind(id: "fossil", name: "Fossil", blurb: "Something that lived here when here was a sea.", sort: .dig, weight: 2),
        Kind(id: "goldfish", name: "Goldfish", blurb: "Somebody's, once. It's done well for itself.", sort: .fish, weight: 8),
        Kind(id: "trout", name: "Trout", blurb: "Speckled, and quicker than you.", sort: .fish, weight: 6),
        Kind(id: "koi", name: "Koi", blurb: "Older than the pond. Nobody knows how.", sort: .fish, weight: 3),
        Kind(id: "boot", name: "Old Boot", blurb: "Not a fish. The other one's still down there.", sort: .fish, weight: 5),
        Kind(id: "conch", name: "Conch Shell", blurb: "Hold it to your ear. That's the bay, complaining.", sort: .beach, weight: 7),
        Kind(id: "starfish", name: "Starfish", blurb: "Five arms and no plans.", sort: .beach, weight: 6),
        Kind(id: "seaglass", name: "Sea Glass", blurb: "A bottle, once. The sea took fifty years over it.", sort: .beach, weight: 6),
        Kind(id: "sanddollar", name: "Sand Dollar", blurb: "Not legal tender. Somebody tried.", sort: .beach, weight: 5),
        Kind(id: "driftwood", name: "Driftwood", blurb: "Been everywhere. Says nothing.", sort: .beach, weight: 7),
        Kind(id: "pearl", name: "Pearl", blurb: "An oyster's whole life's work. Be nice about it.", sort: .beach, weight: 1),
    ]

    static func kind(_ id: String) -> Kind? { kinds.first { $0.id == id } }

    /// What turns up as a packet of seeds instead of a find, lying about: not in the book.
    static let seeds = "seeds"

    /// A tool: what it's called, what it costs, and what it's for.
    static let tools: [(id: String, name: String, coins: Int, blurb: String)] = [
        ("net", "Net", 150, "For whatever's flying about: butterflies, beetles, a firefly after dark."),
        ("shovel", "Shovel", 200, "For wherever the ground's cracked. Something's under it."),
        ("rod", "Fishing Rod", 300, "For the pond, once the town has one."),
    ]

    /// How many turn up in a day: a few whatever happens, and more for each of the day's goals done.
    static func count(vocabDone: Bool, mathDone: Bool) -> Int { 4 + (vocabDone ? 3 : 0) + (mathDone ? 3 : 0) }
    static let most = 10
    /// The fish there are in the pond in a day, and what their spots are numbered from.
    static let fishADay = 2
    static let firstFish = 100

    /// Somewhere something's turned up.
    struct Spot: Equatable {
        /// Which of the day's it is: the first few are there whatever happens, the rest come with the day's practice.
        let n: Int
        let at: SIMD2<Float>
        let kind: String
        let sort: Sort

        /// What it's kept as once it's been picked up.
        func key(_ day: String) -> String { "pick:\(day):\(n)" }
    }

    /// Everything that could turn up for somebody on a day, in order: the same however often it's asked.
    static func spots(for who: String, day: String) -> [Spot] {
        var rng = MathRNG(seed: seed(who, day))
        var out: [Spot] = []
        let posts = HouseTown.ground.posts, boxes = HouseTown.ground.boxes
        for n in 0..<most {
            // Somewhere open: off the streets and the lots, clear of the trees, and not on top of another.
            var at: SIMD2<Float>?
            for _ in 0..<60 {
                let x = HouseTown.west + 5 + Float(rng.unit()) * (HouseTown.east - HouseTown.west - 10)
                let z = HouseTown.north + 5 + Float(rng.unit()) * (HouseTown.south - HouseTown.north - 10)
                let p = SIMD2(x, z)
                guard HouseTown.clear(x, z), !posts.contains(where: { simd_distance($0.at, p) < $0.radius + 1.1 }), !boxes.contains(where: { $0.holds(p, by: 0.9) }),
                      !out.contains(where: { simd_distance($0.at, p) < 7 }) else { continue }
                at = p
                break
            }
            // The first is always something to pick up with bare hands.
            let roll = rng.unit()
            let sort: Sort = n == 0 || roll < 0.5 ? .ground : roll < 0.78 ? .bug : .dig
            // (A packet of seeds, now and then, among what's lying about.)
            let kind = sort == .ground && n > 0 && rng.unit() < 0.14 ? seeds : pick(sort, &rng)
            guard let at else { continue }
            out.append(Spot(n: n, at: at, kind: kind, sort: sort))
        }
        return out
    }

    /// The day's fish, in the pond: where the water's stirring, either side of the jetty's end.
    static func fish(for who: String, day: String) -> [Spot] {
        var rng = MathRNG(seed: seed(who, day + ":pond"))
        let pond = HouseTown.Place.pond.at
        let around: [SIMD2<Float>] = [SIMD2(-1.5, 1.0), SIMD2(1.6, 0.6)]
        return (0..<fishADay).map { Spot(n: firstFish + $0, at: pond + around[$0], kind: pick(.fish, &rng), sort: .fish) }
    }

    /// What the tide's left on the beach for somebody on a day, by the Huzz House: where each is, and what.
    static let firstBeach = 200
    static let beachMost = 4
    static func beachCount(vocabDone: Bool, mathDone: Bool) -> Int { 2 + (vocabDone ? 1 : 0) + (mathDone ? 1 : 0) }

    static func beach(for who: String, day: String) -> [Spot] {
        var rng = MathRNG(seed: seed(who, day + ":beach"))
        var out: [Spot] = []
        let posts = HouseBay.ground.posts, boxes = HouseBay.ground.boxes
        for n in 0..<beachMost {
            var at: SIMD2<Float>?
            for _ in 0..<60 {
                let p = SIMD2<Float>(-156 + rng.unit() * 22, -76 + rng.unit() * 96)
                // On the sand, clear of the water and of everything that stands on the beach.
                guard HouseBay.sandy(p), HouseBay.depth(p) < -1.2, !HouseBay.onDune(p, by: -6) || HouseBay.depth(p) > -12,
                      !posts.contains(where: { simd_distance($0.at, p) < $0.radius + 1.1 }), !boxes.contains(where: { $0.holds(p, by: 0.9) }),
                      !HouseBay.deck.holds(p, by: 0.8), !HouseBay.pier.holds(p, by: 0.8), !out.contains(where: { simd_distance($0.at, p) < 6 }) else { continue }
                at = p
                break
            }
            let kind = pick(.beach, &rng)
            guard let at else { continue }
            out.append(Spot(n: firstBeach + n, at: at, kind: kind, sort: .beach))
        }
        return out
    }

    /// The end of the pond's jetty, where they stand to fish.
    static var jetty: SIMD2<Float> { HouseTown.Place.pond.at + SIMD2(0, 2.3) }

    private static func pick(_ sort: Sort, _ rng: inout MathRNG) -> String {
        let of = kinds.filter { $0.sort == sort }
        var roll = rng.int(of.map(\.weight).reduce(0, +))
        for kind in of {
            roll -= kind.weight
            if roll < 0 { return kind.id }
        }
        return of[0].id
    }

    /// A number made from two strings, the same every time: for what's worked out from who and when.
    static func seed(_ who: String, _ day: String) -> UInt64 {
        var h: UInt64 = 1469598103934665603
        for byte in (who + "|" + day).utf8 { h = (h ^ UInt64(byte)) &* 1099511628211 }
        return h | 1
    }

    /// A coin prize for every few kinds found: how many kinds each is for.
    static let prizeEvery = 5
    static let prize = 100
}
