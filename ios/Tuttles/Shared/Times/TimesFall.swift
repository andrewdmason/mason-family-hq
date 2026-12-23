import Foundation

// Times tables' game (Andrew, 2026-12-23): facts fall down the screen and the
// answer has to be typed before one reaches the bottom. Ten right is a level,
// and each level is faster and brings harder tables; like Tetris, it can be
// started at any of the first ten, where every answer's worth more. It goes on
// until one lands. The rules are all here, a step at a time, with no clock or
// screen of their own.

enum TimesLevels {
    /// The levels there are to start at. It goes on past them, only faster.
    static let starts = 1...10
    /// Right answers to a level.
    static let size = 10

    /// The tables each level brings, on top of the ones before.
    private static let tables: [[Int]] = [[10, 2], [5], [11, 9], [4, 3], [6], [12], [8], [7]]

    /// What a level's about, for picking one.
    static func name(_ level: Int) -> String {
        switch level {
        case 1...tables.count: tables[level - 1].sorted().map { "×\($0)" }.joined(separator: " and ")
        case 9: "Everything"
        default: "Everything, and missing numbers"
        }
    }

    /// Seconds from the top to the bottom. Meant to get hard fast, as Tetris does (Andrew, 2026-12-23):
    /// by 8 there's only time for an answer known by heart, and nobody lasts long past 10. The first
    /// used to be two levels slower, "just like way too slow" (Andrew, the same day).
    static func fall(_ level: Int) -> Double {
        let first = [5.2, 4.5, 3.9, 3.35, 2.85, 2.4, 2.05, 1.75]
        if level <= first.count { return first[max(1, level) - 1] }
        return max(1, 1.75 * pow(0.92, Double(level - first.count)))
    }

    /// The most falling at once.
    static func atOnce(_ level: Int) -> Int { level < 4 ? 2 : 3 }

    /// Facts that can come up at a level, and the ones it brings.
    static func facts(_ level: Int) -> [TimesFact] {
        let open = tables.prefix(level).flatMap { $0 }
        return TimesFact.all.filter { open.contains($0.a) || open.contains($0.b) }
    }
    static func new(_ level: Int) -> [TimesFact] {
        let before = Set(facts(level - 1))
        return facts(level).filter { !before.contains($0) }
    }

    /// What an answer's worth: more the higher the level, and up to twice as
    /// much the higher up it's caught. Half once it's had its hint.
    static func points(level: Int, height: Double, helped: Bool) -> Int {
        let full = Double(level) * (10 + 10 * min(1, max(0, height)))
        return Int((helped ? full / 2 : full).rounded())
    }
}

struct TimesFall {
    struct Drop: Identifiable, Equatable {
        let id: Int
        let card: TimesCard
        /// Where across the screen, 0 to 1.
        let x: Double
        /// How far down, 0 at the top to 1, landed.
        var y = 0.0
        /// Seconds this one takes to fall.
        let fall: Double
        /// It gets a hint halfway down: it isn't one they know yet.
        let isLearning: Bool
        var showsHint = false
        /// Answered wrong while it fell: already counted as a miss.
        var isMissed = false
        /// When it was theirs to answer: when it appeared, or when the one before it went.
        var since: Double
    }

    enum Event: Equatable {
        case hit(Drop, points: Int)
        case wrong(Drop)
        case levelUp(Int)
        case landed(Drop)
        /// What to put down for a fact: right or not, and how long it took.
        case counted(TimesCard, right: Bool, ms: Int)
    }

    let start: Int
    private(set) var level: Int
    private(set) var points = 0
    private(set) var cleared = 0
    private(set) var drops: [Drop] = []
    private(set) var isOver = false
    private var time = 0.0
    private var made = 0
    private var nextAt = 0.6
    private var recent: [TimesFact] = []
    /// Missed or helped, and the drop number it comes back at.
    private var again: [(fact: TimesFact, at: Int)] = []
    /// Facts that turned out not to be known, this game.
    private var taught: Set<TimesFact> = []

    /// New facts in one game that they turn out not to know: any more don't stick.
    static let teachPerGame = 4
    /// How far everything drops for a wrong answer, so guessing doesn't pay.
    static let penalty = 0.07
    static let hintAt = 0.4
    /// How often one of their worst comes up from outside the level.
    static let worstEvery = 5

    init(start: Int) {
        self.start = start
        level = start
    }

    /// Right answers towards the next level.
    var inLevel: Int { cleared % TimesLevels.size }
    /// The one nearest the bottom.
    var lowest: Drop? { drops.max { $0.y < $1.y } }
    /// The most digits an answer on the screen has: typing that many is an answer.
    var digits: Int { drops.map { String($0.card.answer).count }.max() ?? 2 }

    // MARK: Time

    mutating func step(_ dt: Double, known: [String: TimesKnown], day: String, using dice: inout Dice) -> [Event] {
        guard !isOver, dt > 0 else { return [] }
        time += dt
        for i in drops.indices {
            drops[i].y += dt / drops[i].fall
            if drops[i].isLearning, drops[i].y >= Self.hintAt { drops[i].showsHint = true }
        }
        if let landed = lowest, landed.y >= 1 {
            isOver = true
            // One they know, that came down too fast for anybody: that says nothing about whether they know it.
            let hadNoTime = (known[landed.card.fact.id]?.standing == .known) && (time - landed.since) * 1000 < Double(landed.card.quickMs)
            let counted: [Event] = landed.isMissed || hadNoTime ? [] : [.counted(landed.card, right: false, ms: 0)]
            return counted + [.landed(landed)]
        }
        if time >= nextAt, drops.count < TimesLevels.atOnce(level) { drop(known, day, &dice) }
        return []
    }

    private mutating func drop(_ known: [String: TimesKnown], _ day: String, _ dice: inout Dice) {
        let fact = pick(known, day, &dice)
        let standing = known[fact.id] ?? TimesKnown()
        var card = TimesCard(fact, flipped: dice.int(0...1) == 1)
        if level >= 10, standing.stage >= 2, dice.int(1...3) == 1 {
            // (Not when its answer would clash with another's, as in `fits`.)
            let turned = TimesCard(fact, flipped: dice.int(0...1) == 1, form: .factor)
            if !drops.contains(where: { Self.clash($0.card.answer, turned.answer) }) { card = turned }
        }
        let isLearning = standing.stage <= 1
        // Not on top of one that's only just started down.
        let lanes = [0.0, 0.5, 1.0].filter { x in !drops.contains { $0.x == x && $0.y < 0.35 } }
        let x = lanes.filter { $0 != drops.last?.x }.randomElement(using: &dice) ?? lanes.first ?? 0.5
        made += 1
        drops.append(Drop(id: made, card: card,
                          // One they're still learning comes down slower, on the early levels.
                          x: x, fall: TimesLevels.fall(level) * (isLearning && level <= 3 ? 1.3 : 1), isLearning: isLearning,
                          since: time))
        recent.append(fact)
        nextAt = time + TimesLevels.fall(level) * 0.5
    }

    /// The next fact: one that's due back this game, or else by chance, the ones
    /// they're worst at and this level's own likelier than the rest. One in
    /// five is one of their worst from a table this level doesn't have yet.
    private mutating func pick(_ known: [String: TimesKnown], _ day: String, _ dice: inout Dice) -> TimesFact {
        let open = TimesLevels.facts(level), new = Set(TimesLevels.new(level))
        func fits(_ f: TimesFact) -> Bool {
            !drops.contains { $0.card.fact == f || Self.clash($0.card.answer, f.product) }
        }
        if let i = again.firstIndex(where: { $0.at <= made && $0.fact != recent.last && fits($0.fact) }) { return again.remove(at: i).fact }
        let waiting = Set(again.map(\.fact)), late = Set(recent.suffix(5))
        func free(_ f: TimesFact) -> Bool { fits(f) && !waiting.contains(f) && !late.contains(f) }
        let weak = TimesRules.weakness(known)
        if dice.int(1...Self.worstEvery) == 1 {
            let here = Set(open)
            let worst = TimesFact.all.filter { f in
                guard let k = known[f.id], !here.contains(f), (weak[f.id] ?? 0) >= 0.67 else { return false }
                return (k.standing != .known || k.isSlow) && free(f)
            }
            if let fact = worst.randomElement(using: &dice) { return fact }
        }
        let list = open.filter(free)
        func weight(_ f: TimesFact) -> Int {
            let k = known[f.id] ?? TimesKnown()
            if k.stage == 0 { return taught.count >= Self.teachPerGame ? 0 : new.contains(f) ? 12 : 6 }
            var w = 3 + Int((9 * (weak[f.id] ?? 0)).rounded())
            if k.stage == 1 { w += 3 }
            if k.due <= day { w += 4 }
            if new.contains(f) { w *= 2 }
            return w
        }
        let weights = list.map(weight), all = weights.reduce(0, +)
        guard all > 0 else { return list.randomElement(using: &dice) ?? open.filter { fits($0) }.randomElement(using: &dice) ?? open[0] }
        var at = dice.int(0...(all - 1))
        for (fact, w) in zip(list, weights) {
            if at < w { return fact }
            at -= w
        }
        return list[0]
    }

    /// An answer that starts another on the screen (4 and 48) would go off halfway through typing it.
    private static func clash(_ a: Int, _ b: Int) -> Bool { String(a).hasPrefix(String(b)) || String(b).hasPrefix(String(a)) }

    // MARK: Answers

    /// Does what's typed so far answer one of them already?
    func answers(_ typed: Int) -> Bool { drops.contains { $0.card.answer == typed } }

    mutating func answer(_ typed: Int) -> [Event] {
        guard !isOver, let lowest else { return [] }
        guard let hit = drops.filter({ $0.card.answer == typed }).max(by: { $0.y < $1.y }) else {
            // Wrong: everything slips down, and the lowest is the one it was for.
            for i in drops.indices { drops[i].y = max(drops[i].y, min(0.96, drops[i].y + Self.penalty)) }
            let i = drops.firstIndex { $0.id == lowest.id }!
            drops[i].showsHint = true
            guard !drops[i].isMissed else { return [.wrong(drops[i])] }
            drops[i].isMissed = true
            comeBack(lowest.card.fact)
            return [.counted(lowest.card, right: false, ms: 0), .wrong(drops[i])]
        }
        drops.removeAll { $0.id == hit.id }
        let won = TimesLevels.points(level: level, height: 1 - hit.y, helped: hit.showsHint)
        points += won
        cleared += 1
        var events: [Event] = [.hit(hit, points: won)]
        if !hit.isMissed {
            // With the hint up it's working it out, however fast that was.
            let ms = Int((time - hit.since) * 1000)
            events.append(.counted(hit.card, right: true, ms: hit.showsHint ? max(ms, hit.card.quickMs + 1) : ms))
            if hit.showsHint { comeBack(hit.card.fact) }
        }
        for i in drops.indices { drops[i].since = time }
        if drops.isEmpty { nextAt = min(nextAt, time + 0.3) }
        if cleared % TimesLevels.size == 0 {
            level += 1
            events.append(.levelUp(level))
        }
        return events
    }

    private mutating func comeBack(_ fact: TimesFact) {
        taught.insert(fact)
        again.removeAll { $0.fact == fact }
        again.append((fact, made + 3))
    }
}
