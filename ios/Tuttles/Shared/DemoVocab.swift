import Foundation

/// Vocab on made-up progress, with no sign-in or network: `--demo`, for the
/// simulator. `--vocab` opens on it, `--vocab-late` starts the session two
/// questions from its end, to get to the last screen, `--vocab-slow` makes
/// every answer take two seconds to save, as on a bad connection, 
/// `--vocab-second` has today's session done and a second one under way,
/// `--vocab-offline` plays the way the real app does, on the phone with
/// nothing to reach (VocabOffline.swift), over a few made-up words, and
/// `--vocab-path` is that with some of the path walked already: a gold stage
/// with its boss beaten, one with its boss waiting, and one part-way through.
/// `--vocab-climb` with it cuts the words into twenty stages, so the whole
/// climb is there to look at, from the trailhead to the summit. With either
/// of those two, `--vocab-late` has the session one question from its end and
/// its chest, and `--vocab-wrong <n>` has the first n of them missed.
/// `--vocab-goal` is `--vocab-offline` with nineteen words mastered already.
/// `--vocab-pictures` asks words that have a picture (VocabPictures.swift).
@MainActor
enum DemoVocab {
    private struct Card {
        let kind: VocabQuestion.Kind
        let stem: String
        let choices: [String]
        let correct: Int
        let isNew: Bool
        let feedback: (Int?) -> VocabFeedback
    }

    private static func word(_ title: String, _ pos: String, _ meaning: String, _ example: String, _ hook: String,
                             tip: String, parts: [VocabFeedback.Part] = [], correct: Int, why: [Int: String]) -> (Int?) -> VocabFeedback {
        { choice in
            VocabFeedback(result: choice == nil ? "dontknow" : choice == correct ? "correct" : "wrong",
                          correctIndex: correct, chosenWhy: choice.flatMap { why[$0] }, tip: tip, title: title, pos: pos,
                          meaning: meaning, example: example, hook: hook, parts: parts, mastered: title == "abundant" && choice == correct)
        }
    }

    private static let cards: [Card] = CommandLine.arguments.contains("--vocab-pictures") ? pictured : usual

    private static let usual: [Card] = [
        Card(kind: .syn, stem: "BENEVOLENT", choices: ["generous", "hostile", "beneficial", "violent"], correct: 0, isNew: true,
             feedback: word("benevolent", "adjective", "kind and wanting to help others",
                            "A benevolent neighbor shoveled every driveway on the street.",
                            "Bene means good, as in benefit: a benevolent person wishes you good.",
                            tip: "Start from the word part. Bene- is good, so look for the kindest choice.",
                            parts: [.init(part: "bene-", meaning: "good, well"), .init(part: "vol", meaning: "to wish")],
                            correct: 0, why: [1: "Hostile is the opposite: unfriendly.", 2: "It looks alike, but beneficial describes a thing that helps, not a kind person.", 3: "It only sounds a little alike."])),
        Card(kind: .sc, stem: "After a week of rain the garden was ______, with tomatoes on every vine.",
             choices: ["barren", "abundant", "abrupt", "adequate"], correct: 1, isNew: false,
             feedback: word("abundant", "adjective", "more than enough; plentiful",
                            "Wildflowers were abundant after the wet spring.",
                            "Think of a bun dance: so many buns they're dancing off the table.",
                            tip: "The clue is \"on every vine\": you need a word for plenty.",
                            correct: 1, why: [0: "Barren is the opposite: nothing grows.", 2: "It looks alike, but abrupt means sudden.", 3: "Adequate is just enough, which is too weak for every vine."])),
        Card(kind: .part, stem: "The word part \"-less\" means…", choices: ["full of", "again", "without", "before"], correct: 2, isNew: false,
             feedback: { choice in
                 VocabFeedback(result: choice == nil ? "dontknow" : choice == 2 ? "correct" : "wrong", correctIndex: 2,
                               chosenWhy: choice == 0 ? "That's -ful, its opposite." : nil,
                               tip: "Try it on a word you know: fearless is without fear.", title: "-less", pos: "suffix",
                               meaning: "without", example: "As in fearless and careless.", hook: "Less of something, all the way down to none.",
                               parts: [], mastered: false)
             }),
        Card(kind: .syn, stem: "RELUCTANT", choices: ["eager", "unwilling", "relaxed", "reliable"], correct: 1, isNew: true,
             feedback: word("reluctant", "adjective", "not wanting to do something",
                            "He was reluctant to jump into the cold lake.",
                            "Picture dragging your feet to the edge of the diving board.",
                            tip: "Reluctant is a holding-back word, so it leans negative. Rule out the cheerful choices first.",
                            correct: 1, why: [0: "Eager is the opposite.", 2: "It starts the same, but relaxed means calm.", 3: "A look-alike: reliable means you can count on it."])),
    ]

    private static let pictured: [Card] = [
        Card(kind: .syn, stem: "ORDEAL", choices: ["bargain", "terrible experience", "command", "celebration"], correct: 1, isNew: false,
             feedback: word("ordeal", "noun", "a very painful or difficult experience", "Getting lost in the woods overnight was a frightening ordeal.", "",
                            tip: "", correct: 1, why: [0: "A bargain is a good deal, which only sounds alike.", 2: "That's an order.", 3: "That's something happy, the opposite."])),
        Card(kind: .syn, stem: "SHREWD", choices: ["rude", "clever", "noisy", "torn"], correct: 1, isNew: false,
             feedback: word("shrewd", "adjective", "clever and good at judging things", "The shrewd shopper found the best deal.", "",
                            tip: "", correct: 1, why: [0: "Rude only sounds alike.", 2: "Noisy has nothing to do with it.", 3: "You may be thinking of shredded."])),
        Card(kind: .syn, stem: "PRECARIOUS", choices: ["unsafe", "careful", "valuable", "funny"], correct: 0, isNew: false,
             feedback: word("precarious", "adjective", "unsafe and likely to fall or fail", "The vase sat in a precarious spot on the shelf's edge.", "",
                            tip: "", correct: 0, why: [1: "Careful looks alike, but it's how you'd need to be.", 2: "You may be thinking of precious.", 3: "You may be thinking of hilarious."])),
        Card(kind: .syn, stem: "CLAMOR", choices: ["shellfish", "beauty", "loud noise", "ladder"], correct: 2, isNew: false,
             feedback: word("clamor", "noun", "a loud, confused noise", "The clamor of the crowd filled the stadium.", "",
                            tip: "", correct: 2, why: [0: "That's a clam.", 1: "You may be thinking of glamour.", 3: "You may be thinking of clamber, to climb."])),
        Card(kind: .syn, stem: "CATALYST", choices: ["list", "disaster", "pet", "cause of change"], correct: 3, isNew: false,
             feedback: word("catalyst", "noun", "something that causes or speeds up change", "Her speech was the catalyst for the school's recycling program.", "",
                            tip: "", correct: 3, why: [0: "You may be thinking of catalog.", 1: "You may be thinking of catastrophe.", 2: "It only starts with cat."])),
    ]

    /// Whose Vocab is being played, and each one's questions today. The demo's
    /// session is a short one, so finishing it stands for the whole day.
    private static var player = DemoFamily.sebastian.id
    private static var today: [UUID: Int] = [DemoFamily.oscar.id: 56]

    static func answered(_ kid: UUID) -> Int { today[kid] ?? 0 }

    /// Sebastian's day is a big one.
    static func goal(_ level: VocabLevel, _ answered: Int) -> VocabOverview.Goal {
        let goal = level == .middle ? 90 : VocabRuleSet.dayQuestions
        return .init(answered: answered, goal: goal, done: answered >= goal)
    }

    static func known(_ level: VocabLevel) -> VocabKnown {
        level == .middle ? .init(known: 80, started: 55, ready: 160, total: 200) : .init(known: 165, started: 100, ready: 160, total: 200)
    }

    private static var answered = 0
    private static var correct = 0
    private static var missed: [VocabSummary.Missed] = []
    private static var elapsed = 0
    /// A short session, to get through its screens quickly (the real one is 25).
    private static let total = 8
    private static let limit = 600_000

    private static var card: Card { cards[answered % cards.count] }

    /// An answer's trip to the website and back.
    /// Today's session is done and another was started.
    private static var second: Bool { CommandLine.arguments.contains("--vocab-second") }

    static var delay: Duration { CommandLine.arguments.contains("--vocab-slow") ? .seconds(2) : .zero }

    private static func question(_ index: Int) -> VocabQuestion? {
        guard index < total else { return nil }
        let c = cards[index % cards.count]
        return VocabQuestion(position: index + 1, total: total, kind: c.kind, stem: c.stem, choices: c.choices,
                             isNew: c.isNew, allowDontKnow: true, key: key(c))
    }

    private static func state() -> VocabState {
        if answered >= total {
            return VocabState(sessionId: "demo", elapsedMs: elapsed, limitMs: limit, noDontKnow: false, question: nil,
                              summary: VocabSummary(total: total, correct: correct, wrong: total - correct, dontknow: 0, elapsedMs: elapsed,
                                                    limitMs: limit, newItems: total / 2, masteredGained: 2, missed: missed,
                                                    counted: total, day: goal(player == DemoFamily.sebastian.id ? .middle : .lower, answered(player))))
        }
        return VocabState(sessionId: "demo", elapsedMs: elapsed, limitMs: limit, noDontKnow: false,
                          question: question(answered), summary: nil, nextIfRight: question(answered + 1))
    }

    /// The card's answer, as the website sends it with the question.
    private static func key(_ c: Card) -> VocabQuestion.Key {
        let right = c.feedback(c.correct)
        return VocabQuestion.Key(correctIndex: c.correct, whys: c.choices.indices.map { c.feedback($0).chosenWhy },
                                 masteredIfRight: right.mastered, tip: right.tip, title: right.title, pos: right.pos,
                                 meaning: right.meaning, example: right.example, hook: right.hook, parts: right.parts)
    }

    static func begin(_ who: UUID) -> VocabState {
        player = who
        let late = CommandLine.arguments.contains("--vocab-late")
        answered = late ? total - 2 : second ? 5 : 0
        // The three missed below, and the rest right.
        correct = late ? answered - 3 : 0
        elapsed = late ? 452_000 : 0
        missed = late ? [.init(title: "reluctant", meaning: "not wanting to do something"),
                         .init(title: "candid", meaning: "honest and direct"),
                         .init(title: "-less", meaning: "without")] : []
        return state()
    }

    static func answer(choice: Int?, ms: Int) -> VocabAnswer {
        let c = card
        let feedback = c.feedback(choice)
        if feedback.isCorrect { correct += 1 } else if !missed.contains(where: { $0.title == feedback.title }) {
            missed.append(.init(title: feedback.title, meaning: feedback.meaning))
        }
        answered += 1
        elapsed += ms
        today[player, default: 0] += 1
        if answered >= total { today[player] = max(VocabRuleSet.dayQuestions, Self.answered(player)) }
        return VocabAnswer(feedback: feedback, state: state())
    }

    private static func overview(_ level: VocabLevel, answered: Int, streak: Int, mastered: Int, almost: Int, learning: Int) -> VocabOverview {
        if second, level == .lower {
            let first = VocabOverview.Done(elapsedMs: 140_000, limitMs: limit, correct: total - 2, total: total)
            var it = overview(level, done: true, streak: streak, mastered: mastered, almost: almost, learning: learning, first: first)
            it.inProgress = .init(answered: 5, total: total)
            return it
        }
        return overview(level, done: goal(level, answered).done, answered: answered, streak: streak, mastered: mastered, almost: almost, learning: learning, first: nil)
    }

    private static func overview(_ level: VocabLevel, done: Bool, answered: Int = 0, streak: Int, mastered: Int, almost: Int, learning: Int, first: VocabOverview.Done?) -> VocabOverview {
        let latest = first ?? VocabOverview.Done(elapsedMs: 470_000, limitMs: limit, correct: 18, total: 22)
        let days = (0..<14).map { i in
            VocabOverview.Day(day: "2026-11-\(String(format: "%02d", 7 + i))", done: i == 13 ? done : i > 13 - streak - (done ? 0 : 1) || i % 4 == 1)
        }
        return VocabOverview(
            level: level, questions: total, today: "2026-11-20",
            doneToday: done ? latest : nil,
            inProgress: nil, sessionsToday: done ? 1 : 0, sessionsDone: done ? [latest] : [], streak: streak, recentDays: days,
            counts: ["mastered": mastered, "almost": almost, "learning": learning, "new": 500 - mastered - almost - learning - 3, "removed": 3],
            totalWords: 497, parts: .init(met: 14, mastered: 5, total: 50),
            trouble: [
                .init(id: "w:reluctant", title: "reluctant", meaning: "not wanting to do something", misses: 3),
                .init(id: "w:candid", title: "candid", meaning: "honest and direct", misses: 2),
                .init(id: "w:meager", title: "meager", meaning: "very small in amount", misses: 2),
                .init(id: "p:mal", title: "mal-", meaning: "bad", misses: 1),
            ],
            accuracy: level == .lower ? 0.78 : 0.84,
            sort: .init(done: level == .middle, left: sortWords.count),
            day: goal(level, first?.total ?? answered),
            goal: .init(target: 200, mastered: mastered, by: "2027-01-10", pace: level == .lower ? .ahead : .behind, off: 6, refresher: level == .lower ? .due : nil))
    }

    /// Made-up words, commonest first, each with a near-synonym for its question.
    private static let sortWords: [(String, String)] = [
        ("happy", "glad"), ("large", "big"), ("begin", "start"), ("quick", "fast"), ("angry", "mad"),
        ("simple", "easy"), ("silent", "quiet"), ("brave", "bold"), ("ancient", "very old"), ("assist", "help"),
        ("purchase", "buy"), ("reply", "answer"), ("error", "mistake"), ("wealthy", "rich"), ("locate", "find"),
        ("gather", "collect"), ("damp", "slightly wet"), ("fragile", "easily broken"), ("vacant", "empty"), ("weary", "tired"),
        ("abundant", "plentiful"), ("candid", "honest"), ("reluctant", "unwilling"), ("meager", "scanty"), ("jovial", "cheerful"),
        ("frugal", "thrifty"), ("gullible", "easily fooled"), ("hasty", "rushed"), ("keen", "eager"), ("coax", "persuade"),
        ("diminish", "shrink"), ("elated", "overjoyed"), ("benevolent", "kindly"), ("somber", "gloomy"), ("placid", "calm"),
        ("arid", "dry"), ("brisk", "lively"), ("cunning", "sly"), ("dwindle", "lessen"), ("feeble", "weak"),
        ("obstinate", "stubborn"), ("lucid", "clear"), ("prudent", "wise"), ("tedious", "boring"), ("vivid", "bright"),
    ]

    /// Vocab kept on the phone, as after a first sync, with the website out of reach ever since.
    static func local(path: Bool = false) -> VocabLocal? {
        let words = sortWords.enumerated().map { index, word in
            let others = { (step: Int) in
                (1...3).map { VocabItem.Trap(text: sortWords[(index + $0 * step) % sortWords.count].1, why: "That's another word's meaning.") }
            }
            let form = { (key: String, step: Int) in
                VocabItem.Form(key: key, kind: "syn", stem: word.0.uppercased(), answer: word.1, traps: others(step),
                               tip: "Try it in a sentence of your own.")
            }
            return VocabItem(id: "w:\(word.0)", title: word.0, pos: "adjective", meaning: word.1,
                             example: "A sentence with \(word.0) in it.", hook: "Say it in a sentence about your own day.",
                             parts: [], rank: index + 1, forms: [form("syn1", 7), form("syn2", 11)])
        }
        let rules = VocabRuleSet(testDate: "2027-01-11", newWordsStopDays: 7, sessionNewUnknown: 3, dailyNewParts: 4, partEvery: 4,
                                 gapByStage: [1, 3, 7, 21], masteredGapMax: 30, retiredGap: 365,
                                 dayGoalMs: limit, questionMaxMs: 30_000, dayGoalFrom: "2026-11-22")
        let climb = path && CommandLine.arguments.contains("--vocab-climb")
        let pack = VocabPack(content: VocabContent(version: "demo", level: .lower, words: climb ? Array(words.prefix(40)) : words, parts: []), contentVersion: "demo",
                             rules: rules, tz: "America/Los_Angeles", name: "Oscar", level: .lower, questions: 8, limitMs: limit,
                             progress: path ? walked(words) : CommandLine.arguments.contains("--vocab-goal") ? halfway(words) : [], sessions: path ? [beatenBoss] : [],
                             sort: .init(done: true, through: 0), goal: path ? nil : listed(words))
        let folder = FileManager.default.temporaryDirectory.appending(path: "tuttles-demo-vocab-\(UUID().uuidString)")
        let local = VocabLocal.start(in: folder, with: pack)
        // Stages of five, so these few words make a path worth looking at.
        if path { local?.stageSize = climb ? 2 : 5 }
        // `--vocab-late`: the session's been played here up to its last
        // question, the first `--vocab-wrong <n>` of them missed.
        let args = CommandLine.arguments
        if let local, args.contains("--vocab-late") {
            let wrong = args.firstIndex(of: "--vocab-wrong").flatMap { args.indices.contains($0 + 1) ? Int(args[$0 + 1]) : nil } ?? 0
            var state = local.begin()
            while let question = state.question, question.position < question.total,
                  let next = local.answer(session: state.sessionId, position: question.position,
                                          choice: question.position <= wrong ? nil : question.key?.correctIndex, ms: 4_000) {
                state = next
            }
        }
        return local
    }

    /// All of the words to master in two weeks, begun three days ago.
    private static func listed(_ words: [VocabItem]) -> VocabGoal {
        let today = VocabDay.of(Date(), zone: "America/Los_Angeles")
        return VocabGoal(words: words.map(\.id), by: VocabDay.add(today, 10), days: 3, span: 7, start: .init(day: VocabDay.add(today, -3), steps: 40), began: 10,
                         asks: [today: 90], refresherQuestions: 10, refresherEvery: 3)
    }

    /// `--vocab-goal`: nineteen of them mastered, and the next one a right answer away.
    private static func halfway(_ words: [VocabItem]) -> [VocabProgress] {
        let today = VocabDay.of(Date(), zone: "America/Los_Angeles")
        return words.prefix(30).enumerated().map { index, word in
            let mastered = index < 19, days = mastered ? 3 : index == 19 ? 2 : 1
            let since = VocabDay.add(today, index <= 19 ? -9 : -2), last = VocabDay.add(today, -2)
            return VocabProgress(item: word.id, stage: days, dueOn: mastered ? VocabDay.add(today, 9) : today, fast: false, firstSeenOn: since, lastSeenOn: last,
                                 lastCorrectOn: last, correctDays: days, rightSince: since, formsRight: ["syn1"], lastForm: "syn1", seen: days,
                                 rightCount: days, wrongCount: 0, dontknowCount: 0, masteredAt: mastered ? "2026-12-20T20:00:00.000Z" : nil, removedAt: nil)
        }
    }

    /// The first 14 words as someone a few days in would have them: five
    /// mastered, five met with two still being learned, four of the next five found.
    private static func walked(_ words: [VocabItem]) -> [VocabProgress] {
        let today = VocabDay.of(Date(), zone: "America/Los_Angeles")
        let before = VocabDay.add(today, -3)
        return words.prefix(14).enumerated().map { index, word in
            // Known at first sight, mostly; a few that took (or are taking) learning.
            let stage: Int = [2: 3, 6: 2, 8: 1, 11: 0, 13: 1][index] ?? 3
            let known = ![2, 6, 8, 11, 13].contains(index)
            return VocabProgress(item: word.id, stage: stage, dueOn: stage >= 3 ? VocabDay.add(today, 30) : today, fast: known,
                                 firstSeenOn: before, lastSeenOn: before, lastCorrectOn: stage > 0 ? before : nil,
                                 correctDays: stage, formsRight: stage > 0 ? ["syn1"] : [], lastForm: "syn1", seen: known ? 1 : 3,
                                 rightCount: known ? 1 : stage, wrongCount: known ? 0 : stage <= 1 ? 3 : 1, dontknowCount: 0,
                                 masteredAt: stage >= 3 ? "2026-11-21T20:00:00.000Z" : nil, removedAt: nil)
        }
    }

    /// The first stage's boss round, won a few days ago.
    private static var beatenBoss: VocabLocalSession {
        let day = VocabDay.add(VocabDay.of(Date(), zone: "America/Los_Angeles"), -2)
        var session = VocabLocalSession(id: "00000000-0000-0000-0000-0000000000b1", day: day, total: 5, limitMs: 75_000,
                                        noDontKnow: true, startedAt: "\(day)T20:00:00.000Z")
        session.answered = 5
        session.correct = 5
        session.elapsedMs = 41_000
        session.finishedAt = "\(day)T20:01:00.000Z"
        session.boss = 1
        return session
    }

    static func home(parent: Bool, kid: String?) -> VocabHome {
        let oscar = overview(.lower, answered: answered(DemoFamily.oscar.id), streak: 4, mastered: 31, almost: 46, learning: 22)
        let sebastian = overview(.middle, answered: answered(DemoFamily.sebastian.id), streak: 6, mastered: 48, almost: 61, learning: 17)
        if parent {
            return VocabHome(view: "parent", name: nil, daysLeft: DemoFamily.daysLeft, overview: nil, kids: [
                .init(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000a")!, name: "Oscar", overview: oscar),
                .init(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000b")!, name: "Sebastian", overview: sebastian),
            ])
        }
        let name = kid ?? "Oscar"
        return VocabHome(view: "kid", name: name, daysLeft: DemoFamily.daysLeft, overview: name == "Sebastian" ? sebastian : oscar, kids: nil)
    }

    static func list(canEdit: Bool) -> VocabList {
        let seed: [(String, String, String, VocabStatus, Int)] = [
            ("reluctant", "adjective", "not wanting to do something", .learning, 3),
            ("candid", "adjective", "honest and direct", .learning, 2),
            ("meager", "adjective", "very small in amount", .learning, 2),
            ("abundant", "adjective", "more than enough; plentiful", .mastered, 0),
            ("benevolent", "adjective", "kind and wanting to help others", .almost, 0),
            ("coax", "verb", "to gently persuade", .almost, 0),
            ("diminish", "verb", "to make or become smaller", .mastered, 0),
            ("elated", "adjective", "extremely happy", .mastered, 0),
            ("frugal", "adjective", "careful about spending", .almost, 1),
            ("gullible", "adjective", "easily fooled", .new, 0),
            ("hasty", "adjective", "done too quickly", .new, 0),
            ("idle", "adjective", "not busy or working", .removed, 0),
            ("jovial", "adjective", "cheerful and friendly", .new, 0),
            ("keen", "adjective", "sharp, or very eager", .new, 0),
        ]
        var words: [VocabRow] = []
        for (i, w) in seed.enumerated() {
            let unmet = w.3 == .new || w.3 == .removed
            let known = w.0 == "benevolent"
            let example: String = known ? "A benevolent neighbor shoveled every driveway on the street." : "She gave a \(w.0) answer."
            let hook: String = known ? "Bene means good, as in benefit: a benevolent person wishes you good." : "Say it in a sentence about your own day."
            let pieces: [VocabFeedback.Part] = known ? [.init(part: "bene-", meaning: "good, well"), .init(part: "vol", meaning: "to wish")] : []
            words.append(VocabRow(id: "w:\(w.0)", title: w.0, pos: w.1, meaning: w.2, example: example, hook: hook, parts: pieces,
                                  status: w.3, dueOn: unmet ? nil : "2026-11-22", seen: unmet ? 0 : 4 + w.4, right: unmet ? 0 : 4,
                                  misses: w.4, trouble: w.4 >= 2, rank: i))
        }
        let partSeed: [(String, String, String, VocabStatus)] = [
            ("bene-", "prefix", "good, well", .mastered), ("mal-", "prefix", "bad", .learning),
            ("-less", "suffix", "without", .almost), ("scrib/script", "root", "to write", .new),
        ]
        var parts: [VocabRow] = []
        for (i, p) in partSeed.enumerated() {
            let met = p.3 != .new
            parts.append(VocabRow(id: "p:\(p.0)", title: p.0, pos: p.1, meaning: p.2, example: "benefit, benevolent",
                                  hook: "Spot it at the front of a word.", parts: [], status: p.3, dueOn: nil,
                                  seen: met ? 3 : 0, right: met ? 2 : 0, misses: p.3 == .learning ? 1 : 0, trouble: false, rank: i))
        }
        return VocabList(words: words, parts: parts, canEdit: canEdit)
    }
}
