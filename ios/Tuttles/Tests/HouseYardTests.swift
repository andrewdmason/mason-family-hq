import SceneKit
import XCTest
@testable import Tuttles

/// The dream home (Tuttles/Shared/House): the back field and the yard, the
/// newer rooms and everything in them, what the season puts out, the shelf
/// that's won and not bought, and the family who are about in the open house.
@MainActor
final class HouseYardTests: XCTestCase {
    /// A house with most things in it and the back field full, to try things on: the first rooms where
    /// they come, a cinema off the kitchen, a library and the secret room upstairs, and a yard.
    static let showcase: HouseShown = {
        var state = HouseState()
        state.land = 1
        let extra: [String: HousePlot] = [
            "cinema": HousePlot(12, 24), "library": HousePlot(12, 19, floor: 1), "secret": HousePlot(12, 15, floor: 1),
            "diamond": HousePlot(10, 0), "pool": HousePlot(0, 0), "deck": HousePlot(1, 6), "trampoline": HousePlot(6, 6),
            "treehouse": HousePlot(0, 10), "court": HousePlot(14, 10, turn: 1), "vegpatch": HousePlot(17, 16), "driveway": HousePlot(0, 24),
        ]
        state.rooms = ["living", "kitchen", "garden", "den", "bathroom", "bedroom", "observatory", "basement"] + extra.keys.sorted()
        for (room, p) in HouseLayout.home.merging(extra, uniquingKeysWith: { $1 }) { state.plots[room] = p.kept }
        state.settle()
        for (r, room) in HouseCatalog.everything.enumerated() {
            for (s, spot) in room.spots.enumerated() where !spot.items.isEmpty {
                let item = spot.items[spot.id == room.id ? 0 : (r + s) % min(spot.items.count, 3)]
                state.owned.append(item.id)
                state.placed[HouseCatalog.key(room.id, spot.id)] = item.id
            }
        }
        return HouseShown(kid: "show", name: "Show", mine: false, state: state, look: .plain)
    }()

    func testTheShowcaseHoldsTogether() {
        let state = Self.showcase.state
        XCTAssertNil(HouseLayout.problem(state.layout, field: state.field))
        XCTAssertEqual(state.plot(of: "diamond"), HousePlot(10, 0))
        XCTAssertTrue(state.rooms.contains("pool") && state.rooms.contains("cinema"))
    }

    // MARK: Land and the yard

    func testTheBackFieldIsBoughtOnceAndIsWhereYardThingsCanGo() throws {
        var state = HouseState()
        XCTAssertFalse(state.field)
        // Not enough for it; then enough, and it's paid for once.
        state.coins = HouseCatalog.fieldPrice - 1
        XCTAssertFalse(state.buyField())
        state.coins = HouseCatalog.fieldPrice + 500
        XCTAssertTrue(state.buyField())
        XCTAssertTrue(state.field)
        XCTAssertEqual(state.coins, 500)
        XCTAssertTrue(state.buyField())
        XCTAssertEqual(state.coins, 500)
        // It survives being saved and read back, with the house where it was.
        let back = try JSONDecoder().decode(HouseState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
        XCTAssertTrue(back.field)
    }

    func testYardThingsStandOnTheGrassWithNoDoor() throws {
        var state = HouseState()
        state.coins = 20_000
        state.gems = 60
        let pool = try XCTUnwrap(HouseCatalog.room("pool"))
        XCTAssertTrue(HouseLayout.yard("pool"))
        XCTAssertFalse(HouseLayout.yard("bedroom"))
        // In the field before it's theirs: off their land. On the lot, away from the house: fine, though no room could go there.
        let behind = HousePlot(2, 2)
        XCTAssertEqual(state.problem(putting: "pool", at: behind), .offTheLot("pool"))
        let onTheLot = HousePlot(0, 11)
        XCTAssertNil(state.problem(putting: "pool", at: onTheLot))
        XCTAssertEqual(state.problem(putting: "living", at: HousePlot(0, 11)), .noWayIn("living"))
        // Never upstairs, and never on top of the house.
        XCTAssertEqual(state.problem(putting: "pool", at: HousePlot(0, 11, floor: 1)), .wrongFloor("pool"))
        XCTAssertNotNil(state.problem(putting: "pool", at: state.plot(of: "bedroom")!))
        // It has its own price, which doesn't make the next room dearer.
        XCTAssertEqual(state.price(of: pool).coins, 4000)
        let roomsBefore = state.ladderRooms
        XCTAssertTrue(state.unlock(pool, at: onTheLot))
        XCTAssertEqual(state.coins, 16_000)
        XCTAssertEqual(state.ladderRooms, roomsBefore)
        XCTAssertEqual(state.price(of: try XCTUnwrap(HouseCatalog.room("living"))).gems, 3)
        XCTAssertNil(HouseLayout.problem(state.layout, field: state.field))
        // With the field, it can go back there; and a room can't stand on it.
        XCTAssertTrue(state.buyField())
        XCTAssertTrue(state.move("pool", to: behind))
        XCTAssertEqual(state.plot(of: "pool"), behind)
        // It's not on the plan (no walls), but it's found under a tap.
        let plan = HouseLayout.plan(state.layout) { HousePlan.Room(id: $0) }
        XCTAssertNil(plan.floor(0)?.room(3, 3))
        XCTAssertEqual(HouseLayout.room(at: HouseCell(x: 3, z: 3), floor: 0, in: state.layout), "pool")
        // Every yard thing can be put somewhere on a new house's land once the field's theirs.
        var roomy = HouseState()
        roomy.land = 1
        for thing in HouseCatalog.yard { XCTAssertNotNil(roomy.place(for: thing.id), thing.id) }
    }

    func testFindingSomewhereForAThingIsQuickEvenInAFullHouse() {
        // A house with most things in it: asking where each thing it hasn't got could go (as Build's
        // list does for every row, every time it's drawn) takes no time worth noticing, fit or no fit.
        let state = Self.showcase.state
        let missing = (HouseCatalog.rooms + HouseCatalog.yard).filter { !state.has(room: $0.id) }
        XCTAssertGreaterThan(missing.count, 5)
        let start = Date()
        var found = 0
        for thing in missing where state.place(for: thing.id) != nil { found += 1 }
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5, "\(missing.count) things, \(found) with somewhere to go")
        // What it finds really is somewhere the thing can go.
        for thing in missing { if let p = state.place(for: thing.id) { XCTAssertNil(state.problem(putting: thing.id, at: p), thing.id) } }
    }

    func testAHouseFromBeforeTheFieldIsMovedSouthAsItIsRead() throws {
        // As houses were kept before: measured from the lot's own corner, with no `grid`.
        let old = #"{"rooms":["bedroom","living"],"economy":2,"plots":{"hall":[9,10,0,0],"bedroom":[4,10,0,0],"living":[6,4,0,0]}}"#
        let state = try JSONDecoder().decode(HouseState.self, from: Data(old.utf8))
        XCTAssertEqual(state.plot(of: "hall"), HousePlot(9, 20))
        XCTAssertEqual(state.plot(of: "bedroom"), HousePlot(4, 20))
        XCTAssertEqual(state.plot(of: "living"), HousePlot(6, 14))
        XCTAssertEqual(state.grid, HouseState.grid)
        XCTAssertNil(HouseLayout.problem(state.layout, field: false))
        // Read again once it's been kept the new way, nothing moves.
        let again = try JSONDecoder().decode(HouseState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again.plots, state.plots)
    }

    // MARK: The catalogue

    func testEverythingInTheCatalogueCanBeMade() {
        let sky = HouseSky.noon
        var ids = Set<String>()
        for room in HouseCatalog.everything + [HouseCatalog.outside] {
            XCTAssertNotNil(HouseLayout.shapes[room.id] ?? (room.id == "outside" ? HouseLayout.shape("hall") : nil), "no shape for \(room.id)")
            for spot in room.spots {
                XCTAssertFalse(spot.items.isEmpty, "\(room.id).\(spot.id) has nothing to choose")
                XCTAssertLessThanOrEqual(spot.items.filter(\.free).count, 1, "\(room.id).\(spot.id) has two free things")
                for item in spot.items {
                    XCTAssertTrue(ids.insert(item.id).inserted, "two things called \(item.id)")
                    XCTAssertFalse(item.name.isEmpty || item.blurb.isEmpty, item.id)
                    switch item.look {
                    case .made(let key) where !key.hasPrefix("slab:") && key != "earned-shelf":
                        let known = HouseYardProps.keys.contains(key) || HouseFunProps.keys.contains(key) || HouseStreetProps.keys.contains(key)
                        // (The first ones, in HouseProps, have no list: they were there before.)
                        if !known { XCTAssertTrue(Self.first.contains(key), "nothing builds \(key) (\(item.id))") }
                    case .model(let folder, let name, let scale):
                        XCTAssertNotNil(MathModels.file("\(folder)/\(name)")?.json["meshes"], "no model \(folder)/\(name) (\(item.id))")
                        XCTAssertGreaterThan(scale, 0)
                    case .kit(let name, _):
                        let size = HouseKit.size(name)
                        XCTAssertFalse(size == SIMD3<Float>(0.8, 0.8, 0.8), "no kit piece \(name) (\(item.id))")
                    case .stack(let a, let b):
                        for name in [a, b] { XCTAssertFalse(HouseKit.size(name) == SIMD3<Float>(0.8, 0.8, 0.8), "no kit piece \(name) (\(item.id))") }
                    default: break
                    }
                    // Whatever it is, making it doesn't fall over; and a thing is something to see.
                    if let thing = HouseThings.make(item, HouseFinish(), sky: sky) {
                        XCTAssertNotNil(HouseProps.extent(of: thing), "\(item.id) is made of nothing")
                    }
                }
            }
        }
        // A yard thing comes with itself: its first spot is it, with something free in it.
        for thing in HouseCatalog.yard {
            XCTAssertNotNil(thing.spots.first?.starter, thing.id)
            XCTAssertGreaterThan(thing.coins, 0)
        }
        // The big things are a couple of weeks at 300 coins a good day, not a couple of days.
        for id in ["pool", "diamond"] { XCTAssertGreaterThanOrEqual(HouseCatalog.room(id)?.coins ?? 0, 3000) }
        XCTAssertGreaterThanOrEqual(HouseCatalog.fieldPrice, 3000)
    }

    /// What HouseProps.made builds, from before the yard.
    private static let first: Set<String> = ["mirror", "mirror-late", "duck", "arcade", "trophies", "globe", "flowers", "pond", "campfire", "gnome", "door",
                                             "boxes", "bulb", "telescope", "telescope-big", "flag", "vane", "chimney", "dish", "beacon",
                                             "mailbox", "snowman", "flamingos", "saucer"]

    func testWallpaperAndTheNewFloorsAreDrawn() {
        for pattern in ["stripes", "dots", "stars", "clouds", "leaves", "diamonds", "panels", "bricks", "rockets"] {
            XCTAssertNotNil(HouseLook.paper(pattern, "f3ead2", "5b86c4").diffuse.contents, pattern)
        }
        for pattern in HousePatterns.floors.sorted() + ["marble"] {
            XCTAssertNotNil(HouseLook.floor(pattern, "e9e4d8", "9aa0a8").diffuse.contents, pattern)
        }
        // Every room indoors has paper to choose; the garden, which has a fence, hasn't.
        let papered = { (id: String) in HouseCatalog.room(id)?.spot("walls")?.items.contains { if case .paper = $0.look { return true }; return false } ?? false }
        XCTAssertTrue(papered("bedroom"))
        XCTAssertTrue(papered("gameroom"))
        XCTAssertFalse(papered("garden"))
    }

    func testRoomsHaveWindowsBehindThemWhereNothingStands() throws {
        // The bedroom's north wall has the bed, the bedside and the shelf along it: no window fits. Its west wall has room for none either.
        for room in HouseCatalog.rooms where !HouseLayout.shape(room.id).outdoor {
            let shape = HouseLayout.shape(room.id)
            for wall in HouseLayout.windows(behind: room.id) {
                XCTAssertTrue(wall.side == .north || wall.side == .west)
                // Never the last metre, which is kept for a door; and never where something's against the wall.
                XCTAssertLessThan(wall.at, (wall.side == .north ? shape.width : shape.depth) - 1)
                for spot in room.spots {
                    var hit: (left: Bool, along: Float)?
                    if case .against(let left, let along) = spot.place { hit = (left, along) }
                    if case .wall(let left, let along, _) = spot.place { hit = (left, along) }
                    guard let hit, hit.left == (wall.side == .west) else { continue }
                    XCTAssertNotEqual(Int(hit.along * (hit.left ? shape.stretch.z : shape.stretch.x)), wall.at, "\(room.id).\(spot.id) is in front of a window")
                }
            }
        }
    }

    // MARK: The time of year, and the shelf

    func testTheSeasonGoesByTheDate() {
        XCTAssertEqual(HouseSeason.on(month: 12, day: 1), .winter)
        XCTAssertEqual(HouseSeason.on(month: 1, day: 6), .winter)
        XCTAssertEqual(HouseSeason.on(month: 1, day: 7), .plain)
        XCTAssertEqual(HouseSeason.on(month: 10, day: 14), .plain)
        XCTAssertEqual(HouseSeason.on(month: 10, day: 31), .halloween)
        XCTAssertEqual(HouseSeason.on(month: 11, day: 26), .plain)
    }

    func testTheShelfFillsWithWhatsBeenDone() throws {
        XCTAssertEqual(HouseEarned.books(words: 0), 0)
        XCTAssertEqual(HouseEarned.books(words: 14), 0)
        XCTAssertEqual(HouseEarned.books(words: 15), 1)
        XCTAssertEqual(HouseEarned.books(words: 10_000), HouseEarned.mostBooks)
        XCTAssertEqual(HouseEarned.cups(days: 4), 0)
        XCTAssertEqual(HouseEarned.cups(days: 11), 2)
        XCTAssertEqual(HouseEarned.cups(days: 500), HouseEarned.mostCups)
        // More on it, more of it.
        func parts(_ feats: [String: Int]) -> Int {
            var n = 0
            HouseEarned.shelf(feats).enumerateHierarchy { node, _ in if node.geometry != nil { n += 1 } }
            return n
        }
        XCTAssertGreaterThan(parts(["words": 150, "mathDays": 20, "streak": 9]), parts([:]))
        // It's in the bedroom from the start, costs nothing, and what's on it is kept with the house.
        let spot = try XCTUnwrap(HouseCatalog.room("bedroom")?.spot("earned"))
        XCTAssertNotNil(spot.starter)
        var state = HouseState()
        state.feats = ["words": 45, "mathDays": 10, "streak": 3]
        let back = try JSONDecoder().decode(HouseState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.feats, state.feats)
    }

    func testWallsThatComeDownStayInTheHouse() {
        // Dragging about swaps which walls stand, over and over. The ones not standing are hidden and
        // kept, so nothing is ever taken out of the scene by a fade that's still running.
        let built = HouseBuilt(Self.showcase, on: HouseTown.parentsLot, sky: .noon)
        let views = [HouseVantage(x: 1, z: 1), HouseVantage(x: -1, z: 1), .flat, HouseVantage(x: 1, z: -1), HouseVantage(x: 1, z: 1)]
        for (i, view) in (views + views + views).enumerated() {
            built.present(floor: 0, view: view, focus: i % 3 == 0 ? "living" : i % 3 == 1 ? "pool" : nil, animated: true)
            let walls = built.wallNodes(floor: 0)
            XCTAssertNotNil(walls.standing)
            XCTAssertEqual(walls.standing?.isHidden, false)
            for node in walls.all { XCTAssertTrue(node.parent === built.node, "a wall was taken out of the house") }
        }
        XCTAssertGreaterThan(built.wallNodes(floor: 0).all.count, 2)
        // Shut again, with no fade: only the shut walls show.
        built.present(floor: nil, view: .shut, focus: nil, animated: false)
        let shut = built.wallNodes(floor: 0)
        XCTAssertEqual(shut.all.filter { !$0.isHidden }.count, 1)
        XCTAssertEqual(shut.standing?.isHidden, false)
    }

    // MARK: Doors

    func testARoomLinedUpWithTheHallGetsADoorWhereverNothingStands() throws {
        var state = HouseState()
        state.coins = 5_000
        state.gems = 60
        let kitchen = try XCTUnwrap(HouseCatalog.room("kitchen"))
        // Squarely beside the hall, its west wall to the hall's east. Nothing of the kitchen's stands against
        // that wall (only a picture hangs on it), so there's a door, somewhere the hall keeps clear.
        let beside = HousePlot(12, 20)
        XCTAssertNil(state.problem(putting: "kitchen", at: beside))
        XCTAssertTrue(state.unlock(kitchen, at: beside))
        let ways = HouseLayout.doorways(state.layout, floor: 0)
        let door = try XCTUnwrap(ways.first { Set([$0.a, $0.b]) == ["hall", "kitchen"] })
        XCTAssertEqual(door.edge.x, 12)
        XCTAssertFalse(door.edge.across)
        XCTAssertTrue((20..<24).contains(door.edge.z), "the door's at \(door.edge.z), where the hall has something in its corner")
        // Its north wall is the cooker, the fridge and the sink from end to end. Put under the bedroom that way
        // round, with only its last metre past the bedroom's corner, it still gets a door (any two rooms that
        // touch do), but behind its own things: allowed, with a word about turning it.
        let other = HouseState()
        let south = HousePlot(5, 25)
        XCTAssertNil(other.problem(putting: "kitchen", at: south))
        let blocked = other.blockedDoor(putting: "kitchen", at: south)
        XCTAssertTrue(blocked.blocked)
        XCTAssertNil(blocked.by, "it's the kitchen's own things in the way, not the bedroom's")
        var trial = other.layout
        trial["kitchen"] = south
        let awkward = try XCTUnwrap(HouseLayout.doorways(trial, floor: 0).first { Set([$0.a, $0.b]) == ["bedroom", "kitchen"] })
        XCTAssertFalse(awkward.clear)
        // Lined up beside the hall, as above, the door's clear and nothing's said.
        XCTAssertFalse(other.blockedDoor(putting: "kitchen", at: beside).blocked)
        // Only the hall can't give way: against the wall its stairs run along, there's no door, and they're told so.
        // (The bedroom, slid a metre down the hall's west side, where the flight is.)
        let stairs = HousePlot(4, 21)
        XCTAssertEqual(other.problem(putting: "bedroom", at: stairs), .noDoor("bedroom"))
        XCTAssertEqual(other.problem(putting: "bedroom", at: stairs)?.message(moving: "bedroom"),
                       "No door fits there: the stairs are in the way. Slide it along, or try another side.")
        // On its own, touching nothing: a different thing to be told.
        XCTAssertEqual(other.problem(putting: "kitchen", at: HousePlot(0, 10)), .noWayIn("kitchen"))
        XCTAssertEqual(other.problem(putting: "kitchen", at: HousePlot(0, 10))?.message(moving: "kitchen"), "The kitchen has to touch another room, to have a door.")
    }

    func testAnyRoomBesideTheLandingHasADoorWhicheverWayRoundItIs() throws {
        // Every room that can go upstairs, put squarely east of the landing-to-be over a big enough house,
        // each of the four ways round: wherever it's over rooms and clear of the others, it has a door.
        var state = HouseState()
        state.rooms = ["bedroom", "living", "kitchen", "bathroom"]
        state.settle()
        let hall = try XCTUnwrap(state.plot(of: "hall"))
        var tried = 0
        for room in HouseCatalog.rooms where room.id != "basement" && !HouseLayout.shape(room.id).outdoor && !state.rooms.contains(room.id) {
            for turn in 0..<4 {
                let p = HousePlot(hall.x + 3, hall.z, floor: 1, turn: turn)
                guard let trouble = state.problem(putting: room.id, at: p) else { tried += 1; continue }
                // Whatever stops it, it's never for want of a door.
                XCTAssertNotEqual(trouble, .noDoor(room.id), "\(room.id) turned \(turn)")
                XCTAssertNotEqual(trouble, .offLanding(room.id), "\(room.id) turned \(turn)")
            }
        }
        XCTAssertGreaterThan(tried, 0)
    }

    func testTheFirstRoomUpstairsGoesByTheLandingAndSaysSo() throws {
        // A hall, a bedroom, a living room and a kitchen downstairs; nothing upstairs yet, so no landing.
        var state = HouseState()
        state.coins = 20_000
        state.gems = 60
        state.rooms = ["bedroom", "living", "kitchen"]
        state.settle()
        XCTAssertNil(state.plot(of: "landing"))
        // Over the far end of the living room, away from the hall: it's told what it has to touch.
        let away = HousePlot(6, 14, floor: 1, turn: 1)
        let trouble = try XCTUnwrap(state.problem(putting: "bathroom", at: HousePlot(6, 14, floor: 1)))
        XCTAssertEqual(trouble, .offLanding("bathroom"))
        XCTAssertEqual(trouble.message(moving: "bathroom"), "Upstairs, it has to touch the landing: over the hall, where the stairs come up.")
        // Asked for somewhere upstairs near where it's held, it's given a place that works: by the landing.
        let found = try XCTUnwrap(state.place(for: "bathroom", on: 1, near: away))
        XCTAssertEqual(found.floor, 1)
        XCTAssertNil(state.problem(putting: "bathroom", at: found))
        XCTAssertTrue(state.unlock(try XCTUnwrap(HouseCatalog.room("bathroom")), at: found))
        XCTAssertNotNil(state.plot(of: "landing"))
        // And a room that comes upstairs (the den) is found a place up there to start with, before there's a landing.
        var fresh = HouseState()
        fresh.rooms = ["bedroom", "living", "kitchen"]
        fresh.settle()
        XCTAssertEqual(fresh.place(for: "den")?.floor, 1)

        // On the stage: picked up and sent upstairs with the floor picker, it lands where it can go, and where the
        // stairs come up is marked (there's a sign over the hall) since there's no landing to see yet.
        var mine = HouseState()
        mine.coins = 20_000
        mine.gems = 60
        mine.rooms = ["bedroom", "living", "kitchen"]
        mine.settle()
        let stage = HouseStage()
        stage.setAspect(0.46)
        stage.setDecorating(true)
        stage.show([HouseShown(kid: "me", name: "Me", mine: true, state: mine, look: .plain)])
        stage.hold("bathroom")
        XCTAssertEqual(stage.held?.plot.floor, 0)
        stage.setFloor(1)
        let held = try XCTUnwrap(stage.held)
        XCTAssertEqual(held.plot.floor, 1)
        XCTAssertNil(held.trouble, held.trouble ?? "")
        var signs = 0
        stage.scene.rootNode.enumerateHierarchy { node, _ in if node.constraints?.contains(where: { $0 is SCNBillboardConstraint }) == true, node.renderingOrder == 95 { signs += 1 } }
        XCTAssertEqual(signs, 1)
        // Back downstairs, the mark's gone.
        stage.setFloor(0)
        signs = 0
        stage.scene.rootNode.enumerateHierarchy { node, _ in if node.renderingOrder == 95 { signs += 1 } }
        XCTAssertEqual(signs, 0)
    }

    func testNoDoorIsEverWhereFurnitureStands() {
        for room in HouseCatalog.rooms where !HouseLayout.shape(room.id).outdoor {
            let shape = HouseLayout.shape(room.id)
            let doors = HouseLayout.doors(of: room.id)
            // Everything its shape keeps clear is still a place for one: nothing that worked has stopped working.
            XCTAssertTrue(Set(shape.doors).isSubset(of: Set(doors)), room.id)
            for spot in room.spots {
                guard case .against(let left, let along) = spot.place else { continue }
                let middle = Int(along * (left ? shape.stretch.z : shape.stretch.x))
                XCTAssertFalse(doors.contains(HouseWall(side: left ? .west : .north, at: middle)), "a door behind \(room.id).\(spot.id)")
            }
        }
        // The kitchen's west wall is clear but for where the table and chairs are; its north wall, only at the end of it.
        let kitchen = HouseLayout.doors(of: "kitchen")
        XCTAssertTrue(Set(kitchen.filter { $0.side == .west }.map(\.at)).isSuperset(of: [0, 1, 4]))
        XCTAssertEqual(Set(kitchen.filter { $0.side == .north }.map(\.at)), [4])
    }

    // MARK: Opening the street

    func testOnlyAHouseThatsChangedIsBuiltAgainAndTheirOwnComesFirst() {
        var mine = HouseState()
        mine.rooms = ["bedroom", "living"]
        mine.settle()
        let brother = HouseShown(kid: "b", name: "Oscar", mine: false, state: HouseState(), look: .oscar)
        func houses(_ state: HouseState) -> [HouseShown] { [HouseShown(kid: "me", name: "Sebastian", mine: true, state: state, look: .sebastian), brother] }
        let stage = HouseStage()
        func node(_ kid: String) -> SCNNode? { stage.scene.rootNode.childNode(withName: "house:\(kid)", recursively: false) }
        // Nothing's built until there's a street to show.
        XCTAssertNil(node(HouseTown.parentsID))
        stage.show(houses(mine))
        let first = (node("me"), node("b"), node(HouseTown.parentsID))
        XCTAssertNotNil(first.0); XCTAssertNotNil(first.1); XCTAssertNotNil(first.2)
        // Shown again as they were: the same houses, not new ones.
        stage.show(houses(mine))
        XCTAssertTrue(node("me") === first.0 && node("b") === first.1 && node(HouseTown.parentsID) === first.2)
        // One of them changed: that one's built again, and only that one.
        var more = mine
        more.rooms.append("kitchen")
        more.settle()
        stage.show(houses(more))
        XCTAssertFalse(node("me") === first.0)
        XCTAssertTrue(node("b") === first.1 && node(HouseTown.parentsID) === first.2)
        XCTAssertEqual(stage.state(of: "me")?.rooms, more.rooms)

        // As the screen asks for it: their own house at once, the others over the next moments.
        let staged = HouseStage()
        func later(_ kid: String) -> SCNNode? { staged.scene.rootNode.childNode(withName: "house:\(kid)", recursively: false) }
        staged.show(houses(mine), staged: true)
        XCTAssertNotNil(later("me"))
        XCTAssertNil(later("b"))
        XCTAssertNil(later(HouseTown.parentsID))
        // Their own is there to open straight away, with the family not far behind.
        staged.fly(to: .house("me"), animated: false)
        XCTAssertEqual(staged.focus, .house("me"))
        // A house that hasn't arrived is built there and then if it's flown to.
        staged.fly(to: .house("b"), animated: false)
        XCTAssertNotNil(later("b"))
        // And the rest arrive on their own.
        let arrived = expectation(description: "every house has arrived")
        func check(_ tries: Int) {
            if later(HouseTown.parentsID) != nil && !staged.life.whereabouts.isEmpty { arrived.fulfill() }
            else if tries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { check(tries - 1) } }
        }
        check(100)
        wait(for: [arrived], timeout: 10)
        // Oscar's house has Oscar in it, and nobody else.
        XCTAssertEqual(staged.life.whereabouts.map(\.name), ["Oscar"])
    }

    func testEveryoneIsOnlyEverInOnePlace() {
        let stage = HouseStage()
        stage.setAspect(0.46)
        var mine = HouseState()
        mine.rooms = ["bedroom", "living"]
        mine.settle()
        stage.show([HouseShown(kid: "me", name: "Sebastian Mason", mine: true, state: mine, look: .sebastian),
                    HouseShown(kid: "b", name: "Oscar", mine: false, state: HouseState(), look: .oscar)])
        // Who's to be seen anywhere in the town: about in the open house, and the houses with someone at the front door.
        func seen() -> (about: [String], doors: Set<String>) {
            var about: [String] = [], doors: Set<String> = []
            stage.scene.rootNode.enumerateHierarchy { node, _ in
                var hidden = false, up: SCNNode? = node
                while let n = up { hidden = hidden || n.isHidden; up = n.parent }
                guard !hidden, let name = node.name else { return }
                if name.hasPrefix("who:") { about.append(String(name.dropFirst(4))) }
                if name.hasPrefix("door:") { doors.insert(String(name.dropFirst(5))) }
            }
            return (about, doors)
        }
        let all: Set<String> = ["me", "b", HouseTown.parentsID]
        // Each house open in turn has whoever lives there in it. The pets live with whoever last gave each a
        // treat: at Mom & Dad's, until anyone has.
        for (kid, living) in [("me", ["Sebastian"]), ("b", ["Oscar"]), (HouseTown.parentsID, ["Dad", "Mom", "Charlie", "Pippy"]), ("me", ["Sebastian"])] {
            stage.fly(to: .house(kid), animated: false)
            XCTAssertEqual(stage.focus, .house(kid))
            XCTAssertEqual(stage.life.whereabouts.map(\.name), living, kid)
            stage.life.step(0.1, showing: 0, facing: 0.7)
            let now = seen()
            XCTAssertEqual(now.about.sorted(), living.sorted(), kid)
            // Whoever's about inside isn't also at the door; everyone else is at their own.
            XCTAssertEqual(now.doors, all.subtracting([kid]), kid)
        }
        // Shut, nobody's about, and everyone's at their own front door.
        stage.fly(to: .street, animated: false)
        XCTAssertTrue(stage.life.whereabouts.isEmpty)
        XCTAssertEqual(seen().about, [])
        XCTAssertEqual(seen().doors, all)
        // A treat from Oscar and Charlie's at his; one from Sebastian and Pippy's at his. Each is only ever in one house.
        stage.setPets(["Charlie": "b", "Pippy": "me"])
        for (kid, living) in [("me", ["Sebastian", "Pippy"]), ("b", ["Oscar", "Charlie"]), (HouseTown.parentsID, ["Dad", "Mom"])] {
            stage.fly(to: .house(kid), animated: false)
            XCTAssertEqual(stage.life.whereabouts.map(\.name), living, kid)
        }
    }

    // MARK: The family

    func testTheFamilyGetAboutABigHouse() throws {
        let sky = HouseSky.noon
        let built = HouseBuilt(Self.showcase, on: HouseTown.parentsLot, sky: sky)
        built.present(floor: 0, view: HouseVantage(x: 1, z: 1), focus: nil, animated: false)
        let life = HouseLife()
        // (Everyone lives in the big house, for the test, but Mom: she's at her own.)
        let here = Self.showcase.kid
        life.gather([(.person(.sebastian, name: "Sebastian", height: 1.25), here), (.person(.oscar, name: "Oscar", height: 1.25), here),
                     (.person(HouseTown.parents.look, name: "Dad", height: 1.5), here), (.person(HouseTown.parents.look, name: "Mom", height: 1.45), "elsewhere"),
                     (.dog(name: "Charlie"), here), (.cat(name: "Pippy"), here)])
        life.move(into: built)
        XCTAssertEqual(life.whereabouts.map(\.name), ["Sebastian", "Oscar", "Dad", "Charlie", "Pippy"])
        // A few minutes of their day, a tenth of a second at a time.
        var places = Set<String>(), perched = Set<String>()
        for _ in 0..<4000 {
            life.step(0.1, showing: 0, facing: 0.7)
            for who in life.whereabouts {
                places.insert(who.place)
                if let on = who.perch, !who.moving { perched.insert(on) }
            }
        }
        // They've been to several rooms and out into the yard, and sat on or used several things.
        XCTAssertGreaterThanOrEqual(places.count, 6, "\(places)")
        XCTAssertFalse(places.intersection(HouseCatalog.yard.map(\.id)).isEmpty, "nobody went out into the yard: \(places)")
        XCTAssertGreaterThanOrEqual(perched.count, 5, "\(perched)")
        // Nobody's ended up nowhere, or off the land.
        built.node.enumerateChildNodes { node, _ in
            guard node.name?.hasPrefix("who:") == true else { return }
            let p = node.simdPosition
            XCTAssertFalse(p.x.isNaN || p.y.isNaN || p.z.isNaN)
            XCTAssertTrue((-3...23).contains(p.x) && (-3...34).contains(p.z), "\(node.name ?? "") is at \(p)")
        }
        // Tapping the sofa brings somebody to it.
        life.call(to: "living", spot: "sofa")
        XCTAssertTrue(life.whereabouts.contains { $0.perch == "living.sofa" } || built.things.first { $0.room == "living" && $0.spot == "sofa" } == nil)
        // Shut, nobody's about.
        life.move(into: nil)
        var left = 0
        built.node.enumerateChildNodes { node, _ in if node.name?.hasPrefix("who:") == true { left += 1 } }
        XCTAssertEqual(left, 0)
    }

    func testAStageOpensAHouseWithTheFamilyInItAndThingsCanBeTapped() {
        let stage = HouseStage()
        stage.setAspect(0.46)
        stage.setDecorating(true)
        var state = HouseState()
        state.rooms = ["bedroom", "living"]
        state.settle()
        stage.show([HouseShown(kid: "me", name: "Sebastian", mine: true, state: state, look: .sebastian)])
        XCTAssertTrue(stage.life.whereabouts.isEmpty || stage.life.whereabouts.allSatisfy { $0.place.isEmpty })
        stage.setPets(["Charlie": "me", "Pippy": "me"])
        stage.fly(to: .room("me", "bedroom"), animated: false)
        // Sebastian, and the pets (they've had their treats from him): Mom and Dad are at their own house.
        XCTAssertEqual(stage.life.whereabouts.map(\.name), ["Sebastian", "Charlie", "Pippy"])
        XCTAssertTrue(stage.life.whereabouts.allSatisfy { !$0.place.isEmpty })
        // And they can be seen: each is under the house's node, not hidden, once a moment's passed.
        stage.life.step(0.1, showing: 0, facing: 0.7)
        var seen: [String] = []
        stage.scene.rootNode.enumerateHierarchy { node, _ in
            guard node.name?.hasPrefix("who:") == true else { return }
            var hidden = false, up: SCNNode? = node
            while let n = up { hidden = hidden || n.isHidden; up = n.parent }
            print("WHO", node.name ?? "", node.simdWorldPosition, hidden, node.parent?.name ?? "-")
            if !hidden { seen.append(node.name ?? "") }
        }
        XCTAssertEqual(seen.count, 3, "\(seen)")
        // Poking a thing doesn't change the house.
        stage.poke("me", "bedroom", "bed")
        XCTAssertEqual(stage.state(of: "me"), state)
    }
}
