import Foundation
import Observation

// Practice test sections (Andrew, 2026-12-23): one ISEE section a day for each
// kid up to the test, taken against its clock the way it will be on the day,
// then gone over: each miss is tried again before it's explained, and a parent
// can go through the same misses with them (SectionParentViews.swift).
//
// The website keeps the order, the questions and the results
// (/tuttles/api/sections, src/lib/tuttles/sections.ts). The next few sections
// are kept on the device, so one can be taken with no connection and its
// result sent later.

enum SectionKind: String, Codable, Hashable, CaseIterable {
    case verbal, quantitative, reading, math

    var name: String {
        switch self {
        case .verbal: "Verbal Reasoning"
        case .quantitative: "Quantitative Reasoning"
        case .reading: "Reading Comprehension"
        case .math: "Mathematics Achievement"
        }
    }

    /// On the day's list, where it has to be clear it's a test to sit down to (sectionTitle in study-plan.ts).
    var testTitle: String { "Practice test: \(name)" }

    /// Beside a clock, where there isn't room for all of it.
    var shortName: String {
        switch self {
        case .verbal: "Verbal"
        case .quantitative: "Quantitative"
        case .reading: "Reading"
        case .math: "Mathematics"
        }
    }

    var icon: String {
        switch self {
        case .verbal: "character.book.closed"
        case .quantitative: "scalemass"
        case .reading: "text.book.closed"
        case .math: "function"
        }
    }

    /// Its words can have maths in them, written between dollar signs.
    var hasMath: Bool { self == .quantitative || self == .math }
}

struct SectionChoice: Codable, Hashable {
    let text: String
    /// Why it's wrong, for a wrong one, and the kind of wrong if that's known.
    var why: String?
    var trap: String?
}

struct SectionQuestion: Codable, Hashable, Identifiable {
    let id: String
    /// What it tests: "Synonyms", "Fractions", "Inference".
    let skill: String
    let stem: String
    var columnA: String?
    var columnB: String?
    let choices: [SectionChoice]
    let answer: Int
    let why: String
    var steps: [String]?
    var tip: String?
    var diagram: MathDiagram?
    /// A figure as a picture, base64.
    var image: String?
    /// Which of the section's passages it's about, and the words there that settle it.
    var passage: Int?
    var evidence: [String]?
}

struct PracticeSection: Codable, Hashable, Identifiable {
    struct Passage: Codable, Hashable {
        let title: String
        let paragraphs: [String]
        var text: String { paragraphs.joined(separator: "\n") }
    }

    let id: String
    let level: VocabLevel
    let kind: SectionKind
    let minutes: Int
    let title: String
    let source: String
    let questions: [SectionQuestion]
    let passages: [Passage]

    var limitMs: Int { minutes * 60_000 }
    /// Written for Tuttles rather than from a published test.
    var isOriginal: Bool { id.hasPrefix("tuttles-") }

    /// Where the words that settle a question are in its passage.
    func evidence(_ index: Int) -> [Range<Int>] {
        let question = questions[index]
        guard let at = question.passage, passages.indices.contains(at) else { return [] }
        let text = passages[at].text as NSString
        return (question.evidence ?? []).compactMap {
            let found = text.range(of: $0)
            return found.location == NSNotFound ? nil : found.location..<(found.location + found.length)
        }
    }
}

/// Something done while taking a section, and when on its clock. Nothing shows
/// it: it's kept so how one went can be asked about, such as whether a passage
/// was read (Andrew, 2027-01-01). What each means is in supabase/migrations/00269_tuttles_section_steps.sql.
struct SectionStep: Codable, Hashable {
    enum Did: String, Codable {
        case open, pick, clear, cross, uncross, flag, unflag, passage, question, away, back, sentback, finish
    }
    let at: Int
    let `do`: Did
    var q: Int? = nil
    var pick: Int? = nil
    /// How long they were gone, by the real clock.
    var away: Int? = nil

    /// More than anyone does: a stuck key doesn't fill the phone.
    static let most = 3000
}

/// A section taken: what was picked, how it came out, and the second tries at the misses.
struct SectionResult: Codable, Hashable {
    let section: String
    let level: VocabLevel
    let kind: SectionKind
    /// The choice picked for each question, -1 for none.
    let picked: [Int]
    /// The one picked on trying a miss again, -1 until it has been.
    var retried: [Int]
    let questionMs: [Int]
    /// The questions answered once time was up, by place.
    let late: [Int]
    let correct: Int
    /// How many of those were answered in the time.
    let inTime: Int
    let total: Int
    let ms: Int
    let at: Date
    /// Gone over with a parent. Only the website says.
    var reviewed: [Int] = []
    /// What they did, step by step. It's for the website, which doesn't send it back.
    var steps: [SectionStep]? = nil

    /// How many misses are still to go over: it counts for its day once there are none (missesLeft in sections.ts).
    var missesLeft: Int { max(0, total - correct - retried.indices.count(where: isGoneOver)) }

    /// A miss they've tried again, or that a parent has gone over with them.
    func isGoneOver(_ index: Int) -> Bool {
        retried.indices.contains(index) && retried[index] >= 0 || reviewed.contains(index)
    }

    /// The questions not got right, in order.
    func misses(in section: PracticeSection) -> [Int] {
        section.questions.indices.filter { !picked.indices.contains($0) || picked[$0] != section.questions[$0].answer }
    }

    /// The questions they raced through with time to spare.
    func rushed(in section: PracticeSection) -> [Int] {
        guard picked.count == section.questions.count, questionMs.count == picked.count else { return [] }
        let used = questionMs.reduce(0) { $0 + min($1, SectionRush.questionMostMs) }
        guard section.limitMs - used > SectionRush.lastMinuteMs else { return [] }
        return SectionRush.places(in: section, picked: picked, questionMs: questionMs)
    }

    /// The misses still to try again. One gone over with a parent needn't be.
    func toTryAgain(in section: PracticeSection) -> [Int] {
        misses(in: section).filter { !isGoneOver($0) }
    }

    /// How each kind of question went, the worst first.
    func skills(in section: PracticeSection) -> [(name: String, right: Int, total: Int)] {
        let missed = Set(misses(in: section))
        var tally: [String: (right: Int, total: Int)] = [:]
        for (index, question) in section.questions.enumerated() {
            tally[question.skill, default: (0, 0)].total += 1
            if !missed.contains(index) { tally[question.skill, default: (0, 0)].right += 1 }
        }
        return tally.map { (name: $0.key, right: $0.value.right, total: $0.value.total) }.sorted {
            let (a, b) = (Double($0.right) / Double($0.total), Double($1.right) / Double($1.total))
            return a == b ? $0.name < $1.name : a < b
        }
    }
}

/// A place in the order: the kind, and the section to take, or nil while there are no questions for it.
struct SectionSlot: Codable, Hashable {
    let kind: SectionKind
    let section: String?
}

/// Racing through to be done (Andrew, 2026-12-24). The website works it out
/// too, for the parents (rushed in src/lib/tuttles/sections.ts): change one, change both.
enum SectionRush {
    /// A question given less than this wasn't worked out.
    static func quickMs(_ kind: SectionKind) -> Int {
        switch kind {
        case .verbal: 3000
        case .reading: 4000
        case .quantitative, .math: 8000
        }
    }

    /// What one that was rushed gets on being sent back to it, at least.
    static func lookMs(_ kind: SectionKind) -> Int { kind == .verbal ? 10_000 : 20_000 }

    /// A passage given less than this, questions and all, wasn't read.
    static let passageMs = 60_000
    /// Fewer than this many is only a few easy ones.
    static let fewest = 3
    /// With less than this left, guessing the rest is the right thing to do.
    static let lastMinuteMs = 60_000
    /// The most one question counts for in the time used, so sitting out the clock on one doesn't hide the rest.
    static let questionMostMs = 300_000

    /// The questions rushed. None when most of them are right: they're just quick.
    static func places(in section: PracticeSection, picked: [Int], questionMs: [Int]) -> [Int] {
        var passages: [Int: Int] = [:]
        for (index, question) in section.questions.enumerated() { if let at = question.passage { passages[at, default: 0] += questionMs[index] } }
        let quick = section.questions.indices.filter { index in
            questionMs[index] < quickMs(section.kind) || section.questions[index].passage.map { passages[$0, default: 0] < passageMs } ?? false
        }
        let right = quick.count { picked[$0] == section.questions[$0].answer }
        return quick.count < fewest || right * 2 > quick.count ? [] : quick
    }

    /// How long to stay on why a miss was wrong before moving on: about as long as reading it takes.
    static func readingSeconds(_ question: SectionQuestion, picks: [Int]) -> Double {
        let whys = picks.compactMap { question.choices.indices.contains($0) ? question.choices[$0].why : nil }
        let words = (whys + [question.why] + (question.steps ?? [])).reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count }
        return min(20, max(5, Double(words) / 4))
    }
}

// MARK: - Taking one

/// A section being taken. It's kept as it goes (`saved`), so a call, a flat
/// battery or closing the app loses nothing, and the clock only runs while it's open.
@MainActor
@Observable
final class SectionAttempt: Identifiable {
    struct Saved: Codable {
        let section: String
        var current = 0
        var picked: [Int]
        var crossed: [Set<Int>]
        var flagged: Set<Int> = []
        /// The highlighter's marks, a list for each passage.
        var marks: [[Range<Int>]]
        var late: Set<Int> = []
        var questionMs: [Int]
        /// The ones rushed and sent back to, with the time each had had by then.
        var sentBack: [Int: Int]? = nil
        /// What's been done so far, and when they left if they're away. Nil from an older app.
        var steps: [SectionStep]? = nil
        var left: Date? = nil
    }

    let id = UUID()
    let section: PracticeSection
    private(set) var saved: Saved
    /// The time's been counted up to here; nil while the clock's stopped.
    private var mark: Date?

    init(_ section: PracticeSection, saved: Saved? = nil) {
        self.section = section
        let count = section.questions.count
        if let saved, saved.section == section.id, saved.picked.count == count {
            self.saved = saved
        } else {
            self.saved = Saved(section: section.id, picked: Array(repeating: -1, count: count),
                               crossed: Array(repeating: [], count: count),
                               marks: Array(repeating: [], count: section.passages.count),
                               questionMs: Array(repeating: 0, count: count))
        }
    }

    var current: Int { saved.current }
    var question: SectionQuestion { section.questions[saved.current] }
    var count: Int { section.questions.count }
    var picked: Int? { saved.picked[saved.current] >= 0 ? saved.picked[saved.current] : nil }
    var crossed: Set<Int> { saved.crossed[saved.current] }
    var answered: Int { saved.picked.count { $0 >= 0 } }
    var blanks: [Int] { saved.picked.indices.filter { saved.picked[$0] < 0 } }
    var marks: [Range<Int>] { question.passage.map { saved.marks[$0] } ?? [] }

    // MARK: The clock

    private func pending(_ now: Date) -> Int { mark.map { max(0, Int(now.timeIntervalSince($0) * 1000)) } ?? 0 }
    func spentMs(at now: Date = .now) -> Int { saved.questionMs.reduce(0, +) + pending(now) }
    func leftMs(at now: Date = .now) -> Int { section.limitMs - spentMs(at: now) }
    func isOver(at now: Date = .now) -> Bool { leftMs(at: now) <= 0 }

    func run(at now: Date = .now) {
        guard mark == nil else { return }
        mark = now
        if saved.steps?.isEmpty ?? true { step(.open, at: now) } else { back(at: now) }
    }

    // MARK: Step by step

    private func step(_ did: SectionStep.Did, pick: Int? = nil, away: Int? = nil, at now: Date) {
        guard saved.steps?.count ?? 0 < SectionStep.most else { return }
        saved.steps = (saved.steps ?? []) + [.init(at: spentMs(at: now), do: did, q: saved.current, pick: pick, away: away)]
    }

    /// Somewhere else. On a Mac with the section still open behind, the clock runs on.
    func leave(at now: Date = .now) {
        guard saved.left == nil else { return }
        step(.away, at: now)
        saved.left = now
    }

    /// (With no time away if the app was closed on them before it could say they'd left.)
    func back(at now: Date = .now) {
        step(.back, away: saved.left.map { max(0, Int(now.timeIntervalSince($0) * 1000)) }, at: now)
        saved.left = nil
    }

    /// Only the passage is showing, or the question over it.
    func showing(passageOnly: Bool, at now: Date = .now) { step(passageOnly ? .passage : .question, at: now) }

    /// The time since it was last counted goes to the open question.
    private func count(to now: Date) {
        saved.questionMs[saved.current] += pending(now)
        if mark != nil { mark = now }
    }

    func stop(at now: Date = .now) {
        guard mark != nil else { return }
        count(to: now)
        mark = nil
        leave(at: now)
    }

    // MARK: Getting about, and answering

    func go(to index: Int, at now: Date = .now) {
        guard section.questions.indices.contains(index), index != saved.current else { return }
        count(to: now)
        saved.current = index
        step(.open, at: now)
    }

    /// Sent back to and not yet given a proper look.
    func rushedLeft(at now: Date = .now) -> [Int] {
        let look = SectionRush.lookMs(section.kind)
        return (saved.sentBack ?? [:]).filter { index, before in
            saved.questionMs[index] + (index == saved.current ? pending(now) : 0) - before < look
        }.keys.sorted()
    }

    /// On finishing: with time left, whatever was raced through has to be gone back to first. Empty when it can finish.
    func sendBack(at now: Date = .now) -> [Int] {
        count(to: now)
        guard leftMs(at: now) > SectionRush.lastMinuteMs else { return [] }
        for index in SectionRush.places(in: section, picked: saved.picked, questionMs: saved.questionMs) where saved.sentBack?[index] == nil {
            saved.sentBack = (saved.sentBack ?? [:]).merging([index: saved.questionMs[index]]) { old, _ in old }
        }
        let rushed = rushedLeft(at: now)
        if !rushed.isEmpty { step(.sentback, at: now) }
        return rushed
    }

    /// The question after this one: of those sent back to, while there are any.
    func following(at now: Date = .now) -> Int? {
        let left = isOver(at: now) ? [] : rushedLeft(at: now).filter { $0 != current }
        return left.first { $0 > current } ?? left.first ?? (current + 1 < count ? current + 1 : nil)
    }

    /// Pick a choice for the open question, or put it down again.
    func pick(_ choice: Int, at now: Date = .now) {
        guard question.choices.indices.contains(choice) else { return }
        count(to: now)
        let index = saved.current
        saved.picked[index] = saved.picked[index] == choice ? -1 : choice
        saved.crossed[index].remove(choice)
        step(saved.picked[index] == choice ? .pick : .clear, pick: choice, at: now)
        if saved.picked[index] >= 0, isOver(at: now) { saved.late.insert(index) } else { saved.late.remove(index) }
    }

    /// Rule a choice out, or bring it back.
    func toggleCross(_ choice: Int, at now: Date = .now) {
        guard question.choices.indices.contains(choice) else { return }
        let index = saved.current
        if saved.crossed[index].remove(choice) == nil {
            saved.crossed[index].insert(choice)
            if saved.picked[index] == choice { saved.picked[index] = -1; saved.late.remove(index) }
        }
        step(saved.crossed[index].contains(choice) ? .cross : .uncross, pick: choice, at: now)
    }

    /// To come back to.
    func toggleFlag(at now: Date = .now) {
        if saved.flagged.remove(saved.current) == nil { saved.flagged.insert(saved.current) }
        step(saved.flagged.contains(saved.current) ? .flag : .unflag, at: now)
    }

    func highlight(_ range: Range<Int>) {
        guard let at = question.passage, let whole = ReadingMarks.snapped(range, in: section.passages[at].text) else { return }
        saved.marks[at] = ReadingMarks.adding(whole, to: saved.marks[at])
    }

    func erase(at place: Int) -> Bool {
        guard let at = question.passage else { return false }
        let left = ReadingMarks.removing(at: place, from: saved.marks[at])
        guard left.count != saved.marks[at].count else { return false }
        saved.marks[at] = left
        return true
    }

    /// Stop the clock and mark it. What's blank is wrong, as on the test.
    func finish(at now: Date = .now) -> SectionResult {
        count(to: now)
        mark = nil
        step(.finish, at: now)
        let right = section.questions.indices.filter { saved.picked[$0] == section.questions[$0].answer }
        return SectionResult(section: section.id, level: section.level, kind: section.kind, picked: saved.picked,
                             retried: Array(repeating: -1, count: count), questionMs: saved.questionMs, late: saved.late.sorted(),
                             correct: right.count, inTime: right.count { !saved.late.contains($0) }, total: count,
                             ms: spentMs(at: now), at: now, steps: saved.steps)
    }
}

// MARK: - What's kept

@MainActor
@Observable
final class SectionStore {
    static let shared = SectionStore()

    private struct Saved: Codable {
        var level: VocabLevel?
        var plan: [SectionSlot] = []
        var sections: [String: PracticeSection] = [:]
        var results: [String: SectionResult] = [:]
        var attempt: SectionAttempt.Saved?
        /// Results, or second tries, the website hasn't had.
        var unsent: Set<String> = []
    }

    struct Payload: Codable {
        let level: VocabLevel
        let plan: [SectionSlot]
        let sections: [PracticeSection]
        let results: [SectionResult]
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    /// The website has been asked since it was opened, whether or not it answered.
    private(set) var asked = false

    var level: VocabLevel? { saved.level }
    var plan: [SectionSlot] { saved.plan }
    /// Those taken, the newest first.
    var results: [SectionResult] { saved.results.values.sorted { $0.at > $1.at } }
    var hasUnsent: Bool { !saved.unsent.isEmpty }

    func section(_ id: String) -> PracticeSection? { saved.sections[id] }
    func result(_ id: String) -> SectionResult? { saved.results[id] }

    /// The one to take now: the first in the order whose questions are here.
    var next: PracticeSection? { saved.plan.lazy.compactMap { $0.section.flatMap { self.saved.sections[$0] } }.first }

    /// The one left part way through.
    var unfinished: SectionAttempt? {
        guard let attempt = saved.attempt, let section = saved.sections[attempt.section], saved.results[section.id] == nil else { return nil }
        return SectionAttempt(section, saved: attempt)
    }

    /// Those finished on a day (the family's, "2026-12-24").
    func done(on day: String) -> [SectionResult] { results.filter { MathStore.day($0.at) == day } }

    /// The one that stands for a day: the last with its misses gone over, or else the last.
    func taken(on day: String) -> SectionResult? {
        let all = done(on: day)
        return all.first { $0.missesLeft == 0 } ?? all.first
    }

    /// Passages kept back for the reading sections to come, or used by one: Reading's own practice leaves them alone.
    var passages: Set<String> {
        let ids = saved.plan.compactMap(\.section) + saved.results.keys
        return Set(ids.filter { $0.hasPrefix("reading:") }.flatMap { $0.dropFirst("reading:".count).split(separator: "+").map(String.init) })
    }

    /// Open the store for whoever the app is being used as.
    func open(for owner: UUID) {
        guard self.owner != owner else { return }
        self.owner = owner
        asked = false
        saved = (try? Data(contentsOf: file(owner))).flatMap { try? Self.decoder.decode(Saved.self, from: $0) } ?? Saved()
    }

    /// With nothing kept or sent: the tests.
    func open(_ payload: Payload) {
        owner = nil
        asked = true
        saved = Saved()
        take(payload)
    }

    /// The demo's: kept for each of them until the app's closed.
    func openDemo(_ who: DemoFamily.Kid) {
        open(for: who.id)
        asked = true
        if saved.level == nil { take(DemoSections.payload(who.level)) }
    }

    /// Where an attempt has got to.
    func keep(_ attempt: SectionAttempt) {
        guard saved.results[attempt.section.id] == nil else { return }
        saved.attempt = attempt.saved
        save()
    }

    func record(_ result: SectionResult) {
        guard saved.results[result.section] == nil else { return }
        saved.results[result.section] = result
        saved.plan.removeAll { $0.section == result.section }
        if saved.attempt?.section == result.section { saved.attempt = nil }
        saved.unsent.insert(result.section)
        save()
    }

    /// A miss tried again: only the first go at it counts.
    func retry(_ section: String, question: Int, choice: Int) {
        guard var result = saved.results[section], result.retried.indices.contains(question), result.retried[question] < 0 else { return }
        result.retried[question] = choice
        saved.results[section] = result
        saved.unsent.insert(section)
        save()
    }

    // MARK: The website

    /// Send what it hasn't had, then hear the order and what's been done on
    /// their other device. `level` is for a parent as themselves, who can take either.
    func sync(_ store: ChatStore, level: VocabLevel? = nil) async {
        defer { asked = true }
        guard let owner, owner == store.ownerID, !store.isDemo, !store.showingParentView,
              let token = try? await store.client.auth.session.accessToken else { return }
        func request(_ path: String) -> URLRequest {
            var url = ChatStore.websiteURL.appending(path: path)
            if let level { url.append(queryItems: [URLQueryItem(name: "level", value: level.rawValue)]) }
            var request = URLRequest(url: url)
            request.timeoutInterval = 30
            store.authorize(&request, token: token, mine: store.playingAsSelf)
            return request
        }
        let sending = saved.unsent.compactMap { saved.results[$0] }
        if !sending.isEmpty, let body = try? Self.encoder.encode(["results": sending]) {
            var post = request("tuttles/api/sections/results")
            post.httpMethod = "POST"
            post.setValue("application/json", forHTTPHeaderField: "Content-Type")
            post.httpBody = body
            guard let (_, response) = try? await URLSession.shared.data(for: post),
                  (response as? HTTPURLResponse)?.statusCode == 200, self.owner == owner else { return }
            // One that moved on while it was being sent goes again next time.
            for one in sending where saved.results[one.section] == one { saved.unsent.remove(one.section) }
            save()
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request("tuttles/api/sections")),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let payload = try? Self.decoder.decode(Payload.self, from: data),
              // Someone else may be using the app by now.
              self.owner == owner else { return }
        take(payload)
    }

    /// The website's word on it, short of what it hasn't been told yet.
    func take(_ payload: Payload) {
        saved.level = payload.level
        for one in payload.results {
            guard let mine = saved.results[one.section] else {
                saved.results[one.section] = one
                continue
            }
            var merged = one
            merged.retried = zip(one.retried, mine.retried).map { $0 >= 0 ? $0 : $1 }
            saved.results[one.section] = merged
        }
        saved.plan = payload.plan.filter { slot in slot.section.map { saved.results[$0] == nil } ?? true }
        for section in payload.sections { saved.sections[section.id] = section }
        // Only what can still be opened is kept.
        let wanted = Set(payload.sections.map(\.id)).union(saved.results.keys).union([saved.attempt?.section].compactMap { $0 })
        saved.sections = saved.sections.filter { wanted.contains($0.key) }
        save()
    }

    // MARK: The file

    private func save() {
        guard let owner, let data = try? Self.encoder.encode(saved) else { return }
        let url = file(owner)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func file(_ owner: UUID) -> URL {
        KeptFiles.folder.appending(path: "sections").appending(path: owner.uuidString.lowercased() + ".json")
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
