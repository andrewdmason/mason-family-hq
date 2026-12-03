import SceneKit

// The Order, as the walkabout has it (HouseCult.swift): what's standing
// about the hill and the hall for it just now, and what happens when
// somebody walks up to any of it and uses it. A hood's talked to; a word's
// put and answered; a candle's lit; a page is picked up; a Trial's sat; the
// Chalice is lifted, and the gate shuts; Tuttles is told; and after that
// it's the court, and a game with whichever of them is asked.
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
    /// The gate's shut on them and the hoods are round them: for as long as the Tasting's being told.
    private(set) var capturing = false
    /// Who a game of pickleball's on with, until the card that's telling it is put away.
    private(set) var playing: String?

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
    /// What's in the way of them, until they are (and the gate, however far in, while they're caught); and the
    /// court's net, once there's a court.
    var locks: [HouseGround.Post] { HouseCult.shut(door: hallOpen, gate: sanctumOpen && !capturing) + (court ? HouseCult.courtPosts : []) }
    /// Whether there's anything to show on a card of their own yet.
    var begun: Bool { kid && state.rank > .stranger }
    /// The Tasting's been and gone: for a kid who's been through it; for a grown-up, once any of theirs has.
    var over: Bool { kid ? state.rank >= .tasted : walk.people.contains { ($0.state?.order.rank ?? .stranger) >= .tasted } }
    /// And the pool's a pickleball court: once Tuttles has heard about it.
    var court: Bool { kid ? state.rank == .ended : walk.people.contains { ($0.state?.order.rank ?? .stranger) == .ended } }

    /// Whoever's playing is in the hall: the town's music gives way to something lower.
    var dark: Bool {
        guard let at = walk.stage.whereabouts?.at else { return false }
        return HouseCult.hall.holds(SIMD2(at.x, at.z))
    }

    // MARK: What's standing

    func standing(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        let H = HouseTown.hillHigh, s = state
        func up(_ p: SIMD2<Float>, _ y: Float = 0) -> SIMD3<Float> { SIMD3(p.x, H + y, p.y) }
        // The door, shut to anybody who isn't robed; and the gate in the screen, to anybody who isn't a Keeper (and
        // to a Keeper, once the Chalice is in their hand).
        if !hallOpen {
            props.append(HouseProp(key: "cult:door", model: "cult:door", at: up(HouseCult.door - SIMD2(HouseCult.wall / 2, 0))))
            targets.append(HouseTarget(id: "cult:door", at: up(HouseCult.door + SIMD2(0.7, 0)), label: "Knock", reach: 1.5, symbol: "hand.raised.fill"))
        }
        if !sanctumOpen || capturing {
            props.append(HouseProp(key: "cult:gate", model: "cult:gate", at: up(HouseCult.gate)))
            if !capturing {
                targets.append(HouseTarget(id: "cultin:gate", at: up(HouseCult.gate + SIMD2(0.8, 0)), label: "Try the gate", reach: 1.4, symbol: "lock.fill"))
            }
        }
        // The nave's candles: lit as a Novice lights them, and for good after. (All out, while they're caught.)
        for (n, candle) in HouseCult.candles.enumerated() {
            if !kid || s.rank > .novice || s.did(HouseCult.candle(n)) {
                if !capturing { props.append(HouseProp(key: "cult:flame:\(n)", model: "cult:flame", at: up(candle, HouseCult.flameHigh), pops: true)) }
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
        // The Chalice, on its plinth until it's lifted; and after all that, the club's first ball.
        let granted = kid && s.rank == .keeper && s.did(HouseCult.chalice)
        if over {
            props.append(HouseProp(key: "cult:firstball", model: "cult:firstball", at: up(HouseCult.plinth, 0.96)))
        } else if !capturing {
            props.append(HouseProp(key: "cult:chalice", model: "cult:chalice", at: up(HouseCult.plinth, 1.0)))
        }
        if !capturing {
            targets.append(HouseTarget(id: "cultin:chalice", at: up(HouseCult.plinth + SIMD2(0.75, -0.2)),
                                       label: over ? "Look at the plinth" : granted ? "Take the Sacred Chalice" : "Look at the Chalice",
                                       reach: 1.3, symbol: granted ? "cup.and.saucer.fill" : "eye.fill"))
            for look in HouseCult.looks {
                targets.append(HouseTarget(id: (look.inside ? "cultin:" : "cult:") + look.id, at: up(look.at), label: look.label, reach: 1.25, symbol: look.symbol))
            }
        }
        // Who's wanted somewhere other than their own ground: round the Keeper, with the gate shut; or, once the
        // pool's a court, on it. Two of them are always at it; a game with the kid has whoever it's with at the far
        // end, and those two watching from the side.
        var sent: [String: CultCast.Spot] = [:]
        let mid = HouseCult.courtMid
        if capturing {
            for spot in HouseCult.ring { sent[spot.id] = .init(at: spot.at, toward: HouseCult.captive) }
        } else if court {
            props.append(HouseProp(key: "cult:court", model: "cult:court", at: up(mid)))
            targets.append(HouseTarget(id: "cult:board", at: up(HouseCult.boardLook), label: "Read the club board", reach: 1.3, symbol: "list.number"))
            if let playing {
                props.append(HouseProp(key: "cult:ball", model: "cult:ball", at: up(mid)))
                sent[playing] = .init(at: HouseCult.courtWest, toward: HouseCult.courtEast)
                for (n, id) in HouseCult.regulars.filter({ $0 != playing }).enumerated() { sent[id] = .init(at: HouseCult.sidelines[n], toward: mid) }
            } else {
                props.append(HouseProp(key: "cult:rally", model: "cult:rally", at: up(mid)))
                sent[HouseCult.regulars[0]] = .init(at: HouseCult.courtWest, toward: HouseCult.courtEast)
                sent[HouseCult.regulars[1]] = .init(at: HouseCult.courtEast, toward: HouseCult.courtWest)
            }
        }
        walk.stage.setCourt(court)
        walk.stage.cult.sport(court)
        walk.stage.cult.send(sent)
        walk.stage.setRobed(kid && s.robed)
        if dark { HouseMusic.shared.dread(true) }
    }

    /// The card that was telling it has been put away: nobody's caught any more, and no game's on.
    func closed() {
        guard capturing || playing != nil else { return }
        capturing = false
        playing = nil
        walk.refresh()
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
        case "chalice": chalice()
        case "notice": note("The notice", CultScript.notice(ended: court), symbol: "doc.text.fill")
        case "milk": note("The shelf", CultScript.milk(ended: over), symbol: "eye.fill")
        case "valve": note("The Elder Valve", CultScript.valve(ended: court), symbol: "eye.fill")
        case "table": note("The table", CultScript.table(ended: over), symbol: "eye.fill")
        case "board": note("The club board", CultScript.board(wins: state.wins), symbol: "list.number")
        case "book":
            let today = day
            note("The Book of Drips", CultScript.reading(crisis: HouseTuttles.drama(on: today).title, day: VocabDay.number(today), ended: court), symbol: "book.fill",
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
             footnote: found == HouseCult.pages.count ? CultScript.pagesAll : "\(found) of \(HouseCult.pages.count) found.")
        walk.sent()
    }

    /// The plinth: the Chalice is looked at, until it's theirs to fetch. Lifted, the gate shuts.
    private func chalice() {
        let s = state
        if over { return note("The plinth", CultScript.chaliceAfter, symbol: "eye.fill") }
        guard kid, s.rank == .keeper, s.did(HouseCult.chalice) else { return note("The Sacred Chalice", CultScript.chaliceLook, symbol: "eye.fill") }
        capturing = true
        walk.stage.warp(to: HouseCult.captive, yaw: -.pi / 2)
        walk.refresh()
        MathAudio.shared.play("door", volume: 0.7)
        play(CultScript.captured, narrator: "The Sanctum") { [weak self] in self?.thumb() }
    }

    /// Caught: there's the thumb, or there's the gate, which has Brother Latch in front of it.
    private func thumb() {
        let cinder = name("cinder"), latch = name("latch")
        let give: (String, () -> Void) = ("Hold out your thumb", { [weak self] in self?.taste() })
        walk.converse(.init(who: cinder.who, text: CultScript.thumb, symbol: cinder.symbol, footnote: "Nine hoods, and the gate's shut.", voice: cinder.voice),
                      [give, ("Run for the gate", { [weak self] in
                          MathAudio.shared.play("deny", volume: 0.5)
                          self?.walk.converse(.init(who: latch.who, text: CultScript.noWayOut, symbol: latch.symbol, voice: latch.voice), [give])
                      })])
    }

    /// The Tasting, and what they make of it. Seen through to the end, it's done: put away before that, the Chalice
    /// is back on its plinth, to be lifted again.
    private func taste() {
        MathAudio.shared.play("tap", volume: 0.5)
        play(CultScript.tasting, narrator: "The Sanctum") { [weak self] in
            guard let self else { return }
            capturing = false
            guard rise(to: .tasted) else { walk.refresh(); return }
            note("The Sanctum", CultScript.letGo, symbol: "bandage.fill", footnote: "Tell Tuttles what the Tasting was.")
        }
    }

    // MARK: Talking

    private func name(_ who: String?) -> (who: String, symbol: String, voice: HouseVoice?) {
        switch who {
        case "tuttles": ("Tuttles", "drop.fill", .tuttles)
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

    /// What one of them says, how they sound and what they're called: the High Hood's Higgins again, to anybody
    /// who's seen under the hood.
    private func script(_ member: HouseCult.Member) -> (voice: CultScript.Voice, sound: HouseVoice, name: String) {
        if member.id == "hood", over { return (CultScript.voice("hood"), CultScript.sound("higgins"), "Higgins") }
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
            let lines = (court ? CultScript.grownClub : voice.grown) + reports, by = script(member)
            return note(by.name, lines.isEmpty ? "\u{2026}" : lines[n % lines.count], symbol: "bubble.left.fill", voice: by.sound)
        }
        // What the story wants of this one, the first time they're met at each turn of it.
        switch member.id {
        case "cinder" where s.rank == .novice && !s.did("met:cinder"):
            return play(CultScript.candlesTask) { [weak self] in
                self?.house.perform(.cult(.mark("met:cinder")))
                self?.walk.sent()
                self?.menu(member, CultScript.candlesNudge)
            }
        case "vellum" where s.rank == .acolyte && !s.did("met:vellum"):
            return play(CultScript.pagesTask) { [weak self] in
                self?.house.perform(.cult(.mark("met:vellum")))
                self?.walk.sent()
                self?.menu(member, CultScript.pagesNudge)
            }
        default: break
        }
        let lines: [String]
        switch s.rank {
        case .tasted, .ended: lines = voice.club
        case .novice, .acolyte, .keeper: lines = voice.robed
        default: lines = voice.stranger
        }
        menu(member, next(lines, member.id))
    }

    /// What there is to say to one of them: the story's next step, when it's theirs; a word, once a day; and themselves.
    private func menu(_ member: HouseCult.Member, _ text: String, footnote: String? = nil) {
        let s = state, by = script(member)
        var options: [(String, () -> Void)] = []
        var hint = footnote
        // Once they've had their taste it's pickleball, and nothing else: a game a day with each of them, when there's a court.
        if s.rank >= .tasted {
            if s.rank < .ended {
                hint = hint ?? CultScript.notBuiltYet
            } else if !s.heard(member.id, on: day) {
                if walk.vocab.isEmpty {
                    hint = hint ?? "Learn some words in Vocab, and they'll give you a game."
                } else {
                    options.append(("Play pickleball", { [weak self] in self?.challenge(member) }))
                    hint = hint ?? "A game: first to \(HouseCult.gamePoints) points, a word a point. A win's \(HouseCult.gameCoins) coins."
                }
            }
            options.append(("Ask about pickleball", { [weak self] in
                guard let self else { return }
                menu(member, next(script(member).voice.dinks, member.id + ":dinks"))
            }))
            return walk.converse(.init(who: by.name, text: text, symbol: "bubble.left.fill", footnote: hint, voice: by.sound), options)
        }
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
        case ("hood", .keeper) where !s.did(HouseCult.chalice):
            step = ("Ask for the Last Question", { [weak self] in self?.trial(member, for: .tasted) }, HouseCult.ready(s, for: .tasted))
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
            menu(member, CultScript.pamphletTaken, footnote: "A pamphlet, in your pocket. Something in it's been crossed out. Somebody ought to see it.")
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
            let what = rank == .tasted ? "Tasted, and found wanting" : rank == .ended ? "Life Member of the Order of the Dink" : "\(rank.title) of the Order"
            walk.tell("\(what): +\(reward.coins) coins" + (reward.gems > 0 ? ", +\(reward.gems) gem\(reward.gems == 1 ? "" : "s")." : "."))
        }
        walk.sent()
    }

    // MARK: A word, put

    private func put(_ member: HouseCult.Member, key: String, round: Int, asked: [String], footnote: String?, serving: Bool = false,
                     then: @escaping (HuzzWord, Bool) -> Void) -> Bool {
        guard let word = HouseChats.word(for: key, me: walk.me, day: day, round: round, from: walk.vocab, not: asked) else { return false }
        let by = script(member), lines = serving ? by.voice.serve : by.voice.ask
        let options = HouseChats.options(for: word, from: walk.vocab, seed: HouseFinds.seed(key + walk.me + word.word, day))
        let text = HouseChats.fill(lines[(round + Int(HouseFinds.seed(key, day) % 7)) % lines.count], word: word.word)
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
            default: text = CultScript.lastNotYet.replacingOccurrences(of: "{n}", with: "\(s.truths)".uppercased())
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
            // The Last Question's answered: they're sent to fetch the Chalice. That's all. Probably.
            guard house.perform(.cult(.mark(HouseCult.chalice))) else { return }
            MathAudio.shared.play("goal", volume: 0.7)
            walk.sent()
            play(CultScript.lastPassed, narrator: "The High Hood", footnote: "The Sacred Chalice is on its plinth.")
        }
    }

    // MARK: Pickleball

    /// The ball of the game that's on.
    private var ball: SCNNode? { walk.stage.prop("cult:ball")?.childNode(withName: "ball", recursively: false) }
    private var ends: (west: Float, east: Float) { (HouseCult.courtWest.x - HouseCult.courtMid.x + 0.45, HouseCult.courtEast.x - HouseCult.courtMid.x - 0.45) }

    /// One of them's asked for a game: onto the court, the kid at the east end and them at the west, and they serve.
    /// (Today's game with them is this one, however it goes.)
    private func challenge(_ member: HouseCult.Member) {
        let today = day
        guard kid, HouseCult.plays(member, state.rank) else { return }
        guard !state.heard(member.id, on: today) else { return menu(member, script(member).voice.played, footnote: "One game a day with each of them.") }
        guard !walk.vocab.isEmpty else { return menu(member, CultScript.noWords) }
        guard house.perform(.cult(.said(who: member.id, right: false, day: today))) else { return }
        playing = member.id
        walk.stage.warp(to: HouseCult.courtEast, yaw: -.pi / 2)
        MathAudio.shared.play("door", volume: 0.4)
        walk.sent()
        rally(member, round: 0, mine: 0, theirs: 0, asked: [])
    }

    /// A point: they serve a word; said truly, it's a winner past them, and if not, it's in the net and the point's theirs.
    private func rally(_ member: HouseCult.Member, round: Int, mine: Int, theirs: Int, asked: [String]) {
        let need = HouseCult.gamePoints, by = script(member)
        guard mine < need, theirs < need else { return result(member, mine: mine, theirs: theirs) }
        func score(_ m: Int, _ t: Int) -> String { "You \(m), \(by.name) \(t). First to \(need)." }
        ball?.removeAllActions()
        ball?.runAction(HouseCult.flight(from: ends.west, to: ends.east))
        let served = put(member, key: "cult:game:\(member.id)", round: round, asked: asked, footnote: score(mine, theirs), serving: true) { [weak self] word, good in
            guard let self else { return }
            MathAudio.shared.play(good ? "equip" : "deny", volume: 0.45)
            ball?.removeAllActions()
            ball?.runAction(good ? HouseCult.flight(from: ends.east, to: ends.west - 2.4, peak: 1.5, land: 0.1, time: 0.8)
                : HouseCult.flight(from: ends.east, to: 0.2, peak: 1.15, land: 0.12, time: 0.5))
            var rng = MathRNG(seed: HouseFinds.seed("cult:game" + member.id + word.word, day))
            let text = good ? by.voice.winner[rng.int(by.voice.winner.count)]
                : HouseChats.fill(by.voice.fault[rng.int(by.voice.fault.count)], word: word.word, meaning: word.meaning)
            let m = mine + (good ? 1 : 0), t = theirs + (good ? 0 : 1)
            walk.converse(.init(who: by.name, text: text, symbol: "bubble.left.fill", footnote: score(m, t), voice: by.sound),
                          [(m >= need || t >= need ? "Shake hands" : "Next point", { [weak self] in
                              self?.rally(member, round: round + 1, mine: m, theirs: t, asked: asked + [word.word])
                          })])
        }
        // (Out of words before anybody's got there: whoever's ahead has it.)
        if !served { result(member, mine: mine, theirs: theirs) }
    }

    private func result(_ member: HouseCult.Member, mine: Int, theirs: Int) {
        let by = script(member), today = day
        if mine > theirs {
            house.perform(.cult(.won(who: member.id, day: today)))
            MathAudio.shared.play("goal", volume: 0.7)
            let paid = house.pay(key: "cult:g:\(member.id):\(today)", coins: HouseCult.gameCoins, gems: 0, from: "order")
            walk.sent()
            menu(member, by.voice.beaten, footnote: (paid ? "+\(HouseCult.gameCoins) coins. " : "") + "\(state.wins) game\(state.wins == 1 ? "" : "s") won.")
        } else if mine == theirs {
            menu(member, CultScript.draw, footnote: "Another game tomorrow.")
        } else {
            MathAudio.shared.play("deny", volume: 0.5)
            menu(member, by.voice.beat, footnote: "Another game tomorrow.")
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
            walk.converse(.init(who: "Tuttles", text: CultScript.tuttlesSees, symbol: "drop.fill", footnote: "The Order's pamphlet.", voice: .tuttles),
                          [("Show him the pamphlet", { [weak self] in
                              self?.play(CultScript.shown) { [weak self] in
                                  guard let self else { return }
                                  house.perform(.cult(.mission))
                                  MathAudio.shared.play("goal", volume: 0.6)
                                  walk.sent()
                                  walk.answering = []
                                  walk.said = .init(who: "Tuttles", text: CultScript.sentUp, symbol: "drop.fill",
                                                    footnote: "Join the Order: any hood will hear a word from you. Three said truly, then ask Brother Wick for a robe.", voice: .tuttles)
                              }
                          }), ("Not now", crisis)])
            return true
        case .tasted:
            // Back down the hill with a plaster on: he's told, or not yet. (Told to the end, it's over.)
            walk.shudder()
            walk.converse(.init(who: "Tuttles", text: CultScript.tuttlesAsks, symbol: "drop.fill", footnote: "A plaster, with dinosaurs on.", voice: .tuttles),
                          [("Tell him everything", { [weak self] in
                              self?.play(CultScript.told, narrator: "The turning circle") { [weak self] in
                                  guard let self, house.perform(.cult(.end(how: "tasted"))) else { return }
                                  pay(.ended)
                                  note("The turning circle", CultScript.drained, symbol: "drop.fill",
                                       footnote: "The big place's pool is a pickleball court now. Every hood will want a game.")
                              }
                          }), ("Not now", crisis)])
            return true
        default:
            return false
        }
    }

    /// From the card: straight to the foot of the drive, where the pamphlets are; or, once there's a court, to the court.
    func goThere() {
        walk.sheet = nil
        if court {
            walk.stage.warp(to: HouseCult.boardLook, yaw: -.pi / 2)
        } else if let wick = HouseCult.member("wick") {
            walk.stage.warp(to: wick.path[0] + SIMD2(1.6, 1.4), yaw: .pi)
        }
        MathAudio.shared.play("door", volume: 0.4)
    }

    /// What Higgins says out on the drive, to somebody who's seen under the hood.
    var higgins: String? {
        kid && state.rank >= .tasted ? CultScript.higginsKnows(ended: state.rank == .ended) : nil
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
