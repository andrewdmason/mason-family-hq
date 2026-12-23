import Foundation

// Times tables: the facts, how well each is known, and what to ask next.
// Oscar doesn't know his times tables yet (Andrew, 2026-12-23), so this
// teaches them as well as asking: a fact is tried cold first, and only one he
// doesn't have is taught, with a way to work it out. Then it comes back a few
// questions later, again before the round is over, and on later days.
// Speed is the point (Andrew: "get fast and have it built into our muscle
// memory"): a fact isn't known until it's quick, and the slow ones come up more.
// The game is TimesFall.swift; this has the facts, and the practice round.
//
// 7 × 8 and 8 × 7 are one fact, which leaves 66 from 2 × 2 to 12 × 12.

struct TimesFact: Hashable, Identifiable {
    /// The smaller number first.
    let a: Int
    let b: Int
    init(_ x: Int, _ y: Int) { a = min(x, y); b = max(x, y) }

    var id: String { "\(a)x\(b)" }
    var product: Int { a * b }
    var name: String { "\(a) × \(b)" }

    static let numbers = 2...12

    /// The order the tables are met in, easiest first. Each brings fewer new
    /// facts than the last: by the 7s only 7 × 7 is left.
    static let tableOrder = [10, 2, 5, 11, 9, 4, 3, 6, 12, 8, 7]

    /// Every fact, in the order it's met.
    static let all: [TimesFact] = {
        var seen: Set<TimesFact> = []
        return tableOrder.flatMap { table in
            numbers.map { TimesFact(table, $0) }.filter { seen.insert($0).inserted }
        }
    }()

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func fact(_ id: String) -> TimesFact? { byID[id] }

    // MARK: How to work it out

    struct Trick: Equatable {
        /// The table the trick is for, which is the rows of its picture.
        let rows: Int
        let columns: Int
        let text: String
        /// Rows to color apart, when it's done in two pieces.
        var split: Int? = nil
        /// The same, stopping short of the answer: under a fact as it falls.
        var hint = ""
    }

    var trick: Trick {
        // The easier of its two tables, by how simple the trick is.
        let table = [10, 2, 5, 11, 9, 12, 4, 3, 6, 8, 7].first { $0 == a || $0 == b }!
        let n = table == a ? b : a
        func trick(_ text: String, split: Int? = nil, hint: String) -> Trick { Trick(rows: table, columns: n, text: text, split: split, hint: hint) }
        switch table {
        case 10: return trick("Ten times a number: put a 0 on the end. \(n) becomes \(10 * n).", hint: "\(n), then a 0")
        case 2: return trick("Double it. \(n) + \(n) = \(2 * n).", split: 1, hint: "\(n) + \(n)")
        case 5: return trick("Half of 10 × \(n). Half of \(10 * n) is \(5 * n).", hint: "Half of \(10 * n)")
        case 11 where n < 10: return trick("Write the \(n) twice: \(11 * n).", hint: "\(n), twice")
        case 11: return trick("10 × \(n) is \(10 * n). One more \(n) makes \(11 * n).", split: 10, hint: "\(10 * n) + \(n)")
        case 9: return trick("10 × \(n) is \(10 * n). Take one \(n) away: \(9 * n).", hint: "\(10 * n) − \(n)")
        case 12: return trick("10 × \(n) is \(10 * n), and 2 × \(n) is \(2 * n). Together, \(12 * n).", split: 10, hint: "\(10 * n) + \(2 * n)")
        case 4: return trick("Double it, then double again: \(n), \(2 * n), \(4 * n).", split: 2, hint: "\(2 * n) + \(2 * n)")
        case 3: return trick("2 × \(n) is \(2 * n). One more \(n) makes \(3 * n).", split: 2, hint: "\(2 * n) + \(n)")
        case 6: return trick("5 × \(n) is \(5 * n). One more \(n) makes \(6 * n).", split: 5, hint: "\(5 * n) + \(n)")
        case 8: return trick("Double it three times: \(n), \(2 * n), \(4 * n), \(8 * n).", split: 4, hint: "\(4 * n) + \(4 * n)")
        default: return trick("5 × \(n) is \(5 * n), and 2 × \(n) is \(2 * n). Together, \(7 * n).", split: 5, hint: "\(5 * n) + \(2 * n)")
        }
    }
}

/// How well one fact is known. Sent to the website whole; the one changed last wins.
struct TimesKnown: Codable, Hashable {
    /// 0 not met, 1 learning, 2 nearly, 3 and up known: right and quick on different days.
    var stage = 0
    var seen = 0
    var missed = 0
    /// The day it's next up for review.
    var due = ""
    /// The last day it went up or was missed. It goes up once a day at most.
    var moved = ""
    /// How long a right answer takes, lately, in milliseconds; 0 before there's been one.
    var ms = 0
    /// When it last changed, in milliseconds since 1970.
    var at = 0

    enum Standing: Int { case new, learning, nearly, known }
    var standing: Standing { Standing(rawValue: min(max(stage, 0), 3))! }

    /// Days until it's asked again, by stage.
    private static let wait = [0, 1, 1, 3, 6, 12]

    var isSlow: Bool { ms > TimesRules.quickMs }

    /// `took` is how long a right answer took.
    mutating func answered(right: Bool, quick: Bool, took: Int = 0, on day: String, at now: Date = .now) {
        let first = stage == 0
        seen += 1
        at = Int(now.timeIntervalSince1970 * 1000)
        guard right else {
            missed += 1
            stage = 1
            moved = day
            due = day
            return
        }
        if took > 0 { ms = ms == 0 ? took : (2 * ms + took) / 3 }
        if first {
            // Known already, by the look of it: one more quick one another day settles it.
            stage = quick ? 2 : 1
            moved = day
        } else if quick, moved < day {
            stage = min(stage + 1, 5)
            moved = day
        }
        // Right but slow is working it out, not knowing it: again tomorrow.
        due = VocabDay.add(day, quick ? Self.wait[stage] : 1)
    }
}

/// One question: the fact, and which way round it's put.
struct TimesCard: Equatable {
    enum Form: Equatable { case product, factor }
    let fact: TimesFact
    let left: Int
    let right: Int
    /// `.factor` is 7 × ? = 56, the way division needs it.
    var form = Form.product
    /// Back again because it was missed this round.
    var isAgain = false

    var answer: Int { form == .product ? fact.product : right }
    var solved: String { "\(left) × \(right) = \(fact.product)" }
    /// A nudge that stops short of the answer.
    var hint: String { form == .product ? fact.trick.hint : "How many \(left)s in \(fact.product)?" }
    var spoken: String {
        form == .product ? "\(left) times \(right)" : "\(left) times what is \(fact.product)?"
    }
    /// The time an answer has to beat to count as known by heart, typing and all.
    var quickMs: Int { form == .product ? TimesRules.quickMs : TimesRules.quickMs + 1500 }

    init(_ fact: TimesFact, flipped: Bool, form: Form = .product, isAgain: Bool = false) {
        self.fact = fact
        left = flipped ? fact.b : fact.a
        right = flipped ? fact.a : fact.b
        self.form = form
        self.isAgain = isAgain
    }

    /// What went wrong, when the answer they gave says.
    func why(_ typed: Int) -> String? {
        if form == .factor { return typed == 0 ? nil : "\(left) × \(typed) is \(left * typed), not \(fact.product)." }
        if typed == left + right { return "\(typed) is \(left) + \(right). This one is times: \(left) groups of \(right)." }
        if typed >= 10, String(String(typed).reversed()) == String(answer) { return "Right digits, wrong way round." }
        // A neighbour in either table: how far off it is says what to do.
        let near = [(left, right), (right, left)].compactMap { table, n -> (table: Int, n: Int, off: Int)? in
            guard typed > 0, typed % table == 0, abs(typed / table - n) <= 2 else { return nil }
            return (table, n, n - typed / table)
        }.min { abs($0.off) < abs($1.off) }
        guard let near else { return nil }
        let count = abs(near.off) == 1 ? "one \(near.table)" : "two \(near.table)s"
        return "\(typed) is \(near.table) × \(near.n - near.off). That's \(count) too \(near.off > 0 ? "few" : "many")."
    }
}

enum TimesRules {
    /// Questions to a round, before the last of the missed ones.
    static let roundSize = 20
    /// By heart, typing and all: any longer is working it out.
    static let quickMs = 3000
    /// New facts he turned out not to know, in one round: any more don't stick.
    static let teachPerRound = 3
    /// Facts being learned at once before new ones wait.
    static let learningAtOnce = 10

    static func count(_ known: [String: TimesKnown]) -> Int {
        TimesFact.all.filter { known[$0.id]?.standing == .known }.count
    }

    /// How each fact they've met compares with the rest of theirs: 0 for their best, 1 for their
    /// worst, by how long it takes and how often it's missed. Against their own, so there's always
    /// something to work on, however quick they get; facts that are level come out level.
    static func weakness(_ known: [String: TimesKnown]) -> [String: Double] {
        let scores = known.filter { $0.value.seen > 0 }.mapValues { k in
            Double(k.ms == 0 ? 8000 : k.ms) * (1 + Double(k.missed) / Double(k.seen))
        }
        let order = scores.values.sorted()
        var below: [Double: Int] = [:]
        for (i, score) in order.enumerated() where below[score] == nil { below[score] = i }
        return scores.mapValues { Double(below[$0]!) / Double(max(1, order.count - 1)) }
    }
}

/// A round: it picks each question as it goes, by how the last ones went.
struct TimesRound {
    private(set) var asked = 0
    private var again: [(fact: TimesFact, at: Int, last: Bool)] = []
    private var recent: [TimesFact] = []
    private var used: Set<TimesFact> = []
    private var taught: Set<TimesFact> = []
    private var lastWasFresh = false
    let day: String

    init(day: String) { self.day = day }

    /// Extra questions at the end are the missed ones, and there's a limit to those too.
    var isOver: Bool { asked >= TimesRules.roundSize + 6 || (asked >= TimesRules.roundSize && again.isEmpty) }

    mutating func next(_ known: [String: TimesKnown], using dice: inout Dice) -> TimesCard? {
        guard !isOver else { return nil }
        let last = recent.last
        if let i = again.firstIndex(where: { ($0.at <= asked || asked >= TimesRules.roundSize) && $0.fact != last }) ?? (asked >= TimesRules.roundSize ? again.indices.first : nil) {
            return card(again[i].fact, known, isAgain: true, using: &dice)
        }
        func stage(_ f: TimesFact) -> Int { known[f.id]?.stage ?? 0 }
        // The shakiest first, and of those the ones they're worst at.
        let weak = TimesRules.weakness(known)
        func order(_ x: TimesFact, _ y: TimesFact) -> Bool {
            (stage(x), -(weak[x.id] ?? 0), known[x.id]?.at ?? 0) < (stage(y), -(weak[y.id] ?? 0), known[y.id]?.at ?? 0)
        }
        let waiting = Set(again.map(\.fact))
        let met = TimesFact.all.filter { stage($0) > 0 && !waiting.contains($0) }
        let due = met.filter { !used.contains($0) && known[$0.id]!.due <= day }.sorted(by: order)
        let learning = met.filter { stage($0) == 1 }.count + waiting.count
        let fresh = TimesFact.all.first { stage($0) == 0 && !waiting.contains($0) }
        let roomForNew = taught.count < TimesRules.teachPerRound && learning < TimesRules.learningAtOnce
        if let fresh, roomForNew, due.isEmpty || !lastWasFresh {
            lastWasFresh = true
            return card(fresh, known, using: &dice)
        }
        lastWasFresh = false
        // Then what's due, the shakiest first; then the rest, those not asked yet this round before any repeats.
        let rest = met.filter { !recent.suffix(3).contains($0) }.sorted(by: order)
        guard let pick = due.first ?? rest.first(where: { !used.contains($0) }) ?? rest.randomElement(using: &dice)
                ?? met.filter({ $0 != last }).randomElement(using: &dice)
                ?? again.first?.fact ?? fresh ?? met.first else { return nil }
        return card(pick, known, isAgain: waiting.contains(pick), using: &dice)
    }

    private mutating func card(_ fact: TimesFact, _ known: [String: TimesKnown], isAgain: Bool = false, using dice: inout Dice) -> TimesCard {
        asked += 1
        used.insert(fact)
        recent.append(fact)
        let missing = !isAgain && (known[fact.id]?.stage ?? 0) >= 3 && dice.int(1...3) == 1
        return TimesCard(fact, flipped: dice.int(0...1) == 1, form: missing ? .factor : .product, isAgain: isAgain)
    }

    /// How that one went. A miss comes back two questions on, and once more after that.
    mutating func answered(_ card: TimesCard, right: Bool) {
        let i = again.firstIndex { $0.fact == card.fact }
        if !right {
            if let i { again.remove(at: i) }
            again.append((card.fact, asked + 2, false))
            taught.insert(card.fact)
        } else if let i {
            let wasLast = again.remove(at: i).last
            // (Not at the end of the round, when it'd be the same question straight away.)
            if !wasLast, asked < TimesRules.roundSize { again.append((card.fact, asked + 5, true)) }
        }
    }
}
