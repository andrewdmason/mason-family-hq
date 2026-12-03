import SceneKit
import XCTest
@testable import Tuttles

/// Walking about the town and what there is to do in it: HouseWalk, HouseWalkabout, and the rules of the
/// garden, the finds, the town's projects, the museum, the neighbours, and who else is about.
@MainActor
final class HouseWalkTests: XCTestCase {
    private let brother = "brother"

    /// A house with a few rooms on the ground floor and one upstairs.
    private func home() -> HouseState {
        var state = HouseState()
        state.coins = 5_000
        state.gems = 60
        for id in ["living", "kitchen"] { XCTAssertTrue(state.unlock(HouseCatalog.room(id)!)) }
        let den = HouseCatalog.room("den")!
        if let up = state.place(for: "den", on: 1, near: HousePlot(12, 20, floor: 1)) { XCTAssertTrue(state.unlock(den, at: up)) }
        return state
    }

    /// The store opened for a made-up kid, with a brother on the street and the demo's town going on.
    private func open(_ state: HouseState? = nil, theirs: HouseState = HouseState()) -> String {
        let house = HouseStore.shared
        house.open(for: UUID(), name: "Oscar")
        let me = house.owner!.uuidString.lowercased()
        house.demo(coins: 5_000, gems: 20, street: [HouseNeighbour(kid: brother, name: "Sebastian", me: false, state: theirs, look: .sebastian)],
                   town: HouseWalkabout.demoTown(me: me, brother: brother))
        return me
    }

    private func stage(_ me: String, mine: HouseState, theirs: HouseState = HouseState()) -> HouseStage {
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: me, name: "Oscar", mine: true, state: mine, look: .oscar),
                    HouseShown(kid: brother, name: "Sebastian", mine: false, state: theirs, look: .sebastian)])
        return stage
    }

    /// Let the town go on for a while, with the keys held one way (across the screen, up it).
    private func pump(_ stage: HouseStage, _ seconds: Float, steer: SIMD2<Float> = .zero) {
        stage.steer(steer)
        for _ in 0..<max(1, Int(seconds * 60)) { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        stage.tick(1.0 / 60)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }

    /// Hold the keys towards a point of the town until they're there, or it's taken too long.
    @discardableResult
    private func walk(_ stage: HouseStage, to goal: SIMD2<Float>, within: Float = 0.35) -> Bool {
        for _ in 0..<600 {
            guard let at = stage.whereabouts?.at else { return false }
            let gap = goal - SIMD2(at.x, at.z)
            if simd_length(gap) < within { break }
            let yaw = stage.looking.yaw, d = simd_normalize(gap)
            let away = SIMD2(-sin(yaw), -cos(yaw)), right = SIMD2(cos(yaw), -sin(yaw))
            stage.steer(SIMD2(simd_dot(d, right), simd_dot(d, away)))
            stage.tick(1.0 / 60)
        }
        stage.steer(.zero)
        stage.tick(1.0 / 60)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        guard let at = stage.whereabouts?.at else { return false }
        return simd_distance(SIMD2(at.x, at.z), goal) < within + 0.1
    }

    // MARK: What's in the way

    func testWallsStopThemAndTheFrontDoorLetsThemIn() throws {
        let built = HouseBuilt(HouseShown(kid: "h", name: "H", mine: true, state: home(), look: .oscar), on: HouseTown.oscar, sky: .noon)
        var ground = HouseGround()
        ground.houses["h"] = HouseGround.storeys(of: built)
        ground.bounds["h"] = .init(lo: SIMD2(-200, -200), hi: SIMD2(200, 200))
        let step = try XCTUnwrap(built.step), origin = SIMD2(built.lot.x, built.lot.z)
        let outside = origin + SIMD2(step.outside.x, step.outside.z), inside = origin + SIMD2(step.inside.x, step.inside.z)
        let way = simd_normalize(inside - outside)
        // Straight at the front door, they're through it.
        var p0 = outside
        for _ in 0..<30 { p0 = ground.settle(p0 + way * 0.1, from: p0, house: nil, floor: 0) }
        XCTAssertGreaterThan(simd_dot(p0 - outside, way), 2.5)
        // Straight at any metre of wall, from either side, they're stopped at it. (The walls alone: nothing
        // else to nudge them along it.)
        var bare = HouseGround()
        var walls = try XCTUnwrap(ground.houses["h"]?[0])
        walls.posts = []
        walls.boxes = []
        bare.houses["h"] = [0: walls]
        bare.bounds["h"] = ground.bounds["h"]
        XCTAssertGreaterThan(walls.walls.count, 40)
        for wall in walls.walls {
            let mid = (wall.a + wall.b) / 2, along = simd_normalize(wall.b - wall.a)
            for normal in [SIMD2(-along.y, along.x), SIMD2(along.y, -along.x)] {
                var q = mid + normal * 0.9
                for _ in 0..<25 { q = bare.settle(q - normal * 0.1, from: q, house: nil, floor: 0) }
                XCTAssertGreaterThan(simd_dot(q - mid, normal), HouseGround.reach - 0.03, "walked through the wall at \(mid)")
            }
        }
        // Upstairs there's no walking off the edge of the floor, and the walls up there are their own.
        let up = try XCTUnwrap(ground.houses["h"]?[1])
        XCTAssertFalse(up.floored.isEmpty)
        let cell = try XCTUnwrap(up.floored.first)
        var p = SIMD2(Float(cell.x) + 0.5, Float(cell.z) + 0.5)
        for _ in 0..<400 { p = ground.settle(p + SIMD2(0.1, 0), from: p, house: "h", floor: 1) }
        XCTAssertTrue(up.floored.contains(HouseCell(x: Int(p.x.rounded(.down)), z: Int(p.y.rounded(.down)))), "walked off the upstairs floor to \(p)")
        // The town's own: a tree's trunk is walked round, not through.
        var open = HouseGround()
        open.posts = [.init(at: SIMD2(0, 0), radius: 0.5)]
        var q = SIMD2<Float>(-2, 0.05)
        for _ in 0..<60 {
            q = open.settle(q + SIMD2(0.1, 0), from: q, house: nil, floor: 0)
            XCTAssertGreaterThanOrEqual(simd_length(q), 0.5 + HouseGround.reach - 0.01)
        }
        XCTAssertGreaterThan(q.x, 1.5, "got stuck on the tree")
        // And the town has its things in the way: every neighbour's house, the big place.
        XCTAssertGreaterThan(HouseTown.ground.boxes.count, 10)
        XCTAssertGreaterThan(HouseTown.ground.posts.count, 50)
    }

    func testTheBigPlaceIsUpAHillAndTheDriveIsTheWayUp() throws {
        // The ground's flat everywhere but the hill; its top is flat; its sides are nowhere to stand.
        XCTAssertEqual(HouseTown.height(at: SIMD2(0, 0)), 0)
        XCTAssertEqual(HouseTown.height(at: SIMD2(44, -50)), HouseTown.hillHigh)
        XCTAssertNil(HouseTown.height(at: SIMD2(44, -36)))
        XCTAssertNil(HouseTown.height(at: SIMD2(19, -50)))
        // The drive starts on Avalon's pavement, on the flat, and comes out on top; it only ever goes up.
        let drive = HouseTown.drive
        XCTAssertEqual(drive.first?.high, 0)
        XCTAssertEqual(drive.last?.high, HouseTown.hillHigh)
        XCTAssertEqual(drive.map(\.high), drive.map(\.high).sorted())
        for point in drive { XCTAssertEqual(HouseTown.height(at: point.at) ?? -1, point.high, accuracy: 0.05, "\(point.at)") }
        XCTAssertLessThan(abs(drive[0].at.y - HouseTown.avalon(drive[0].at.x)), HouseTown.roadWidth)
        // Walked: straight at the bank from the back of Sebastian's lot they're stopped at its foot; up the
        // drive, a point at a time, they're on the top, as high as it is.
        let me = open()
        let stage = stage(me, mine: HouseState())
        stage.setPlayer(look: .oscar, name: "Oscar", home: me)
        stage.warp(to: SIMD2(60, -32))
        XCTAssertFalse(walk(stage, to: SIMD2(60, -45)))
        let stopped = try XCTUnwrap(stage.whereabouts?.at)
        XCTAssertGreaterThan(stopped.z, HouseTown.hill.hi.y - 0.1, "walked up the bank")
        XCTAssertEqual(stopped.y, 0)
        stage.warp(to: drive[0].at)
        var high: Float = 0
        for point in drive.dropFirst() {
            XCTAssertTrue(walk(stage, to: point.at, within: 0.5), "stuck on the drive before \(point.at)")
            let y = try XCTUnwrap(stage.whereabouts?.at.y)
            XCTAssertGreaterThanOrEqual(y, high - 0.05)
            high = y
        }
        XCTAssertEqual(stage.whereabouts?.at.y ?? 0, HouseTown.hillHigh, accuracy: 0.05)
        // On top they can walk about the gravel and up to the house, but not off the edge.
        XCTAssertTrue(walk(stage, to: SIMD2(56, -43)))
        XCTAssertFalse(walk(stage, to: SIMD2(56, -30)))
        XCTAssertEqual(stage.whereabouts?.at.y ?? 0, HouseTown.hillHigh, accuracy: 0.05)
        // Nothing to find up there or on the drive, and no tree in the way of it.
        for day in 1...20 {
            for spot in HouseFinds.spots(for: "oscar", day: String(format: "2027-01-%02d", day)) { XCTAssertEqual(HouseTown.height(at: spot.at), 0, "\(spot)") }
        }
        for point in drive { XCTAssertFalse(HouseTown.ground.posts.contains { simd_distance($0.at, point.at) < $0.radius + HouseTown.driveWidth / 2 }, "\(point.at)") }
        // Sir Reginald's at home, up top.
        let lion = try XCTUnwrap(HouseNeighbours.residents.first { $0.id == "reginald" }.flatMap(HouseNeighbours.spot))
        XCTAssertEqual(HouseTown.height(at: lion), HouseTown.hillHigh)
    }

    func testTheTownHasPeopleCarsAndOddThingsGoingOn() throws {
        // The ways people and cars go: unbroken, on the flat or the drive, and never through a building.
        let ways: [(String, HouseBustle.Way)] = [("avalon", HouseBustle.avalonRound), ("streets", HouseBustle.streetsRound), ("park", HouseBustle.parkRound),
                                                 ("drive", HouseBustle.driveWay), ("cars", HouseBustle.carRound)]
        for (name, way) in ways {
            XCTAssertGreaterThan(way.length, 40, name)
            var last = way.at(0).p
            var s: Float = 0
            while s < way.length + 5 {
                let spot = way.at(s)
                XCTAssertLessThan(simd_distance(spot.p, last), 1.6, "\(name) jumps at \(s)")
                XCTAssertEqual(simd_length(spot.heading), 1, accuracy: 0.01, name)
                XCTAssertNotNil(HouseTown.height(at: spot.p), "\(name) goes up the bank at \(spot.p)")
                XCTAssertFalse(HouseTown.ground.boxes.contains { $0.holds(spot.p, by: 0.3) }, "\(name) goes through a building at \(spot.p)")
                last = spot.p
                s += 1
            }
            // Round and round: the end is the beginning.
            XCTAssertLessThan(simd_distance(way.at(way.length - 0.01).p, way.at(0).p), 0.1, name)
        }
        // On foot they keep off the road; a car keeps on it, and to the right.
        func offAvalon(_ p: SIMD2<Float>) -> Float { abs(p.y - HouseTown.avalon(p.x)) }
        var s: Float = 0
        while s < HouseBustle.avalonRound.length {
            let p = HouseBustle.avalonRound.at(s).p
            if p.x > 14, p.x < 96 { XCTAssertGreaterThan(offAvalon(p), HouseTown.roadWidth / 2, "walking in the road at \(p)") }
            s += 2
        }
        s = 0
        while s < HouseBustle.carRound.length {
            let spot = HouseBustle.carRound.at(s)
            if spot.p.x > 14, spot.p.x < 96, abs(spot.p.y) < 12 {
                XCTAssertLessThan(offAvalon(spot.p), HouseTown.roadWidth / 2, "driving on the pavement at \(spot.p)")
                // Heading west it's on the north side, heading east on the south.
                XCTAssertEqual(spot.heading.x < 0, spot.p.y < HouseTown.avalon(spot.p.x), "on the wrong side at \(spot.p)")
            }
            s += 2
        }
        // Oak Knoll's a street only north of Avalon. South of it it's a footpath: nobody drives down it, the
        // people out walking the streets come down it, and anyone can walk it from Avalon to Russell.
        let path = HouseTown.oakKnollPath
        func onThePath(_ p: SIMD2<Float>) -> Bool { p.x > HouseTown.east - 4.5 && p.y > 4.5 && p.y < HouseTown.south - 4.5 }
        var driven = 0, walked = 0, out = 0
        s = 0
        while s < HouseBustle.carRound.length {
            let spot = HouseBustle.carRound.at(s)
            if onThePath(spot.p) { driven += 1 }
            if spot.p.x > HouseTown.east + 30 { out += 1 }
            // On the streets outside, as on Avalon: on the right of the middle of the road, whichever way it's going.
            if spot.p.x > HouseTown.west + 12, spot.p.x < HouseTown.east - 12, abs(spot.p.y - HouseTown.south) < 3 || abs(spot.p.y - HouseTown.north) < 3 {
                let middle = abs(spot.p.y - HouseTown.south) < 3 ? HouseTown.south : HouseTown.north
                XCTAssertEqual(spot.heading.x < 0, spot.p.y < middle, "on the wrong side at \(spot.p)")
            }
            s += 1
        }
        XCTAssertEqual(driven, 0, "a car on Oak Knoll Path")
        XCTAssertGreaterThan(out, 100, "cars come and go by Russell")
        s = 0
        while s < HouseBustle.streetsRound.length {
            let p = HouseBustle.streetsRound.at(s).p
            if onThePath(p) {
                walked += 1
                XCTAssertTrue(path.contains { simd_distance($0, p) < 1.3 }, "off the path at \(p)")
            }
            XCTAssertLessThan(p.x, HouseTown.east + 3, "walking out of town at \(p)")
            s += 1
        }
        XCTAssertGreaterThan(walked, 15)
        XCTAssertEqual(path[0].y, HouseTown.roadWidth / 2 + HouseTown.walk / 2, accuracy: 0.01)
        XCTAssertEqual(path[path.count - 1].y, HouseTown.south - HouseTown.roadWidth / 2 - HouseTown.walk / 2, accuracy: 0.01)
        var from = SIMD2<Float>(path[0].x, 1)
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        for step in path + [SIMD2(path[path.count - 1].x, HouseTown.south)] {
            // (A pace at a time, as somebody walking would.)
            while simd_distance(from, step) > 0.01 {
                let next = from + simd_normalize(step - from) * min(0.25, simd_distance(from, step))
                let got = ground.settle(next, from: from, house: nil, floor: 0)
                XCTAssertLessThan(simd_distance(got, next), 0.05, "stopped on the path at \(from)")
                from = next
            }
            XCTAssertTrue(HouseTown.clear(step.x, step.y) == false, "a tree could stand on the path at \(step)")
        }
        // Something odd, or nothing, by the clock: the same for everyone at the same moment, a saucer only after dark.
        var seen = Set<HouseBustle.Scene>(), none = 0
        for slot in 0..<400 {
            let date = Date(timeIntervalSince1970: Double(slot) * 600 + 1_800_000_000)
            let day = HouseBustle.Scene.on(at: date, lit: false), night = HouseBustle.Scene.on(at: date, lit: true)
            XCTAssertEqual(day, HouseBustle.Scene.on(at: date.addingTimeInterval(300), lit: false))
            XCTAssertNotEqual(day, .saucer)
            if let night { seen.insert(night) } else { none += 1 }
        }
        XCTAssertEqual(seen, Set(HouseBustle.Scene.allCases))
        XCTAssertTrue((40...180).contains(none), "\(none) of 400 with nothing going on")
        for scene in HouseBustle.Scene.allCases {
            XCTAssertFalse(scene.label.isEmpty || scene.said.text.isEmpty)
            XCTAssertNotNil(HouseTown.height(at: scene.at), "\(scene)")
        }

        // Set going: people on the pavements and cars on the road, all moving. Not before it's asked for.
        let me = open()
        let stage = stage(me, mine: HouseState())
        XCTAssertEqual(stage.bustle.census.walkers, 0)
        stage.bustle.start()
        stage.bustle.start()
        XCTAssertEqual(stage.bustle.census.walkers, 8)
        pump(stage, 1)
        let before = stage.bustle.census.cars
        XCTAssertEqual(before.count, 3)
        pump(stage, 2)
        let after = stage.bustle.census.cars
        for (a, b) in zip(before, after) { XCTAssertGreaterThan(simd_distance(a, b), 5, "a car's not moving") }
        // A car stops for whoever's standing in the road in front of it, and goes on when they've gone.
        stage.setPlayer(look: .oscar, name: "Oscar", home: me)
        let car = after[0]
        var ahead = car
        var along: Float = 0
        // (Where it'll be a few metres on.)
        for probe in stride(from: Float(0), to: HouseBustle.carRound.length, by: 0.5) where simd_distance(HouseBustle.carRound.at(probe).p, car) < 0.6 { along = probe }
        ahead = HouseBustle.carRound.at(along + 5).p
        stage.warp(to: ahead)
        pump(stage, 3)
        let waiting = stage.bustle.census.cars[0]
        pump(stage, 2)
        XCTAssertLessThan(simd_distance(stage.bustle.census.cars[0], waiting), 0.3, "it drove on through them")
        XCTAssertGreaterThan(simd_distance(waiting, ahead), 1.2)
        stage.warp(to: SIMD2(0, 20))
        pump(stage, 3)
        XCTAssertGreaterThan(simd_distance(stage.bustle.census.cars[0], waiting), 4)
        // An odd thing going on is there to walk up to and ask about.
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.forcedScene = .gnomes
        use(walkabout, "odd:gnomes")
        XCTAssertEqual(walkabout.said?.who, "Gnomes")
    }

    func testDoorsOpenForWhoeverComesAndShutBehindThem() throws {
        let built = HouseBuilt(HouseShown(kid: "h", name: "H", mine: true, state: home(), look: .oscar), on: HouseTown.oscar, sky: .noon)
        // The front door and one for every doorway between rooms, each shut to start with.
        let ground = try XCTUnwrap(built.plan.floor(0))
        let ways = built.plan.numbers.reduce(0) { n, f in
            n + (built.plan.floor(f)?.openings.values.filter { if case .door = $0 { return true }; return false }.count ?? 0)
        }
        XCTAssertEqual(built.doors.count, ways)
        XCTAssertGreaterThanOrEqual(ground.openings.count, 3)
        XCTAssertTrue(built.doors.allSatisfy { $0.turn == 0 && $0.goal == 0 })
        let step = try XCTUnwrap(built.step)
        let outside = SIMD2(step.outside.x, step.outside.z), inside = SIMD2(step.inside.x, step.inside.z)
        let front = try XCTUnwrap(built.doors.min { simd_distance($0.at, outside) < simd_distance($1.at, outside) })
        // Stood on the step, it's still shut; a pace nearer and it opens for them, and they hear it.
        XCTAssertEqual(built.swing(0.1, player: (outside, 0), others: []).opened, 0)
        XCTAssertEqual(front.goal, 0)
        let nearer = front.at + simd_normalize(outside - front.at) * 0.9
        XCTAssertEqual(built.swing(0.1, player: (nearer, 0), others: []).opened, 1)
        let outward = front.goal
        XCTAssertNotEqual(outward, 0)
        for _ in 0..<30 { XCTAssertEqual(built.swing(0.1, player: (nearer, 0), others: []).opened, 0, "it only opens the once") }
        XCTAssertEqual(front.turn, outward, accuracy: 0.02)
        XCTAssertEqual(front.leaf.simdEulerAngles.y, front.shut + outward, accuracy: 0.02)
        // Nobody else's door has moved; and somebody upstairs doesn't open one downstairs.
        XCTAssertTrue(built.doors.filter { $0 !== front }.allSatisfy { $0.goal == 0 })
        // Gone on through and away, it shuts behind them, and they hear that too.
        let through = front.at + simd_normalize(inside - front.at) * 2.2
        XCTAssertEqual(built.swing(0.1, player: (through, 0), others: []).shut, 1)
        for _ in 0..<30 { _ = built.swing(0.1, player: (through, 0), others: []) }
        XCTAssertEqual(front.turn, 0, accuracy: 0.02)
        // Come at from the other side, it swings the other way: always away from whoever's coming.
        let within = front.at + simd_normalize(inside - front.at) * 0.9
        _ = built.swing(0.1, player: (within, 0), others: [])
        XCTAssertEqual(front.goal, -outward)
        _ = built.swing(0.1, player: (through, 0), others: [])
        // It opens for somebody else too (one of the family pottering about), but that isn't heard.
        XCTAssertEqual(built.swing(0.1, player: nil, others: [(nearer, 0)]).opened, 0)
        XCTAssertNotEqual(front.goal, 0)
        _ = built.swing(0.1, player: nil, others: [])
        XCTAssertEqual(built.swing(0.1, player: (nearer, 1), others: []).opened, 0, "from upstairs")
        XCTAssertEqual(front.goal, 0)
    }

    func testWalkingInTheFrontDoorUpTheStairsAndSittingDown() throws {
        let me = open()
        let mine = home()
        let stage = stage(me, mine: mine)
        stage.setPlayer(look: .oscar, name: "Oscar", home: me)
        pump(stage, 0.2)
        // They start on their own front step, out of doors; nobody's stood there as well.
        let start = try XCTUnwrap(stage.whereabouts)
        XCTAssertNil(start.house)
        XCTAssertEqual(start.floor, 0)
        let door = try XCTUnwrap(stage.door(of: me))
        XCTAssertLessThan(simd_distance(SIMD2(start.at.x, start.at.z), door.at), 0.1)
        var doors: [String] = []
        stage.scene.rootNode.enumerateHierarchy { node, _ in
            if node.name == "door:\(me)", !node.isHidden { doors.append(node.name!) }
        }
        XCTAssertEqual(doors, [], "they're out walking, and also stood at their door")
        // In through the door: they're in their house, and the camera's gone with them.
        XCTAssertTrue(walk(stage, to: door.at - door.out * 2.4))
        XCTAssertEqual(stage.whereabouts?.house, me)
        XCTAssertTrue(stage.following)
        XCTAssertEqual(stage.openHouse, me)
        // To the foot of the stairs, and up: the upstairs is what's shown.
        let foot = try XCTUnwrap(stage.usable.first { $0.id == "stairs:\(me):up" })
        XCTAssertTrue(walk(stage, to: SIMD2(foot.at.x, foot.at.z), within: 0.6))
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.label, "Go upstairs")
        XCTAssertNil(stage.act(), "the stairs are the stage's own to see to")
        pump(stage, 2.5)
        XCTAssertEqual(stage.whereabouts?.floor, 1)
        XCTAssertEqual(stage.floor, 1)
        XCTAssertEqual(stage.within?.label, "Go downstairs")
        _ = stage.act()
        pump(stage, 2.5)
        XCTAssertEqual(stage.whereabouts?.floor, 0)
        // Something to sit on: put down beside it, it's in reach; used, they're sitting; any step and they're up.
        let seat = try XCTUnwrap(stage.usable.first { $0.id.hasPrefix("perch:\(me):") && $0.label.hasPrefix("Sit on") && $0.floor == 0 })
        stage.warp(to: SIMD2(seat.at.x, seat.at.z) + SIMD2(0.9, 0.9))
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.id, seat.id)
        XCTAssertNil(stage.act())
        XCTAssertEqual(stage.whereabouts?.doing, .sitting)
        pump(stage, 0.3, steer: SIMD2(1, 0))
        XCTAssertEqual(stage.whereabouts?.doing, .standing)
        // Dragging the town lets go of them; the next step takes the camera back.
        stage.drag(by: CGPoint(x: 40, y: 0), height: 800)
        XCTAssertFalse(stage.following)
        pump(stage, 0.2, steer: SIMD2(0, -1))
        XCTAssertTrue(stage.following)
    }

    func testSomebodyElseAboutIsSeenWalkingAndNotAlsoAtHome() throws {
        let me = open()
        let stage = stage(me, mine: home())
        stage.setPlayer(look: .oscar, name: "Oscar", home: me)
        // What's sent is read back as it was; nonsense isn't read at all.
        let there = HouseWhereabouts(id: brother, at: SIMD3(3, 0, -4), yaw: 1.2, house: nil, floor: 0, doing: .bouncing(1.5))
        XCTAssertEqual(HouseWhereabouts(there.json), there)
        XCTAssertEqual(HouseWhereabouts(["payload": .object(there.json), "event": .string("at")]), there)
        XCTAssertNil(HouseWhereabouts(["id": .string(brother), "x": .double(.infinity), "y": .double(0), "z": .double(0), "yaw": .double(0)]))
        XCTAssertNil(HouseWhereabouts(["id": .string(brother), "x": .double(0), "y": .double(0), "z": .double(0), "yaw": .double(0), "floor": .integer(7)]))
        XCTAssertNil(HouseWhereabouts(["x": .double(0)]))
        // Heard, they've a figure in the town; they're not stood at their own door as well.
        stage.hear(brother, name: "Sebastian", look: .sebastian, grown: false, at: there.at, yaw: there.yaw, house: nil, floor: 0, doing: .standing)
        XCTAssertEqual(stage.visiting, [brother])
        pump(stage, 0.2)
        var seen: [String] = []
        stage.scene.rootNode.enumerateHierarchy { node, _ in
            var hidden = false, up: SCNNode? = node
            while let n = up { hidden = hidden || n.isHidden; up = n.parent }
            if !hidden, let name = node.name, name == "who:Sebastian" || name == "door:\(self.brother)" { seen.append(name) }
        }
        XCTAssertEqual(seen, ["who:Sebastian"])
        // Word of them somewhere else: they walk there, rather than jumping.
        stage.hear(brother, name: "Sebastian", look: .sebastian, grown: false, at: there.at + SIMD3(2, 0, 0), yaw: 0, house: nil, floor: 0, doing: .standing)
        pump(stage, 0.1)
        // Gone, they're home again.
        stage.gone(brother, name: "Sebastian")
        XCTAssertEqual(stage.visiting, [])
    }

    // MARK: The house's own account

    func testWhatsDoneAboutTheTownIsKeptWithTheHouseAndOnlyOnce() throws {
        var state = HouseState()
        state.coins = 300
        // Pockets never go below nothing; a key's only ever marked the once.
        state.pocket("treat", by: 2)
        state.pocket("treat", by: -5)
        XCTAssertEqual(state.carrying("treat"), 0)
        XCTAssertNil(state.pockets["treat"])
        XCTAssertTrue(state.find("acorn", key: "pick:d:0"))
        XCTAssertFalse(state.find("acorn", key: "pick:d:0"))
        XCTAssertEqual(state.found, ["acorn": 1])
        XCTAssertEqual(state.carrying("find:acorn"), 1)
        XCTAssertTrue(state.earnTreat(key: "treat:math:d"))
        XCTAssertFalse(state.earnTreat(key: "treat:math:d"))
        XCTAssertEqual(state.carrying("treat"), 1)
        // A tool's bought once; with too few coins it isn't.
        XCTAssertTrue(state.buy(tool: "net", coins: 150))
        XCTAssertTrue(state.buy(tool: "net", coins: 150), "already theirs")
        XCTAssertEqual(state.coins, 150)
        XCTAssertFalse(state.buy(tool: "rod", coins: 300))
        XCTAssertEqual(state.tools, ["net"])
        // A seed bought goes in an empty plot; nothing goes in a full one; one from their pockets is free.
        XCTAssertTrue(state.plant("tulip", in: "bed.0", day: "2026-12-01", coins: 20))
        XCTAssertFalse(state.plant("rose", in: "bed.0", day: "2026-12-01", coins: 60))
        XCTAssertFalse(state.plant("rose", in: "bed.1", day: "2026-12-01", coins: 0), "no seed to plant")
        state.pocket("seed:rose", by: 1)
        XCTAssertTrue(state.plant("rose", in: "bed.1", day: "2026-12-01", coins: 0))
        XCTAssertEqual(state.coins, 130)
        XCTAssertEqual(state.carrying("seed:rose"), 0)
        // Watered by them and by a friend; the same day twice is once.
        XCTAssertTrue(state.water("bed.0", day: "2026-12-02"))
        XCTAssertFalse(state.water("bed.0", day: "2026-12-02"))
        XCTAssertTrue(state.water("bed.0", day: "2026-12-02", by: brother))
        XCTAssertFalse(state.water("bed.9", day: "2026-12-02"))
        XCTAssertEqual(state.garden["bed.0"]?.friends, [brother])
        // Picked, it pays and the plot's empty.
        let earned = state.earned
        XCTAssertTrue(state.harvest("bed.0", coins: 60, day: "2026-12-03"))
        XCTAssertNil(state.garden["bed.0"])
        XCTAssertEqual(state.earned, earned + 60)
        // A present taken in is theirs, the once.
        XCTAssertTrue(state.receive(item: "bedroom.rug.space", key: "got:e1"))
        XCTAssertFalse(state.receive(item: "bedroom.rug.space", key: "got:e1"))
        XCTAssertEqual(state.owned, ["bedroom.rug.space"])
        // Only so much is remembered, and the newest is what's kept.
        for n in 0..<(HouseState.remembered + 50) { state.mark("k:\(n)") }
        XCTAssertEqual(state.done.count, HouseState.remembered)
        XCTAssertTrue(state.did("k:\(HouseState.remembered + 49)"))
        // It all reads back, and so does the log of it; done again on another copy it comes to the same.
        XCTAssertEqual(try JSONDecoder().decode(HouseState.self, from: JSONEncoder().encode(state)), state)
        let ops: [HouseOp] = [.gems(day: "d"), .petsBack, .spend(coins: 30), .pocket(what: "treat", by: 1), .mark(key: "m"), .find(kind: "shell", key: "pick:d:3"),
                              .tool("shovel", coins: 200), .plant(kind: "daisy", plot: "bed.2", day: "d", coins: 20), .water(plot: "bed.2", day: "e", by: nil),
                              .harvest(plot: "bed.2", coins: 0, day: "f"), .receive(item: nil, key: "got:x"), .treat(key: "treat:vocab:d")]
        XCTAssertEqual(try JSONDecoder().decode([HouseOp].self, from: JSONEncoder().encode(ops)), ops)
        var a = HouseState(), b = HouseState()
        a.coins = 1_000; b.coins = 1_000
        for op in ops { a.apply(op) }
        for op in ops + ops { b.apply(op) }
        XCTAssertEqual(a.gems, b.gems, "the gems to start with and the pets' gems are given once")
        XCTAssertEqual(a.found, b.found)
        XCTAssertEqual(a.done, b.done)
        XCTAssertEqual(a.tools, ["shovel"])
        XCTAssertEqual(a.carrying("treat"), 2)
    }

    // MARK: The garden

    func testAPlantGrowsForEachDayItsWatered() {
        var plant = HousePlant(kind: "carrot", planted: "2026-12-01")
        XCTAssertEqual(HouseGarden.stage(plant, today: "2026-12-01"), 1)
        XCTAssertTrue(HouseGarden.watered(plant, today: "2026-12-01"), "the day it's planted it's had its water")
        // Left alone it waits: nothing dies, nothing grows.
        XCTAssertEqual(HouseGarden.stage(plant, today: "2026-12-20"), 1)
        XCTAssertFalse(HouseGarden.watered(plant, today: "2026-12-02"))
        plant.watered = ["2026-12-02"]
        XCTAssertEqual(HouseGarden.stage(plant, today: "2026-12-02"), 2)
        // A friend's watering the owner's house hasn't heard of yet counts all the same, and makes it gold.
        XCTAssertEqual(HouseGarden.stage(plant, today: "2026-12-03", also: ["2026-12-03"]), 3)
        XCTAssertEqual(HouseGarden.model(plant, today: "2026-12-03", also: ["2026-12-03"], friends: ["b"]), "plant:carrot:3:gold")
        XCTAssertEqual(HouseGarden.model(plant, today: "2026-12-02"), "plant:carrot:2")
        XCTAssertEqual(HouseGarden.pays(plant), 60)
        XCTAssertEqual(HouseGarden.pays(plant, also: ["b"]), 120)
        // Water from before it was planted, or from days to come, doesn't count.
        XCTAssertEqual(HouseGarden.stage(plant, today: "2026-12-02", also: ["2026-11-30", "2026-12-09"]), 2)
        // A flower's out for its ten days and then it's over; a vegetable waits to be picked.
        let tulip = HousePlant(kind: "tulip", planted: "2026-12-01")
        XCTAssertFalse(HouseGarden.over(tulip, today: "2026-12-11"))
        XCTAssertTrue(HouseGarden.over(tulip, today: "2026-12-12"))
        XCTAssertFalse(HouseGarden.over(plant, today: "2027-03-01"))
        // Every kind costs something to plant, vegetables pay more than their seed, and flowers pay nothing.
        for kind in HouseGarden.kinds {
            XCTAssertGreaterThan(kind.seed, 0, kind.id)
            XCTAssertEqual(kind.pays > kind.seed, !kind.flower, kind.id)
            XCTAssertLessThan(kind.pays - kind.seed, 120, "\(kind.id) pays too well for three days' watering")
        }
    }

    // MARK: Finds

    func testTheDaysFindsAreTheSameEveryTimeAndComeWithPractice() {
        let today = HouseFinds.spots(for: "oscar", day: "2026-12-01")
        XCTAssertEqual(today, HouseFinds.spots(for: "oscar", day: "2026-12-01"))
        XCTAssertNotEqual(today.map(\.at), HouseFinds.spots(for: "oscar", day: "2026-12-02").map(\.at))
        XCTAssertNotEqual(today.map(\.at), HouseFinds.spots(for: "sebastian", day: "2026-12-01").map(\.at))
        XCTAssertGreaterThanOrEqual(today.count, HouseFinds.most - 1)
        // The first is always something for bare hands.
        XCTAssertEqual(today.first?.sort, .ground)
        // A few whatever happens, three more for each goal done.
        XCTAssertEqual(HouseFinds.count(vocabDone: false, mathDone: false), 4)
        XCTAssertEqual(HouseFinds.count(vocabDone: true, mathDone: false), 7)
        XCTAssertEqual(HouseFinds.count(vocabDone: true, mathDone: true), HouseFinds.most)
        // Over a month: every one is on open ground in the town, clear of the trees and of each other, and
        // everything that isn't a fish turns up sometime.
        var kinds = Set<String>()
        for day in 1...30 {
            let spots = HouseFinds.spots(for: "oscar", day: String(format: "2026-12-%02d", day))
            for (i, spot) in spots.enumerated() {
                XCTAssertTrue(HouseTown.clear(spot.at.x, spot.at.y), "\(spot)")
                XCTAssertFalse(HouseTown.ground.posts.contains { simd_distance($0.at, spot.at) < $0.radius + 1 }, "\(spot) is in a tree")
                XCTAssertFalse(HouseTown.ground.boxes.contains { $0.holds(spot.at, by: 0.5) }, "\(spot) is in a house")
                for other in spots[(i + 1)...] { XCTAssertGreaterThan(simd_distance(spot.at, other.at), 6) }
                XCTAssertTrue(spot.kind == HouseFinds.seeds || HouseFinds.kind(spot.kind)?.sort == spot.sort, "\(spot)")
                kinds.insert(spot.kind)
            }
            let fish = HouseFinds.fish(for: "oscar", day: String(format: "2026-12-%02d", day))
            XCTAssertEqual(fish.count, HouseFinds.fishADay)
            for spot in fish {
                XCTAssertEqual(HouseFinds.kind(spot.kind)?.sort, .fish)
                // In the pond, and in reach of the end of the jetty.
                XCTAssertLessThan(simd_distance(spot.at, HouseTown.Place.pond.at), 3.5)
                XCTAssertLessThan(simd_distance(spot.at, HouseFinds.jetty), 2.9)
            }
        }
        // (What the tide leaves is on the beach by the Huzz House, not in the town: HuzzTests.)
        let landKinds = HouseFinds.kinds.filter { $0.sort != .fish && $0.sort != .beach }.map(\.id)
        XCTAssertGreaterThanOrEqual(kinds.intersection(landKinds).count, landKinds.count - 2, "\(Set(landKinds).subtracting(kinds)) never turned up")
        XCTAssertTrue(kinds.contains(HouseFinds.seeds))
        // The book: every kind has a name and something said of it, each tool is for a sort there is.
        XCTAssertEqual(Set(HouseFinds.kinds.map(\.id)).count, HouseFinds.kinds.count)
        for kind in HouseFinds.kinds { XCTAssertFalse(kind.name.isEmpty || kind.blurb.isEmpty, kind.id) }
        XCTAssertEqual(Set(HouseFinds.tools.map(\.id)), Set(HouseFinds.Sort.allCases.compactMap(\.tool)))
    }

    // MARK: The town everyone shares

    func testTheTownReadsAsTheWebsiteSendsItAndCountsWhatsStillWaiting() throws {
        // As src/lib/tuttles/town.ts sends it: `to` null for a treat or a share, a parent with no look, one thing it doesn't know.
        let json = """
        {"events":[
          {"id":"e1","from":"k1","to":"k2","kind":"gift","data":{"item":"bedroom.rug.space","note":"hi"},"day":"2026-11-29","at":"2026-11-29T08:01:00.000Z"},
          {"id":"e2","from":"k1","to":null,"kind":"chip","data":{"project":"pond","coins":200},"day":"2026-11-29","at":"2026-11-29T08:02:00.000Z"},
          {"id":"e3","from":"p1","to":null,"kind":"treat","data":{"pet":"charlie"},"day":"2026-11-30","at":"2026-11-30T08:02:00.000Z"},
          {"id":42,"kind":"nonsense"}],
         "projects":{"pond":1200},
         "pets":{"charlie":{"home":"parents","from":"p1","at":"2026-11-30T08:02:00.000Z"}},
         "parents":[{"kid":"p1","name":"Andrew","role":"owner","look":null,"state":{"coins":40,"garden":{"bed.0":{"kind":"rose","planted":"2026-11-28"}}}},
                    {"kid":"p2","name":"Jenny","role":"parent","look":{"head":"female-b","body":"female-a","hair":"8a5a34","skin":"f3c9a8","top":"c9566b","bottom":"2f3b55","shoes":"f2f2f2","finish":"normal"},"state":null}],
         "refused":0}
        """
        let town = try JSONDecoder().decode(HouseTownState.self, from: Data(json.utf8))
        XCTAssertEqual(town.events.map(\.id), ["e1", "e2", "e3"], "one it can't read is left out, not the lot")
        XCTAssertEqual(town.events[0].data.note, "hi")
        XCTAssertNil(town.events[1].to)
        XCTAssertEqual(town.projects, ["pond": 1200])
        XCTAssertEqual(town.pets["charlie"]?.home, "parents")
        XCTAssertEqual(town.parents.map(\.title), ["Dad", "Mom"])
        XCTAssertEqual(town.parents[0].state?.garden["bed.0"]?.kind, "rose")
        XCTAssertNotNil(town.parents[1].look)
        // What's waiting to go up has happened, as far as this phone's concerned: counted once, and not again once the website has it.
        let chip = HouseTownEvent(id: "w1", from: "k2", kind: "chip", data: .init(project: "pond", coins: 300), day: "2026-11-30")
        let treat = HouseTownEvent(id: "w2", from: "k2", to: "k2", kind: "treat", data: .init(pet: "charlie"), day: "2026-11-30")
        let dup = HouseTownEvent(id: "e2", from: "k1", kind: "chip", data: .init(project: "pond", coins: 200), day: "2026-11-29")
        let now = town.with([chip, treat, dup])
        XCTAssertEqual(now.projects["pond"], 1500)
        XCTAssertEqual(now.pets["charlie"]?.home, "k2")
        XCTAssertEqual(now.events.count, 5)
        XCTAssertEqual(now.events(to: "k2", kind: "gift").map(\.id), ["e1"])
        // What goes up is what the website takes: no `at`, and nothing in `data` that isn't said.
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(chip)) as? [String: Any]
        XCTAssertEqual(sent?["kind"] as? String, "chip")
        XCTAssertNil(sent?["to"])
        XCTAssertNil(sent?["at"])
        XCTAssertEqual((sent?["data"] as? [String: Any])?.keys.sorted(), ["coins", "project"])
        XCTAssertEqual(town.events[0].age(on: "2026-12-02"), 3)
    }

    // MARK: The walkabout

    /// Put them down by something and use it.
    private func use(_ walkabout: HouseWalkabout, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        walkabout.refresh()
        guard let target = walkabout.stage.usable.first(where: { $0.id == id }) else { return XCTFail("nothing to use called \(id): \(walkabout.stage.usable.map(\.id))", file: file, line: line) }
        walkabout.stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.5, 0.5))
        pump(walkabout.stage, 0.1)
        XCTAssertEqual(walkabout.stage.within?.id, id, file: file, line: line)
        walkabout.use()
        pump(walkabout.stage, 0.1)
    }

    func testPresentsNotesAndSurprisesAtTheDoor() throws {
        let me = open()
        let house = HouseStore.shared
        let stage = stage(me, mine: house.state)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.refresh()
        XCTAssertEqual(walkabout.home, me)
        XCTAssertEqual(walkabout.myName, "Oscar")
        // On their own step: two presents and a note to open, and flamingos on the lawn.
        let waiting = stage.usable.filter { $0.id.hasPrefix("open:") }
        XCTAssertEqual(waiting.map(\.label).sorted(), ["Open the present from Sebastian", "Open the present from Sebastian", "Read the note from Dad"])
        XCTAssertNotNil(stage.prop("open:demo-3"))
        XCTAssertFalse(stage.usable.contains { $0.id == "door:\(me)" }, "nothing to leave at their own door")
        // The thing for their house is theirs once it's opened, and only once.
        XCTAssertFalse(house.state.owned.contains("bedroom.rug.space"))
        use(walkabout, "open:demo-3")
        XCTAssertTrue(house.state.owned.contains("bedroom.rug.space"))
        XCTAssertEqual(walkabout.said?.who, "From Sebastian")
        walkabout.refresh()
        XCTAssertNil(stage.prop("open:demo-3"))
        XCTAssertFalse(stage.usable.contains { $0.id == "open:demo-3" })
        // The note says what was written; the cookies stay by the door once they're unwrapped.
        use(walkabout, "open:demo-2")
        XCTAssertEqual(walkabout.said?.text, "Proud of you for yesterday's boss. Dinner's at six.")
        use(walkabout, "open:demo-1")
        XCTAssertTrue(walkabout.said?.text.contains("Saved you two") ?? false)
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("keep:demo-1"))
        // The flamingos go when they're shooed.
        XCTAssertNotNil(stage.prop("shoo:demo-4"))
        use(walkabout, "shoo:demo-4")
        walkabout.refresh()
        XCTAssertNil(stage.prop("shoo:demo-4"))

        // At the brother's door: something can be left. A note costs nothing; a thing for his house costs what it costs.
        XCTAssertTrue(stage.usable.contains { $0.id == "door:\(brother)" && $0.label == "Leave something for Sebastian" })
        let before = house.coins
        walkabout.leave(note: "  See you at the pond  ", at: brother)
        XCTAssertEqual(house.coins, before)
        let presents = walkabout.presents(for: brother)
        XCTAssertFalse(presents.isEmpty)
        XCTAssertTrue(presents.allSatisfy { entry in entry.items.allSatisfy { $0.item.coins > 0 && $0.item.gems == 0 } })
        let pair = try XCTUnwrap(presents.first?.items.first)
        walkabout.leave(item: pair.item, note: "For your room", at: brother)
        XCTAssertEqual(house.coins, before - pair.item.coins)
        XCTAssertFalse(walkabout.presents(for: brother).contains { $0.items.contains { $0.item == pair.item } }, "the same thing isn't offered twice")
        // One surprise a day for each house.
        XCTAssertFalse(walkabout.surprised(brother))
        walkabout.leave(surprise: "gnomes", at: brother)
        XCTAssertTrue(walkabout.surprised(brother))
        let after = house.coins
        walkabout.leave(surprise: "flock", at: brother)
        XCTAssertEqual(house.coins, after, "a second surprise isn't taken")
        // A bunch from their own garden goes for nothing; with none, flowers are bought.
        house.perform(.pocket(what: "bouquet", by: 1))
        walkabout.leave(keepsake: "bouquet", at: brother)
        XCTAssertEqual(house.coins, after)
        walkabout.leave(keepsake: "bouquet", at: brother)
        XCTAssertEqual(house.coins, after - 30)
        // All of it's there to be seen at his door from here, waiting to go up: wrapped, and his to open.
        let sent = house.town.events.filter { $0.from == me }
        XCTAssertEqual(sent.map(\.kind), ["note", "gift", "surprise", "gift", "gift"])
        XCTAssertEqual(sent.first?.data.text, "See you at the pond")
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("shoo:\(sent[2].id)"))
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("open:\(sent[1].id)") }, "it's his to open, not theirs")
        // Mom & Dad's has no rooms to give things for.
        XCTAssertTrue(walkabout.presents(for: HouseTown.parentsID).isEmpty)
    }

    func testTheGardenTheTownsProjectsAndThePets() throws {
        var theirs = HouseState()
        theirs.garden = ["bed.0": HousePlant(kind: "tulip", planted: "2020-01-01")]
        let me = open(theirs: theirs)
        let house = HouseStore.shared
        let stage = stage(me, mine: house.state, theirs: theirs)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.vocabDone = true
        walkabout.mathDone = true
        walkabout.refresh()
        // A treat for each of the day's goals, the once.
        XCTAssertEqual(house.state.carrying("treat"), 2)
        walkabout.refresh()
        XCTAssertEqual(house.state.carrying("treat"), 2)

        // Their own plots are for planting; one planted is watered for today.
        XCTAssertEqual(stage.usable.filter { $0.id.hasPrefix("plot:\(me):") }.map(\.label), Array(repeating: "Plant something", count: 4))
        use(walkabout, "plot:\(me):0")
        XCTAssertEqual(walkabout.sheet, .plant("bed.0"))
        let coins = house.coins
        XCTAssertTrue(walkabout.plant(HouseGarden.kind("carrot")!, in: "bed.0"))
        XCTAssertEqual(house.coins, coins - 30)
        XCTAssertNil(walkabout.sheet)
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("plot:\(me):0:plant:carrot:1"))
        XCTAssertFalse(stage.usable.contains { $0.id == "plot:\(me):0" }, "nothing more to do to it today")
        // The brother's tulips want water: given, they're wet from here on, and it's waiting to go up for him.
        XCTAssertEqual(stage.usable.first { $0.id == "plot:\(brother):0" }?.label, "Water Sebastian's tulips")
        use(walkabout, "plot:\(brother):0")
        XCTAssertEqual(house.town.events(to: brother, kind: "water").map(\.data.plot), ["bed.0"])
        walkabout.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id == "plot:\(brother):0" })
        XCTAssertNotNil(stage.prop("plot:\(brother):0:plant:tulip:2:gold"), "a friend's water brings it on, and up gold")

        // The pond's part paid for: a site and a sign. Chipping in spends coins; no more than it wants is taken.
        let pond = HouseProjects.project("pond")!
        XCTAssertNotNil(stage.prop("site:pond"))
        XCTAssertNil(stage.prop("built:pond"))
        use(walkabout, "sign:pond")
        XCTAssertEqual(walkabout.sheet, .project("pond"))
        walkabout.sheet = nil
        XCTAssertEqual(walkabout.standing(of: pond).have, 1400)
        let purse = house.coins
        walkabout.chip(500, into: pond)
        XCTAssertEqual(house.coins, purse - 500)
        XCTAssertEqual(walkabout.standing(of: pond).have, 1900)
        walkabout.chip(500, into: pond)
        XCTAssertEqual(house.coins, purse - 600, "only the hundred it still wanted")
        XCTAssertEqual(walkabout.said?.who, "The Pond")
        walkabout.said = nil
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("built:pond"))
        XCTAssertNil(stage.prop("site:pond"))
        XCTAssertFalse(stage.usable.contains { $0.id == "sign:pond" })
        // With the pond there are fish in it, and they want a rod.
        let fish = try XCTUnwrap(stage.usable.first { $0.id == "find:\(HouseFinds.firstFish)" })
        XCTAssertTrue(fish.label.contains("rod"))
        XCTAssertTrue(walkabout.buy(tool: "rod"))
        walkabout.refresh()
        XCTAssertEqual(stage.usable.first { $0.id == "find:\(HouseFinds.firstFish)" }?.label, "Cast a line")
        // The pond's in the way now, but its jetty can be walked out on.
        let ground = HouseProjects.ground(built: ["pond"])
        XCTAssertEqual(ground.posts.count, 1)
        XCTAssertTrue(ground.bridges[0].holds(HouseFinds.jetty))

        // Something lying about is picked up, the once, and it's in the book.
        let find = try XCTUnwrap(stage.usable.first { $0.id == "find:0" })
        XCTAssertTrue(find.label.hasPrefix("Pick up the "))
        use(walkabout, "find:0")
        XCTAssertEqual(house.state.found.values.reduce(0, +) + house.state.pockets.filter { $0.key.hasPrefix("seed:") }.values.reduce(0, +), 1)
        walkabout.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id == "find:0" })

        // Charlie's staying at the brother's. With his house open, Charlie's there to be given a treat, and comes to live here.
        XCTAssertEqual(house.town.pets["charlie"]?.home, brother)
        stage.fly(to: .house(brother), animated: false)
        XCTAssertNotNil(stage.pet("Charlie"))
        walkabout.refresh()
        let charlie = try XCTUnwrap(stage.usable.first { $0.id == "pet:Charlie" })
        XCTAssertEqual(charlie.label, "Give Charlie a treat")
        stage.warp(to: SIMD2(charlie.at.x, charlie.at.z) + SIMD2(0.4, 0.4))
        pump(stage, 0.05)
        // (He may have wandered a step since: whoever's nearest and in reach is used.)
        if stage.within?.id == "pet:Charlie" {
            walkabout.use()
            XCTAssertEqual(house.state.carrying("treat"), 1)
            XCTAssertEqual(house.town.pets["charlie"]?.home, me)
        }
    }

    func testMomAndDadPlayFromTheirOwnHouse() throws {
        _ = open()
        let house = HouseStore.shared
        let stage = HouseStage()
        stage.setAspect(1.6)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: true)
        // Dad lives at Mom & Dad's, and that's where his figure comes out; there's no house of his own on the street.
        XCTAssertEqual(walkabout.home, HouseTown.parentsID)
        XCTAssertEqual(walkabout.myName, "Dad")
        stage.show([walkabout.parentsShown(), HouseShown(kid: brother, name: "Sebastian", mine: false, state: HouseState(), look: .sebastian)])
        walkabout.refresh()
        pump(stage, 0.2)
        let at = try XCTUnwrap(stage.whereabouts?.at)
        let door = try XCTUnwrap(stage.door(of: HouseTown.parentsID))
        XCTAssertLessThan(simd_distance(SIMD2(at.x, at.z), door.at), 0.1)
        XCTAssertEqual(stage.standingHouses.sorted(), [brother, HouseTown.parentsID].sorted())
        // He wears his own look, and Mom's still Mom.
        XCTAssertEqual(walkabout.parentsShown().look, MathStore.shared.look)
        XCTAssertEqual(walkabout.parentsShown().people, ["Dad", "Mom"])
        // The two plots on one side of the path are his to plant; the other two are Mom's, and not his.
        let plots = stage.usable.filter { $0.id.hasPrefix("plot:\(HouseTown.parentsID):") }
        XCTAssertEqual(plots.map(\.id).sorted(), ["plot:parents:0", "plot:parents:1"])
        // His coins are for the town and for presents: a share of the pond, something at a kid's door.
        let coins = house.coins
        walkabout.chip(200, into: HouseProjects.project("pond")!)
        walkabout.leave(keepsake: "cookies", at: brother)
        XCTAssertEqual(house.coins, coins - 240)
        XCTAssertTrue(stage.usable.contains { $0.id == "door:\(brother)" })
        // A treat from him brings a pet to Mom & Dad's.
        house.perform(.pocket(what: "treat", by: 1))
        house.post("treat", to: walkabout.home, data: .init(pet: "charlie"))
        XCTAssertEqual(house.town.pets["charlie"]?.home, HouseTown.parentsID)
        // Somebody only looking (the parents' own view) has no figure and nothing to use, but sees what's there.
        let looking = HouseStage()
        let watcher = HouseWalkabout(stage: looking)
        watcher.begin(playing: false, grown: false)
        looking.show([HouseShown(kid: brother, name: "Sebastian", mine: false, state: HouseState(), look: .sebastian)])
        watcher.refresh()
        XCTAssertNil(looking.whereabouts)
        XCTAssertTrue(looking.usable.filter { !$0.id.hasPrefix("perch:") && !$0.id.hasPrefix("stairs:") }.isEmpty)
        XCTAssertNotNil(looking.prop("site:pond"))
    }

    // MARK: The neighbours and the museum

    func testTheNeighboursUseTheWordsBeingLearned() {
        let words = [HouseNeighbours.Word(word: "abundant", meaning: "More than enough.", example: "The garden had an abundant crop of tomatoes"),
                     HouseNeighbours.Word(word: "candid", meaning: "honest and direct", example: nil)]
        XCTAssertEqual(Set(HouseNeighbours.residents.map(\.id)).count, HouseNeighbours.residents.count)
        var animals = Set<String>()
        for resident in HouseNeighbours.residents {
            // Each has somewhere to stand, off the road, and a model that's in the app.
            let spot = HouseNeighbours.spot(of: resident)
            XCTAssertNotNil(spot, resident.id)
            XCTAssertTrue(FileManager.default.fileExists(atPath: MathModels.folder.appending(path: "pets/\(resident.animal).glb").path), resident.animal)
            XCTAssertTrue(animals.insert(resident.animal).inserted, "two of \(resident.animal)")
            XCTAssertFalse(resident.chatter.isEmpty || resident.means.isEmpty || resident.uses.isEmpty, resident.id)
            for template in resident.means { XCTAssertTrue(template.contains("{word}") && template.contains("{meaning}"), template) }
            for template in resident.uses { XCTAssertTrue(template.contains("{example}"), template) }
            // Every other thing they say has one of the words in it, with what it means or the sentence it's known by.
            var used = Set<String>()
            for turn in 0..<12 {
                let line = HouseNeighbours.line(resident, turn: turn, day: "2026-12-01", words: words, news: ["The pond's nearly paid for."])
                XCTAssertFalse(line.text.contains("{"), line.text)
                XCTAssertEqual(line.word != nil, turn % 2 == 0, "turn \(turn)")
                if let word = line.word {
                    used.insert(word.word)
                    XCTAssertTrue(line.text.contains(word.word), line.text)
                    // What it means is said mid-sentence: no capital, no full stop of its own.
                    XCTAssertFalse(line.text.contains("More than enough."), line.text)
                    XCTAssertTrue(line.text.contains("more than enough") || line.text.contains("honest and direct") || line.text.contains("crop of tomatoes."), line.text)
                }
            }
            XCTAssertEqual(used, ["abundant", "candid"], resident.id)
            // With no words (a parent, the demo) it's all their own talk and the town's news.
            for turn in 0..<6 { XCTAssertNil(HouseNeighbours.line(resident, turn: turn, day: "d", words: [], news: []).word) }
        }
        // Nobody stands in a road, in a house or on top of somebody else.
        let spots = HouseNeighbours.residents.compactMap(HouseNeighbours.spot)
        for (i, a) in spots.enumerated() {
            XCTAssertFalse(HouseTown.ground.boxes.contains { $0.holds(a, by: 0.4) }, "\(HouseNeighbours.residents[i].id) is in a house")
            for b in spots[(i + 1)...] { XCTAssertGreaterThan(simd_distance(a, b), 3) }
        }
    }

    func testTuttlesIsInADifferentCrisisEveryDay() {
        let dramas = HouseTuttles.dramas
        XCTAssertGreaterThanOrEqual(dramas.count, 14)
        XCTAssertEqual(Set(dramas.map(\.id)).count, dramas.count)
        for drama in dramas {
            XCTAssertFalse(drama.title.isEmpty || drama.after.isEmpty, drama.id)
            XCTAssertEqual(drama.beats.count, 3, drama.id)
            for beat in drama.beats {
                XCTAssertFalse(beat.line.isEmpty, drama.id)
                XCTAssertEqual(beat.replies.count, 3, drama.id)
                // Short enough to be a button, and every one answered.
                for reply in beat.replies {
                    XCTAssertLessThanOrEqual(reply.say.count, 40, reply.say)
                    XCTAssertFalse(reply.back.isEmpty, reply.say)
                }
                XCTAssertEqual(Set(beat.replies.map(\.say)).count, 3, drama.id)
            }
        }
        // Never the same two days running, and every one of them over as many days as there are.
        let start = VocabDay.number("2026-11-30")
        var seen = Set<String>()
        for n in 0..<dramas.count {
            let today = HouseTuttles.drama(on: VocabDay.string(start + n)), tomorrow = HouseTuttles.drama(on: VocabDay.string(start + n + 1))
            XCTAssertNotEqual(today.id, tomorrow.id)
            seen.insert(today.id)
        }
        XCTAssertEqual(seen.count, dramas.count)
        // He stands clear of the turning circle's pavement, which the walkers go round, and of the museum's square.
        let spot = HouseTuttles.spot
        XCTAssertGreaterThan(simd_length(spot) - HouseTuttles.radius * HouseTuttles.scale, HouseTown.bulb + HouseTown.walk)
        XCTAssertFalse(spot.x > HouseTown.square.lo.x && spot.x < HouseTown.square.hi.x && spot.y > HouseTown.square.lo.y && spot.y < HouseTown.square.hi.y)
        XCTAssertTrue(HouseTown.ground.posts.contains { $0.at == spot })
        XCTAssertNotNil(HouseTownProps.made("tuttles"))
    }

    func testTalkingToTuttles() throws {
        let me = open()
        let stage = stage(me, mine: HouseStore.shared.state)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        let drama = HouseTuttles.drama(on: MathStore.day())
        // Far off, the town's own music; close to him, his.
        walkabout.refresh()
        stage.warp(to: SIMD2(40, HouseTown.avalon(40)))
        pump(stage, 0.1)
        walkabout.refresh()
        XCTAssertFalse(HouseMusic.shared.dreading)
        use(walkabout, "tuttles:talk")
        // (Looked at again on the town's once-a-second refresh.)
        walkabout.refresh()
        XCTAssertTrue(HouseMusic.shared.dreading)
        // He starts on today's crisis, and waits on an answer.
        var said = try XCTUnwrap(walkabout.said)
        XCTAssertEqual(said.who, "Tuttles")
        XCTAssertEqual(said.text, drama.beats[0].line)
        XCTAssertEqual(said.replies, drama.beats[0].replies.map(\.say))
        // An answer has what he says back to it, and a "Go on" for the rest; the next beat after it.
        XCTAssertTrue(walkabout.answer(1))
        said = try XCTUnwrap(walkabout.said)
        XCTAssertEqual(said.text, drama.beats[0].replies[1].back)
        XCTAssertEqual(said.replies.count, 1)
        XCTAssertFalse(walkabout.answer(1), "there's only the one way on")
        XCTAssertTrue(walkabout.answer(0))
        XCTAssertEqual(walkabout.said?.text, drama.beats[1].line)
        // Closing it and talking again picks up where it was.
        walkabout.said = nil
        XCTAssertFalse(walkabout.answer(0))
        use(walkabout, "tuttles:talk")
        XCTAssertEqual(walkabout.said?.text, drama.beats[1].line)
        XCTAssertTrue(walkabout.answer(2))
        XCTAssertTrue(walkabout.answer(0))
        XCTAssertTrue(walkabout.answer(0))
        XCTAssertEqual(walkabout.said?.text, drama.beats[2].replies[0].back)
        XCTAssertEqual(walkabout.said?.replies, [], "that's the end of it")
        // After that he mutters: the crisis's own last word first.
        walkabout.said = nil
        use(walkabout, "tuttles:talk")
        XCTAssertEqual(walkabout.said?.text, drama.after)
        walkabout.said = nil
        use(walkabout, "tuttles:talk")
        XCTAssertTrue(HouseTuttles.mutters.contains(walkabout.said?.text ?? ""))
        // Walking off, the town's music comes back.
        stage.warp(to: SIMD2(40, HouseTown.avalon(40)))
        pump(stage, 0.1)
        walkabout.refresh()
        XCTAssertFalse(HouseMusic.shared.dreading)
    }

    func testTheMuseumFillsWithWhatTheFamilyHasDone() throws {
        // A plinth for every exhibit, hall by hall, each somewhere inside the museum.
        for hall in ["words", "numbers", "finds"] {
            let exhibits = HouseMuseum.exhibits.filter { $0.hall == hall }
            let plinths = HouseTownProps.museumPlinths.filter { $0.hall == hall }
            XCTAssertEqual(exhibits.count, plinths.count, hall)
            for plinth in plinths {
                XCTAssertLessThan(abs(plinth.at.x), HouseTownProps.museumSize.x / 2, hall)
                XCTAssertTrue((-HouseTownProps.museumSize.y...0).contains(plinth.at.z), hall)
            }
        }
        XCTAssertEqual(Set(HouseMuseum.exhibits.map(\.id)).count, HouseMuseum.exhibits.count)
        // The museum's ground is kept clear of trees, and it fits between the streets.
        let at = HouseTown.Place.museum.at, size = HouseTownProps.museumSize
        XCTAssertFalse(HouseTown.clear(at.x, at.y - size.y / 2))
        XCTAssertGreaterThan(at.x - size.x / 2, HouseTown.square.lo.x)
        XCTAssertLessThan(at.x + size.x / 2, HouseTown.square.hi.x)
        XCTAssertGreaterThan(at.y - size.y, HouseTown.square.lo.y)
        // What somebody's done fills a plinth, and says who.
        var state = HouseState()
        state.feats = ["words": 60, "bosses": 2, "mathDays": 5, "streak": 3]
        state.found = ["fossil": 1, "acorn": 4]
        let won = HouseMuseum.exhibits.filter { HouseMuseum.has($0, state) }.map(\.id)
        XCTAssertEqual(won, ["bosses1", "bosses2", "words15", "words50", "math1", "math5", "streak3", "find:fossil"])
        XCTAssertEqual(HouseMuseum.names(["Oscar"]), "Oscar")
        XCTAssertEqual(HouseMuseum.names(["Oscar", "Dad"]), "Oscar and Dad")
        XCTAssertEqual(HouseMuseum.names(["Sebastian", "Oscar", "Mom"]), "Sebastian, Oscar and Mom")
        // In the town: the brother's done some of it, so those plinths are filled; looking at one says so.
        var theirs = HouseState()
        theirs.feats = ["words": 20]
        let me = open(theirs: theirs)
        let stage = stage(me, mine: HouseStore.shared.state, theirs: theirs)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.refresh()
        XCTAssertNotNil(stage.prop("museum"))
        XCTAssertNotNil(stage.prop("plinth:words15:true"))
        XCTAssertNotNil(stage.prop("plinth:words50:false"))
        // (Dad, in the demo's town, has found a butterfly and reached the Math goal a few times.)
        XCTAssertNotNil(stage.prop("plinth:find:butterfly:true"))
        XCTAssertNotNil(stage.prop("plinth:math5:true"))
        // Out of doors the museum has its beams and pediment; with them inside it, those are away, so they can be seen.
        let roof = try XCTUnwrap(stage.prop("museum")?.childNode(withName: HouseTownProps.museumRoof, recursively: false))
        XCTAssertFalse(roof.isHidden)
        XCTAssertFalse(stage.museumOpen)
        use(walkabout, "plinth:words15")
        XCTAssertTrue(stage.museumOpen)
        XCTAssertEqual(walkabout.said?.footnote, "Done by Sebastian.")
        use(walkabout, "plinth:words50")
        XCTAssertTrue(walkabout.said?.text.contains("50 words") ?? false)
        stage.warp(to: HouseTown.Place.museum.at + SIMD2(0, 3))
        pump(stage, 0.1)
        XCTAssertFalse(stage.museumOpen, "out on the pavement, the roof's back")
        // Every project has somewhere to go, and what it's made of is in the app.
        for project in HouseProjects.all {
            XCTAssertNotNil(HouseTownProps.made(project.model), project.id)
            XCTAssertGreaterThan(project.cost, 0)
        }
    }

    // MARK: Wheels to rent, and what the town sounds like

    func testScootersAndBikesLieAboutTheTownOnOpenGround() {
        let town = HouseRide.town
        XCTAssertGreaterThanOrEqual(town.count, 18)
        XCTAssertEqual(Set(town.map(\.id)).count, town.count, "each has a name of its own")
        XCTAssertTrue(town.contains { $0.kind == .scooter } && town.contains { $0.kind == .bike })
        XCTAssertTrue(town.contains(where: \.lying), "lying about, as often as not")
        let ground = HouseTown.ground
        for bay in town {
            XCTAssertNotNil(HouseTown.height(at: bay.at), bay.id)
            XCTAssertFalse(ground.boxes.contains { $0.holds(bay.at, by: 0.3) }, "\(bay.id) is inside something")
            XCTAssertFalse(ground.posts.contains { simd_distance($0.at, bay.at) < $0.radius + 0.5 }, "\(bay.id) is in a tree")
            // (Not in the road: on the verge beside it.)
            XCTAssertFalse(bay.at.x > 4 && bay.at.x < HouseTown.east - 4 && abs(bay.at.y - HouseTown.avalon(bay.at.x)) < HouseTown.roadWidth / 2, "\(bay.id) is in Avalon")
        }
        // Each is something that can be stood in the town, on its wheels or on its side, in parts for a wreck to throw about.
        for kind in HouseRide.Kind.allCases {
            XCTAssertGreaterThan(kind.top, HouseWalker.run * 1.7, "a good deal faster than running")
            for key in ["ride:\(kind.rawValue)", "ride:\(kind.rawValue):lying"] {
                let made = HouseTownProps.made(key)
                XCTAssertGreaterThanOrEqual(made?.childNode(withName: "body", recursively: false)?.childNodes.filter { $0.name == "part" }.count ?? 0, 4, key)
                XCTAssertEqual(made?.childNodes(passingTest: { n, _ in n.name == "wheel" }).count, 2, key)
            }
        }
        XCTAssertNil(HouseTownProps.made("ride:unicycle"))
        // Something's said over every sort of wreck, and not the same thing twice running.
        for cause in [HouseRide.Cause.solid, .car, .person, .tuttles, .water] { XCTAssertFalse(HouseRide.line(.bike, into: cause, n: 0).isEmpty) }
        XCTAssertNotEqual(HouseRide.line(.scooter, into: .solid, n: 0), HouseRide.line(.scooter, into: .solid, n: 1))
    }

    func testRentingOneCostsThreeCoinsAndItsFasterThanRunning() throws {
        let me = open()
        let house = HouseStore.shared
        let stage = stage(me, mine: house.state)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.refresh()
        // Two outside each of the family's houses, and the ones along the streets.
        let rents = stage.usable.filter { $0.id.hasPrefix("ride:") }
        XCTAssertTrue(rents.contains { $0.id == "ride:home:\(me):scooter" })
        XCTAssertTrue(rents.contains { $0.id == "ride:home:\(brother):bike" })
        XCTAssertGreaterThanOrEqual(rents.count, HouseRide.town.count + 3)
        // Out on Avalon, where there's a straight run east: the eBike on the verge there.
        let bay = try XCTUnwrap(HouseRide.town.first { $0.id == "avalon-24" })
        XCTAssertEqual(bay.kind, .bike)
        let target = try XCTUnwrap(rents.first { $0.id == "ride:avalon-24" })
        XCTAssertEqual(target.label, "Rent the eBike · 3 coins")
        XCTAssertNotNil(stage.prop("ride:avalon-24:\(Int(bay.at.x * 10)):\(Int(bay.at.y * 10))"))
        // On foot, flat out, for two seconds…
        let start = SIMD2<Float>(26, HouseTown.avalon(26))
        let east = SIMD2(simd_dot(SIMD2(1, 0), SIMD2(cos(stage.looking.yaw), -sin(stage.looking.yaw))), simd_dot(SIMD2(1, 0), SIMD2(-sin(stage.looking.yaw), -cos(stage.looking.yaw))))
        stage.warp(to: start, yaw: .pi / 2)
        stage.steer(east, running: true)
        for _ in 0..<120 { stage.tick(1.0 / 60) }
        let ran = simd_distance(SIMD2(try XCTUnwrap(stage.whereabouts).at.x, try XCTUnwrap(stage.whereabouts).at.z), start)
        XCTAssertEqual(ran, HouseWalker.run * 2, accuracy: 1)
        // …and from far enough off to see where they're going.
        XCTAssertEqual(stage.looking.distance, HouseStage.strolling, accuracy: 1)
        XCTAssertGreaterThanOrEqual(HouseStage.strolling, 60)
        // Beside the eBike it's the thing in reach; rented, it's three coins, it's gone from the verge, and there's only getting off.
        stage.warp(to: bay.at + SIMD2(0.6, 0.6), yaw: .pi / 2)
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.id, "ride:avalon-24")
        let coins = house.coins
        walkabout.use()
        XCTAssertEqual(house.coins, coins - HouseRide.cost)
        XCTAssertEqual(stage.riding, .bike)
        XCTAssertEqual(walkabout.rented?.id, "avalon-24")
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.id, "ride:off")
        XCTAssertEqual(stage.within?.label, "Hop off the eBike")
        XCTAssertNil(stage.prop("ride:avalon-24:\(Int(bay.at.x * 10)):\(Int(bay.at.y * 10))"))
        XCTAssertFalse(stage.usable.contains { $0.id == "ride:avalon-24" })
        // The camera draws back; and the same two seconds on the road go a great deal further.
        XCTAssertEqual(stage.looking.distance, HouseStage.cruising, accuracy: 3)
        stage.warp(to: start, yaw: .pi / 2)
        XCTAssertNil(stage.riding, "put somewhere else, they're on foot")
        stage.ride(.bike)
        stage.steer(east)
        for _ in 0..<120 { stage.tick(1.0 / 60) }
        let rode = simd_distance(SIMD2(try XCTUnwrap(stage.whereabouts).at.x, try XCTUnwrap(stage.whereabouts).at.z), start)
        XCTAssertGreaterThan(rode, ran * 1.5)
        XCTAssertGreaterThan(stage.pace, HouseWalker.run * 1.8)
        XCTAssertEqual(stage.riding, .bike)
        // Let go, it coasts on and slows; it doesn't stop dead.
        stage.steer(.zero)
        for _ in 0..<30 { stage.tick(1.0 / 60) }
        XCTAssertGreaterThan(stage.pace, 3)
        XCTAssertLessThan(stage.pace, HouseRide.Kind.bike.top)
        // Whoever else is about hears what they're on.
        let there = HouseWhereabouts(id: me, at: SIMD3(3, 0, -4), yaw: 1.2, house: nil, floor: 0, doing: .standing, riding: .scooter)
        XCTAssertEqual(HouseWhereabouts(there.json), there)
        XCTAssertEqual(HouseWhereabouts(there.json)?.riding, .scooter)
        XCTAssertNil(HouseWhereabouts(HouseWhereabouts(id: me, at: .zero, yaw: 0, house: nil, floor: 0, doing: .standing).json)?.riding)
        XCTAssertEqual(HouseWhereabouts.doing(HouseWhereabouts.word(.sprawled)), .sprawled)
        stage.hear(brother, name: "Sebastian", look: .sebastian, grown: false, at: SIMD3(30, 0, 9), yaw: 0, house: nil, floor: 0, doing: .standing, riding: .scooter)
        pump(stage, 0.1)
        XCTAssertEqual(stage.visiting, [brother])
        // With nothing in their pockets there's no renting one.
        stage.warp(to: start)
        pump(stage, 0.1)
        XCTAssertTrue(house.perform(.spend(coins: house.coins - 2)))
        walkabout.refresh()
        let other = try XCTUnwrap(HouseRide.town.first { $0.id == "avalon-45" })
        stage.warp(to: other.at + SIMD2(0.6, 0.6))
        pump(stage, 0.1)
        XCTAssertEqual(stage.within?.id, "ride:avalon-45")
        walkabout.use()
        XCTAssertNil(stage.riding)
        XCTAssertEqual(house.coins, 2)
        XCTAssertEqual(walkabout.toast, "It's 3 coins to rent the scooter.")
    }

    func testHoppingOffLeavesItThereAndRidingIntoAnythingIsAWreck() throws {
        let me = open()
        let house = HouseStore.shared
        let stage = stage(me, mine: house.state)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        walkabout.refresh()
        func steer(towards d: SIMD2<Float>) -> SIMD2<Float> {
            let yaw = stage.looking.yaw
            return SIMD2(simd_dot(d, SIMD2(cos(yaw), -sin(yaw))), simd_dot(d, SIMD2(-sin(yaw), -cos(yaw))))
        }
        func rent(_ id: String) throws {
            let bay = try XCTUnwrap(HouseRide.town.first { $0.id == id })
            walkabout.refresh()
            stage.warp(to: bay.at + SIMD2(0.6, 0.6), yaw: .pi / 2)
            pump(stage, 0.1)
            XCTAssertEqual(stage.within?.id, "ride:\(id)")
            walkabout.use()
            pump(stage, 0.05)
        }
        // Ridden a little way and got off: it's left where it stopped, to be rented again from there, and not where it was.
        try rent("avalon-24")
        XCTAssertEqual(stage.riding, .bike)
        stage.steer(steer(towards: SIMD2(1, 0)))
        for _ in 0..<60 { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        for _ in 0..<240 { stage.tick(1.0 / 60) }
        XCTAssertEqual(stage.pace, 0, accuracy: 0.01, "it rolls to a stop")
        let stopped = try XCTUnwrap(stage.whereabouts).at
        let bay = try XCTUnwrap(HouseRide.town.first { $0.id == "avalon-24" })
        XCTAssertGreaterThan(simd_distance(SIMD2(stopped.x, stopped.z), bay.at), 4)
        walkabout.use()
        XCTAssertNil(stage.riding)
        XCTAssertNil(walkabout.rented)
        pump(stage, 0.1)
        XCTAssertEqual(stage.whereabouts?.doing, .standing)
        XCTAssertEqual(stage.looking.distance, HouseStage.strolling, accuracy: 3)
        let left = try XCTUnwrap(stage.usable.first { $0.id == "ride:avalon-24" })
        XCTAssertLessThan(simd_distance(SIMD2(left.at.x, left.at.z), SIMD2(stopped.x, stopped.z)), 1)
        XCTAssertEqual(stage.within?.id, "ride:avalon-24", "it's beside them, to get back on")
        // Straight at Tuttles from across the turning circle, flat out: a catastrophic wreck.
        var wrecks: [HouseRide.Cause] = []
        let told = stage.wrecked
        stage.wrecked = { kind, cause in wrecks.append(cause); told?(kind, cause) }
        try rent("avalon-45")
        XCTAssertEqual(stage.riding, .scooter)
        let far = -simd_normalize(HouseTuttles.spot) * 6
        stage.warp(to: far)
        XCTAssertNil(stage.riding)
        stage.ride(.scooter)
        let coins = house.coins
        stage.steer(steer(towards: simd_normalize(HouseTuttles.spot)))
        for _ in 0..<240 where stage.riding != nil { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNil(stage.riding)
        XCTAssertEqual(wrecks, [.tuttles])
        XCTAssertEqual(stage.whereabouts?.doing, .sprawled)
        XCTAssertEqual(walkabout.toast, HouseRide.line(.scooter, into: .tuttles, n: 0))
        XCTAssertEqual(house.coins, coins, "the wreck costs nothing more")
        let lay = try XCTUnwrap(stage.whereabouts).at
        XCTAssertLessThan(simd_distance(SIMD2(lay.x, lay.z), HouseTuttles.spot), 4)
        // Flat on their back, the keys do nothing; a moment later they're up, on foot.
        stage.steer(steer(towards: SIMD2(-1, 0)))
        for _ in 0..<30 { stage.tick(1.0 / 60) }
        XCTAssertEqual(stage.whereabouts?.doing, .sprawled)
        XCTAssertNil(stage.within)
        for _ in 0..<Int(HouseRide.dazed * 60) { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        XCTAssertEqual(stage.whereabouts?.doing, .standing)
        XCTAssertEqual(stage.pace, 0)
        // Slowly into a wall is only a bump: they're still on it.
        let wall = try XCTUnwrap(HouseTown.ground.boxes.first)
        let beside = SIMD2((wall.lo.x + wall.hi.x) / 2, wall.hi.y + 1.2)
        stage.warp(to: beside, yaw: .pi)
        stage.ride(.scooter)
        stage.steer(steer(towards: SIMD2(0, -1)) * 0.3)
        for _ in 0..<90 { stage.tick(1.0 / 60) }
        XCTAssertLessThan(stage.pace, 0.5, "stopped against it")
        stage.steer(.zero)
        XCTAssertEqual(stage.riding, .scooter)
        XCTAssertEqual(wrecks.count, 1)
        // And into the bay at any speed, it's gone for good.
        let sand = SIMD2<Float>(-146, -20)
        XCTAssertLessThan(HouseBay.depth(sand), 0, "on the beach")
        stage.warp(to: sand, yaw: -.pi / 2)
        stage.ride(.bike)
        stage.steer(steer(towards: SIMD2(-1, 0)))
        for _ in 0..<600 where stage.riding != nil { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNil(stage.riding)
        XCTAssertEqual(wrecks.last, .water)
        // The one that was wrecked isn't where it was for a while.
        walkabout.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id == "ride:avalon-45" })
        XCTAssertTrue(stage.usable.contains { $0.id == "ride:avalon-66" })
    }

    func testByTheKeysWhatsRiddenIsDrivenAsACarIs() throws {
        let me = open()
        let stage = stage(me, mine: HouseStore.shared.state)
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: false)
        func here() throws -> SIMD2<Float> {
            let at = try XCTUnwrap(stage.whereabouts).at
            return SIMD2(at.x, at.z)
        }
        func hold(_ way: SIMD2<Float>, _ seconds: Float) {
            stage.steer(way, driving: true)
            for _ in 0..<Int(seconds * 60) { stage.tick(1.0 / 60) }
        }
        // On Avalon, pointing east. W alone: straight on the way it's pointing, whichever way the screen looks.
        let start = SIMD2<Float>(26, HouseTown.avalon(26))
        stage.warp(to: start, yaw: .pi / 2)
        stage.ride(.scooter)
        hold(SIMD2(0, 1), 1.5)
        let ahead = try here()
        XCTAssertGreaterThan(ahead.x - start.x, 6)
        XCTAssertEqual(ahead.y, start.y, accuracy: 0.6)
        XCTAssertEqual(try XCTUnwrap(stage.whereabouts).yaw, .pi / 2, accuracy: 0.01)
        XCTAssertGreaterThan(stage.pace, 7)
        // S is the brake: a great deal quicker than letting go, and stopped inside a second.
        let fast = stage.pace
        hold(SIMD2(0, -1), 0.25)
        XCTAssertLessThan(stage.pace, fast - 3)
        XCTAssertGreaterThan(stage.pace, 0)
        hold(SIMD2(0, -1), 0.6)
        XCTAssertLessThanOrEqual(stage.pace, 0)
        XCTAssertEqual(stage.riding, .scooter)
        // Held on after, it backs up at a walk, the way it isn't pointing.
        let stopped = try here()
        hold(SIMD2(0, -1), 2)
        XCTAssertEqual(stage.pace, -HouseRide.backing, accuracy: 0.3)
        XCTAssertLessThan(try here().x, stopped.x - 1.5)
        XCTAssertEqual(try XCTUnwrap(stage.whereabouts).yaw, .pi / 2, accuracy: 0.01)
        hold(.zero, 2)
        XCTAssertEqual(stage.pace, 0)
        // D, stood still: it's shuffled round to the right where it stands (south, from east).
        let stood = try here()
        hold(SIMD2(1, 0), 0.6)
        XCTAssertLessThan(simd_distance(try here(), stood), 0.05)
        let turned = try XCTUnwrap(stage.whereabouts).yaw
        XCTAssertLessThan(turned, .pi / 2 - 0.3)
        // W and A together: off it goes, coming round to the left.
        hold(SIMD2(-1, 1) / Float(2).squareRoot(), 0.5)
        XCTAssertGreaterThan(stage.pace, 2)
        XCTAssertGreaterThan(try XCTUnwrap(stage.whereabouts).yaw, turned + 0.3)
        // Flat out it takes a wider corner than it does slowly.
        func corner(at speed: Float) throws -> Float {
            stage.warp(to: start, yaw: .pi / 2)
            stage.ride(.bike)
            hold(SIMD2(0, 1), speed)
            let from = try XCTUnwrap(stage.whereabouts).yaw, pace = stage.pace
            hold(SIMD2(-1, 1) / Float(2).squareRoot(), 0.3)
            return pace / max((try XCTUnwrap(stage.whereabouts).yaw - from) / 0.3, 0.01)
        }
        XCTAssertGreaterThan(try corner(at: 1.6), try corner(at: 0.4) * 1.5)
        // A stick is as it was: pushed a way, it's that way they go. And so are the keys, on foot.
        stage.warp(to: start, yaw: .pi / 2)
        stage.ride(.scooter)
        let look = stage.looking.yaw
        let south = SIMD2(simd_dot(SIMD2(0, 1), SIMD2(cos(look), -sin(look))), simd_dot(SIMD2(0, 1), SIMD2(-sin(look), -cos(look))))
        stage.steer(south)
        for _ in 0..<60 { stage.tick(1.0 / 60) }
        XCTAssertEqual(try XCTUnwrap(stage.whereabouts).yaw, 0, accuracy: 0.2)
        stage.warp(to: start, yaw: .pi / 2)
        XCTAssertNil(stage.riding)
        hold(south, 1)
        XCTAssertGreaterThan(try here().y - start.y, HouseWalker.walk * 0.6)
        stage.steer(.zero)
    }

    func testFootfallsGoByWhatsUnderfoot() {
        // Paved: the middle of Avalon, the turning circle, the streets round the outside, Bay Rd's turning place.
        XCTAssertTrue(HouseSounds.paved(SIMD2(40, HouseTown.avalon(40))))
        XCTAssertTrue(HouseSounds.paved(SIMD2(0, 0)))
        XCTAssertTrue(HouseSounds.paved(SIMD2(20, HouseTown.south)))
        XCTAssertTrue(HouseSounds.paved(HouseBay.turn))
        // Grass: a lawn well back from the road.
        XCTAssertFalse(HouseSounds.paved(SIMD2(40, HouseTown.avalon(40) + 12)))
        XCTAssertFalse(HouseSounds.paved(SIMD2(-20, -40)))
        // Every sound the town asks for is one there's a file of.
        let folder = MathAssets.folder.appending(path: "audio")
        for name in ["door-open", "door-shut", "grass-1", "grass-2", "grass-3", "step-1", "step-4", "splash", "plop", "pour", "dig", "paper", "sit", "spring", "jump",
                     "ride-unlock", "ride-lock", "ride-hum", "ride-horn", "bike-bell", "skid", "wreck", "thud", "throw"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appending(path: name + ".wav").path), name)
        }
        for kind in HouseRide.Kind.allCases { XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appending(path: kind.call + ".wav").path)) }
    }
}
