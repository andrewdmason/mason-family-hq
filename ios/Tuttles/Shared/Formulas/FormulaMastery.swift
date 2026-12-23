import Foundation

// When a formula counts as mastered, and how many to do today. Mastered is
// right on the first try on three different days, with more time between each,
// and a miss starts the count over (Andrew, 2026-12-23: "over some period of
// time, they're able to get the questions right reliably"). So one they know
// already takes three questions over four days and then all but goes away, and
// the day's amount shrinks as they're mastered.
//
// The website works out the day's amount too, for the Parent Dashboard
// (formulaToday in src/lib/tuttles/formulas.ts): change one, change both.

/// How well one formula is known. Sent to the website whole; the one changed last wins.
struct FormulaKnown: Codable, Hashable {
    /// Days in a row it was right on the first try. Mastered from three.
    var right = 0
    var seen = 0
    var missed = 0
    /// The last day it was asked for the count, and the day it's next up.
    var day = ""
    var due = ""
    /// Missed on `day` and not asked again yet: the day isn't done till it has been.
    var owed = false
    /// When it last changed, in milliseconds since 1970.
    var at = 0

    enum Standing: Int, CaseIterable { case new, missed, learning, mastered }
    var standing: Standing { seen == 0 ? .new : right == 0 ? .missed : right < FormulaRules.masteredDays ? .learning : .mastered }

    /// Days until it's asked again, by how many in a row.
    private static let wait = [1, 1, 2, 5, 7, 14]

    mutating func answered(firstTry: Bool, on today: String, at now: Date = .now) {
        let again = owed && day == today
        seen += 1
        if !firstTry { missed += 1 }
        at = Int(now.timeIntervalSince1970 * 1000)
        // Back again after a miss: they've just been shown how, so it only settles the day.
        if again {
            owed = false
            return
        }
        // Before it's due (a short day filled up, or extra practice): right
        // counts toward the day but says nothing new; a miss does.
        if firstTry, seen > 1, due > today {
            day = today
            return
        }
        right = firstTry ? right + 1 : 0
        owed = !firstTry
        day = today
        due = VocabDay.add(today, Self.wait[min(right, Self.wait.count - 1)])
    }
}

extension FormulaKnown {
    private enum CodingKeys: String, CodingKey { case right, seen, missed, day, due, owed, at }
    /// How it was kept before mastery (until 2026-12-24).
    private enum OldKeys: String, CodingKey { case asked, streak, last }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard !c.contains(.right) else {
            self.init(right: try c.decode(Int.self, forKey: .right), seen: try c.decode(Int.self, forKey: .seen),
                      missed: try c.decode(Int.self, forKey: .missed), day: try c.decode(String.self, forKey: .day),
                      due: try c.decode(String.self, forKey: .due), owed: try c.decode(Bool.self, forKey: .owed),
                      at: try c.decode(Int.self, forKey: .at))
            return
        }
        // It didn't keep which days, so however many in a row count as one.
        let old = try decoder.container(keyedBy: OldKeys.self)
        let streak = try old.decode(Int.self, forKey: .streak)
        self.init(right: min(streak, 1), seen: try old.decode(Int.self, forKey: .asked), missed: streak == 0 ? 1 : 0)
        if let last = try old.decodeIfPresent(Date.self, forKey: .last) {
            day = MathStore.day(last)
            due = VocabDay.add(day, 1)
            at = Int(last.timeIntervalSince1970 * 1000)
        }
    }
}

/// The day's formulas: how many there are and how many are done.
struct FormulaToday: Hashable {
    let done: Int
    let total: Int
    var left: Int { max(0, total - done) }
    var isDone: Bool { left == 0 }
    /// About how long what's left takes.
    var minutesLeft: Int { FormulaRules.minutes(left) }
}

enum FormulaRules {
    /// Different days in a row, right on the first try.
    static let masteredDays = 3
    /// The most a day asks for, about five minutes' worth, and the fewest, so
    /// the mastered ones stay that way.
    static let mostADay = 15
    static let fewestADay = 3
    /// Of those, how many are kept for ones not met yet, so what they don't
    /// know comes to light early.
    static let roomForNew = 7
    /// Questions to an extra quiz.
    static let quizSize = 10
    static let secondsEach = 20
    /// The five minutes a day that was the goal before mastery, for the Parent Dashboard's days back then.
    static let dailyMinutes = 5
    static let dailyMs = dailyMinutes * 60_000

    static func minutes(_ questions: Int) -> Int { (questions * secondsEach + 59) / 60 }

    static func today(_ level: VocabLevel, known: [String: FormulaKnown], on today: String) -> FormulaToday {
        let states = FormulaSheet.formulas(level).map { known[$0.id] ?? FormulaKnown() }
        let asked = states.filter { $0.seen > 0 && $0.day == today }
        let open = states.filter { !($0.seen > 0 && $0.day == today) }
        let due = open.filter { $0.seen == 0 || $0.due <= today }.count
        let more = max(0, min(mostADay - asked.count, max(due, fewestADay - asked.count), open.count))
        return FormulaToday(done: asked.filter { !$0.owed }.count, total: asked.count + more)
    }

    /// What's left of the day: the ones up again and the ones not met, the
    /// missed first, in no particular order, then any missed today to do again.
    static func quiz(_ level: VocabLevel, known: [String: FormulaKnown], on today: String, using dice: inout Dice) -> [FormulaQuestion] {
        let all = FormulaSheet.formulas(level).shuffled(using: &dice)
        func state(_ f: Formula) -> FormulaKnown { known[f.id] ?? FormulaKnown() }
        let asked = all.filter { state($0).seen > 0 && state($0).day == today }
        let open = all.filter { !(state($0).seen > 0 && state($0).day == today) }
        let day = Self.today(level, known: known, on: today)
        let room = day.total - asked.count

        let fresh = open.filter { state($0).standing == .new }
        // Longest waiting first, the missed ahead of the rest.
        let met = open.filter { state($0).standing != .new }.sorted {
            (state($0).standing == .missed ? 0 : 1, state($0).due) < (state($1).standing == .missed ? 0 : 1, state($1).due)
        }
        let due = met.filter { state($0).due <= today }
        let news = min(fresh.count, max(room - due.count, min(room, roomForNew)))
        let picked = Array(fresh.prefix(news)) + met.prefix(max(0, room - news))
        let again = asked.filter { state($0).owed }
        return (picked.shuffled(using: &dice) + again).map { question($0, state($0), using: &dice) }
    }

    /// More, once the day's are done: whatever isn't mastered, the least known first.
    static func extra(_ level: VocabLevel, known: [String: FormulaKnown], using dice: inout Dice) -> [FormulaQuestion] {
        func state(_ f: Formula) -> FormulaKnown { known[f.id] ?? FormulaKnown() }
        let all = FormulaSheet.formulas(level).shuffled(using: &dice)
        let order = all.sorted { (state($0).right, state($0).at) < (state($1).right, state($1).at) }
        return order.prefix(quizSize).map { question($0, state($0), using: &dice) }
    }

    /// The first time, which formula it is; after that, using it, so it can't
    /// be mastered by its looks. A mastered one is now and then asked for again.
    static func question(_ formula: Formula, _ state: FormulaKnown, using dice: inout Dice) -> FormulaQuestion {
        let recall = switch state.standing {
        case .new: true
        case .missed: dice.int(1...2) == 1
        case .learning: false
        case .mastered: dice.int(1...3) == 1
        }
        return formula.question(recall: recall, using: &dice)
    }

    static func mastered(_ level: VocabLevel, known: [String: FormulaKnown]) -> Int {
        FormulaSheet.formulas(level).filter { known[$0.id]?.standing == .mastered }.count
    }
}
