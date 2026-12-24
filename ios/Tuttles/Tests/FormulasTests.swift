import XCTest
#if os(macOS)
@testable import TuttlesMac
#else
@testable import Tuttles
#endif

final class FormulasTests: XCTestCase {
    private let levels: [VocabLevel] = [.lower, .middle]

    func testTheSheet() {
        XCTAssertEqual(Set(FormulaSheet.all.map(\.id)).count, FormulaSheet.all.count, "an id used twice")
        for level in levels { XCTAssertGreaterThan(FormulaSheet.formulas(level).count, 20) }
        XCTAssertTrue(FormulaSheet.all.allSatisfy { !$0.levels.isEmpty && !$0.makers.isEmpty && $0.recall.wrong.count >= 3 })
    }

    /// Every kind of question, with many numbers: four different choices, one
    /// right, a reason for every other, and hardly any that have to be rolled again.
    func testEveryQuestionHoldsUp() {
        for formula in FormulaSheet.all {
            for (n, make) in formula.makers.enumerated() {
                var made = 0
                for seed in 0..<400 {
                    var dice = Dice(seed: UInt64(seed))
                    guard let q = make(&dice).settled(formula: formula.id, isRecall: false, using: &dice) else { continue }
                    made += 1
                    check(q, "\(formula.id) \(n) seed \(seed)")
                }
                XCTAssertGreaterThan(made, 40, "\(formula.id) \(n) hardly ever comes out")
            }
            var dice = Dice(seed: 1)
            check(formula.question(recall: true, using: &dice), "\(formula.id) recall")
        }
    }

    private func check(_ q: FormulaQuestion, _ name: String) {
        XCTAssertEqual(Set(q.choices.map(\.text)).count, 4, name)
        XCTAssertEqual(q.choices.filter { $0.why == nil }.count, 1, name)
        XCTAssertNil(q.choices[q.answer].why, name)
        XCTAssertFalse(q.steps.isEmpty, name)
        for text in [q.prompt] + q.choices.map(\.text) + q.choices.compactMap(\.why) + q.steps {
            XCTAssertFalse(text.isEmpty || text.contains("nan") || text.contains("inf") || text.contains("--") || text.contains("+ -"), "\(name): \(text)")
        }
    }

    /// "Which formula is it?" doesn't give itself away: either every choice is
    /// written as an equation or none is.
    func testTheRightFormulaDoesntStandOut() {
        for formula in FormulaSheet.all {
            var dice = Dice(seed: 3)
            let q = formula.question(recall: true, using: &dice)
            XCTAssertEqual(Set(q.choices.map { $0.text.contains("=") }).count, 1, "\(formula.id): \(q.choices.map(\.text))")
        }
    }

    /// No two choices worth the same, however they're written: 0.5 and 1/2, 4/2 and 2.
    func testNoWrongChoiceIsSecretlyRight() {
        for formula in FormulaSheet.all {
            for seed in 0..<300 {
                var dice = Dice(seed: UInt64(seed))
                let q = formula.question(recall: false, using: &dice)
                guard !q.isRecall, let right = Self.value(q.choices[q.answer].text) else { continue }
                for choice in q.choices where choice.why != nil {
                    guard let other = Self.value(choice.text) else { continue }
                    XCTAssertNotEqual(right, other, accuracy: 1e-6, "\(formula.id): \(q.prompt) \(q.choices.map(\.text))")
                }
            }
        }
    }

    /// What a choice comes to, when it's just a number or a fraction, with or without a unit.
    private static func value(_ text: String) -> Double? {
        let t = text.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: "\\", with: "")
        if let m = t.wholeMatch(of: /(-?)frac\{(\d+)\}\{(\d+)\}/) {
            return (m.1.isEmpty ? 1 : -1) * Double(m.2)! / Double(m.3)!
        }
        if let m = t.wholeMatch(of: /(-?[\d.]+)[ %a-z]*/) { return Double(m.1) }
        return nil
    }

    /// All the maths typesets: nothing shows its backslashes.
    @MainActor func testTheMathsRenders() {
        func check(_ text: String, _ name: String) {
            for case .math(let latex) in MathText.split(text) {
                XCTAssertNotNil(MathRendering.render(latex, fontSize: 18, color: .black, display: false), "\(name): \(latex)")
            }
        }
        for f in FormulaSheet.all {
            XCTAssertNotNil(MathRendering.render(f.latex, fontSize: 18, color: .black, display: true), "\(f.id): \(f.latex)")
            for text in [f.say, f.example, f.watch, f.recall.ask, f.recallRight ?? ""] + f.recall.wrong.flatMap({ [$0.text, $0.why] }) { check(text, f.id) }
            for seed in 0..<6 {
                var dice = Dice(seed: UInt64(seed))
                let q = f.question(recall: false, using: &dice)
                for text in [q.prompt] + q.choices.flatMap({ [$0.text, $0.why ?? ""] }) + q.steps { check(text, f.id) }
            }
        }
    }

    private func known(_ right: Int, seen: Int? = nil, missed: Int = 0, day: String, due: String, owed: Bool = false) -> FormulaKnown {
        FormulaKnown(right: right, seen: seen ?? max(right, 1), missed: missed, day: day, due: due, owed: owed, at: 1)
    }

    func testAQuiz() {
        let day = "2026-12-28"
        for level in levels {
            var dice = Dice(seed: 7)
            let first = FormulaRules.quiz(level, known: [:], on: day, using: &dice)
            XCTAssertEqual(first.count, FormulaRules.mostADay)
            XCTAssertEqual(Set(first.map(\.formula)).count, FormulaRules.mostADay)
            XCTAssertTrue(first.allSatisfy(\.isRecall), "a new one asks which formula it is")

            // The missed come back, with room for new ones too; one that isn't due stays away.
            let all = FormulaSheet.formulas(level)
            var state: [String: FormulaKnown] = [:]
            for f in all.prefix(12) { state[f.id] = known(1, day: "2026-12-27", due: day) }
            for f in all.dropFirst(12).prefix(2) { state[f.id] = known(0, missed: 1, day: "2026-12-27", due: day) }
            state[all[14].id] = known(2, day: "2026-12-27", due: "2026-12-29")
            let next = FormulaRules.quiz(level, known: state, on: day, using: &dice).map(\.formula)
            XCTAssertEqual(next.count, FormulaRules.mostADay)
            XCTAssertTrue(all.dropFirst(12).prefix(2).allSatisfy { next.contains($0.id) })
            XCTAssertEqual(next.filter { state[$0] == nil }.count, FormulaRules.roomForNew)
            XCTAssertFalse(next.contains(all[14].id))

            // Every one mastered: nothing to do, however long it's been, and
            // extra practice doesn't make it something.
            for f in all { state[f.id] = known(3, day: "2026-12-27", due: "2027-01-01") }
            state[all[0].id] = known(3, day: "2026-12-20", due: "2026-12-25")
            XCTAssertTrue(FormulaRules.quiz(level, known: state, on: day, using: &dice).isEmpty)
            XCTAssertEqual(FormulaRules.today(level, known: state, on: day), FormulaToday(done: 0, total: 0))
            let extra = FormulaRules.extra(level, known: state, using: &dice).map(\.formula)
            XCTAssertEqual(extra.count, FormulaRules.quizSize)
            XCTAssertEqual(extra.first, all[0].id, "the longest since it was up")
            for id in extra { state[id]?.answered(firstTry: true, on: day) }
            XCTAssertEqual(FormulaRules.today(level, known: state, on: day), FormulaToday(done: 0, total: 0))

            // One missed there isn't mastered any more: once more today, and it's tomorrow's too.
            state[all[20].id]?.answered(firstTry: false, on: day)
            XCTAssertEqual(FormulaRules.today(level, known: state, on: day), FormulaToday(done: 0, total: 1))
            XCTAssertEqual(FormulaRules.quiz(level, known: state, on: day, using: &dice).map(\.formula), [all[20].id])
            state[all[20].id]?.answered(firstTry: true, on: day)
            XCTAssertTrue(FormulaRules.today(level, known: state, on: day).isDone)
            XCTAssertEqual(FormulaRules.today(level, known: state, on: "2026-12-29").total, 1)
        }
    }

    /// Right on three different days; a miss starts it over, and getting it right straight after doesn't count.
    func testMastering() {
        var k = FormulaKnown()
        k.answered(firstTry: true, on: "2026-12-24")
        XCTAssertEqual([k.due, "\(k.standing)"], ["2026-12-25", "learning"])
        k.answered(firstTry: true, on: "2026-12-24")
        XCTAssertEqual(k.right, 1, "twice in a day is one day")
        k.answered(firstTry: true, on: "2026-12-25")
        k.answered(firstTry: true, on: "2026-12-26")
        XCTAssertEqual(k.right, 2, "before it's due says nothing new")
        k.answered(firstTry: true, on: "2026-12-27")
        XCTAssertEqual([k.due, "\(k.standing)"], ["2027-01-01", "mastered"])

        k.answered(firstTry: false, on: "2026-12-28")
        XCTAssertEqual(k.standing, .missed)
        XCTAssertTrue(k.owed)
        k.answered(firstTry: true, on: "2026-12-28")
        XCTAssertFalse(k.owed)
        XCTAssertEqual([k.right, k.seen, k.missed], [0, 7, 1])
        XCTAssertEqual(k.due, "2026-12-29")
    }

    /// The day's count: a miss isn't done till it's been asked again, and the total holds still as they go.
    @MainActor func testTheDay() {
        let store = FormulasStore()
        store.openEmpty(level: .middle)
        let noon = DashboardDates.date("2026-12-28")
        var dice = Dice(seed: 5)
        let quiz = FormulaRules.quiz(.middle, known: [:], on: "2026-12-28", using: &dice)
        for (n, q) in quiz.enumerated() {
            store.record(q.formula, firstTry: n != 4, at: noon)
            let day = store.today(.middle, at: noon)
            XCTAssertEqual(day.total, FormulaRules.mostADay)
            XCTAssertEqual(day.done, n < 4 ? n + 1 : n)
        }
        XCTAssertNil(store.day("2026-12-28").done)
        let again = FormulaRules.quiz(.middle, known: store.known, on: "2026-12-28", using: &dice)
        XCTAssertEqual(again.map(\.formula), [quiz[4].formula])
        // Tapped through, it's still to do; given a try and missed, it isn't.
        store.record(again[0].formula, firstTry: false, rushed: true, at: noon)
        XCTAssertFalse(store.today(.middle, at: noon).isDone)
        XCTAssertEqual(FormulaRules.quiz(.middle, known: store.known, on: "2026-12-28", using: &dice).map(\.formula), [quiz[4].formula])
        store.record(again[0].formula, firstTry: false, at: noon)
        XCTAssertTrue(store.today(.middle, at: noon).isDone)
        XCTAssertEqual(store.day("2026-12-28").done, true)
    }

    /// Practiced daily from the 24th, everything's met and the days have got
    /// short well before the test, for somebody who starts out knowing half.
    func testItGetsShorter() {
        for level in levels {
            for seed in 0..<20 {
                var dice = Dice(seed: UInt64(seed))
                var state: [String: FormulaKnown] = [:]
                let easy = Set(FormulaSheet.formulas(level).map(\.id).filter { _ in dice.int(0...1) == 0 })
                var amounts: [Int] = []
                for n in 0..<18 {
                    let day = VocabDay.add("2026-12-24", n)
                    amounts.append(FormulaRules.today(level, known: state, on: day).total)
                    for q in FormulaRules.quiz(level, known: state, on: day, using: &dice) {
                        // The rest are learned a bit at a time.
                        let seen = state[q.formula]?.seen ?? 0
                        let right = easy.contains(q.formula) ? dice.int(1...100) <= 97 : dice.int(1...100) <= min(95, 35 + seen * 20)
                        state[q.formula, default: FormulaKnown()].answered(firstTry: right, on: day)
                        if !right { state[q.formula]?.answered(firstTry: true, on: day) }
                    }
                    XCTAssertTrue(FormulaRules.today(level, known: state, on: day).isDone)
                }
                if seed == 0 { print("formulas a day, \(level): \(amounts), mastered \(FormulaRules.mastered(level, known: state)) of \(FormulaSheet.formulas(level).count)") }
                XCTAssertEqual(state.count, FormulaSheet.formulas(level).count)
                XCTAssertLessThan(amounts.suffix(4).reduce(0, +), 4 * FormulaRules.mostADay)
                XCTAssertGreaterThan(Double(FormulaRules.mastered(level, known: state)), 0.8 * Double(FormulaSheet.formulas(level).count))
            }
        }
    }

    /// A phone that kept it the old way doesn't lose anything.
    func testTheOldFile() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let old = try decoder.decode([String: FormulaKnown].self, from: Data(#"{"slope":{"asked":4,"streak":3,"last":"2026-12-23T20:00:00Z"},"mode":{"asked":1,"streak":0,"last":"2026-12-23T20:00:00Z"}}"#.utf8))
        XCTAssertEqual([old["slope"]?.right, old["slope"]?.seen, old["mode"]?.right, old["mode"]?.missed], [1, 4, 0, 1])
        XCTAssertEqual(old["slope"]?.due, "2026-12-24")
        XCTAssertEqual(try decoder.decode([String: FormulaKnown].self, from: JSONEncoder().encode(old)), old)
    }

    @MainActor func testTheClock() {
        let store = FormulasStore()
        store.openEmpty()
        let quiz = UUID(), sheet = UUID()
        let start = DashboardDates.date("2026-12-23")
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        func ms(_ seconds: Double) -> Int { store.ms(on: "2026-12-23", at: at(seconds)) }

        XCTAssertEqual(ms(0), 0)
        store.begin(quiz, at: at(0))
        XCTAssertEqual(ms(10), 10_000, "it runs without waiting for a touch")
        store.touch(at: at(30))
        // Put down for ten minutes: only the first ninety seconds of it count.
        XCTAssertEqual(ms(630), 120_000)
        store.touch(at: at(630))
        XCTAssertEqual(ms(630), 120_000)
        // The next screen opens before the last one closes: counted once.
        store.begin(sheet, at: at(640))
        store.end(quiz, at: at(641))
        XCTAssertEqual(ms(650), 140_000)
        // Away from the app: nothing counts till it's back.
        store.pause(at: at(650))
        XCTAssertEqual(ms(700), 140_000)
        store.resume(at: at(700))
        store.end(sheet, at: at(710))
        XCTAssertEqual(ms(999), 150_000)
        store.touch(at: at(1200))
        store.resume(at: at(1200))
        XCTAssertEqual(ms(1300), 150_000, "nothing open, nothing counted")
    }

    @MainActor func testTwoDevices() {
        let store = FormulasStore()
        store.openEmpty(known: ["slope": known(2, day: "2026-12-24", due: "2026-12-26"), "mode": known(1, day: "2026-12-24", due: "2026-12-25")])
        var newer = known(0, missed: 1, day: "2026-12-26", due: "2026-12-27")
        newer.at = 2
        store.take(["slope": newer, "mode": known(3, day: "", due: ""), "nonsense": newer])
        XCTAssertEqual(store.known["slope"], newer)
        XCTAssertEqual(store.known["mode"]?.right, 1)
        XCTAssertNil(store.known["nonsense"])
    }
}
