import Foundation
import simd

// The Order of the Hum (Andrew, 2026-12-03: "the big house on the hill,
// there will be cultists wandering around, and you can go up and interact
// with them. And eventually you can unlock this storyline where you can go
// into the house on the hill, and it's this dark religious cult"; and the
// same day: "the cult drinks the blood of the children. And it's clear that
// they're interested in child blood whenever the kids talk to them, like
// they can barely mask it... in a dark / humorous way. The quest line
// involves a scary moment where eventually they capture you and drink some
// of your blood only to realize that it's not that good and after that they
// decide that they're just really into Pickleball and they turn the pool
// into a pickleball court and always want to play you in pickleball games").
//
// Sir Reginald uses two of the big place's forty rooms. The south wing he's
// let to what he believes is a reading group, who pay in candles. They're
// hoods: they walk the gravel, the lawn and the foot of the drive, and one
// of them sits in the turning circle with a notebook. They say they worship
// the hum under the street. What they want is a taste of a child's blood,
// they've waited eleven years for it, and not one of them can get through a
// sentence without nearly saying so.
//
// The goal's Tuttles' own: shown their pamphlet (something in it's been
// crossed out), he wants somebody up that hill in a hood to find out what
// "the Tasting" is. So a kid joins, and rises: Seeker, Postulant, Novice (a
// robe, and the Long Hall's door), Acolyte, Keeper (the Sanctum behind the
// screen). Then the Last Question, and the Chalice on its plinth, which is
// an egg cup; and lifting it shuts the gate. Nine hoods, a pin, a thumb, a
// sip each. It isn't nice. Nobody knows what to do, until Brother Latch
// owns up to playing pickleball on Tuesdays.
//
// After that they're the Order of the Dink: the big place's pool is drained
// and painted, there's a paddle up every sleeve, and each of them wants a
// game off the kid every day (first to two points, a Vocab word a point).
//
// What it's all gated on is their Vocab words, as the neighbours and the
// Huzz House are. Every hood will hear one word a day, and each said truly
// counts toward the next rank; a rank's Trial (three words in a row, two
// to pass) is tried once a day, and only once some of the day's practice
// is done. Nothing fades and nobody's cross if they stay away (Andrew,
// 2026-11-26: no needs or mood meters).
//
// It's kept with the house (HouseState.cult), done again on another copy
// the way everything is (HouseOp.cult). Where things stand in the town is
// here; what's built is HouseCultLand.swift, who walks about is
// CultCast.swift, what's said is CultScript.swift, and what happens when
// somebody walks up to any of it is CultWalk.swift.

/// How far into the Order somebody is.
enum CultRank: Int, Codable, CaseIterable, Comparable {
    /// Never spoken to them.
    case stranger
    /// Has the pamphlet.
    case seeker
    /// Sent up the hill by Tuttles to join.
    case postulant
    /// Robed: the Long Hall's open.
    case novice
    case acolyte
    /// The Sanctum's open.
    case keeper
    /// Caught, and tasted: it wasn't nice. Tuttles hasn't heard yet.
    case tasted
    /// He's been told, the pool's a court, and they all want a game.
    case ended

    static func < (a: CultRank, b: CultRank) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .stranger: "Stranger"
        case .seeker: "Seeker"
        case .postulant: "Postulant"
        case .novice: "Novice"
        case .acolyte: "Acolyte"
        case .keeper: "Keeper"
        case .tasted: "The Tasted"
        case .ended: "Life Member"
        }
    }
}

/// How things stand between somebody and the Order.
struct CultState: Codable, Equatable {
    var rank = CultRank.stranger
    /// Words said truly to a hood: one from each of them a day.
    var truths = 0
    /// The day each of them last heard a word, by who.
    var asked: [String: String] = [:]
    /// Things done the once: a candle lit ("candle:3"), a page found ("page:park").
    var marks: [String] = []
    /// The day a Trial was last sat, passed or not.
    var tried: String?
    /// How it ended: "tasted".
    var ending: String?
    /// Wearing the robe just now.
    var robed = false
    /// The day they took the pamphlet.
    var began: String?
    /// Games of pickleball won off the hoods, and the day each of them was last beaten.
    var wins = 0
    var beat: [String: String] = [:]

    init() {}

    // Anything missing is as it would be for somebody who's never been up the hill.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = (try? c.decode(CultRank.self, forKey: .rank)) ?? .stranger
        truths = (try? c.decode(Int.self, forKey: .truths)) ?? 0
        asked = (try? c.decode([String: String].self, forKey: .asked)) ?? [:]
        marks = (try? c.decode([String].self, forKey: .marks)) ?? []
        tried = try? c.decode(String.self, forKey: .tried)
        ending = try? c.decode(String.self, forKey: .ending)
        robed = (try? c.decode(Bool.self, forKey: .robed)) ?? false
        began = try? c.decode(String.self, forKey: .began)
        wins = (try? c.decode(Int.self, forKey: .wins)) ?? 0
        beat = (try? c.decode([String: String].self, forKey: .beat)) ?? [:]
        // A copy from the build before the Tasting, when it was a Spanner they were sent for and it ended at the
        // hydrant: whoever got that far is a Keeper who's been sent for the Chalice, with the Tasting still to come.
        // (What they were paid for those ranks then, they aren't paid again.)
        if let n = marks.firstIndex(of: HouseCult.spanner), !marks.contains(HouseCult.chalice) {
            marks[n] = HouseCult.chalice
            if rank >= .tasted { rank = .keeper; ending = nil }
        }
    }

    func did(_ mark: String) -> Bool { marks.contains(mark) }

    /// How many of the nave's candles are lit, and of the Book's pages are back.
    var candles: Int { HouseCult.candles.indices.filter { did(HouseCult.candle($0)) }.count }
    var pages: Int { HouseCult.pages.filter { did(HouseCult.page($0.id)) }.count }

    /// Whether a hood's heard a word today (or, once it's pickleball, had their game).
    func heard(_ who: String, on day: String) -> Bool { asked[who] == day }
}

/// Something done with the Order: checked as it's done, so one done again on another copy does nothing twice.
enum CultOp: Codable, Equatable {
    case pamphlet(day: String)
    /// Tuttles has read it, and wants somebody up the hill.
    case mission
    /// A word put by one of them, and whether it was said truly.
    case said(who: String, right: Bool, day: String)
    case mark(String)
    /// A Trial sat.
    case tried(day: String)
    case rise(to: CultRank)
    case end(how: String)
    case robe(Bool)
    /// A game of pickleball won off one of them: the game they had that day.
    case won(who: String, day: String)
}

enum HouseCult {
    // MARK: The rules

    /// What somebody's paid on reaching a rank: the once, by key.
    static func reward(_ rank: CultRank) -> (coins: Int, gems: Int) {
        switch rank {
        case .novice: (60, 0)
        case .acolyte: (80, 1)
        case .keeper: (100, 2)
        case .tasted: (120, 2)
        case .ended: (200, 5)
        default: (0, 0)
        }
    }

    /// Coins for a word said truly to a hood; and, once it's pickleball, for a game won off one.
    static let wordCoins = 5
    static let gameCoins = 5
    /// A game's the first to this many points: a word a point.
    static let gamePoints = 2

    /// How many words said truly a rank wants, all told.
    static func truths(for rank: CultRank) -> Int {
        switch rank {
        case .novice: 3
        case .acolyte: 8
        case .keeper: 15
        case .tasted: 24
        default: 0
        }
    }

    /// How many words a Trial puts, and how many of them have to be right.
    static let trialWords = 3, trialPass = 2

    /// Whether everything a rank wants has been done, short of its Trial.
    static func ready(_ state: CultState, for rank: CultRank) -> Bool {
        guard rank.rawValue == state.rank.rawValue + 1, state.truths >= truths(for: rank) else { return false }
        switch rank {
        case .acolyte: return state.candles == candles.count
        case .keeper: return state.pages == pages.count
        default: return true
        }
    }

    /// Whether a rank's won by a Trial (the robe's just handed over, and the rest are the story's own steps).
    static func trial(for rank: CultRank) -> Bool { rank == .acolyte || rank == .keeper || rank == .tasted }

    static func candle(_ n: Int) -> String { "candle:\(n)" }
    static func page(_ id: String) -> String { "page:\(id)" }
    /// The Last Question's answered: the Chalice is theirs to fetch off its plinth.
    static let chalice = "chalice"
    /// What the Chalice was, in the build before the Tasting.
    static let spanner = "spanner"

    /// What's to be done next, for their card.
    static func goal(_ state: CultState) -> String {
        let truths = state.truths
        func words(_ rank: CultRank) -> String? {
            let need = Self.truths(for: rank)
            return truths >= need ? nil : "say \(need - truths) more word\(need - truths == 1 ? "" : "s") truly to the hoods"
        }
        switch state.rank {
        case .stranger: return "There are people in hoods up at the big place. One of them's at the foot of the drive, with pamphlets. He's very keen to meet children."
        case .seeker: return "Something's been crossed out in this pamphlet. Somebody ought to see it. He's in the turning circle. He's bolted there."
        case .postulant:
            if let more = words(.novice) { return "Join them: \(more), then ask Brother Wick for a robe. Each hood hears one word a day." }
            return "Ask Brother Wick, at the foot of the drive, for a robe."
        case .novice:
            var steps: [String] = []
            if state.candles < candles.count { steps.append("light the nave's candles (\(state.candles) of \(candles.count))") }
            if let more = words(.acolyte) { steps.append(more) }
            if steps.isEmpty { return "Ask Mother Cinder, in the Long Hall, for the Vigil." }
            return steps.map { $0.capitalizedFirst + ". " }.joined() + "Then Mother Cinder will keep the Vigil with you."
        case .acolyte:
            var steps: [String] = []
            if state.pages < pages.count { steps.append("find the Book's three lost pages (\(state.pages) of \(pages.count)): the park, the museum, the bay") }
            if let more = words(.keeper) { steps.append(more) }
            if steps.isEmpty { return "Ask Brother Vellum, at the lectern, for the Reading." }
            return steps.map { $0.capitalizedFirst + ". " }.joined() + "Then Brother Vellum will hear the Reading."
        case .keeper:
            if state.did(chalice) { return "Fetch the Sacred Chalice from its plinth in the Sanctum. That's all. Probably." }
            if let more = words(.tasted) { return more.capitalizedFirst + ". Then the High Hood, behind the screen, will put the Last Question." }
            return "The High Hood is waiting behind the screen, with the Last Question."
        case .tasted: return "Go and tell Tuttles what the Tasting was. Mind your thumb."
        case .ended: return "The big place's pool is a pickleball court now. Every hood will play you a game a day: first to \(gamePoints) points, a word a point."
        }
    }

    // MARK: The place

    /// The big place's south wing: the Long Hall. Its door's in its east end, on the gravel where the drive comes up.
    static let hall = HouseGround.Box(lo: SIMD2(33, -47), hi: SIMD2(52, -41))
    /// How high the wing stands, how much of that is the walls somebody indoors sees, how high a wall's stub, how
    /// thick the walls, and how wide the doorway and the gate in the screen.
    static let high: Float = 4.6, storey: Float = 3, stub: Float = 0.9, wall: Float = 0.3, doorWide: Float = 1.8
    /// The middle of the doorway, in the east wall, and of the gate in the screen that shuts the Sanctum off.
    static let door = SIMD2<Float>(52, -44)
    static let screen: Float = 39.6
    static let gate = SIMD2<Float>(screen + wall / 2, -44)

    static let sides = ["n", "e", "s", "w"]
    static let upperName = "cult-upper"
    static func wallName(_ side: String, low: Bool = false) -> String { "cult-\(low ? "stub" : "wall")-\(side)" }

    /// The hall's walls, as strips of ground: the east one in two, with the doorway between.
    static let walls: [(side: String, box: HouseGround.Box)] = {
        let lo = hall.lo, hi = hall.hi, t = wall
        return [("n", .init(lo: lo, hi: SIMD2(hi.x, lo.y + t))), ("s", .init(lo: SIMD2(lo.x, hi.y - t), hi: hi)),
                ("w", .init(lo: lo, hi: SIMD2(lo.x + t, hi.y))),
                ("e", .init(lo: SIMD2(hi.x - t, lo.y), hi: SIMD2(hi.x, door.y - doorWide / 2))),
                ("e", .init(lo: SIMD2(hi.x - t, door.y + doorWide / 2), hi: hi))]
    }()

    /// The screen across the hall, with its gate: the nave this side of it, the Sanctum beyond.
    static let screens: [HouseGround.Box] = [
        .init(lo: SIMD2(screen, hall.lo.y), hi: SIMD2(screen + wall, gate.y - doorWide / 2)),
        .init(lo: SIMD2(screen, gate.y + doorWide / 2), hi: SIMD2(screen + wall, hall.hi.y)),
    ]

    /// The benches, down both sides of the nave: where each one's middle is.
    static let pews: [SIMD2<Float>] = [42.6, 44.6, 46.6, 48.6].flatMap { x in [SIMD2<Float>(x, -45.75), SIMD2(x, -42.25)] }
    static let pewSize = SIMD2<Float>(0.55, 1.5)

    /// The nave's seven candles, on their stands at the ends of the benches.
    static let candles: [SIMD2<Float>] = [SIMD2(41.6, -45.2), SIMD2(43.6, -45.2), SIMD2(45.6, -45.2), SIMD2(47.6, -45.2),
                                          SIMD2(41.6, -42.8), SIMD2(43.6, -42.8), SIMD2(45.6, -42.8)]
    /// How high a candle's flame is off the floor.
    static let flameHigh: Float = 1.46

    /// What stands in the hall: the lectern, the pegs, the table, the valve, the Chalice's plinth, the shelf of milk.
    static let lectern = SIMD2<Float>(50.3, -42.35), pegs = SIMD2<Float>(50.4, -46.45)
    static let altar = SIMD2<Float>(36.6, -44), valve = SIMD2<Float>(34.6, -44), plinth = SIMD2<Float>(35.0, -42.2), milk = SIMD2<Float>(36.6, -46.3)
    /// Braziers, either side of the door outside, and the notice by it.
    static let braziers: [SIMD2<Float>] = [SIMD2(53.0, -45.7), SIMD2(53.0, -42.3)]
    static let notice = SIMD2<Float>(53.4, -46.6)

    /// Things to walk up to and look at: indoors (`inside`), or out. Where they'd stand to, and what the button says.
    static let looks: [(id: String, label: String, at: SIMD2<Float>, inside: Bool, symbol: String)] = [
        ("notice", "Read the notice", notice + SIMD2(0.5, 0.6), false, "doc.text.fill"),
        ("book", "Read the Book of Drips", lectern + SIMD2(-0.9, -0.3), true, "book.fill"),
        ("pegs", "Look at the robes", pegs + SIMD2(-0.6, 0.9), true, "tshirt.fill"),
        ("milk", "Look at the shelf", milk + SIMD2(0, 0.9), true, "eye.fill"),
        ("valve", "Look at the Elder Valve", valve + SIMD2(0.9, 1.0), true, "eye.fill"),
        ("table", "Look at the table", altar + SIMD2(0.85, -1.0), true, "eye.fill"),
    ]

    /// Where they're stood when the gate shuts, and the ring the hoods make round them: the hall's own three, and
    /// the six from out of doors, who nobody heard come in.
    static let captive = SIMD2<Float>(38.6, -44)
    static let ring: [(id: String, at: SIMD2<Float>)] = [
        ("cinder", SIMD2(38.2, -42.5)), ("vellum", SIMD2(38.2, -45.5)), ("wick", SIMD2(37.3, -42.6)), ("ember", SIMD2(39.1, -42.7)),
        ("tallow", SIMD2(37.3, -45.4)), ("moth", SIMD2(39.1, -45.3)), ("latch", SIMD2(39.15, -43.5)), ("quill", SIMD2(39.15, -44.6)),
    ]

    // MARK: The court

    /// The big place's pool, which is the Order's pickleball court once they've given up the other thing: the net's
    /// across its middle, the kid's end is the east one (nearest the gravel), and whoever's playing them has the west.
    static let court = HouseTown.pool
    static let courtMid = (court.lo + court.hi) / 2
    static let courtEast = SIMD2<Float>(courtMid.x + 3.3, courtMid.y), courtWest = SIMD2<Float>(courtMid.x - 3.3, courtMid.y)
    /// Where anybody not playing stands to watch: along the north side.
    static let sidelines: [SIMD2<Float>] = [SIMD2(courtMid.x - 1.2, court.lo.y - 0.45), SIMD2(courtMid.x + 1.2, court.lo.y - 0.45)]
    /// The two of them who are on it whenever nobody else is.
    static let regulars = ["ember", "tallow"]
    /// The club's board, by the east end, and where it's read from.
    static let board = SIMD2<Float>(court.hi.x + 1.3, court.lo.y - 0.35)
    static let boardLook = board + SIMD2(0.5, 1.0)

    /// The courtyard it's in, between the hall and the rest of the big place: the hall's opened up for whoever's in
    /// it, once it's a court, or the game would be played behind a wall (HouseScene.swift).
    static let yard = HouseGround.Box(lo: SIMD2(hall.lo.x, court.lo.y - 1), hi: SIMD2(court.hi.x + 4, hall.lo.y))

    /// What a court puts in the way: its net, and the post of its board. (The pool it was is HouseTown's.)
    static let courtPosts: [HouseGround.Post] = {
        var posts: [HouseGround.Post] = [.init(at: board, radius: 0.2)]
        var z = court.lo.y + 0.1
        while z < court.hi.y { posts.append(.init(at: SIMD2(courtMid.x, z), radius: 0.12)); z += 0.2 }
        return posts
    }()

    /// Where the Book's three lost pages blew to.
    static let pages: [(id: String, name: String, at: SIMD2<Float>)] = [
        ("park", "the park", SIMD2(88.5, -46.5)),
        ("museum", "the museum's steps", HouseTown.Place.museum.at + SIMD2(-4.6, 0.9)),
        ("bay", "the bay", SIMD2(-123.2, -31.6)),
    ]

    /// What's in the way of somebody walking, always: the hall's walls, its screen, and what stands in it and by its door.
    static let ground: (posts: [HouseGround.Post], boxes: [HouseGround.Box]) = {
        var posts: [HouseGround.Post] = [], boxes: [HouseGround.Box] = walls.map(\.box) + screens
        for pew in pews { boxes.append(.init(lo: pew - pewSize / 2, hi: pew + pewSize / 2)) }
        for candle in candles { posts.append(.init(at: candle, radius: 0.14)) }
        posts.append(.init(at: lectern, radius: 0.4))
        boxes.append(.init(lo: pegs - SIMD2(0.9, 0.25), hi: pegs + SIMD2(0.9, 0.25)))
        boxes.append(.init(lo: altar - SIMD2(0.45, 0.95), hi: altar + SIMD2(0.45, 0.95)))
        posts.append(.init(at: valve, radius: 0.8))
        posts.append(.init(at: plinth, radius: 0.35))
        boxes.append(.init(lo: milk - SIMD2(1.3, 0.4), hi: milk + SIMD2(1.3, 0.25)))
        for brazier in braziers { posts.append(.init(at: brazier, radius: 0.34)) }
        posts.append(.init(at: notice, radius: 0.2))
        return (posts, boxes)
    }()

    /// What shuts somebody out who hasn't the rank: the door, and the gate in the screen.
    static func shut(door open: Bool, gate through: Bool) -> [HouseGround.Post] {
        var posts: [HouseGround.Post] = []
        if !open { for z: Float in [-0.55, 0, 0.55] { posts.append(.init(at: SIMD2(door.x - wall / 2, door.y + z), radius: 0.34)) } }
        if !through { for z: Float in [-0.55, 0, 0.55] { posts.append(.init(at: SIMD2(gate.x, gate.y + z), radius: 0.34)) } }
        return posts
    }

    /// Whether somebody's in the Sanctum: beyond the screen.
    static func inSanctum(_ p: SIMD2<Float>) -> Bool { hall.holds(p) && p.x < screen }

    // MARK: Who's who

    struct Member: Equatable, Identifiable {
        let id: String
        let name: String
        /// What they're robed in, and its trim.
        let robe: String
        let trim: String
        let tall: Float
        /// Where they walk: up and down these, one after another and back. One point, and they stand there.
        let path: [SIMD2<Float>]
        /// In the hall: only met by somebody who's in it too.
        var inside = false
        /// What they carry, if anything: "candle", "pamphlets", "book", "quill".
        var carries: String?
    }

    static let members: [Member] = {
        let gate = HouseTown.drive[0].at
        // (Sister Quill sits by Tuttles: a little round the verge from him, out of the road.)
        let hydrant = HouseTuttles.spot, out = simd_normalize(hydrant)
        let quill = hydrant + out * 0.9 + SIMD2(-out.y, out.x) * 2.0
        return [
            Member(id: "wick", name: "Brother Wick", robe: "5a3566", trim: "e2c36a", tall: 1.62,
                   path: [gate + SIMD2(-0.75, -2.4), gate + SIMD2(-0.75, -6.6)], carries: "pamphlets"),
            Member(id: "latch", name: "Brother Latch", robe: "3f2a4a", trim: "8c8496", tall: 1.82, path: [SIMD2(52.9, -42.95)]),
            Member(id: "ember", name: "Sister Ember", robe: "6b2f4f", trim: "f0a35a", tall: 1.55,
                   path: [SIMD2(55.6, -42.3), SIMD2(62.6, -42.4), SIMD2(63.6, -47.2), SIMD2(59.6, -48.9)]),
            Member(id: "tallow", name: "Brother Tallow", robe: "4a2f5c", trim: "fff1b8", tall: 1.7,
                   path: [SIMD2(54.7, -48.9), SIMD2(54.7, -51.3), SIMD2(63.6, -51.3)], carries: "candle"),
            Member(id: "moth", name: "Sister Moth", robe: "3b3350", trim: "b9b3d6", tall: 1.5, path: [SIMD2(35.2, -39.9), SIMD2(50.2, -39.9)]),
            Member(id: "quill", name: "Sister Quill", robe: "55305a", trim: "f6efd9", tall: 1.52, path: [quill], carries: "quill"),
            Member(id: "cinder", name: "Mother Cinder", robe: "7a1f2a", trim: "e2c36a", tall: 1.75,
                   path: [SIMD2(41.3, -44.05), SIMD2(48.9, -44.05)], inside: true),
            Member(id: "vellum", name: "Brother Vellum", robe: "4f4436", trim: "d9c9a0", tall: 1.58, path: [lectern + SIMD2(-0.75, 0.55)], inside: true,
                   carries: "book"),
            Member(id: "hood", name: "The High Hood", robe: "17131c", trim: "e2c36a", tall: 1.95, path: [SIMD2(37.75, -44)], inside: true),
        ]
    }()

    static func member(_ id: String) -> Member? { members.first { $0.id == id } }

    /// Who'll hear a word from somebody of this rank: the hoods out of doors from the start, the hall's once it's
    /// open, the High Hood once the screen is. (Once they've had their taste, it's games they want, not words.)
    static func hears(_ member: Member, _ rank: CultRank) -> Bool {
        guard rank >= .postulant, rank < .tasted else { return false }
        if member.id == "hood" { return rank >= .keeper }
        return !member.inside || rank >= .novice
    }

    /// Who'll play somebody a game of pickleball: all of them, once the pool's a court.
    static func plays(_ member: Member, _ rank: CultRank) -> Bool { rank == .ended }
}

// MARK: Kept with the house

extension HouseState {
    /// How things stand with the Order, for somebody who's never been near it too.
    var order: CultState { cult ?? CultState() }

    /// A copy that's come back from a device on an older build knows nothing of the Order, and has dropped it:
    /// taken again from the copy here, which still has it.
    mutating func keepCult(from mine: HouseState) {
        if cult == nil, mine.cult != nil { cult = mine.cult }
    }

    /// Do something with the Order. Each is checked as it's done, so one done again on another copy does nothing twice.
    mutating func apply(_ op: CultOp) {
        var c = order
        defer { if c != order { cult = c } }
        switch op {
        case .pamphlet(let day):
            guard c.rank == .stranger else { return }
            c.rank = .seeker
            c.began = day
        case .mission:
            guard c.rank == .seeker else { return }
            c.rank = .postulant
        case .said(let who, let right, let day):
            // (A word heard; or, once it's pickleball, the day's game with them begun: `right` is nothing to that.)
            guard let member = HouseCult.member(who), !c.heard(who, on: day) else { return }
            if HouseCult.hears(member, c.rank) {
                c.asked[who] = day
                if right { c.truths += 1 }
            } else if HouseCult.plays(member, c.rank) {
                c.asked[who] = day
            }
        case .won(let who, let day):
            guard HouseCult.member(who) != nil, c.rank == .ended, c.heard(who, on: day), c.beat[who] != day else { return }
            c.beat[who] = day
            c.wins += 1
        case .mark(var mark):
            // (The Spanner, from a copy on the build before the Tasting, is the Chalice.)
            if mark == HouseCult.spanner { mark = HouseCult.chalice }
            guard !c.did(mark) else { return }
            // (A candle's a Novice's to light, a page an Acolyte's to find, the Chalice a Keeper's to be sent for.)
            if mark.hasPrefix("candle:"), c.rank < .novice { return }
            if mark.hasPrefix("page:"), c.rank < .acolyte { return }
            if mark == HouseCult.chalice, c.rank < .keeper || c.truths < HouseCult.truths(for: .tasted) { return }
            c.marks.append(mark)
        case .tried(let day):
            c.tried = day
        case .rise(let rank):
            guard HouseCult.ready(c, for: rank), rank < .ended else { return }
            // (The Chalice is sent for before it's lifted.)
            if rank == .tasted, !c.did(HouseCult.chalice) { return }
            c.rank = rank
            if rank == .novice { c.robed = true }
        case .end:
            // (However a copy on the build before the Tasting says it ended, it's the one ending now.)
            guard c.rank == .tasted else { return }
            c.rank = .ended
            c.ending = "tasted"
        case .robe(let on):
            guard c.rank >= .novice else { return }
            c.robed = on
        }
    }
}
