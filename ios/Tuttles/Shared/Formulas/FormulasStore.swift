import SwiftUI

// What Formulas keeps: how well each formula is known, and how long was spent
// on it each day, which is what the Parent Dashboard shows (5 minutes a day
// is the goal). It's kept on the device it was done on, a file for each
// person, and each day's minutes and answers are sent to the website
// (/tuttles/api/formulas/days). No coins: it's a short daily habit, not a game.

/// One day's Formulas on one device.
struct FormulaDay: Codable, Hashable {
    var ms = 0
    var answered = 0
    /// Right on the first try.
    var correct = 0
}

@MainActor
@Observable
final class FormulasStore {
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
    }

    private var saved = Saved()
    private(set) var owner: UUID?
    /// The screens that count as doing Formulas, while they're open: the
    /// quiz and the sheet. More than one for a moment as one gives way to another.
    private var holders: Set<UUID> = []
    /// When the time was last counted up to; nil while it isn't running.
    private var mark: Date?

    var known: [String: FormulaKnown] { saved.known }
    var hasUnsent: Bool { !saved.unsent.isEmpty }

    /// Open the store for whoever the app is being used as.
    func open(for owner: UUID) {
        guard self.owner != owner else { return }
        self.owner = owner
        saved = (try? Data(contentsOf: file(owner))).flatMap { try? Self.decoder.decode(Saved.self, from: $0) } ?? Saved()
        mark = holders.isEmpty ? nil : .now
    }

    /// For a look at it with nothing kept or sent: the demo, and the tests.
    func openEmpty(known: [String: FormulaKnown] = [:]) {
        owner = nil
        saved = Saved(known: known)
        holders = []
        mark = nil
    }

    // MARK: Time

    /// A screen that counts has come up.
    func begin(_ holder: UUID, at now: Date = .now) {
        count(to: now)
        holders.insert(holder)
        mark = now
    }

    func end(_ holder: UUID, at now: Date = .now) {
        guard holders.contains(holder) else { return }
        count(to: now)
        holders.remove(holder)
        mark = holders.isEmpty ? nil : now
        save()
    }

    /// They did something (an answer, a scroll, a card opened): the time up to now counts.
    func touch(at now: Date = .now) {
        guard mark != nil else { return }
        count(to: now)
        save()
    }

    /// The app went to the background, or came back.
    func pause(at now: Date = .now) {
        guard mark != nil else { return }
        count(to: now)
        mark = nil
        save()
    }

    func resume(at now: Date = .now) {
        if !holders.isEmpty, mark == nil { mark = now }
    }

    /// Time since the last touch, as much of it as counts.
    private func pending(_ now: Date) -> Int {
        guard let mark else { return 0 }
        return min(max(0, Int(now.timeIntervalSince(mark) * 1000)), FormulaRules.idleMs)
    }

    private func count(to now: Date) {
        let ms = pending(now)
        if mark != nil { mark = now }
        guard ms > 0 else { return }
        change(MathStore.day(now)) { $0.ms += ms }
    }

    /// A day's time on every device, up to this moment if it's today.
    func ms(on day: String, at now: Date = .now) -> Int {
        (saved.days[day]?.ms ?? 0) + (saved.elsewhere[day] ?? 0) + (day == MathStore.day(now) ? pending(now) : 0)
    }

    // MARK: Answers

    /// A question got right in the end; `firstTry` is what counts.
    func record(_ formula: String, firstTry: Bool, at now: Date = .now) {
        change(MathStore.day(now)) {
            $0.answered += 1
            if firstTry { $0.correct += 1 }
        }
        var k = saved.known[formula] ?? FormulaKnown()
        k.asked += 1
        k.streak = firstTry ? k.streak + 1 : 0
        k.last = now
        saved.known[formula] = k
        save()
    }

    func day(_ day: String) -> FormulaDay { saved.days[day] ?? FormulaDay() }

    private func change(_ day: String, _ edit: (inout FormulaDay) -> Void) {
        edit(&saved.days[day, default: FormulaDay()])
        saved.unsent.insert(day)
    }

    // MARK: The website

    /// Send the days that have changed, and hear what their other devices
    /// have. Nothing goes from the parents' view of the kids, the demo or the tests.
    func upload(_ store: ChatStore, level: VocabLevel? = nil) async {
        guard let owner, owner == store.ownerID, !store.isDemo, !store.showingParentView else { return }
        if let level { saved.level = level }
        guard let level = saved.level, let token = try? await store.client.auth.session.accessToken else { return }
        struct Sent: Encodable { let day: String; let ms: Int; let answered: Int; let correct: Int }
        struct Body: Encodable { let device: String; let level: String; let days: [Sent] }
        struct Reply: Decodable { let elsewhere: [String: Int] }
        guard self.owner == owner, owner == store.ownerID else { return }
        let sending = saved.unsent.reduce(into: [String: FormulaDay]()) { $0[$1] = saved.days[$1] }
        let body = Body(device: saved.device, level: level.rawValue,
                        days: sending.map { Sent(day: $0.key, ms: $0.value.ms, answered: $0.value.answered, correct: $0.value.correct) })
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
        URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "io.mason.tuttles")
            .appending(path: "formulas").appending(path: owner.uuidString.lowercased() + ".json")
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

extension ChatStore {
    /// Back in the app: any Formulas minutes that never got to the website go now.
    func formulasSendWaiting() async {
        guard !isDemo, let ownerID else { return }
        FormulasStore.shared.open(for: ownerID)
        guard FormulasStore.shared.hasUnsent else { return }
        await FormulasStore.shared.upload(self)
    }

    #if os(iOS)
    /// Leaving the app: the same, with the moment the system allows for it.
    func formulasSendLeaving() {
        FormulasStore.shared.pause()
        guard !isDemo, FormulasStore.shared.hasUnsent else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        func finish() {
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask { finish() }
        Task {
            await FormulasStore.shared.upload(self)
            finish()
        }
    }
    #endif
}
