import Foundation

// What the games pay. Coins and gems are spent on the house (Shared/House):
// one purse for Vocab and Math. Gems buy its rooms and coins what goes in
// them (Andrew, 2026-11-29; HouseCatalog.roomPrice). Coins are for things done well, never for time
// spent, and the numbers are small (Andrew, 2026-11-26: "divide everything by
// 10"). A good day of both games is about 300 coins: Vocab's fifty questions are
// four or five chests of twelve, 60 to 100; Math's day of runs about 1,700 stars, 170 coins.
//
// Vocab pays only by the chest at the end of a session, and what it wins
// waits until the day's questions are done (HouseStore.collect). A chest
// still waiting at midnight is lost; a boss (once ever) waits for the next
// day the questions are done.
//
// Math pays by the stars of a run: the run's only score. 10 stars are a coin.
//
// Reading pays by the passage, once each, straight in (Andrew, 2026-11-30):
// every answer right is a gold chest, 100 coins and a gem; one wrong is
// silver, 50; anything less is bronze, 25 (ReadingChest). The day's three
// passages done is 50 more, once a day.
//
// A gem is for something hard: a boss beaten in Vocab (the parents), ten more words mastered (the kids), a strong day in Math
// (the day's 20 with at least 15 right, once a day).
//
// The best of it pays the most (Andrew, 2026-11-27: "exceptional performance
// should come with exceptional rewards"). Doing well is about 300 a day;
// doing everything right is more like twice that, and a second gem:
// - Vocab: a session with every answer right is a perfect chest, 30 not 20.
//   The day's questions done with every chest gold but for one silver at
//   most (and at least five of them) is a golden day: a gem and 100 coins.
// - Math: right answers in a row multiply up to ×3 (the ninth in a row), not
//   ×2. The day's first 20 all right is a perfect day: a gem more than the
//   strong day's, and 100 coins. A run with more stars than ever before pays
//   its coins twice (up to 300 more), once a day.

/// Coins and gems won in Vocab, waiting for the purse to take them. The key
/// is what it was for, so nothing is paid twice.
struct VocabEarning: Codable, Hashable {
    let key: String
    let coins: Int
    let gems: Int
    /// The day it was won. Nil: from before the coins waited, so it's dropped.
    var day: String? = nil

    /// Won the once, so it waits for any day the questions are done: a boss's, or ten more words mastered.
    var waits: Bool { key.hasPrefix("boss:") || key.hasPrefix("mastered:") }
    /// Paid the moment it's won, done with the day's questions or not: a two-minute stretch, which is for a day they're finding long.
    var atOnce: Bool { key.hasPrefix("stretch:") }
}

enum VocabPay {
    static let bossCoins = 50
    /// Two minutes more of a day not finished yet (VocabNudges.swift; Andrew, 2026-12-27).
    static let stretchCoins = 10
    static func stretch(_ id: UUID, day: String) -> VocabEarning {
        VocabEarning(key: "stretch:\(id.uuidString.lowercased())", coins: stretchCoins, gems: 0, day: day)
    }
    /// The kids', who have words to master in place of the bosses: every ten more pays what a boss does.
    static let masteredEvery = 10
    static func mastered(_ n: Int, level: VocabLevel, day: String) -> VocabEarning {
        VocabEarning(key: "mastered:\(level.rawValue):\(n)", coins: bossCoins, gems: 1, day: day)
    }
    /// A gold chest with every answer right.
    static let perfectCoins = 30
    /// A golden day: the day's questions done with at least this many chests, all
    /// of them gold but for one silver at most.
    static let goldenChests = 5
    static let goldenCoins = 100
    static let goldenHint = "Gold chests all day, one silver allowed, with the day's questions done, is a gem."

    /// What a chest holds. A session is twelve questions (2026-12-04; it was
    /// 25), so a day is about twice as many chests as it was,
    /// and each holds half what it did: wood 10, silver 25, gold 40, perfect 60.
    static func bonus(_ chest: VocabChest) -> Int {
        switch chest {
        case .wood: 5
        case .silver: 12
        case .gold: 20
        }
    }

    /// What a chest holds: a perfect one more than gold.
    static func coins(_ chest: VocabChest, perfect: Bool) -> Int {
        chest == .gold && perfect ? perfectCoins : bonus(chest)
    }

    static func chestKey(_ session: String) -> String { "chest:\(session)" }
    static func bossKey(_ stage: Int) -> String { "boss:\(stage)" }

    static func goldenKey(_ day: String) -> String { "vocabgold:\(day)" }

    static func chest(_ chest: VocabChest, perfect: Bool = false, session: String, day: String) -> VocabEarning {
        VocabEarning(key: chestKey(session), coins: coins(chest, perfect: perfect), gems: 0, day: day)
    }

    /// Whether a day's chests make it a golden day: enough of them, and every
    /// one gold but for a silver at most. (With twice the chests in a day, all
    /// of them gold would be about half as likely as it was.)
    static func golden(_ chests: [VocabChest]) -> Bool {
        chests.count >= goldenChests && !chests.contains(.wood) && chests.filter { $0 != .gold }.count <= 1
    }

    static func boss(stage: Int, day: String) -> VocabEarning {
        VocabEarning(key: bossKey(stage), coins: bossCoins, gems: 1, day: day)
    }

    /// Whether something won is still to be paid on `today`: a chest only on
    /// the day it was won, a boss whenever.
    static func stillGood(_ earning: VocabEarning, today: String) -> Bool {
        guard let day = earning.day else { return false }
        return earning.waits || day == today
    }
}

enum ReadingPay {
    /// A passage is paid for once, the first time it's marked.
    static func key(_ passage: String) -> String { "reading:\(passage)" }
    /// The day's three done (ReadingRules.daily): once a day.
    static func dayKey(_ day: String) -> String { "readingday:\(day)" }
    static let dayCoins = 50
}

/// A likely stanine raised (Sections/Raise.swift): two or three times a kid between now and the test, going by how
/// they've done, so more than any one day's prize (Andrew, 2026-12-23: a gem and some coins).
enum RaisePay {
    static let coins = 250
    static let gems = 1
}

enum MathPay {
    /// Right answers, of the day's 20, that make it a strong day.
    static let strongDay = 15
    static func gemKey(_ day: String) -> String { "mathgem:\(day)" }
    /// The day's first 20 all right: a second gem, and these coins.
    static func perfectKey(_ day: String) -> String { "mathperfect:\(day)" }
    static let perfectCoins = 100
    /// A run with the most stars yet pays its coins again, up to this many, once a day.
    static func bestKey(_ day: String) -> String { "mathbest:\(day)" }
    static let bestMost = 300
    static func bestBonus(coins: Int) -> Int { min(max(0, coins), bestMost) }

    /// Stars to a coin.
    static let starsPerCoin = 10
    /// The most a run of right answers multiplies an answer's stars by: the ninth in a row.
    static let streakCap = 3.0

    /// A star picked up on the track: 2 with Double on.
    static func pickup(double: Bool) -> Int { double ? 2 : 1 }

    /// What a right answer pays in stars: 25 to 70 by how hard and how quick
    /// (`left`, the share of its time still to go), times how many in a row
    /// (×1 for the first, a quarter more for each after, up to ×3).
    static func answer(difficulty: Int, left: Double, streak: Int) -> Int {
        let base = 15 + 10 * Double(min(3, max(1, difficulty))) + 25 * max(0, min(1, left))
        let times = min(streakCap, 1 + 0.25 * Double(max(0, streak - 1)))
        return Int((base * times).rounded())
    }

    /// The coins some stars make, and the stars left over for next time.
    static func coins(stars: Int, carried: Int) -> (coins: Int, left: Int) {
        let all = max(0, stars) + max(0, carried)
        return (all / starsPerCoin, all % starsPerCoin)
    }
}

/// Times tables' falling game (Shared/Times/TimesFall.swift): points are its
/// score, and a good game makes coins of them (Andrew, 2026-12-23: "if you do
/// really well, you get coins or gems"). Raised when the game got faster, to
/// pay about what it did before (Andrew, the same day: "Raise the pay").
enum TimesPay {
    /// Points before a game pays anything.
    static let least = 100
    static let pointsPerCoin = 20
    /// The most one game pays.
    static let most = 100
    static func coins(points: Int) -> Int { points < least ? 0 : min(most, points / pointsPerCoin) }

    /// Points in one game that win the day's gem.
    static let gemPoints = 1000
    static func gemKey(_ day: String) -> String { "timesgem:\(day)" }
}
