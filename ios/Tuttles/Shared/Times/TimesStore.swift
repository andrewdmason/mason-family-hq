import SwiftUI

// What Times tables keeps, a file for each person on each device: how well
// each fact is known, the time spent and the right answers each day, and the
// best game. What a day asks for is the website's to say (StudyPlan.swift). The website (/tuttles/api/times) puts a kid's devices
// together and shows the parents. It all works with no connection.

@MainActor
@Observable
final class TimesStore: DailyPractice {
    static let shared = TimesStore()

    private struct Saved: Codable {
        var device = UUID().uuidString.lowercased()
        var days: [String: FormulaDay] = [:]
        var known: [String: TimesKnown] = [:]
        /// The most points in a game, and the highest level reached.
        var best = 0
        var top = 0
        /// The level last started at.
        var start = 1
        /// Time the website has from their other devices, by day.
        var elsewhere: [String: Int] = [:]
        /// And the right answers. Nil in a file from before they were counted.
        var rightElsewhere: [String: Int]?
        /// Days not sent since they last changed.
        var unsent: Set<String> = []
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    var clock = PracticeClock()

    var known: [String: TimesKnown] { saved.known }
    var best: Int { saved.best }
    var top: Int { saved.top }
    var start: Int {
        get { saved.start }
        set { saved.start = newValue; save() }
    }
    /// (An answer always changes its day too, so the days say it all.)
    var hasUnsent: Bool { !saved.unsent.isEmpty }

    func open(for owner: UUID) {
        guard self.owner != owner else { return }
        self.owner = owner
        saved = (try? Data(contentsOf: file(owner))).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        clock.restart()
    }

    /// For a look at it with nothing kept or sent: the demo, and the tests.
    func openEmpty(known: [String: TimesKnown] = [:], best: Int = 0) {
        owner = nil
        saved = Saved(known: known, best: best)
        clock = PracticeClock()
    }

    /// The demo's: kept for each of them until the app's closed. `--times-new` has met none yet.
    func openDemo(_ who: DemoFamily.Kid) {
        let fresh = !FileManager.default.fileExists(atPath: file(who.id).path)
        open(for: who.id)
        guard fresh, saved.known.isEmpty else { return }
        let isNew = CommandLine.arguments.contains("--times-new")
        saved = Saved(days: isNew ? [:] : [MathStore.day(): FormulaDay(ms: 45_000, answered: 14, correct: 12)],
                      known: isNew ? [:] : DemoTimes.known(who.level), best: isNew ? 0 : 1_720, top: isNew ? 0 : 4)
        save()
    }

    /// A day's right answers on every device, which is what the day's goal counts.
    func right(on day: String) -> Int { self.day(day).correct + (saved.rightElsewhere?[day] ?? 0) }

    func kept(_ day: String) -> Int { (saved.days[day]?.ms ?? 0) + (saved.elsewhere[day] ?? 0) }
    func add(_ ms: Int, to day: String) { change(day) { $0.ms += ms } }
    func day(_ day: String) -> FormulaDay { saved.days[day] ?? FormulaDay() }

    private func change(_ day: String, _ edit: (inout FormulaDay) -> Void) {
        edit(&saved.days[day, default: FormulaDay()])
        saved.unsent.insert(day)
    }

    // MARK: Answers

    /// An answer in a round. A missed fact coming back in the same round is
    /// practice: getting it right then doesn't say it's known.
    func answered(_ card: TimesCard, right: Bool, ms: Int, at now: Date = .now) {
        let day = MathStore.day(now)
        count(right, day)
        if !card.isAgain || !right {
            saved.known[card.fact.id, default: TimesKnown()].answered(right: right, quick: ms <= card.quickMs, took: ms, on: day, at: now)
        }
        save()
    }

    /// A game's over. True when it's the most points yet.
    func finish(points: Int, level: Int) -> Bool {
        saved.top = max(saved.top, level)
        let isBest = points > saved.best
        if isBest { saved.best = points }
        save()
        return isBest
    }

    private func count(_ right: Bool, _ day: String) {
        change(day) {
            $0.answered += 1
            if right { $0.correct += 1 }
        }
    }

    // MARK: The website

    /// Send what's changed, and take in what their other devices know.
    /// Nothing goes from the parents' view of the kids, the demo or the tests.
    func send(_ store: ChatStore) async {
        guard let owner, owner == store.ownerID, !store.isDemo, !store.showingParentView,
              let token = try? await store.client.auth.session.accessToken,
              self.owner == owner, owner == store.ownerID else { return }
        struct Sent: Encodable { let day: String; let ms: Int; let answered: Int; let correct: Int }
        struct Body: Encodable { let device: String; let days: [Sent]; let facts: [String: TimesKnown]; let best: Int; let top: Int }
        struct Reply: Decodable { let elsewhere: [String: Int]; let right: [String: Int]?; let facts: [String: TimesKnown]; let best: Int; let top: Int }
        let sending = saved.unsent.reduce(into: [String: FormulaDay]()) { $0[$1] = saved.days[$1] }
        let body = Body(device: saved.device,
                        days: sending.map { Sent(day: $0.key, ms: $0.value.ms, answered: $0.value.answered, correct: $0.value.correct) },
                        facts: saved.known, best: saved.best, top: saved.top)
        guard let data = try? JSONEncoder().encode(body) else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/times"))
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
        saved.rightElsewhere = reply.right
        saved.best = max(saved.best, reply.best)
        saved.top = max(saved.top, reply.top)
        take(reply.facts)
        save()
    }

    /// Another device's facts: of each, whichever was answered last.
    func take(_ facts: [String: TimesKnown]) {
        for (id, theirs) in facts where TimesFact.fact(id) != nil && theirs.at > (saved.known[id]?.at ?? -1) {
            saved.known[id] = theirs
        }
    }

    // MARK: The file

    func save() {
        guard let owner, let data = try? JSONEncoder().encode(saved) else { return }
        let url = file(owner)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    private func file(_ owner: UUID) -> URL {
        KeptFiles.folder.appending(path: "times").appending(path: owner.uuidString.lowercased() + ".json")
    }
}
