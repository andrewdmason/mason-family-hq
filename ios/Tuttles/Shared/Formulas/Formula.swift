import Foundation

// Formulas: the math facts the ISEE expects them to know by heart, as a sheet
// to look at and a quiz on it (Andrew, 2026-12-23). The test hands out no
// formula sheet, and its makers (ERB) publish no list of what to memorize, so
// this one is put together from the standards and samples in ERB's "What to
// Expect on the ISEE" for each level, the kinds of question in Math's bank
// (MathAssets/bank), and the published prep lists. ERB does say that US
// conversions (inches to feet) are given in the question and metric ones
// aren't, which is why only the metric ones are here.
//
// The questions are made up fresh each time (FormulaMaker), so they can't be
// learned by their numbers. Every wrong choice is a mistake somebody makes,
// and carries what the mistake was.

/// Random numbers that can be had again from the same seed, for the tests.
struct Dice: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64 = .random(in: .min ... .max)) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &self) }
    mutating func pick<T>(_ list: [T]) -> T { list[int(0...(list.count - 1))] }
    /// Different numbers from a range.
    mutating func some(_ count: Int, of range: ClosedRange<Int>) -> [Int] { Array(range.shuffled(using: &self).prefix(count)) }
}

/// A wrong choice, and the mistake that leads to it.
struct FormulaWrong {
    let text: String
    let why: String
    init(_ text: String, _ why: String) { self.text = text; self.why = why }
    init(_ number: Int, _ unit: String, _ why: String) { self.init("\(number)\(unit)", why) }
    init(_ number: String, _ unit: String, _ why: String) { self.init(number + unit, why) }
}

struct FormulaQuestion: Hashable {
    struct Choice: Hashable {
        let text: String
        /// Nil for the right one.
        let why: String?
    }

    let formula: String
    /// Asks which formula it is, so showing the formula would give it away.
    let isRecall: Bool
    let prompt: String
    let figure: MathDiagram?
    let choices: [Choice]
    let answer: Int
    /// How it's worked out, a line each.
    let steps: [String]
}

/// A question before its choices are settled: as many wrong ones as there are
/// good mistakes to make, the likeliest first.
struct FormulaDraft {
    let prompt: String
    let right: String
    let wrong: [FormulaWrong]
    let steps: [String]
    var figure: MathDiagram? = nil

    /// The question, or nil if these numbers make two of its choices the same.
    func settled(formula: String, isRecall: Bool, using dice: inout Dice) -> FormulaQuestion? {
        var used: Set<String> = [right]
        let kept = wrong.filter { used.insert($0.text).inserted }.prefix(3)
        guard kept.count == 3 else { return nil }
        let choices = (kept.map { FormulaQuestion.Choice(text: $0.text, why: $0.why) } + [.init(text: right, why: nil)]).shuffled(using: &dice)
        return FormulaQuestion(formula: formula, isRecall: isRecall, prompt: prompt, figure: figure, choices: choices,
                               answer: choices.firstIndex { $0.why == nil } ?? 0, steps: steps)
    }
}

typealias FormulaMaker = (inout Dice) -> FormulaDraft

/// One thing to know by heart.
struct Formula: Identifiable {
    enum Group: String, CaseIterable, Identifiable {
        case flat = "Perimeter and area"
        case solid = "Solids"
        case angles = "Angles and triangles"
        case number = "Numbers"
        case percent = "Percents and rates"
        case algebra = "Algebra and patterns"
        case data = "Data and chance"
        var id: String { rawValue }
    }

    let id: String
    let levels: Set<VocabLevel>
    let group: Group
    let name: String
    /// The formula, in LaTeX.
    let latex: String
    /// The same in plain words.
    let say: String
    /// One worked through.
    let example: String
    /// The mistake to look out for.
    let watch: String
    var figure: MathDiagram? = nil
    /// "Which one is it?", and the wrong ones.
    let recall: (ask: String, wrong: [FormulaWrong])
    /// The right answer to `recall`, when it isn't the formula as the sheet has it.
    var recallRight: String? = nil
    /// Questions that use it, with new numbers each time.
    let makers: [FormulaMaker]

    /// A question on it: which formula it is, or one to use it on.
    func question(recall asksRecall: Bool, using dice: inout Dice) -> FormulaQuestion {
        if !asksRecall {
            // Some numbers make two choices come out the same: roll again.
            for _ in 0..<60 {
                if let q = dice.pick(makers)(&dice).settled(formula: id, isRecall: false, using: &dice) { return q }
            }
        }
        let draft = FormulaDraft(prompt: recall.ask, right: recallRight ?? "$\(latex)$", wrong: recall.wrong, steps: [say])
        return draft.settled(formula: id, isRecall: true, using: &dice)!
    }
}
