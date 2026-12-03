import SceneKit
import XCTest
@testable import Tuttles

/// The Order of the Hum, up at the big place: its hall and who's about it (HouseCult, HouseCultLand, CultCast), what
/// they say (CultScript), how far in somebody is and what it takes (CultState, CultOp), and the story as it's played
/// from the town (CultWalk).
@MainActor
final class CultTests: XCTestCase {
    private let words = [
        HuzzWord(word: "swift", meaning: "Moving very fast.", right: "fast", wrong: [.init(text: "slow", why: nil), .init(text: "strong", why: nil)]),
        HuzzWord(word: "keen", meaning: "Very eager.", right: "eager", wrong: [.init(text: "bored", why: nil), .init(text: "clean", why: nil)]),
        HuzzWord(word: "timid", meaning: "Shy and easily frightened.", right: "shy", wrong: [.init(text: "brave", why: nil), .init(text: "loud", why: nil)]),
        HuzzWord(word: "frugal", meaning: "Careful with money.", right: "thrifty", wrong: [.init(text: "wasteful", why: nil), .init(text: "tall", why: nil)]),
    ]

    // MARK: The place

    func testTheHallIsTheSouthWingAndCanBeWalkedInto() {
        // On the hilltop, clear of the rest of the big place, with its door on the gravel where the drive comes up.
        let hall = HouseCult.hall
        XCTAssertTrue(hall.lo.x > HouseTown.hilltop.lo.x && hall.hi.x < HouseTown.hilltop.hi.x && hall.lo.y > HouseTown.hilltop.lo.y && hall.hi.y < HouseTown.hilltop.hi.y)
        XCTAssertEqual(HouseTown.height(at: HouseCult.door), HouseTown.hillHigh)
        XCTAssertLessThan(simd_distance(HouseCult.door, HouseTown.drive[HouseTown.drive.count - 1].at), 9)
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        func walk(from: SIMD2<Float>, by step: SIMD2<Float>, steps: Int) -> SIMD2<Float> {
            var at = from
            for _ in 0..<steps { at = ground.settle(at + step, from: at, house: nil, floor: 0) }
            return at
        }
        // In at the door, down the aisle, through the gate, and into the Sanctum.
        let nave = walk(from: HouseCult.door + SIMD2(2, 0), by: SIMD2(-0.1, 0), steps: 60)
        XCTAssertTrue(hall.holds(nave) && !HouseCult.inSanctum(nave), "stopped at \(nave)")
        let sanctum = walk(from: nave, by: SIMD2(-0.1, 0), steps: 100)
        XCTAssertTrue(HouseCult.inSanctum(sanctum), "stopped at \(sanctum)")
        // Not through the wall beside the door, nor through the screen beside its gate, nor out through the back.
        for dz: Float in [-1.8, 1.8] {
            let beside = walk(from: HouseCult.door + SIMD2(2, dz), by: SIMD2(-0.1, 0), steps: 60)
            XCTAssertGreaterThan(beside.x, hall.hi.x - 0.1, "walked through the east wall at \(beside)")
            let screened = walk(from: SIMD2(HouseCult.screen + 2, HouseCult.gate.y + dz * 0.8), by: SIMD2(-0.1, 0), steps: 60)
            XCTAssertGreaterThan(screened.x, HouseCult.screen, "walked through the screen at \(screened)")
        }
        for point in [SIMD2<Float>(40, -40), SIMD2(45, -48)] {
            let towards = simd_normalize((hall.lo + hall.hi) / 2 - point) * 0.1
            XCTAssertFalse(hall.holds(walk(from: point, by: towards, steps: 40), by: -0.2), "walked in through a wall from \(point)")
        }
        // Shut, the door keeps a stranger out, and the gate a Novice.
        ground.posts += HouseCult.shut(door: false, gate: false)
        XCTAssertFalse(hall.holds(walk(from: HouseCult.door + SIMD2(2, 0), by: SIMD2(-0.1, 0), steps: 60)))
        ground.posts = HouseTown.ground.posts + HouseCult.shut(door: true, gate: false)
        let kept = walk(from: HouseCult.door + SIMD2(2, 0), by: SIMD2(-0.1, 0), steps: 160)
        XCTAssertTrue(hall.holds(kept) && !HouseCult.inSanctum(kept), "a Novice got to \(kept)")
        XCTAssertEqual(HouseCult.shut(door: true, gate: true).count, 0)
    }

    func testEverythingInTheHallCanBeGotToAndNothingStandsInTheWay() {
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        func free(_ p: SIMD2<Float>) -> Bool { simd_distance(ground.settle(p, from: p, house: nil, floor: 0), p) < 0.01 }
        for look in HouseCult.looks {
            XCTAssertEqual(HouseCult.hall.holds(look.at), look.inside, look.id)
            XCTAssertTrue(free(look.at), "\(look.id) is in something")
            XCTAssertEqual(HouseTown.height(at: look.at), HouseTown.hillHigh, look.id)
        }
        // Each candle's reached from the aisle; the Spanner from in front of its plinth; the gate and door from this side.
        for candle in HouseCult.candles {
            XCTAssertTrue(HouseCult.hall.holds(candle) && !HouseCult.inSanctum(candle))
            XCTAssertTrue(free(candle + SIMD2(0, candle.y < HouseCult.door.y ? 0.5 : -0.5)), "\(candle)")
        }
        XCTAssertTrue(HouseCult.inSanctum(HouseCult.plinth) && HouseCult.inSanctum(HouseCult.valve) && HouseCult.inSanctum(HouseCult.altar))
        XCTAssertTrue(free(HouseCult.plinth + SIMD2(0.75, -0.2)))
        // The lost pages lie where somebody can stand, well away from the hall: one in the park, one by the museum, one at the bay.
        XCTAssertEqual(HouseCult.pages.map(\.id), ["park", "museum", "bay"])
        for page in HouseCult.pages {
            XCTAssertNotNil(HouseTown.height(at: page.at), page.id)
            XCTAssertTrue(free(page.at), "the \(page.id) page is in something")
            XCTAssertGreaterThan(simd_distance(page.at, HouseCult.door), 25, page.id)
        }
        XCTAssertLessThan(HouseCult.pages[2].at.x, HouseTown.west - 20)
        // No tree's left standing in the hall, and the rest of the big place is still solid.
        for post in HouseTown.ground.posts where post.radius > 0.3 && !HouseCult.ground.posts.contains(where: { $0.at == post.at }) {
            XCTAssertFalse(HouseCult.hall.holds(post.at, by: 0.3), "a tree at \(post.at)")
        }
        XCTAssertFalse(free(SIMD2(29, -50)), "the big place's west wing can be walked through")
        XCTAssertFalse(free(SIMD2(40, -55)), "the big place's north wing can be walked through")
    }

    func testTheHallIsBuiltWithItsTopAndWallsToTakeOff() {
        let land = HouseCult.land()
        XCTAssertNotNil(land.childNode(withName: HouseCult.upperName, recursively: true))
        for side in HouseCult.sides {
            XCTAssertNotNil(land.childNode(withName: HouseCult.wallName(side), recursively: true), side)
            XCTAssertNotNil(land.childNode(withName: HouseCult.wallName(side, low: true), recursively: true), side)
        }
        // Everything the walkabout stands about it is something.
        for key in HouseCult.propKeys {
            XCTAssertNotNil(HouseCult.prop(key), key)
            XCTAssertNotNil(HouseTownProps.made(key), key)
        }
        XCTAssertNil(HouseCult.prop("cult:nothing"))
        // Seen from the south-east, with somebody in it: the storey over it comes off, and the south and east walls come down.
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: "me", name: "Oscar", mine: true, state: HouseState(), look: .oscar)])
        stage.setPlayer(look: .oscar, name: "Oscar", home: "me")
        XCTAssertFalse(stage.cultOpen)
        XCTAssertEqual(stage.cultCut, [])
        stage.warp(to: HouseCult.door + SIMD2(-3, 0))
        walkOn(stage)
        XCTAssertTrue(stage.cultOpen)
        XCTAssertEqual(stage.cultCut, ["e", "s"])
        XCTAssertEqual(stage.whereabouts?.at.y ?? 0, HouseTown.hillHigh, accuracy: 0.05)
        stage.warp(to: HouseCult.door + SIMD2(4, 0))
        walkOn(stage)
        XCTAssertFalse(stage.cultOpen)
        XCTAssertEqual(stage.cultCut, [])
    }

    /// A few steps from where they've been put, and a moment for the main thread to hear where they've got to.
    private func walkOn(_ stage: HouseStage) {
        stage.steer(SIMD2(0, 1))
        for _ in 0..<6 { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        let heard = expectation(description: "the main thread's heard")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { heard.fulfill() }
        wait(for: [heard], timeout: 2)
    }

    private func pump(_ stage: HouseStage, _ seconds: Float) {
        // (A nudge, so they're stood on the ground where they've been put; then the main thread hears of it.)
        stage.steer(SIMD2(0.01, 0))
        for _ in 0..<max(1, Int(seconds * 60)) { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    // MARK: Who's who

    func testNineHoodsEachWithSomewhereToBeAndPlentyToSay() {
        XCTAssertEqual(HouseCult.members.count, 9)
        XCTAssertEqual(Set(HouseCult.members.map(\.id)).count, 9)
        XCTAssertEqual(Set(HouseCult.members.map(\.name)).count, 9)
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        for member in HouseCult.members {
            XCTAssertFalse(member.path.isEmpty, member.id)
            for i in member.path.indices {
                let p = member.path[i]
                XCTAssertEqual(HouseCult.hall.holds(p), member.inside, "\(member.id) at \(p)")
                XCTAssertNotNil(HouseTown.height(at: p), "\(member.id) has nowhere to stand at \(p)")
                XCTAssertLessThan(simd_distance(ground.settle(p, from: p, house: nil, floor: 0), p), 0.01, "\(member.id) stands in something at \(p)")
                // And nothing's in the way between one end of a walk and the next.
                guard i > 0 else { continue }
                let from = member.path[i - 1], steps = Int(simd_distance(from, p) / 0.25)
                for n in 0...steps {
                    let on = from + (p - from) * Float(n) / Float(max(steps, 1))
                    XCTAssertLessThan(simd_distance(ground.settle(on, from: on, house: nil, floor: 0), on), 0.01, "\(member.id) walks through something at \(on)")
                    XCTAssertNotNil(HouseTown.height(at: on), "\(member.id) walks off the edge at \(on)")
                }
            }
            let voice = CultScript.voice(member.id)
            for (what, lines) in [("stranger", voice.stranger), ("robed", voice.robed), ("opened", voice.opened), ("tightened", voice.tightened),
                                  ("about", voice.about), ("ask", voice.ask), ("right", voice.right), ("wrong", voice.wrong), ("grown", voice.grown)] {
                XCTAssertGreaterThanOrEqual(lines.count, what == "about" ? 3 : what == "ask" ? 2 : 1, "\(member.id) \(what)")
                for line in lines { XCTAssertFalse(line.trimmingCharacters(in: .whitespaces).isEmpty, "\(member.id) \(what)") }
            }
            // A word's asked by name, and a wrong answer's told what it means.
            for line in voice.ask { XCTAssertTrue(line.contains("{word}") || line.contains("{Word}"), "\(member.id): \(line)") }
            for line in voice.wrong { XCTAssertTrue(line.contains("{meaning}"), "\(member.id): \(line)") }
            XCTAssertNotNil(HouseCult.figure(of: member).childNode(withName: "body", recursively: false), member.id)
        }
        // Out of doors: one at the foot of the drive, the rest on the hilltop but for the one who watches Tuttles.
        let wick = HouseCult.member("wick")!, quill = HouseCult.member("quill")!
        XCTAssertEqual(HouseTown.height(at: wick.path[0]), 0)
        XCTAssertLessThan(simd_distance(quill.path[0], HouseTuttles.spot), 3)
        XCTAssertGreaterThan(simd_distance(quill.path[0], HouseTuttles.spot), 1.2)
        XCTAssertEqual(HouseCult.members.filter(\.inside).map(\.id), ["cinder", "vellum", "hood"])
        XCTAssertTrue(HouseCult.inSanctum(HouseCult.member("hood")!.path[0]))
        XCTAssertNil(HouseCult.member("nobody"))
    }

    func testNoLineIsLeftWithABlankInIt() {
        var lines = [CultScript.pamphlet, CultScript.noRobeYet, CultScript.vigilNotYet, CultScript.readingNotYet, CultScript.gateShut, CultScript.pegsLook,
                                           CultScript.milk, CultScript.spannerLook, CultScript.spannerTaken, CultScript.higginsKnows, CultScript.notice,
                                           CultScript.choose, CultScript.wants, CultScript.valve(nil), CultScript.valve("opened"), CultScript.valve("tightened")]
        lines += CultScript.knock
        for scene in [CultScript.takePamphlet, CultScript.shown, CultScript.robe, CultScript.candlesTask, CultScript.vigilPassed, CultScript.pagesTask,
                      CultScript.readingPassed, CultScript.unhooding, CultScript.arrival, CultScript.opening, CultScript.tightening,
                      [CultScript.vigil, CultScript.reading, CultScript.last]] {
            XCTAssertFalse(scene.isEmpty)
            lines += scene.map(\.text)
            for line in scene { XCTAssertTrue(line.who == nil || ["tuttles", "below", "higgins"].contains(line.who!) || HouseCult.member(line.who!) != nil, "\(line.who ?? "")") }
        }
        for n in 1...HouseCult.candles.count { lines.append(CultScript.candle(n)) }
        for page in HouseCult.pages { lines.append(CultScript.page(page.id)) }
        lines.append(CultScript.reading(crisis: "He's just found out he's hollow.", day: 3))
        for rank in CultRank.allCases {
            var state = CultState()
            state.rank = rank
            lines.append(HouseCult.goal(state))
            lines.append(CultScript.report(name: "Oscar", state: state))
            XCTAssertFalse(rank.title.isEmpty)
        }
        for line in lines {
            XCTAssertFalse(line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(line.contains("{") || line.contains("}"), line)
        }
        // The One Below wants what it wants.
        XCTAssertTrue(CultScript.opening.contains { $0.who == "below" && $0.text.uppercased().contains("MILK") })
        XCTAssertTrue(CultScript.unhooding.contains { $0.who == "higgins" })
    }

    // MARK: The rules

    private func said(_ state: inout HouseState, _ n: Int, from: Int = 0) {
        // (A word a day from each of them: so over as many days as it takes.)
        let hoods = HouseCult.members.filter { HouseCult.hears($0, state.order.rank) }
        XCTAssertFalse(hoods.isEmpty)
        for i in 0..<n { state.apply(.cult(.said(who: hoods[i % hoods.count].id, right: true, day: "2026-11-\(String(format: "%02d", from + i / hoods.count + 1))"))) }
    }

    func testTheWayInIsOneRankAtATime() {
        var state = HouseState()
        XCTAssertEqual(state.order.rank, .stranger)
        // Nothing's to be had before it's begun: no word heard, no robe, no rank.
        state.apply(.cult(.said(who: "wick", right: true, day: "2026-11-01")))
        state.apply(.cult(.rise(to: .novice)))
        state.apply(.cult(.mission))
        state.apply(.cult(.robe(true)))
        XCTAssertNil(state.cult)
        state.apply(.cult(.pamphlet(day: "2026-11-01")))
        XCTAssertEqual(state.order.rank, .seeker)
        XCTAssertEqual(state.order.began, "2026-11-01")
        state.apply(.cult(.pamphlet(day: "2026-11-09")))
        XCTAssertEqual(state.order.began, "2026-11-01")
        state.apply(.cult(.said(who: "wick", right: true, day: "2026-11-01")))
        XCTAssertEqual(state.order.truths, 0, "a Seeker isn't heard yet")
        state.apply(.cult(.mission))
        XCTAssertEqual(state.order.rank, .postulant)

        // A Postulant's heard by the hoods out of doors, each once a day; a wrong answer's a day gone and no truth.
        state.apply(.cult(.said(who: "wick", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "wick", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "cinder", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "hood", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "nobody", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "ember", right: false, day: "2026-11-01")))
        state.apply(.cult(.said(who: "ember", right: true, day: "2026-11-01")))
        XCTAssertEqual(state.order.truths, 1)
        XCTAssertTrue(state.order.heard("ember", on: "2026-11-01"))
        XCTAssertFalse(state.order.heard("ember", on: "2026-11-02"))
        state.apply(.cult(.rise(to: .novice)))
        XCTAssertEqual(state.order.rank, .postulant, "three words, not one")
        state.apply(.cult(.said(who: "moth", right: true, day: "2026-11-01")))
        state.apply(.cult(.said(who: "ember", right: true, day: "2026-11-02")))
        state.apply(.cult(.rise(to: .acolyte)))
        XCTAssertEqual(state.order.rank, .postulant, "no rank's skipped")
        state.apply(.cult(.rise(to: .novice)))
        XCTAssertEqual(state.order.rank, .novice)
        XCTAssertTrue(state.order.robed)

        // A Novice lights the seven candles and says eight; a page isn't theirs to find yet.
        state.apply(.cult(.mark(HouseCult.page("park"))))
        XCTAssertEqual(state.order.pages, 0)
        said(&state, 5, from: 2)
        XCTAssertEqual(state.order.truths, 8)
        state.apply(.cult(.rise(to: .acolyte)))
        XCTAssertEqual(state.order.rank, .novice, "the candles aren't lit")
        for n in HouseCult.candles.indices { state.apply(.cult(.mark(HouseCult.candle(n)))) }
        state.apply(.cult(.mark(HouseCult.candle(0))))
        XCTAssertEqual(state.order.candles, 7)
        XCTAssertFalse(HouseCult.ready(state.order, for: .keeper))
        XCTAssertTrue(HouseCult.ready(state.order, for: .acolyte))
        state.apply(.cult(.rise(to: .acolyte)))
        XCTAssertEqual(state.order.rank, .acolyte)

        // An Acolyte finds the three pages and says fifteen.
        for page in HouseCult.pages { state.apply(.cult(.mark(HouseCult.page(page.id)))) }
        state.apply(.cult(.rise(to: .keeper)))
        XCTAssertEqual(state.order.rank, .acolyte)
        said(&state, 7, from: 6)
        XCTAssertEqual(state.order.truths, 15)
        state.apply(.cult(.rise(to: .keeper)))
        XCTAssertEqual(state.order.rank, .keeper)

        // A Keeper says twenty-four, is given the Spanner, and carries it; and at the hydrant, it's ended one way or the other.
        state.apply(.cult(.mark(HouseCult.spanner)))
        XCTAssertFalse(state.order.did(HouseCult.spanner), "the Last Question wants twenty-four")
        said(&state, 9, from: 10)
        XCTAssertEqual(state.order.truths, 24)
        state.apply(.cult(.rise(to: .bearer)))
        XCTAssertEqual(state.order.rank, .keeper, "the Spanner's not been given")
        state.apply(.cult(.end(how: "opened")))
        XCTAssertNil(state.order.ending)
        state.apply(.cult(.mark(HouseCult.spanner)))
        state.apply(.cult(.rise(to: .bearer)))
        XCTAssertEqual(state.order.rank, .bearer)
        state.apply(.cult(.rise(to: .ended)))
        state.apply(.cult(.end(how: "exploded")))
        XCTAssertEqual(state.order.rank, .bearer)
        state.apply(.cult(.end(how: "tightened")))
        state.apply(.cult(.end(how: "opened")))
        XCTAssertEqual(state.order.rank, .ended)
        XCTAssertEqual(state.order.ending, "tightened", "it's decided once")
        // The robe's theirs to wear or not from then on, and the hoods still hear a word a day.
        state.apply(.cult(.robe(false)))
        XCTAssertFalse(state.order.robed)
        state.apply(.cult(.said(who: "hood", right: true, day: "2026-12-25")))
        XCTAssertEqual(state.order.truths, 25)
    }

    func testEveryRankPaysAndTheTrialsAreShort() {
        XCTAssertEqual(HouseCult.reward(.stranger).coins + HouseCult.reward(.seeker).coins + HouseCult.reward(.postulant).coins, 0)
        var coins = 0, gems = 0
        for rank in [CultRank.novice, .acolyte, .keeper, .bearer, .ended] {
            XCTAssertGreaterThan(HouseCult.reward(rank).coins, coins > 0 ? HouseCult.reward(CultRank(rawValue: rank.rawValue - 1)!).coins : 0, "\(rank)")
            coins += HouseCult.reward(rank).coins
            gems += HouseCult.reward(rank).gems
        }
        XCTAssertEqual(coins, 560)
        XCTAssertEqual(gems, 10)
        XCTAssertEqual([CultRank.novice, .acolyte, .keeper, .bearer].map { HouseCult.truths(for: $0) }, [3, 8, 15, 24])
        XCTAssertEqual(HouseCult.trialWords, 3)
        XCTAssertEqual(HouseCult.trialPass, 2)
        XCTAssertTrue(HouseCult.trial(for: .acolyte) && HouseCult.trial(for: .keeper) && HouseCult.trial(for: .bearer))
        XCTAssertFalse(HouseCult.trial(for: .novice))
    }

    func testItsKeptWithTheHouseAndSurvivesAnOlderBuild() throws {
        var state = HouseState()
        state.apply(.cult(.pamphlet(day: "2026-11-01")))
        state.apply(.cult(.mission))
        said(&state, 3)
        state.apply(.cult(.rise(to: .novice)))
        state.apply(.cult(.mark("met:cinder")))
        state.apply(.cult(.tried(day: "2026-11-02")))
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(HouseState.self, from: data)
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.order.rank, .novice)
        let ops: [HouseOp] = [.cult(.pamphlet(day: "2026-11-01")), .cult(.mission), .cult(.said(who: "wick", right: true, day: "2026-11-01")), .cult(.mark("candle:3")),
                              .cult(.tried(day: "2026-11-02")), .cult(.rise(to: .keeper)), .cult(.end(how: "opened")), .cult(.robe(false))]
        XCTAssertEqual(try JSONDecoder().decode([HouseOp].self, from: JSONEncoder().encode(ops)), ops)
        // A copy from a phone on a build from before the Order has none of it: it's kept from here.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["cult"] = nil
        var old = try JSONDecoder().decode(HouseState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.cult)
        old.keepCult(from: state)
        XCTAssertEqual(old.order, state.order)
        // A house that's never taken a pamphlet says nothing of it, and is the same house as before.
        XCTAssertNil(HouseState().cult)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(HouseState()), as: UTF8.self).contains("cult"))
        // And what was done on two devices is put together: the same word, said to the same hood on the same day, is one word.
        var phone = state
        phone.apply(.cult(.said(who: "moth", right: true, day: "2026-11-05")))
        for op in [HouseOp.cult(.said(who: "moth", right: true, day: "2026-11-05")), .cult(.said(who: "quill", right: true, day: "2026-11-05")), .cult(.mark("candle:0")), .cult(.rise(to: .novice))] {
            phone.apply(op)
        }
        XCTAssertEqual(phone.order.truths, 5)
        XCTAssertEqual(phone.order.candles, 1)
    }

    // MARK: Played, from the town

    private func walking(grown: Bool = false) -> (walk: HouseWalkabout, stage: HouseStage) {
        let store = HouseStore.shared
        store.open(for: UUID(), name: grown ? "Dad" : "Oscar")
        let me = store.owner!.uuidString.lowercased()
        store.demo(coins: 1_000, gems: 5, street: [HouseNeighbour(kid: "brother", name: "Sebastian", me: false, state: HouseState(), look: .sebastian)],
                   town: HouseWalkabout.demoTown(me: me, brother: "brother"))
        store.forgetCult()
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: me, name: "Oscar", mine: true, state: store.state, look: .oscar),
                    HouseShown(kid: "brother", name: "Sebastian", mine: false, state: HouseState(), look: .sebastian)])
        stage.cult.start()
        let walk = HouseWalkabout(stage: stage)
        walk.begin(playing: true, grown: grown)
        walk.vocabDone = true
        walk.mathDone = true
        walk.vocab = words
        walk.refresh()
        return (walk, stage)
    }

    /// Pick the reply that says `text`.
    private func pick(_ walk: HouseWalkabout, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let n = walk.said?.replies.firstIndex(of: text) else { return XCTFail("no reply \(text): \(walk.said?.replies ?? [])", file: file, line: line) }
        XCTAssertTrue(walk.answer(n), file: file, line: line)
    }

    /// Through a scene: "Go on…", or whatever its one reply is, until there's a choice to make or nothing more.
    private func through(_ walk: HouseWalkabout) {
        for _ in 0..<40 {
            guard let replies = walk.said?.replies, replies.count == 1, replies[0] != "Ask about the Order" else { return }
            walk.answer(0)
        }
    }

    /// Answer the word that's being put, right or wrong.
    private func answerWord(_ walk: HouseWalkabout, right: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let text = (walk.said?.text ?? "").lowercased(), replies = walk.said?.replies ?? []
        guard let word = words.first(where: { text.contains($0.word) }) else { return XCTFail("no word asked in: \(text)", file: file, line: line) }
        XCTAssertEqual(replies.count, 3, file: file, line: line)
        let good = "It means \(word.right)."
        guard let n = right ? replies.firstIndex(of: good) : replies.firstIndex(where: { $0 != good }) else { return XCTFail("\(replies)", file: file, line: line) }
        XCTAssertTrue(walk.answer(n), file: file, line: line)
    }

    /// Words said truly on days gone by, to bring them up to `truths`.
    private func practise(to truths: Int) {
        let house = HouseStore.shared
        let hoods = HouseCult.members.filter { HouseCult.hears($0, house.state.order.rank) }
        var day = 1
        while house.state.order.truths < truths, day < 60 {
            for hood in hoods where house.state.order.truths < truths { _ = house.perform(.cult(.said(who: hood.id, right: true, day: String(format: "2026-10-%02d", day)))) }
            day += 1
        }
        XCTAssertEqual(house.state.order.truths, truths)
    }

    private func use(_ walk: HouseWalkabout, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        walk.refresh()
        guard let target = walk.stage.usable.first(where: { $0.id == id }) else { return XCTFail("nothing called \(id)", file: file, line: line) }
        walk.stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.3, 0.3))
        pump(walk.stage, 0.1)
        XCTAssertEqual(walk.stage.within?.id, id, file: file, line: line)
        walk.said = nil
        walk.use()
    }

    func testTheWholeStoryFromAPamphletToTheHydrant() throws {
        let (walk, stage) = walking()
        let desk = walk.cult, house = HouseStore.shared
        let purse = (coins: house.coins, gems: house.gems)
        XCTAssertFalse(desk.begun)
        XCTAssertFalse(desk.hallOpen || desk.sanctumOpen)
        XCTAssertEqual(desk.locks.count, 6)
        XCTAssertTrue(stage.usable.contains { $0.id == "cult:door" && $0.label == "Knock" })
        XCTAssertTrue(stage.usable.contains { $0.id == "cult:notice" })

        // Brother Wick, at the foot of the drive, has pamphlets.
        desk.use("wick")
        XCTAssertEqual(walk.said?.who, "Brother Wick")
        XCTAssertEqual(walk.said?.replies, ["Take a pamphlet", "Ask about the Order"])
        pick(walk, "Take a pamphlet")
        through(walk)
        XCTAssertEqual(desk.state.rank, .seeker)
        XCTAssertTrue(desk.begun)
        XCTAssertEqual(walk.said?.replies, ["Ask about the Order"], "nobody hears a word from a Seeker")

        // Tuttles sees it, and sends them up the hill. ("Not now" is the day's crisis, as ever.)
        use(walk, "tuttles:talk")
        XCTAssertEqual(walk.said?.replies, ["Show him the pamphlet", "Not now"])
        pick(walk, "Not now")
        XCTAssertEqual(walk.said?.footnote?.hasPrefix("Today: "), true)
        XCTAssertEqual(desk.state.rank, .seeker)
        use(walk, "tuttles:talk")
        pick(walk, "Show him the pamphlet")
        through(walk)
        XCTAssertEqual(desk.state.rank, .postulant)
        XCTAssertEqual(walk.said?.who, "Tuttles")
        use(walk, "tuttles:talk")
        XCTAssertEqual(walk.said?.footnote?.hasPrefix("Today: "), true, "and then he's back to his own troubles")

        // A word, said truly: five coins, and one nearer the robe. Once a day from each of them; a wrong one's just told.
        desk.use("wick")
        XCTAssertEqual(walk.said?.replies, ["Say a word truly", "Ask for a robe", "Ask about the Order"])
        pick(walk, "Ask for a robe")
        XCTAssertEqual(walk.said?.text, CultScript.noRobeYet)
        pick(walk, "Say a word truly")
        answerWord(walk, right: true)
        XCTAssertEqual(desk.state.truths, 1)
        XCTAssertEqual(house.coins, purse.coins + HouseCult.wordCoins)
        XCTAssertEqual(walk.said?.replies, ["Ask for a robe", "Ask about the Order"])
        desk.use("ember")
        pick(walk, "Say a word truly")
        answerWord(walk, right: false)
        XCTAssertEqual(desk.state.truths, 1)
        XCTAssertEqual(house.coins, purse.coins + HouseCult.wordCoins)
        XCTAssertFalse(walk.said?.replies.contains("Say a word truly") ?? true)
        desk.use("moth")
        pick(walk, "Say a word truly")
        answerWord(walk, right: true)
        desk.use("tallow")
        pick(walk, "Say a word truly")
        answerWord(walk, right: true)
        XCTAssertEqual(desk.state.truths, 3)

        // The robe: a Novice, and the door's open.
        desk.use("wick")
        XCTAssertEqual(walk.said?.replies.first, "Ask for a robe")
        pick(walk, "Ask for a robe")
        through(walk)
        XCTAssertEqual(desk.state.rank, .novice)
        XCTAssertTrue(desk.state.robed)
        XCTAssertEqual(house.coins, purse.coins + 3 * HouseCult.wordCoins + 60)
        XCTAssertTrue(desk.hallOpen)
        XCTAssertFalse(desk.sanctumOpen)
        XCTAssertEqual(desk.locks.count, 3)
        walk.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id == "cult:door" })
        XCTAssertNil(stage.prop("cult:door"))
        XCTAssertNotNil(stage.prop("cult:gate"))

        // Mother Cinder wants the candles lit; then eight words, and the Vigil.
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("cultin:candle") })
        desk.use("cinder")
        through(walk)
        XCTAssertTrue(desk.state.did("met:cinder"))
        walk.refresh()
        XCTAssertEqual(stage.usable.filter { $0.id.hasPrefix("cultin:candle") }.count, 7)
        XCTAssertNil(stage.prop("cult:flame:0"))
        for n in HouseCult.candles.indices { desk.use("candle:\(n)") }
        XCTAssertEqual(desk.state.candles, 7)
        walk.refresh()
        XCTAssertNotNil(stage.prop("cult:flame:0"))
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("cultin:candle") })
        desk.use("cinder")
        pick(walk, "Ask for the Vigil")
        XCTAssertEqual(walk.said?.text, CultScript.vigilNotYet)
        practise(to: 8)
        // (No Trial on a day with no practice done.)
        walk.vocabDone = false
        walk.mathDone = false
        desk.use("cinder")
        XCTAssertEqual(walk.said?.replies.first, "Ask for the Vigil")
        pick(walk, "Ask for the Vigil")
        XCTAssertNil(desk.state.tried)
        walk.mathDone = true
        pick(walk, "Ask for the Vigil")
        pick(walk, "Begin the Vigil")
        // Failed, it's sat again tomorrow.
        answerWord(walk, right: false)
        answerWord(walk, right: false)
        answerWord(walk, right: true)
        XCTAssertEqual(desk.state.rank, .novice)
        XCTAssertEqual(desk.state.tried, MathStore.day())
        pick(walk, "Ask for the Vigil")
        XCTAssertEqual(walk.said?.footnote, "One Trial a day.")
        _ = house.perform(.cult(.tried(day: "2026-10-01")))
        pick(walk, "Ask for the Vigil")
        pick(walk, "Begin the Vigil")
        answerWord(walk, right: true)
        answerWord(walk, right: false)
        answerWord(walk, right: true)
        XCTAssertEqual(desk.state.rank, .acolyte)
        XCTAssertEqual(house.gems, purse.gems + 1)
        through(walk)

        // Brother Vellum's lost three pages: the park, the museum, the bay.
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("cult:page") })
        desk.use("vellum")
        through(walk)
        walk.refresh()
        XCTAssertEqual(stage.usable.filter { $0.id.hasPrefix("cult:page") }.map(\.id).sorted(), ["cult:page:bay", "cult:page:museum", "cult:page:park"])
        use(walk, "cult:page:park")
        XCTAssertEqual(walk.said?.text, CultScript.page("park"))
        desk.use("page:museum")
        desk.use("page:bay")
        XCTAssertEqual(desk.state.pages, 3)
        walk.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("cult:page") })
        practise(to: 15)
        _ = house.perform(.cult(.tried(day: "2026-10-02")))
        desk.use("vellum")
        pick(walk, "Ask for the Reading")
        pick(walk, "Begin the Reading")
        for _ in 0..<3 { answerWord(walk, right: true) }
        XCTAssertEqual(desk.state.rank, .keeper)
        XCTAssertTrue(desk.sanctumOpen)
        XCTAssertEqual(desk.locks.count, 0)
        through(walk)

        // Behind the screen: the High Hood, the Last Question, and who's under the hood.
        walk.refresh()
        XCTAssertNil(stage.prop("cult:gate"))
        XCTAssertEqual(stage.usable.first { $0.id == "cultin:spanner" }?.label, "Look at the Spanner")
        desk.use("spanner")
        XCTAssertEqual(walk.said?.text, CultScript.spannerLook)
        desk.use("hood")
        XCTAssertEqual(walk.said?.who, "The High Hood")
        pick(walk, "Ask for the Last Question")
        XCTAssertFalse(desk.state.did(HouseCult.spanner))
        practise(to: 24)
        _ = house.perform(.cult(.tried(day: "2026-10-03")))
        XCTAssertNil(desk.higgins)
        desk.use("hood")
        pick(walk, "Ask for the Last Question")
        pick(walk, "Hear the Last Question")
        for _ in 0..<3 { answerWord(walk, right: true) }
        XCTAssertTrue(desk.state.did(HouseCult.spanner))
        XCTAssertTrue(walk.said?.text.contains("Higgins") ?? false || CultScript.unhooding.map(\.text).contains(walk.said?.text ?? ""))
        through(walk)
        XCTAssertEqual(desk.higgins, CultScript.higginsKnows)
        desk.use("hood")
        XCTAssertEqual(walk.said?.who, "Higgins")
        walk.refresh()
        XCTAssertEqual(stage.usable.first { $0.id == "cultin:spanner" }?.label, "Take the Sacred Spanner")
        desk.use("spanner")
        XCTAssertEqual(desk.state.rank, .bearer)
        XCTAssertEqual(walk.said?.text, CultScript.spannerTaken)

        // Down the hill with it: three hoods are waiting at the circle, and it's theirs to decide.
        walk.refresh()
        XCTAssertNil(stage.prop("cult:spanner"))
        XCTAssertEqual(stage.cult.away, ["ember", "moth", "tallow"])
        use(walk, "tuttles:talk")
        XCTAssertEqual(walk.said?.replies, ["It's time", "Not yet"])
        pick(walk, "It's time")
        through(walk)
        XCTAssertEqual(walk.said?.replies, ["Open him", "Tighten him", "Ask him what he wants"])
        pick(walk, "Ask him what he wants")
        XCTAssertEqual(walk.said?.text, CultScript.wants)
        pick(walk, "Open him")
        XCTAssertEqual(desk.state.rank, .ended)
        XCTAssertEqual(desk.state.ending, "opened")
        through(walk)
        XCTAssertEqual(house.coins, purse.coins + 3 * HouseCult.wordCoins + 560)
        XCTAssertEqual(house.gems, purse.gems + 10)
        walk.refresh()
        XCTAssertEqual(stage.cult.away, [])
        XCTAssertNotNil(stage.prop("cult:saucer"))
        XCTAssertNil(stage.prop("cult:ring"))
        // After it: the day's crisis again, and the hoods still hear a word.
        use(walk, "tuttles:talk")
        XCTAssertEqual(walk.said?.footnote?.hasPrefix("Today: "), true)
        desk.use("quill")
        XCTAssertTrue(walk.said?.replies.contains("Say a word truly") ?? false)
        // Nothing was paid twice.
        XCTAssertEqual(house.state.paid.filter { $0.hasPrefix("cult:rank:") }.count, 5)
    }

    func testTheRobeGoesOnAndComesOff() {
        let (walk, stage) = walking()
        let desk = walk.cult, house = HouseStore.shared
        desk.wear(true)
        XCTAssertFalse(desk.state.robed, "there's no robe to wear yet")
        desk.use("pegs")
        XCTAssertEqual(walk.said?.replies, [])
        house.forgetCult(as: .novice)
        walk.refresh()
        XCTAssertTrue(desk.state.robed)
        stage.warp(to: HouseCult.door + SIMD2(3, 0))
        pump(stage, 0.1)
        XCTAssertNotNil(stage.scene.rootNode.childNode(withName: "who:Oscar", recursively: true)?.childNodes.first { $0.childNode(withName: "body", recursively: false) != nil })
        desk.use("pegs")
        XCTAssertEqual(walk.said?.replies, ["Hang it up"])
        walk.answer(0)
        XCTAssertFalse(desk.state.robed)
        walk.refresh()
        pump(stage, 0.1)
        XCTAssertNil(stage.scene.rootNode.childNode(withName: "who:Oscar", recursively: true)?.childNodes.first { $0.childNode(withName: "body", recursively: false) != nil })
        desk.wear(true)
        XCTAssertTrue(desk.state.robed)
    }

    func testTheHoodsAreWalkedUpToWhereverTheyveGotTo() {
        let (walk, stage) = walking()
        pump(stage, 0.5)
        // Out of doors: the six of them, wherever they are; in the hall, the hall's three, and none through the wall.
        for id in ["wick", "ember", "latch"] {
            let at = stage.cult.place(of: id)!
            stage.warp(to: at + SIMD2(0.8, 0.5))
            pump(stage, 0.1)
            XCTAssertEqual(stage.within?.id, "cult:\(id)", id)
            XCTAssertEqual(stage.within?.label, "Talk to \(HouseCult.member(id)!.name)")
        }
        XCTAssertEqual(stage.cult.about(inside: false).count, 6)
        XCTAssertEqual(stage.cult.about(inside: true).map(\.member.id), ["cinder", "vellum", "hood"])
        walk.use()
        XCTAssertEqual(walk.said?.who, "Brother Latch")
        // Moth walks the lawn along the hall's south wall: from there, nothing in the hall's in reach.
        stage.warp(to: SIMD2(42, -40.4))
        pump(stage, 0.1)
        XCTAssertFalse(stage.within?.id.hasPrefix("cultin:") ?? false)
        XCTAssertNotEqual(stage.within?.id, "cult:cinder")
        HouseStore.shared.forgetCult(as: .keeper)
        walk.refresh()
        stage.warp(to: stage.cult.place(of: "cinder")! + SIMD2(0.7, 0.4))
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.id, "cult:cinder")
        stage.warp(to: HouseCult.lectern + SIMD2(-0.9, -0.3))
        pump(stage, 0.1)
        XCTAssertTrue(["cultin:book", "cult:vellum"].contains(stage.within?.id ?? ""), stage.within?.id ?? "nothing")
        // The hall's music is the dark one, and it's let go of outside (away from Tuttles).
        walk.refresh()
        XCTAssertTrue(walk.cult.dark)
        XCTAssertTrue(HouseMusic.shared.dreading)
        stage.warp(to: HouseCult.door + SIMD2(6, 0))
        pump(stage, 0.1)
        walk.refresh()
        XCTAssertFalse(walk.cult.dark)
        XCTAssertFalse(HouseMusic.shared.dreading)
    }

    func testMomAndDadAreShownRoundAndToldHowTheirsAreDoing() {
        let (walk, stage) = walking(grown: true)
        let desk = walk.cult, house = HouseStore.shared
        XCTAssertFalse(desk.begun)
        XCTAssertTrue(desk.hallOpen && desk.sanctumOpen)
        XCTAssertEqual(desk.locks.count, 0)
        XCTAssertNil(stage.prop("cult:door"))
        XCTAssertNotNil(stage.prop("cult:spanner"))
        XCTAssertNotNil(stage.prop("cult:flame:3"))
        desk.use("wick")
        XCTAssertEqual(walk.said?.who, "Brother Wick")
        XCTAssertEqual(walk.said?.replies, [], "there's nothing for a grown-up to win")
        desk.use("spanner")
        XCTAssertEqual(walk.said?.text, CultScript.spannerLook)
        desk.use("candle:0")
        desk.use("pegs")
        XCTAssertEqual(walk.said?.replies, [])
        XCTAssertNil(house.state.cult)
        XCTAssertFalse(desk.tuttles(crisis: {}))
        XCTAssertNil(desk.higgins)
    }

    func testHigginsAndSirReginaldKnowSomethingOfIt() {
        XCTAssertTrue(HouseChats.neighbour("reginald")?.about.contains { $0.contains("reading group") } ?? false)
        let higgins = HouseChats.walkers.first { $0.name == "Higgins" }
        XCTAssertTrue(higgins?.topics.first?.ask.contains("hoods") ?? false)
        let (walk, _) = walking()
        let n = HouseChats.walkers.firstIndex { $0.name == "Higgins" }!
        walk.talkToWalker(n)
        XCTAssertTrue(higgins!.hello.contains(walk.said?.text ?? ""))
        HouseStore.shared.forgetCult(as: .bearer)
        walk.said = nil
        walk.talkToWalker(n)
        XCTAssertEqual(walk.said?.text, CultScript.higginsKnows)
    }
}
