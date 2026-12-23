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

    func testAQuiz() {
        for level in levels {
            var dice = Dice(seed: 7)
            let first = FormulaRules.quiz(level, known: [:], using: &dice)
            XCTAssertEqual(first.count, FormulaRules.quizSize)
            XCTAssertEqual(Set(first.map(\.formula)).count, FormulaRules.quizSize)
            XCTAssertTrue(first.allSatisfy(\.isRecall), "a new one asks which formula it is")

            // The ones missed last time come back, and there's room for some met before.
            let all = FormulaSheet.formulas(level)
            var known: [String: FormulaKnown] = [:]
            for f in all.prefix(8) { known[f.id] = FormulaKnown(asked: 2, streak: 2, last: .now) }
            for f in all.dropFirst(8).prefix(2) { known[f.id] = FormulaKnown(asked: 1, streak: 0, last: .now) }
            let next = Set(FormulaRules.quiz(level, known: known, using: &dice).map(\.formula))
            XCTAssertEqual(next.count, FormulaRules.quizSize)
            XCTAssertTrue(all.dropFirst(8).prefix(2).allSatisfy { next.contains($0.id) })
            XCTAssertFalse(next.isDisjoint(with: all.prefix(8).map(\.id)))

            // Every one known: still a full quiz.
            for f in all { known[f.id] = FormulaKnown(asked: 5, streak: 5, last: .now) }
            XCTAssertEqual(FormulaRules.quiz(level, known: known, using: &dice).count, FormulaRules.quizSize)
        }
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

    @MainActor func testWhatsKnown() {
        let store = FormulasStore()
        store.openEmpty()
        let noon = DashboardDates.date("2026-12-23")
        store.record("slope", firstTry: false, at: noon)
        XCTAssertEqual(store.known["slope"]?.standing, .shaky)
        store.record("slope", firstTry: true, at: noon)
        XCTAssertEqual(store.known["slope"]?.standing, .learning)
        store.record("slope", firstTry: true, at: noon)
        store.record("slope", firstTry: true, at: noon)
        XCTAssertEqual(store.known["slope"]?.standing, .solid)
        XCTAssertEqual(store.day("2026-12-23"), FormulaDay(ms: 0, answered: 4, correct: 3))
    }
}
