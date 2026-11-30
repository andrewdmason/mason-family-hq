import Foundation
import Observation
import MasonKit
import Supabase

// The purse and the house, for one kid, kept on the phone. Coins and gems are
// won in Vocab and Math (Shared/HousePay.swift) and spent here on rooms and
// what goes in them (HouseCatalog.swift). None of it waits on the network.
// When there is one, the whole of it goes up (/tuttles/api/house/sync,
// src/lib/tuttles/house.ts), so a new phone gets it back and so the other
// house on the street can be seen; the brothers' houses come back, and are
// kept, so the street is there with no connection too.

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
    /// What they've called their pets, by the pet's spot ("bedroom.pet").
    var names: [String: String] = [:]
    /// What they've done in the games, for the shelf that shows it (HouseEarned.swift): "words" known by
    /// heart in Vocab, "mathDays" the goal's been reached in Math, "streak" the days in a row.
    var feats: [String: Int] = [:]
    /// The one-off gifts they've had ("start": the coins to build with on the first day), kept apart from
    /// `paid`, which forgets its oldest keys, so nothing here is ever given twice.
    var gifts: [String] = []

    /// The coins every house starts with, so there's something to build straight away (Andrew, 2026-11-27):
    /// the second room and the deck, say, or the bedroom done up.
    static let startingCoins = 1500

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

    /// Rooms bought with coins at the going rate, the first included. (Not what has a price of its own: the yard's things.)
    var coinRooms: Int { rooms.filter { HouseCatalog.room($0).map { $0.gems == 0 && $0.coins == 0 } ?? false }.count }

    /// What a room costs: its gems, or its own price in coins, or what the next room costs now.
    func price(of room: HouseRoom) -> (coins: Int, gems: Int) {
        room.gems > 0 ? (0, room.gems) : room.coins > 0 ? (room.coins, 0) : (HouseCatalog.roomPrice(owned: coinRooms), 0)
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
        case .name(let pet, let name):
            names[pet] = name.isEmpty ? nil : name
        case .feats(let mine):
            // What's been done in the games only ever goes up.
            feats.merge(mine) { max($0, $1) }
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

        init() {}

        enum CodingKeys: String, CodingKey { case rev, state, name, street, pending, base }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            rev = try c.decode(Int.self, forKey: .rev)
            state = try c.decode(HouseState.self, forKey: .state)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            street = try c.decodeIfPresent([HouseNeighbour].self, forKey: .street) ?? []
            pending = (try? c.decodeIfPresent([HouseOp].self, forKey: .pending)) ?? []
            base = c.contains(.base) ? try c.decodeIfPresent(Int.self, forKey: .base) : nil
        }
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    @ObservationIgnored private var syncing = false
    /// The last thing paid in, for whatever's on screen to make something of.
    private(set) var lastPaid: (coins: Int, gems: Int, at: Date)?

    // MARK: Whose

    func open(for owner: UUID, name: String?) {
        if self.owner != owner {
            self.owner = owner
            saved = (try? Data(contentsOf: file(owner))).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
            lastPaid = nil
            startAgainIfOld()
            giveStart()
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

    private func save(changed: Bool = true) {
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

    /// Take what Vocab has won, once today's ten minutes are done. Until then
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
        // Whoever isn't set up for Vocab has no ten minutes to wait for.
        let done = overview.map(\.isDoneToday) ?? true
        let paying = done ? earnings.filter { VocabPay.stillGood($0, today: today) } : []
        var coins = 0, gems = 0
        let day = MathStore.day()
        for e in paying where saved.state.pay(key: e.key, coins: e.coins, gems: e.gems, from: "vocab", day: day) {
            coins += e.coins
            gems += e.gems
            saved.pending.append(.pay(key: e.key, coins: e.coins, gems: e.gems, from: "vocab", day: day))
        }
        // The ten minutes done with every chest of the day gold: a golden day.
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

    /// Call a pet something ("" takes its name away).
    func name(pet key: String, _ name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        saved.state.names[key] = name.isEmpty ? nil : name
        did(.name(pet: key, name: name))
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

        enum Keys: String, CodingKey { case state, street }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            state = try? c.decode(Kept.self, forKey: .state)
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
    func sync(with store: ChatStore) async {
        guard !store.isDemo, !syncing else { return }
        let parents = store.showingParentView
        guard parents || (owner != nil && owner == store.ownerID) else { return }
        syncing = true
        defer { syncing = false }
        let owner = owner
        guard let first = await post(nil, with: store), self.owner == owner else { return }
        saved.street = first.street
        if !parents, let sending = rebased(on: first.state) {
            let sentOps = saved.pending.count
            if let second = await post(sending, with: store), self.owner == owner {
                saved.street = second.street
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
        // Another device got further: theirs, with what was done here done again on it.
        var merged = theirs.json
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

    /// One call to the website: a house to keep (or none, just to ask), and what it has back.
    private func post(_ state: Reply.Kept?, with store: ChatStore) async -> Reply? {
        struct Body: Encodable {
            let state: Reply.Kept?
        }
        guard let data = try? JSONEncoder().encode(Body(state: store.showingParentView ? nil : state)),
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

    /// `--house-coins 50000 --house-gems 40`: a full purse, to try the shop.
    /// `--house-fill 0`: every room, with each spot's first thing in it (1: its second, and so on).
    func demo(coins: Int?, gems: Int?, fill: Int? = nil, street: [HouseNeighbour]) {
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
        let demoName = CommandLine.arguments.contains("--math-oscar") ? "Oscar" : "Sebastian"
        let name = isDemo ? demoName : actingKid?.name ?? Session.shared.name?.split(separator: " ").first.map(String.init)
        let math = MathStore.shared, house = HouseStore.shared
        let local = vocabOpenLocal()
        math.open(for: owner, name: name, level: local?.base.level)
        house.open(for: owner, name: name)
        house.collect(from: local)
        // What the shelf in their bedroom shows: nothing's taken off it if Vocab can't be read just now.
        var feats = house.state.feats
        feats["mathDays"] = math.goalDays
        if let overview = local?.home().overview {
            feats["words"] = max(feats["words"] ?? 0, overview.parts.mastered)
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
