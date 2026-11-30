import Foundation

// Hearts: how things stand between one of the boys and each of the girls at
// the Huzz House (HuzzHouse.swift), and the rules by which that changes.
//
// It's a slow game. Everything's measured in points, a hundred to a heart,
// ten hearts at most. Points come from talking (a real conversation with
// each girl a day, a few a day in all, and more once the day's practice is
// done), from a present (one a day each), from a favour, and from going out
// somewhere together (one outing a day, and Nana's rule is practice first).
//
// And none of it goes anywhere without his Vocab words (Andrew, 2026-11-30:
// "make it so they need to know vocab words in order to progress with the
// girls"). Every real conversation starts with her saying something that
// has one of his words in it, and three things he could say back: one that
// shows he knows what it means, two that have it wrong. Right, and she
// goes on talking. Wrong, and she's put off: points lost, and that's the
// talk with her for the day. And she has no more hearts for him than words
// she's heard him get right: a heart for every word. What earns the
// most is what would in life: listening, being kind, being funny, telling
// the truth, remembering what she likes. Showing off loses points with
// nearly everyone.
//
// Nothing fades for want of visiting (Andrew, 2026-11-26: no needs or mood
// meters). She says she's missed you, and that's all.
//
// At eight hearts, with three outings behind them and her big conversation
// had, he can ask her to go steady, with a bracelet. One girlfriend at a
// time; a girl who's going steady with his brother is a friend and no more.
// At ten hearts, after dinner at Mom & Dad's, she can move in to his house
// on Avalon.
//
// All of it's kept with the house (HouseState.huzz), so it goes wherever
// the house goes, his brother's phone can see how he's doing, and what was
// done on two devices is put together the way the rest of the house is
// (HouseOp.huzz, done again on the other copy).

/// The way something's said: what a reply is, underneath the words.
enum HuzzTone: String, Codable, CaseIterable {
    case kind, funny, bold, curious, honest, smart, cool, brag
}

/// What she makes of something: a reply, a present, a place.
enum HuzzTaste: Int, Codable, Comparable {
    case dislike = -1, meh = 0, like = 1, love = 2

    static func < (a: HuzzTaste, b: HuzzTaste) -> Bool { a.rawValue < b.rawValue }
}

/// A note from one of them, left at his door the day after.
struct HuzzMail: Codable, Equatable, Identifiable {
    let id: String
    let from: String
    let text: String
    /// The day it arrives.
    let day: String
    var read = false
}

/// How things stand with one of them.
struct HuzzBond: Codable, Equatable {
    var points = 0
    /// The day they met.
    var met: String?
    /// Her own conversations that have been had, by id.
    var talks: [String] = []
    /// What he's told her about himself: the question, and which answer.
    var told: [String: String] = [:]
    /// What he's found out about her, for his book.
    var learned: [String] = []
    /// What she made of each thing he's given her, by the thing.
    var gifts: [String: Int] = [:]
    var given = 0
    var lastGift: String?
    var lastGiftDay: String?
    /// How many times they've been out, where the last time, and when.
    var dates = 0
    var lastDate: String?
    var lastDateDay: String?
    /// Every place they've been together.
    var places: [String] = []
    /// The last day they spoke.
    var seen: String?
    var favours = 0
    /// How many of his Vocab words she's heard him get right: she has no more hearts for him than that.
    var words = 0
    /// Which words (the last few dozen), for his book.
    var known: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = (try? c.decode(Int.self, forKey: .points)) ?? 0
        met = try? c.decode(String.self, forKey: .met)
        talks = (try? c.decode([String].self, forKey: .talks)) ?? []
        told = (try? c.decode([String: String].self, forKey: .told)) ?? [:]
        learned = (try? c.decode([String].self, forKey: .learned)) ?? []
        gifts = (try? c.decode([String: Int].self, forKey: .gifts)) ?? [:]
        given = (try? c.decode(Int.self, forKey: .given)) ?? 0
        lastGift = try? c.decode(String.self, forKey: .lastGift)
        lastGiftDay = try? c.decode(String.self, forKey: .lastGiftDay)
        dates = (try? c.decode(Int.self, forKey: .dates)) ?? 0
        lastDate = try? c.decode(String.self, forKey: .lastDate)
        lastDateDay = try? c.decode(String.self, forKey: .lastDateDay)
        places = (try? c.decode([String].self, forKey: .places)) ?? []
        seen = try? c.decode(String.self, forKey: .seen)
        favours = (try? c.decode(Int.self, forKey: .favours)) ?? 0
        words = (try? c.decode(Int.self, forKey: .words)) ?? 0
        known = (try? c.decode([String].self, forKey: .known)) ?? []
    }

    var hearts: Int { HuzzRules.hearts(points) }
}

/// Everything between one boy and the Huzz House.
struct HuzzState: Codable, Equatable {
    var bonds: [String: HuzzBond] = [:]
    /// Who he's going steady with, and since when.
    var steady: String?
    var since: String?
    /// She's been to dinner at Mom & Dad's.
    var dinner = false
    /// She's moved in to his house, and when.
    var home = false
    var moved: String?
    /// The day of a break-up: nobody's asked again for a few days after.
    var cool: String?
    /// Notes that have come, newest last.
    var mail: [HuzzMail] = []
    /// He's been told how it all works.
    var welcomed = false
    /// What's been done on each of the last few days that's only done once a day: a talk with her ("t:wren"), a
    /// present ("g:wren"), a word ("w:wren"), an outing ("d"), something found ("l") and brought back ("f").
    /// Kept here, not with the house's own things done once (HouseState.done), which only remembers so many.
    var daily: [String: [String]] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bonds = (try? c.decode([String: HuzzBond].self, forKey: .bonds)) ?? [:]
        steady = try? c.decode(String.self, forKey: .steady)
        since = try? c.decode(String.self, forKey: .since)
        dinner = (try? c.decode(Bool.self, forKey: .dinner)) ?? false
        home = (try? c.decode(Bool.self, forKey: .home)) ?? false
        moved = try? c.decode(String.self, forKey: .moved)
        cool = try? c.decode(String.self, forKey: .cool)
        mail = (try? c.decode([HuzzMail].self, forKey: .mail)) ?? []
        welcomed = (try? c.decode(Bool.self, forKey: .welcomed)) ?? false
        daily = (try? c.decode([String: [String]].self, forKey: .daily)) ?? [:]
    }

    /// Whether something that's once a day has been done on a day.
    func did(_ key: String, on day: String) -> Bool { daily[day]?.contains(key) ?? false }

    /// Note something that's once a day. False if it had been. (Only the last few days are kept.)
    @discardableResult
    mutating func mark(_ key: String, on day: String) -> Bool {
        guard !did(key, on: day) else { return false }
        daily[day, default: []].append(key)
        let kept = daily.keys.sorted().suffix(4)
        daily = daily.filter { kept.contains($0.key) || $0.key == day }
        return true
    }

    /// How many real conversations have been had on a day.
    func talks(on day: String) -> Int { daily[day]?.filter { $0.hasPrefix("t:") }.count ?? 0 }

    func bond(_ girl: String) -> HuzzBond { bonds[girl] ?? HuzzBond() }

    /// Everyone he's met, the closest first.
    var met: [String] { bonds.filter { $0.value.met != nil }.sorted { ($0.value.points, $1.key) > ($1.value.points, $0.key) }.map(\.key) }
}

/// How far along things are.
enum HuzzStage: Int, Comparable {
    case stranger, acquaintance, friend, close, crush, steady, home

    static func < (a: HuzzStage, b: HuzzStage) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .stranger: "Just met"
        case .acquaintance: "Getting to know her"
        case .friend: "Friends"
        case .close: "Good friends"
        case .crush: "She likes you"
        case .steady: "Your girlfriend"
        case .home: "Lives with you"
        }
    }
}

enum HuzzRules {
    static let heart = 100
    static let most = 10
    static var top: Int { heart * most }

    static func hearts(_ points: Int) -> Int { min(most, max(0, points) / heart) }

    // What things are worth.
    static func points(reply taste: HuzzTaste, event: Bool = false) -> Int {
        let base: Int
        switch taste {
        case .love: base = 14
        case .like: base = 9
        case .meh: base = 4
        case .dislike: base = -6
        }
        return event ? base * 2 : base
    }

    /// Telling her something about himself: more when it's something they share.
    static let told = 6, shared = 11
    /// She's said something with one of his words in it, at the start of a talk: what it's worth to have understood
    /// her, and what it costs to have got it wrong. And the same for the second word of a day, once Vocab's done.
    static let wordRight = 8, wordWrong = -10
    static let secondRight = 10, secondWrong = -6
    /// As far as her points can go on the words she's heard him get right: a heart for each.
    static func wordCeiling(_ words: Int) -> Int { min(top, (words + 1) * heart - 1) }
    static let favour = 25

    static func points(gift taste: HuzzTaste, again: Bool, birthday: Bool) -> Int {
        var worth: Int
        switch taste {
        case .love: worth = 30
        case .like: worth = 18
        case .meh: worth = 8
        case .dislike: worth = -10
        }
        // The same thing twice running is worth half; anything on her birthday, three times as much.
        if again, worth > 0 { worth /= 2 }
        if birthday, worth > 0 { worth *= 3 }
        return worth
    }

    static func points(date place: HuzzTaste, moment: HuzzTaste, rightTime: Bool, practised: Bool) -> Int {
        var worth = 18
        switch place {
        case .love: worth += 12
        case .dislike: worth -= 8
        default: break
        }
        switch moment {
        case .love: worth += 12
        case .like: worth += 7
        case .meh: worth += 3
        case .dislike: worth -= 6
        }
        if rightTime { worth += 5 }
        if practised { worth += 6 }
        return worth
    }

    /// How many real conversations there are in a day, across the whole house: more once the day's practice is done.
    static func talksADay(vocabDone: Bool, mathDone: Bool) -> Int { 2 + (vocabDone ? 1 : 0) + (mathDone ? 1 : 0) }

    // What it takes.
    /// Hearts before she'll go out somewhere.
    static let dateHearts = 3
    static let steadyHearts = 8, steadyDates = 3
    /// What the bracelet costs, and the van.
    static let bracelet = 300, van = 500
    static let moveHearts = 10, moveDays = 5, moveRooms = 3
    static let dinnerDays = 2
    /// Days after a break-up before anyone's asked again.
    static let coolDays = 3
    /// As far as things go with a girl who's going steady with his brother.
    static let friendsOnly = 500
    /// Where the points stop until her big conversations have been had: the one at four hearts, and the one at eight.
    static let gates: [(talk: String, at: Int)] = [("e4", 499), ("e8", 899)]

    // What's only done once a day (HuzzState.daily).
    static func talked(_ girl: String) -> String { "t:\(girl)" }
    static func gave(_ girl: String) -> String { "g:\(girl)" }
    static func worded(_ girl: String) -> String { "w:\(girl)" }
    /// She's said her word for the day's talk, and he's answered it.
    static func heard(_ girl: String) -> String { "s:\(girl)" }
    static let dated = "d", favoured = "f", found = "l"
    /// What she's done for him today, living at his: once a day, kept with the house's own things done once.
    static func perked(_ day: String) -> String { "hz:p:\(day)" }
}

extension HuzzState {
    /// How far things have got with one of them.
    func stage(_ girl: String) -> HuzzStage {
        if steady == girl { return home ? .home : .steady }
        let bond = bond(girl)
        guard bond.met != nil else { return .stranger }
        switch bond.hearts {
        case 0: return .stranger
        case 1, 2: return .acquaintance
        case 3, 4: return .friend
        default: return bond.hearts >= 6 && bond.dates > 0 && steady == nil ? .crush : .close
        }
    }

    /// As far as her points can go for now: held at a gate until its conversation's been had, and at friends
    /// if she's going steady with somebody else.
    func ceiling(_ girl: String, taken: Bool) -> Int {
        var most = HuzzRules.top
        let bond = bond(girl)
        for gate in HuzzRules.gates.reversed() where !bond.talks.contains(gate.talk) { most = gate.at }
        // A heart for every word of his she's heard him get right, and no more.
        most = min(most, HuzzRules.wordCeiling(bond.words))
        if taken { most = min(most, HuzzRules.friendsOnly) }
        // (With a girlfriend, everyone else is a good friend at most.)
        if let steady, steady != girl { most = min(most, 799) }
        return most
    }

    /// Why she can't be asked to go steady yet, in a few words; nil if she can.
    func steadyTrouble(_ girl: String, taken: Bool, today: String) -> String? {
        let bond = bond(girl)
        if steady == girl { return "You already are." }
        if taken { return "She's going steady with your brother." }
        if steady != nil { return "You have a girlfriend." }
        if let cool, HouseGarden.days(from: cool, to: today) < HuzzRules.coolDays { return "Give it a few days." }
        if bond.hearts < HuzzRules.steadyHearts { return "Eight hearts first." }
        if !bond.talks.contains("e8") { return "There's something she wants to talk about first." }
        if bond.dates < HuzzRules.steadyDates { return "Go out together \(HuzzRules.steadyDates - bond.dates) more time\(HuzzRules.steadyDates - bond.dates == 1 ? "" : "s") first." }
        return nil
    }

    /// How many days they've been going steady.
    func daysSteady(_ today: String) -> Int { since.map { HouseGarden.days(from: $0, to: today) } ?? 0 }

    /// Why dinner at Mom & Dad's can't be yet; nil if it can.
    func dinnerTrouble(today: String) -> String? {
        guard steady != nil else { return "Dinner's for a girlfriend." }
        if dinner { return "She's been." }
        if daysSteady(today) < HuzzRules.dinnerDays { return "Give it a couple of days first." }
        return nil
    }

    /// Why she can't move in yet; nil if she can.
    func moveTrouble(rooms: Int, today: String) -> String? {
        guard let steady else { return "That's for a girlfriend." }
        if home { return "She has." }
        if bond(steady).hearts < HuzzRules.moveHearts { return "Ten hearts first." }
        if daysSteady(today) < HuzzRules.moveDays { return "Nana says \(HuzzRules.moveDays) days going steady first." }
        if !dinner { return "She has to meet Mom and Dad first: ask her to dinner." }
        if rooms < HuzzRules.moveRooms { return "Nana says a house of \(HuzzRules.moveRooms) rooms at least." }
        return nil
    }

    // MARK: Changing it

    private mutating func change(_ girl: String, _ body: (inout HuzzBond) -> Void) {
        var bond = bond(girl)
        body(&bond)
        bonds[girl] = bond
    }

    /// Add to her points (or take from them), within what they can be.
    mutating func add(_ points: Int, to girl: String, taken: Bool) {
        let most = ceiling(girl, taken: taken)
        change(girl) { bond in
            // (Never taken below nothing; and never pulled down to a ceiling that's come since: only stopped at it.)
            let next = max(0, bond.points + points)
            bond.points = points > 0 ? max(bond.points, min(next, most)) : next
        }
    }

    mutating func meet(_ girl: String, day: String) {
        change(girl) { bond in
            if bond.met == nil { bond.met = day }
            bond.seen = day
        }
    }

    mutating func post(_ mail: HuzzMail) {
        guard !self.mail.contains(where: { $0.id == mail.id }) else { return }
        self.mail.append(mail)
        if self.mail.count > 40 { self.mail.removeFirst(self.mail.count - 40) }
    }
}

/// Something done at the Huzz House, to be done again on another copy of the house (HouseOp.huzz).
enum HuzzOp: Codable, Equatable {
    case welcome
    case meet(girl: String, day: String)
    /// A real conversation: one of her own (`talk`), or something he told her about himself (`told`).
    case talk(girl: String, talk: String?, told: [String]?, learned: String?, points: Int, taken: Bool, day: String)
    /// She said something with one of his words in it, and he answered: at the start of the day's talk with her, or
    /// (`second`) the other one there is once Vocab's ten minutes are done. Wrong at the start of a talk, and that's the talk.
    case said(girl: String, word: String, right: Bool, second: Bool, points: Int, taken: Bool, day: String)
    /// A present: bought (`coins`), or out of his pockets (`pocket`).
    case gift(girl: String, gift: String, taste: Int, points: Int, coins: Int, pocket: String?, taken: Bool, day: String)
    case date(girl: String, place: String, points: Int, coins: Int, taken: Bool, day: String)
    /// Something of hers found on the beach; and brought back to her.
    case found(day: String)
    case favour(girl: String, points: Int, taken: Bool, day: String)
    case steady(girl: String, coins: Int, day: String)
    case dinner(points: Int)
    case move(coins: Int, day: String)
    case part(day: String)
    case mail(HuzzMail)
    case read(String)
}

extension HouseState {
    /// The Huzz House as it stands for them: nothing yet, until they've been.
    var hearts: HuzzState { huzz ?? HuzzState() }

    /// A copy that's come back from a device on an older build knows nothing of the Huzz House, and has dropped it:
    /// taken again from the copy here, which still has it.
    mutating func keepHuzz(from mine: HouseState) {
        if huzz == nil, mine.huzz != nil { huzz = mine.huzz }
    }

    /// Do something at the Huzz House. Each is checked as it's done, so one done again on another copy does nothing twice.
    mutating func apply(_ op: HuzzOp) {
        var h = hearts
        defer { if h != hearts { huzz = h } }
        switch op {
        case .welcome:
            h.welcomed = true
        case .meet(let girl, let day):
            h.meet(girl, day: day)
        case .talk(let girl, let talk, let told, let learned, let points, let taken, let day):
            if let talk, h.bond(girl).talks.contains(talk) { return }
            guard h.mark(HuzzRules.talked(girl), on: day) else { return }
            h.meet(girl, day: day)
            var bond = h.bond(girl)
            if let talk { bond.talks.append(talk) }
            if let told, told.count == 2 { bond.told[told[0]] = told[1] }
            if let learned, !bond.learned.contains(learned) { bond.learned.append(learned) }
            h.bonds[girl] = bond
            h.add(points, to: girl, taken: taken)
        case .said(let girl, let word, let right, let second, let points, let taken, let day):
            guard h.mark(second ? HuzzRules.worded(girl) : HuzzRules.heard(girl), on: day) else { return }
            h.meet(girl, day: day)
            var bond = h.bond(girl)
            if right {
                bond.words += 1
                if !word.isEmpty {
                    bond.known.removeAll { $0 == word }
                    bond.known.append(word)
                    if bond.known.count > 40 { bond.known.removeFirst(bond.known.count - 40) }
                }
            }
            h.bonds[girl] = bond
            // Got wrong at the start of a talk, she's put off: that was the talk with her, for today.
            if !right, !second { h.mark(HuzzRules.talked(girl), on: day) }
            h.add(points, to: girl, taken: taken)
        case .gift(let girl, let gift, let taste, let points, let coins, let pocket, let taken, let day):
            guard !h.did(HuzzRules.gave(girl), on: day) else { return }
            if let pocket {
                guard carrying(pocket) > 0 else { return }
                self.pocket(pocket, by: -1)
            } else {
                guard spend(coins: coins) else { return }
            }
            h.mark(HuzzRules.gave(girl), on: day)
            h.meet(girl, day: day)
            var bond = h.bond(girl)
            bond.gifts[gift] = taste
            bond.given += 1
            bond.lastGift = gift
            bond.lastGiftDay = day
            h.bonds[girl] = bond
            h.add(points, to: girl, taken: taken)
        case .date(let girl, let place, let points, let coins, let taken, let day):
            guard !h.did(HuzzRules.dated, on: day), spend(coins: coins) else { return }
            h.mark(HuzzRules.dated, on: day)
            h.meet(girl, day: day)
            var bond = h.bond(girl)
            bond.dates += 1
            bond.lastDate = place
            bond.lastDateDay = day
            if !bond.places.contains(place) { bond.places.append(place) }
            h.bonds[girl] = bond
            h.add(points, to: girl, taken: taken)
        case .found(let day):
            h.mark(HuzzRules.found, on: day)
        case .favour(let girl, let points, let taken, let day):
            guard h.mark(HuzzRules.favoured, on: day) else { return }
            h.meet(girl, day: day)
            var bond = h.bond(girl)
            bond.favours += 1
            h.bonds[girl] = bond
            h.add(points, to: girl, taken: taken)
        case .steady(let girl, let coins, let day):
            guard h.steady == nil, h.steadyTrouble(girl, taken: false, today: day) == nil, spend(coins: coins) else { return }
            h.steady = girl
            h.since = day
            h.dinner = false
            h.home = false
        case .dinner(let points):
            guard let girl = h.steady, !h.dinner else { return }
            h.dinner = true
            h.add(points, to: girl, taken: false)
        case .move(let coins, let day):
            guard h.steady != nil, !h.home, h.dinner, spend(coins: coins) else { return }
            h.home = true
            h.moved = day
        case .part(let day):
            guard let girl = h.steady else { return }
            h.steady = nil
            h.since = nil
            h.home = false
            h.moved = nil
            h.dinner = false
            h.cool = day
            if var bond = h.bonds[girl] {
                bond.points = min(bond.points, HuzzRules.friendsOnly)
                h.bonds[girl] = bond
            }
        case .mail(let mail):
            h.post(mail)
        case .read(let id):
            if let at = h.mail.firstIndex(where: { $0.id == id }) { h.mail[at].read = true }
        }
    }
}
