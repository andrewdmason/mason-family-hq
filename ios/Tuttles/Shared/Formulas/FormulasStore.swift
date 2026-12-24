import SwiftUI

// What Formulas keeps: how well each formula is known (FormulaMastery.swift),
// and how long was spent on it each day. It's kept on the device, a file for
// each person, and the website (/tuttles/api/formulas/days) puts a kid's
// devices together and shows the parents. No coins: it's a short daily habit,
// not a game.

/// One day's Formulas on one device.
struct FormulaDay: Codable, Hashable {
    var ms = 0
    var answered = 0
    /// Right on the first try.
    var correct = 0
    /// The day's formulas were all done. Nil in a file from before mastery.
    var done: Bool?
}

@MainActor
@Observable
final class FormulasStore: DailyPractice {
    static let shared = FormulasStore()

    private struct Saved: Codable {
        /// This device's name for itself, so the website can add up a kid's phone and Mac.
        var device = UUID().uuidString.lowercased()
        var days: [String: FormulaDay] = [:]
        var known: [String: FormulaKnown] = [:]
        /// Time the website has from their other devices, by day.
        var elsewhere: [String: Int] = [:]
        /// Days not sent since they last changed.
        var unsent: Set<String> = []
        var level: VocabLevel?
        /// The most points against Einstein, on this device. Nil before the first game.
        var einsteinBest: Int?
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    /// The quiz and the sheet are what count.
    var clock = PracticeClock()

    var known: [String: FormulaKnown] { saved.known }
    var hasUnsent: Bool { !saved.unsent.isEmpty }

    /// The day's formulas, for the level last opened at.
    var today: FormulaToday { today(saved.level ?? .middle) }

    func today(_ level: VocabLevel, at now: Date = .now) -> FormulaToday {
        FormulaRules.today(level, known: saved.known, on: MathStore.day(now))
    }

    /// Which level's formulas are theirs, once it's known.
    func use(_ level: VocabLevel) {
        guard saved.level != level else { return }
        saved.level = level
        save()
    }

    /// Open the store for whoever the app is being used as.
    func open(for owner: UUID) {
        guard self.owner != owner else { return }
        self.owner = owner
        saved = (try? Data(contentsOf: file(owner))).flatMap { try? Self.decoder.decode(Saved.self, from: $0) } ?? Saved()
        clock.restart()
    }

    /// For a look at it with nothing kept or sent: the tests.
    func openEmpty(known: [String: FormulaKnown] = [:], level: VocabLevel? = nil) {
        owner = nil
        saved = Saved(known: known, level: level)
        clock = PracticeClock()
    }

    /// The demo's: kept for each of them until the app's closed. `--formulas-new` has met none yet, and `--formulas-mastered` has mastered them all.
    func openDemo(_ who: DemoFamily.Kid) {
        let fresh = !FileManager.default.fileExists(atPath: file(who.id).path)
        open(for: who.id)
        guard fresh, saved.level == nil else { return }
        saved = Saved(known: DemoFormulas.known(who.level), level: who.level)
        save()
    }

    // MARK: Time

    func kept(_ day: String) -> Int { (saved.days[day]?.ms ?? 0) + (saved.elsewhere[day] ?? 0) }

    func add(_ ms: Int, to day: String) { change(day) { $0.ms += ms } }

    // MARK: Answers

    /// A question got right in the end; `firstTry` is what counts.
    func record(_ formula: String, firstTry: Bool, rushed: Bool = false, at now: Date = .now) {
        let day = MathStore.day(now)
        saved.known[formula, default: FormulaKnown()].answered(firstTry: firstTry, rushed: rushed, on: day, at: now)
        let isDone = saved.level.map { today($0, at: now).isDone } ?? false
        change(day) {
            $0.answered += 1
            if firstTry { $0.correct += 1 }
            if isDone { $0.done = true }
        }
        save()
    }

    func day(_ day: String) -> FormulaDay { saved.days[day] ?? FormulaDay() }

    // MARK: Beat Einstein

    var einsteinBest: Int { saved.einsteinBest ?? 0 }

    /// A game over. The game doesn't change how well a formula is known, or the day's count.
    func finishEinstein(points: Int) {
        guard points > einsteinBest else { return }
        saved.einsteinBest = points
        save()
    }

    private func change(_ day: String, _ edit: (inout FormulaDay) -> Void) {
        edit(&saved.days[day, default: FormulaDay()])
        saved.unsent.insert(day)
    }

    // MARK: The website

    func send(_ store: ChatStore) async { await upload(store) }

    /// Send the days that have changed, and hear what their other devices
    /// have. Nothing goes from the parents' view of the kids, the demo or the tests.
    func upload(_ store: ChatStore, level: VocabLevel? = nil) async {
        guard let owner, owner == store.ownerID, !store.isDemo, !store.showingParentView else { return }
        if let level { use(level) }
        guard let level = saved.level, let token = try? await store.client.auth.session.accessToken else { return }
        struct Sent: Encodable { let day: String; let ms: Int; let answered: Int; let correct: Int; let done: Bool }
        struct Body: Encodable { let device: String; let level: String; let days: [Sent]; let known: [String: FormulaKnown] }
        // (No `known` from an older website.)
        struct Reply: Decodable { let elsewhere: [String: Int]; let known: [String: FormulaKnown]? }
        guard self.owner == owner, owner == store.ownerID else { return }
        let sending = saved.unsent.reduce(into: [String: FormulaDay]()) { $0[$1] = saved.days[$1] }
        let body = Body(device: saved.device, level: level.rawValue,
                        days: sending.map { Sent(day: $0.key, ms: $0.value.ms, answered: $0.value.answered, correct: $0.value.correct, done: $0.value.done ?? false) },
                        known: saved.known)
        guard let data = try? Self.encoder.encode(body) else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/formulas/days"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        store.authorize(&request, token: token, mine: store.playingAsSelf)
        request.httpBody = data
        guard let (answer, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let reply = try? JSONDecoder().decode(Reply.self, from: answer),
              self.owner == owner else { return }
        // A day that moved on while it was being sent goes again next time.
        for (day, sent) in sending where saved.days[day] == sent { saved.unsent.remove(day) }
        saved.elsewhere = reply.elsewhere
        take(reply.known ?? [:])
        save()
    }

    /// Another device's formulas: of each, whichever was answered last.
    func take(_ known: [String: FormulaKnown]) {
        for (id, theirs) in known where FormulaSheet.formula(id) != nil && theirs.at > (saved.known[id]?.at ?? -1) {
            saved.known[id] = theirs
        }
    }

    // MARK: The file

    func save() {
        guard let owner, let data = try? Self.encoder.encode(saved) else { return }
        let url = file(owner)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func file(_ owner: UUID) -> URL {
        KeptFiles.folder.appending(path: "formulas").appending(path: owner.uuidString.lowercased() + ".json")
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
