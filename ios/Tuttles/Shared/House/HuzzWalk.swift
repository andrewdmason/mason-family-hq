import MasonKit
import Observation
import SceneKit
import SwiftUI

// What there is to do at the Huzz House, for whoever's walked out there
// (HouseWalkabout.swift): who's standing where at this time of day, what's
// said when one of them's spoken to, and everything that follows from it. A
// conversation with a reply to choose; a present; somewhere to go together;
// something of hers found on the beach and brought back; and, in time, a
// bracelet, dinner at Mom & Dad's, and a van.
//
// It's a card over the bottom of the screen (HuzzViews.swift) that this
// keeps the words for: what she's saying, what he can say back, and what
// became of it. The rules are HuzzHearts.swift; who they are and what they
// say, HuzzHouse.swift and HuzzTalk.swift. Everything that changes is done
// to his own house (HouseOp.huzz), so it's kept wherever the house is.
//
// A parent who walks out there is made welcome and told how the boys are
// getting on, and that's all: the hearts are the boys'.

/// One of his Vocab words, with what it takes to make a conversation of it: the sentence Vocab knows it by, one
/// thing it does mean, and the things Vocab has down as easy to mistake it for (with why each is wrong).
struct HuzzWord: Equatable {
    struct Wrong: Equatable {
        let text: String
        let why: String?
    }

    /// Its id in Vocab ("w:swift"), which its scene goes by (HuzzScenes.swift). None, for one made up for a test.
    var id = ""
    let word: String
    let meaning: String
    let example: String?
    /// What it means, in a word: Vocab's own synonym for it, or failing that its meaning.
    let right: String
    let wrong: [Wrong]

    init(word: String, meaning: String, example: String? = nil, right: String? = nil, wrong: [Wrong] = []) {
        var plain = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        while plain.hasSuffix(".") { plain.removeLast() }
        (self.word, self.meaning, self.example, self.right, self.wrong) = (word, meaning, example, right ?? plain.lowercasedFirst, wrong)
    }

    /// From a word as Vocab keeps it: its synonym question has the one right answer and the traps.
    init(_ item: VocabItem) {
        let form = item.forms.first { $0.kind == "syn" }
        self.init(word: item.title, meaning: item.meaning, example: item.example, right: form?.answer,
                  wrong: form?.traps.map { Wrong(text: $0.text, why: $0.why) } ?? [])
        id = item.id
    }

    /// The words to talk with: the ones he's still learning, the latest seen first, topped up with ones he knows.
    @MainActor
    static func list(_ local: VocabLocal) -> [HuzzWord] {
        let seen = local.progress.values.filter { $0.item.hasPrefix("w:") }.sorted { ($0.lastSeenOn, $0.item) > ($1.lastSeenOn, $1.item) }
        let learning = seen.filter { $0.stage < 3 }.prefix(24)
        let known = seen.filter { $0.stage >= 3 }.prefix(max(0, 12 - learning.count))
        return (Array(learning) + Array(known)).compactMap { local.content.item($0.item).map(HuzzWord.init) }
    }
}

@MainActor
@Observable
final class HuzzDesk {
    /// Something he can say back.
    struct Reply: Identifiable, Equatable {
        let id: Int
        let text: String
    }

    /// What the bottom of the card is showing.
    enum Panel: Equatable {
        case menu, replies, gifts, places, parting
    }

    /// What's on the card.
    struct Card: Equatable {
        /// One of the girls, or "nana".
        var who: String
        /// What's being said.
        var text: String
        /// A line under it: what's been learned, what a word means.
        var note: String? = nil
        /// Points just won (or lost), for the hearts to show.
        var gained: Int? = nil
        var panel = Panel.menu
        var replies: [Reply] = []
        /// Out somewhere: where.
        var title: String? = nil
    }

    /// A present that could be given, and why not if it can't be.
    struct Offer: Identifiable {
        let gift: HuzzGift
        /// How many he's carrying, for something out of his pockets.
        let count: Int?
        /// What she made of it last time, if he's given it before.
        let known: HuzzTaste?
        let trouble: String?
        var id: String { gift.id }
    }

    /// Somewhere they could go, and why not if they can't.
    struct Outing: Identifiable {
        let place: HuzzPlace
        let trouble: String?
        /// What she thought of it, if they've been.
        let known: HuzzTaste?
        var id: String { place.id }
    }

    var card: Card?
    /// What she's saying, being typed out and babbled in her voice (HouseBabble.swift).
    @ObservationIgnored let speech = HouseSpeech()

    @ObservationIgnored private unowned let walk: HouseWalkabout
    @ObservationIgnored private var answer: ((Int) -> Void)?
    /// How many idle things each has said this visit.
    @ObservationIgnored private var turns: [String: Int] = [:]
    private var house: HouseStore { HouseStore.shared }

    init(_ walk: HouseWalkabout) {
        self.walk = walk
    }

    // MARK: How things stand

    var state: HuzzState { house.state.hearts }
    private var today: String { MathStore.day() }
    private var me: String { walk.me }
    private var kid: Bool { walk.role == "kid" }

    /// The hour of the day out there: the clock's, unless the simulator says otherwise (`--huzz-hour 20`).
    static func hour() -> Int {
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--huzz-hour"), args.count > at + 1, let hour = Int(args[at + 1]) { return hour }
        if let forced { return forced }
        return Calendar.current.component(.hour, from: Date())
    }

    /// For the tests and the pictures.
    static var forced: Int?

    /// His brothers (anyone else's house on the street), and how each stands out here.
    private var brothers: [(name: String, home: String, hearts: HuzzState)] {
        walk.people.filter { !$0.grown && $0.id != me }.map { ($0.name, $0.home, $0.state?.hearts ?? HuzzState()) }
    }

    /// The brother she's going steady with, if she is with one.
    func taken(_ girl: String) -> String? { brothers.first { $0.hearts.steady == girl }?.name }

    /// The brother's house she's moved in to, if she has.
    private func away(_ girl: String) -> (name: String, home: String)? {
        brothers.first { $0.hearts.steady == girl && $0.hearts.home }.map { ($0.name, $0.home) }
    }

    /// She lives with him.
    func lives(_ girl: String) -> Bool { state.steady == girl && state.home }

    /// Real conversations still to be had today, in all.
    var talksLeft: Int { max(0, HuzzRules.talksADay(vocabDone: walk.vocabDone, mathDone: walk.mathDone) - state.talks(on: today)) }

    func canTalk(_ girl: String) -> Bool { !state.did(HuzzRules.talked(girl), on: today) && talksLeft > 0 }

    /// He's given her something today; and they've been out somewhere today.
    func gave(_ girl: String) -> Bool { state.did(HuzzRules.gave(girl), on: today) }
    var beenOut: Bool { state.did(HuzzRules.dated, on: today) }

    /// Who's lost something on the beach today that he's not yet brought back, and whether he's found it.
    var lost: (girl: HuzzGirl, found: Bool)? {
        guard kid, !state.did(HuzzRules.favoured, on: today), let girl = HuzzHouse.loser(for: me, day: today), state.bond(girl.id).met != nil,
              !lives(girl.id), away(girl.id) == nil else { return nil }
        return (girl, state.did(HuzzRules.found, on: today))
    }

    @discardableResult
    private func perform(_ op: HuzzOp) -> Bool { house.perform(.huzz(op)) }

    private func values(_ girl: HuzzGirl, _ more: [String: String] = [:]) -> [String: String] {
        var out = ["name": walk.myName, "brother": taken(girl.id) ?? brothers.first?.name ?? "your brother"]
        out.merge(more) { $1 }
        return out
    }

    private func said(_ line: String, _ girl: HuzzGirl, _ more: [String: String] = [:]) -> String {
        HuzzScript.fill(line, values(girl, more)).capitalizedFirst
    }

    /// A choice among a few, the same all day for the same thing.
    private func pick<T>(_ items: [T], _ girl: String, _ what: String) -> T {
        items[Int(HouseFinds.seed(girl + me, today + ":" + what) % UInt64(items.count))]
    }

    // MARK: Who's where

    /// Everybody who's out at the Huzz House just now, and everything there is to use out there.
    func standing(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        let hour = Self.hour(), state = self.state
        var places: [String: HuzzHouse.Spot] = [:]
        func ground(_ spot: HuzzHouse.Spot) -> SIMD3<Float> { SIMD3(spot.at.x, 0, spot.at.y) }
        // Nana's on the porch all day. At night she sits up indoors, in her chair by the door.
        let night = HuzzHouse.part(hour: hour) == 3
        if let spot = HuzzHouse.spots[night ? "chair" : "nana"] {
            places["nana"] = spot
            targets.append(HouseTarget(id: night ? "huzz:knock" : "huzz:nana", at: ground(spot), label: "Talk to Nana Huzz", reach: 2.1, symbol: "bubble.left.fill"))
        }
        // Indoors, the things there are to look at.
        for look in HouseBay.looks {
            targets.append(HouseTarget(id: "huzz:look:\(look.id)", at: SIMD3(look.at.x, 0, look.at.y), label: look.label, reach: 1.25, symbol: "eye.fill"))
        }
        for girl in HuzzHouse.girls {
            if lives(girl.id) {
                // At home with him: about his house when it's open, on the step when it's not.
                if let at = walk.stage.dweller(girl.name, of: walk.home) {
                    targets.append(HouseTarget(id: "huzz:\(girl.id)", at: at.at, label: "Talk to \(girl.name)", reach: 1.9,
                                               house: at.floor == 0 ? nil : walk.stage.openHouse, floor: at.floor, symbol: "heart.fill"))
                }
                continue
            }
            if let brother = away(girl.id) {
                if let at = walk.stage.dweller(girl.name, of: brother.home) {
                    targets.append(HouseTarget(id: "huzz:\(girl.id)", at: at.at, label: "Say hello to \(girl.name)", reach: 1.9,
                                               house: at.floor == 0 ? nil : walk.stage.openHouse, floor: at.floor, symbol: "bubble.left.fill"))
                }
                continue
            }
            guard let found = HuzzHouse.spot(of: girl, hour: hour) else { continue }
            places[girl.id] = found.spot
            let close = state.stage(girl.id) >= .crush
            targets.append(HouseTarget(id: "huzz:\(girl.id)", at: ground(found.spot), label: "Talk to \(girl.name)", reach: found.key == "terrace" ? 3.0 : 2.1,
                                       symbol: close ? "heart.fill" : "bubble.left.fill"))
        }
        walk.stage.huzz.set(places)
        // Near the house there's a party on: its music comes in over the town's, and goes again a little further off.
        if let at = walk.stage.whereabouts?.at {
            let far = simd_distance(SIMD2(at.x, at.z), (HouseBay.block.lo + HouseBay.block.hi) / 2)
            if far < 52 { HouseMusic.shared.party(true) } else if far > 66 { HouseMusic.shared.party(false) }
        }
        guard kid, walk.playing else { return }
        // Something of hers, lying on the sand.
        if let lost, !lost.found {
            let at = HuzzHouse.lostSpot(for: me, day: today), thing = HuzzScript.voice(lost.girl.id)?.lost ?? "thing"
            props.append(HouseProp(key: "huzz:lost:\(today)", model: "parcel:gold", at: SIMD3(at.x, 0, at.y), scale: 0.55, pops: true, glows: true))
            targets.append(HouseTarget(id: "huzz:lost", at: SIMD3(at.x, 0, at.y), label: "Pick up \(lost.girl.name)'s \(thing)", reach: 1.6, symbol: "hand.point.up.left.fill"))
        }
        // A note from one of them, at his own door.
        if let door = walk.stage.door(of: walk.home) {
            let waiting = state.mail.filter { !$0.read && $0.day <= today }
            for (n, mail) in waiting.prefix(3).enumerated() {
                let at: SIMD2<Float> = door.at - door.out * Float(0.95) - door.side * (Float(1.05) + Float(0.6) * Float(n))
                let from = HuzzHouse.girl(mail.from)?.name ?? "the Huzz House"
                props.append(HouseProp(key: "huzz:mail:\(mail.id)", model: "letter", at: SIMD3(at.x, 0, at.y), yaw: atan2(door.out.x, door.out.y), pops: true))
                targets.append(HouseTarget(id: "huzz:mail:\(mail.id)", at: SIMD3(at.x, 0, at.y), label: "Read the note from \(from)", reach: 1.5, symbol: "envelope.fill"))
            }
        }
    }

    /// Something of the Huzz House's has been used: one of them spoken to, the door knocked at, something picked up, a note read.
    func use(_ what: String) {
        if what == "nana" || what == "knock" { nana(asleep: what == "knock"); return }
        if what == "lost" { pickUp(); return }
        if what.hasPrefix("mail:") { read(String(what.dropFirst(5))); return }
        if what.hasPrefix("look:") { look(String(what.dropFirst(5))); return }
        open(what)
    }

    /// Where one of them is just now, as it's said in his book.
    func whereabouts(_ girl: HuzzGirl) -> String {
        if lives(girl.id) { return "At home with you" }
        if let brother = away(girl.id) { return "Lives at \(brother.name)'s" }
        guard let found = HuzzHouse.spot(of: girl, hour: Self.hour()) else { return "Gone in for the night" }
        return found.spot.doing.capitalizedFirst
    }

    // MARK: Indoors

    /// Something indoors has been looked at (or hit).
    private func look(_ what: String) {
        func pick(_ lines: [String]) -> String { lines[Int(HouseFinds.seed(what, today) % UInt64(lines.count))] }
        switch what {
        case "fridge":
            // Nana's list of who does what today: it goes round, a day at a time.
            let jobs = ["Dishes", "Sweep the sand out", "Feed Kevin", "Find the screwdriver", "Hose down the porch", "Apologise to the mailman", "Take the gnome off the roof", "Nothing (earned)"]
            let turn = Int(HouseFinds.seed("chores", today) % UInt64(jobs.count))
            let list = HuzzHouse.girls.enumerated().map { "\($0.element.name): \(jobs[($0.offset + turn) % jobs.count].lowercased())" }.joined(separator: ". ")
            walk.said = .init(who: "On the fridge, in Nana's writing", text: "TODAY. \(list).", symbol: "list.clipboard.fill",
                              footnote: pick(["Under it, in crayon: \u{201C}Bex did not write this.\u{201D}", "Somebody's added: \u{201C}Nana: nothing (as usual).\u{201D} It's been crossed out, hard.",
                                              "A note in the corner: \u{201C}WHO ATE THE CAKE. I have a list. It has one name on it.\u{201D}"]))
        case "stairs":
            walk.said = .init(who: "The sign", text: "NO BOYS UPSTAIRS. This means YOU. Yes, you, reading this. I can hear you thinking about it. Nana.", symbol: "hand.raised.fill",
                              footnote: pick(["Underneath, in Bex's writing: \u{201C}And no Nanas downstairs.\u{201D}", "Somebody's drawn a small crab on it. The crab looks disappointed in you.",
                                              "There's a slipper on the third step. It's a warning."]))
        case "trophy":
            walk.said = .init(who: "The trophy", text: "County Arm Wrestling, 1974. First place: N. Huzz. Second place: a marine. It doesn't give his name. Nana says he asked them not to.", symbol: "trophy.fill",
                              footnote: pick(["It's been polished so often the little gold arm has no fingers left.", "There's a rubber duck sitting in the cup. Nobody's owning up."]))
        case "shelf":
            walk.said = .init(who: "Wren's shelf", text: pick([
                "\u{201C}The Lighthouse Keeper Who Wouldn't Leave.\u{201D} \u{201C}An Uncle in the Well.\u{201D} \u{201C}Seals: A Listener's Guide.\u{201D} And nine dictionaries, all with bookmarks in.",
                "\u{201C}One Hundred Ways to Say No.\u{201D} \u{201C}The Tide Talks Back.\u{201D} \u{201C}How to Disappear at Parties.\u{201D} And a cookbook, with a note: \u{201C}Coco's. DO NOT read the gravy page.\u{201D}",
                "\u{201C}Great Silences of History.\u{201D} \u{201C}The Uncle Returns.\u{201D} \u{201C}Words Bex Doesn't Know (Vol. 4).\u{201D} One shelf is just rubber ducks. That isn't Wren's doing."]),
                              symbol: "books.vertical.fill", footnote: "Every one of them's in alphabetical order. Don't move anything.")
        case "drums":
            MathAudio.shared.play("thud", volume: 0.8)
            walk.said = .init(who: "The drums", text: pick(["BOOM. From upstairs, at once: \u{201C}NOT BEFORE NINE.\u{201D} It's four in the afternoon. Nana doesn't care.",
                                                             "BOOM. A slipper comes down the stairs on its own, slowly, one step at a time. It stops at your feet.",
                                                             "BOOM. Somewhere outside, Zadie yells: \u{201C}THAT'S THE WRONG ONE, the good one's on the LEFT.\u{201D}"]),
                              symbol: "music.quarternote.3")
        default:
            return
        }
        if what != "drums" { MathAudio.shared.play("tap", volume: 0.5) }
    }

    // MARK: Nana

    private func nana(asleep: Bool) {
        MathAudio.shared.play("tap", volume: 0.5)
        if asleep {
            walk.said = .init(who: "Nana Huzz", text: HuzzScript.nanaNight, symbol: "moon.zzz.fill")
            return
        }
        guard kid else {
            // Mom or Dad: how the boys are getting on.
            let reports = walk.people.filter { !$0.grown }.map { HuzzScript.nanaReport(name: $0.name, hearts: $0.state?.hearts ?? HuzzState()) }
            card = Card(who: "nana", text: ([HuzzScript.nanaParent] + reports).joined(separator: "\n\n"))
            walk.sheet = .huzz("nana")
            return
        }
        if !state.welcomed {
            card = Card(who: "nana", text: HuzzScript.nanaHello, panel: .replies, replies: [Reply(id: 0, text: "Yes, ma'am.")])
            answer = { [weak self] _ in
                guard let self else { return }
                self.perform(.welcome)
                self.card = Card(who: "nana", text: HuzzScript.nanaRules, note: "Everyone you meet goes in your book: the heart button, at the top.")
            }
        } else {
            var note = "Conversations left today: \(talksLeft)."
            if !walk.vocabDone || !walk.mathDone { note += " There's another for each of Vocab's ten minutes and Math's goal." }
            card = Card(who: "nana", text: HuzzScript.nanaTip(day: today, who: me), note: note)
        }
        walk.sheet = .huzz("nana")
    }

    // MARK: Saying hello

    private func open(_ id: String) {
        guard let girl = HuzzHouse.girl(id), let voice = HuzzScript.voice(id) else { return }
        MathAudio.shared.play("tap", volume: 0.5)
        turns[id] = 0
        answer = nil
        guard kid else {
            card = Card(who: id, text: said(voice.parent, girl))
            walk.sheet = .huzz(id)
            return
        }
        let bond = state.bond(id)
        var text: String, note: String?
        if bond.met == nil {
            text = said(voice.hello, girl)
            note = "\(girl.name)'s in your book now."
        } else {
            (text, note) = greeting(girl, voice, bond)
        }
        perform(.meet(girl: id, day: today))
        card = Card(who: id, text: text, note: note)
        walk.sheet = .huzz(id)
    }

    /// What she says when he walks up: what's most worth saying today, and failing that, hello as she'd say it to him now.
    private func greeting(_ girl: HuzzGirl, _ voice: HuzzVoice, _ bond: HuzzBond) -> (String, String?) {
        let stage = state.stage(girl.id)
        if lives(girl.id) {
            let hello = said(pick(voice.greeting(.home), girl.id, "home"), girl)
            return (hello, perk(girl))
        }
        if let brother = away(girl.id) { return (said(voice.taken, girl, ["brother": brother.name]), nil) }
        if let lost, lost.girl.id == girl.id {
            if lost.found { return (said(pick(voice.greeting(stage), girl.id, "hello"), girl), "You've got her \(voice.lost).") }
            return (said(voice.lostAsk, girl), "It's somewhere on the beach. Look for the glint.")
        }
        if HuzzHouse.birthday(girl, on: today) { return (said(voice.birthday, girl), "It's her birthday. A present today counts three times over.") }
        // A week, two, a month going steady: she's counted.
        if state.steady == girl.id, [7, 14, 30, 50, 100].contains(state.daysSteady(today)) {
            let days = state.daysSteady(today)
            return ("\(days == 7 ? "A week" : days == 14 ? "Two weeks" : days == 30 ? "A month" : "\(days) days") today. I counted. \(said(pick(voice.greeting(.steady), girl.id, "hello"), girl))", nil)
        }
        if let seen = bond.seen {
            let days = HouseGarden.days(from: seen, to: today)
            if days >= 4 { return (said(voice.missed, girl, ["days": "\(days)"]), nil) }
        }
        // One of a few things, the same all day: his brother's been by; something his brother said about him; something
        // he told her; the day's practice; or just hello.
        var lines: [String] = []
        for brother in brothers {
            let theirs = brother.hearts.bond(girl.id)
            if let seen = theirs.seen, HouseGarden.days(from: seen, to: today) <= 1, theirs.hearts > 0 { lines.append(said(voice.rival, girl, ["brother": brother.name])) }
            if bond.hearts >= 2, let gossip = Self.gossip(theirs, brother: brother.name) { lines.append(gossip) }
        }
        if let (id, answer) = bond.told.sorted(by: { $0.key < $1.key }).randomPick(seed: HouseFinds.seed(girl.id + me, today + ":told")),
           let fact = HuzzHouse.question(id)?.answers.first(where: { $0.id == answer })?.fact {
            lines.append(said(pick(voice.recall, girl.id, "recall"), girl, ["fact": fact]))
        }
        if walk.vocabDone, walk.mathDone { lines.append(said(voice.praise, girl)) }
        let hello = said(pick(voice.greeting(stage), girl.id, "hello"), girl)
        lines += [hello, hello]
        return (pick(lines, girl.id, "greet"), nil)
    }

    /// Something his brother told her about him, passed on.
    private static func gossip(_ theirs: HuzzBond, brother: String) -> String? {
        switch theirs.told["brother"] {
        case "annoying": return "\(brother) says you're annoying. Professionally. He was smiling when he said it."
        case "best": return "\(brother) told me you're his best friend, really. He said not to tell you. Oops."
        case "better": return "\(brother) says you're better than him at some things. I promised not to tell you. I'm bad at promises."
        default: break
        }
        if theirs.told["island"] == "brother" { return "\(brother) said if he was stuck on a desert island, he'd take you. Out of everything. Don't tell him I told you." }
        return nil
    }

    /// What she's done for him today, living at his: the once a day.
    private func perk(_ girl: HuzzGirl) -> String? {
        let key = HuzzRules.perked(today)
        guard !house.state.did(key) else { return nil }
        var rng = MathRNG(seed: HouseFinds.seed(me, today + ":perk"))
        switch girl.perk {
        case .shell:
            let kinds = HouseFinds.kinds.filter { $0.sort == .beach && $0.id != "pearl" }
            let kind = kinds[rng.int(kinds.count)]
            guard house.perform(.find(kind: kind.id, key: key)) else { return nil }
            return "She's been to the beach already. For you: \(kind.name.lowercased())."
        case .water:
            guard house.perform(.mark(key: key)) else { return nil }
            var watered = 0
            for plot in house.state.garden.keys.sorted() where house.perform(.water(plot: plot, day: today, by: "huzz:\(girl.id)")) { watered += 1 }
            return watered > 0 ? "She's watered your garden. Whatever she waters comes up gold." : "She'd have watered your garden, but there's nothing planted."
        case .coins:
            let coins = 25 + rng.int(4) * 5
            guard house.pay(key: key, coins: coins, gems: 0, from: "huzz") else { return nil }
            return "Your share of what \(girl.name) made today: \(coins) coins."
        case .word:
            guard house.perform(.mark(key: key)) else { return nil }
            guard let word = walk.words.isEmpty ? nil : walk.words[rng.int(walk.words.count)] else { return "She'd have a word for you, but you've none on your list just now." }
            return "Your word at breakfast: \u{201C}\(word.word)\u{201D}. \(word.meaning)"
        case .seeds:
            guard house.perform(.mark(key: key)) else { return nil }
            let kind = HouseGarden.kinds[rng.int(HouseGarden.kinds.count)]
            house.perform(.pocket(what: "seed:\(kind.id)", by: 1))
            return "By your bed this morning: a packet of seeds. \(kind.title)."
        case .prank:
            guard house.perform(.mark(key: key)) else { return nil }
            guard let brother = brothers.first, !walk.surprised(brother.home) else { return "She says your brother's lawn is full. She'll try again tomorrow." }
            let what = HouseWalkabout.surprises[rng.int(HouseWalkabout.surprises.count)]
            house.post("surprise", to: brother.home, data: .init(what: what.id))
            return "She's left \(what.name.lowercased()) on \(brother.name)'s lawn. From both of you."
        }
    }

    // MARK: Talking

    /// What the Talk button does just now, for its label: "say" (a real conversation, and she'll start it with one of
    /// his words), "talk" (he's answered that: the rest of it), "word" (another word, once Vocab's done) or "chat".
    func talkKind(_ id: String) -> String {
        if canTalk(id), let voice = HuzzScript.voice(id), let girl = HuzzHouse.girl(id) {
            let bond = state.bond(id)
            if voice.talks.contains(where: { !bond.talks.contains($0.id) && bond.hearts >= $0.hearts }) || HuzzHouse.nextQuestion(for: girl, bond: bond) != nil {
                return state.did(HuzzRules.heard(id), on: today) ? "talk" : "say"
            }
        }
        return secondReady(id) ? "word" : "chat"
    }

    /// The second word of a day with her: there once Vocab's ten minutes are done.
    private func secondReady(_ id: String) -> Bool {
        walk.vocabDone && !walk.vocab.isEmpty && !state.did(HuzzRules.worded(id), on: today)
    }

    /// Talk to her. A real conversation starts with her saying something that has one of his Vocab words in it: he has
    /// to show he knows what it means before she'll go on. Then it's the next of her own conversations, or something
    /// she wants to know about him. After that there's a second word, once Vocab's done; and then only the time of day.
    func talk() {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), let voice = HuzzScript.voice(card.who) else { return }
        MathAudio.shared.play("tap", volume: 0.4)
        let bond = state.bond(girl.id)
        if canTalk(girl.id) {
            let next = voice.talks.first { !bond.talks.contains($0.id) && bond.hearts >= $0.hearts }
            let question = next == nil ? HuzzHouse.nextQuestion(for: girl, bond: bond) : nil
            if next != nil || question != nil {
                if !state.did(HuzzRules.heard(girl.id), on: today) {
                    // (With no words to hand, a phone that's never opened Vocab, she takes it as read.)
                    guard walk.vocab.isEmpty else { return say(girl, voice, second: false) }
                    perform(.said(girl: girl.id, word: "", right: true, second: false, points: 0, taken: taken(girl.id) != nil, day: today))
                }
                if let next { return have(next, girl) }
                if let question { return ask(question, girl, voice) }
            }
        }
        if secondReady(girl.id) { return say(girl, voice, second: true) }
        let turn = turns[girl.id, default: 0]
        turns[girl.id] = turn + 1
        let start = Int(HouseFinds.seed(girl.id, today) % UInt64(voice.chatter.count))
        var note: String?
        if !canTalk(girl.id) {
            note = state.did(HuzzRules.talked(girl.id), on: today) ? "You've had your talk with her today. Tomorrow there'll be more to say."
                : "That's all the real talking for today." + (walk.vocabDone && walk.mathDone ? "" : " There's more once your practice is done.")
        }
        self.card = Card(who: girl.id, text: said(voice.chatter[(start + turn) % voice.chatter.count], girl), note: note)
    }

    private func gain(_ girl: String, _ body: () -> Void) -> Int {
        let before = state.bond(girl).points
        body()
        let won = state.bond(girl).points - before
        if won > 0 {
            walk.stage.huzz.delight(girl)
            MathAudio.shared.play(won >= 20 ? "goal" : "equip", volume: 0.5)
        } else if won < 0 {
            MathAudio.shared.play("deny", volume: 0.4)
        }
        return won
    }

    /// One of her own conversations.
    private func have(_ talk: HuzzTalk, _ girl: HuzzGirl) {
        // (In an order of their own each time, so the best thing to say is never always the first.)
        var order = Array(talk.choices.indices)
        var rng = MathRNG(seed: HouseFinds.seed(girl.id + talk.id, me))
        order.shuffle(using: &rng)
        card = Card(who: girl.id, text: said(talk.line, girl), panel: .replies, replies: order.map { Reply(id: $0, text: talk.choices[$0].text) })
        answer = { [weak self] picked in
            guard let self, talk.choices.indices.contains(picked) else { return }
            let choice = talk.choices[picked]
            let points = HuzzRules.points(reply: girl.taste(choice.tone), event: talk.event)
            let won = self.gain(girl.id) {
                self.perform(.talk(girl: girl.id, talk: talk.id, told: nil, learned: talk.reveals, points: points, taken: self.taken(girl.id) != nil, day: self.today))
            }
            self.card = Card(who: girl.id, text: self.said(choice.reply, girl), note: talk.reveals.map { "In your book: \($0)" }, gained: won)
            self.walk.sent()
        }
    }

    /// Something she wants to know about him.
    private func ask(_ question: HuzzQuestion, _ girl: HuzzGirl, _ voice: HuzzVoice) {
        card = Card(who: girl.id, text: question.ask, panel: .replies, replies: question.answers.enumerated().map { Reply(id: $0.offset, text: $0.element.text) })
        answer = { [weak self] picked in
            guard let self, question.answers.indices.contains(picked) else { return }
            let told = question.answers[picked]
            let shared = girl.traits.contains(told.trait)
            let taste = told.tone.map { girl.taste($0) } ?? .meh
            var points = shared ? HuzzRules.shared : HuzzRules.told
            var line = shared ? voice.same : self.pick(voice.noted, girl.id, "noted:\(question.id)")
            switch taste {
            case .dislike:
                points = HuzzRules.points(reply: .dislike)
                line = voice.react[.dislike] ?? line
            case .love: points += 4
            case .like: points += 2
            case .meh: break
            }
            // (Whoever's worried about the test hears what they need to.)
            if question.id == "scared", told.id == "test" { line += " You've been practising for it every day. You'll be fine." }
            let won = self.gain(girl.id) {
                self.perform(.talk(girl: girl.id, talk: nil, told: [question.id, told.id], learned: nil, points: points, taken: self.taken(girl.id) != nil, day: self.today))
            }
            self.card = Card(who: girl.id, text: self.said(line, girl), note: "She'll remember that \(told.fact).", gained: won)
            self.walk.sent()
        }
    }

    /// She says something with one of his Vocab words in it, and there are three things he could say back: one that
    /// shows he knows what the word means, and two that take it for something else. Right, and she's pleased, and (at
    /// the start of a talk) goes on talking. Wrong, and she's put off: points lost, and no more real talk with her today.
    private func say(_ girl: HuzzGirl, _ voice: HuzzVoice, second: Bool) {
        var rng = MathRNG(seed: HouseFinds.seed(girl.id + me, today + (second ? ":second" : ":word")))
        // A word there's a scene for that she can say, if there is one; of those, one she's not heard him get right; and
        // never the day's first word again for its second.
        let scened = walk.vocab.filter { HuzzScenes.scene(for: $0.id, said: girl.id) != nil }
        let words = scened.isEmpty ? walk.vocab : scened
        let fresh = words.filter { !state.bond(girl.id).known.contains($0.word) }
        var pool = fresh.isEmpty ? words : fresh
        let first = pool[Int(HouseFinds.seed(girl.id + me, today + ":pick") % UInt64(pool.count))]
        if second, pool.count > 1 { pool.removeAll { $0 == first } }
        let asked = second ? pool[rng.int(pool.count)] : first
        if let scene = HuzzScenes.scene(for: asked.id, said: girl.id) { return play(scene, asked, girl, voice, second: second) }
        // (A word with no scene: round the sentence Vocab knows it by, with what it means and doesn't to choose between.)
        // Two things it doesn't mean: what Vocab has down as easy to mistake it for, or failing that what other words mean.
        var wrong = asked.wrong.shuffled(using: &rng)
        for other in walk.vocab.shuffled(using: &rng) where wrong.count < 2 && other.word != asked.word && other.right != asked.right {
            wrong.append(.init(text: other.right, why: nil))
        }
        let options: [(text: String, why: String?, right: Bool)] = ([(asked.right, nil, true)] + wrong.prefix(2).map { ($0.text, $0.why, false) }).shuffled(using: &rng)
        let shapes = ["\u{201C}{Word}\u{201D}, as in {x}. Makes sense.", "So \u{201C}{word}\u{201D} is, like, {x}?", "\u{201C}{Word}\u{201D}. Meaning {x}. Got it."]
        let shape = shapes[rng.int(shapes.count)]
        let line: String
        if let example = asked.example, !example.isEmpty {
            line = said(voice.frames[rng.int(voice.frames.count)], girl, ["example": Self.sentence(example)])
        } else {
            line = said(voice.ask, girl, ["word": asked.word])
        }
        card = Card(who: girl.id, text: line, note: "The word is \u{201C}\(asked.word)\u{201D}. Show her you know what it means.", panel: .replies,
                    replies: options.enumerated().map { Reply(id: $0.offset, text: HuzzScript.fill(shape, ["Word": asked.word.capitalizedFirst, "word": asked.word, "x": $0.element.text])) })
        answer = { [weak self] picked in
            guard let self, options.indices.contains(picked) else { return }
            let option = options[picked]
            let points = option.right ? (second ? HuzzRules.secondRight : HuzzRules.wordRight) : (second ? HuzzRules.secondWrong : HuzzRules.wordWrong)
            let won = self.gain(girl.id) {
                self.perform(.said(girl: girl.id, word: asked.word, right: option.right, second: second, points: points, taken: self.taken(girl.id) != nil, day: self.today))
            }
            let meaning = "\(asked.word): \(asked.meaning)"
            if option.right {
                self.card = Card(who: girl.id, text: self.said(voice.got[self.rng(voice.got.count, girl.id, asked.word)], girl),
                                 note: meaning + (second ? "" : ". She's still talking."), gained: won)
            } else {
                // What he took it for, and why that's not it: as Vocab has it, or plainly what the word does mean.
                let why = option.why ?? "\u{201C}\(asked.word.capitalizedFirst)\u{201D} means \(Self.tidy(asked.meaning).lowercasedFirst)."
                self.card = Card(who: girl.id, text: self.said(voice.miss[self.rng(voice.miss.count, girl.id, asked.word)], girl, ["why": why]),
                                 note: meaning + (second ? "" : ". That's the talk with her for today."), gained: won)
            }
            self.walk.sent()
        }
    }

    /// A word's scene: she says her line, he says one of three things back, and she answers it.
    private func play(_ scene: HuzzScene, _ asked: HuzzWord, _ girl: HuzzGirl, _ voice: HuzzVoice, second: Bool) {
        var rng = MathRNG(seed: HouseFinds.seed(girl.id + me, today + asked.id))
        let options = ([(scene.right, true)] + scene.wrong.map { ($0, false) }).shuffled(using: &rng)
        card = Card(who: girl.id, text: scene.line, panel: .replies, replies: options.enumerated().map { Reply(id: $0.offset, text: $0.element.0.say) })
        answer = { [weak self] picked in
            guard let self, options.indices.contains(picked) else { return }
            let (reply, right) = options[picked]
            let points = right ? (second ? HuzzRules.secondRight : HuzzRules.wordRight) : (second ? HuzzRules.secondWrong : HuzzRules.wordWrong)
            let won = self.gain(girl.id) {
                self.perform(.said(girl: girl.id, word: asked.word, right: right, second: second, points: points, taken: self.taken(girl.id) != nil, day: self.today))
            }
            let meaning = "\u{201C}\(asked.word.capitalizedFirst)\u{201D}: \(Self.tidy(asked.meaning).lowercasedFirst)."
            if right {
                self.card = Card(who: girl.id, text: reply.back, note: meaning + (second ? "" : " She's still talking."), gained: won)
            } else {
                // What she says to it, and then how she takes it, in her own way.
                self.card = Card(who: girl.id, text: self.said(voice.miss[self.rng(voice.miss.count, girl.id, asked.word)], girl, ["why": reply.back]),
                                 note: meaning + (second ? "" : " That's the talk with her for today."), gained: won)
            }
            self.walk.sent()
        }
    }

    private func rng(_ count: Int, _ girl: String, _ word: String) -> Int { Int(HouseFinds.seed(girl + word, today) % UInt64(max(count, 1))) }

    /// A sentence, with its full stop.
    private static func sentence(_ text: String) -> String {
        let out = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = out.last else { return out }
        return ".!?".contains(last) ? out : out + "."
    }

    /// What a word means, with no full stop of its own.
    private static func tidy(_ meaning: String) -> String {
        var out = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        while out.hasSuffix(".") { out.removeLast() }
        return out
    }

    /// Said after something that's won points, when they've gone as far as they can on the words she's heard from him.
    private func held(_ girl: String) -> String {
        let bond = state.bond(girl)
        guard bond.points > 0, bond.points >= HuzzRules.wordCeiling(bond.words), bond.points < HuzzRules.top else { return "" }
        return " But that's as fond of you as she gets on \(bond.words == 1 ? "one word" : "\(bond.words) words"): a heart for every word she's heard you get right."
    }

    /// One of the things he can say back has been chosen.
    func reply(_ id: Int) {
        let act = answer
        answer = nil
        act?(id)
    }

    /// Back to what there is to do with her.
    func menu() {
        guard var card else { return }
        card.panel = .menu
        card.replies = []
        self.card = card
        answer = nil
    }

    func show(_ panel: Panel) {
        guard var card else { return }
        MathAudio.shared.play("tap", volume: 0.4)
        card.panel = panel
        card.gained = nil
        self.card = card
    }

    // MARK: Presents

    /// Everything he could give her: what he's carrying first, then the shop.
    func offers(_ id: String) -> [Offer] {
        guard let girl = HuzzHouse.girl(id) else { return [] }
        let bond = state.bond(id), stage = state.stage(id)
        let given = gave(id)
        func trouble(_ gift: HuzzGift) -> String? {
            if given { return "One present a day." }
            if gift.romantic {
                if taken(id) != nil { return "She's going steady with your brother." }
                if let steady = state.steady, steady != id { return "Your girlfriend would hear about it." }
                if stage < .crush { return "For somebody who likes you back." }
            }
            if gift.pocket == nil, house.coins < gift.coins { return "Not enough coins." }
            return nil
        }
        func known(_ gift: HuzzGift) -> HuzzTaste? { bond.gifts[gift.id].flatMap { HuzzTaste(rawValue: $0) } }
        let carried = HuzzHouse.carried(house.state).map { Offer(gift: $0.gift, count: $0.count, known: known($0.gift), trouble: trouble($0.gift)) }
        _ = girl
        return carried + HuzzHouse.shop.map { Offer(gift: $0, count: nil, known: known($0), trouble: trouble($0)) }
    }

    func give(_ gift: HuzzGift) {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), let voice = HuzzScript.voice(card.who) else { return }
        let bond = state.bond(girl.id)
        let taste = girl.taste(gift: gift)
        let again = bond.lastGift == gift.id, birthday = HuzzHouse.birthday(girl, on: today)
        let points = HuzzRules.points(gift: taste, again: again, birthday: birthday)
        var done = false
        let won = gain(girl.id) {
            done = perform(.gift(girl: girl.id, gift: gift.id, taste: taste.rawValue, points: points, coins: gift.coins, pocket: gift.pocket,
                                 taken: taken(girl.id) != nil, day: today))
        }
        guard done else {
            MathAudio.shared.play("deny", volume: 0.6)
            return
        }
        let name = Self.spoken(gift)
        let line = again && taste >= .like ? voice.again : pick(voice.gift[taste] ?? [voice.react[taste] ?? ""], girl.id, "gift:\(gift.id)")
        var note: String
        switch taste {
        case .love: note = "She loves it. It's in your book."
        case .like: note = "She likes it."
        case .meh: note = "It's all right. Something else might suit her better."
        case .dislike: note = "Not for her. Now you know."
        }
        if birthday, points > 0 { note += " And it's her birthday: three times over." }
        note += held(girl.id)
        // A note from her tomorrow, for something she loved.
        if taste == .love {
            perform(.mail(HuzzMail(id: "g:\(girl.id):\(today)", from: girl.id, text: said(voice.thanks, girl, ["gift": name]), day: Self.dayAfter(today))))
        }
        self.card = Card(who: girl.id, text: said(line, girl, ["gift": name]), note: note, gained: won)
        walk.sent()
    }

    /// What a present's called in the middle of a sentence: "surf wax", "dozen roses".
    private static func spoken(_ gift: HuzzGift) -> String {
        if gift.id == "bouquet" { return "flowers from your own garden" }
        if gift.id == "trophy" { return "\u{201C}world's okayest\u{201D} trophy" }
        var name = gift.name.lowercased()
        if name.hasPrefix("a ") { name = String(name.dropFirst(2)) }
        return name
    }

    static func dayAfter(_ day: String) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let date = f.date(from: day), let next = f.calendar.date(byAdding: .day, value: 1, to: date) else { return day }
        return f.string(from: next)
    }

    // MARK: Going somewhere

    /// Why she won't go anywhere just now, if she won't.
    func outingTrouble(_ id: String) -> String? {
        if state.bond(id).hearts < HuzzRules.dateHearts { return "She'd like to know you better first: \(HuzzRules.dateHearts) hearts." }
        if beenOut { return "One outing a day. Tomorrow." }
        if !walk.vocabDone, !walk.mathDone { return "Nana's rule: practice first. Do Vocab's ten minutes or Math's goal, and she'll come." }
        return nil
    }

    func outings(_ id: String) -> [Outing] {
        guard let girl = HuzzHouse.girl(id) else { return [] }
        let bond = state.bond(id), town = walk.town
        return HuzzHouse.places.map { place in
            var trouble: String?
            if let needs = place.needs, (town.projects[needs] ?? 0) < (HouseProjects.project(needs)?.cost ?? .max) { trouble = "The town hasn't built it yet." }
            if place.id == "yours", house.state.rooms.count < 2 { trouble = "Build a second room first." }
            if trouble == nil, house.coins < place.coins { trouble = "Not enough coins." }
            return Outing(place: place, trouble: trouble, known: bond.places.contains(place.id) ? girl.taste(place: place.id) : nil)
        }
    }

    func go(_ place: HuzzPlace) {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), let voice = HuzzScript.voice(card.who), outingTrouble(girl.id) == nil else { return }
        MathAudio.shared.play("tap", volume: 0.4)
        var order = Array(place.choices.indices)
        var rng = MathRNG(seed: HouseFinds.seed(girl.id + place.id, today))
        order.shuffle(using: &rng)
        self.card = Card(who: girl.id, text: "\(said(voice.dateYes, girl))\n\n\(place.arrive) \(place.moment)", panel: .replies,
                         replies: order.map { Reply(id: $0, text: place.choices[$0].text) }, title: place.name)
        answer = { [weak self] picked in
            guard let self, place.choices.indices.contains(picked) else { return }
            let moment = girl.taste(place.choices[picked].tone), liked = girl.taste(place: place.id)
            let hour = Self.hour()
            let rightTime = place.best == "evening" && (hour >= 17 || hour < 5)
            let practised = place.id == "study" && self.walk.vocabDone && self.walk.mathDone
            let points = HuzzRules.points(date: liked, moment: moment, rightTime: rightTime, practised: practised)
            var done = false
            let won = self.gain(girl.id) {
                done = self.perform(.date(girl: girl.id, place: place.id, points: points, coins: place.coins, taken: self.taken(girl.id) != nil, day: self.today))
            }
            guard done else { return self.menu() }
            let ending = points >= 38 ? voice.dateGood : points >= 24 ? voice.dateOK : voice.dateBad
            var note: String
            switch liked {
            case .love: note = "She loves it here."
            case .dislike: note = "Not her kind of place. Now you know."
            default: note = "She liked it here."
            }
            if rightTime { note += " And you picked the right time of day." }
            if place.best == "evening", !rightTime { note += " It's better later in the day." }
            note += self.held(girl.id)
            if points >= 38 {
                self.perform(.mail(HuzzMail(id: "d:\(girl.id):\(self.today)", from: girl.id, text: self.said(voice.after, girl, ["place": Self.spoken(place)]), day: Self.dayAfter(self.today))))
            }
            self.card = Card(who: girl.id, text: "\(self.said(voice.react[moment] ?? "", girl))\n\n\(self.said(ending, girl))", note: note, gained: won, title: place.name)
            self.walk.sent()
        }
    }

    /// Where they went, in the middle of a sentence: "the end of the pier", "the picnic".
    private static func spoken(_ place: HuzzPlace) -> String {
        switch place.id {
        case "bonfire": "the fire on the beach"
        case "volleyball": "the game at the net"
        case "rowboat": "the rowing boat"
        case "picnic": "the picnic"
        case "museum": "the museum"
        case "bandstand": "the bandstand"
        case "stargaze": "the stars"
        case "study": "homework on the porch"
        case "yours": "your house"
        case "bellyflop": "the belly flops"
        case "karaoke": "karaoke"
        default: place.name.lowercasedFirst
        }
    }

    // MARK: What she's lost

    private func pickUp() {
        guard let lost, !lost.found, perform(.found(day: today)) else { return }
        MathAudio.shared.play("equip", volume: 0.6)
        walk.tell("\(lost.girl.name)'s \(HuzzScript.voice(lost.girl.id)?.lost ?? "thing"). Take it back to her.")
        walk.refresh()
    }

    /// Give her back what she'd lost.
    func giveBack() {
        guard let card, let lost, lost.found, lost.girl.id == card.who, let voice = HuzzScript.voice(card.who) else { return }
        let girl = lost.girl
        let won = gain(girl.id) { perform(.favour(girl: girl.id, points: HuzzRules.favour, taken: taken(girl.id) != nil, day: today)) }
        self.card = Card(who: girl.id, text: said(voice.lostThanks, girl), gained: won)
        walk.sent()
    }

    private func read(_ id: String) {
        guard let mail = state.mail.first(where: { $0.id == id }) else { return }
        perform(.read(id))
        MathAudio.shared.play("goal", volume: 0.5)
        walk.said = .init(who: "A note from \(HuzzHouse.girl(mail.from)?.name ?? "the Huzz House")", text: mail.text, symbol: "envelope.open.fill", footnote: "It's kept in your book.")
        walk.refresh()
    }

    // MARK: Going steady, dinner, and moving in

    /// Why she can't be asked just now; nil if she can.
    func steadyTrouble(_ id: String) -> String? {
        if let trouble = state.steadyTrouble(id, taken: taken(id) != nil, today: today) { return trouble }
        return house.coins < HuzzRules.bracelet ? "A bracelet's \(HuzzRules.bracelet) coins." : nil
    }

    func askSteady() {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), let voice = HuzzScript.voice(card.who) else { return }
        if let brother = taken(girl.id) {
            self.card = Card(who: girl.id, text: said(voice.taken, girl, ["brother": brother]))
            return
        }
        if let trouble = steadyTrouble(girl.id) {
            self.card = Card(who: girl.id, text: said(voice.notYet, girl), note: trouble)
            return
        }
        guard perform(.steady(girl: girl.id, coins: HuzzRules.bracelet, day: today)) else { return }
        walk.stage.huzz.delight(girl.id)
        MathAudio.shared.play("goal", volume: 0.8)
        self.card = Card(who: girl.id, text: said(voice.yes, girl), note: "You and \(girl.name) are going steady.")
        walk.sent()
    }

    func dinnerTrouble() -> String? { state.dinnerTrouble(today: today) }

    /// Dinner at Mom & Dad's: she meets them.
    func dinner() {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), state.steady == girl.id, dinnerTrouble() == nil else { return }
        MathAudio.shared.play("tap", volume: 0.4)
        let choices: [(text: String, tone: HuzzTone)] = [("Pass her the bread before you take any.", .kind), ("Tell her Charlie's a food critic, and he's seen worse.", .funny),
                                                         ("Tell Mom and Dad, out loud, why you like her.", .honest)]
        self.card = Card(who: girl.id, text: "You walk \(girl.name) up the drive to Mom & Dad's. Dad has the door open before you can knock. He's wearing an apron that says KISS THE COOK, and has just remembered it. \u{201C}So you're \(girl.name). We've heard a lot about you. Mostly shouted, at breakfast.\u{201D} Mom says, \u{201C}Sit, sit. Ignore him. I do.\u{201D}\n\nCharlie is under the table, staring at her plate. Pippy is ON the table, staring at everybody.",
                         panel: .replies, replies: choices.enumerated().map { Reply(id: $0.offset, text: $0.element.text) }, title: "Dinner at Mom & Dad's")
        answer = { [weak self] picked in
            guard let self, choices.indices.contains(picked) else { return }
            let taste = girl.taste(choices[picked].tone)
            let won = self.gain(girl.id) { self.perform(.dinner(points: 20 + HuzzRules.points(reply: taste, event: true))) }
            let line = self.said(HuzzScript.voice(girl.id)?.react[taste] ?? "", girl)
            self.card = Card(who: girl.id, text: "\(line)\n\nAt the door, Mom hugs her. Dad goes for a high five, misses, and says, \u{201C}She can come again.\u{201D} That's Dad for \u{201C}we like her.\u{201D}",
                             note: "She's met Mom and Dad.", gained: won, title: "Dinner at Mom & Dad's")
            self.walk.sent()
        }
    }

    func moveTrouble() -> String? {
        if let trouble = state.moveTrouble(rooms: house.state.rooms.filter { !HouseLayout.yard($0) }.count, today: today) { return trouble }
        return house.coins < HuzzRules.van ? "The van's \(HuzzRules.van) coins." : nil
    }

    func askMove() {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), let voice = HuzzScript.voice(card.who), state.steady == girl.id, moveTrouble() == nil,
              perform(.move(coins: HuzzRules.van, day: today)) else { return }
        MathAudio.shared.play("goal", volume: 0.8)
        self.card = Card(who: girl.id, text: said(voice.moved, girl), note: "\(girl.name)'s moving in to your house on Avalon. Nana cried, and said she didn't. \(girl.perkLine)")
        walk.reshow?()
        walk.sent()
    }

    /// The talk nobody wants to have. She goes back to being a friend, and back to the Huzz House.
    func part() {
        guard kid, let card, let girl = HuzzHouse.girl(card.who), state.steady == girl.id, perform(.part(day: today)) else { return }
        self.card = Card(who: girl.id, text: "\(girl.name) is quiet for a moment. \u{201C}OK. Thank you for telling me yourself, and telling me straight.\u{201D} Then: \u{201C}Still friends? I'd like that.\u{201D}",
                         note: "You're friends. She's back at the Huzz House.")
        walk.reshow?()
        walk.sent()
    }

    // MARK: Who lives where

    /// Whoever's moved in to a house, to be shown as living there: the girl, as its other dweller.
    func partner(of hearts: HuzzState?) -> HuzzGirl? {
        guard let hearts, hearts.home, let steady = hearts.steady else { return nil }
        return HuzzHouse.girl(steady)
    }

    /// Walk out there at once: put down at the turning place in front of the house.
    func goThere() {
        walk.sheet = nil
        walk.stage.warp(to: HouseBay.turn + SIMD2(3.2, -0.8), yaw: .pi)
        MathAudio.shared.play("door", volume: 0.4)
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

private extension Array {
    /// One of them, the same for the same seed; nil if there are none.
    func randomPick(seed: UInt64) -> Element? { isEmpty ? nil : self[Int(seed % UInt64(count))] }
}
