import Foundation
import Observation
import MasonKit
import Supabase

// The purse and the house, for one kid, kept on the phone. Coins and gems are
// won in Vocab and Math (Shared/HousePay.swift) and spent here: gems on
// rooms, coins on what goes in them (HouseCatalog.swift) and on what's done
// about the town (HouseWalkabout.swift: presents, seeds, tools, the town's
// projects). With them is what they carry and what they've planted. None of
// it waits on the network.
// When there is one, the whole of it goes up (/tuttles/api/house/sync,
// src/lib/tuttles/house.ts), so a new phone gets it back and so the other
// house on the street can be seen; the brothers' houses come back, and are
// kept, so the street is there with no connection too.

/// Something growing in a plot of the garden (HouseGarden.swift).
struct HousePlant: Codable, Equatable {
    /// What it is ("tulip", "carrot").
    var kind: String
    /// The day it went in.
    var planted: String
    /// The days it's been watered, by anyone. It grows a stage for each.
    var watered: [String] = []
    /// Whoever else has watered it (their house, as the town knows it): once anyone has, it comes up gold.
    var friends: [String] = []

    init(kind: String, planted: String, watered: [String] = [], friends: [String] = []) {
        (self.kind, self.planted, self.watered, self.friends) = (kind, planted, watered, friends)
    }

    // (Never watered, it's kept with nothing said of water: that still reads.)
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(String.self, forKey: .kind)
        planted = try c.decode(String.self, forKey: .planted)
        watered = (try? c.decode([String].self, forKey: .watered)) ?? []
        friends = (try? c.decode([String].self, forKey: .friends)) ?? []
    }
}

/// A house and its purse: what goes to the website.
struct HouseState: Codable, Equatable {
    /// Something paid in, for the parents to see where it came from.
    struct Paid: Codable, Equatable {
        let day: String
        /// "vocab", "math" or "start".
        let from: String
        var coins: Int
        var gems: Int
    }

    var coins = 0
    var gems = 0
    /// Everything ever paid in.
    var earned = 0
    var gemsEarned = 0
    /// The rooms that are theirs, in the order they got them.
    var rooms: [String] = [HouseCatalog.first]
    /// Everything bought.
    var owned: [String] = []
    /// What's in each spot ("bedroom.bed"), by the thing's id.
    var placed: [String: String] = [:]
    /// What's been paid for already ("chest:…", "boss:3", "mathgem:2026-11-26"), newest last.
    var paid: [String] = []
    /// What each day brought from each game, newest last.
    var days: [Paid] = []
    /// Which way of paying it was kept under. 1 was the first (big numbers,
    /// back pay); a house from before `HouseState.economy` starts again.
    var economy = HouseState.economy
    /// Where each of their rooms stood when a house was a stack of square
    /// rooms: [across, floor, back]. Kept as it was, for a phone that hasn't
    /// been updated; nothing here reads it.
    var cells: [String: [Int]] = [HouseCatalog.first: [0, 0, 0]]
    /// Where each of their rooms stands, and the hall, and what's in the yard (HouseLayout.swift): [x, z, floor, turn].
    var plots: [String: [Int]] = HouseState.settled([HouseCatalog.first], from: [:], field: false)
    /// How much land is theirs: 0 the lot, 1 the back field too.
    var land = 0
    /// How `plots` is measured: 2, from the north-west corner of all the land a
    /// house can have. (Before there was a back field it was from the lot's own
    /// corner, `HouseLayout.back` metres further south; a house kept that way has no `grid`.)
    var grid = HouseState.grid
    /// What they'd called the pets they'd bought, while pets were bought. Nothing reads it now.
    var names: [String: String] = [:]
    /// What they've done in the games, for the shelf that shows it (HouseEarned.swift): "words" known by
    /// heart in Vocab, "mathDays" the goal's been reached in Math, "streak" the days in a row.
    var feats: [String: Int] = [:]
    /// The one-off gifts they've had ("start": the coins to build with on the first day; "gems": the gems
    /// to build with; "pets": the gems back for pets that were bought), kept apart from `paid`, which
    /// forgets its oldest keys, so nothing here is ever given twice.
    var gifts: [String] = []
    /// What they're carrying, by what it is and how many: "find:acorn", "seed:tulip", "treat".
    var pockets: [String: Int] = [:]
    /// Every kind of thing they've ever picked up about the town, and how many of each (HouseFinds.swift).
    var found: [String: Int] = [:]
    /// What's been done that's only done once: a find picked up ("pick:2026-11-30:4"), a present opened
    /// ("got:<its id>"), a day's treat taken ("treat:vocab:2026-11-30"). Newest last; the oldest are forgotten.
    var done: [String] = []
    /// The tools they've bought: "net", "shovel", "rod".
    var tools: [String] = []
    /// What's growing in each plot of theirs ("bed.0", "veg.2").
    var garden: [String: HousePlant] = [:]
    /// Which build wrote it: 1 since there's been walking about. A copy with none was written by a build
    /// that knows nothing of pockets, finds, tools or the garden, and has dropped them (`keepWalkabout`).
    var walkabout = HouseState.walkabout
    /// How things stand at the Huzz House (HuzzHearts.swift). Nil until they've been there; and nil in a copy
    /// written by a build that knows nothing of it, which has dropped it (`keepHuzz`).
    var huzz: HuzzState?
    /// How things stand with the Order of the Hum, up at the big place (HouseCult.swift). Nil until they've taken its
    /// pamphlet; and nil in a copy written by a build that knows nothing of it, which has dropped it (`keepCult`).
    var cult: CultState?

    /// The coins every house starts with, so there's something to do straight away (Andrew, 2026-11-27):
    /// the bedroom done up and the deck, say.
    static let startingCoins = 1500
    /// And the gems, since rooms are bought with them now: enough for the second room. Every house has
    /// them once, the ones from before too.
    static let startingGems = 3
    /// How many one-off keys `done` remembers.
    static let remembered = 400
    static let walkabout = 1

    /// The economy of 2026-11-26: coins about a tenth of what they were, no back pay.
    static let economy = 2
    static let grid = 2

    init() {}

    // Anything missing is as it would be in a new house, so an older phone's copy still reads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        coins = (try? c.decode(Int.self, forKey: .coins)) ?? 0
        gems = (try? c.decode(Int.self, forKey: .gems)) ?? 0
        earned = (try? c.decode(Int.self, forKey: .earned)) ?? 0
        gemsEarned = (try? c.decode(Int.self, forKey: .gemsEarned)) ?? 0
        rooms = (try? c.decode([String].self, forKey: .rooms)) ?? [HouseCatalog.first]
        owned = (try? c.decode([String].self, forKey: .owned)) ?? []
        placed = (try? c.decode([String: String].self, forKey: .placed)) ?? [:]
        paid = (try? c.decode([String].self, forKey: .paid)) ?? []
        days = (try? c.decode([Paid].self, forKey: .days)) ?? []
        economy = (try? c.decode(Int.self, forKey: .economy)) ?? 1
        cells = (try? c.decode([String: [Int]].self, forKey: .cells)) ?? [HouseCatalog.first: [0, 0, 0]]
        land = (try? c.decode(Int.self, forKey: .land)) ?? 0
        names = (try? c.decode([String: String].self, forKey: .names)) ?? [:]
        feats = (try? c.decode([String: Int].self, forKey: .feats)) ?? [:]
        gifts = (try? c.decode([String].self, forKey: .gifts)) ?? []
        pockets = (try? c.decode([String: Int].self, forKey: .pockets)) ?? [:]
        found = (try? c.decode([String: Int].self, forKey: .found)) ?? [:]
        done = (try? c.decode([String].self, forKey: .done)) ?? []
        tools = (try? c.decode([String].self, forKey: .tools)) ?? []
        garden = (try? c.decode([String: HousePlant].self, forKey: .garden)) ?? [:]
        walkabout = (try? c.decode(Int.self, forKey: .walkabout)) ?? 0
        huzz = try? c.decode(HuzzState.self, forKey: .huzz)
        cult = try? c.decode(CultState.self, forKey: .cult)
        var kept = (try? c.decode([String: [Int]].self, forKey: .plots)) ?? [:]
        // A house from before the back field: everything's that much further south on the land now.
        if ((try? c.decode(Int.self, forKey: .grid)) ?? 1) < HouseState.grid {
            kept = kept.mapValues { $0.count == 4 ? [$0[0], $0[1] + HouseLayout.back, $0[2], $0[3]] : $0 }
        }
        grid = HouseState.grid
        // A house from before rooms had sizes, or one that's got muddled, gets them put somewhere that holds together.
        plots = HouseState.settled(rooms, from: kept, field: land > 0)
    }

    private static func settled(_ rooms: [String], from kept: [String: [Int]], field: Bool) -> [String: [Int]] {
        HouseLayout.settle(rooms, from: kept.compactMapValues { HousePlot($0) }, field: field).mapValues(\.kept)
    }

    /// The back field's theirs.
    var field: Bool { land > 0 }

    // MARK: Reading it

    /// Everything standing in the house and where: their rooms, the hall, and the landing once anything's upstairs.
    var layout: [String: HousePlot] { HouseLayout.standing(rooms, plots.compactMapValues { HousePlot($0) }) }

    /// Theirs to decorate: a room they've bought, or the hall and landing every house has.
    func has(room: String) -> Bool { rooms.contains(room) || (HouseLayout.fixture(room) && layout[room] != nil) }

    /// Where a room of theirs stands.
    func plot(of room: String) -> HousePlot? { layout[room] }

    /// The floors their house has, lowest first.
    var floors: [Int] { Set(layout.values.map(\.floor)).sorted() }

    /// Somewhere a room could go to start with: one to buy, or one of theirs to move.
    func place(for room: String) -> HousePlot? {
        if let p = plot(of: room) { return p }
        return HouseLayout.place(for: room, in: layout.filter { $0.key != HouseLayout.landing }, field: field)
    }

    /// With a room put there, a door of its that would be behind something: whose things, if it's the
    /// other room's (nil: its own). Nil if every door of its is clear, or it's somewhere it can't go.
    func blockedDoor(putting room: String, at p: HousePlot) -> (blocked: Bool, by: String?) {
        var trial = plots.compactMapValues { HousePlot($0) }
        trial[room] = p
        let all = HouseLayout.standing(rooms.contains(room) || HouseLayout.fixture(room) ? rooms : rooms + [room], trial)
        guard HouseLayout.problem(all, field: field) == nil else { return (false, nil) }
        let own = Set(HouseLayout.doors(of: room).map { HouseLayout.edge(room, p, $0) })
        for way in HouseLayout.doorways(all, floor: p.floor) where !way.clear && (way.a == room || way.b == room) {
            return (true, own.contains(way.edge) ? (way.a == room ? way.b : way.a) : nil)
        }
        return (false, nil)
    }

    /// The nearest place to where a room's being held that it could go on a floor, if there is one.
    func place(for room: String, on floor: Int, near: HousePlot) -> HousePlot? {
        var others = layout.filter { $0.key != HouseLayout.landing && $0.key != room }
        // (With that room out of it, there may be nothing upstairs any more.)
        others = HouseLayout.standing(Array(others.keys), others).filter { $0.key != HouseLayout.landing }
        return HouseLayout.place(for: room, in: others, field: field, on: floor, near: near)
    }

    /// What would be wrong with the house with a room put there (one of theirs moved, or one being bought).
    func problem(putting room: String, at p: HousePlot) -> HouseLayout.Problem? {
        var trial = plots.compactMapValues { HousePlot($0) }
        trial[room] = p
        return HouseLayout.problem(HouseLayout.standing(rooms.contains(room) || HouseLayout.fixture(room) ? rooms : rooms + [room], trial), field: field)
    }

    func owns(_ item: HouseItem) -> Bool { item.free || owned.contains(item.id) }

    /// What's in a spot: what they put there, or what it came with.
    func item(in spot: HouseSpot, of room: String) -> HouseItem? {
        if let id = placed[HouseCatalog.key(room, spot.id)] {
            // "" is a spot they've emptied.
            return id.isEmpty ? nil : spot.items.first { $0.id == id } ?? spot.starter
        }
        return spot.starter
    }

    /// The spots of a room that can be chosen for now: not one for what stands on something, with nothing there to stand on.
    func spots(of room: HouseRoom) -> [HouseSpot] {
        room.spots.filter { spot in
            guard case .on(let base) = spot.place else { return true }
            return room.spot(base).map { item(in: $0, of: room.id) != nil } ?? false
        }
    }

    /// Whether a spot's as it came: nothing in it, or only what it started with.
    func untouched(_ spot: HouseSpot, of room: String) -> Bool {
        guard let item = item(in: spot, of: room) else { return true }
        return item == spot.starter
    }

    /// Spots with something in them, over all the spots of the rooms they have: how furnished it is.
    var filled: (Int, Int) {
        var have = 0, of = 0
        for room in HouseCatalog.everything where has(room: room.id) {
            for spot in room.spots where spot.starter == nil {
                of += 1
                if item(in: spot, of: room.id) != nil { have += 1 }
            }
        }
        return (have, of)
    }

    /// Rooms had at the going rate, the first included. (Not what has a price of its own: the three odd rooms, the yard's things.)
    var ladderRooms: Int { rooms.filter { HouseCatalog.room($0).map { $0.gems == 0 && $0.coins == 0 } ?? false }.count }

    /// What a room costs: gems, its own number of them or what the next room costs now. A thing for the yard is coins.
    func price(of room: HouseRoom) -> (coins: Int, gems: Int) {
        room.gems > 0 ? (0, room.gems) : room.coins > 0 ? (room.coins, 0) : (0, HouseCatalog.roomPrice(owned: ladderRooms))
    }

    func canAfford(coins: Int, gems: Int) -> Bool { self.coins >= coins && self.gems >= gems }

    // MARK: Changing it

    /// Pay something in, once for each key. False if that key's been paid.
    @discardableResult
    mutating func pay(key: String, coins: Int, gems: Int, from: String, day: String) -> Bool {
        guard !paid.contains(key) else { return false }
        paid.append(key)
        if paid.count > 600 { paid.removeFirst(paid.count - 600) }
        add(coins: coins, gems: gems, from: from, day: day)
        return true
    }

    /// Give the coins to start with, if they've not had them. True if they were given now.
    @discardableResult
    mutating func giveStart(day: String) -> Bool {
        guard !gifts.contains("start") else { return false }
        gifts.append("start")
        add(coins: HouseState.startingCoins, gems: 0, from: "start", day: day)
        return true
    }

    /// Give the gems to start with, if they've not had them. True if they were given now.
    @discardableResult
    mutating func giveGems(day: String) -> Bool {
        guard !gifts.contains("gems") else { return false }
        gifts.append("gems")
        add(coins: 0, gems: HouseState.startingGems, from: "start", day: day)
        return true
    }

    /// Pets aren't bought any more (Andrew, 2026-11-29): any they'd bought are gone from their rooms, and
    /// the gems each cost are back in the purse. How many gems came back; nil if it's been done already.
    @discardableResult
    mutating func returnPets() -> Int? {
        guard !gifts.contains("pets") else { return nil }
        gifts.append("pets")
        var back = 0
        for id in owned { back += HouseCatalog.retiredPets[id] ?? 0 }
        owned.removeAll { HouseCatalog.retiredPets[$0] != nil }
        for key in Array(placed.keys) where key.hasSuffix(".pet") { placed[key] = nil }
        names = [:]
        // (Given back, not won: it isn't counted as earned.)
        gems += back
        return back
    }

    /// Pay something in that has no key: Math's answers and stars, as they're won.
    mutating func add(coins: Int, gems: Int, from: String, day: String) {
        guard coins > 0 || gems > 0 else { return }
        self.coins += coins
        self.gems += gems
        earned += coins
        gemsEarned += gems
        if let at = days.lastIndex(where: { $0.day == day && $0.from == from }) {
            days[at].coins += coins
            days[at].gems += gems
        } else {
            days.append(Paid(day: day, from: from, coins: coins, gems: gems))
            if days.count > 90 { days.removeFirst(days.count - 90) }
        }
    }

    /// Buy a room, if it's one to buy and there's enough, and put it there (or
    /// wherever it fits, with nowhere given). True if it's theirs now.
    @discardableResult
    mutating func unlock(_ room: HouseRoom, at p: HousePlot? = nil) -> Bool {
        if has(room: room.id) { return true }
        if let p, problem(putting: room.id, at: p) != nil { return false }
        let price = price(of: room)
        guard canAfford(coins: price.coins, gems: price.gems) else { return false }
        coins -= price.coins
        gems -= price.gems
        rooms.append(room.id)
        if let p { plots[room.id] = p.kept }
        settle()
        return true
    }

    /// Move a room of theirs (or the hall), if the house still holds together. Free.
    @discardableResult
    mutating func move(_ room: String, to p: HousePlot) -> Bool {
        guard rooms.contains(room) || room == HouseLayout.hall, problem(putting: room, at: p) == nil else { return false }
        plots[room] = p.kept
        return true
    }

    /// Every room somewhere, and the house in one piece.
    mutating func settle() { plots = HouseState.settled(rooms, from: plots, field: field) }

    /// Buy the back field, if there's enough. True if it's theirs now.
    @discardableResult
    mutating func buyField() -> Bool {
        if field { return true }
        guard canAfford(coins: HouseCatalog.fieldPrice, gems: 0) else { return false }
        coins -= HouseCatalog.fieldPrice
        land = 1
        return true
    }

    /// Put a thing in its spot, buying it first if it isn't theirs. True if it's there now.
    /// (The outside of the house is always theirs to change.)
    @discardableResult
    mutating func place(_ item: HouseItem, in spot: HouseSpot, of room: String) -> Bool {
        guard has(room: room) || room == HouseCatalog.outside.id, spot.items.contains(item) else { return false }
        if !owns(item) {
            guard canAfford(coins: item.coins, gems: item.gems) else { return false }
            coins -= item.coins
            gems -= item.gems
            owned.append(item.id)
        }
        placed[HouseCatalog.key(room, spot.id)] = item.id
        return true
    }

    /// Take what's in a spot out. It's still theirs. (A spot's own free thing can't be: walls need a colour.)
    mutating func clear(_ spot: HouseSpot, of room: String) {
        guard spot.starter == nil else {
            placed[HouseCatalog.key(room, spot.id)] = nil
            return
        }
        placed[HouseCatalog.key(room, spot.id)] = ""
    }

    // MARK: About the town

    /// Whether something that's only done once has been.
    func did(_ key: String) -> Bool { done.contains(key) }

    /// A copy that's come back from a device on an older build (a phone not yet updated, while the Mac is)
    /// has lost what that build doesn't know to keep: taken again from the copy here, which still has it.
    mutating func keepWalkabout(from mine: HouseState) {
        guard walkabout < HouseState.walkabout else { return }
        (pockets, found, done, tools, garden) = (mine.pockets, mine.found, mine.done, mine.tools, mine.garden)
        walkabout = HouseState.walkabout
    }

    /// Note something that's only done once. False if it had been.
    @discardableResult
    mutating func mark(_ key: String) -> Bool {
        guard !done.contains(key) else { return false }
        done.append(key)
        if done.count > HouseState.remembered { done.removeFirst(done.count - HouseState.remembered) }
        return true
    }

    /// How many of something they're carrying.
    func carrying(_ what: String) -> Int { pockets[what] ?? 0 }

    /// Put something in their pockets, or (a negative number) take it out. Never fewer than none.
    mutating func pocket(_ what: String, by n: Int) {
        let now = max(0, carrying(what) + n)
        pockets[what] = now == 0 ? nil : now
    }

    /// Spend coins on something that isn't kept in the house: a present, a share of a town project. False with too few.
    @discardableResult
    mutating func spend(coins n: Int) -> Bool {
        guard n >= 0, coins >= n else { return false }
        coins -= n
        return true
    }

    /// Pick something up about the town, once for each key: into their pockets, and counted. False if it had been.
    @discardableResult
    mutating func find(_ kind: String, key: String) -> Bool {
        guard mark(key) else { return false }
        pocket("find:\(kind)", by: 1)
        found[kind, default: 0] += 1
        return true
    }

    /// Buy a tool, the once. True if it's theirs now.
    @discardableResult
    mutating func buy(tool: String, coins n: Int) -> Bool {
        if tools.contains(tool) { return true }
        guard spend(coins: n) else { return false }
        tools.append(tool)
        return true
    }

    /// Put something in an empty plot: a seed from their pockets (`coins` 0), or one bought now. True if it's in.
    @discardableResult
    mutating func plant(_ kind: String, in plot: String, day: String, coins n: Int) -> Bool {
        guard garden[plot] == nil else { return false }
        if n > 0 { guard spend(coins: n) else { return false } } else {
            guard carrying("seed:\(kind)") > 0 else { return false }
            pocket("seed:\(kind)", by: -1)
        }
        garden[plot] = HousePlant(kind: kind, planted: day)
        return true
    }

    /// Water what's in a plot, for a day: by them, or by someone visiting (`by`, their house). True if there was anything new in it.
    @discardableResult
    mutating func water(_ plot: String, day: String, by friend: String? = nil) -> Bool {
        guard var plant = garden[plot], day >= plant.planted else { return false }
        let was = plant
        if !plant.watered.contains(day) { plant.watered.append(day) }
        if let friend, !plant.friends.contains(friend) { plant.friends.append(friend) }
        garden[plot] = plant
        return plant != was
    }

    /// Take what's grown out of a plot, for whatever it pays (nothing, for a flower that's over).
    @discardableResult
    mutating func harvest(_ plot: String, coins n: Int, day: String) -> Bool {
        guard garden[plot] != nil else { return false }
        garden[plot] = nil
        add(coins: n, gems: 0, from: "garden", day: day)
        return true
    }

    /// Take in something given: a thing for the house is theirs from now. Once for each key.
    @discardableResult
    mutating func receive(item: String?, key: String) -> Bool {
        guard mark(key) else { return false }
        if let item, HouseCatalog.item(item) != nil, !owned.contains(item) { owned.append(item) }
        return true
    }

    /// A treat for the pets, earned by a day's practice: once for each key.
    @discardableResult
    mutating func earnTreat(key: String) -> Bool {
        guard mark(key) else { return false }
        pocket("treat", by: 1)
        return true
    }
}

/// Something done to the house on this device, kept until the website has it.
/// A kid plays on more than one (Oscar's phone and the family Mac): when the
/// website's house has moved on meanwhile, what was done here is done again on
/// top of it (`HouseStore.sync`), rather than one copy wiping out the other.
/// Done again, each is checked as it was the first time: a key paid there
/// already isn't paid twice, and coins spent there can't be spent again here.
enum HouseOp: Codable, Equatable {
    case pay(key: String, coins: Int, gems: Int, from: String, day: String)
    case add(coins: Int, gems: Int, from: String, day: String)
    case start(day: String)
    /// A house from an old economy, started again.
    case restart
    case unlock(room: String, plot: [Int]?)
    case move(room: String, plot: [Int])
    case field
    case place(item: String, spot: String, room: String)
    case clear(spot: String, room: String)
    case name(pet: String, name: String)
    case feats([String: Int])
    case gems(day: String)
    case petsBack
    case spend(coins: Int)
    case pocket(what: String, by: Int)
    case mark(key: String)
    case find(kind: String, key: String)
    case tool(String, coins: Int)
    case plant(kind: String, plot: String, day: String, coins: Int)
    case water(plot: String, day: String, by: String?)
    case harvest(plot: String, coins: Int, day: String)
    case receive(item: String?, key: String)
    case treat(key: String)
    /// Something done at the Huzz House (HuzzHearts.swift).
    case huzz(HuzzOp)
    /// Something done with the Order of the Hum (HouseCult.swift).
    case cult(CultOp)
}

extension HouseState {
    /// Do something again that was done on another copy of the house.
    mutating func apply(_ op: HouseOp) {
        func room(_ id: String) -> HouseRoom? { id == HouseCatalog.outside.id ? HouseCatalog.outside : HouseCatalog.room(id) }
        switch op {
        case .pay(let key, let coins, let gems, let from, let day):
            pay(key: key, coins: coins, gems: gems, from: from, day: day)
        case .add(let coins, let gems, let from, let day):
            add(coins: coins, gems: gems, from: from, day: day)
        case .start(let day):
            giveStart(day: day)
        case .restart:
            if economy < HouseState.economy { self = HouseState() }
        case .unlock(let id, let plot):
            // Where it was put may have been taken there meanwhile: it's still theirs, wherever it fits.
            if let r = room(id), !unlock(r, at: plot.flatMap(HousePlot.init)) { unlock(r) }
        case .move(let id, let plot):
            if let p = HousePlot(plot) { move(id, to: p) }
        case .field:
            if !field { buyField() }
        case .place(let item, let spot, let id):
            if let r = room(id), let s = r.spots.first(where: { $0.id == spot }), let i = HouseCatalog.item(item) { place(i, in: s, of: id) }
        case .clear(let spot, let id):
            if let r = room(id), let s = r.spots.first(where: { $0.id == spot }) { clear(s, of: id) }
        case .name:
            // (Pets had names while there were pets to buy. A phone that hasn't caught up may still send one.)
            break
        case .feats(let mine):
            // What's been done in the games only ever goes up.
            feats.merge(mine) { max($0, $1) }
        case .gems(let day): giveGems(day: day)
        case .petsBack: returnPets()
        case .spend(let coins): spend(coins: coins)
        case .pocket(let what, let by): pocket(what, by: by)
        case .mark(let key): mark(key)
        case .find(let kind, let key): find(kind, key: key)
        case .tool(let tool, let coins): buy(tool: tool, coins: coins)
        case .plant(let kind, let plot, let day, let coins): plant(kind, in: plot, day: day, coins: coins)
        case .water(let plot, let day, let by): water(plot, day: day, by: by)
        case .harvest(let plot, let coins, let day): harvest(plot, coins: coins, day: day)
        case .receive(let item, let key): receive(item: item, key: key)
        case .treat(let key): earnTreat(key: key)
        case .huzz(let op): apply(op)
        case .cult(let op): apply(op)
        }
    }
}

/// One house on the street: whose, and how it stands.
struct HouseNeighbour: Codable, Equatable, Identifiable {
    let kid: String
    let name: String
    let me: Bool
    var state: HouseState?
    /// How they look, from Math (MathLook).
    var look: MathLook?
    var id: String { kid }
}

@MainActor
@Observable
final class HouseStore {
    static let shared = HouseStore()

    private struct Saved: Codable {
        var rev = 0
        var state = HouseState()
        var name: String?
        var street: [HouseNeighbour] = []
        /// What's been done here since the website last had this house, oldest first.
        var pending: [HouseOp] = []
        /// The rev of the website's house that `pending` was done on top of.
        /// Nil: kept by a build from before there was a log.
        var base: Int? = 0
        /// The town as the website last had it, and what's been done here that it hasn't had yet (HouseTownLog.swift).
        var town = HouseTownState()
        var outbox: [HouseTownEvent] = []

        init() {}

        enum CodingKeys: String, CodingKey { case rev, state, name, street, pending, base, town, outbox }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            rev = try c.decode(Int.self, forKey: .rev)
            state = try c.decode(HouseState.self, forKey: .state)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            street = try c.decodeIfPresent([HouseNeighbour].self, forKey: .street) ?? []
            pending = (try? c.decodeIfPresent([HouseOp].self, forKey: .pending)) ?? []
            base = c.contains(.base) ? try c.decodeIfPresent(Int.self, forKey: .base) : nil
            town = (try? c.decodeIfPresent(HouseTownState.self, forKey: .town)) ?? HouseTownState()
            outbox = (try? c.decodeIfPresent([HouseTownEvent].self, forKey: .outbox)) ?? []
        }
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    @ObservationIgnored private var syncing = false
    /// The last thing paid in, for whatever's on screen to make something of.
    private(set) var lastPaid: (coins: Int, gems: Int, at: Date)?
    /// Gems just given back for pets that had been bought, for the house to say so the once.
    var petsReturned: Int?

    // MARK: Whose

    func open(for owner: UUID, name: String?) {
        stamp += 1
        if self.owner != owner {
            self.owner = owner
            saved = (try? Data(contentsOf: file(owner))).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
            lastPaid = nil
            startAgainIfOld()
            giveStart()
            changeOver()
        }
        if let name, !name.isEmpty { saved.name = name }
    }

    private func file(_ owner: UUID) -> URL {
        let root = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "io.mason.tuttles")
        return root.appending(path: "house").appending(path: owner.uuidString.lowercased() + ".json")
    }

    /// Note something done here, for the website (`HouseOp`), and save.
    private func did(_ op: HouseOp, changed: Bool = true) {
        if case .feats = op, case .feats = saved.pending.last {
            // Only the newest of these counts.
            saved.pending.removeLast()
        }
        saved.pending.append(op)
        save(changed: changed)
    }

    /// Goes up whenever anything kept here changes: for whoever works things out from it to know theirs is stale.
    @ObservationIgnored private(set) var stamp = 0

    private func save(changed: Bool = true) {
        stamp += 1
        if changed { saved.rev += 1 }
        guard let owner, let data = try? JSONEncoder().encode(saved) else { return }
        let url = file(owner)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Read

    var state: HouseState { saved.state }
    var coins: Int { saved.state.coins }
    var gems: Int { saved.state.gems }
    var name: String { saved.name ?? "You" }
    /// The other houses on the street, as last heard.
    var others: [HouseNeighbour] { saved.street.filter { !$0.me } }
    /// Everyone's, theirs first, for the parents.
    var street: [HouseNeighbour] { saved.street }
    /// The town everyone shares, with whatever's been done here and not yet sent counted in.
    var town: HouseTownState { saved.town.with(saved.outbox) }

    /// Something done to somebody else's house, or to the town: kept until the website has it.
    /// `to` is the house it was done to; for a treat, the house of whoever gave it.
    @discardableResult
    func post(_ kind: String, to: String? = nil, data: HouseTownEvent.Data) -> HouseTownEvent? {
        guard let owner else { return nil }
        let event = HouseTownEvent(id: UUID().uuidString.lowercased(), from: owner.uuidString.lowercased(), to: to, kind: kind, data: data, day: MathStore.day())
        saved.outbox.append(event)
        save(changed: false)
        return event
    }

    // MARK: Paying in

    /// Something with a key: paid once however often it's sent. True if it was paid now.
    @discardableResult
    func pay(key: String, coins: Int, gems: Int, from: String) -> Bool {
        let day = MathStore.day()
        guard owner != nil, saved.state.pay(key: key, coins: coins, gems: gems, from: from, day: day) else { return false }
        lastPaid = (coins, gems, Date())
        did(.pay(key: key, coins: coins, gems: gems, from: from, day: day))
        return true
    }

    /// Math's coins as they're won.
    func add(coins: Int, from: String = "math") {
        guard owner != nil, coins > 0 else { return }
        let day = MathStore.day()
        saved.state.add(coins: coins, gems: 0, from: from, day: day)
        did(.add(coins: coins, gems: 0, from: from, day: day))
    }

    /// A house kept under the first economy starts again, empty, under this
    /// one (Andrew, 2026-11-26: no back pay; the houses were a day old). The
    /// rev goes on up, so the website takes this over the old one.
    private func startAgainIfOld() {
        guard owner != nil, saved.state.economy < HouseState.economy else { return }
        saved.state = HouseState()
        did(.restart)
    }

    /// The coins to start with, the once. On a phone that's never had anything this isn't a change of
    /// its own (the rev stays 0), so a reinstall still takes the website's house, and gets them only if
    /// that hasn't had them either.
    private func giveStart() {
        let day = MathStore.day()
        guard owner != nil, saved.state.giveStart(day: day) else { return }
        lastPaid = (HouseState.startingCoins, 0, Date())
        did(.start(day: day), changed: saved.rev > 0)
    }

    /// Rooms are bought with gems now, and pets aren't bought at all (Andrew, 2026-11-29). Every house
    /// gets a few gems to build with, the once, and the gems back for any pets it had. Like the coins to
    /// start with, on a phone that's never had anything neither is a change of its own.
    private func changeOver() {
        guard owner != nil else { return }
        let day = MathStore.day()
        if saved.state.giveGems(day: day) { did(.gems(day: day), changed: saved.rev > 0) }
        if let back = saved.state.returnPets() {
            did(.petsBack, changed: saved.rev > 0)
            if back > 0 { petsReturned = back }
        }
    }

    /// Do something to the house that's one of `HouseOp`'s, and keep it for the website if it changed anything.
    @discardableResult
    func perform(_ op: HouseOp) -> Bool {
        guard owner != nil else { return false }
        var next = saved.state
        next.apply(op)
        guard next != saved.state else { return false }
        saved.state = next
        did(op)
        return true
    }

    /// Take what Vocab has won, once today's questions are done. Until then
    /// it waits in Vocab. A chest from a day that ended without them is lost;
    /// a boss waits for whichever day they're done next.
    func collect(from vocab: VocabLocal?) {
        guard owner != nil, let vocab else { return }
        let earnings = vocab.earnings
        // (A golden day is only ever made by a chest being paid, so there's nothing to look at without one.)
        guard !earnings.isEmpty else { return }
        let overview = vocab.home().overview
        let today = overview?.today ?? vocab.today()
        let lost = earnings.filter { !VocabPay.stillGood($0, today: today) }
        // Whoever isn't set up for Vocab has no questions to wait for.
        let done = overview.map(\.isDoneToday) ?? true
        let paying = earnings.filter { (done || $0.atOnce) && VocabPay.stillGood($0, today: today) }
        var coins = 0, gems = 0
        let day = MathStore.day()
        for e in paying where saved.state.pay(key: e.key, coins: e.coins, gems: e.gems, from: "vocab", day: day) {
            coins += e.coins
            gems += e.gems
            saved.pending.append(.pay(key: e.key, coins: e.coins, gems: e.gems, from: "vocab", day: day))
        }
        // The day's questions done with the day's chests gold (one silver allowed): a golden day.
        if done, VocabPay.golden(vocab.prizes.filter { $0.day == today }.map(\.chest)),
           saved.state.pay(key: VocabPay.goldenKey(today), coins: VocabPay.goldenCoins, gems: 1, from: "vocab", day: day) {
            coins += VocabPay.goldenCoins
            gems += 1
            saved.pending.append(.pay(key: VocabPay.goldenKey(today), coins: VocabPay.goldenCoins, gems: 1, from: "vocab", day: day))
        }
        if coins > 0 || gems > 0 {
            lastPaid = (coins, gems, Date())
            save()
        }
        let settled = Set((lost + paying).map(\.key))
        if !settled.isEmpty { vocab.settle(settled) }
    }

    // MARK: Spending

    @discardableResult
    func unlock(_ room: HouseRoom, at p: HousePlot? = nil) -> Bool {
        guard saved.state.unlock(room, at: p) else { return false }
        did(.unlock(room: room.id, plot: p?.kept))
        return true
    }

    @discardableResult
    func move(_ room: String, to p: HousePlot) -> Bool {
        guard saved.state.move(room, to: p) else { return false }
        did(.move(room: room, plot: p.kept))
        return true
    }

    @discardableResult
    func buyField() -> Bool {
        guard !saved.state.field, saved.state.buyField() else { return false }
        did(.field)
        return true
    }

    /// What they've done in the games, as it now stands. (Nothing's saved again if it's the same.)
    func note(feats: [String: Int]) {
        guard owner != nil, saved.state.feats != feats else { return }
        saved.state.feats = feats
        did(.feats(feats))
    }

    /// The best a kid's likely stanines have been (StanineMark), kept with the feats because, like them, they
    /// only go up and every device should know of them.
    func note(best marks: [String: Int]) {
        note(feats: saved.state.feats.merging(marks) { max($0, $1) })
    }

    @discardableResult
    func place(_ item: HouseItem, in spot: HouseSpot, of room: String) -> Bool {
        guard saved.state.place(item, in: spot, of: room) else { return false }
        did(.place(item: item.id, spot: spot.id, room: room))
        return true
    }

    func clear(_ spot: HouseSpot, of room: String) {
        saved.state.clear(spot, of: room)
        did(.clear(spot: spot.id, room: room))
    }

    // MARK: The website

    private struct Reply: Decodable {
        struct Kept: Codable {
            let rev: Int
            let json: HouseState
        }
        let state: Kept?
        let street: [HouseNeighbour]
        /// Nil from a website that doesn't keep one yet.
        let town: HouseTownState?

        enum Keys: String, CodingKey { case state, street, town }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            state = try? c.decode(Kept.self, forKey: .state)
            town = try? c.decode(HouseTownState.self, forKey: .town)
            // A house this build can't read is left out rather than losing the street.
            struct Loose: Decodable {
                let value: HouseNeighbour?
                init(from decoder: Decoder) throws { value = try? HouseNeighbour(from: decoder) }
            }
            street = ((try? c.decode([Loose].self, forKey: .street)) ?? []).compactMap(\.value)
        }
    }

    /// Send the house up and take the street back. Quietly does nothing with
    /// no connection. In the parents' view nothing is sent: it's only looked at.
    ///
    /// It's two calls. The first asks what the website has. If nothing's
    /// changed there since this device last got through, this house goes up
    /// as it is; if another device has changed it meanwhile, what was done
    /// here (`HouseOp`) is done again on top of theirs and that goes up. So
    /// coins won and things bought on the phone and on the Mac both stay.
    /// True if the website was reached, so this house is as it has it.
    @discardableResult
    func sync(with store: ChatStore) async -> Bool {
        guard !store.isDemo, !syncing else { return false }
        let parents = store.showingParentView
        guard parents || (owner != nil && owner == store.ownerID) else { return false }
        syncing = true
        defer { syncing = false }
        let owner = owner
        // What's been done about the town goes up with the first call, and is taken out of the box once
        // the website's said it has the town: it keeps each by its id, so one sent twice is kept once.
        let sending = parents ? [] : saved.outbox
        guard let first = await post(nil, town: sending, with: store), self.owner == owner else { return false }
        saved.street = first.street
        if let town = first.town {
            saved.town = town
            let sent = Set(sending.map(\.id))
            saved.outbox.removeAll { sent.contains($0.id) }
        }
        if !parents, let sending = rebased(on: first.state) {
            let sentOps = saved.pending.count
            if let second = await post(sending, with: store), self.owner == owner {
                saved.street = second.street
                if let town = second.town { saved.town = town }
                if let newer = second.state, newer.rev > sending.rev {
                    // Another device got there in between: next time, this is done again on top of that.
                } else {
                    // Kept. (Anything done while it was on its way waits for the next time.)
                    saved.pending.removeFirst(min(sentOps, saved.pending.count))
                    saved.base = sending.rev
                }
            }
        }
        save(changed: false)
        startAgainIfOld()
        giveStart()
        changeOver()
        return true
    }

    /// What to send, given the website's house: nil when there's nothing to.
    /// Takes the website's into this one where it's further on.
    private func rebased(on theirs: Reply.Kept?) -> Reply.Kept? {
        guard let theirs else {
            // The website has none: this one, if there's anything to it.
            guard saved.rev > 0 || !saved.pending.isEmpty else { return nil }
            saved.rev = max(saved.rev, 1)
            return .init(rev: saved.rev, json: saved.state)
        }
        // Kept before there was a log: as it was, the further on of the two.
        let legacy = saved.base == nil && saved.rev >= theirs.rev
        if theirs.rev == saved.base || legacy {
            // Nothing's changed there since: this one's the newest, if anything's changed here.
            guard !saved.pending.isEmpty || legacy && saved.rev > theirs.rev else {
                saved.base = theirs.rev
                return nil
            }
            saved.rev = max(saved.rev, theirs.rev + 1)
            return .init(rev: saved.rev, json: saved.state)
        }
        // Another device got further: theirs, with what was done here done again on it. (From a device on a
        // build from before the walkabout, theirs has lost its pockets and its garden: those are kept from here.)
        var merged = theirs.json
        merged.keepWalkabout(from: saved.state)
        merged.keepHuzz(from: saved.state)
        merged.keepCult(from: saved.state)
        for op in saved.pending { merged.apply(op) }
        saved.state = merged
        if merged == theirs.json {
            // Nothing of this one's left to add: theirs as it is.
            saved.rev = theirs.rev
            saved.base = theirs.rev
            saved.pending = []
            return nil
        }
        saved.rev = max(saved.rev, theirs.rev) + 1
        return .init(rev: saved.rev, json: merged)
    }

    /// One call to the website: a house to keep (or none, just to ask), anything done about the town, and what it has back.
    private func post(_ state: Reply.Kept?, town: [HouseTownEvent] = [], with store: ChatStore) async -> Reply? {
        struct Body: Encodable {
            struct Town: Encodable {
                let post: [HouseTownEvent]
            }
            let state: Reply.Kept?
            let town: Town?
        }
        guard let data = try? JSONEncoder().encode(Body(state: store.showingParentView ? nil : state, town: town.isEmpty ? nil : .init(post: town))),
              let token = try? await store.client.auth.session.accessToken else { return nil }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/house/sync"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        store.authorize(&request, token: token, mine: store.playingAsSelf)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        guard let (reply, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Reply.self, from: reply)
    }

    // MARK: For the simulator

    /// Nobody at the Huzz House has ever met them, and nothing's been done there today: for a picture or a test that starts from scratch.
    func forgetHuzz() {
        stamp += 1
        saved.state.huzz = nil
        saved.state.done.removeAll { $0.hasPrefix("hz:") }
        saved.state.paid.removeAll { $0.hasPrefix("hz:") }
    }

    /// Nobody in the Order has ever heard of them: for a picture or a test that starts from scratch. Or (`as`) they're
    /// that far in already, with everything a rank's had to do for it done.
    func forgetCult(as rank: CultRank = .stranger, truths: Int? = nil) {
        stamp += 1
        saved.state.paid.removeAll { $0.hasPrefix("cult:") }
        guard rank > .stranger else { saved.state.cult = nil; return }
        var cult = CultState()
        cult.rank = rank
        cult.truths = truths ?? HouseCult.truths(for: min(rank, .tasted))
        cult.began = "2020-01-01"
        if rank >= .novice { cult.robed = true; cult.marks.append("met:cinder") }
        if rank >= .acolyte { cult.marks += HouseCult.candles.indices.map(HouseCult.candle) + ["met:vellum"] }
        if rank >= .keeper { cult.marks += HouseCult.pages.map { HouseCult.page($0.id) } }
        if rank >= .tasted { cult.marks.append(HouseCult.chalice) }
        if rank == .ended { cult.ending = "tasted" }
        saved.state.cult = cult
    }

    /// `--house-coins 50000 --house-gems 40`: a full purse, to try the shop.
    /// `--house-fill 0`: every room, with each spot's first thing in it (1: its second, and so on).
    func demo(coins: Int?, gems: Int?, fill: Int? = nil, street: [HouseNeighbour], town: HouseTownState? = nil) {
        stamp += 1
        if let town { saved.town = town }
        if let coins { saved.state.coins = coins }
        if let gems { saved.state.gems = gems }
        if let fill {
            // The back field, and every room and yard thing there's somewhere for, one after another.
            saved.state.land = 1
            for room in HouseCatalog.rooms + HouseCatalog.yard where !saved.state.rooms.contains(room.id) {
                guard let p = saved.state.place(for: room.id) else { continue }
                saved.state.rooms.append(room.id)
                saved.state.plots[room.id] = p.kept
            }
            for room in HouseCatalog.everything + [HouseCatalog.outside] { for spot in room.spots {
                let item = spot.items[min(fill, spot.items.count - 1)]
                saved.state.owned.append(item.id)
                saved.state.placed[HouseCatalog.key(room.id, spot.id)] = item.id
            } }
            saved.state.settle()
        }
        saved.street = street
    }
}

extension ChatStore {
    /// Opens Math's things and the purse for whoever the phone is being used
    /// as, and puts in the purse whatever's been won since it last looked.
    /// Cheap to call often: it's how Vocab's coins get there.
    func openHouse() {
        guard !showingParentView else { return }
        let owner = ownerID ?? UUID(uuidString: "00000000-0000-0000-0000-00000000d0e0")!
        let demoName = CommandLine.arguments.contains("--math-oscar") ? "Oscar" : actingKid?.name ?? "Sebastian"
        let name = isDemo ? demoName : actingKid?.name ?? Session.shared.name?.split(separator: " ").first.map(String.init)
        let math = MathStore.shared, house = HouseStore.shared
        let local = vocabOpenLocal()
        math.open(for: owner, name: name, level: local?.base.level)
        house.open(for: owner, name: name)
        house.collect(from: local)
        // What the shelf in their bedroom shows: nothing's taken off it if Vocab can't be read just now.
        var feats = house.state.feats
        feats["mathDays"] = math.goalDays
        // (For the museum: every boss's prize that's been paid in. `paid` forgets its oldest, so it only ever goes up.)
        feats["bosses"] = max(feats["bosses"] ?? 0, house.state.paid.filter { $0.hasPrefix("boss:") }.count)
        if let overview = local?.home().overview {
            feats["words"] = max(feats["words"] ?? 0, overview.parts.mastered, overview.goal?.mastered ?? 0)
            feats["streak"] = max(overview.streak, math.streak)
        } else {
            feats["streak"] = max(feats["streak"] ?? 0, math.streak)
        }
        if let n = CommandLine.arguments.firstIndex(of: "--house-feats").flatMap({ CommandLine.arguments.count > $0 + 1 ? Int(CommandLine.arguments[$0 + 1]) : nil }) {
            feats = ["words": n * 15, "mathDays": n * 2, "streak": n]
        }
        house.note(feats: feats)
    }
}
