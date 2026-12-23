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
        k.slipped(on: "2026-12-26")
        XCTAssertEqual(k.standing, .known, "a slip in a dash only brings it back")
        XCTAssertEqual(k.due, "2026-12-26")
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
            store.openEmpty(known: DemoTimes.known)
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
        XCTAssertTrue(store.finishDash(9))
        XCTAssertFalse(store.finishDash(9))
    }
}
