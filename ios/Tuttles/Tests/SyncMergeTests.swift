import XCTest
@testable import Tuttles

/// One kid, two devices (Oscar's phone and the family Mac): what each did to
/// the house and to Math since they last got through is put together, not
/// one copy wiping out the other (HouseOp, MathStore.Wallet.merged).
@MainActor
final class SyncMergeTests: XCTestCase {
    /// A house as the website last had it: the coins to start with, and some to spend.
    private func base() -> HouseState {
        var state = HouseState()
        state.giveStart(day: "2026-11-29")
        state.add(coins: 5000, gems: 20, from: "math", day: "2026-11-29")
        return state
    }

    /// Something in the bedroom that costs coins, and where it goes.
    private func bought(_ n: Int = 0) throws -> (HouseItem, HouseSpot) {
        let room = try XCTUnwrap(HouseCatalog.room("bedroom"))
        let pairs = room.spots.flatMap { spot in spot.items.filter { $0.coins > 0 && $0.gems == 0 }.map { ($0, spot) } }
        XCTAssertGreaterThan(pairs.count, n)
        return pairs[n]
    }

    /// Do on a copy what a device did, noting it as the device does.
    private func play(_ state: inout HouseState, _ ops: [HouseOp]) {
        for op in ops { state.apply(op) }
    }

    func testCoinsAndThingsFromBothDevicesStay() throws {
        let (thing, spot) = try bought()
        let room = try XCTUnwrap(HouseCatalog.rooms.first { $0.id != HouseCatalog.first && $0.gems == 0 })
        // The phone: a chest, and a room.
        var phone = base()
        let phoneOps: [HouseOp] = [.pay(key: "chest:phone", coins: 40, gems: 0, from: "vocab", day: "2026-11-29"),
                                   .unlock(room: room.id, plot: nil)]
        play(&phone, phoneOps)
        // The Mac: another chest, and a thing for the bedroom.
        let macOps: [HouseOp] = [.pay(key: "chest:mac", coins: 60, gems: 0, from: "vocab", day: "2026-11-29"),
                                 .place(item: thing.id, spot: spot.id, room: "bedroom")]
        // The phone got through first; the Mac's done again on top of it.
        var merged = phone
        play(&merged, macOps)

        XCTAssertEqual(merged.coins, base().coins + 40 + 60 - thing.coins)
        XCTAssertEqual(merged.gems, base().gems - base().price(of: room).gems)
        XCTAssertTrue(merged.paid.contains("chest:phone") && merged.paid.contains("chest:mac"))
        XCTAssertTrue(merged.rooms.contains(room.id))
        XCTAssertTrue(merged.owned.contains(thing.id))
        XCTAssertEqual(merged.placed[HouseCatalog.key("bedroom", spot.id)], thing.id)
    }

    func testAPrizeWonOnBothIsPaidOnce() {
        // Math's strong day, reached on both: one gem, not two.
        let key = MathPay.gemKey("2026-11-29")
        var phone = base()
        play(&phone, [.pay(key: key, coins: 0, gems: 1, from: "math", day: "2026-11-29")])
        var merged = phone
        play(&merged, [.pay(key: key, coins: 0, gems: 1, from: "math", day: "2026-11-29")])
        XCTAssertEqual(merged.gems, base().gems + 1)
        // And the coins to start with are only ever given the once.
        play(&merged, [.start(day: "2026-11-30")])
        XCTAssertEqual(merged.coins, phone.coins)
    }

    func testCoinsSpentOnOneCantBeSpentAgainOnTheOther() throws {
        let (thing, spot) = try bought()
        // Something else that costs as much or more, in another spot: it's all the purse holds.
        let other = try XCTUnwrap(HouseCatalog.room("bedroom")?.spots.flatMap { s in s.items.map { (s, $0) } }
            .first { $0.1.coins >= thing.coins && $0.1.gems == 0 && $0.0.id != spot.id })
        var phone = HouseState()
        phone.add(coins: other.1.coins, gems: 0, from: "math", day: "2026-11-29")
        var mac = phone
        // The phone spends it all on the other thing: nothing left for the Mac's.
        XCTAssertTrue(phone.place(other.1, in: other.0, of: "bedroom"))
        XCTAssertTrue(mac.place(thing, in: spot, of: "bedroom"))
        var merged = phone
        play(&merged, [.place(item: thing.id, spot: spot.id, room: "bedroom")])
        XCTAssertGreaterThanOrEqual(merged.coins, 0)
        XCTAssertFalse(merged.owned.contains(thing.id))
        XCTAssertTrue(merged.owned.contains(other.1.id))
    }

    func testARoomPutWhereTheOtherPutOneStillGoesUp() throws {
        var website = base()
        let rooms = HouseCatalog.rooms.filter { $0.id != HouseCatalog.first && $0.gems == 0 && $0.coins == 0 }
        XCTAssertGreaterThanOrEqual(rooms.count, 2)
        // Both want the same plot for different rooms.
        let plot = try XCTUnwrap(website.place(for: rooms[0].id))
        var phone = website
        XCTAssertTrue(phone.unlock(rooms[0], at: plot))
        website = phone
        play(&website, [.unlock(room: rooms[1].id, plot: plot.kept)])
        XCTAssertTrue(website.rooms.contains(rooms[0].id))
        XCTAssertTrue(website.rooms.contains(rooms[1].id))
        XCTAssertEqual(website.plots[rooms[0].id], plot.kept)
        XCTAssertNotEqual(website.plots[rooms[1].id], plot.kept)
    }

    func testACopyBackFromAnOlderBuildKeepsWhatThatBuildDropped() throws {
        // The Mac's on the new build: a carrot planted, an acorn found, a net bought.
        var mac = base()
        XCTAssertTrue(mac.plant("carrot", in: "bed.0", day: "2026-12-01", coins: 30))
        XCTAssertTrue(mac.find("acorn", key: "pick:2026-12-01:0"))
        XCTAssertTrue(mac.buy(tool: "net", coins: 150))
        // The phone's on the old one: it reads the house, buys a thing, and writes it back without what it doesn't know of.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(mac)) as? [String: Any])
        for key in ["pockets", "found", "done", "tools", "garden", "walkabout"] { json[key] = nil }
        var phone = try JSONDecoder().decode(HouseState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(phone.walkabout, 0)
        XCTAssertTrue(phone.garden.isEmpty)
        phone.add(coins: 40, gems: 0, from: "vocab", day: "2026-12-01")
        // Back on the Mac, the phone's coins are taken and nothing of the walkabout's is lost.
        var merged = phone
        merged.keepWalkabout(from: mac)
        XCTAssertEqual(merged.coins, mac.coins + 40)
        XCTAssertEqual(merged.garden, mac.garden)
        XCTAssertEqual(merged.found, ["acorn": 1])
        XCTAssertEqual(merged.tools, ["net"])
        XCTAssertTrue(merged.did("pick:2026-12-01:0"))
        // A copy from another device on the new build is taken as it is: what it says of the garden is the news.
        var other = mac
        XCTAssertTrue(other.harvest("bed.0", coins: 60, day: "2026-12-04"))
        var taken = other
        taken.keepWalkabout(from: mac)
        XCTAssertEqual(taken, other)
    }

    func testTheLogReadsBackAsItWasWritten() throws {
        let ops: [HouseOp] = [.pay(key: "boss:3", coins: 100, gems: 1, from: "vocab", day: "2026-11-29"), .field,
                              .unlock(room: "den", plot: [1, 2, 0, 3]), .feats(["words": 30]), .restart]
        let data = try JSONEncoder().encode(ops)
        XCTAssertEqual(try JSONDecoder().decode([HouseOp].self, from: data), ops)
    }

    func testWhatsBeenDoneInTheGamesOnlyGoesUp() {
        var state = base()
        state.feats = ["words": 45, "mathDays": 3]
        state.apply(.feats(["words": 30, "mathDays": 5, "streak": 2]))
        XCTAssertEqual(state.feats, ["words": 45, "mathDays": 5, "streak": 2])
    }

    func testMathWalletsArePutTogether() {
        var mine = MathStore.Wallet()
        mine.goalDays = ["2026-11-27", "2026-11-29"]
        mine.bestStars = 900
        mine.bestStreak = 4
        mine.look = .plain
        var theirs = MathStore.Wallet()
        theirs.goalDays = ["2026-11-28", "2026-11-29"]
        theirs.bestStars = 1400
        theirs.bestStreak = 2
        let merged = mine.merged(with: theirs)
        XCTAssertEqual(merged.goalDays, ["2026-11-27", "2026-11-28", "2026-11-29"])
        XCTAssertEqual(merged.bestStars, 1400)
        XCTAssertEqual(merged.bestStreak, 4)
        XCTAssertEqual(merged.look, .plain)
        // A new device has no look of its own yet: theirs.
        XCTAssertEqual(MathStore.Wallet().merged(with: merged).look, .plain)
    }
}
