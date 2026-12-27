import XCTest
@testable import Tuttles

// Vocab played on the phone. The rules here are the website's written again
// in Swift (VocabEngine.swift), so the first thing to hold them to is the
// website: vocab-parity.json is a few weeks of sessions played by its code
// (scripts/words/parity.mts), and the same sessions played here have to ask
// the same questions and end in the same place.

private struct Parity: Decodable {
    struct Step: Decodable {
        let item: String
        let form: String
        /// The answer, then the wrong ones, as asked before they're shuffled.
        let choices: [String]
        let isNew: Bool
        let result: String
        let ms: Int
    }

    struct Session: Decodable {
        let day: String
        let total: Int
        let noDontKnow: Bool
        let finished: Bool
        let steps: [Step]
        let correct: Int
        let wrong: Int
        let dontknow: Int
        let newItems: Int
        let masteredGained: Int
        let elapsedMs: Int
        let counted: Int
    }

    struct Run: Decodable {
        let name: String
        let today: String
        let sort: VocabPack.Sort
        let sessions: [Session]
        let progress: [VocabProgress]
        let overview: VocabOverview
    }

    let rules: VocabRuleSet
    let words: [VocabItem]
    let parts: [VocabItem]
    let runs: [Run]
    /// A kid's list of words to master, a day at a time.
    struct Goal: Decodable {
        struct Session: Decodable {
            struct Step: Decodable { let item, form, result: String }
            let refresher: Bool
            let total: Int
            let steps: [Step]
        }
        struct Day: Decodable {
            let day: String
            let sessions: [Session]
            let steps: Int
            let goal: VocabStanding
            let today: VocabOverview.Goal
        }
        let name: String
        let goal: VocabGoal
        let days: [Day]
        let progress: [VocabProgress]
    }
    let goals: [Goal]

    static let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "vocab-parity.json")

    static func load() throws -> Parity {
        // Beside this file on the Mac that built it, or in the test bundle.
        let url = FileManager.default.fileExists(atPath: file.path) ? file
            : try XCTUnwrap(Bundle(for: VocabParityTests.self).url(forResource: "vocab-parity", withExtension: "json"))
        return try JSONDecoder().decode(Parity.self, from: Data(contentsOf: url))
    }

    var content: VocabContent { VocabContent(version: "test", level: .lower, words: words, parts: parts) }
}

private func moment(_ day: String) -> Date {
    ISO8601DateFormatter().date(from: "\(day)T20:00:00Z")!
}

final class VocabParityTests: XCTestCase {
    /// Every question the website chose, chosen here; every answer leaving the
    /// word, the session and the first screen where the website left them.
    func testPlaysTheWebsitesSessions() throws {
        let parity = try Parity.load()
        let content = parity.content
        let rules = parity.rules
        XCTAssertFalse(parity.runs.isEmpty)

        for run in parity.runs {
            var progress: VocabEngine.Progress = [:]
            var played: [VocabLocalSession] = []
            for (number, theirs) in run.sessions.enumerated() {
                let at = moment(theirs.day)
                var session = VocabLocalSession(id: "s\(number)", day: theirs.day, total: theirs.total, limitMs: 300_000,
                                                noDontKnow: VocabEngine.isTestDaySession(theirs.day, rules), startedAt: VocabDay.stamp(at))
                XCTAssertEqual(session.noDontKnow, theirs.noDontKnow, "\(run.name) \(theirs.day): test-day session")
                for (index, step) in theirs.steps.enumerated() {
                    let place = "\(run.name) \(theirs.day) session \(number) q\(index + 1)"
                    let current = try XCTUnwrap(VocabEngine.choose(session, content: content, progress: progress, rules: rules, shuffle: false), place)
                    XCTAssertEqual(current.item, step.item, place)
                    XCTAssertEqual(current.form, step.form, place)
                    XCTAssertEqual(current.choices.map(\.text), step.choices, place)
                    XCTAssertEqual(current.isNew, step.isNew, place)
                    XCTAssertFalse(session.asked.contains(current.item), "\(place): asked twice in a session")
                    // Stop at the first question that differs: everything after it would too.
                    guard current.item == step.item, current.form == step.form else { return }
                    session.current = current
                    let choice: Int? = step.result == "dontknow" ? nil : step.result == "correct" ? current.correct : (current.correct + 1) % current.choices.count
                    let answered = try XCTUnwrap(VocabEngine.record(&session, progress: &progress, choice: choice, ms: step.ms, now: at, rules: rules))
                    XCTAssertEqual(answered.result, step.result, place)
                }
                if theirs.finished { session.finishedAt = VocabDay.stamp(at) }
                let place = "\(run.name) \(theirs.day) session \(number)"
                XCTAssertEqual(session.correct, theirs.correct, place)
                XCTAssertEqual(session.wrong, theirs.wrong, place)
                XCTAssertEqual(session.dontknow, theirs.dontknow, place)
                XCTAssertEqual(session.newItems, theirs.newItems, place)
                XCTAssertEqual(session.masteredGained, theirs.masteredGained, place)
                XCTAssertEqual(session.elapsedMs, theirs.elapsedMs, place)
                XCTAssertEqual(session.countedAnswers, theirs.counted, place)
                played.append(session)
            }

            let mine = progress.values.sorted { $0.item < $1.item }
            XCTAssertEqual(mine.count, run.progress.count, run.name)
            for (a, b) in zip(mine, run.progress) { XCTAssertEqual(a, b, "\(run.name) \(b.item)") }

            let overview = VocabEngine.overview(level: .lower, questions: run.sessions[0].total, today: run.today, content: content,
                                                progress: progress, sessions: played.reversed(), sortedThrough: run.sort.through,
                                                sortDone: run.sort.done, rules: rules)
            XCTAssertEqual(overview, run.overview, run.name)
        }
    }

    /// The kids' words to master: the same ones asked, refreshers included, and the same standing at the end of each day.
    func testPlaysTheWebsitesGoals() throws {
        let parity = try Parity.load()
        let content = parity.content
        XCTAssertFalse(parity.goals.isEmpty)
        for run in parity.goals {
            var rules = parity.rules
            rules.goal = run.goal
            var progress: VocabEngine.Progress = [:]
            var refreshers: [VocabLocalSession] = []
            for day in run.days {
                let at = moment(day.day)
                for (number, theirs) in day.sessions.enumerated() {
                    var session = VocabEngine.newSession(day: day.day, total: theirs.total, limitMs: 300_000, now: at, rules: rules)
                    session.refresher = theirs.refresher
                    for (index, step) in theirs.steps.enumerated() {
                        let place = "\(run.name) \(day.day) session \(number) q\(index + 1)"
                        let current = try XCTUnwrap(VocabEngine.choose(session, content: content, progress: progress, rules: rules), place)
                        XCTAssertEqual(current.item, step.item, place)
                        XCTAssertEqual(current.form, step.form, place)
                        guard current.item == step.item, current.form == step.form else { return }
                        session.current = current
                        let choice: Int? = step.result == "dontknow" ? nil : step.result == "correct" ? current.correct : (current.correct + 1) % current.choices.count
                        _ = VocabEngine.record(&session, progress: &progress, choice: choice, ms: 5000, now: at, rules: rules)
                    }
                    if theirs.refresher {
                        session.finishedAt = VocabDay.stamp(at)
                        refreshers.insert(session, at: 0)
                    }
                }
                let overview = VocabEngine.overview(level: .lower, questions: 12, today: day.day, content: content, progress: progress,
                                                    sessions: refreshers, sortedThrough: 0, sortDone: false, rules: rules)
                XCTAssertEqual(VocabEngine.steps(run.goal, progress), day.steps, "\(run.name) \(day.day)")
                XCTAssertEqual(overview.goal, day.goal, "\(run.name) \(day.day)")
                XCTAssertEqual(overview.day, day.today, "\(run.name) \(day.day)")
            }
            let mine = progress.values.sorted { $0.item < $1.item }
            XCTAssertEqual(mine.count, run.progress.count, run.name)
            for (a, b) in zip(mine, run.progress) { XCTAssertEqual(a, b, "\(run.name) \(b.item)") }
        }
    }

    func testDays() {
        XCTAssertEqual(VocabDay.add("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(VocabDay.add("2028-02-28", 1), "2028-02-29")
        XCTAssertEqual(VocabDay.add("2027-03-01", -1), "2027-02-28")
        XCTAssertEqual(VocabDay.add("2026-11-23", 365), "2027-11-23")
        XCTAssertEqual(VocabDay.between("2026-11-23", "2027-01-11"), 49)
        XCTAssertEqual(VocabDay.between("2027-01-11", "2026-11-23"), -49)
        XCTAssertEqual(VocabDay.string(VocabDay.number("1999-12-31")), "1999-12-31")
        // Late in the evening in Costa Rica is still the same day at home; early morning UTC is yesterday there.
        let late = ISO8601DateFormatter().date(from: "2026-11-24T05:30:00Z")!
        XCTAssertEqual(VocabDay.of(late, zone: "America/Los_Angeles"), "2026-11-23")
        XCTAssertEqual(VocabDay.of(late, zone: "UTC"), "2026-11-24")
        XCTAssertEqual(VocabDay.stamp(late), "2026-11-24T05:30:00.000Z")
    }
}

/// The phone's own keeping of it: sessions played with nothing to reach,
/// written down, and squared with the website when it answers.
@MainActor
final class VocabLocalTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "vocab-tests-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// What the website sends, made from the made-up words. `level` "adult"
    /// is a parent's own bank: no word parts, and a test date long gone
    /// (rulesFor in src/lib/words/schedule.ts).
    private func pack(progress: [VocabProgress] = [], sessions: [VocabLocalSession] = [], questions: Int = 5, words: Bool = true,
                      level: String = "lower") throws -> VocabPack {
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Parity.file)) as? [String: Any])
        if level == "adult" {
            var rules = try XCTUnwrap(raw["rules"] as? [String: Any])
            rules["testDate"] = "2000-01-01"
            raw["rules"] = rules
            raw["parts"] = [Any]()
        }
        let encoder = JSONEncoder()
        var json: [String: Any] = [
            "contentVersion": "v1", "rules": raw["rules"]!, "tz": "America/Los_Angeles", "name": "Oscar", "level": level,
            "questions": questions, "limitMs": 600_000,
            "progress": try JSONSerialization.jsonObject(with: encoder.encode(progress)),
            "sessions": try JSONSerialization.jsonObject(with: encoder.encode(sessions)),
            "sort": ["done": false, "through": 0],
        ]
        if words { json["content"] = ["version": "v1", "level": level, "words": raw["words"]!, "parts": raw["parts"]!] }
        return try JSONDecoder().decode(VocabPack.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// The website's side of a sync, for a phone that's the only one playing:
    /// it ends up where the phone was when it sent.
    private func reply(to sent: VocabLocal.Sending, from local: VocabLocal, questions: Int = 5) throws -> VocabPack {
        var progress = Dictionary(local.base.progress.map { ($0.item, $0) }, uniquingKeysWith: { a, _ in a })
        for a in sent.answers {
            progress[a.item] = VocabEngine.applyAnswer(progress[a.item], item: a.item, form: a.form, result: a.result, today: a.day, now: a.at, rules: local.rules)
        }
        let theirs = Set(sent.sessions.map(\.id))
        let sessions = sent.sessions.map { session in
            var s = session
            s.current = nil
            return s
        } + local.base.sessions.filter { !theirs.contains($0.id) }
        return try pack(progress: Array(progress.values), sessions: sessions, questions: questions, words: false)
    }

    private let noon = ISO8601DateFormatter().date(from: "2026-11-23T20:00:00Z")!

    /// A whole session with nothing to reach: every answer kept, the day's
    /// ring moved on, and all of it still there when the app's opened again.
    func testASessionWithNoConnection() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack()))
        var state = local.begin(now: noon)
        XCTAssertEqual(state.question?.position, 1)
        XCTAssertEqual(state.question?.total, 5)
        XCTAssertNotNil(state.question?.key)

        var position = 1
        while let question = state.question {
            // The first is a miss; the rest are right.
            let choice = position == 1 ? nil : question.key?.correctIndex
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: choice, ms: position == 2 ? 400 : 150_000, now: noon))
            position += 1
        }
        let summary = try XCTUnwrap(state.summary)
        XCTAssertEqual(summary.total, 5)
        XCTAssertEqual(summary.correct, 4)
        XCTAssertEqual(summary.dontknow, 1)
        XCTAssertEqual(summary.missed.count, 1)
        // Four toward the day: the second was a tap, too quick to count.
        XCTAssertEqual(summary.day, .init(answered: 4, goal: 50, done: false))
        XCTAssertEqual(summary.dayBefore?.answered, 0)
        // However long it's left on screen, a question adds half a minute at most to the time.
        XCTAssertEqual(state.elapsedMs, 4 * 30_000 + 400)
        XCTAssertEqual(local.waiting, 5)

        let home = try XCTUnwrap(local.home(now: noon).overview)
        XCTAssertEqual(home.sessionsToday, 1)
        XCTAssertEqual(home.day?.answered, 4)
        XCTAssertNil(home.inProgress)
        XCTAssertEqual(home.nextSession, 2)

        // Closed and opened again, still with no connection.
        let again = try XCTUnwrap(VocabLocal.load(from: folder))
        XCTAssertEqual(again.waiting, 5)
        XCTAssertEqual(again.progress, local.progress)
        XCTAssertEqual(again.home(now: noon).overview, home)
        // And the next session is a new one, not the one that's done.
        XCTAssertNotEqual(again.begin(now: noon).sessionId, state.sessionId)
    }

    /// Tapping through on "Don't know" or a wrong one gets nowhere; a quick right one is a word they know.
    func testAQuickMissDoesntCountTowardTheDay() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack()))
        var state = local.begin(now: noon)
        for (position, ms) in [(1, 2_900), (2, 2_900), (3, 2_900), (4, 3_000)] {
            let key = try XCTUnwrap(state.question?.key)
            let choice = position == 1 ? nil : position == 3 ? key.correctIndex : (key.correctIndex + 1) % 4
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: choice, ms: ms, now: noon))
        }
        XCTAssertEqual(local.home(now: noon).overview?.day?.answered, 2)
    }

    /// Fifty questions are the day, whatever they took; ten minutes only was, up to the change.
    func testADayIsItsQuestions() throws {
        let rules = try Parity.load().rules
        let from = try XCTUnwrap(rules.dayQuestionsFrom)
        func goal(_ day: String, _ sessions: [(answered: Int, counted: Int?, ms: Int)]) -> VocabOverview.Goal {
            VocabEngine.goal(on: day, sessions: sessions.map {
                var s = VocabLocalSession(id: UUID().uuidString, day: day, total: 60, limitMs: 600_000, noDontKnow: false, startedAt: "\(day)T20:00:00.000Z")
                (s.answered, s.counted, s.elapsedMs) = ($0.answered, $0.counted, $0.ms)
                return s
            }, rules: rules)
        }
        XCTAssertFalse(goal(from, [(49, 49, 900_000)]).done)
        XCTAssertTrue(goal(from, [(30, 30, 60_000), (20, 20, 60_000)]).done)
        XCTAssertFalse(goal(from, [(55, 49, 60_000)]).done, "taps don't count")
        XCTAssertTrue(goal(from, [(50, nil, 60_000)]).done, "from before they were told apart: they all count")
        XCTAssertTrue(goal(VocabDay.add(from, -1), [(26, 26, 600_000)]).done, "the ten minutes, as it was asked")
    }

    /// More than the day asks is suggested until it's done, and never holds the day back.
    func testTheSuggestionIsOnlyThat() {
        let goal = { VocabOverview.Goal(answered: $0, goal: 50, better: 80, done: $0 >= 50) }
        XCTAssertTrue(goal(50).done)
        XCTAssertEqual(goal(50).suggestion, "Try for 80 if you can.")
        XCTAssertNil(goal(80).suggestion)
        XCTAssertNil(VocabOverview.Goal(answered: 5, goal: 50, done: false).suggestion)
    }

    /// The website has it: nothing's left waiting, and the phone's picture is the same as before.
    func testSyncSettlesWhatWasSent() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack()))
        var state = local.begin(now: noon)
        while let question = state.question {
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: question.position, choice: question.key?.correctIndex, ms: 4000, now: noon))
        }
        local.playing = nil
        let before = try XCTUnwrap(local.home(now: noon).overview)
        let progress = local.progress

        let sent = local.sending()
        XCTAssertEqual(sent.answers.count, 5)
        XCTAssertEqual(sent.sessions.count, 1)
        local.took(sent, reply: try reply(to: sent, from: local), now: noon)

        XCTAssertEqual(local.waiting, 0)
        XCTAssertTrue(local.mine.sessions.isEmpty)
        XCTAssertEqual(local.sessions.count, 1)
        XCTAssertEqual(local.progress, progress)
        XCTAssertEqual(local.home(now: noon).overview, before)
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).waiting, 0)
    }

    /// An answer given while a sync is on its way isn't lost when the reply (which hasn't got it) lands.
    func testAnswersDuringASyncStay() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(questions: 8)))
        var state = local.begin(now: noon)
        for _ in 1...2 {
            let question = try XCTUnwrap(state.question)
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: question.position, choice: question.key?.correctIndex, ms: 4000, now: noon))
        }
        let sent = local.sending()
        let reply = try reply(to: sent, from: local, questions: 8)
        // Still playing while that's in the air.
        let third = try XCTUnwrap(state.question)
        state = try XCTUnwrap(local.answer(session: state.sessionId, position: 3, choice: nil, ms: 4000, now: noon))
        local.took(sent, reply: reply, now: noon)

        XCTAssertEqual(local.waiting, 1)
        XCTAssertEqual(local.sending().answers.first?.position, 3)
        // The session on screen is as it was, question and all.
        let playing = try XCTUnwrap(local.sessions.first)
        XCTAssertEqual(playing.answered, 3)
        XCTAssertNotNil(playing.current)
        XCTAssertEqual(state.question?.position, 4)
        // The third answer was a miss, and still is.
        XCTAssertEqual(local.progress[playing.asked[2]]?.dontknowCount, 1)
        XCTAssertEqual(third.position, 3)
        XCTAssertEqual(local.home(now: noon).overview?.inProgress?.answered, 3)
    }

    /// A session left part way through on another device is picked up where it was.
    func testPicksUpTheWebsitesSession() throws {
        let open = VocabLocalSession(id: "11111111-1111-4111-8111-111111111111", day: "2026-11-23", total: 5, answered: 2, correct: 2,
                                     elapsedMs: 9000, limitMs: 600_000, noDontKnow: false, startedAt: "2026-11-23T19:00:00.000Z",
                                     asked: ["w:w001", "p:p01"])
        let known = ["w:w001", "p:p01"].map {
            VocabEngine.applyAnswer(nil, item: $0, form: "syn1", result: "correct", today: "2026-11-23", now: "", rules: try! pack().rules)
        }
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: known, sessions: [open])))
        let state = local.begin(now: noon)
        XCTAssertEqual(state.sessionId, open.id)
        XCTAssertEqual(state.question?.position, 3)
        XCTAssertEqual(state.elapsedMs, 9000)
        // Nothing asked twice.
        let current = try XCTUnwrap(local.sessions.first?.current)
        XCTAssertFalse(open.asked.contains(current.item))
    }

    /// A word they've skipped as known is never asked, and a new day starts a new session.
    /// A kid's words to master: no stages, a gem for every ten, and a refresher that isn't one of the day's sessions.
    func testTheGoal() throws {
        let day = "2026-12-30"
        let ids = Array(try Parity.load().words.prefix(30).map(\.id))
        let progress = ids.enumerated().map { index, id in
            let days = index < 19 ? 3 : index == 19 ? 2 : 1
            return VocabProgress(item: id, stage: days, dueOn: index < 19 ? "2027-01-08" : index == 19 ? day : "2026-12-31", fast: false, firstSeenOn: "2026-12-20", lastSeenOn: "2026-12-28",
                                 lastCorrectOn: "2026-12-28", correctDays: days, rightSince: "2026-12-20", formsRight: ["syn1"], lastForm: "syn1",
                                 seen: days, rightCount: days, wrongCount: 0, dontknowCount: 0, masteredAt: index < 19 ? "2026-12-28T20:00:00.000Z" : nil, removedAt: nil)
        }
        var pack = try pack(progress: progress)
        pack.goal = VocabGoal(words: ids, by: "2027-01-10", days: 3, span: 7, start: .init(day: "2026-12-28", steps: 60), began: 10,
                              asks: ["2026-12-28": 80, day: 60], refresherQuestions: 10, refresherEvery: 3)
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack))
        let home = local.home(now: moment(day))
        XCTAssertNil(home.path)
        XCTAssertEqual(home.overview?.goal?.mastered, 19)
        XCTAssertEqual(home.overview?.goal?.refresher, .due)
        XCTAssertEqual(home.overview?.day?.goal, 60)
        // A day the website hasn't been heard from on asks what the last one did; one from before the goal, fifty.
        XCTAssertEqual(VocabEngine.asked(on: "2027-01-02", rules: local.rules), local.rules.dayQuestions)
        XCTAssertEqual(VocabEngine.asked(on: "2026-12-20", rules: local.rules), 50)

        // The refresher asks mastered words only, and none of it counts toward the day.
        var state = try XCTUnwrap(local.beginRefresher(now: moment(day)))
        XCTAssertTrue(state.isRefresher)
        XCTAssertNil(state.stage)
        while let question = state.question {
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: question.position, choice: question.key?.correctIndex, ms: 5000, now: moment(day)))
        }
        XCTAssertEqual(state.summary?.correct, 10)
        XCTAssertEqual(local.home(now: moment(day)).overview?.goal?.refresher, .done)
        XCTAssertEqual(local.home(now: moment(day)).overview?.day?.answered, 0)
        XCTAssertEqual(local.sending().sessions.first?.refresher, true)

        // The twentieth, which is ten more than it began with.
        state = local.begin(now: moment(day))
        XCTAssertFalse(state.isRefresher)
        XCTAssertNil(state.heckle)
        XCTAssertEqual(state.question?.key?.masteredIfRight, true)
        while let question = state.question {
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: question.position, choice: question.key?.correctIndex, ms: 5000, now: moment(day)))
        }
        XCTAssertEqual(state.summary?.milestone?.key, "mastered:lower:10")
        XCTAssertEqual(state.summary?.goal?.mastered, 20)
        XCTAssertEqual(local.earnings.filter { $0.key.hasPrefix("mastered:") }.count, 1)
        XCTAssertTrue(VocabPay.stillGood(try XCTUnwrap(local.earnings.first { $0.waits }), today: "2027-01-03"))
        // And it's all still there when the app's opened again.
        XCTAssertEqual(VocabLocal.load(from: folder)?.home(now: moment(day)).overview?.goal?.mastered, 20)
    }

    func testSkippedWordsAndANewDay() throws {
        var skipped = VocabEngine.applyAnswer(nil, item: "w:w001", form: "syn1", result: "correct", today: "2026-11-22", now: "", rules: try pack().rules)
        skipped.removedAt = "2026-11-22T20:00:00.000Z"
        skipped.seen = 0
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: [skipped])))
        let first = local.begin(now: noon)
        XCTAssertEqual(first.question?.key?.title, "w002")
        XCTAssertEqual(local.home(now: noon).overview?.count(.removed), 1)

        local.playing = nil
        let tomorrow = local.begin(now: noon.addingTimeInterval(86_400))
        XCTAssertNotEqual(tomorrow.sessionId, first.sessionId)
        XCTAssertEqual(local.sessions.first?.day, "2026-11-24")
    }
    // MARK: The path and its boss rounds

    /// The first stage (of five words, here) found: three known at first sight, two that took learning.
    private func firstStageFound() -> [VocabProgress] {
        (1...5).map { n in
            let known = n <= 3
            return VocabProgress(item: "w:w00\(n)", stage: known ? 3 : 1, dueOn: "2026-12-30", fast: known, firstSeenOn: "2026-11-20",
                                 lastSeenOn: "2026-11-21", lastCorrectOn: "2026-11-21", correctDays: 1, formsRight: ["syn1"], lastForm: "syn1",
                                 seen: known ? 1 : 3, rightCount: 1, wrongCount: known ? 0 : 2, dontknowCount: 0,
                                 masteredAt: known ? "2026-11-20T20:00:00.000Z" : nil, removedAt: nil)
        }
    }

    /// A stage is cleared once its words are all found, and then has a boss
    /// round on the ones that took learning. Winning it is kept, and goes up.
    func testAStageAndItsBoss() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: firstStageFound())))
        local.stageSize = 5
        var path = local.path()
        XCTAssertEqual(path.stages.count, 28)
        XCTAssertTrue(path.stages[0].cleared)
        XCTAssertFalse(path.stages[0].gold)
        XCTAssertEqual(path.stages[0].boss, .ready)
        XCTAssertEqual(path.stages[1].boss, .locked)
        XCTAssertEqual(path.current?.number, 2)

        // Only the two that took learning: a word known at first sight is never asked again.
        var state = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        XCTAssertEqual(state.question?.total, 2)
        XCTAssertEqual(state.question?.allowDontKnow, false)
        XCTAssertEqual(state.boss?.hitsLeft, 2)
        state = try XCTUnwrap(local.answer(session: state.sessionId, position: 1, choice: state.question?.key?.correctIndex, ms: 4_000, now: noon))
        XCTAssertEqual(state.boss?.hitsLeft, 1)
        // Still being played: the website doesn't hear of it yet.
        XCTAssertTrue(local.sending().sessions.isEmpty)
        XCTAssertTrue(local.sending().answers.isEmpty)
        state = try XCTUnwrap(local.answer(session: state.sessionId, position: 2, choice: state.question?.key?.correctIndex, ms: 4_000, now: noon))
        XCTAssertEqual(state.summary?.boss?.beaten, true)
        // Beaten: coins and a gem, waiting for the purse, and shown on the end screen.
        XCTAssertEqual(state.summary?.pay, VocabEarning(key: "boss:1", coins: VocabPay.bossCoins, gems: 1, day: local.today(noon)))
        XCTAssertEqual(local.earnings.map(\.key), ["boss:1"])

        path = local.path()
        XCTAssertEqual(path.stages[0].boss, .beaten)
        let sent = local.sending()
        XCTAssertEqual(sent.sessions.map(\.boss), [1])
        XCTAssertEqual(sent.answers.count, 2)
        // Its questions count toward the day like any other session's.
        XCTAssertEqual(local.home(now: noon).overview?.day?.answered, 2)

        // Still beaten once the website's copy of the session is all there is.
        local.took(sent, reply: try reply(to: sent, from: local))
        XCTAssertEqual(local.path().stages[0].boss, .beaten)
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).sessions.first?.boss, 1)
    }

    /// A boss round is one go: left part-way it's over and not won, and
    /// today's ordinary session doesn't pick it up.
    func testABossLeftPartWay() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: firstStageFound())))
        local.stageSize = 5
        var state = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        let boss = state.sessionId
        state = try XCTUnwrap(local.answer(session: boss, position: 1, choice: state.question?.key?.correctIndex, ms: 4_000, now: noon))
        XCTAssertEqual(state.question?.position, 2)

        let session = local.begin(now: noon)
        XCTAssertNotEqual(session.sessionId, boss)
        XCTAssertEqual(session.question?.total, 5)
        XCTAssertNil(session.boss)
        XCTAssertEqual(local.path().stages[0].boss, .ready)
        XCTAssertEqual(local.sending().sessions.first { $0.id == boss }?.isFinished, true)

        // It takes every one right: the first miss ends the round, lost.
        var second = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        XCTAssertEqual(second.boss?.needed, 2)
        let wrong = (0..<4).first { $0 != second.question?.key?.correctIndex }
        second = try XCTUnwrap(local.answer(session: second.sessionId, position: 1, choice: wrong, ms: 4_000, now: noon))
        XCTAssertNil(second.question)
        XCTAssertEqual(second.summary?.boss?.beaten, false)
        XCTAssertEqual(local.path().stages[0].boss, .ready)

        // One opened and never answered was never played.
        _ = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        local.endBosses(now: noon)
        XCTAssertEqual(local.sessions.filter { $0.boss != nil }.count, 2)
    }

    /// A stage whose words were all known at first sight has no boss, and a
    /// session's end says how far it took them along the stage it started in.
    func testTheClimb() throws {
        let known = firstStageFound().map { p -> VocabProgress in
            var p = p
            p.stage = 3
            p.fast = true
            return p
        }
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: known)))
        local.stageSize = 5
        XCTAssertEqual(local.path().stages[0].boss, VocabStage.Boss.none)
        XCTAssertTrue(local.path().stages[0].gold)
        XCTAssertNil(local.beginBoss(stage: 1, now: noon))

        var state = local.begin(now: noon)
        var position = 1
        while let question = state.question {
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: question.key?.correctIndex, ms: 5_000, now: noon))
            position += 1
        }
        let climb = try XCTUnwrap(state.summary?.climb)
        XCTAssertEqual(climb.stage.number, 2)
        XCTAssertEqual(climb.metBefore, 0)
        XCTAssertEqual(climb.found, climb.stage.met)
        XCTAssertGreaterThan(climb.found, 0)
    }
    /// Gold is kept once earned: a miss sends the word back to practice, not the stage back to green.
    /// And a session's questions carry the stage they're on, and where a review word is from.
    func testGoldIsKept() throws {
        let known = firstStageFound().map { p -> VocabProgress in
            var p = p
            p.stage = 3
            // One of them learned here and due again, so it comes up as a review.
            if p.item == "w:w004" { p.dueOn = "2026-11-23" } else { p.fast = true }
            return p
        }
        // Its boss is beaten, so nothing's in the way of the next stage.
        var won = VocabLocalSession(id: "00000000-0000-0000-0000-0000000000b1", day: "2026-11-22", total: 1, limitMs: 15_000,
                                    noDontKnow: true, startedAt: "2026-11-22T20:00:00.000Z")
        won.answered = 1
        won.correct = 1
        won.finishedAt = "2026-11-22T20:01:00.000Z"
        won.boss = 1
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: known, sessions: [won])))
        local.stageSize = 5
        XCTAssertTrue(local.path().stages[0].gold)
        XCTAssertEqual(local.path().stages[0].boss, .beaten)

        var state = local.begin(now: noon)
        XCTAssertEqual(state.stage?.number, 2)
        var position = 1
        var sawReview = false
        while let question = state.question {
            let review = question.from == "Trailhead"
            sawReview = sawReview || review
            XCTAssertEqual(question.from != nil, review)
            // The review is missed; the rest are right.
            let choice = review ? nil : question.key?.correctIndex
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: choice, ms: 5_000, now: noon))
            position += 1
        }
        XCTAssertTrue(sawReview)
        let stage = local.path().stages[0]
        XCTAssertEqual(stage.mastered, 4)
        XCTAssertTrue(stage.gold)
        // Still gold when the app's opened again.
        XCTAssertTrue(try XCTUnwrap(VocabLocal.load(from: folder)).path().stages[0].gold)
    }
    /// A parent's own words, come in place of the kids' they used to play:
    /// nothing kept here about the old ones carries over (not even gold),
    /// there are no word parts, and there's no test to hold new words back for
    /// or to take "Don't know" away.
    func testTheParentsWords() throws {
        let known = firstStageFound().map { p -> VocabProgress in
            var p = p
            p.stage = 3
            p.fast = true
            return p
        }
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: known)))
        local.stageSize = 5
        XCTAssertTrue(local.path().stages[0].gold)
        // An answer that hasn't gone up yet.
        let begun = local.begin(now: noon)
        _ = local.answer(session: begun.sessionId, position: 1, choice: nil, ms: 5_000, now: noon)
        XCTAssertEqual(local.waiting, 1)
        local.playing = nil

        local.took(local.sending(), reply: try pack(level: "adult"), now: noon)
        XCTAssertEqual(local.base.level, .adult)
        XCTAssertFalse(local.base.level.hasTest)
        XCTAssertEqual(local.waiting, 0)
        XCTAssertTrue(local.sessions.isEmpty)
        XCTAssertFalse(local.path().stages[0].gold)
        XCTAssertEqual(local.path().stages[0].met, 0)
        XCTAssertTrue(try XCTUnwrap(VocabLocal.load(from: folder)).sessions.isEmpty)

        // The Friday before the kids' ISEE: for them, no new words and no "Don't know".
        let lastWeek = ISO8601DateFormatter().date(from: "2027-01-08T20:00:00Z")!
        let home = try XCTUnwrap(local.home(now: lastWeek).overview)
        XCTAssertEqual(home.level, .adult)
        XCTAssertEqual(home.parts.total, 0)
        let state = local.begin(now: lastWeek)
        XCTAssertEqual(state.question?.isNew, true)
        XCTAssertFalse(state.noDontKnow)
        for position in 1...5 {
            let next = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: nil, ms: 5_000, now: lastWeek))
            // No word parts among them: every question is a word.
            XCTAssertNotEqual(next.question?.kind, .part)
        }
    }

    /// A boss waiting is a gate: sessions are reviews only until it's beaten.
    /// After it's got away three times they can go on without it.
    func testTheBossIsAGate() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: firstStageFound())))
        local.stageSize = 5
        XCTAssertEqual(local.path().bossReady?.number, 1)

        // No new words while it's in the way (word parts still come).
        var state = local.begin(now: noon)
        XCTAssertEqual(state.stage?.number, 1)
        var position = 1
        while let question = state.question {
            if question.kind != .part { XCTAssertFalse(question.isNew) }
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: question.key?.correctIndex, ms: 3_000, now: noon))
            position += 1
        }
        XCTAssertEqual(state.summary?.bossWaiting, 1)

        // Lost three times (two questions: no miss allowed), it stops being a gate.
        for round in 1...3 {
            var boss = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
            let wrong = (0..<4).first { $0 != boss.question?.key?.correctIndex }
            boss = try XCTUnwrap(local.answer(session: boss.sessionId, position: 1, choice: wrong, ms: 3_000, now: noon))
            XCTAssertEqual(boss.summary?.boss?.fails, round)
            XCTAssertEqual(boss.summary?.boss?.canSkip, round == 3)
        }
        XCTAssertEqual(local.path().stages[0].boss, .skipped)
        XCTAssertNil(local.path().bossReady)
        state = local.begin(now: noon)
        XCTAssertEqual(state.stage?.number, 2)
        var sawNew = false
        position = 1
        while let question = state.question {
            sawNew = sawNew || (question.isNew && question.kind != .part)
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: question.key?.correctIndex, ms: 3_000, now: noon))
            position += 1
        }
        XCTAssertTrue(sawNew)
        // The crown's still there to win.
        XCTAssertNotNil(local.beginBoss(stage: 1, now: noon))
    }

    /// A round of five or more allows one miss; the second ends it.
    func testOneMissAllowed() throws {
        let learned = firstStageFound().map { p -> VocabProgress in
            var p = p
            p.stage = 1
            p.fast = false
            return p
        }
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: learned)))
        local.stageSize = 5
        var state = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        XCTAssertEqual(state.boss?.total, 5)
        XCTAssertEqual(state.boss?.needed, 4)
        for position in 1...5 {
            let right = state.question?.key?.correctIndex
            let choice = position == 2 ? (0..<4).first { $0 != right } : right
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: choice, ms: 3_000, now: noon))
            if position == 2 { XCTAssertEqual(state.boss?.sparesLeft, 0) }
        }
        XCTAssertEqual(state.summary?.boss?.beaten, true)

        // Two misses: over at the second.
        state = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        for position in 1...2 {
            let wrong = (0..<4).first { $0 != state.question?.key?.correctIndex }
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: position, choice: wrong, ms: 3_000, now: noon))
        }
        XCTAssertNil(state.question)
        XCTAssertEqual(state.summary?.boss?.beaten, false)
    }

    /// Plays the session on screen to its end. `miss` says which questions to get wrong.
    private func play(_ local: VocabLocal, from first: VocabState, miss: (VocabQuestion) -> Bool = { _ in false }) throws -> VocabState {
        var state = first
        while let question = state.question {
            let choice = miss(question) ? nil : question.key?.correctIndex
            state = try XCTUnwrap(local.answer(session: state.sessionId, position: question.position, choice: choice, ms: 3_000, now: noon))
        }
        return state
    }

    /// An ordinary session ends in a chest: gold when it went well, shut
    /// until they open it, and kept when the app's opened again.
    func testAChestAtTheEnd() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack()))
        // A brand-new word not known isn't held against the chest.
        var state = try play(local, from: local.begin(now: noon)) { $0.position == 1 && $0.isNew }
        XCTAssertEqual(state.summary?.correct, 4)
        let first = try XCTUnwrap(state.summary?.prize)
        XCTAssertEqual(first.chest, .gold)
        // It pays for the chest (not each right answer), once the purse takes it.
        let pay = try XCTUnwrap(state.summary?.pay)
        // Every one that counts was right, so it's a perfect chest: more than gold.
        XCTAssertEqual(first.perfect, true)
        XCTAssertEqual(pay, VocabEarning(key: VocabPay.chestKey(state.sessionId), coins: VocabPay.perfectCoins, gems: 0, day: local.today(noon)))
        XCTAssertEqual(local.waitingCoins(now: noon), VocabPay.perfectCoins)
        XCTAssertEqual(local.earnings, [pay])
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).earnings, [pay])
        local.settle([pay.key])
        XCTAssertTrue(local.earnings.isEmpty)
        XCTAssertTrue(try XCTUnwrap(VocabLocal.load(from: folder)).earnings.isEmpty)
        // Shut until it's opened, and then it stays opened.
        XCTAssertEqual(first.opened, false)
        local.open(first)
        XCTAssertEqual(local.prizes.map(\.isOpen), [true])
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).prizes.map(\.isOpen), [true])

        // Nothing right at all, new words or the ones missed last time and asked again: wood.
        state = try play(local, from: local.begin(now: noon)) { _ in true }
        let second = try XCTUnwrap(state.summary?.prize)
        XCTAssertEqual(second.chest, .wood)

        XCTAssertEqual(local.prizes.map(\.chest), [.gold, .wood])
        XCTAssertEqual(local.prizes.map(\.isOpen), [true, false])
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).prizes, local.prizes)
        // And they stay through a sync.
        let sent = local.sending()
        local.took(sent, reply: try reply(to: sent, from: local))
        XCTAssertEqual(local.prizes.map(\.chest), [.gold, .wood])
    }

    /// Every sound of a chest opening is there to be heard, and none of them clips.
    func testTheChestsSounds() {
        for sound in VocabChestSound.Sound.allCases {
            let samples = VocabChestSound.samples(sound)
            let peak = samples.reduce(0) { max($0, abs($1)) }
            XCTAssertGreaterThan(samples.count, Int(0.2 * VocabChestSound.rate), "\(sound)")
            XCTAssertGreaterThan(peak, 0.5, "\(sound)")
            XCTAssertLessThanOrEqual(peak, 1, "\(sound)")
            XCTAssertFalse(samples.contains { !$0.isFinite }, "\(sound)")
            // It starts and ends on nothing, so it doesn't click.
            XCTAssertEqual(samples.first ?? 1, 0, accuracy: 0.001, "\(sound)")
            XCTAssertEqual(samples.last ?? 1, 0, accuracy: 0.001, "\(sound)")
        }
        // The coins climb.
        XCTAssertNotEqual(VocabChestSound.samples(.coin(0)), VocabChestSound.samples(.coin(5)))
    }

    /// A chest kept from when chests held a fact still reads.
    func testAChestFromWhenTheyHeldFacts() throws {
        let old = Data(#"[{"session":"a","fact":2003,"chest":"gold","day":"2026-11-23","opened":false},{"session":"b","fact":4,"chest":"wood","day":"2026-11-23"}]"#.utf8)
        let prizes = try JSONDecoder().decode([VocabPrize].self, from: old)
        XCTAssertEqual(prizes.map(\.chest), [.gold, .wood])
        XCTAssertEqual(prizes.map(\.isOpen), [false, true])
    }

    /// A brand-new word missed is left out of the chest's count, which
    /// leaves nothing to count when none of them is known: that isn't gold.
    func testKnowingNoneOfTheNewWordsIsntGold() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(questions: 12)))
        let state = try play(local, from: local.begin(now: noon)) { $0.isNew }
        let summary = try XCTUnwrap(state.summary)
        XCTAssertEqual(summary.total, 12)
        XCTAssertEqual(summary.correct, 0)
        XCTAssertEqual(summary.prize?.chest, .wood)
    }

    /// A word is asked once in a session (Andrew, 2026-12-04). One missed
    /// opens the next session that day, and the one after if it's missed
    /// again, until it's answered right.
    func testAMissWaitsForTheNextSession() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(questions: 12)))
        // (No boss in the way: one waiting would hold the new words back.)
        local.stageSize = 500
        func answer(_ state: VocabState, right: Bool) throws -> VocabState {
            let question = try XCTUnwrap(state.question)
            return try XCTUnwrap(local.answer(session: state.sessionId, position: question.position,
                                              choice: right ? question.key?.correctIndex : nil, ms: 3_000, now: noon))
        }

        var state = local.begin(now: noon)
        var asked: [String] = [], missed: [String] = []
        while let question = state.question {
            let title = try XCTUnwrap(question.key?.title)
            XCTAssertFalse(asked.contains(title), "\(title) asked twice in a session")
            asked.append(title)
            let miss = question.position == 3 || question.position == 7
            if miss { missed.append(title) }
            state = try answer(state, right: !miss)
        }
        XCTAssertEqual(asked.count, 12)
        XCTAssertEqual(missed.count, 2)

        // The next session opens with the two of them. One's missed again.
        state = local.begin(now: noon)
        var opened: [String] = []
        for place in 0..<2 {
            opened.append(try XCTUnwrap(state.question?.key?.title))
            state = try answer(state, right: place == 1)
        }
        XCTAssertEqual(Set(opened), Set(missed))
        var rest: [String] = []
        while let question = state.question {
            rest.append(try XCTUnwrap(question.key?.title))
            state = try answer(state, right: true)
        }
        XCTAssertTrue(Set(rest).isDisjoint(with: missed), "asked again in the session it came back in")
        XCTAssertEqual(rest.count, 10)

        // The one after opens with the one still not got right, and only that.
        state = local.begin(now: noon)
        XCTAssertEqual(state.question?.key?.title, opened[0])
        state = try answer(state, right: true)
        XCTAssertFalse(missed.contains(try XCTUnwrap(state.question?.key?.title)))
        state = try play(local, from: state)

        // Got right, it's left alone for the rest of the day.
        state = local.begin(now: noon)
        XCTAssertFalse(missed.contains(try XCTUnwrap(state.question?.key?.title)))
    }

    /// A boss round has its own prize: no chest.
    func testNoChestForABoss() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: firstStageFound())))
        local.stageSize = 5
        let state = try play(local, from: try XCTUnwrap(local.beginBoss(stage: 1, now: noon)))
        XCTAssertEqual(state.summary?.boss?.beaten, true)
        XCTAssertNil(state.summary?.prize)
        XCTAssertTrue(local.prizes.isEmpty)
    }

    func testWhatAChestIsMadeOf() {
        XCTAssertEqual(VocabChest.earned(right: 12, counted: 12), .gold)
        XCTAssertEqual(VocabChest.earned(right: 8, counted: 9), .gold)
        XCTAssertEqual(VocabChest.earned(right: 10, counted: 12), .silver)
        XCTAssertEqual(VocabChest.earned(right: 8, counted: 12), .wood)
        XCTAssertEqual(VocabChest.earned(right: 25, counted: 25), .gold)
        XCTAssertEqual(VocabChest.earned(right: 18, counted: 20), .gold)
        XCTAssertEqual(VocabChest.earned(right: 17, counted: 20), .silver)
        XCTAssertEqual(VocabChest.earned(right: 15, counted: 20), .silver)
        XCTAssertEqual(VocabChest.earned(right: 14, counted: 20), .wood)
        XCTAssertEqual(VocabChest.earned(right: 0, counted: 0), .wood)
    }

    /// The stage's boss has something to say before each ordinary session:
    /// the next thing each time, the same thing if the session's opened
    /// again unbegun, and nothing once it's under way.
    func testTheBossHasSomethingToSay() throws {
        let rocky = VocabBossCharacter.of(stage: 1)
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack()))
        var state = local.begin(now: noon)
        XCTAssertEqual(state.heckle, VocabHeckle(stage: 1, line: rocky.heckles[0]))
        XCTAssertEqual(local.begin(now: noon).heckle?.line, rocky.heckles[0])
        XCTAssertEqual(try XCTUnwrap(VocabLocal.load(from: folder)).begin(now: noon).heckle?.line, rocky.heckles[0])

        state = try XCTUnwrap(local.answer(session: state.sessionId, position: 1, choice: nil, ms: 3_000, now: noon))
        XCTAssertNil(state.heckle)
        XCTAssertNil(local.begin(now: noon).heckle)
        _ = try play(local, from: state)
        XCTAssertEqual(local.begin(now: noon).heckle?.line, rocky.heckles[1])
    }

    /// Their last line waits for the stage to be nearly cleared, and is said once.
    func testTheBossSaysGoodbyeNearTheEnd() throws {
        let rocky = VocabBossCharacter.of(stage: 1)
        // Four of the stage's five words found, none of them taking a boss to beat yet.
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: Array(firstStageFound().prefix(4)))))
        local.stageSize = 5
        var state = local.begin(now: noon)
        XCTAssertEqual(state.heckle?.line, rocky.heckles[0])
        // Left unbegun, and a new day: a new session, and they've spoken once before.
        let tomorrow = noon.addingTimeInterval(86_400)
        state = local.begin(now: tomorrow)
        XCTAssertEqual(state.heckle?.line, rocky.heckles[5])
        XCTAssertEqual(local.begin(now: tomorrow.addingTimeInterval(86_400)).heckle?.line, rocky.heckles[1])
    }

    /// With their round waiting they say something else, and a boss round opens on its own entrance.
    func testTheBossIsWaiting() throws {
        let local = try XCTUnwrap(VocabLocal.start(in: folder, with: pack(progress: firstStageFound())))
        local.stageSize = 5
        let waiting = local.begin(now: noon)
        XCTAssertEqual(waiting.heckle, VocabHeckle(stage: 1, line: VocabBossCharacter.of(stage: 1).waiting[0]))
        let boss = try XCTUnwrap(local.beginBoss(stage: 1, now: noon))
        XCTAssertNil(boss.heckle)

        // Beaten before that session was begun: they've nothing more to say
        // before it, and it's the next stage's boss who has.
        XCTAssertEqual(try play(local, from: boss).summary?.boss?.beaten, true)
        let after = local.begin(now: noon)
        XCTAssertEqual(after.sessionId, waiting.sessionId)
        XCTAssertEqual(after.heckle, VocabHeckle(stage: 2, line: VocabBossCharacter.of(stage: 2).heckles[0]))
    }

    /// Every boss has their lines, in order, and the middle ones come round again past the end.
    func testEveryBossHasLines() {
        XCTAssertEqual(VocabBossCharacter.cast.count, 20)
        for boss in VocabBossCharacter.cast {
            XCTAssertEqual(boss.heckles.count, 6, boss.name)
            XCTAssertEqual(boss.waiting.count, 2, boss.name)
            XCTAssertEqual(Set(boss.heckles + boss.waiting + [boss.taunt, boss.sore]).count, 10, boss.name)
            for line in boss.heckles + boss.waiting { XCTAssertLessThan(line.count, 170, line) }
        }
        let boss = VocabBossCharacter.of(stage: 3)
        XCTAssertEqual((0..<7).map { boss.heckle($0, waiting: false) },
                       [boss.heckles[0], boss.heckles[1], boss.heckles[2], boss.heckles[3], boss.heckles[4], boss.heckles[1], boss.heckles[2]])
        XCTAssertEqual(boss.heckle(3, waiting: false, parting: true), boss.heckles[5])
        XCTAssertEqual(boss.heckle(2, waiting: true), boss.waiting[0])
    }
}
