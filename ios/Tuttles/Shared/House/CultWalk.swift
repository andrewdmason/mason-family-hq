import SceneKit

// The Order, as the walkabout has it (HouseCult.swift): what's standing
// about the hill and the hall for it just now, and what happens when
// somebody walks up to any of it and uses it. A hood's talked to; a word's
// put and answered; a candle's lit; a page is picked up; a Trial's sat; and
// at the hydrant, with the Spanner, it's decided.
//
// Everything said goes on the walkabout's own card (`HouseWalkabout.said`),
// with up to three things to say back, the way the neighbours' talk does.
// Everything done is one of `CultOp`'s, kept with the house.

@MainActor
final class CultDesk {
    private unowned let walk: HouseWalkabout
    /// How many things each of them has said, this time out.
    private var turns: [String: Int] = [:]
    private var knocks = 0

    init(_ walk: HouseWalkabout) {
        self.walk = walk
    }

    private var house: HouseStore { walk.house }
    var state: CultState { house.state.order }
    /// The story's a kid's. The grown-ups are shown round, and told how theirs are getting on.
    private var kid: Bool { walk.role == "kid" }
    private var day: String { MathStore.day() }

    /// Whether the hall's door and the screen's gate are open to whoever's playing.
    var hallOpen: Bool { !kid || state.rank >= .novice }
    var sanctumOpen: Bool { !kid || state.rank >= .keeper }
    /// What's in the way of them, until they are.
    var locks: [HouseGround.Post] { HouseCult.shut(door: hallOpen, gate: sanctumOpen) }
    /// Whether there's anything to show on a card of their own yet.
    var begun: Bool { kid && state.rank > .stranger }

    /// Whoever's playing is in the hall: the town's music gives way to something lower.
    var dark: Bool {
        guard let at = walk.stage.whereabouts?.at else { return false }
        return HouseCult.hall.holds(SIMD2(at.x, at.z))
    }

    // MARK: What's standing

    func standing(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        let H = HouseTown.hillHigh, s = state
        func up(_ p: SIMD2<Float>, _ y: Float = 0) -> SIMD3<Float> { SIMD3(p.x, H + y, p.y) }
        // The door, shut to anybody who isn't robed; and the gate in the screen, to anybody who isn't a Keeper.
        if !hallOpen {
            props.append(HouseProp(key: "cult:door", model: "cult:door", at: up(HouseCult.door - SIMD2(HouseCult.wall / 2, 0))))
            targets.append(HouseTarget(id: "cult:door", at: up(HouseCult.door + SIMD2(0.7, 0)), label: "Knock", reach: 1.5, symbol: "hand.raised.fill"))
        }
        if !sanctumOpen {
            props.append(HouseProp(key: "cult:gate", model: "cult:gate", at: up(HouseCult.gate)))
            targets.append(HouseTarget(id: "cultin:gate", at: up(HouseCult.gate + SIMD2(0.8, 0)), label: "Try the gate", reach: 1.4, symbol: "lock.fill"))
        }
        // The nave's candles: lit as a Novice lights them, and for good after.
        for (n, candle) in HouseCult.candles.enumerated() {
            if !kid || s.rank > .novice || s.did(HouseCult.candle(n)) {
                props.append(HouseProp(key: "cult:flame:\(n)", model: "cult:flame", at: up(candle, HouseCult.flameHigh), pops: true))
            } else if s.rank == .novice, s.did("met:cinder") {
                // (Reached from the aisle side of it.)
                let aisle = SIMD2<Float>(0, candle.y < HouseCult.door.y ? 0.5 : -0.5)
                targets.append(HouseTarget(id: "cultin:candle:\(n)", at: up(candle + aisle), label: "Light the candle", reach: 1.1, symbol: "flame.fill"))
            }
        }
        // The Book's lost pages, wherever the wind left them, for an Acolyte who's been asked to find them.
        if kid, s.rank == .acolyte, s.did("met:vellum") {
            for page in HouseCult.pages where !s.did(HouseCult.page(page.id)) {
                let at = SIMD3(page.at.x, HouseTown.height(at: page.at) ?? 0, page.at.y)
                props.append(HouseProp(key: "cult:page:\(page.id)", model: "cult:page", at: at, glows: true))
                targets.append(HouseTarget(id: "cult:page:\(page.id)", at: at, label: "Pick up the page", reach: 1.9, symbol: "doc.text.fill"))
            }
        }
        // The Spanner, on its plinth until it's carried off.
        if !kid || s.rank < .bearer {
            props.append(HouseProp(key: "cult:spanner", model: "cult:spanner", at: up(HouseCult.plinth, 1.0)))
            let granted = kid && s.rank == .keeper && s.did(HouseCult.spanner)
            targets.append(HouseTarget(id: "cultin:spanner", at: up(HouseCult.plinth + SIMD2(0.75, -0.2)), label: granted ? "Take the Sacred Spanner" : "Look at the Spanner",
                                       reach: 1.3, symbol: granted ? "wrench.adjustable.fill" : "eye.fill"))
        }
        for look in HouseCult.looks {
            targets.append(HouseTarget(id: (look.inside ? "cultin:" : "cult:") + look.id, at: up(look.at), label: look.label, reach: 1.25, symbol: look.symbol))
        }
        // What's left by the hydrant once it's over, for anybody in the family who's ended it: a saucer, or candles.
        let endings = Set(walk.people.compactMap { $0.state?.order.ending } + [s.ending].compactMap { $0 })
        let hydrant = HouseTuttles.spot, out = simd_normalize(hydrant)
        if endings.contains("opened") {
            let at = hydrant + out * 0.2 - SIMD2(-out.y, out.x) * 1.0
            props.append(HouseProp(key: "cult:saucer", model: "cult:saucer", at: SIMD3(at.x, 0, at.y)))
        }
        if endings.contains("tightened") { props.append(HouseProp(key: "cult:ring", model: "cult:ring", at: SIMD3(hydrant.x, 0, hydrant.y))) }
        // With the Spanner on its way, the hoods off the gravel are down at the circle, waiting.
        var sent: [String: SIMD2<Float>] = [:]
        if kid, s.rank == .bearer {
            for (n, id) in ["ember", "tallow", "moth"].enumerated() {
                let across = Float(n) - 1
                sent[id] = hydrant + out * (2.3 + abs(across) * 0.3) + SIMD2(-out.y, out.x) * (-1.6 + across * 1.5)
            }
        }
        walk.stage.cult.send(sent)
        walk.stage.setRobed(kid && s.robed)
        if dark { HouseMusic.shared.dread(true) }
    }

    // MARK: Using it

    func use(_ what: String) {
        let parts = what.split(separator: ":", maxSplits: 1).map(String.init)
        MathAudio.shared.play("tap", volume: 0.5)
        switch parts[0] {
        case "door":
            note("The door", CultScript.knock[min(knocks, CultScript.knock.count - 1)], symbol: "hand.raised.fill", voice: CultScript.sound("latch"))
            knocks += 1
        case "gate": note("The screen", CultScript.gateShut, symbol: "lock.fill")
        case "candle": if parts.count > 1, let n = Int(parts[1]) { light(n) }
        case "page": if parts.count > 1 { pick(parts[1]) }
        case "spanner": spanner()
        case "notice": note("The notice", CultScript.notice, symbol: "doc.text.fill")
        case "milk": note("The shelf", CultScript.milk, symbol: "eye.fill")
        case "valve": note("The Elder Valve", CultScript.valve(state.ending), symbol: "eye.fill")
        case "book":
            let today = day
            note("The Book of Drips", CultScript.reading(crisis: HouseTuttles.drama(on: today).title, day: VocabDay.number(today)), symbol: "book.fill",
                 voice: CultScript.sound("vellum"))
        case "pegs": pegs()
        default:
            if let member = HouseCult.member(parts[0]) { talk(member) }
        }
    }

    /// Something to read or look at: said, and that's all.
    private func note(_ who: String, _ text: String, symbol: String, footnote: String? = nil, voice: HouseVoice? = nil) {
        walk.answering = []
        walk.said = .init(who: who, text: text, symbol: symbol, footnote: footnote, voice: voice)
    }

    /// The robes on their pegs: a Novice's own goes on and comes off here.
    private func pegs() {
        guard kid, state.rank >= .novice else { return note("The pegs", CultScript.pegsLook, symbol: "tshirt.fill") }
        let on = state.robed
        walk.converse(.init(who: "The pegs", text: CultScript.pegsLook, symbol: "tshirt.fill", footnote: on ? "You're wearing yours." : "Yours is on its peg."),
                      [(on ? "Hang it up" : "Put it on", { [weak self] in self?.wear(!on) })])
    }

    /// Put the robe on, or take it off.
    func wear(_ on: Bool) {
        guard house.perform(.cult(.robe(on))) else { return }
        MathAudio.shared.play("equip", volume: 0.5)
        walk.said = nil
        walk.tell(on ? "Hood up. Nobody would know you." : "Robe off. You again.")
        walk.sent()
    }

    private func light(_ n: Int) {
        guard kid, house.perform(.cult(.mark(HouseCult.candle(n)))) else { return }
        MathAudio.shared.play("equip", volume: 0.5)
        let lit = state.candles
        note("The nave", CultScript.candle(lit), symbol: "flame.fill", footnote: "\(lit) of \(HouseCult.candles.count) lit.")
        walk.sent()
    }

    private func pick(_ id: String) {
        guard kid, house.perform(.cult(.mark(HouseCult.page(id)))) else { return }
        MathAudio.shared.play("goal", volume: 0.5)
        let found = state.pages
        note("A page of the Book of Drips", CultScript.page(id), symbol: "doc.text.fill",
             footnote: found == HouseCult.pages.count ? "That's all three. Brother Vellum will want them." : "\(found) of \(HouseCult.pages.count) found.")
        walk.sent()
    }

    private func spanner() {
        let s = state
        guard kid, s.rank == .keeper, s.did(HouseCult.spanner) else { return note("The Sacred Spanner", CultScript.spannerLook, symbol: "eye.fill") }
        guard rise(to: .bearer) else { return }
        note("The Sacred Spanner", CultScript.spannerTaken, symbol: "wrench.adjustable.fill", footnote: "Carry it down the hill to Tuttles.")
    }

    // MARK: Talking

    private func name(_ who: String?) -> (who: String, symbol: String, voice: HouseVoice?) {
        switch who {
        case "tuttles": ("Tuttles", "drop.fill", .tuttles)
        case "below": ("The One Below", "waveform", CultScript.sound("below"))
        case "higgins": ("Higgins", "bubble.left.fill", CultScript.sound("higgins"))
        case .some(let id): (HouseCult.member(id)?.name ?? "The Order", "bubble.left.fill", CultScript.sound(id))
        case nil: ("", "eye.fill", nil)
        }
    }

    /// A scene, a line at a time: "Go on…" between them, and `then` after the last. With nothing to come after, the
    /// last line's just said.
    private func play(_ lines: [CultScript.Line], from n: Int = 0, narrator: String = "The Order of the Hum", footnote: String? = nil, then: (() -> Void)? = nil) {
        guard n < lines.count else { then?(); return }
        let line = lines[n], last = n == lines.count - 1
        var by = name(line.who)
        if line.who == nil { by.who = narrator }
        if line.who == "tuttles" { walk.shudder() }
        let said = HouseWalkabout.Said(who: by.who, text: line.text, symbol: by.symbol, footnote: last ? footnote : nil, voice: by.voice)
        if last, then == nil {
            walk.answering = []
            walk.said = said
            return
        }
        walk.converse(said, [(line.reply ?? "Go on\u{2026}", { [weak self] in
            MathAudio.shared.play("tap", volume: 0.4)
            self?.play(lines, from: n + 1, narrator: narrator, footnote: footnote, then: then)
        })])
    }

    /// Which of their voices one of them's using: the High Hood's a butler again, to somebody who's seen under the hood.
    private func script(_ member: HouseCult.Member) -> (voice: CultScript.Voice, sound: HouseVoice, name: String) {
        if member.id == "hood", state.did(HouseCult.spanner), state.rank < .ended {
            return (CultScript.voice("higgins"), CultScript.sound("higgins"), "Higgins")
        }
        if member.id == "hood", state.rank == .ended { return (CultScript.voice("hood"), CultScript.sound("higgins"), "Higgins") }
        return (CultScript.voice(member.id), CultScript.sound(member.id), member.name)
    }

    private func next(_ lines: [String], _ id: String) -> String {
        guard !lines.isEmpty else { return "\u{2026}" }
        let n = turns[id, default: 0]
        turns[id] = n + 1
        return lines[(n + Int(HouseFinds.seed(id, day) % 97)) % lines.count]
    }

    /// Walk up to one of them.
    func talk(_ member: HouseCult.Member) {
        walk.stage.cult.hold(member.id)
        let s = state, voice = script(member).voice
        guard kid else {
            // A grown-up: a word of welcome, and how each of theirs is getting on.
            let reports = walk.people.filter { !$0.grown }.map { CultScript.report(name: $0.name, state: $0.state?.order ?? CultState()) }
            let n = turns[member.id, default: 0]
            turns[member.id] = n + 1
            let lines = voice.grown + reports
            return note(member.name, lines.isEmpty ? "\u{2026}" : lines[n % lines.count], symbol: "bubble.left.fill", voice: CultScript.sound(member.id))
        }
        // What the story wants of this one, the first time they're met at each turn of it.
        switch member.id {
        case "cinder" where s.rank == .novice && !s.did("met:cinder"):
            return play(CultScript.candlesTask) { [weak self] in
                self?.house.perform(.cult(.mark("met:cinder")))
                self?.walk.sent()
                self?.menu(member, "Well? They won't light themselves. I've asked them.")
            }
        case "vellum" where s.rank == .acolyte && !s.did("met:vellum"):
            return play(CultScript.pagesTask) { [weak self] in
                self?.house.perform(.cult(.mark("met:vellum")))
                self?.walk.sent()
                self?.menu(member, "The park. The museum. The seaside. I'd go myself, but the Book frets when I'm out.")
            }
        default: break
        }
        let lines: [String]
        switch s.rank {
        case .ended: lines = s.ending == "opened" ? voice.opened : voice.tightened
        case .novice, .acolyte, .keeper, .bearer: lines = voice.robed
        default: lines = voice.stranger
        }
        menu(member, next(lines, member.id))
    }

    /// What there is to say to one of them: the story's next step, when it's theirs; a word, once a day; and themselves.
    private func menu(_ member: HouseCult.Member, _ text: String, footnote: String? = nil) {
        let s = state, by = script(member)
        var options: [(String, () -> Void)] = []
        var hint = footnote
        // The story's step: first, once everything it wants is done; after the word, until then.
        var step: (say: String, then: () -> Void, ready: Bool)?
        switch (member.id, s.rank) {
        case ("wick", .stranger):
            step = ("Take a pamphlet", { [weak self] in self?.pamphlet(member) }, true)
        case ("wick", .postulant):
            step = ("Ask for a robe", { [weak self] in self?.robe(member) }, HouseCult.ready(s, for: .novice))
        case ("cinder", .novice):
            step = ("Ask for the Vigil", { [weak self] in self?.trial(member, for: .acolyte) }, HouseCult.ready(s, for: .acolyte))
        case ("vellum", .acolyte):
            step = ("Ask for the Reading", { [weak self] in self?.trial(member, for: .keeper) }, HouseCult.ready(s, for: .keeper))
        case ("hood", .keeper) where !s.did(HouseCult.spanner):
            step = ("Ask for the Last Question", { [weak self] in self?.trial(member, for: .bearer) }, HouseCult.ready(s, for: .bearer))
        default: break
        }
        if let step, step.ready { options.append((step.say, step.then)) }
        // A word: one from each of them a day.
        if HouseCult.hears(member, s.rank), !s.heard(member.id, on: day) {
            if walk.vocab.isEmpty {
                hint = hint ?? "Learn some words in Vocab, and the hoods will hear them."
            } else {
                options.append(("Say a word truly", { [weak self] in self?.ask(member) }))
                hint = hint ?? promise()
            }
        }
        if let step, !step.ready { options.append((step.say, step.then)) }
        options.append(("Ask about the Order", { [weak self] in
            guard let self else { return }
            menu(member, next(script(member).voice.about, member.id + ":about"))
        }))
        walk.converse(.init(who: by.name, text: text, symbol: "bubble.left.fill", footnote: hint, voice: by.sound), options)
    }

    /// What a word said truly is worth, to say under what they say.
    private func promise() -> String {
        let s = state
        guard let up = CultRank(rawValue: s.rank.rawValue + 1), HouseCult.truths(for: up) > s.truths else {
            return "A word said truly: \(HouseCult.wordCoins) coins. Each hood hears one a day."
        }
        return "A word said truly: \(HouseCult.wordCoins) coins. \(s.truths) of the \(HouseCult.truths(for: up)) that \(up.title) wants."
    }

    private func pamphlet(_ member: HouseCult.Member) {
        play(CultScript.takePamphlet, narrator: "The pamphlet") { [weak self] in
            guard let self else { return }
            house.perform(.cult(.pamphlet(day: day)))
            MathAudio.shared.play("equip", volume: 0.5)
            walk.sent()
            menu(member, "Show it to somebody. Anybody. Not Dumpling.", footnote: "A pamphlet, in your pocket. Somebody's in it who ought to see it.")
        }
    }

    private func robe(_ member: HouseCult.Member) {
        guard HouseCult.ready(state, for: .novice) else {
            return menu(member, CultScript.noRobeYet, footnote: "\(state.truths) of \(HouseCult.truths(for: .novice)) said truly.")
        }
        guard rise(to: .novice) else { return }
        play(CultScript.robe, footnote: "The Long Hall is open to you. The robe comes off at the pegs inside, or on your card.")
    }

    /// Go up a rank: paid for the once, and told.
    @discardableResult
    private func rise(to rank: CultRank) -> Bool {
        guard house.perform(.cult(.rise(to: rank))) else { return false }
        pay(rank)
        return true
    }

    private func pay(_ rank: CultRank) {
        let reward = HouseCult.reward(rank)
        MathAudio.shared.play("goal", volume: 0.8)
        if house.pay(key: "cult:rank:\(rank.rawValue)", coins: reward.coins, gems: reward.gems, from: "order") {
            walk.tell("\(rank.title) of the Order: +\(reward.coins) coins" + (reward.gems > 0 ? ", +\(reward.gems) gem\(reward.gems == 1 ? "" : "s")." : "."))
        }
        walk.sent()
    }

    // MARK: A word, put

    private func put(_ member: HouseCult.Member, key: String, round: Int, asked: [String], footnote: String?, then: @escaping (HuzzWord, Bool) -> Void) -> Bool {
        guard let word = HouseChats.word(for: key, me: walk.me, day: day, round: round, from: walk.vocab, not: asked) else { return false }
        let by = script(member)
        let options = HouseChats.options(for: word, from: walk.vocab, seed: HouseFinds.seed(key + walk.me + word.word, day))
        let text = HouseChats.fill(by.voice.ask[(round + Int(HouseFinds.seed(key, day) % 7)) % by.voice.ask.count], word: word.word)
        walk.converse(.init(who: by.name, text: text, symbol: "questionmark.bubble.fill", footnote: footnote, voice: by.sound),
                      options.texts.indices.map { n in (options.texts[n], { then(word, n == options.right) }) })
        return true
    }

    /// One of them hears the day's word.
    private func ask(_ member: HouseCult.Member) {
        let key = "cult:\(member.id)"
        let asked = put(member, key: key, round: 0, asked: [], footnote: nil) { [weak self] word, right in
            guard let self else { return }
            let today = day, voice = script(member).voice
            house.perform(.cult(.said(who: member.id, right: right, day: today)))
            var rng = MathRNG(seed: HouseFinds.seed(key + word.word, today))
            if right {
                MathAudio.shared.play("equip", volume: 0.5)
                let paid = house.pay(key: "cult:w:\(member.id):\(today)", coins: HouseCult.wordCoins, gems: 0, from: "order")
                menu(member, HouseChats.fill(voice.right[rng.int(voice.right.count)], word: word.word),
                     footnote: (paid ? "+\(HouseCult.wordCoins) coins. " : "") + "\(state.truths) word\(state.truths == 1 ? "" : "s") said truly.")
            } else {
                MathAudio.shared.play("deny", volume: 0.45)
                menu(member, HouseChats.fill(voice.wrong[rng.int(voice.wrong.count)], word: word.word, meaning: word.meaning), footnote: "Another word tomorrow.")
            }
            walk.sent()
        }
        if !asked { menu(member, "Learn a few words in Vocab first. The Hum's particular.") }
    }

    // MARK: A Trial

    private func trial(_ member: HouseCult.Member, for rank: CultRank) {
        let s = state, today = day
        guard HouseCult.ready(s, for: rank) else {
            let text: String
            switch rank {
            case .acolyte: text = CultScript.vigilNotYet
            case .keeper: text = CultScript.readingNotYet
            default: text = CultScript.lastNotYet.replacingOccurrences(of: "{n}", with: "\(s.truths)")
            }
            return menu(member, text, footnote: HouseCult.goal(s))
        }
        guard walk.vocabDone || walk.mathDone else {
            return menu(member, "Not on an idle day. Do Vocab's ten minutes, or Math's goal. Then come back, and we'll begin.", footnote: "A Trial's sat once some of the day's practice is done.")
        }
        guard s.tried != today else {
            return menu(member, "You've sat today's. The Hum is patient. Come back tomorrow: it'll be other words.", footnote: "One Trial a day.")
        }
        let opening: CultScript.Line
        switch rank {
        case .acolyte: opening = CultScript.vigil
        case .keeper: opening = CultScript.reading
        default: opening = CultScript.last
        }
        play([opening]) { [weak self] in
            guard let self else { return }
            house.perform(.cult(.tried(day: today)))
            walk.sent()
            question(member, for: rank, round: 0, right: 0, asked: [])
        }
    }

    private func question(_ member: HouseCult.Member, for rank: CultRank, round: Int, right: Int, asked: [String]) {
        let rounds = min(HouseCult.trialWords, walk.vocab.count), pass = min(HouseCult.trialPass, rounds)
        let trial = rank == .acolyte ? "The Vigil" : rank == .keeper ? "The Reading" : "The Last Question"
        guard round < rounds else { return verdict(member, for: rank, passed: right >= pass && rounds > 0, right: right, of: rounds) }
        let asking = put(member, key: "cult:trial:\(rank.rawValue)", round: round, asked: asked, footnote: "\(trial): \(round + 1) of \(rounds).") { [weak self] word, good in
            MathAudio.shared.play(good ? "equip" : "deny", volume: 0.45)
            self?.question(member, for: rank, round: round + 1, right: right + (good ? 1 : 0), asked: asked + [word.word])
        }
        if !asking { verdict(member, for: rank, passed: right >= pass && round > 0, right: right, of: round) }
    }

    private func verdict(_ member: HouseCult.Member, for rank: CultRank, passed: Bool, right: Int, of rounds: Int) {
        guard passed else {
            MathAudio.shared.play("deny", volume: 0.5)
            return menu(member, "Not truly enough. \(right) of \(rounds). The Hum is patient. Come back tomorrow: it'll be other words.", footnote: "One Trial a day.")
        }
        switch rank {
        case .acolyte:
            guard rise(to: .acolyte) else { return }
            play(CultScript.vigilPassed, footnote: HouseCult.goal(state))
        case .keeper:
            guard rise(to: .keeper) else { return }
            play(CultScript.readingPassed, footnote: "The Sanctum's open to you.")
        default:
            // The Last Question's answered: the hood comes down, and the Spanner's theirs to take.
            guard house.perform(.cult(.mark(HouseCult.spanner))) else { return }
            MathAudio.shared.play("goal", volume: 0.7)
            walk.sent()
            play(CultScript.unhooding, narrator: "The High Hood", footnote: "The Sacred Spanner is on its plinth.")
        }
    }

    // MARK: At the hydrant

    /// Tuttles is walked up to: true if what's said is the Order's business and not the day's crisis.
    func tuttles(crisis: @escaping () -> Void) -> Bool {
        guard kid else { return false }
        switch state.rank {
        case .seeker:
            // The pamphlet's in their pocket: shown to him, or not yet.
            walk.shudder()
            walk.converse(.init(who: "Tuttles", text: "You've got something. In your pocket. It's got my face on. Why's it got my FACE on.", symbol: "drop.fill",
                                footnote: "The Order's pamphlet.", voice: .tuttles),
                          [("Show him the pamphlet", { [weak self] in
                              self?.play(Array(CultScript.shown.dropFirst(0))) { [weak self] in
                                  guard let self else { return }
                                  house.perform(.cult(.mission))
                                  MathAudio.shared.play("goal", volume: 0.6)
                                  walk.sent()
                                  walk.answering = []
                                  walk.said = .init(who: "Tuttles", text: "GO. And if they ask, you've never met me. I'm just a hydrant you know.", symbol: "drop.fill",
                                                    footnote: "Join the Order: any hood will hear a word from you. Three said truly, then ask Brother Wick for a robe.", voice: .tuttles)
                              }
                          }), ("Not now", crisis)])
            return true
        case .bearer:
            // The Spanner's in their hand, and three hoods are waiting: now, or when they're ready.
            walk.shudder()
            walk.converse(.init(who: "Tuttles", text: "That's it. Isn't it. Behind your back. I can HEAR it. It's humming.", symbol: "drop.fill",
                                footnote: "The Sacred Spanner.", voice: .tuttles),
                          [("It's time", { [weak self] in self?.play(CultScript.arrival) { [weak self] in self?.choose() } }), ("Not yet", crisis)])
            return true
        default:
            return false
        }
    }

    private func choose() {
        walk.converse(.init(who: "The turning circle", text: CultScript.choose, symbol: "wrench.adjustable.fill", footnote: "Either way's an ending. Neither's the wrong one."),
                      [("Open him", { [weak self] in self?.end("opened") }), ("Tighten him", { [weak self] in self?.end("tightened") }),
                       ("Ask him what he wants", { [weak self] in
                           guard let self else { return }
                           walk.shudder()
                           walk.converse(.init(who: "Tuttles", text: CultScript.wants, symbol: "drop.fill", voice: .tuttles),
                                         [("Open him", { [weak self] in self?.end("opened") }), ("Tighten him", { [weak self] in self?.end("tightened") })])
                       })])
    }

    private func end(_ how: String) {
        guard house.perform(.cult(.end(how: how))) else { return }
        walk.shudder()
        play(how == "opened" ? CultScript.opening : CultScript.tightening, narrator: "The turning circle",
             footnote: how == "opened" ? "There'll be a saucer by him every morning now." : "There'll be candles round him every night now.")
        pay(.ended)
    }

    /// From the card: straight to the foot of the drive, where the pamphlets are.
    func goThere() {
        walk.sheet = nil
        guard let wick = HouseCult.member("wick") else { return }
        walk.stage.warp(to: wick.path[0] + SIMD2(1.6, 1.4), yaw: .pi)
        MathAudio.shared.play("door", volume: 0.4)
    }

    /// What Higgins says out on the drive, to somebody who knows.
    var higgins: String? {
        kid && state.did(HouseCult.spanner) ? CultScript.higginsKnows : nil
    }
}

#if DEBUG
extension HuzzWord {
    /// A few words for the hoods to ask, where none have been learned (the demo, with `--house-cult`).
    static let samples: [HuzzWord] = {
        let words: [(word: String, meaning: String, right: String, wrong: [String])] = [
            ("swift", "moving very fast", "fast", ["slow", "strong", "active"]),
            ("keen", "very eager or interested", "eager", ["bored", "clean", "nervous"]),
            ("fraud", "dishonest trickery used to gain money", "scam", ["honesty", "joke", "crime"]),
            ("urgent", "needing attention right away", "pressing", ["unimportant", "loud", "slow"]),
        ]
        return words.map { w in
            let wrong: [HuzzWord.Wrong] = w.wrong.map { HuzzWord.Wrong(text: $0, why: nil) }
            var word = HuzzWord(word: w.word, meaning: w.meaning, example: nil, right: w.right, wrong: wrong)
            word.id = "w:" + w.word
            return word
        }
    }()
}
#endif
