import Foundation

// The formulas that can be put together from pieces, for Beat Einstein
// (EinsteinGame.swift): what's written already, where the pieces go, the right
// ones, and a few that are mistakes people make. The ones that aren't really
// made of pieces (the median, metric units, what divides evenly) stay in the quiz.

struct FormulaBuild {
    /// What's on the board, left to right.
    indirect enum Part {
        /// Written already, in LaTeX.
        case ink(String)
        case slot
        /// A slot up where an exponent goes.
        case power
        case over([Part], [Part])

        var slots: Int {
            switch self {
            case .ink: 0
            case .slot, .power: 1
            case .over(let top, let bottom): (top + bottom).map(\.slots).reduce(0, +)
            }
        }
    }

    let id: String
    let board: [Part]
    /// The piece for each slot, in LaTeX, in the order the slots are read (a fraction's top first).
    let pieces: [String]
    /// Pieces that don't belong.
    let decoys: [String]
    /// Slots whose pieces can trade places: either way round is right.
    var alike: [[Int]] = []
    /// Other ways to fill it that are right too.
    var also: [[String]] = []
    /// Which of the formula's makers (Formula.makers) this answers. Nil for all of them.
    var makers: [Int]?

    var formula: Formula { FormulaSheet.formula(id)! }
    var tray: [String] { pieces + decoys }

    /// Which slots are filled wrong. As few as can be said to be: with b and h
    /// either way round, a wrong piece doesn't make the right one wrong too.
    func wrong(_ filled: [String]) -> [Int] {
        guard filled.count == pieces.count, !also.contains(filled) else { return [] }
        var bad: [Int] = []
        let grouped = Set(alike.flatMap { $0 })
        for group in alike + pieces.indices.filter({ !grouped.contains($0) }).map({ [$0] }) {
            var left = group.map { pieces[$0] }
            for slot in group {
                if let at = left.firstIndex(of: filled[slot]) { left.remove(at: at) } else { bad.append(slot) }
            }
        }
        return bad.sorted()
    }

    static func build(_ id: String) -> FormulaBuild? { all.first { $0.id == id } }
    static func builds(_ level: VocabLevel) -> [FormulaBuild] { all.filter { $0.formula.levels.contains(level) } }

    // MARK: Which formula

    /// Ones that could each be said to answer the other's problems (a square is a rectangle), so they're never offered together.
    private static let clashes: [Set<String>] = [
        ["rectangle-area", "square-area", "parallelogram-area"], ["rectangle-perimeter", "regular-perimeter"],
        ["box-volume", "cube-volume", "cube-surface"], ["box-surface", "cube-surface"], ["diameter", "circumference", "circle-area"],
        ["triangle-angles", "polygon-angles"], ["quadrilateral-angles", "polygon-angles"], ["triangle-angles", "quadrilateral-angles"],
        ["percent-of", "interest", "proportion", "percent-change"], ["rate", "average-speed", "proportion"], ["similar", "proportion"],
        ["distribute", "square-of-sum", "order"], ["slope", "line", "parallel"], ["mean", "mean-total"], ["probability", "both-probability", "not-probability"],
        ["power-times", "power-power"],
    ]

    /// Its name and three others, the ones it's most easily taken for first.
    func names(_ level: VocabLevel, using dice: inout Dice) -> [String] {
        let group = formula.group
        let others = Self.builds(level).filter { other in
            other.id != id && !Self.clashes.contains { $0.contains(id) && $0.contains(other.id) }
        }.shuffled(using: &dice)
        let near = others.filter { $0.formula.group == group }, far = others.filter { $0.formula.group != group }
        return ([id] + (near + far).prefix(3).map(\.id)).shuffled(using: &dice)
    }

    // MARK: The list

    private static let times = Part.ink("\\times"), plus = Part.ink("+"), minus = Part.ink("-"), open = Part.ink("("), shut = Part.ink(")")
    private static let half = "\\frac{1}{2}"
    private static func words(_ s: String) -> String { "\\text{\(s)}" }

    static let all: [FormulaBuild] = shapes + numbers + chances

    private static let shapes: [FormulaBuild] = [
        FormulaBuild(id: "rectangle-perimeter", board: [.ink("P ="), .slot, times, open, .slot, plus, .slot, shut],
                     pieces: ["2", "l", "w"], decoys: [half, "4", "lw"], alike: [[1, 2]]),
        FormulaBuild(id: "regular-perimeter", board: [.ink("P ="), .slot, times, .slot],
                     pieces: ["n", "s"], decoys: ["2", "s^2", half], alike: [[0, 1]]),
        FormulaBuild(id: "rectangle-area", board: [.ink("A ="), .slot, times, .slot],
                     pieces: ["l", "w"], decoys: ["2", half, "l^2"], alike: [[0, 1]]),
        FormulaBuild(id: "square-area", board: [.ink("A ="), .slot],
                     pieces: ["s^2"], decoys: ["2s", "4s", "s^3"]),
        FormulaBuild(id: "triangle-area", board: [.ink("A ="), .slot, times, .slot, times, .slot],
                     pieces: [half, "b", "h"], decoys: ["2", "b^2", "\\pi"], alike: [[0, 1, 2]]),
        FormulaBuild(id: "parallelogram-area", board: [.ink("A ="), .slot, times, .slot],
                     pieces: ["b", "h"], decoys: [half, "2", words("side")], alike: [[0, 1]]),
        FormulaBuild(id: "trapezoid-area", board: [.ink("A ="), .slot, times, open, .slot, plus, .slot, shut, times, .slot],
                     pieces: [half, "b_1", "b_2", "h"], decoys: ["2", "b^2"], alike: [[0, 3], [1, 2]]),
        FormulaBuild(id: "diameter", board: [.ink("d ="), .slot, times, .slot],
                     pieces: ["2", "r"], decoys: [half, "\\pi", "r^2"], alike: [[0, 1]]),
        FormulaBuild(id: "circumference", board: [.ink("C ="), .slot, times, .slot, times, .slot],
                     pieces: ["2", "\\pi", "r"], decoys: [half, "r^2", "h"], alike: [[0, 1, 2]]),
        FormulaBuild(id: "circle-area", board: [.ink("A ="), .slot, times, .slot],
                     pieces: ["\\pi", "r^2"], decoys: ["2", "r", "2r", "d"], alike: [[0, 1]]),
        FormulaBuild(id: "box-volume", board: [.ink("V ="), .slot, times, .slot, times, .slot],
                     pieces: ["l", "w", "h"], decoys: ["2", half, "l^2"], alike: [[0, 1, 2]]),
        FormulaBuild(id: "cube-volume", board: [.ink("V ="), .slot],
                     pieces: ["s^3"], decoys: ["s^2", "3s", "6s^2"]),
        FormulaBuild(id: "box-surface", board: [.ink("SA ="), .slot, times, open, .slot, plus, .slot, plus, .slot, shut],
                     pieces: ["2", "lw", "lh", "wh"], decoys: ["3", "lwh"], alike: [[1, 2, 3]]),
        FormulaBuild(id: "cube-surface", board: [.ink("SA ="), .slot, .ink("\\quad V ="), .slot],
                     pieces: ["6s^2", "s^3"], decoys: ["4s^2", "s^2", "3s"]),
        FormulaBuild(id: "cylinder-volume", board: [.ink("V ="), .slot, times, .slot, times, .slot],
                     pieces: ["\\pi", "r^2", "h"], decoys: ["2", "r", "d"], alike: [[0, 1, 2]]),
        FormulaBuild(id: "triangle-angles", board: [.ink("a + b + c ="), .slot],
                     pieces: ["180^\\circ"], decoys: ["90^\\circ", "360^\\circ", "100^\\circ"]),
        FormulaBuild(id: "quadrilateral-angles", board: [.ink("a + b + c + d ="), .slot],
                     pieces: ["360^\\circ"], decoys: ["90^\\circ", "180^\\circ", "400^\\circ"]),
        FormulaBuild(id: "straight-line", board: [.ink("a + b ="), .slot],
                     pieces: ["180^\\circ"], decoys: ["90^\\circ", "360^\\circ", "100^\\circ"]),
        FormulaBuild(id: "right-angle", board: [.ink("a + b ="), .slot],
                     pieces: ["90^\\circ"], decoys: ["180^\\circ", "360^\\circ", "45^\\circ"]),
        FormulaBuild(id: "clock-angle", board: [.ink("1 \\text{ hour} ="), .slot],
                     pieces: ["30^\\circ"], decoys: ["5^\\circ", "12^\\circ", "60^\\circ"]),
        FormulaBuild(id: "polygon-angles", board: [open, .slot, minus, .slot, shut, times, .slot],
                     pieces: ["n", "2", "180^\\circ"], decoys: ["1", "360^\\circ", "90^\\circ"]),
        FormulaBuild(id: "pythagoras", board: [.slot, plus, .slot, .ink("="), .slot],
                     pieces: ["a^2", "b^2", "c^2"], decoys: ["c", "2c", "ab"], alike: [[0, 1]]),
        FormulaBuild(id: "similar", board: [.ink("\\text{sides } k \\quad \\text{area}"), .slot, .ink("\\text{volume}"), .slot],
                     pieces: ["k^2", "k^3"], decoys: ["k", "2k", "3k"]),
    ]

    private static let numbers: [FormulaBuild] = [
        FormulaBuild(id: "order", board: [.slot, .ink("\\to"), .slot, .ink("\\to"), .slot, .ink("\\to"), .slot],
                     pieces: ["(\\ )", "x^2", "\\times\\div", "+-"], decoys: []),
        FormulaBuild(id: "power-times", board: [.ink("x^a \\times x^b = x"), .power],
                     pieces: ["a + b"], decoys: ["ab", "a - b", "a^b"]),
        FormulaBuild(id: "power-divide", board: [.ink("\\frac{x^a}{x^b} = x"), .power],
                     pieces: ["a - b"], decoys: ["a + b", "ab", "\\frac{a}{b}"]),
        FormulaBuild(id: "power-power", board: [.ink("(x^a)^b = x"), .power],
                     pieces: ["ab"], decoys: ["a + b", "a - b", "a^b"]),
        FormulaBuild(id: "power-negative", board: [.ink("x^0 ="), .slot, .ink("\\quad x^{-a} ="), .slot],
                     pieces: ["1", "\\frac{1}{x^a}"], decoys: ["0", "-x^a", "x"]),
        FormulaBuild(id: "percent-of", board: [.ink("\\text{part} ="), .over([.slot], [.slot]), times, .slot],
                     pieces: [words("percent"), "100", words("whole")], decoys: ["10", words("part")], alike: [[0, 2]]),
        FormulaBuild(id: "percent-change", board: [.over([.slot, minus, .slot], [.slot]), times, .slot],
                     pieces: [words("new"), words("old"), words("old"), "100"], decoys: [words("new"), "2"]),
        FormulaBuild(id: "interest", board: [.ink("I ="), .slot, times, .slot, times, .slot],
                     pieces: ["p", "r", "t"], decoys: ["2", "t^2", half], alike: [[0, 1, 2]]),
        FormulaBuild(id: "rate", board: [.ink("d ="), .slot, times, .slot],
                     pieces: ["r", "t"], decoys: ["2", half, "r^2"], alike: [[0, 1]]),
        FormulaBuild(id: "average-speed", board: [.over([.slot], [.slot])],
                     pieces: [words("total distance"), words("total time")], decoys: [words("both speeds"), "2"]),
        FormulaBuild(id: "proportion", board: [.ink("\\frac{a}{b} = \\frac{c}{d} \\ \\to"), .slot, .ink("="), .slot],
                     pieces: ["ad", "bc"], decoys: ["ab", "cd", "ac"], alike: [[0, 1]]),
        FormulaBuild(id: "pattern", board: [.slot, plus, open, .slot, minus, .slot, shut, times, .slot],
                     pieces: [words("first"), "n", "1", words("step")], decoys: ["2", words("last")]),
        FormulaBuild(id: "distribute", board: [.ink("a(b + c) ="), .slot, plus, .slot],
                     pieces: ["ab", "ac"], decoys: ["b", "c", "bc"], alike: [[0, 1]]),
        FormulaBuild(id: "slope", board: [.ink("m ="), .over([.slot, minus, .slot], [.slot, minus, .slot])],
                     pieces: ["y_2", "y_1", "x_2", "x_1"], decoys: [], also: [["y_1", "y_2", "x_1", "x_2"]]),
        FormulaBuild(id: "line", board: [.ink("y ="), .slot, .ink("\\times"), .slot, plus, .slot],
                     pieces: ["m", "x", "b"], decoys: ["y", "x^2", "2"], alike: [[0, 1]]),
        FormulaBuild(id: "parallel", board: [.ink("m \\parallel"), .slot, .ink("\\quad m \\perp"), .slot],
                     pieces: ["m", "-\\frac{1}{m}"], decoys: ["-m", "\\frac{1}{m}", "2m"]),
        FormulaBuild(id: "square-of-sum", board: [.ink("(a + b)^2 ="), .slot, plus, .slot, plus, .slot],
                     pieces: ["a^2", "2ab", "b^2"], decoys: ["ab", "2a", "2b"], alike: [[0, 1, 2]]),
    ]

    private static let chances: [FormulaBuild] = [
        FormulaBuild(id: "mean", board: [.ink("\\text{mean} ="), .over([.slot], [.slot])],
                     pieces: [words("sum"), words("how many")], decoys: [words("biggest"), "2", words("middle")]),
        FormulaBuild(id: "mean-total", board: [.ink("\\text{sum} ="), .slot, times, .slot],
                     pieces: [words("mean"), words("how many")], decoys: ["2", words("biggest"), words("median")], alike: [[0, 1]]),
        FormulaBuild(id: "range", board: [.ink("\\text{range} ="), .slot, minus, .slot],
                     pieces: [words("biggest"), words("smallest")], decoys: [words("middle"), words("how many")]),
        FormulaBuild(id: "quartiles", board: [.ink("\\text{IQR} ="), .slot, minus, .slot],
                     pieces: ["Q_3", "Q_1"], decoys: ["Q_2", words("biggest"), words("smallest")], makers: [1]),
        FormulaBuild(id: "probability", board: [.over([.slot], [.slot])],
                     pieces: [words("ways you want"), words("all the ways")], decoys: [words("ways you don't"), "100"]),
        FormulaBuild(id: "not-probability", board: [.ink("P(\\text{not } A) ="), .slot, minus, .slot],
                     pieces: ["1", "P(A)"], decoys: ["0", "P(B)", "2"]),
        FormulaBuild(id: "both-probability", board: [.ink("P(A)"), .slot, .ink("P(B)")],
                     pieces: ["\\times"], decoys: ["+", "-", "\\div"]),
        FormulaBuild(id: "counting", board: [.ink("a"), .slot, .ink("b"), .slot, .ink("c")],
                     pieces: ["\\times", "\\times"], decoys: ["+", "+", "-"]),
    ]
}
