import simd
import XCTest
@testable import Tuttles

/// Everybody in the town talking (HouseChats.swift): the neighbours' menus and the word each puts to a kid once a day
/// for what they give, Sir Reginald's three in a row, the people out walking stopped for a chat, the odd things going
/// on, and the pets' thoughts.
@MainActor
final class HouseChatsTests: XCTestCase {
    private let brother = "brother"

    private let words = [
        HuzzWord(word: "swift", meaning: "Moving very fast.", right: "fast", wrong: [.init(text: "slow", why: nil), .init(text: "angry", why: nil)]),
        HuzzWord(word: "vast", meaning: "Very large.", right: "huge", wrong: [.init(text: "tiny", why: nil), .init(text: "wet", why: nil)]),
        HuzzWord(word: "timid", meaning: "Shy and easily frightened.", right: "shy", wrong: [.init(text: "brave", why: nil), .init(text: "loud", why: nil)]),
        HuzzWord(word: "frugal", meaning: "Careful with money.", right: "thrifty", wrong: [.init(text: "wasteful", why: nil), .init(text: "tall", why: nil)]),
    ]

    private func walkabout(grown: Bool = false) -> HouseWalkabout {
        let house = HouseStore.shared
        house.open(for: UUID(), name: "Oscar")
        let me = house.owner!.uuidString.lowercased()
        house.demo(coins: 500, gems: 2, street: [HouseNeighbour(kid: brother, name: "Sebastian", me: false, state: HouseState(), look: .sebastian)],
                   town: HouseWalkabout.demoTown(me: me, brother: brother))
        let stage = HouseStage()
        stage.setAspect(1.6)
        stage.show([HouseShown(kid: me, name: "Oscar", mine: true, state: house.state, look: .oscar),
                    HouseShown(kid: brother, name: "Sebastian", mine: false, state: HouseState(), look: .sebastian)])
        let walkabout = HouseWalkabout(stage: stage)
        walkabout.begin(playing: true, grown: grown)
        walkabout.vocab = words
        walkabout.words = words.map { HouseNeighbours.Word(word: $0.word, meaning: $0.meaning, example: nil) }
        return walkabout
    }

    private func pump(_ stage: HouseStage, _ seconds: Float) {
        for _ in 0..<max(1, Int(seconds * 60)) { stage.tick(1.0 / 60) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }

    private func use(_ walkabout: HouseWalkabout, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        walkabout.refresh()
        guard let target = walkabout.stage.usable.first(where: { $0.id == id }) else { return XCTFail("nothing called \(id)", file: file, line: line) }
        walkabout.stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.5, 0.5))
        pump(walkabout.stage, 0.1)
        XCTAssertEqual(walkabout.stage.within?.id, id, file: file, line: line)
        walkabout.use()
    }

    /// Pick the reply that says `text`.
    @discardableResult
    private func pick(_ walkabout: HouseWalkabout, _ text: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        guard let n = walkabout.said?.replies.firstIndex(of: text) else {
            XCTFail("no reply \(text): \(walkabout.said?.replies ?? [])", file: file, line: line)
            return false
        }
        return walkabout.answer(n)
    }

    /// Answer the word being asked, right or wrong.
    private func answerWord(_ walkabout: HouseWalkabout, right: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let text = walkabout.said?.text ?? ""
        guard let word = words.first(where: { text.contains("\u{201C}\($0.word)") || text.contains("\u{2018}\($0.word.capitalizedFirst)") }) else {
            return XCTFail("no word asked in: \(text)", file: file, line: line)
        }
        let replies = walkabout.said?.replies ?? []
        XCTAssertEqual(replies.count, 3, file: file, line: line)
        let good = "It means \(word.right)."
        XCTAssertTrue(replies.contains(good), "\(replies)", file: file, line: line)
        let n = right ? replies.firstIndex(of: good)! : replies.firstIndex { $0 != good }!
        XCTAssertTrue(walkabout.answer(n), file: file, line: line)
    }

    func testEveryoneInTownHasSomethingToSay() {
        for resident in HouseNeighbours.residents {
            let script = HouseChats.neighbour(resident.id)
            XCTAssertNotNil(script, resident.id)
            guard let script else { continue }
            XCTAssertFalse(script.hello.isEmpty || script.about.isEmpty, resident.id)
            let asker = script.asker(resident)
            XCTAssertEqual(asker.ask.count, max(asker.ask.count, asker.rounds))
            for template in asker.ask { XCTAssertTrue(template.contains("{word}") || template.contains("{Word}"), template) }
            for template in asker.wrong { XCTAssertTrue(template.contains("{meaning}"), template) }
        }
        // Each a gift of their own kind, near enough: not everybody pays coins.
        let gifts = HouseNeighbours.residents.compactMap { r in HouseChats.neighbour(r.id).map { $0.asker(r).gift } }
        XCTAssertTrue(gifts.contains(.gem) && gifts.contains(.treat) && gifts.contains(.seeds) && gifts.contains(.find))
        // A name and something to talk about for every one of the people out walking.
        XCTAssertEqual(HouseChats.walkers.count, 8)
        XCTAssertEqual(Set(HouseChats.walkers.map(\.name)).count, 8)
        for walker in HouseChats.walkers { XCTAssertGreaterThanOrEqual(walker.topics.count + (walker.asker == nil ? 0 : 1), 3, walker.name) }
        for scene in HouseBustle.Scene.allCases { XCTAssertGreaterThanOrEqual(HouseChats.odd(scene).replies.count, 2, scene.rawValue) }
        XCTAssertNotEqual(HouseChats.thought("Charlie", turn: 0), HouseChats.thought("Pippy", turn: 0))
    }

    func testANeighbourAsksAWordOnceADayAndPaysForItRight() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        use(walkabout, "talk:pim")
        XCTAssertEqual(walkabout.said?.who, "Admiral Pim")
        XCTAssertEqual(walkabout.said?.footnote, "Get Admiral Pim's word right for 20 coins, once a day.")
        XCTAssertEqual(walkabout.said?.replies, ["Got a word for me?", "What's new?", "Tell me about you"])
        // Asked: the word, and three things it might mean.
        pick(walkabout, "Got a word for me?")
        let coins = house.coins
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.coins, coins + 20)
        XCTAssertEqual(walkabout.said?.footnote, "+20 coins")
        // That's the day's: back to the rest of what there is to say, and no more asking today.
        XCTAssertEqual(walkabout.said?.replies, ["What's new?", "Tell me about you"])
        pick(walkabout, "Tell me about you")
        XCTAssertEqual(walkabout.said?.who, "Admiral Pim")
        walkabout.said = nil
        use(walkabout, "talk:pim")
        XCTAssertFalse(walkabout.said?.replies.contains("Got a word for me?") ?? true)
        XCTAssertEqual(house.coins, coins + 20, "paid the once")
    }

    func testAWordWrongIsExplainedAndThatsItForTheDay() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        use(walkabout, "talk:ellie")
        pick(walkabout, "Got a word for me?")
        let coins = house.coins
        answerWord(walkabout, right: false)
        XCTAssertEqual(house.coins, coins)
        XCTAssertEqual(walkabout.said?.footnote, "Another word tomorrow.")
        // What it does mean, told.
        XCTAssertTrue(words.contains { walkabout.said?.text.contains($0.meaning.lowercased().dropLast()) ?? false }, walkabout.said?.text ?? "")
        XCTAssertFalse(walkabout.said?.replies.contains("Got a word for me?") ?? true)
    }

    func testEachNeighbourGivesTheirOwnThing() throws {
        let walkabout = walkabout()
        let house = HouseStore.shared
        // Dumpling: a treat for the pets.
        let treats = house.state.carrying("treat")
        use(walkabout, "talk:dumpling")
        pick(walkabout, "Got a word for me?")
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.state.carrying("treat"), treats + 1)
        // Stilts: two packets of seeds.
        let seeds = house.state.pockets.filter { $0.key.hasPrefix("seed:") }.values.reduce(0, +)
        use(walkabout, "talk:stilts")
        pick(walkabout, "Got a word for me?")
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.state.pockets.filter { $0.key.hasPrefix("seed:") }.values.reduce(0, +), seeds + 2)
        // Fennel: a find.
        let found = house.state.found.values.reduce(0, +)
        use(walkabout, "talk:fennel")
        pick(walkabout, "Got a word for me?")
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.state.found.values.reduce(0, +), found + 1)
        // Chip: coins into the project being saved for, in his name, and none out of his purse.
        let project = try XCTUnwrap(HouseProjects.all.first { (walkabout.town.projects[$0.id] ?? 0) < $0.cost })
        let had = walkabout.town.projects[project.id] ?? 0, coins = house.coins
        use(walkabout, "talk:chip")
        XCTAssertEqual(walkabout.said?.footnote, "Get Chip's word right for 25 coins towards the town's project, once a day.")
        pick(walkabout, "Got a word for me?")
        answerWord(walkabout, right: true)
        XCTAssertEqual(walkabout.town.projects[project.id] ?? 0, had + min(25, project.cost - had))
        XCTAssertEqual(house.coins, coins)
    }

    func testSirReginaldSetsThreeInARowForAGem() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        use(walkabout, "talk:reginald")
        XCTAssertEqual(walkabout.said?.footnote, "Get Sir Reginald's 3 questions right for a gem, once a day.")
        pick(walkabout, "Sit your examination")
        let gems = house.gems
        var asked: Set<String> = []
        for round in 0..<3 {
            XCTAssertEqual(walkabout.said?.footnote, "Question \(round + 1) of 3.")
            asked.insert(walkabout.said?.text ?? "")
            answerWord(walkabout, right: true)
            if round < 2 {
                XCTAssertEqual(house.gems, gems, "not until all three")
                RunLoop.main.run(until: Date().addingTimeInterval(1.7))
            }
        }
        XCTAssertEqual(asked.count, 3)
        XCTAssertEqual(house.gems, gems + 1)
        XCTAssertEqual(walkabout.said?.footnote, "+1 gem")
    }

    func testOneWrongEndsSirReginaldsExamination() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        use(walkabout, "talk:reginald")
        pick(walkabout, "Sit your examination")
        answerWord(walkabout, right: true)
        RunLoop.main.run(until: Date().addingTimeInterval(1.7))
        let gems = house.gems
        answerWord(walkabout, right: false)
        XCTAssertEqual(walkabout.said?.footnote, "Another word tomorrow.")
        XCTAssertEqual(house.gems, gems)
        XCTAssertFalse(walkabout.said?.replies.contains("Sit your examination") ?? true)
    }

    func testTheGrownUpsHearTheWordButArentAsked() {
        let walkabout = walkabout(grown: true)
        use(walkabout, "talk:fennel")
        XCTAssertNil(walkabout.said?.footnote)
        XCTAssertEqual(walkabout.said?.replies.first, "What's the word today?")
        pick(walkabout, "What's the word today?")
        XCTAssertTrue(walkabout.said?.footnote?.contains(":") ?? false, "the word and what it means")
    }

    func testTheGnomesWantAWordForAGem() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        walkabout.forcedScene = .gnomes
        use(walkabout, "odd:gnomes")
        XCTAssertEqual(walkabout.said?.who, "Gnomes")
        XCTAssertEqual(walkabout.said?.replies.first, "Ask what they want")
        pick(walkabout, "Say hello")
        XCTAssertTrue(walkabout.said?.text.contains("Hello") ?? false)
        pick(walkabout, "Ask what they want")
        let gems = house.gems
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.gems, gems + 1)
        walkabout.said = nil
        use(walkabout, "odd:gnomes")
        XCTAssertFalse(walkabout.said?.replies.contains("Ask what they want") ?? true, "once a day")
        // Something else going on is talked to as well.
        walkabout.forcedScene = .sofa
        use(walkabout, "odd:sofa")
        pick(walkabout, "Which house is it for?")
        XCTAssertTrue(walkabout.said?.text.contains("Number nine") ?? false)
    }

    func testPeopleOutWalkingStopForAChat() throws {
        let walkabout = walkabout()
        let stage = walkabout.stage
        stage.bustle.start()
        walkabout.refresh()
        pump(stage, 0.5)
        let first = try XCTUnwrap(stage.bustle.about.first)
        stage.warp(to: first.at + SIMD2(0.6, 0.6))
        pump(stage, 0.05)
        let target = try XCTUnwrap(stage.within)
        XCTAssertTrue(target.id.hasPrefix("walker:"), target.id)
        let n = try XCTUnwrap(Int(target.id.dropFirst("walker:".count)))
        XCTAssertEqual(target.label, "Talk to \(HouseChats.walkers[n].name)")
        walkabout.use()
        XCTAssertEqual(walkabout.said?.who, HouseChats.walkers[n].name)
        XCTAssertFalse(walkabout.said?.replies.isEmpty ?? true)
        // They stand still while it lasts.
        let stood = try XCTUnwrap(stage.bustle.about.first { $0.n == n }).at
        pump(stage, 2)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(stage.bustle.about.first { $0.n == n }).at, stood), 0.05)
        let topic = HouseChats.walkers[n].topics[0]
        pick(walkabout, topic.ask)
        XCTAssertEqual(walkabout.said?.text, topic.answer)
        XCTAssertFalse(walkabout.said?.replies.contains(topic.ask) ?? true, "not asked twice")
        // And once it's over, they go on their way.
        walkabout.said = nil
        pump(stage, 2)
        XCTAssertGreaterThan(simd_distance(try XCTUnwrap(stage.bustle.about.first { $0.n == n }).at, stood), 0.5)
    }

    func testTillyDuelsForAWord() {
        let walkabout = walkabout()
        let house = HouseStore.shared
        let tilly = 5
        XCTAssertEqual(HouseChats.walkers[tilly].name, "Tilly")
        walkabout.talkToWalker(tilly)
        XCTAssertEqual(walkabout.said?.replies.first, "Word duel!")
        XCTAssertEqual(walkabout.said?.footnote, "Win Tilly's word duel for 10 coins, once a day.")
        pick(walkabout, "Word duel!")
        let coins = house.coins
        answerWord(walkabout, right: true)
        XCTAssertEqual(house.coins, coins + 10)
        XCTAssertEqual(walkabout.said?.who, "Tilly")
        XCTAssertFalse(walkabout.said?.replies.contains("Word duel!") ?? true)
        walkabout.said = nil
    }
}
