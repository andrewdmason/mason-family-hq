import Foundation

// Beat Einstein (Andrew, 2026-12-24: a game for the formulas, picking the right
// one for a falling problem and building it from loose pieces, with Albert
// Einstein as the one to beat). A problem comes down towards Einstein. Say
// which formula it needs, then put the formula together, before it gets to
// him: whatever reaches him, he solves. When he's solved three, it's over. The
// rules are all here, a step at a time, with no clock or screen of their own.

struct EinsteinGame {
    struct Problem: Identifiable {
        let id: Int
        let build: FormulaBuild
        let prompt: String
        let figure: MathDiagram?
        /// The formulas to pick from, by id.
        let names: [String]
        /// The pieces, shuffled, and which slot each piece on the board is in.
        let tray: [String]
        var filled: [Int?]
        /// Names picked that weren't it.
        var ruledOut: Set<String> = []
        var isPicked = false
        /// A wrong pick, or a formula put together wrong.
        var isMissed = false
        /// How far down, 0 at the top to 1, with Einstein.
        var y = 0.0
        /// Seconds it takes to fall.
        let fall: Double

        var formula: Formula { build.formula }
        func piece(_ slot: Int) -> String? { filled[slot].map { tray[$0] } }
    }

    enum Outcome: Equatable { case beaten, solvedByEinstein }

    enum Event: Equatable {
        case picked, wrongPick, wrongBuild
        case beat(points: Int)
        case einstein
        case levelUp(Int)
    }

    /// Beaten to move up a level.
    static let levelSize = 5
    /// How many Einstein solves before it's over.
    static let losses = 3
    /// How far it drops for a wrong name or a wrong build, so guessing doesn't pay.
    static let penalty = 0.2
    /// A missed one is back after this many others.
    static let backAfter = 2

    let level: VocabLevel
    private(set) var stage = 1
    private(set) var points = 0
    private(set) var beaten = 0
    private(set) var problem: Problem?
    /// How the problem on the screen came out. Nil while it's falling.
    private(set) var outcome: Outcome?
    /// The formulas Einstein got, in order.
    private(set) var lost: [String] = []
    private var made = 0
    private var recent: [String] = []
    private var again: [(id: String, at: Int)] = []

    init(level: VocabLevel) { self.level = level }

    var isOver: Bool { lost.count >= Self.losses && outcome == nil && problem == nil }

    /// Seconds from the top to Einstein: time to read it, and some for each piece. Shorter every level.
    static func fall(stage: Int, slots: Int) -> Double {
        (13 + 3 * Double(slots)) * max(0.35, pow(0.87, Double(stage - 1)))
    }

    /// More the higher the level, and up to twice as much the higher up it's caught. Half once there's been a miss.
    static func points(stage: Int, height: Double, missed: Bool) -> Int {
        let full = Double(stage) * (10 + 10 * min(1, max(0, height)))
        return Int((missed ? full / 2 : full).rounded())
    }

    // MARK: The next one

    /// On to the next problem, or the end.
    mutating func next(known: [String: FormulaKnown], using dice: inout Dice) {
        problem = nil
        outcome = nil
        guard lost.count < Self.losses else { return }
        let build = choose(known, &dice)
        made += 1
        recent.append(build.id)
        let formula = build.formula
        let makers = build.makers.map { $0.map { formula.makers[$0] } } ?? formula.makers
        // Some numbers don't come out (a mean that isn't whole): roll again.
        var draft = dice.pick(makers)(&dice)
        while draft.prompt.isEmpty { draft = dice.pick(makers)(&dice) }
        problem = Problem(id: made, build: build, prompt: Self.asked(draft.prompt), figure: draft.figure, names: build.names(level, using: &dice),
                          tray: build.tray.shuffled(using: &dice), filled: Array(repeating: nil, count: build.pieces.count),
                          fall: Self.fall(stage: stage, slots: build.pieces.count))
    }

    /// The quiz's words, for where there are no answers to pick from.
    static func asked(_ prompt: String) -> String { prompt.replacingOccurrences(of: "Which one equals", with: "What equals") }

    /// One that's due back, or else by chance, the ones they know least likelier.
    private mutating func choose(_ known: [String: FormulaKnown], _ dice: inout Dice) -> FormulaBuild {
        if let i = again.firstIndex(where: { $0.at <= made && $0.id != recent.last }), let build = FormulaBuild.build(again[i].id) {
            again.remove(at: i)
            return build
        }
        let late = Set(recent.suffix(8) + again.map(\.id))
        let list = FormulaBuild.builds(level).filter { !late.contains($0.id) }
        let weights = list.map { build in
            switch known[build.id]?.standing ?? .new {
            case .missed: 6
            case .learning: 3
            case .new: 2
            case .mastered: 1
            }
        }
        var at = dice.int(0...(weights.reduce(0, +) - 1))
        for (build, w) in zip(list, weights) {
            if at < w { return build }
            at -= w
        }
        return list[0]
    }

    // MARK: Time

    mutating func step(_ dt: Double) -> [Event] {
        guard outcome == nil, dt > 0, let fall = problem?.fall else { return [] }
        return drop(dt / fall)
    }

    private mutating func drop(_ by: Double) -> [Event] {
        guard let now = problem else { return [] }
        problem?.y = min(1, now.y + by)
        guard now.y + by >= 1 else { return [] }
        outcome = .solvedByEinstein
        lost.append(now.build.id)
        comeBack(now.build.id)
        return [.einstein]
    }

    private mutating func comeBack(_ id: String) {
        again.removeAll { $0.id == id }
        again.append((id, made + Self.backAfter))
    }

    // MARK: Playing

    mutating func pick(_ name: String) -> [Event] {
        guard outcome == nil, let now = problem, !now.isPicked, !now.ruledOut.contains(name) else { return [] }
        guard name != now.build.id else {
            problem?.isPicked = true
            return [.picked]
        }
        problem?.ruledOut.insert(name)
        problem?.isMissed = true
        return [.wrongPick] + drop(Self.penalty)
    }

    /// A piece from the tray, into the first slot that's empty. The last one in is the answer.
    mutating func place(_ piece: Int) -> [Event] {
        guard outcome == nil, let now = problem, now.isPicked, now.tray.indices.contains(piece), !now.filled.contains(piece),
              let slot = now.filled.firstIndex(of: nil) else { return [] }
        problem?.filled[slot] = piece
        guard let filled = problem?.filled, !filled.contains(nil) else { return [] }
        let wrong = now.build.wrong(filled.compactMap { $0.map { now.tray[$0] } })
        guard wrong.isEmpty else {
            // The right ones stay where they are.
            for slot in wrong { problem?.filled[slot] = nil }
            problem?.isMissed = true
            return [.wrongBuild] + drop(Self.penalty)
        }
        outcome = .beaten
        let won = Self.points(stage: stage, height: 1 - now.y, missed: now.isMissed)
        points += won
        beaten += 1
        if now.isMissed { comeBack(now.build.id) }
        guard beaten % Self.levelSize == 0 else { return [.beat(points: won)] }
        stage += 1
        return [.beat(points: won), .levelUp(stage)]
    }

    /// Take a piece back off the board.
    mutating func lift(_ slot: Int) {
        guard outcome == nil, problem?.filled.indices.contains(slot) == true else { return }
        problem?.filled[slot] = nil
    }
}
