import SceneKit
import XCTest
@testable import Tuttles

/// The bay and the Huzz House: the lie of the land out there (HouseBay), who lives there and what they say
/// (HuzzHouse, HuzzTalk), how hearts are won and kept (HuzzHearts), and what's done about it from the town (HuzzWalk).
@MainActor
final class HuzzTests: XCTestCase {
    private let day = "2026-12-01"

    // MARK: The land

    func testBayRoadLeavesKelseyAndEndsAtTheHouse() {
        let road = HouseBay.road
        XCTAssertEqual(road[0].x, HouseTown.west - 2.45, accuracy: 0.01)
        XCTAssertEqual(road[0].y, HouseTown.palm, accuracy: 0.01)
        XCTAssertLessThan(simd_distance(road[road.count - 1], HouseBay.turn), HouseBay.turnRadius)
        // It never goes into the water, on to the sand of the beach proper, or through the house.
        for p in road {
            XCTAssertLessThan(HouseBay.depth(p), -10, "\(p)")
            XCTAssertFalse(HouseBay.block.holds(p, by: 2) || HouseBay.wing.holds(p, by: 2), "\(p)")
        }
        // And no step in it is longer than a couple of metres: it's a smooth line.
        for i in 1..<road.count { XCTAssertLessThan(simd_distance(road[i], road[i - 1]), 2.2) }
    }

    func testTheWaterIsWestOfTheShoreAndTheTownIsDry() {
        XCTAssertGreaterThan(HouseBay.depth(SIMD2(-200, -30)), 30)
        XCTAssertLessThan(HouseBay.depth(SIMD2(-120, -30)), -20)
        XCTAssertLessThan(HouseBay.depth(SIMD2(0, 0)), -50)
        XCTAssertLessThan(HouseBay.depth(SIMD2(HouseTown.east, HouseTown.north)), -50)
        // The house, its porch and its deck are on dry land, on the dunes; the end of the pier is over the water.
        for box in [HouseBay.block, HouseBay.wing, HouseBay.porch, HouseBay.deck] {
            for p in [box.lo, box.hi, SIMD2(box.lo.x, box.hi.y), SIMD2(box.hi.x, box.lo.y)] {
                XCTAssertLessThan(HouseBay.depth(p), -4, "\(p)")
                XCTAssertTrue(HouseBay.onDune(p, by: 2), "\(p)")
            }
        }
        XCTAssertGreaterThan(HouseBay.depth((HouseBay.pierEnd.lo + HouseBay.pierEnd.hi) / 2), 15)
        XCTAssertTrue(HouseBay.onPier((HouseBay.pierEnd.lo + HouseBay.pierEnd.hi) / 2))
    }

    func testNoTreeStandsOnTheRoadTheSandOrTheWater() {
        for p in HouseBay.road { XCTAssertFalse(HouseTown.clear(p.x, p.y), "a tree could stand on Bay Rd at \(p)") }
        XCTAssertFalse(HouseTown.clear(HouseBay.turn.x, HouseBay.turn.y))
        XCTAssertFalse(HouseTown.clear(HouseBay.beach.x + 3, HouseBay.beach.y))
        XCTAssertFalse(HouseTown.clear(-190, -30))
        XCTAssertFalse(HouseTown.clear(HouseBay.door.x, HouseBay.door.y + 6))
        // But the wood between the town and the dunes has them.
        XCTAssertTrue(HouseTown.clear(-70, -40))
        let posts = HouseTown.ground.posts
        XCTAssertGreaterThan(posts.filter { $0.at.x < HouseTown.west - 30 && $0.radius > 0.3 }.count, 40, "the wood west of the town has no trees")
        // None of those trees is in the way of the road, or on the beach.
        for post in posts where post.at.x < HouseTown.west - 10 && post.radius > 0.37 && !HouseBay.ground.posts.contains(where: { $0.at == post.at }) {
            XCTAssertGreaterThan(HouseBay.offRoad(post.at), HouseBay.roadWidth / 2 + 1, "\(post.at)")
            XCTAssertLessThan(HouseBay.depth(post.at), -8, "\(post.at)")
        }
    }

    func testTheTownsOwnTreesAndFindsAreWhereTheyWere() {
        // The town itself hasn't moved for the bay being there: its finds are all still inside its four streets.
        for n in 1...9 {
            for spot in HouseFinds.spots(for: "oscar", day: String(format: "2026-12-%02d", n)) {
                XCTAssertGreaterThan(spot.at.x, HouseTown.west)
                XCTAssertTrue(HouseTown.clear(spot.at.x, spot.at.y))
            }
        }
        // And the turning circle, Mom & Dad's and the museum are as open to walk on as ever.
        XCTAssertEqual(HouseTown.afoot(SIMD2(0, 0)), SIMD2(0, 0))
        XCTAssertEqual(HouseTown.platforms[0].high, HouseTownProps.museumFloor)
    }

    func testWalkingStopsAtTheEdgeOfTheWoodAndAFewStepsIntoTheWater() {
        // Inside the town, and along the way out to the bay, anywhere's fine.
        for p in [SIMD2<Float>(10, 10), SIMD2(-60, 0), SIMD2(-120, -30), SIMD2(-150, -40)] { XCTAssertEqual(HouseTown.afoot(p), p) }
        // West of the town but north of the way out: brought back.
        let stray = HouseTown.afoot(SIMD2(-100, -120))
        XCTAssertTrue(stray.x >= HouseTown.west - 9.01 || stray.y >= HouseBay.walk.lo.y - 0.01, "\(stray)")
        XCTAssertGreaterThanOrEqual(HouseTown.afoot(SIMD2(-400, 0)).x, HouseBay.walk.lo.x)
        // On foot: the sand and the shallows, and the pier; not the deep.
        XCTAssertTrue(HouseBay.afoot(SIMD2(-146, -30)))
        XCTAssertFalse(HouseBay.afoot(SIMD2(-165, -30)))
        XCTAssertTrue(HouseBay.afoot(SIMD2(-165, -41)), "the pier")
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        // Walking west into the bay from the sand, they stop within a few steps of the shore.
        var at = SIMD2<Float>(-146, -30)
        for _ in 0..<400 { at = ground.settle(at + SIMD2(-0.1, 0), from: at, house: nil, floor: 0) }
        XCTAssertGreaterThan(HouseBay.depth(at), 1)
        XCTAssertLessThanOrEqual(HouseBay.depth(at), HouseBay.wade + 0.01)
        // And nobody walks through the house.
        var into = SIMD2<Float>(HouseBay.door.x + 3, HouseBay.porch.hi.y + 3)
        for _ in 0..<200 { into = ground.settle(into + SIMD2(0, -0.1), from: into, house: nil, floor: 0) }
        XCTAssertGreaterThan(into.y, HouseBay.block.hi.y)
    }

    func testTheFrontDoorOpensOntoOneBigRoom() {
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        // In at the front door from the porch, and on into the room.
        var at = SIMD2<Float>(HouseBay.door.x, HouseBay.porch.hi.y - 1)
        for _ in 0..<60 { at = ground.settle(at + SIMD2(0, -0.1), from: at, house: nil, floor: 0) }
        XCTAssertTrue(HouseBay.block.holds(at), "stopped at \(at)")
        XCTAssertLessThan(at.y, HouseBay.block.hi.y - 2)
        // Not through the wall either side of it, nor through the back wall once inside.
        for dx: Float in [-2.5, 2.5] {
            var beside = SIMD2<Float>(HouseBay.door.x + dx, HouseBay.porch.hi.y - 1)
            for _ in 0..<60 { beside = ground.settle(beside + SIMD2(0, -0.1), from: beside, house: nil, floor: 0) }
            XCTAssertGreaterThan(beside.y, HouseBay.block.hi.y - 0.1, "walked through the front wall at \(beside)")
        }
        var back = SIMD2<Float>(-128.9, -44)
        for _ in 0..<80 { back = ground.settle(back + SIMD2(-0.1, -0.1), from: back, house: nil, floor: 0) }
        XCTAssertTrue(HouseBay.block.holds(back))
        // Its floor is level with the porch; the walls are the house's own footprint, with the doorway left out.
        XCTAssertEqual(HouseTown.platforms.first { $0.box.holds(at) }?.high, HouseBay.deckHigh)
        XCTAssertEqual(HouseBay.walls.filter { $0.side == "s" }.count, 2)
        XCTAssertFalse(HouseBay.walls.contains { $0.box.holds(HouseBay.door) })
        // Nothing indoors stands outside the walls, or in the doorway; and everything there is to look at can be got to.
        for box in HouseBay.furniture {
            XCTAssertTrue(HouseBay.block.holds(box.lo) && HouseBay.block.holds(box.hi), "\(box)")
            XCTAssertFalse(box.holds(SIMD2(HouseBay.door.x, HouseBay.block.hi.y - 1), by: 0.4), "\(box) is in the doorway")
        }
        for look in HouseBay.looks {
            XCTAssertTrue(HouseBay.block.holds(look.at), look.id)
            XCTAssertEqual(ground.settle(look.at, from: look.at, house: nil, floor: 0), look.at, "\(look.id) is in something")
        }
        // The house as it's built: all there from outside, and with somebody in it the top's off and the walls
        // between them and the camera are down.
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: "me", name: "Oscar", mine: true, state: HouseState(), look: .oscar)])
        stage.setPlayer(look: .oscar, name: "Oscar", home: "me")
        XCTAssertEqual(stage.huzzCut, [])
        XCTAssertFalse(stage.huzzOpen)
        stage.warp(to: SIMD2(-128, -42))
        stage.steer(SIMD2(0, 1))
        for _ in 0..<10 { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        let opened = expectation(description: "the house opens")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { opened.fulfill() }
        wait(for: [opened], timeout: 2)
        XCTAssertTrue(stage.huzzOpen)
        // (Seen from the south-east: the south and the east walls.)
        XCTAssertEqual(stage.huzzCut, ["e", "s"])
        stage.warp(to: SIMD2(-116, -24))
        stage.steer(SIMD2(0, -1))
        for _ in 0..<10 { stage.tick(1.0 / 60) }
        stage.steer(.zero)
        let shut = expectation(description: "the house shuts")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { shut.fulfill() }
        wait(for: [shut], timeout: 2)
        XCTAssertFalse(stage.huzzOpen)
        XCTAssertEqual(stage.huzzCut, [])
    }

    func testThereAreThingsIndoorsToLookAt() {
        let (walk, stage, _) = walking()
        for look in HouseBay.looks {
            XCTAssertTrue(stage.usable.contains { $0.id == "huzz:look:\(look.id)" && $0.label == look.label }, look.id)
            walk.said = nil
            walk.huzz.use("look:\(look.id)")
            XCTAssertFalse(walk.said?.text.isEmpty ?? true, look.id)
        }
        // The fridge has everybody's job for the day on it.
        walk.huzz.use("look:fridge")
        for girl in HuzzHouse.girls { XCTAssertTrue(walk.said?.text.contains(girl.name) ?? false, girl.name) }
    }

    func testThePartysPiecesAreSoundAndTheTownsAreAsTheyWere() {
        let party = HouseMusicScore.pieces.filter { $0.bands.contains(.party) }
        XCTAssertEqual(party.count, 3)
        XCTAssertTrue(party.allSatisfy { $0.bands == [.party] && $0.bpm >= 110 })
        // No hour of the day is a party: the town's own music never picks one of them.
        for hour in 0..<24 { XCTAssertNotEqual(HouseMusicScore.Band.at(hour: Double(hour)), .party) }
        for band in [HouseMusicScore.Band.day, .evening, .night] { XCTAssertFalse(HouseMusicScore.pieces.filter { $0.bands.contains(band) }.isEmpty) }
        for piece in party {
            // Every chord and every note of the tune reads, and each tune is as long as the chords under it.
            for (name, section) in piece.sections {
                let chords = piece.chords(section.chords)
                XCTAssertEqual(chords.wrong, [], "\(piece.name) \(name)")
                guard !section.lead.isEmpty else { continue }
                let tune = piece.tune(section.lead)
                XCTAssertEqual(tune.wrong, [], "\(piece.name) \(name)")
                XCTAssertEqual(tune.beats, chords.beats, accuracy: 0.001, "\(piece.name) \(name)")
            }
            for part in piece.form {
                XCTAssertNotNil(piece.sections[part.section], "\(piece.name): no section \(part.section)")
                XCTAssertNotNil(piece.grooves[part.groove], "\(piece.name): no groove \(part.groove)")
            }
            // It has a kick, a clap and a hat in it, and comes out as sound: not silence, and not clipped.
            let voices = Set(piece.notes().map(\.voice))
            XCTAssertTrue(voices.isSuperset(of: [.kick, .clap, .hat, .bass]), "\(piece.name): \(voices)")
            let sound = HouseSynth.render(piece)
            XCTAssertGreaterThan(sound.left.count, Int(HouseSynth.rate) * 20, piece.name)
            let peak = max(sound.left.map(abs).max() ?? 0, sound.right.map(abs).max() ?? 0)
            XCTAssertGreaterThan(peak, 0.2, piece.name)
            XCTAssertLessThanOrEqual(peak, 1.0, piece.name)
            XCTAssertFalse(sound.left.contains { $0.isNaN }, piece.name)
        }
    }

    func testTuttlesPiecesAreSoundAndDark() {
        let dread = HouseMusicScore.pieces.filter { $0.bands.contains(.dread) }
        XCTAssertEqual(dread.count, 3)
        XCTAssertTrue(dread.allSatisfy { $0.bands == [.dread] && $0.mode == .minor && $0.bpm <= 80 })
        for hour in 0..<24 { XCTAssertNotEqual(HouseMusicScore.Band.at(hour: Double(hour)), .dread) }
        for piece in dread {
            for (name, section) in piece.sections {
                let chords = piece.chords(section.chords)
                XCTAssertEqual(chords.wrong, [], "\(piece.name) \(name)")
                guard !section.lead.isEmpty else { continue }
                let tune = piece.tune(section.lead)
                XCTAssertEqual(tune.wrong, [], "\(piece.name) \(name)")
                XCTAssertEqual(tune.beats, chords.beats, accuracy: 0.001, "\(piece.name) \(name)")
            }
            for part in piece.form {
                XCTAssertNotNil(piece.sections[part.section], "\(piece.name): no section \(part.section)")
                XCTAssertNotNil(piece.grooves[part.groove], "\(piece.name): no groove \(part.groove)")
            }
            let sound = HouseSynth.render(piece)
            XCTAssertGreaterThan(sound.left.count, Int(HouseSynth.rate) * 20, piece.name)
            let peak = max(sound.left.map(abs).max() ?? 0, sound.right.map(abs).max() ?? 0)
            XCTAssertGreaterThan(peak, 0.2, piece.name)
            XCTAssertLessThanOrEqual(peak, 1.0, piece.name)
            XCTAssertFalse(sound.left.contains { $0.isNaN }, piece.name)
        }
    }

    func testTheHillsKeepOffTheBay() {
        XCTAssertFalse(HouseBay.hill(at: SIMD2(-150, -40), radius: 30))
        XCTAssertFalse(HouseBay.hill(at: SIMD2(-100, -10), radius: 30), "a hill on Bay Rd")
        XCTAssertTrue(HouseBay.hill(at: SIMD2(-320, -60), radius: 30), "an island, well out in the bay")
    }

    func testTheWholeViewTakesInTheBay() {
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.flyToTown(animated: false)
        XCTAssertLessThan(stage.looking.target.x, HouseTown.middle.x - 20)
        XCTAssertGreaterThan(stage.looking.distance, 400)
        // And the camera can be taken out to the beach, but not off into the hills north of it.
        XCTAssertEqual(HouseTown.kept(SIMD3(-150, 0, -40)), SIMD3(-150, 0, -40))
        XCTAssertGreaterThan(HouseTown.kept(SIMD3(-150, 0, -200)).z, -90)
    }

    // MARK: Who lives there

    func testEveryoneHasAVoiceAndSixConversations() throws {
        XCTAssertEqual(HuzzHouse.girls.count, 8)
        XCTAssertEqual(Set(HuzzHouse.girls.map(\.id)).count, 8)
        for girl in HuzzHouse.girls {
            let voice = try XCTUnwrap(HuzzScript.voice(girl.id), girl.id)
            XCTAssertEqual(voice.talks.map(\.id), ["t0", "t1", "t2", "e4", "t6", "e8"], girl.id)
            XCTAssertEqual(voice.talks.map(\.hearts), [0, 1, 2, 4, 6, 8], girl.id)
            XCTAssertEqual(voice.talks.filter(\.event).map(\.id), ["e4", "e8"], girl.id)
            for talk in voice.talks {
                XCTAssertEqual(talk.choices.count, 3, "\(girl.id) \(talk.id)")
                XCTAssertEqual(Set(talk.choices.map(\.tone)).count, 3, "\(girl.id) \(talk.id): two replies the same way")
                // There's always something good to say, and it's never all the same.
                let tastes = talk.choices.map { girl.taste($0.tone) }
                XCTAssertTrue(tastes.contains { $0 >= .like }, "\(girl.id) \(talk.id): nothing she'd like to hear")
                XCTAssertGreaterThan(Set(tastes).count, 1, "\(girl.id) \(talk.id): every reply's worth the same")
                for choice in talk.choices { XCTAssertFalse(choice.text.isEmpty || choice.reply.isEmpty) }
            }
            // The two that matter most both have a reply she loves.
            for talk in voice.talks where talk.event { XCTAssertTrue(talk.choices.contains { girl.taste($0.tone) == .love }, "\(girl.id) \(talk.id)") }
            for stage in [HuzzStage.stranger, .acquaintance, .friend, .close, .crush, .steady, .home] { XCTAssertFalse(voice.greeting(stage).isEmpty, "\(girl.id) \(stage)") }
            for taste in [HuzzTaste.love, .like, .meh, .dislike] {
                XCTAssertNotNil(voice.react[taste], "\(girl.id) \(taste)")
                XCTAssertFalse((voice.gift[taste] ?? []).isEmpty, "\(girl.id) \(taste)")
            }
            XCTAssertGreaterThanOrEqual(voice.chatter.count, 4)
            // What she says with one of his words in it, and what she makes of his answer.
            XCTAssertGreaterThanOrEqual(voice.frames.count, 3, girl.id)
            XCTAssertTrue(voice.frames.allSatisfy { $0.contains("{example}") } && voice.ask.contains("{word}"), girl.id)
            XCTAssertTrue(voice.got.count >= 2 && voice.miss.count >= 2 && voice.miss.allSatisfy { $0.contains("{why}") }, girl.id)
            XCTAssertTrue(voice.missed.contains("{days}") && voice.rival.contains("{brother}") && voice.taken.contains("{brother}"), girl.id)
            XCTAssertTrue(voice.thanks.contains("{gift}") && voice.after.contains("{place}") && voice.recall.allSatisfy { $0.contains("{fact}") }, girl.id)
            // Nobody's a pushover, and nobody's impossible: she loves some ways of talking and minds others.
            XCTAssertFalse(girl.loves.isEmpty || girl.dislikes.isEmpty, girl.id)
            XCTAssertTrue(Set(girl.loves).isDisjoint(with: girl.likes) && Set(girl.loves + girl.likes).isDisjoint(with: girl.dislikes), girl.id)
            XCTAssertEqual(girl.birthday.count, 5)
        }
        // Showing off is never the way: nobody loves or likes it.
        XCTAssertFalse(HuzzHouse.girls.contains { $0.taste(.brag) >= .like })
    }

    func testNoLineIsLeftWithABlankInIt() throws {
        let values = ["name": "Oscar", "brother": "Sebastian", "gift": "kite", "place": "the pier", "fact": "you like winter best", "word": "candid",
                      "example": "She was candid.", "why": "Shy is the opposite.", "days": "5"]
        for girl in HuzzHouse.girls {
            let voice = try XCTUnwrap(HuzzScript.voice(girl.id))
            var lines = [voice.hello, voice.same, voice.again, voice.ask, voice.dateYes, voice.dateGood, voice.dateOK, voice.dateBad, voice.missed,
                         voice.rival, voice.praise, voice.yes, voice.notYet, voice.taken, voice.moved, voice.birthday, voice.thanks, voice.after, voice.lostAsk, voice.lostThanks, voice.parent]
            lines += voice.greet.values.flatMap { $0 } + voice.chatter + voice.react.values + voice.noted + voice.recall + voice.gift.values.flatMap { $0 }
            lines += voice.frames + voice.got + voice.miss
            lines += voice.talks.flatMap { [$0.line] + $0.choices.flatMap { [$0.text, $0.reply] } }
            for line in lines {
                let filled = HuzzScript.fill(line, values)
                XCTAssertFalse(filled.contains("{") || filled.contains("}"), "\(girl.id): \(line)")
            }
        }
    }

    func testPresentsAndPlacesAreAllThereAndEveryoneHasFavourites() {
        XCTAssertEqual(Set(HuzzHouse.shop.map(\.id)).count, HuzzHouse.shop.count)
        XCTAssertEqual(Set(HuzzHouse.places.map(\.id)).count, HuzzHouse.places.count)
        for girl in HuzzHouse.girls {
            for id in girl.lovesGifts + girl.hatesGifts { XCTAssertNotNil(HuzzHouse.gift(id), "\(girl.id): no such present as \(id)") }
            for id in girl.lovesPlaces + girl.dislikesPlaces { XCTAssertNotNil(HuzzHouse.place(id), "\(girl.id): no such place as \(id)") }
            for id in girl.lovesGifts { XCTAssertEqual(girl.taste(gift: HuzzHouse.gift(id)!), .love) }
            for id in girl.hatesGifts { XCTAssertEqual(girl.taste(gift: HuzzHouse.gift(id)!), .dislike) }
            // Something she loves can be bought, and something she loves can only be found or grown.
            XCTAssertTrue(girl.lovesGifts.contains { HuzzHouse.gift($0)?.pocket == nil }, girl.id)
            XCTAssertTrue(girl.lovesGifts.contains { HuzzHouse.gift($0)?.pocket != nil }, girl.id)
            // And what's in the shop isn't all the same to her.
            XCTAssertGreaterThanOrEqual(Set(HuzzHouse.shop.map { girl.taste(gift: $0) }).count, 3, girl.id)
        }
        for place in HuzzHouse.places {
            XCTAssertEqual(place.choices.count, 3, place.id)
            if let needs = place.needs { XCTAssertNotNil(HouseProjects.project(needs), place.id) }
            // Wherever they go, there's something to do there that somebody'd love.
            XCTAssertTrue(HuzzHouse.girls.contains { girl in place.choices.contains { girl.taste($0.tone) == .love } }, place.id)
        }
        // Every kind of find can be given, and the beach's are there to be found.
        for kind in HouseFinds.kinds { XCTAssertNotNil(HuzzHouse.gift("find:\(kind.id)"), kind.id) }
        XCTAssertEqual(HouseFinds.kinds.filter { $0.sort == .beach }.count, 6)
        for kind in HouseFinds.kinds where kind.sort == .beach { XCTAssertNotNil(HouseTownProps.made("find:\(kind.id)"), kind.id) }
    }

    func testEveryoneHasSomewhereToStandAllDayAndNobodySharesASpot() {
        var ground = HouseGround()
        (ground.posts, ground.boxes) = (HouseTown.ground.posts, HouseTown.ground.boxes)
        for hour in 0..<24 {
            var taken: [String: String] = [:]
            for girl in HuzzHouse.girls {
                guard let found = HuzzHouse.spot(of: girl, hour: hour) else {
                    XCTAssertEqual(HuzzHouse.part(hour: hour), 3, "\(girl.id) is nowhere at \(hour)")
                    XCTAssertFalse(girl.owl)
                    continue
                }
                XCTAssertNil(taken[found.key], "\(girl.id) and \(taken[found.key] ?? "") are both at \(found.key) at \(hour)")
                taken[found.key] = girl.id
            }
            // In the day everybody's out; at night, only the two owls.
            XCTAssertEqual(taken.count, HuzzHouse.part(hour: hour) == 3 ? 2 : 8, "\(hour)")
        }
        for (key, spot) in HuzzHouse.spots {
            // (Only the end of the pier is over the water.)
            if key == "pier" { XCTAssertTrue(HouseBay.onPier(spot.at)) } else { XCTAssertLessThanOrEqual(HouseBay.depth(spot.at), 0.5, "\(key) is in the water") }
            let floor = HouseBay.platforms.first { $0.box.holds(spot.at) }?.high ?? 0
            if key != "terrace" {
                XCTAssertEqual(spot.high, floor, accuracy: 0.01, "\(key) isn't standing on what's there")
                XCTAssertFalse(HouseBay.wing.holds(spot.at), "\(key) is in the sun room, which is shut")
                XCTAssertFalse(ground.boxes.contains { $0.holds(spot.at, by: 0.1) }, "\(key) is in a wall, or the furniture")
                XCTAssertFalse(ground.posts.contains { simd_distance($0.at, spot.at) < $0.radius + 0.2 }, "\(key) is in something")
            }
            // Somebody on foot can get within reach of each: there's somewhere to stand within two metres of it.
            let reach: Float = key == "terrace" ? 3.0 : 2.1
            var near = false
            for i in 0..<16 where !near {
                let a = Float(i) / 16 * 2 * .pi
                for far in [Float(1.0), 1.6, reach - 0.2] where !near {
                    let p = spot.at + SIMD2(cos(a), sin(a)) * far
                    near = ground.settle(p, from: p, house: nil, floor: 0) == p
                }
            }
            XCTAssertTrue(near, "nobody can get near \(key)")
        }
    }

    func testWhatsLostAndWhatTheTideLeavesAreOnTheSand() {
        var losers: Set<String> = [], none = 0
        for n in 1...28 {
            let day = String(format: "2026-12-%02d", n)
            if let girl = HuzzHouse.loser(for: "oscar", day: day) { losers.insert(girl.id) } else { none += 1 }
            let at = HuzzHouse.lostSpot(for: "oscar", day: day)
            XCTAssertTrue(HuzzBayCheck.open(at), "\(at) on \(day)")
            let beach = HouseFinds.beach(for: "oscar", day: day)
            XCTAssertGreaterThanOrEqual(beach.count, 3, day)
            for spot in beach {
                XCTAssertTrue(HuzzBayCheck.open(spot.at), "\(spot)")
                XCTAssertEqual(HouseFinds.kind(spot.kind)?.sort, .beach)
                XCTAssertGreaterThanOrEqual(spot.n, HouseFinds.firstBeach)
            }
        }
        XCTAssertGreaterThan(losers.count, 4)
        XCTAssertGreaterThan(none, 0)
        XCTAssertEqual(HouseFinds.beachCount(vocabDone: false, mathDone: false), 2)
        XCTAssertEqual(HouseFinds.beachCount(vocabDone: true, mathDone: true), HouseFinds.beachMost)
    }

    func testSheAsksEverythingOnceAndRemembersTheAnswers() throws {
        let girl = try XCTUnwrap(HuzzHouse.girl("wren"))
        var bond = HuzzBond()
        var asked: [String] = []
        while let q = HuzzHouse.nextQuestion(for: girl, bond: bond) {
            XCTAssertFalse(asked.contains(q.id))
            asked.append(q.id)
            bond.told[q.id] = q.answers[0].id
            XCTAssertGreaterThanOrEqual(q.answers.count, 3)
            XCTAssertEqual(Set(q.answers.map(\.id)).count, q.answers.count)
        }
        XCTAssertEqual(Set(asked), Set(HuzzHouse.questions.map(\.id)))
        // Each of them starts somewhere different.
        XCTAssertGreaterThan(Set(HuzzHouse.girls.compactMap { HuzzHouse.nextQuestion(for: $0, bond: HuzzBond())?.id }).count, 2)
    }

    // MARK: Hearts

    /// A house with coins to spend.
    private func house() -> HouseState {
        var state = HouseState()
        state.add(coins: 5000, gems: 0, from: "math", day: day)
        return state
    }

    /// She's heard him get this many of his words right, a day apart, long ago.
    private func heard(_ state: inout HouseState, _ girl: String, _ words: Int) {
        for n in 0..<words {
            state.apply(.huzz(.said(girl: girl, word: "word\(n)", right: true, second: false, points: 0, taken: false, day: String(format: "2026-10-%02d", n + 1))))
        }
    }

    func testAHeartForEveryWordAndNoMore() {
        XCTAssertEqual(HuzzRules.wordCeiling(0), 99)
        XCTAssertEqual(HuzzRules.wordCeiling(3), 399)
        XCTAssertEqual(HuzzRules.wordCeiling(50), HuzzRules.top)
        // With no words she's heard him get right, no present or favour gets him a heart.
        var state = house()
        state.apply(.huzz(.favour(girl: "priya", points: 500, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("priya").hearts, 0)
        XCTAssertEqual(state.hearts.bond("priya").points, 99)
        // A word right: one more heart's worth of room. And it's kept, for his book.
        state.apply(.huzz(.said(girl: "priya", word: "keen", right: true, second: false, points: HuzzRules.wordRight, taken: false, day: "2026-12-02")))
        XCTAssertEqual(state.hearts.bond("priya").words, 1)
        XCTAssertEqual(state.hearts.bond("priya").known, ["keen"])
        XCTAssertEqual(state.hearts.bond("priya").points, 107)
        state.apply(.huzz(.favour(girl: "priya", points: 500, taken: false, day: "2026-12-03")))
        XCTAssertEqual(state.hearts.bond("priya").points, 199)
        // Once a day for the word that starts a talk, and once for the second: the same again does nothing.
        state.apply(.huzz(.said(girl: "priya", word: "keen", right: true, second: false, points: HuzzRules.wordRight, taken: false, day: "2026-12-02")))
        XCTAssertEqual(state.hearts.bond("priya").words, 1)
        state.apply(.huzz(.said(girl: "priya", word: "swift", right: true, second: true, points: HuzzRules.secondRight, taken: false, day: "2026-12-02")))
        XCTAssertEqual(state.hearts.bond("priya").words, 2)
        XCTAssertEqual(state.hearts.bond("priya").known, ["keen", "swift"])
        // A word got wrong at the start of a talk: points lost, no word counted, and that's the talk with her for the day.
        let before = state.hearts.bond("priya").points
        state.apply(.huzz(.said(girl: "priya", word: "fraud", right: false, second: false, points: HuzzRules.wordWrong, taken: false, day: "2026-12-04")))
        XCTAssertEqual(state.hearts.bond("priya").points, before + HuzzRules.wordWrong)
        XCTAssertEqual(state.hearts.bond("priya").words, 2)
        XCTAssertTrue(state.hearts.did(HuzzRules.talked("priya"), on: "2026-12-04"))
        state.apply(.huzz(.talk(girl: "priya", talk: "t0", told: nil, learned: nil, points: 14, taken: false, day: "2026-12-04")))
        XCTAssertEqual(state.hearts.bond("priya").talks, [], "she's put off: no talk after getting her word wrong")
        // The second word got wrong costs less, and doesn't end anything.
        state.apply(.huzz(.said(girl: "priya", word: "urgent", right: false, second: true, points: HuzzRules.secondWrong, taken: false, day: "2026-12-05")))
        XCTAssertFalse(state.hearts.did(HuzzRules.talked("priya"), on: "2026-12-05"))
        XCTAssertLessThan(HuzzRules.wordWrong, HuzzRules.secondWrong)
    }

    func testAWordFromVocabMakesAQuestionWithOneRightAnswer() {
        let form = VocabItem.Form(key: "syn1", kind: "syn", stem: "SWIFT", answer: "fast",
                                  traps: [.init(text: "slow", why: "Slow is the opposite of swift."), .init(text: "strong", why: nil), .init(text: "active", why: "Active doesn't say how fast.")],
                                  decoys: nil, tip: "")
        let item = VocabItem(id: "w:swift", title: "swift", pos: "adjective", meaning: "moving very fast", example: "The swift rabbit darted into the bushes.", hook: "", parts: [], rank: 1,
                             forms: [VocabItem.Form(key: "sc1", kind: "sc", stem: "A _____ runner.", answer: "swift", traps: [], decoys: nil, tip: ""), form])
        let word = HuzzWord(item)
        XCTAssertEqual(word.word, "swift")
        XCTAssertEqual(word.right, "fast")
        XCTAssertEqual(word.wrong.map(\.text), ["slow", "strong", "active"])
        XCTAssertEqual(word.wrong[0].why, "Slow is the opposite of swift.")
        XCTAssertEqual(word.example, "The swift rabbit darted into the bushes.")
        // A word with no synonym question falls back on what it means.
        XCTAssertEqual(HuzzWord(word: "candid", meaning: "Honest and direct.").right, "honest and direct")
    }

    func testPointsAndHearts() {
        XCTAssertEqual(HuzzRules.hearts(0), 0)
        XCTAssertEqual(HuzzRules.hearts(99), 0)
        XCTAssertEqual(HuzzRules.hearts(100), 1)
        XCTAssertEqual(HuzzRules.hearts(5000), 10)
        XCTAssertGreaterThan(HuzzRules.points(reply: .love), HuzzRules.points(reply: .like))
        XCTAssertLessThan(HuzzRules.points(reply: .dislike), 0)
        XCTAssertEqual(HuzzRules.points(reply: .love, event: true), 2 * HuzzRules.points(reply: .love))
        XCTAssertEqual(HuzzRules.points(gift: .love, again: true, birthday: false), HuzzRules.points(gift: .love, again: false, birthday: false) / 2)
        XCTAssertEqual(HuzzRules.points(gift: .like, again: false, birthday: true), 3 * HuzzRules.points(gift: .like, again: false, birthday: false))
        XCTAssertLessThan(HuzzRules.points(gift: .dislike, again: false, birthday: true), 0, "a bad present isn't better for being on her birthday")
        XCTAssertGreaterThan(HuzzRules.points(date: .love, moment: .love, rightTime: true, practised: false), HuzzRules.points(date: .like, moment: .like, rightTime: false, practised: false))
        XCTAssertGreaterThan(HuzzRules.points(date: .dislike, moment: .dislike, rightTime: false, practised: false), 0, "she still came")
        XCTAssertEqual(HuzzRules.talksADay(vocabDone: false, mathDone: false), 2)
        XCTAssertEqual(HuzzRules.talksADay(vocabDone: true, mathDone: true), 4)
    }

    func testAConversationIsHadOnceAndOneADayWithEach() {
        var state = house()
        state.apply(.huzz(.talk(girl: "wren", talk: "t0", told: nil, learned: "Reads.", points: 14, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("wren").points, 14)
        XCTAssertEqual(state.hearts.bond("wren").talks, ["t0"])
        XCTAssertEqual(state.hearts.bond("wren").learned, ["Reads."])
        XCTAssertEqual(state.hearts.bond("wren").met, day)
        // Again (the same thing, come from another device): nothing.
        state.apply(.huzz(.talk(girl: "wren", talk: "t0", told: nil, learned: "Reads.", points: 14, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("wren").points, 14)
        // Another with her the same day: no.
        state.apply(.huzz(.talk(girl: "wren", talk: "t1", told: nil, learned: nil, points: 14, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("wren").talks, ["t0"])
        // The next day: yes. And something he tells her is kept.
        state.apply(.huzz(.talk(girl: "wren", talk: nil, told: ["pets", "cats"], learned: nil, points: 6, taken: false, day: "2026-12-02")))
        XCTAssertEqual(state.hearts.bond("wren").told, ["pets": "cats"])
        XCTAssertEqual(state.hearts.bond("wren").points, 20)
        XCTAssertEqual(state.hearts.talks(on: day), 1)
        // None of it's kept with the house's own things done once, which only remembers so many.
        XCTAssertFalse(state.done.contains { $0.hasPrefix("hz:") || $0.hasPrefix("t:") })
        // And only the last few days' are kept at all.
        for n in 3...9 { state.apply(.huzz(.said(girl: "coco", word: "w\(n)", right: true, second: true, points: 1, taken: false, day: "2026-12-0\(n)"))) }
        XCTAssertLessThanOrEqual(state.hearts.daily.count, 4)
        XCTAssertTrue(state.hearts.did(HuzzRules.worded("coco"), on: "2026-12-09"))
        // The day's second word is its own thing, once a day.
        state.apply(.huzz(.said(girl: "wren", word: "candid", right: true, second: true, points: 10, taken: false, day: day)))
        state.apply(.huzz(.said(girl: "wren", word: "candid", right: true, second: true, points: 10, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("wren").points, 30)
        // Points never go below nothing.
        state.apply(.huzz(.talk(girl: "bex", talk: "t0", told: nil, learned: nil, points: -6, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("bex").points, 0)
    }

    func testAPresentIsPaidForOnceADayAndWhatSheMadeOfItIsKept() {
        var state = house()
        let coins = state.coins
        state.apply(.huzz(.gift(girl: "marina", gift: "surfwax", taste: 2, points: 30, coins: 35, pocket: nil, taken: false, day: day)))
        XCTAssertEqual(state.coins, coins - 35)
        XCTAssertEqual(state.hearts.bond("marina").gifts, ["surfwax": 2])
        XCTAssertEqual(state.hearts.bond("marina").lastGift, "surfwax")
        // A second the same day: not taken, not paid for.
        state.apply(.huzz(.gift(girl: "marina", gift: "kite", taste: 2, points: 30, coins: 70, pocket: nil, taken: false, day: day)))
        XCTAssertEqual(state.coins, coins - 35)
        XCTAssertEqual(state.hearts.bond("marina").points, 30)
        // Out of his pockets: it has to be there.
        state.apply(.huzz(.gift(girl: "juniper", gift: "bouquet", taste: 2, points: 30, coins: 0, pocket: "bouquet", taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("juniper").points, 0)
        state.pocket("bouquet", by: 1)
        state.apply(.huzz(.gift(girl: "juniper", gift: "bouquet", taste: 2, points: 30, coins: 0, pocket: "bouquet", taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("juniper").points, 30)
        XCTAssertEqual(state.carrying("bouquet"), 0)
        // With no coins: nothing given.
        var poor = HouseState()
        poor.apply(.huzz(.gift(girl: "marina", gift: "kite", taste: 2, points: 30, coins: 70, pocket: nil, taken: false, day: day)))
        XCTAssertEqual(poor.hearts.bond("marina").points, 0)
        XCTAssertFalse(poor.hearts.did(HuzzRules.gave("marina"), on: day))
    }

    func testTheBigConversationsHoldThePointsUntilTheyreHad() {
        var state = house()
        heard(&state, "coco", 10)
        heard(&state, "luna", 10)
        state.apply(.huzz(.favour(girl: "coco", points: 700, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("coco").points, 499, "held at four hearts until the one at four's been had")
        state.apply(.huzz(.talk(girl: "coco", talk: "e4", told: nil, learned: nil, points: 28, taken: false, day: day)))
        XCTAssertEqual(state.hearts.bond("coco").points, 527)
        state.apply(.huzz(.favour(girl: "coco", points: 700, taken: false, day: "2026-12-02")))
        XCTAssertEqual(state.hearts.bond("coco").points, 899)
        state.apply(.huzz(.talk(girl: "coco", talk: "e8", told: nil, learned: nil, points: 28, taken: false, day: "2026-12-02")))
        state.apply(.huzz(.favour(girl: "coco", points: 700, taken: false, day: "2026-12-03")))
        XCTAssertEqual(state.hearts.bond("coco").points, HuzzRules.top)
        // A girl who's going steady with his brother is a friend, and no more.
        state.apply(.huzz(.favour(girl: "luna", points: 900, taken: true, day: "2026-12-04")))
        XCTAssertLessThanOrEqual(state.hearts.bond("luna").points, HuzzRules.friendsOnly)
    }

    /// Everything it takes to be asked: eight hearts, her big conversations had, three outings.
    private func courted(_ girl: String) -> HouseState {
        var state = house()
        heard(&state, girl, 10)
        for (n, talk) in ["e4", "e8"].enumerated() { state.apply(.huzz(.talk(girl: girl, talk: talk, told: nil, learned: nil, points: 0, taken: false, day: "2026-11-0\(n + 1)"))) }
        for n in 1...3 { state.apply(.huzz(.date(girl: girl, place: "pier", points: 30, coins: 0, taken: false, day: "2026-11-1\(n)"))) }
        state.apply(.huzz(.favour(girl: girl, points: 760, taken: false, day: "2026-11-20")))
        return state
    }

    func testGoingSteadyDinnerAndMovingIn() {
        var state = courted("zadie")
        XCTAssertEqual(state.hearts.bond("zadie").points, 850)
        XCTAssertEqual(state.hearts.stage("zadie"), .crush)
        XCTAssertNil(state.hearts.steadyTrouble("zadie", taken: false, today: day))
        XCTAssertNotNil(state.hearts.steadyTrouble("zadie", taken: true, today: day))
        XCTAssertNotNil(state.hearts.steadyTrouble("bex", taken: false, today: day))
        let coins = state.coins
        state.apply(.huzz(.steady(girl: "zadie", coins: HuzzRules.bracelet, day: day)))
        XCTAssertEqual(state.hearts.steady, "zadie")
        XCTAssertEqual(state.coins, coins - HuzzRules.bracelet)
        XCTAssertEqual(state.hearts.stage("zadie"), .steady)
        // Asked again (from the other device): once.
        state.apply(.huzz(.steady(girl: "zadie", coins: HuzzRules.bracelet, day: day)))
        XCTAssertEqual(state.coins, coins - HuzzRules.bracelet)
        // One girlfriend: nobody else can be asked, and they stop at good friends.
        XCTAssertNotNil(state.hearts.steadyTrouble("marina", taken: false, today: day))
        XCTAssertLessThan(state.hearts.ceiling("marina", taken: false), 800)
        XCTAssertEqual(state.hearts.ceiling("zadie", taken: false), HuzzRules.top)
        // Dinner's after a couple of days; moving in after five, at ten hearts, once she's met them.
        XCTAssertNotNil(state.hearts.dinnerTrouble(today: day))
        XCTAssertNil(state.hearts.dinnerTrouble(today: "2026-12-03"))
        XCTAssertNotNil(state.hearts.moveTrouble(rooms: 5, today: "2026-12-10"))
        state.apply(.huzz(.dinner(points: 48)))
        state.apply(.huzz(.dinner(points: 48)))
        XCTAssertEqual(state.hearts.bond("zadie").points, 898)
        XCTAssertNotNil(state.hearts.moveTrouble(rooms: 5, today: "2026-12-10"), "ten hearts first")
        state.apply(.huzz(.favour(girl: "zadie", points: 200, taken: false, day: "2026-12-05")))
        XCTAssertNotNil(state.hearts.moveTrouble(rooms: 5, today: "2026-12-03"), "five days first")
        XCTAssertNotNil(state.hearts.moveTrouble(rooms: 1, today: "2026-12-10"), "a house of three rooms")
        XCTAssertNil(state.hearts.moveTrouble(rooms: 3, today: "2026-12-10"))
        state.apply(.huzz(.move(coins: HuzzRules.van, day: "2026-12-10")))
        XCTAssertTrue(state.hearts.home)
        XCTAssertEqual(state.hearts.stage("zadie"), .home)
        XCTAssertEqual(state.coins, coins - HuzzRules.bracelet - HuzzRules.van)
        XCTAssertEqual(state.hearts.daysSteady("2026-12-10"), 9)
        // Parting: she's a friend again, back at the Huzz House, and nobody's asked for a few days.
        state.apply(.huzz(.part(day: "2026-12-20")))
        XCTAssertNil(state.hearts.steady)
        XCTAssertFalse(state.hearts.home)
        XCTAssertEqual(state.hearts.bond("zadie").points, HuzzRules.friendsOnly)
        XCTAssertNotNil(state.hearts.steadyTrouble("zadie", taken: false, today: "2026-12-21"))
    }

    func testItCantBeRushed() {
        var state = house()
        // Nobody's asked at no hearts, whatever's in the purse.
        state.apply(.huzz(.steady(girl: "priya", coins: HuzzRules.bracelet, day: day)))
        XCTAssertNil(state.hearts.steady)
        XCTAssertEqual(state.coins, house().coins)
        // Nor moved in without a girlfriend, or before dinner.
        state.apply(.huzz(.move(coins: HuzzRules.van, day: day)))
        XCTAssertFalse(state.hearts.home)
        var steady = courted("priya")
        steady.apply(.huzz(.steady(girl: "priya", coins: HuzzRules.bracelet, day: day)))
        steady.apply(.huzz(.move(coins: HuzzRules.van, day: day)))
        XCTAssertFalse(steady.hearts.home)
        // One outing a day.
        var out = house()
        out.apply(.huzz(.date(girl: "luna", place: "pier", points: 30, coins: 0, taken: false, day: day)))
        out.apply(.huzz(.date(girl: "wren", place: "pier", points: 30, coins: 0, taken: false, day: day)))
        XCTAssertEqual(out.hearts.bond("luna").dates, 1)
        XCTAssertEqual(out.hearts.bond("wren").dates, 0)
    }

    func testNotesArriveOnceAndAreKept() {
        var state = house()
        let note = HuzzMail(id: "g:wren:\(day)", from: "wren", text: "Thank you.", day: "2026-12-02")
        state.apply(.huzz(.mail(note)))
        state.apply(.huzz(.mail(note)))
        XCTAssertEqual(state.hearts.mail.count, 1)
        state.apply(.huzz(.read(note.id)))
        XCTAssertTrue(state.hearts.mail[0].read)
        XCTAssertEqual(HuzzDesk.dayAfter("2026-12-31"), "2027-01-01")
    }

    func testItsKeptWithTheHouseAndSurvivesAnOlderBuild() throws {
        var state = courted("coco")
        state.apply(.huzz(.steady(girl: "coco", coins: HuzzRules.bracelet, day: day)))
        state.apply(.huzz(.mail(HuzzMail(id: "n", from: "coco", text: "x", day: day))))
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(HouseState.self, from: data)
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.hearts.steady, "coco")
        // The log of what was done reads back as it was written.
        let ops: [HouseOp] = [.huzz(.gift(girl: "coco", gift: "find:starfish", taste: 2, points: 30, coins: 0, pocket: "find:starfish", taken: false, day: day)),
                              .huzz(.talk(girl: "coco", talk: nil, told: ["food", "pizza"], learned: nil, points: 6, taken: false, day: day)), .huzz(.dinner(points: 20)), .huzz(.welcome),
                              .huzz(.said(girl: "coco", word: "keen", right: false, second: true, points: -6, taken: false, day: day))]
        XCTAssertEqual(try JSONDecoder().decode([HouseOp].self, from: JSONEncoder().encode(ops)), ops)
        // A copy from a phone on a build from before the Huzz House has none of it: it's kept from here.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["huzz"] = nil
        var old = try JSONDecoder().decode(HouseState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.huzz)
        old.keepHuzz(from: state)
        XCTAssertEqual(old.hearts, state.hearts)
        // A house that's never been out there says nothing of it, and is the same house as before.
        XCTAssertNil(HouseState().huzz)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(HouseState()), as: UTF8.self).contains("huzz"))
    }

    func testWhatWasDoneOnTwoDevicesIsPutTogether() {
        // On the phone: a talk with Wren. On the Mac, the same day: a present for her, and a talk with Bex.
        var phone = house()
        phone.apply(.huzz(.talk(girl: "wren", talk: "t0", told: nil, learned: nil, points: 14, taken: false, day: day)))
        let mac: [HouseOp] = [.huzz(.gift(girl: "wren", gift: "poems", taste: 2, points: 30, coins: 80, pocket: nil, taken: false, day: day)),
                              .huzz(.talk(girl: "bex", talk: "t0", told: nil, learned: nil, points: 14, taken: false, day: day)),
                              .huzz(.talk(girl: "wren", talk: "t0", told: nil, learned: nil, points: 14, taken: false, day: day))]
        var merged = phone
        for op in mac { merged.apply(op) }
        XCTAssertEqual(merged.hearts.bond("wren").points, 44, "the talk once, and the present")
        XCTAssertEqual(merged.hearts.bond("bex").points, 14)
        XCTAssertEqual(merged.coins, house().coins - 80)
        XCTAssertEqual(merged.hearts.talks(on: day), 2)
    }

    // MARK: Out there, in the town

    /// The store opened for a made-up kid with a brother on the street, and somebody walking about.
    private func walking(theirs: HouseState = HouseState(), hour: Int = 15) -> (walk: HouseWalkabout, stage: HouseStage, me: String) {
        let store = HouseStore.shared
        store.open(for: UUID(), name: "Oscar")
        let me = store.owner!.uuidString.lowercased()
        store.demo(coins: 5_000, gems: 20, street: [HouseNeighbour(kid: "brother", name: "Sebastian", me: false, state: theirs, look: .sebastian)],
                   town: HouseWalkabout.demoTown(me: me, brother: "brother"))
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: me, name: "Oscar", mine: true, state: store.state, look: .oscar),
                    HouseShown(kid: "brother", name: "Sebastian", mine: false, state: theirs, look: .sebastian)])
        let walk = HouseWalkabout(stage: stage)
        walk.begin(playing: true, grown: false)
        walk.vocabDone = true
        walk.mathDone = true
        walk.vocab = [
            HuzzWord(word: "swift", meaning: "moving very fast", example: "The swift rabbit darted into the bushes.", right: "fast",
                     wrong: [.init(text: "slow", why: "Slow is the opposite of swift."), .init(text: "strong", why: nil), .init(text: "active", why: nil)]),
            HuzzWord(word: "keen", meaning: "very eager or interested", example: "Maya is keen to join the chess club.", right: "eager",
                     wrong: [.init(text: "bored", why: "Bored is the opposite of keen."), .init(text: "clean", why: "Clean rhymes with keen, but it means not dirty.")]),
            HuzzWord(word: "candid", meaning: "Honest and direct."),
        ]
        HuzzDesk.forced = hour
        walk.refresh()
        return (walk, stage, me)
    }

    override func tearDown() {
        HuzzDesk.forced = nil
        super.tearDown()
    }

    func testEveryonesOutInTheAfternoonAndCanBeSpokenTo() {
        let (walk, stage, _) = walking()
        XCTAssertEqual(stage.huzz.out.count, 9, "Nana and the eight of them")
        for girl in HuzzHouse.girls { XCTAssertTrue(stage.usable.contains { $0.id == "huzz:\(girl.id)" && $0.label == "Talk to \(girl.name)" }, girl.id) }
        XCTAssertTrue(stage.usable.contains { $0.id == "huzz:nana" })
        // At night there's a door to knock at, and two of them still up.
        HuzzDesk.forced = 23
        walk.refresh()
        // (And Nana, sat up indoors in her chair by the door.)
        XCTAssertEqual(stage.huzz.out, ["luna", "nana", "zadie"])
        XCTAssertTrue(stage.usable.contains { $0.id == "huzz:knock" && $0.label == "Talk to Nana Huzz" })
        XCTAssertTrue(HouseBay.block.holds(HuzzHouse.spots["chair"]!.at))
        XCTAssertFalse(stage.usable.contains { $0.id == "huzz:nana" })
        walk.huzz.use("knock")
        XCTAssertEqual(walk.said?.who, "Nana Huzz")
    }

    func testMeetingTalkingAndBeingRemembered() throws {
        let (walk, _, _) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        desk.use("nana")
        XCTAssertEqual(desk.card?.who, "nana")
        XCTAssertEqual(desk.card?.replies.count, 1)
        desk.reply(0)
        XCTAssertTrue(house.state.hearts.welcomed)
        desk.use("juniper")
        XCTAssertEqual(walk.sheet, .huzz("juniper"))
        XCTAssertEqual(desk.card?.text, HuzzScript.voice("juniper")?.hello)
        XCTAssertEqual(house.state.hearts.bond("juniper").met, MathStore.day())
        XCTAssertEqual(desk.talksLeft, 4)
        XCTAssertEqual(desk.talkKind("juniper"), "say")
        // A talk starts with her saying something that has one of his words in it. Three replies, the same but for
        // what they take the word to mean: one right.
        desk.talk()
        let asked = try XCTUnwrap(walk.vocab.first { (desk.card?.note ?? "").contains("\u{201C}\($0.word)\u{201D}") })
        XCTAssertTrue(desk.card?.text.contains(asked.example ?? asked.word) ?? false)
        let replies = try XCTUnwrap(desk.card?.replies)
        XCTAssertEqual(replies.count, 3)
        XCTAssertEqual(replies.filter { $0.text.contains(asked.right) }.count, 1)
        XCTAssertEqual(Set(replies.map { $0.text.replacingOccurrences(of: asked.right, with: "") }).count, 3, "the wrong ones take it for something else")
        desk.reply(try XCTUnwrap(replies.first { $0.text.contains(asked.right) }).id)
        XCTAssertEqual(desk.card?.gained, HuzzRules.wordRight)
        XCTAssertTrue(HuzzScript.voice("juniper")!.got.contains(desk.card?.text ?? ""))
        XCTAssertEqual(house.state.hearts.bond("juniper").words, 1)
        XCTAssertEqual(house.state.hearts.bond("juniper").known, [asked.word])
        XCTAssertEqual(desk.talksLeft, 4, "she's still talking")
        XCTAssertEqual(desk.talkKind("juniper"), "talk")
        // Then her first conversation: three things to say. The kind one's the one she loves.
        desk.talk()
        let talk = try XCTUnwrap(HuzzScript.voice("juniper")?.talks.first)
        XCTAssertEqual(desk.card?.text, talk.line)
        XCTAssertEqual(Set(desk.card?.replies.map(\.id) ?? []), [0, 1, 2])
        desk.reply(try XCTUnwrap(talk.choices.firstIndex { $0.tone == .kind }))
        XCTAssertEqual(desk.card?.gained, HuzzRules.points(reply: .love))
        XCTAssertEqual(house.state.hearts.bond("juniper").talks, ["t0"])
        XCTAssertEqual(house.state.hearts.bond("juniper").learned.count, 1)
        XCTAssertEqual(desk.talksLeft, 3)
        // That's the talk with her for today; after it there's a second word (Vocab's done), a different one, and then
        // it's only passing the time.
        XCTAssertEqual(desk.talkKind("juniper"), "word")
        desk.talk()
        let second = try XCTUnwrap(walk.vocab.first { (desk.card?.note ?? "").contains("\u{201C}\($0.word)\u{201D}") })
        XCTAssertNotEqual(second.word, asked.word)
        XCTAssertEqual(desk.card?.replies.count, 3)
        desk.reply(try XCTUnwrap(desk.card?.replies.first { $0.text.contains(second.right) }).id)
        XCTAssertEqual(desk.card?.gained, HuzzRules.secondRight)
        XCTAssertEqual(house.state.hearts.bond("juniper").words, 2)
        XCTAssertEqual(desk.talkKind("juniper"), "chat")
        let before = house.state.hearts.bond("juniper").points
        desk.talk()
        XCTAssertEqual(house.state.hearts.bond("juniper").points, before)
        XCTAssertTrue(HuzzScript.voice("juniper")!.chatter.contains(desk.card?.text ?? ""))
    }

    func testGettingHerWordWrongPutsHerOff() throws {
        let (walk, _, _) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        desk.use("wren")
        _ = house.perform(.huzz(.favour(girl: "wren", points: 50, taken: false, day: "2026-11-01")))
        desk.talk()
        let asked = try XCTUnwrap(walk.vocab.first { (desk.card?.note ?? "").contains("\u{201C}\($0.word)\u{201D}") })
        let wrong = try XCTUnwrap(desk.card?.replies.first { !$0.text.contains(asked.right) })
        desk.reply(wrong.id)
        XCTAssertEqual(desk.card?.gained, HuzzRules.wordWrong)
        XCTAssertEqual(house.state.hearts.bond("wren").points, 50 + HuzzRules.wordWrong)
        XCTAssertEqual(house.state.hearts.bond("wren").words, 0)
        // She says why it's wrong, or what the word does mean.
        XCTAssertTrue(desk.card?.text.contains("opposite") == true || desk.card?.text.contains("means") == true, desk.card?.text ?? "")
        // And that was the talk with her for today: none of her own conversations, though the day has talks left.
        XCTAssertEqual(desk.talksLeft, 3)
        XCTAssertFalse(desk.canTalk("wren"))
        XCTAssertNotEqual(desk.talkKind("wren"), "say")
        XCTAssertEqual(house.state.hearts.bond("wren").talks, [])
    }

    func testEveryWordHasASceneThatsAConversation() {
        let all = HuzzScenes.all
        XCTAssertEqual(all.count, 1000, "five hundred words a level, a scene each")
        let girls = Set(HuzzHouse.girls.map(\.id))
        for (id, scene) in all {
            XCTAssertTrue(id.hasPrefix("w:"), id)
            XCTAssertEqual(scene.id, id)
            // Three different things to say back: one right, and two that take the word for two different things.
            let says = [scene.right.say] + scene.wrong.map(\.say)
            XCTAssertEqual(Set(says).count, 3, id)
            XCTAssertNil(scene.right.took, id)
            XCTAssertEqual(Set(scene.wrong.compactMap(\.took)).count, 2, id)
            for text in [scene.line, scene.right.back] + says + scene.wrong.map(\.back) {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespaces).isEmpty || text.contains("{") || text.contains("}"), id)
            }
            // Nobody's asked what anything means, and nobody says.
            XCTAssertFalse(scene.line.lowercased().contains("what does") && scene.line.lowercased().contains("mean"), id)
            // Whoever's named in it doesn't say it; that leaves most of them who can.
            XCTAssertTrue(Set(scene.about).isSubset(of: girls), "\(id): \(scene.about)")
            XCTAssertGreaterThanOrEqual(girls.filter { scene.said(by: $0) }.count, 6, id)
            for girl in scene.about { XCTAssertNil(HuzzScenes.scene(for: id, said: girl)) }
        }
    }

    func testATalkOpensWithHerScene() throws {
        let (walk, _, _) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        // A word of his there's a scene for that Priya can say.
        let scene = try XCTUnwrap(HuzzScenes.all.values.sorted { $0.id < $1.id }.first { $0.said(by: "priya") })
        var word = HuzzWord(word: String(scene.id.dropFirst(2)), meaning: "What it means.")
        word.id = scene.id
        walk.vocab = [word]
        desk.use("priya")
        desk.talk()
        // She says her line, as it's written: nothing about which word, and nothing about what it means.
        XCTAssertEqual(desk.card?.text, scene.line)
        XCTAssertNil(desk.card?.note)
        XCTAssertEqual(Set(desk.card?.replies.map(\.text) ?? []), Set([scene.right.say] + scene.wrong.map(\.say)))
        // The one that shows he understood: she answers it, and goes on talking.
        desk.reply(try XCTUnwrap(desk.card?.replies.first { $0.text == scene.right.say }).id)
        XCTAssertEqual(desk.card?.text, scene.right.back)
        XCTAssertEqual(desk.card?.gained, HuzzRules.wordRight)
        XCTAssertEqual(house.state.hearts.bond("priya").known, [word.word])
        XCTAssertEqual(desk.talkKind("priya"), "talk")
        // With Wren, one of the others: what she says to it, and that's the talk for the day.
        guard let other = HuzzScenes.all.values.sorted(by: { $0.id < $1.id }).first(where: { $0.said(by: "wren") }) else { return }
        var second = HuzzWord(word: String(other.id.dropFirst(2)), meaning: "What it means.")
        second.id = other.id
        walk.vocab = [second]
        desk.use("wren")
        desk.talk()
        XCTAssertEqual(desk.card?.text, other.line)
        desk.reply(try XCTUnwrap(desk.card?.replies.first { $0.text == other.wrong[0].say }).id)
        XCTAssertTrue(desk.card?.text.contains(other.wrong[0].back) ?? false, desk.card?.text ?? "")
        XCTAssertEqual(house.state.hearts.bond("wren").points, 0, "nothing to lose yet")
        XCTAssertEqual(house.state.hearts.bond("wren").words, 0)
        XCTAssertFalse(desk.canTalk("wren"))
    }

    func testAPresentSheLovesBringsANoteTheNextDay() throws {
        let (walk, stage, _) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        desk.use("bex")
        let coins = house.coins
        let offers = desk.offers("bex")
        XCTAssertTrue(offers.contains { $0.gift.id == "whoopee" && $0.trouble == nil })
        XCTAssertNotNil(offers.first { $0.gift.id == "roses" }?.trouble, "roses are for somebody who likes him back")
        desk.give(try XCTUnwrap(HuzzHouse.gift("whoopee")))
        XCTAssertEqual(desk.card?.gained, HuzzRules.points(gift: .love, again: false, birthday: HuzzHouse.birthday(HuzzHouse.girl("bex")!, on: MathStore.day())))
        XCTAssertEqual(house.coins, coins - 25)
        XCTAssertEqual(desk.offers("bex").first { $0.gift.id == "whoopee" }?.known, .love)
        XCTAssertNotNil(desk.offers("bex").first { $0.gift.id == "duck" }?.trouble, "one present a day")
        // Her note's for tomorrow: not at the door today.
        let mail = try XCTUnwrap(house.state.hearts.mail.first)
        XCTAssertEqual(mail.day, HuzzDesk.dayAfter(MathStore.day()))
        XCTAssertTrue(mail.text.contains("whoopee cushion"))
        walk.refresh()
        XCTAssertFalse(stage.usable.contains { $0.id.hasPrefix("huzz:mail:") })
    }

    func testAnOutingTakesThreeHeartsAndSomePractice() throws {
        let (walk, _, _) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        desk.use("marina")
        XCTAssertNotNil(desk.outingTrouble("marina"))
        _ = house.perform(.huzz(.favour(girl: "marina", points: 320, taken: false, day: "2026-11-01")))
        XCTAssertNotNil(desk.outingTrouble("marina"), "no hearts without words she's heard him get right")
        for n in 1...4 { _ = house.perform(.huzz(.said(girl: "marina", word: "w\(n)", right: true, second: false, points: 0, taken: false, day: "2026-10-0\(n)"))) }
        _ = house.perform(.huzz(.favour(girl: "marina", points: 320, taken: false, day: "2026-11-02")))
        XCTAssertNil(desk.outingTrouble("marina"))
        walk.vocabDone = false
        walk.mathDone = false
        XCTAssertNotNil(desk.outingTrouble("marina"), "Nana's rule: practice first")
        walk.mathDone = true
        XCTAssertNil(desk.outingTrouble("marina"))
        // The bandstand isn't built, in the demo's town; the net's always there.
        let outings = desk.outings("marina")
        XCTAssertNotNil(outings.first { $0.place.id == "bandstand" }?.trouble)
        XCTAssertNil(outings.first { $0.place.id == "volleyball" }?.trouble)
        let place = try XCTUnwrap(HuzzHouse.place("volleyball"))
        desk.go(place)
        XCTAssertEqual(desk.card?.replies.count, 3)
        XCTAssertEqual(desk.card?.title, place.name)
        let before = house.state.hearts.bond("marina").points
        desk.reply(try XCTUnwrap(place.choices.firstIndex { $0.tone == .bold }))
        XCTAssertEqual(house.state.hearts.bond("marina").points - before, HuzzRules.points(date: .love, moment: .love, rightTime: false, practised: false))
        XCTAssertEqual(house.state.hearts.bond("marina").dates, 1)
        XCTAssertNotNil(desk.outingTrouble("marina"), "one a day")
        XCTAssertEqual(desk.outings("marina").first { $0.place.id == "volleyball" }?.known, .love)
    }

    func testHisBrothersGirlfriendIsOnlyAFriendAndLivesAtHis() {
        var theirs = courted("luna")
        theirs.apply(.huzz(.steady(girl: "luna", coins: HuzzRules.bracelet, day: "2026-11-21")))
        theirs.apply(.huzz(.dinner(points: 0)))
        theirs.apply(.huzz(.favour(girl: "luna", points: 300, taken: false, day: "2026-11-25")))
        theirs.apply(.huzz(.move(coins: HuzzRules.van, day: "2026-11-28")))
        XCTAssertTrue(theirs.hearts.home)
        let (walk, stage, _) = walking(theirs: theirs)
        let desk = walk.huzz
        XCTAssertEqual(desk.taken("luna"), "Sebastian")
        XCTAssertNil(desk.taken("wren"))
        // She's not at the Huzz House: she's at his brother's, to say hello to.
        XCTAssertFalse(stage.huzz.out.contains("luna"))
        XCTAssertTrue(stage.usable.contains { $0.id == "huzz:luna" && $0.label == "Say hello to Luna" })
        XCTAssertEqual(desk.partner(of: theirs.huzz)?.id, "luna")
        XCTAssertNotNil(desk.steadyTrouble("luna"))
        XCTAssertEqual(desk.whereabouts(HuzzHouse.girl("luna")!), "Lives at Sebastian's")
    }

    func testSomethingLostIsFoundAndBroughtBack() throws {
        let (walk, stage, me) = walking()
        let desk = walk.huzz, house = HouseStore.shared
        let today = MathStore.day()
        guard let girl = HuzzHouse.loser(for: me, day: today) else { return }
        // Nobody he's never met has lost anything he'd know about.
        XCTAssertNil(desk.lost)
        _ = house.perform(.huzz(.meet(girl: girl.id, day: today)))
        walk.refresh()
        XCTAssertEqual(desk.lost?.girl.id, girl.id)
        XCTAssertTrue(stage.usable.contains { $0.id == "huzz:lost" })
        desk.use("lost")
        XCTAssertEqual(desk.lost?.found, true)
        XCTAssertFalse(stage.usable.contains { $0.id == "huzz:lost" })
        desk.use(girl.id)
        desk.giveBack()
        XCTAssertEqual(desk.card?.gained, HuzzRules.favour)
        XCTAssertNil(desk.lost)
    }

    func testMomAndDadAreMadeWelcomeAndWinNoHearts() {
        let store = HouseStore.shared
        store.open(for: UUID(), name: "Dad")
        let stage = HouseStage()
        let walk = HouseWalkabout(stage: stage)
        walk.begin(playing: true, grown: true)
        HuzzDesk.forced = 15
        walk.refresh()
        walk.huzz.use("coco")
        XCTAssertEqual(walk.huzz.card?.text, HuzzScript.voice("coco")?.parent)
        walk.huzz.talk()
        XCTAssertEqual(walk.huzz.card?.text, HuzzScript.voice("coco")?.parent)
        XCTAssertNil(store.state.huzz)
        walk.huzz.use("nana")
        XCTAssertTrue(walk.huzz.card?.text.hasPrefix(HuzzScript.nanaParent) ?? false)
    }
}

/// Somewhere on the beach that something could lie: on the sand, out of the water, clear of what stands there.
private enum HuzzBayCheck {
    static func open(_ p: SIMD2<Float>) -> Bool {
        HouseBay.sandy(p) && HouseBay.depth(p) < -1 && !HouseBay.ground.boxes.contains { $0.holds(p, by: 0.5) }
            && !HouseBay.ground.posts.contains { simd_distance($0.at, p) < $0.radius + 0.5 }
    }
}
