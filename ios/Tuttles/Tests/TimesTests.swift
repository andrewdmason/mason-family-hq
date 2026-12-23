import XCTest
@testable import Tuttles

/// Times tables: the facts and how they're taught, when one counts as known, and what a round asks.
@MainActor
final class TimesTests: XCTestCase {
    private let day = "2026-12-23"

    func testEveryFactOnceEasiestFirst() {
        XCTAssertEqual(TimesFact.all.count, 66)
        XCTAssertEqual(Set(TimesFact.all).count, 66)
        XCTAssertEqual(TimesFact(8, 7), TimesFact(7, 8))
        XCTAssertEqual(TimesFact.all.last, TimesFact(7, 7))
        XCTAssertEqual(TimesFact.fact("7x8")?.product, 56)
    }

    /// Every trick ends on the right answer, and its dots are the fact's.
    func testEveryTrickGetsThere() {
        for fact in TimesFact.all {
            let trick = fact.trick
            let numbers = trick.text.split { !$0.isNumber }.compactMap { Int($0) }
            XCTAssertEqual(numbers.last, fact.product, "\(fact.name): \(trick.text)")
            XCTAssertEqual(TimesFact(trick.rows, trick.columns), fact)
            if let split = trick.split { XCTAssertTrue((1..<trick.rows).contains(split), fact.name) }
        }
    }

    func testWhySaysWhatWentWrong() {
        let card = TimesCard(TimesFact(7, 8), flipped: false)
        XCTAssertEqual(card.why(15), "15 is 7 + 8. This one is times: 7 groups of 8.")
        XCTAssertEqual(card.why(49), "49 is 7 × 7. That's one 7 too few.")
        XCTAssertEqual(card.why(64), "64 is 8 × 8. That's one 8 too many.")
        XCTAssertEqual(card.why(65), "Right digits, wrong way round.")
        XCTAssertNil(card.why(53))
        XCTAssertEqual(TimesCard(TimesFact(7, 8), flipped: false, form: .factor).why(9), "7 × 9 is 63, not 56.")
        // Whatever they type, what it says about it is true.
        for fact in TimesFact.all {
            for flipped in [false, true] {
                let card = TimesCard(fact, flipped: flipped)
                for typed in 0...200 where typed != fact.product {
                    guard let why = card.why(typed), why.contains("That's") else { continue }
                    let n = why.split { !$0.isNumber }.compactMap { Int($0) }
                    XCTAssertEqual(n[0], n[1] * n[2], why)
                    XCTAssertEqual(n[3], n[1], why)
                    let off = (why.contains("two") ? 2 : 1) * n[1] * (why.contains("few") ? 1 : -1)
                    XCTAssertEqual(typed + off, fact.product, why)
                }
            }
        }
    }

    /// Known takes quick answers on different days; slow isn't known, and a miss starts over.
    func testKnownTakesDifferentDays() {
        var k = TimesKnown()
        k.answered(right: true, quick: true, on: day)
        XCTAssertEqual(k.standing, .nearly)
        k.answered(right: true, quick: true, on: day)
        XCTAssertEqual(k.standing, .nearly, "once a day at most")
        k.answered(right: true, quick: false, on: "2026-12-24")
        XCTAssertEqual(k.standing, .nearly, "slow is working it out")
        XCTAssertEqual(k.due, "2026-12-25")
        k.answered(right: true, quick: true, on: "2026-12-25")
        XCTAssertEqual(k.standing, .known)
        XCTAssertEqual(k.due, "2026-12-28")
        k.answered(right: false, quick: true, on: "2026-12-26")
        k.answered(right: true, quick: true, on: "2026-12-26")
        XCTAssertEqual(k.standing, .learning)
        XCTAssertEqual(k.missed, 1)
    }

    /// Plays a round through the store, as the screen does.
    private func play(_ store: TimesStore, on date: Date, seed: UInt64, knows: (TimesFact) -> Bool) -> [(card: TimesCard, right: Bool)] {
        var round = TimesRound(day: MathStore.day(date))
        var dice = Dice(seed: seed)
        var out: [(card: TimesCard, right: Bool)] = []
        while let card = round.next(store.known, using: &dice) {
            // A fact taught this round sticks for the rest of it.
            let right = knows(card.fact) || card.isAgain
            store.answered(card, right: right, ms: 2000, at: date)
            round.answered(card, right: right)
            out.append((card, right))
            XCTAssertLessThan(out.count, 40)
        }
        return out
    }

    func testARoundTeachesThreeAndBringsThemBack() {
        for seed in UInt64(0)..<40 {
            let store = TimesStore()
            let cards = play(store, on: .now, seed: seed) { _ in false }
            let missed = cards.filter { !$0.right }.map(\.card.fact)
            XCTAssertEqual(Set(missed).count, TimesRules.teachPerRound)
            XCTAssertGreaterThanOrEqual(cards.count, TimesRules.roundSize)
            XCTAssertLessThanOrEqual(cards.count, TimesRules.roundSize + 6)
            for fact in Set(missed) { XCTAssertGreaterThanOrEqual(cards.filter { $0.card.fact == fact }.count, 3) }
        }
    }

    /// Someone who knows them all gets through them without being taught, and without repeats.
    func testKnownFactsGoByQuickly() {
        let store = TimesStore()
        var met: Set<TimesFact> = []
        for seed in UInt64(0)..<4 {
            let cards = play(store, on: .now, seed: seed) { _ in true }
            XCTAssertEqual(cards.count, TimesRules.roundSize)
            met.formUnion(cards.map(\.card.fact))
        }
        XCTAssertEqual(met.count, 66)
    }

    /// Three rounds a day, forgetting a new one now and then: every fact is known within the month.
    func testEveryFactGetsLearned() {
        let store = TimesStore()
        var dice = Dice(seed: 9)
        var times: [TimesFact: Int] = [:]
        let start = Date.now
        var learnedBy: Int?
        for d in 0..<45 {
            let date = start.addingTimeInterval(Double(d) * 86_400)
            for r in 0..<3 {
                _ = play(store, on: date, seed: UInt64(d * 10 + r)) { fact in
                    times[fact, default: 0] += 1
                    return times[fact]! > 2 + dice.int(0...2)
                }
            }
            if learnedBy == nil, TimesRules.count(store.known) >= 60 { learnedBy = d + 1 }
        }
        print("times: 60 of 66 known by day \(learnedBy ?? -1)")
        XCTAssertNotNil(learnedBy)
        XCTAssertLessThanOrEqual(learnedBy ?? 99, 40)
    }

    /// The same question never comes twice running, unless it's all that's left.
    func testNoQuestionTwiceRunning() {
        for seed in UInt64(0)..<60 {
            let store = TimesStore()
            store.openEmpty(known: DemoTimes.known(.lower))
            let cards = play(store, on: .now, seed: seed) { $0.product % 3 != 0 }.map(\.card.fact)
            for (a, b) in zip(cards.prefix(TimesRules.roundSize), cards.dropFirst().prefix(TimesRules.roundSize - 1)) { XCTAssertNotEqual(a, b, "seed \(seed)") }
        }
    }

    func testTimeAnswersAndTheOtherDevice() {
        let store = TimesStore()
        let id = UUID()
        let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let today = MathStore.day(now)
        store.begin(id, at: now)
        store.touch(at: now.addingTimeInterval(30))
        store.end(id, at: now.addingTimeInterval(30 + 600))
        XCTAssertEqual(store.ms(on: today, at: now.addingTimeInterval(700)), 30_000 + PracticeClock.idleMs)
        XCTAssertTrue(store.hasUnsent)

        store.answered(TimesCard(TimesFact(7, 8), flipped: false), right: false, ms: 900, at: now)
        store.answered(TimesCard(TimesFact(7, 8), flipped: false, isAgain: true), right: true, ms: 900, at: now)
        XCTAssertEqual(store.day(today).answered, 2)
        XCTAssertEqual(store.day(today).correct, 1)
        XCTAssertEqual(store.known["7x8"]?.stage, 1)
        // The Mac's older answer loses to this one; its newer one wins; nonsense stays out.
        store.take(["7x8": TimesKnown(stage: 4, at: 1), "2x3": TimesKnown(stage: 3, at: 5), "8x7": TimesKnown(stage: 3, at: 5)])
        XCTAssertEqual(store.known["7x8"]?.stage, 1)
        XCTAssertEqual(store.known["2x3"]?.stage, 3)
        XCTAssertNil(store.known["8x7"])
        XCTAssertTrue(store.finish(points: 900, level: 3))
        XCTAssertFalse(store.finish(points: 900, level: 2))
        XCTAssertEqual(store.top, 3)
    }

    /// Games wait for the website, and are on the top 10s meanwhile.
    func testGamesAreOnTheTopTen() {
        let store = TimesStore()
        store.openEmpty()
        XCTAssertFalse(store.hasUnsent)
        let now = Date.now
        _ = store.finish(points: 0, level: 1, at: now)
        XCTAssertFalse(store.hasUnsent)
        _ = store.finish(points: 900, level: 4, at: now.addingTimeInterval(-3 * 86_400))
        for points in 1...12 { _ = store.finish(points: points * 10, level: 1, at: now) }
        XCTAssertTrue(store.hasUnsent)
        let board = store.board(at: now)
        XCTAssertEqual(board.today.map(\.points), Array((3...12).reversed()).map { $0 * 10 })
        XCTAssertEqual(board.all.count, 10)
        XCTAssertEqual(board.all.first?.points, 900)
    }

    // MARK: The falling game

    /// Plays a game: `thinks` is how long someone takes over a fact, typing and all; nil and they don't know it.
    private func fall(start: Int, known: [String: TimesKnown], seed: UInt64, limit: Double = 900,
                      thinks: (TimesFall.Drop) -> Double?) -> (game: TimesFall, seconds: Double, events: [TimesFall.Event]) {
        var game = TimesFall(start: start), dice = Dice(seed: seed), seconds = 0.0, looking: (id: Int, since: Double)?
        var events: [TimesFall.Event] = []
        while !game.isOver, seconds < limit {
            events += game.step(0.05, known: known, day: day, using: &dice)
            seconds += 0.05
            guard !game.isOver, let low = game.lowest else { continue }
            if looking?.id != low.id { looking = (low.id, seconds) }
            if let t = thinks(low), seconds - looking!.since >= t { events += game.answer(low.card.answer) }
            XCTAssertLessThanOrEqual(game.drops.count, TimesLevels.atOnce(game.level))
            // Typing one answer never goes through another's.
            let answers = game.drops.map { String($0.card.answer) }
            for (i, a) in answers.enumerated() { for (j, b) in answers.enumerated() where i != j { XCTAssertFalse(b.hasPrefix(a), "\(a) \(b)") } }
        }
        return (game, seconds, events)
    }

    private func all(stage: Int, ms: Int) -> [String: TimesKnown] {
        Dictionary(uniqueKeysWithValues: TimesFact.all.map { ($0.id, TimesKnown(stage: stage, seen: 9, due: "2027-01-01", ms: ms)) })
    }

    func testLevelsGetHarder() {
        XCTAssertEqual(TimesLevels.facts(1).count, 21)
        XCTAssertEqual(TimesLevels.facts(8).count, 66)
        // It opens at a pace that isn't slow, two at once.
        XCTAssertEqual(TimesLevels.fall(1), 5.2)
        XCTAssertEqual(TimesLevels.atOnce(1), 2)
        for level in 1..<30 {
            XCTAssertGreaterThanOrEqual(TimesLevels.fall(level), TimesLevels.fall(level + 1))
            XCTAssertGreaterThanOrEqual(TimesLevels.atOnce(level + 1), TimesLevels.atOnce(level))
            if level < 8 { XCTAssertFalse(TimesLevels.new(level + 1).isEmpty) }
        }
        XCTAssertEqual(TimesLevels.points(level: 5, height: 1, missed: false), 100)
        XCTAssertEqual(TimesLevels.points(level: 5, height: 0, missed: false), 50)
        XCTAssertEqual(TimesLevels.points(level: 5, height: 1, missed: true), 50)
    }

    /// Doing nothing loses it, on the first one down.
    func testOneLandingEndsIt() {
        let out = fall(start: 1, known: [:], seed: 1) { _ in nil }
        XCTAssertTrue(out.game.isOver)
        XCTAssertEqual(out.game.points, 0)
        guard case .landed(let drop) = out.events.last else { return XCTFail() }
        XCTAssertTrue(out.events.contains(.counted(drop.card, right: false, ms: 0)))
        XCTAssertLessThan(out.seconds, 20)
    }

    func testAWrongAnswerCostsAndCountsOnce() {
        var game = TimesFall(start: 1), dice = Dice(seed: 3)
        while game.drops.isEmpty { _ = game.step(0.05, known: [:], day: day, using: &dice) }
        let before = game.drops[0]
        XCTAssertEqual(game.answer(999).count, 2)
        XCTAssertEqual(game.answer(998).count, 1)
        XCTAssertEqual(game.drops[0].y, before.y + 2 * TimesFall.penalty, accuracy: 0.0001)
        // Right after that is points, half of them, but not a right answer.
        let events = game.answer(before.card.answer)
        XCTAssertEqual(events.count, 1)
        guard case .hit(_, let points) = events[0] else { return XCTFail() }
        XCTAssertLessThanOrEqual(points, 10)
    }

    /// Quicker gets further and wins more; and nobody plays for ever.
    func testFasterGoesFurther() {
        func usual(_ seconds: Double, start: Int, stage: Int = 3) -> (level: Int, points: Int, seconds: Double) {
            let games = (UInt64(0)..<21).map { seed in
                var dice = Dice(seed: seed + 100)
                var takes: [Int: Double] = [:]
                return fall(start: start, known: all(stage: stage, ms: Int(seconds * 1000)), seed: seed) { drop in
                    if takes[drop.id] == nil { takes[drop.id] = seconds * (0.7 + 0.6 * Double(dice.int(0...100)) / 100) }
                    return takes[drop.id]
                }
            }.sorted { $0.game.points < $1.game.points }
            let mid = games[10]
            return (mid.game.level, mid.game.points, mid.seconds)
        }
        // Hard by 10: under a second and a half each isn't enough to get past it.
        XCTAssertLessThan(usual(1.5, start: 1).level, 10)
        // And from 1, somebody fairly quick still gets most of a minute.
        XCTAssertGreaterThanOrEqual(usual(2.2, start: 1).seconds, 45)
        // A game by somebody fairly quick pays about 35 coins, and somebody really quick gets the gem.
        XCTAssertTrue((25...45).contains(TimesPay.coins(points: usual(2.2, start: 1).points)))
        XCTAssertGreaterThanOrEqual(usual(1.6, start: 1).points, TimesPay.gemPoints)
        XCTAssertLessThan(usual(2.2, start: 1).points, TimesPay.gemPoints)
        for seconds in [3.0, 2.5, 2.2, 1.6] {
            let new = usual(seconds, start: 1, stage: 1)
            print("times fall, all learning: \(seconds)s each: level \(new.level), \(new.points) points, \(TimesPay.coins(points: new.points)) coins, \(Int(new.seconds))s")
        }
        var last = 0
        for seconds in [4.0, 3.0, 2.2, 1.6, 1.2, 0.9] {
            let one = usual(seconds, start: 1), five = usual(seconds, start: 5)
            print("times fall: \(seconds)s each: from 1, level \(one.level), \(one.points) points, \(TimesPay.coins(points: one.points)) coins, \(Int(one.seconds))s; from 5, level \(five.level), \(five.points) points, \(Int(five.seconds))s")
            XCTAssertGreaterThan(one.points, last)
            last = one.points
        }
    }

    /// Facts they're slow at, or don't have, come up more than the ones they do.
    func testSlowOnesComeUpMore() {
        var known = all(stage: 3, ms: 1500)
        known["5x10"]?.ms = 6000
        known["2x7"] = TimesKnown(stage: 1, seen: 3, missed: 2, due: day)
        var count: [TimesFact: Int] = [:]
        for seed in UInt64(0)..<60 {
            for case .hit(let drop, _) in fall(start: 1, known: known, seed: seed, limit: 40, thinks: { _ in 1 }).events { count[drop.card.fact, default: 0] += 1 }
        }
        let rest = TimesLevels.facts(1).filter { !["5x10", "2x7"].contains($0.id) }
        let usual = Double(rest.map { count[$0] ?? 0 }.reduce(0, +)) / Double(rest.count)
        XCTAssertGreaterThan(Double(count[TimesFact(5, 10)] ?? 0), usual * 1.8)
        XCTAssertGreaterThan(Double(count[TimesFact(2, 7)] ?? 0), usual * 1.8)
    }

    /// Weakness is against their own: the slowest and the most missed at the top, level ones level.
    func testWeaknessIsAgainstTheirOwn() {
        var known = all(stage: 4, ms: 1200)
        XCTAssertEqual(Set(TimesRules.weakness(known).values), [0])
        known["7x8"]?.ms = 1900
        known["6x7"] = TimesKnown(stage: 1, seen: 2, missed: 2)
        known["6x9"]?.missed = 3
        let weak = TimesRules.weakness(known)
        XCTAssertEqual(weak["6x7"], 1)
        XCTAssertGreaterThan(weak["7x8"]!, 0.9)
        XCTAssertGreaterThan(weak["6x9"]!, 0.9)
        XCTAssertEqual(weak["2x2"], 0)
        XCTAssertTrue(TimesRules.weakness([:]).isEmpty)
    }

    /// The worst third come up more, but it's still a mix: the best third are there too.
    func testTheWorstArePepperedIn() {
        var known = all(stage: 3, ms: 0)
        for (i, fact) in TimesFact.all.enumerated() { known[fact.id]!.ms = 1000 + (i * 29 % 66) * 30 }
        let slowest = TimesFact.all.sorted { known[$0.id]!.ms > known[$1.id]!.ms }
        var count: [TimesFact: Int] = [:]
        for seed in UInt64(0)..<30 {
            for case .hit(let drop, _) in fall(start: 9, known: known, seed: seed, limit: 40, thinks: { _ in 0.4 }).events { count[drop.card.fact, default: 0] += 1 }
        }
        func share(_ facts: ArraySlice<TimesFact>) -> Double { Double(facts.map { count[$0] ?? 0 }.reduce(0, +)) / Double(count.values.reduce(0, +)) }
        print("times: worst third \(share(slowest.prefix(22))), best third \(share(slowest.suffix(22)))")
        XCTAssertGreaterThan(share(slowest.prefix(22)), 0.4)
        XCTAssertLessThan(share(slowest.prefix(22)), 0.65)
        XCTAssertGreaterThan(share(slowest.suffix(22)), 0.12)
    }

    /// One they're bad at comes up even at a level that doesn't have its table, now and then; one they've not met doesn't.
    func testTheirWorstComeUpAtAnyLevel() {
        var known = all(stage: 3, ms: 1500)
        known["7x8"] = TimesKnown(stage: 1, seen: 3, missed: 2, due: day, ms: 6000)
        known["6x8"] = nil
        var seen = 0, total = 0
        for seed in UInt64(0)..<40 {
            for case .hit(let drop, _) in fall(start: 1, known: known, seed: seed, limit: 30, thinks: { _ in 1 }).events where drop.card.fact.a > 2 {
                XCTAssertNotEqual(drop.card.fact.id, "6x8")
                if drop.card.fact.id == "7x8" { seen += 1 }
                total += 1
            }
        }
        XCTAssertGreaterThan(seen, 20)
        XCTAssertLessThan(Double(seen) / Double(total), 0.5)
    }

    /// A fact they know that lands too fast for anybody isn't a miss; one with time to answer is, and so is one they don't know.
    func testLandingFastSaysNothingAboutAFactTheyKnow() {
        func counted(_ start: Int, _ stage: Int) -> Bool {
            fall(start: start, known: all(stage: stage, ms: 1500), seed: 5) { _ in nil }.events.contains { if case .counted = $0 { true } else { false } }
        }
        XCTAssertFalse(counted(10, 3))
        XCTAssertTrue(counted(1, 3))
        XCTAssertTrue(counted(10, 1))
    }

    /// The slowest first, with those never got right above them all.
    func testTheListIsSlowestFirst() {
        let ranked = TimesSpeedsButton.ranked(["2x2": 900, "7x8": 5200, "6x7": 0, "3x9": 3100, "8x7": 1])
        XCTAssertEqual(ranked.map(\.fact.id), ["6x7", "7x8", "3x9", "2x2"])
    }

    func testAMissedFactComesBack() {
        var back = 0
        for seed in UInt64(0)..<20 {
            var game = TimesFall(start: 2), dice = Dice(seed: seed), seen: [TimesFact] = [], wronged: TimesFact?
            while seen.count < 5 {
                _ = game.step(0.05, known: all(stage: 2, ms: 2000), day: day, using: &dice)
                guard let low = game.lowest else { continue }
                if wronged == nil { wronged = low.card.fact; _ = game.answer(999) }
                seen.append(low.card.fact)
                _ = game.answer(low.card.answer)
            }
            if seen.dropFirst().contains(wronged!) { back += 1 }
        }
        XCTAssertEqual(back, 20)
    }

    func testPay() {
        XCTAssertEqual(TimesPay.coins(points: 99), 0)
        XCTAssertEqual(TimesPay.coins(points: 100), 5)
        XCTAssertEqual(TimesPay.coins(points: 1_000_000), TimesPay.most)
    }

    /// Every step of the climb is up, round and round, and none is brighter than another to give it away.
    func testTheClimbNeverEnds() {
        func centre(_ step: Int) -> Double {
            let parts = VocabChestSound.climbParts(step: step)
            return parts.map { log2($0.hz) * $0.gain }.reduce(0, +) / parts.map(\.gain).reduce(0, +)
        }
        let steps = VocabChestSound.Sound.climbSteps
        for step in 0..<(steps * 2) {
            let now = VocabChestSound.climbParts(step: step), next = VocabChestSound.climbParts(step: step + 1)
            // Each part goes to the next one's nearest: a whole tone up, coming round to the start as well.
            for part in now where part.hz < 4000 {
                XCTAssertTrue(next.contains { abs(log2($0.hz / part.hz) - 1 / Double(steps)) < 0.0001 }, "step \(step), \(part.hz)")
            }
            XCTAssertEqual(centre(step), centre(0), accuracy: 0.03)
        }
    }
}
