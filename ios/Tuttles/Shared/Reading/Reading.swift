import Foundation
import Observation

// ISEE Reading Comprehension practice (Andrew, 2026-11-30): one passage at a
// time, the passage beside its questions, a clock counting up from nothing, a
// highlighter for the passage and choices that can be crossed off. The
// questions are gone through in any order and can be changed; nothing is
// marked until every one is answered, and then each miss is gone over with
// the words that settle it shown in the passage.
//
// The real passages are from bought prep books, and the app's source is
// public, so they don't ship in it: they're downloaded from the website
// (/tuttles/api/reading/passages, supabase/migrations/00243) and kept on the
// device for when there's no connection. A level with none yet gets the
// placeholders the app does ship (Reading/Bank, `source` "placeholder").
// What's done is kept on this device (ReadingStore), and the scores are shared
// between a kid's devices through the website. Each passage's chest
// pays into the house's purse, which does go to the website (ReadingReveal.swift).


// MARK: - The two levels

/// How the real test's Reading Comprehension section differs by level: Lower
/// Level is 25 questions on 5 passages in 25 minutes, Middle Level 36 on 6 in
/// 35. Both ask four-choice questions of the same six kinds.
enum ReadingRules {
    /// Questions to a passage.
    static func questions(_ level: VocabLevel) -> Int { level == .lower ? 5 : 6 }
    /// Passages in the section.
    static func passages(_ level: VocabLevel) -> Int { level == .lower ? 5 : 6 }
    static func sectionMinutes(_ level: VocabLevel) -> Int { level == .lower ? 25 : 35 }
    /// Passages a day: the goal (Andrew, 2026-11-30).
    static let daily = 3

    /// The test's pace for one passage and its questions: 5:00 at Lower Level, 5:50 at Middle.
    static func paceMs(_ level: VocabLevel) -> Int { sectionMinutes(level) * 60_000 / passages(level) }

    /// How long a passage runs, in words.
    static func words(_ level: VocabLevel) -> ClosedRange<Int> { level == .lower ? 230...350 : 350...480 }

    /// "0:38 inside the test's pace", or over it.
    static func pace(ms: Int, level: VocabLevel) -> String {
        let spare = paceMs(level) - ms
        return spare >= 0 ? "\(VocabRules.clock(spare)) inside the test's pace" : "\(VocabRules.clock(spare)) over the test's pace"
    }
}

// MARK: - A passage and its questions

/// The six kinds of question the ISEE asks about a passage.
enum ReadingKind: String, Codable, CaseIterable, Hashable {
    case main, detail, inference, vocab, organization, tone

    var name: String {
        switch self {
        case .main: "Main idea"
        case .detail: "Supporting detail"
        case .inference: "Inference"
        case .vocab: "Word in context"
        case .organization: "Organization"
        case .tone: "Tone and style"
        }
    }

    /// One thing to hold on to for the next question of this kind.
    var tip: String {
        switch self {
        case .main: "The main idea covers the whole passage. If a choice fits only one paragraph, it's too small."
        case .detail: "This answer is written in the passage. Go back and find the sentence before you choose."
        case .inference: "An inference is one small step from what's written. If you can't point to the words it grows from, it's a guess."
        case .vocab: "Put each choice back into the sentence. The right one leaves the sentence meaning the same."
        case .organization: "Ask what job the sentence or paragraph is doing: starting something, turning, giving an example, wrapping up."
        case .tone: "Look at the words the author chose. Would someone bored, amused or admiring have picked those words?"
        }
    }
}

/// The ways a wrong choice is made to look right.
enum ReadingTrap: String, Codable, CaseIterable, Hashable {
    case narrow, broad, extreme, opposite, unsupported, borrowed, meaning, literal

    var name: String {
        switch self {
        case .narrow: "Too narrow"
        case .broad: "Too broad"
        case .extreme: "Too strong"
        case .opposite: "The opposite"
        case .unsupported: "Not in the passage"
        case .borrowed: "Borrowed words"
        case .meaning: "Wrong meaning here"
        case .literal: "Too literal"
        }
    }
}

struct ReadingChoice: Codable, Hashable {
    let text: String
    /// A wrong choice's kind of wrong, and why. The right one has neither.
    let trap: ReadingTrap?
    let why: String?
}

struct ReadingQuestion: Codable, Identifiable, Hashable {
    let id: String
    let kind: ReadingKind
    let stem: String
    /// Four, as on the test.
    let choices: [ReadingChoice]
    let answer: Int
    /// The words in the passage that settle it, quoted exactly.
    let evidence: [String]
    /// A word-in-context question's word, as the passage has it: marked there while the question is open.
    let focus: String?
    /// Why the right answer is right.
    let why: String
}

struct ReadingPassage: Codable, Identifiable, Hashable {
    let id: String
    /// Kept back until the passage is done: a title gives the main idea away.
    let title: String
    /// "Science", "History", "Contemporary life".
    let subject: String
    /// "placeholder": written for the app until there are real ones.
    let source: String
    let paragraphs: [String]
    let questions: [ReadingQuestion]

    /// The passage as it's shown and marked: a paragraph to a line. Highlights
    /// and the rest are places in this, counted the way the text view counts (UTF-16).
    var text: String { paragraphs.joined(separator: "\n") }
    var words: Int { text.split(whereSeparator: \.isWhitespace).count }

    /// Where a quote from the passage is in it.
    func range(of quote: String) -> Range<Int>? {
        let found = (text as NSString).range(of: quote)
        return found.location == NSNotFound ? nil : found.location..<(found.location + found.length)
    }

    /// Where the words that settle a question are.
    func evidence(for question: ReadingQuestion) -> [Range<Int>] {
        question.evidence.compactMap(range(of:))
    }

    /// Where a word-in-context question's word is: the whole word, not the inside of another.
    func focus(for question: ReadingQuestion) -> Range<Int>? {
        guard let word = question.focus,
              let pattern = try? NSRegularExpression(pattern: "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b") else { return nil }
        let text = text as NSString
        guard let found = pattern.firstMatch(in: text as String, range: NSRange(location: 0, length: text.length))?.range else { return nil }
        return found.location..<(found.location + found.length)
    }
}

enum ReadingBank {
    private struct File: Codable {
        let version: String
        let level: VocabLevel
        let passages: [ReadingPassage]
    }

    @MainActor private static var loaded: [VocabLevel: [ReadingPassage]] = [:]

    /// A level's passages, in the order they're given out.
    @MainActor static func passages(_ level: VocabLevel) -> [ReadingPassage] {
        if let hit = loaded[level] { return hit }
        let passages = Bundle.main.url(forResource: "reading-\(level.rawValue)", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.passages ?? []
        loaded[level] = passages
        return passages
    }
}

// MARK: - Highlights

/// The highlighter's marks: stretches of a passage's text, kept in order and never overlapping.
enum ReadingMarks {
    /// The marks with one more, run together with any it touches.
    static func adding(_ range: Range<Int>, to marks: [Range<Int>]) -> [Range<Int>] {
        guard !range.isEmpty else { return marks }
        var out: [Range<Int>] = []
        var new = range
        for mark in marks.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if mark.upperBound < new.lowerBound || mark.lowerBound > new.upperBound {
                out.append(mark)
            } else {
                new = min(mark.lowerBound, new.lowerBound)..<max(mark.upperBound, new.upperBound)
            }
        }
        out.append(new)
        return out.sorted { $0.lowerBound < $1.lowerBound }
    }

    /// The marks without the one at `index`, if there's one there.
    static func removing(at index: Int, from marks: [Range<Int>]) -> [Range<Int>] {
        marks.filter { !$0.contains(index) }
    }

    /// What was dragged over, tidied to whole words with no space at either
    /// end, the way a highlighter pen is used. Nil if it was nothing but space.
    static func snapped(_ range: Range<Int>, in text: String) -> Range<Int>? {
        let units = Array(text.utf16)
        var from = max(0, range.lowerBound), to = min(units.count, range.upperBound)
        while from < to, isSpace(units[from]) { from += 1 }
        while to > from, isSpace(units[to - 1]) { to -= 1 }
        guard from < to else { return nil }
        while from > 0, isWord(units[from]), isWord(units[from - 1]) { from -= 1 }
        while to < units.count, isWord(units[to - 1]), isWord(units[to]) { to += 1 }
        return from..<to
    }

    /// Whether any mark lies on any of the stretches.
    static func touch(_ marks: [Range<Int>], _ ranges: [Range<Int>]) -> Bool {
        marks.contains { mark in ranges.contains { $0.overlaps(mark) } }
    }

    private static func isSpace(_ unit: UInt16) -> Bool { unit == 32 || unit == 10 || unit == 9 }

    /// A letter, a digit, an apostrophe or a hyphen. (Half of a character too big for one unit counts: it's never split.)
    private static func isWord(_ unit: UInt16) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return true }
        return CharacterSet.alphanumerics.contains(scalar) || unit == 39 || unit == 0x2019 || unit == 45
    }
}

// MARK: - One go at a passage

/// A passage done: what was picked, how it came out, how long it took and what was highlighted.
struct ReadingResult: Codable, Hashable {
    let passage: String
    let level: VocabLevel
    /// The choice picked for each question.
    let picked: [Int]
    let correct: Int
    let total: Int
    let ms: Int
    let at: Date
    var marks: [Range<Int>] = []

    /// Done on another device, only the score comes down (ReadingStore.refreshResults):
    /// without what was picked there's nothing to go over.
    var canLookOver: Bool { picked.count == total }
}

/// A passage being worked on, and after it's marked, being gone over.
@MainActor
@Observable
final class ReadingAttempt: Identifiable {
    let id = UUID()
    let passage: ReadingPassage
    let level: VocabLevel
    /// Which of the level's passages it is, from 1.
    let number: Int

    /// The question that's open.
    private(set) var current = 0
    private(set) var picked: [Int?]
    private(set) var crossed: [Set<Int>]
    private(set) var marks: [Range<Int>] = []
    /// The highlighter is in hand: dragging over the passage marks it.
    var highlighting = true
    /// The clock starts from nothing when the passage opens.
    private(set) var started = Date()
    /// Set once every question is answered and it's been marked. Nothing can be changed after.
    private(set) var result: ReadingResult?
    /// The misses that have been gone over.
    private(set) var seen: Set<Int> = []

    init(passage: ReadingPassage, level: VocabLevel, number: Int) {
        self.passage = passage
        self.level = level
        self.number = number
        picked = Array(repeating: nil, count: passage.questions.count)
        crossed = Array(repeating: [], count: passage.questions.count)
    }

    /// One done before, opened again to look over.
    init(passage: ReadingPassage, level: VocabLevel, number: Int, result: ReadingResult) {
        self.passage = passage
        self.level = level
        self.number = number
        let count = passage.questions.count
        picked = (0..<count).map { result.picked.indices.contains($0) ? result.picked[$0] : nil }
        crossed = Array(repeating: [], count: count)
        marks = result.marks
        self.result = result
        seen = Set(0..<count)
        current = (0..<count).first { picked[$0] != passage.questions[$0].answer } ?? 0
    }

    var question: ReadingQuestion { passage.questions[current] }
    var count: Int { passage.questions.count }
    var answered: Int { picked.count { $0 != nil } }
    var isComplete: Bool { answered == count }
    var isMarked: Bool { result != nil }

    func elapsedMs(at now: Date) -> Int { result?.ms ?? max(0, Int(now.timeIntervalSince(started) * 1000)) }

    /// When the app was left, part way through.
    private var left: Date?

    /// The app's been left (a call, or the phone put away): that time isn't
    /// spent on the passage, so the clock leaves it out.
    func leave(at now: Date = Date()) {
        guard result == nil, left == nil else { return }
        left = now
    }

    func comeBack(at now: Date = Date()) {
        guard let away = left else { return }
        left = nil
        if result == nil { started += max(0, now.timeIntervalSince(away)) }
    }

    /// The clock from nothing again: the passage is only now in front of them.
    func startClock() {
        guard result == nil, answered == 0 else { return }
        started = Date()
    }

    // MARK: Getting about

    func go(to index: Int) {
        guard passage.questions.indices.contains(index) else { return }
        current = index
    }

    func next() { go(to: current + 1) }
    func previous() { go(to: current - 1) }

    /// The next question still to answer after the open one, going round to
    /// the start again. Nil when there's none but the open one.
    var nextUnanswered: Int? {
        (1..<max(1, count)).map { (current + $0) % count }.first { picked[$0] == nil }
    }

    // MARK: Answering

    /// Pick a choice for the open question, or put it down again. Nothing is marked yet.
    func pick(_ choice: Int) {
        guard result == nil, question.choices.indices.contains(choice) else { return }
        if picked[current] == choice {
            picked[current] = nil
        } else {
            picked[current] = choice
            crossed[current].remove(choice)
        }
    }

    /// Rule a choice out, the way they would with a pencil on the real test, or bring it back.
    func toggleCross(_ choice: Int) {
        guard result == nil, question.choices.indices.contains(choice) else { return }
        if crossed[current].contains(choice) {
            crossed[current].remove(choice)
        } else {
            crossed[current].insert(choice)
            if picked[current] == choice { picked[current] = nil }
        }
    }

    // MARK: The highlighter

    /// Mark what was dragged over, as whole words.
    func highlight(_ range: Range<Int>) {
        guard result == nil, let whole = ReadingMarks.snapped(range, in: passage.text) else { return }
        marks = ReadingMarks.adding(whole, to: marks)
    }

    /// Take away the mark that was clicked on. False if there was none there.
    @discardableResult func erase(at index: Int) -> Bool {
        guard result == nil else { return false }
        let left = ReadingMarks.removing(at: index, from: marks)
        guard left.count != marks.count else { return false }
        marks = left
        return true
    }

    func clearMarks() {
        guard result == nil else { return }
        marks = []
    }

    // MARK: Marking

    /// Every question answered: stop the clock and mark it.
    @discardableResult func finish(at now: Date = Date()) -> ReadingResult? {
        guard result == nil, isComplete else { return result }
        let picks = picked.map { $0 ?? -1 }
        let right = zip(picks, passage.questions).count { $0 == $1.answer }
        let done = ReadingResult(passage: passage.id, level: level, picked: picks, correct: right, total: count,
                                 ms: elapsedMs(at: now), at: now, marks: marks)
        result = done
        current = misses.first ?? 0
        return done
    }

    func isRight(_ index: Int) -> Bool { picked[index] == passage.questions[index].answer }

    /// The questions missed, in order.
    var misses: [Int] { result == nil ? [] : passage.questions.indices.filter { !isRight($0) } }

    /// The next miss not yet gone over.
    var nextMiss: Int? { misses.first { !seen.contains($0) && $0 != current } }

    func markSeen(_ index: Int) { seen.insert(index) }

    /// The proof for a question was under the highlighter before it was marked.
    func hadMarked(_ index: Int) -> Bool {
        ReadingMarks.touch(marks, passage.evidence(for: passage.questions[index]))
    }
}

// MARK: - What's kept

/// What Reading keeps on this device for one kid: each passage done and how it went.
@MainActor
@Observable
final class ReadingStore {
    static let shared = ReadingStore()

    private struct Saved: Codable {
        var results: [String: ReadingResult] = [:]
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    /// The passages downloaded from the website, by level. The same for everyone on this device.
    private var downloaded: [VocabLevel: [ReadingPassage]] = ReadingStore.cachedPassages()
    /// The demo and the tests use the placeholders only.
    private var bankOnly = false

    /// A level's passages, in the order they're given out: the downloaded
    /// ones, or the placeholders while there are none.
    func passages(_ level: VocabLevel) -> [ReadingPassage] {
        if !bankOnly, let real = downloaded[level], !real.isEmpty { return real }
        return ReadingBank.passages(level)
    }

    /// The real passages have never been downloaded to this device. Until they
    /// are, there's nothing to give out: the placeholders are for a level the website has none for.
    var needsPassages: Bool { !bankOnly && downloaded.isEmpty }

    /// Waits for some work, but only so long: past that it carries on without
    /// being waited for. For a phone with hardly any signal, where a request can take minutes to fail.
    static func wait(atMost limit: Duration, for work: @escaping @MainActor () async -> Void) async {
        let (ended, end) = AsyncStream<Void>.makeStream()
        Task {
            await work()
            end.finish()
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            end.finish()
        }
        for await _ in ended {}
        timer.cancel()
    }

    /// The passages as the website has them now, kept for next time. Left as
    /// they were if it can't be reached.
    func refreshPassages(_ store: ChatStore) async {
        guard !store.isDemo, let token = try? await store.client.auth.session.accessToken else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/reading/passages"))
        request.timeoutInterval = 30
        store.authorize(&request, token: token)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let levels = Self.levels(data) else { return }
        guard levels != downloaded else { return }
        downloaded = levels
        let url = Self.passagesFile
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private static func levels(_ data: Data) -> [VocabLevel: [ReadingPassage]]? {
        guard let byName = try? JSONDecoder().decode([String: [ReadingPassage]].self, from: data) else { return nil }
        return Dictionary(uniqueKeysWithValues: byName.compactMap { name, passages in
            VocabLevel(rawValue: name).map { ($0, passages) }
        })
    }

    private static func cachedPassages() -> [VocabLevel: [ReadingPassage]] {
        (try? Data(contentsOf: passagesFile)).flatMap(levels) ?? [:]
    }

    private static var passagesFile: URL {
        URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "io.mason.tuttles")
            .appending(path: "reading").appending(path: "passages.json")
    }

    /// Open the store for whoever the app is being used as.
    func open(for owner: UUID) {
        bankOnly = false
        guard self.owner != owner else { return }
        self.owner = owner
        saved = (try? Data(contentsOf: file(owner))).flatMap { try? Self.decoder.decode(Saved.self, from: $0) } ?? Saved()
    }

    /// For a look at it with nothing kept: the demo, and the tests.
    func openEmpty() {
        bankOnly = true
        owner = nil
        saved = Saved()
    }

    func result(for passage: String) -> ReadingResult? { saved.results[passage] }

    func record(_ result: ReadingResult) {
        let first = saved.results[result.passage] == nil
        saved.results[result.passage] = result
        // Its chest's coins go in now, whether or not the chest is watched being opened,
        // and the day's three done are 50 more.
        if first, owner != nil, !bankOnly {
            let chest = ReadingChest.earned(correct: result.correct, total: result.total)
            HouseStore.shared.pay(key: ReadingPay.key(result.passage), coins: chest.coins, gems: chest.gems, from: "reading")
            let day = MathStore.day(result.at)
            if done(on: day).count >= ReadingRules.daily {
                HouseStore.shared.pay(key: ReadingPay.dayKey(day), coins: ReadingPay.dayCoins, gems: 0, from: "reading")
            }
        }
        keep()
    }

    private func keep() {
        guard let owner, let data = try? Self.encoder.encode(saved) else { return }
        let url = file(owner)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Every passage done here, sent to the website so the Parent Dashboard
    /// can count them (/tuttles/api/reading/results). All of them each time:
    /// there are only so many passages, and sending one again is harmless.
    /// Nothing is sent from the parents' view of the kids, the demo or the tests.
    func upload(_ store: ChatStore) async {
        guard !bankOnly, owner != nil, !store.isDemo, !store.showingParentView,
              !saved.results.isEmpty,
              let token = try? await store.client.auth.session.accessToken else { return }
        struct Sent: Encodable {
            let passage: String
            let level: String
            let correct: Int
            let total: Int
            let ms: Int
            let at: Date
        }
        let results = saved.results.values.map {
            Sent(passage: $0.passage, level: $0.level.rawValue, correct: $0.correct, total: $0.total, ms: $0.ms, at: $0.at)
        }
        guard let body = try? Self.encoder.encode(["results": results]) else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/reading/results"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // A parent at their own Reading names themselves, as Math does: kept apart from the kids'.
        store.authorize(&request, token: token, mine: store.playingAsSelf)
        request.httpBody = body
        _ = try? await URLSession.shared.data(for: request)
    }

    /// A passage done, as the website keeps it: the score and not the choices.
    struct Kept: Decodable {
        let passage: String
        let level: VocabLevel
        let correct: Int
        let total: Int
        let ms: Int
        let at: Date
    }

    /// What's been done on their other devices, so a passage finished on the
    /// Mac isn't given out again on the phone. Left as it was if the website can't be reached.
    func refreshResults(_ store: ChatStore) async {
        guard !bankOnly, let owner, !store.isDemo, !store.showingParentView,
              let token = try? await store.client.auth.session.accessToken else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/reading/results"))
        request.timeoutInterval = 8
        store.authorize(&request, token: token, mine: store.playingAsSelf)
        struct Reply: Decodable { let results: [Kept] }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let reply = try? Self.decoder.decode(Reply.self, from: data),
              // Someone else may be using the app by now.
              self.owner == owner else { return }
        merge(reply.results)
    }

    /// Adds the ones not done here. One done here stays as it is: it has the
    /// choices too. Nothing is paid: the device it was done on did that.
    func merge(_ kept: [Kept]) {
        let new = kept.filter { saved.results[$0.passage] == nil }
        guard !new.isEmpty else { return }
        for one in new {
            saved.results[one.passage] = ReadingResult(passage: one.passage, level: one.level, picked: [], correct: one.correct,
                                                       total: one.total, ms: one.ms, at: one.at)
        }
        keep()
    }

    /// Nothing done yet, as far as this device knows.
    var isEmpty: Bool { saved.results.isEmpty }

    /// The passages done on a day (the family's, "2026-11-30"), at any level, in the order they were done.
    func done(on day: String) -> [ReadingResult] {
        saved.results.values.filter { MathStore.day($0.at) == day }.sorted { $0.at < $1.at }
    }

    /// This one was the day's third: the one that finished the day's goal.
    func finishedTheDay(_ result: ReadingResult) -> Bool {
        let day = done(on: MathStore.day(result.at))
        return day.count >= ReadingRules.daily && day[ReadingRules.daily - 1].passage == result.passage
    }

    /// A level's passages done, the newest first.
    func history(_ level: VocabLevel) -> [ReadingResult] {
        saved.results.values.filter { $0.level == level }.sorted { $0.at > $1.at }
    }

    /// How many were done each day.
    var perDay: [String: Int] {
        saved.results.values.reduce(into: [:]) { counts, result in counts[MathStore.day(result.at), default: 0] += 1 }
    }

    /// Days in a row with the day's three done, up to today, or to yesterday while today's aren't done yet.
    func streak(today: String) -> Int {
        let counts = perDay
        var day = (counts[today] ?? 0) >= ReadingRules.daily ? today : VocabDay.add(today, -1)
        var run = 0
        while (counts[day] ?? 0) >= ReadingRules.daily {
            run += 1
            day = VocabDay.add(day, -1)
        }
        return run
    }

    /// The first passage of the level not done yet, and which one it is (from 1).
    func next(_ level: VocabLevel) -> (passage: ReadingPassage, number: Int)? {
        let all = passages(level)
        guard let index = all.firstIndex(where: { saved.results[$0.id] == nil }) else { return nil }
        return (all[index], index + 1)
    }

    private func file(_ owner: UUID) -> URL {
        let root = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "io.mason.tuttles")
        return root.appending(path: "reading").appending(path: owner.uuidString.lowercased() + ".json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
