import SceneKit
import XCTest
@testable import Tuttles

/// Jumps, and the BMX track: HouseDirt, HouseBMX, and what riding makes of them (HouseWalk).
@MainActor
final class HouseBMXTests: XCTestCase {
    private let brother = "brother"

    /// The store opened for a made-up kid, the town on a stage, and a walkabout of it.
    private func town(built: [String] = []) -> (me: String, stage: HouseStage, walkabout: HouseWalkabout) {
        let house = HouseStore.shared
        house.open(for: UUID(), name: "Oscar")
        let me = house.owner!.uuidString.lowercased()
        house.demo(coins: 5_000, gems: 20, street: [HouseNeighbour(kid: brother, name: "Sebastian", me: false, state: HouseState(), look: .sebastian)],
                   town: HouseWalkabout.demoTown(me: me, brother: brother))
        for id in built { house.post("chip", data: .init(project: id, coins: HouseProjects.project(id)!.cost)) }
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: me, name: "Oscar", mine: true, state: house.state, look: .oscar)])
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.refresh()
        return (me, stage, walkabout)
    }

    private func here(_ stage: HouseStage) throws -> SIMD3<Float> { try XCTUnwrap(stage.whereabouts).at }

    /// The keys held (as a car's driven) for so long: how high off the flat they got, at the most.
    @discardableResult
    private func drive(_ stage: HouseStage, _ way: SIMD2<Float>, _ seconds: Float, until done: (() -> Bool)? = nil) -> Float {
        stage.steer(way, driving: true)
        var high: Float = 0
        for _ in 0..<Int(seconds * 60) {
            stage.tick(1.0 / 60)
            high = max(high, stage.whereabouts?.at.y ?? 0)
            if done?() == true { break }
        }
        return high
    }

    // MARK: Shapes

    func testAShapeOfDirtIsAsHighAsItsMade() {
        // A ramp of boards: up from one end to a sheer drop at the other, and sheer at its sides.
        let kicker = HouseDirt.Shape.kicker(at: SIMD2(10, 20), yaw: .pi / 2, long: 4, wide: 2, high: 1)
        XCTAssertEqual(kicker.height(at: SIMD2(8.01, 20)), 0, accuracy: 0.01)
        XCTAssertEqual(kicker.height(at: SIMD2(10, 20)), 0.5, accuracy: 0.01)
        XCTAssertEqual(kicker.height(at: SIMD2(11.99, 20.9)), 1, accuracy: 0.01)
        XCTAssertEqual(kicker.height(at: SIMD2(12.05, 20)), 0)
        XCTAssertEqual(kicker.height(at: SIMD2(10, 21.1)), 0)
        // A roller: nothing at its ends, its height in the middle, and its sides come up gently.
        let roller = HouseDirt.Shape.roller(at: .zero, yaw: 0, long: 4, wide: 4, high: 0.6)
        XCTAssertEqual(roller.height(at: .zero), 0.6, accuracy: 0.01)
        XCTAssertEqual(roller.height(at: SIMD2(0, 1.99)), 0, accuracy: 0.01)
        XCTAssertLessThan(roller.height(at: SIMD2(1.9, 0)), 0.2)
        XCTAssertGreaterThan(roller.height(at: SIMD2(1.9, 0)), 0)
        // A tabletop: flat along the top.
        let table = HouseDirt.Shape.table(at: .zero, yaw: 0, long: 10, wide: 4, high: 0.9, up: 0.3, down: 0.3)
        XCTAssertEqual(table.height(at: SIMD2(0, -1.9)), 0.9, accuracy: 0.001)
        XCTAssertEqual(table.height(at: SIMD2(0, 1.9)), 0.9, accuracy: 0.001)
        XCTAssertEqual(table.height(at: SIMD2(0, -3.5)), 0.45, accuracy: 0.01)
        // A bank: nothing inside the bend, its height at the outside of it, and only round the part it's round.
        let bank = HouseDirt.Shape(at: .zero, .bank(inner: 10, outer: 13, back: 1, from: -.pi / 2, to: .pi / 2, high: 1))
        XCTAssertEqual(bank.height(at: SIMD2(9, 0)), 0)
        XCTAssertEqual(bank.height(at: SIMD2(13, 0)), 1, accuracy: 0.01)
        XCTAssertEqual(bank.height(at: SIMD2(14.5, 0)), 0)
        XCTAssertEqual(bank.height(at: SIMD2(-13, 0)), 0)
        // And each is something to see.
        for shape in [kicker, roller, table, bank] { XCTAssertNotNil(HouseDirt.mound([shape], about: shape.at, HouseTown.flat("b78b58")).geometry) }
        XCTAssertEqual(HouseDirt.height(at: SIMD2(10, 20), among: [kicker, roller]), 0.5, accuracy: 0.01)
    }

    // MARK: Jumps

    func testOffTheTopOfARampIsAJumpAndNotAWreck() throws {
        let (_, stage, _) = town()
        var wrecks = 0
        stage.wrecked = { _, _ in wrecks += 1 }
        let ramp = HouseBay.ramp, mid = (ramp.lo.y + ramp.hi.y) / 2
        // At Bex's ramp from the foot of it, flat out: up it, off the top, through the air, and down again further on.
        stage.warp(to: SIMD2(ramp.lo.x - 9, mid), yaw: .pi / 2)
        stage.ride(.scooter)
        var top: Float = 0, flown: Float = 0, lip: Float?
        stage.steer(SIMD2(0, 1), driving: true)
        for _ in 0..<300 {
            stage.tick(1.0 / 60)
            let at = try here(stage)
            top = max(top, at.y)
            if at.x > ramp.hi.x, at.y > 0.05 { lip = lip ?? at.x; flown = at.x - (lip ?? at.x) }
            if at.x > ramp.hi.x + 1, at.y <= 0.001 { break }
        }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(wrecks, 0)
        XCTAssertEqual(stage.riding, .scooter, "still on it")
        XCTAssertGreaterThan(top, 0.95, "higher than the top of the ramp")
        XCTAssertGreaterThan(flown, 3, "and a good way through the air")
        XCTAssertEqual(try here(stage).y, 0, accuracy: 0.001, "down again")
        XCTAssertGreaterThan(try here(stage).x, ramp.hi.x + 3)
        // Slowly, it's ridden up and dropped off the end of: no more than that.
        stage.warp(to: SIMD2(ramp.lo.x - 1.5, mid), yaw: .pi / 2)
        stage.ride(.scooter)
        stage.steer(SIMD2(0, 0.15), driving: true)
        var slow: Float = 0
        for _ in 0..<240 { stage.tick(1.0 / 60); slow = max(slow, try here(stage).y) }
        XCTAssertEqual(slow, 0.95, accuracy: 0.12)
        XCTAssertGreaterThan(try here(stage).x, ramp.hi.x)
        XCTAssertEqual(stage.riding, .scooter)
        // Into the back of it, though, it's the wall it looks like.
        stage.warp(to: SIMD2(ramp.hi.x + 8, mid), yaw: -.pi / 2)
        stage.ride(.scooter)
        stage.steer(SIMD2(0, 1), driving: true)
        for _ in 0..<150 where stage.riding != nil { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNil(stage.riding)
        XCTAssertEqual(wrecks, 1)
        XCTAssertGreaterThan(try here(stage).x, ramp.hi.x)
        // On foot it's walked up, and stepped off the end of; and not walked into from behind.
        for _ in 0..<Int(HouseRide.dazed * 60) + 30 { stage.tick(1.0 / 60) }
        let look = stage.looking.yaw
        func keys(_ d: SIMD2<Float>) -> SIMD2<Float> { SIMD2(simd_dot(d, SIMD2(cos(look), -sin(look))), simd_dot(d, SIMD2(-sin(look), -cos(look)))) }
        stage.warp(to: SIMD2(ramp.lo.x - 1, mid))
        stage.steer(keys(SIMD2(1, 0)))
        var walked: Float = 0
        for _ in 0..<50 { stage.tick(1.0 / 60); walked = max(walked, try here(stage).y) }
        XCTAssertGreaterThan(walked, 0.5)
        for _ in 0..<60 { stage.tick(1.0 / 60) }
        XCTAssertEqual(try here(stage).y, 0, accuracy: 0.001)
        XCTAssertGreaterThan(try here(stage).x, ramp.hi.x)
        stage.warp(to: SIMD2(ramp.hi.x + 1.5, mid))
        stage.steer(keys(SIMD2(-1, 0)))
        for _ in 0..<90 { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        XCTAssertGreaterThan(try here(stage).x, ramp.hi.x, "its tall end's in the way")
        XCTAssertEqual(try here(stage).y, 0, accuracy: 0.001)
    }

    // MARK: The track

    func testTheTracksInTheFieldSouthOfTheTownAtTheEndOfATrail() {
        // Everywhere it goes is somewhere to walk: the trail, the oval, the way down off the hill, the jump line.
        let line = stride(from: HouseBMX.jumpTo, through: HouseBMX.jumpFrom, by: 2).map { SIMD2($0, HouseBMX.jumpLine) }
        let slip = (0...18).map { HouseBMX.slip - HouseBMX.slipWay * Float($0) }
        for p in HouseBMX.trail + HouseBMX.oval + line + slip {
            XCTAssertEqual(HouseTown.afoot(p), p, "\(p)")
            XCTAssertEqual(HouseTown.height(at: p), 0)
            XCTAssertTrue(HouseBay.afoot(p))
        }
        // The trail leaves Russell St's pavement and comes to the home straight; no tree stands on it, nor on any of the track.
        XCTAssertEqual(HouseBMX.trail[0].y, HouseTown.south + HouseTown.roadWidth / 2 + HouseTown.walk, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(HouseBMX.trail.last).y, HouseBMX.home - HouseBMX.wide / 2, accuracy: 0.01)
        let ground = HouseTown.ground
        for p in HouseBMX.trail { XCTAssertFalse(ground.posts.contains { simd_distance($0.at, p) < $0.radius + 1 }, "a tree on the trail at \(p)") }
        for p in HouseBMX.oval + line + slip { XCTAssertFalse(ground.posts.contains { simd_distance($0.at, p) < $0.radius + HouseBMX.wide / 2 }, "something on the track at \(p)") }
        // Off the side of the trail it's still the field; a long way off, it's back to the track or the town.
        XCTAssertEqual(HouseTown.afoot(SIMD2(20, 70)), SIMD2(20, 70))
        XCTAssertEqual(HouseTown.afoot(SIMD2(60, 110)), SIMD2(HouseBMX.walk.hi.x, 110))
        XCTAssertEqual(HouseTown.afoot(SIMD2(0, 200)), SIMD2(0, HouseBMX.walk.hi.y))
        XCTAssertEqual(HouseTown.afoot(SIMD2(80, 50)), SIMD2(80, HouseTown.south + 9))
        XCTAssertEqual(HouseTown.afoot(SIMD2(20, 30)), SIMD2(20, 30), "and the town's as it was")
        // As it comes: two small bumps. Each thing bought is there to ride over; the rollers take the bumps' place.
        XCTAssertEqual(HouseBMX.dirt(built: []), HouseBMX.bumps)
        XCTAssertEqual(HouseBMX.dirt(built: ["pond", "bmx-rollers"]).count, 4)
        XCTAssertEqual(HouseBMX.dirt(built: ["bmx-berms", "bmx-table"]).count, 5)
        XCTAssertTrue(HouseBMX.shapes(of: "bmx-clock").isEmpty)
        XCTAssertEqual(HouseProjects.ground(built: []).dirt.count, 3, "with Bex's ramp, by the bay")
        // Six things to buy, each one of the town's projects, each with somewhere of its own for its sign that's off the track.
        XCTAssertEqual(HouseBMX.projects.count, 6)
        XCTAssertEqual(Set(HouseBMX.projects.map(\.place)).count, 6)
        let all = HouseBMX.dirt(built: HouseBMX.projects.map(\.id))
        for project in HouseBMX.projects {
            XCTAssertEqual(HouseProjects.project(project.id), project)
            XCTAssertTrue(project.place.atTrack)
            XCTAssertFalse(project.site)
            XCTAssertLessThanOrEqual(project.cost, 1000, "a few days' coins, not a month's")
            let sign = project.place.at
            XCTAssertEqual(HouseTown.afoot(sign), sign)
            XCTAssertEqual(HouseDirt.height(at: sign, among: all), 0, "\(project.id)'s sign is on the dirt")
            XCTAssertFalse(HouseBMX.oval.contains { simd_distance($0, sign) < HouseBMX.wide / 2 + 0.5 }, "\(project.id)'s sign is on the track")
            XCTAssertNotNil(HouseTownProps.made(project.model))
        }
        XCTAssertNotNil(HouseTownProps.made("bmx:bumps"))
        XCTAssertNil(HouseTownProps.made("bmx:loop-the-loop"))
        XCTAssertTrue(HouseProjects.all.first?.site ?? false, "the pond still has its building site")
        // There's something to ride at the top of the trail, and by the gate.
        XCTAssertTrue(HouseRide.town.contains { $0.id == "bmx-trail" && simd_distance($0.at, HouseBMX.trail[0]) < 9 })
        XCTAssertEqual(HouseRide.town.filter { $0.id.hasPrefix("bmx-gate") }.count, 3)
        XCTAssertTrue(HouseRide.town.contains { $0.id.hasPrefix("bmx-gate") && $0.kind == .bike })
    }

    func testWhatsBoughtForTheTrackIsBuiltAndRiddenOver() throws {
        // Nothing bought: a sign for each, to chip in at, and the two bumps.
        var (_, stage, walkabout) = town()
        XCTAssertEqual(stage.usable.filter { $0.id.hasPrefix("sign:bmx-") }.count, 6)
        XCTAssertEqual(stage.usable.first { $0.id == "sign:bmx-table" }?.label, "Chip in to the tabletop")
        XCTAssertNotNil(stage.prop("bmx:bumps"))
        XCTAssertNotNil(stage.prop("sign:bmx:More to come"))
        XCTAssertNil(stage.prop("site:bmx-table"))
        XCTAssertNil(stage.prop("built:bmx-table"))
        // Over a bump, flat out: up and down with it.
        stage.warp(to: SIMD2(HouseBMX.half - 2, HouseBMX.back), yaw: -.pi / 2)
        stage.ride(.bike)
        XCTAssertGreaterThan(drive(stage, SIMD2(0, 1), 1.6), 0.2)
        XCTAssertEqual(stage.riding, .bike)
        // The tabletop, paid for by the family: it's there, its sign's gone, and at speed it's cleared in one.
        let table = try XCTUnwrap(HouseProjects.project("bmx-table")), purse = HouseStore.shared.coins
        walkabout.chip(200, into: table)
        XCTAssertEqual(HouseStore.shared.coins, purse - 200)
        XCTAssertEqual(walkabout.town.projects["bmx-table"], 200)
        walkabout.chip(500, into: table)
        XCTAssertEqual(HouseStore.shared.coins, purse - 500, "no more than it wanted")
        XCTAssertEqual(walkabout.said?.text, table.done)
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("built:bmx-table"))
        XCTAssertFalse(stage.usable.contains { $0.id == "sign:bmx-table" })
        XCTAssertNotNil(stage.prop("sign:bmx:1 of 6 built"))
        var wrecks = 0
        stage.wrecked = { _, _ in wrecks += 1 }
        stage.warp(to: SIMD2(-HouseBMX.half, HouseBMX.home), yaw: .pi / 2)
        stage.ride(.bike)
        var top: Float = 0, flying: Float = 0
        stage.steer(SIMD2(0, 1), driving: true)
        var landed: Float?
        for _ in 0..<300 {
            stage.tick(1.0 / 60)
            let at = try here(stage)
            top = max(top, at.y)
            // (Past the far end of it, and still higher than its top.)
            if at.x > 5.5, at.y > 0.95 { flying += 1.0 / 60 }
            if at.x > 5.5, at.y <= 0.001 { landed = at.x; break }
        }
        XCTAssertLessThan(try XCTUnwrap(landed), HouseBMX.half - 2, "down before the bend, flat out on the quicker of the two")
        XCTAssertGreaterThan(top, 1.1, "higher than the top of it")
        XCTAssertGreaterThan(flying, 0.2)
        XCTAssertEqual(try here(stage).y, 0, accuracy: 0.001)
        XCTAssertEqual(wrecks, 0)
        XCTAssertEqual(stage.riding, .bike)
        // Everything bought: up the back of the start hill and down the front, and The Big One flat out.
        (_, stage, walkabout) = town(built: HouseBMX.projects.map(\.id))
        stage.wrecked = { _, _ in wrecks += 1 }
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("sign:bmx-") })
        XCTAssertNil(stage.prop("bmx:bumps"))
        XCTAssertNotNil(stage.prop("built:bmx-rollers"))
        XCTAssertNotNil(stage.prop("sign:bmx:All built"))
        let way = HouseBMX.slipWay
        stage.warp(to: HouseBMX.slip - way * 17.5, yaw: atan2(way.x, way.y))
        stage.ride(.scooter)
        XCTAssertGreaterThan(drive(stage, SIMD2(0, 0.5), 3), 1.75, "the top of the hill")
        XCTAssertEqual(stage.riding, .scooter)
        stage.warp(to: SIMD2(HouseBMX.jumpFrom - 1, HouseBMX.jumpLine), yaw: -.pi / 2)
        stage.ride(.bike)
        var down = false
        let big = drive(stage, SIMD2(0, 1), 5) {
            let at = (try? self.here(stage)) ?? .zero
            down = at.x < -22 && at.y < 0.01
            return down
        }
        XCTAssertGreaterThan(big, 2.2, "a long way up")
        XCTAssertTrue(down, "and down the far side of the hill it lands on")
        XCTAssertEqual(stage.riding, .bike)
        XCTAssertEqual(wrecks, 0)
        stage.steer(.zero)
    }

    // MARK: Laps

    func testALapsTheWholeOvalTheRightWayRound() {
        var lap = HouseBMX.Lap()
        let home = HouseBMX.home, back = HouseBMX.back, line = HouseBMX.line
        /// Along a row of points at a steady ten metres a second: what the clock said of it.
        func go(_ points: [SIMD2<Float>]) -> [HouseBMX.Lap.Event] {
            var out: [HouseBMX.Lap.Event] = []
            for i in 1..<points.count {
                let far = simd_distance(points[i - 1], points[i]), steps = max(1, Int(far / 0.2))
                for k in 1...steps {
                    if let event = lap.step(0.02, at: points[i - 1] + (points[i] - points[i - 1]) * Float(k) / Float(steps)) { out.append(event) }
                }
            }
            return out
        }
        let round: [SIMD2<Float>] = [SIMD2(line - 2, home), SIMD2(17, home), SIMD2(29, 112), SIMD2(17, back), SIMD2(-17, back), SIMD2(-29, 112), SIMD2(-17, home), SIMD2(line + 2, home)]
        let events = go(round)
        XCTAssertEqual(events.first, .began)
        guard case .lapped(let seconds)? = events.last else { return XCTFail("no lap: \(events)") }
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(seconds, 14.5, accuracy: 2.5)
        // Straight round again: a lap each time, and no starting over.
        XCTAssertEqual(go([SIMD2(line + 2, home)] + round.dropFirst()).count, 1)
        // Across the middle isn't one: over the line twice, and the clock's only started again.
        lap = HouseBMX.Lap()
        XCTAssertEqual(go([SIMD2(line - 2, home), SIMD2(12, home), SIMD2(12, 112), SIMD2(-14, 112), SIMD2(-14, home), SIMD2(line + 2, home)]), [.began, .began])
        // Nor is the wrong way round.
        lap = HouseBMX.Lap()
        XCTAssertEqual(go(round.reversed()), [])
        // Off for a wander part way round, it's forgotten.
        lap = HouseBMX.Lap()
        XCTAssertEqual(go([SIMD2(line - 2, home), SIMD2(17, home), SIMD2(29, 112)]), [.began])
        XCTAssertEqual(lap.passed, 2)
        _ = lap.step(0.02, at: SIMD2(0, 30))
        XCTAssertEqual(lap.passed, 0)
        XCTAssertEqual(HouseBMX.time(14.24), "14.2 seconds")
        XCTAssertEqual(HouseBMX.time(64), "1 minute 4.0")
        XCTAssertEqual(HouseBMX.time(125.55), "2 minutes 5.6")
    }

    func testTheClockTimesALapOfEverythingThatsBuilt() throws {
        let (me, stage, walkabout) = town(built: HouseBMX.projects.map(\.id))
        UserDefaults.standard.removeObject(forKey: "tuttles.bmx.best.\(me)")
        XCTAssertNil(walkabout.bestLap)
        var wrecks = 0
        stage.wrecked = { _, _ in wrecks += 1 }
        var events: [HouseBMX.Lap.Event] = []
        let told = stage.lapped
        stage.lapped = { event, kind in events.append(event); told?(event, kind) }
        // Round the oval on an eBike, a stick pointed at the track a little way ahead, as fast as it'll go.
        let oval = HouseBMX.oval, look = stage.looking.yaw
        stage.warp(to: SIMD2(HouseBMX.line - 4, HouseBMX.home), yaw: .pi / 2)
        stage.ride(.bike)
        var top: Float = 0
        for _ in 0..<(40 * 60) {
            let at = try here(stage), p = SIMD2(at.x, at.z)
            top = max(top, at.y)
            let near = oval.indices.min { simd_distance(oval[$0], p) < simd_distance(oval[$1], p) } ?? 0
            let d = simd_normalize(oval[(near + 4) % oval.count] - p)
            stage.steer(SIMD2(simd_dot(d, SIMD2(cos(look), -sin(look))), simd_dot(d, SIMD2(-sin(look), -cos(look)))))
            stage.tick(1.0 / 60)
            RunLoop.main.run(until: Date().addingTimeInterval(0.0002))
            if events.count >= 2 { break }
        }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(wrecks, 0)
        XCTAssertEqual(stage.riding, .bike)
        XCTAssertEqual(events.first, .began)
        guard events.count == 2, case .lapped(let seconds) = events[1] else { return XCTFail("no lap: \(events)") }
        XCTAssertGreaterThan(seconds, 9)
        XCTAssertLessThan(seconds, 24)
        XCTAssertGreaterThan(top, 0.9, "off the ground somewhere on the way")
        XCTAssertEqual(try XCTUnwrap(walkabout.bestLap), Double(seconds), accuracy: 0.001)
        XCTAssertEqual(walkabout.toast, "A lap on the eBike: \(HouseBMX.time(seconds)). Your best yet.")
        XCTAssertNotNil(stage.prop("sign:bmx:Best lap: \(HouseBMX.time(seconds))"))
        // A slower one's only a lap; a quicker one's the best.
        walkabout.lap(.lapped(seconds: seconds + 3), on: nil)
        XCTAssertEqual(walkabout.toast, "A lap on foot: \(HouseBMX.time(seconds + 3)). Your best is \(HouseBMX.time(seconds)).")
        walkabout.lap(.lapped(seconds: seconds - 1), on: .scooter)
        XCTAssertEqual(try XCTUnwrap(walkabout.bestLap), Double(seconds - 1), accuracy: 0.001)
        UserDefaults.standard.removeObject(forKey: "tuttles.bmx.best.\(me)")
        // With no clock, there's nothing to say about it.
        let bare = town(built: ["bmx-table"])
        UserDefaults.standard.removeObject(forKey: "tuttles.bmx.best.\(bare.me)")
        bare.walkabout.lap(.lapped(seconds: 12), on: .bike)
        XCTAssertNil(bare.walkabout.bestLap)
        XCTAssertNil(bare.walkabout.toast)
    }
}
