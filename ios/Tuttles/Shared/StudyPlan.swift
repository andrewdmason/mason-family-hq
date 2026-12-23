import Foundation

// What a kid has to do each day to be ready for the ISEE, and how much of it
// is done. The website decides what's asked, day by day
// (src/lib/tuttles/study-plan.ts), so a change to it needs no new app; this
// draws whatever it's sent. The week ahead comes along too, so a device with
// no connection still knows what tomorrow holds.

/// One thing to do on a day.
struct StudyItem: Codable, Hashable, Identifiable {
    let id: String
    /// Where it's done: "vocab", "formulas", "reading", or "section" for one done outside the app.
    let kind: String
    let title: String
    let detail: String
    /// "ms" for time spent, "count" for a number of them.
    let unit: String
    let goal: Int
    var amount: Int
    var met: Bool
    /// Done where the app can't see, so they check it off.
    let byHand: Bool

    /// The screen it's done on; nil when it isn't one of the app's.
    var route: Route? {
        switch kind {
        case "vocab": .vocab
        case "formulas": .formulas
        case "reading": .reading
        default: nil
        }
    }

    var isTimed: Bool { unit == "ms" }
    var fraction: Double { goal > 0 ? min(1, Double(amount) / Double(goal)) : 1 }

    /// "6:12 of 10:00", "2 of 5"; nil for a single thing, which is only done or not.
    var progress: String? {
        if isTimed { return "\(VocabRules.clock(amount)) of \(VocabRules.clock(goal))" }
        return goal > 1 ? "\(min(amount, goal)) of \(goal)" : nil
    }

    /// With what this device knows of it, which the website may not have heard yet.
    /// `unit` is what the device counts in: the website may come to ask for
    /// something else, and milliseconds are no number of questions.
    func with(atLeast local: Int?, in unit: String) -> StudyItem {
        guard let local, unit == self.unit, local > amount else { return self }
        var item = self
        item.amount = local
        item.met = met || local >= goal
        return item
    }
}

struct StudyDay: Codable, Hashable, Identifiable {
    let day: String
    /// A day off.
    let off: Bool
    var items: [StudyItem]

    var id: String { day }
    var left: Int { items.filter { !$0.met }.count }
    /// Everything asked is done. A day that asks nothing isn't one.
    var isDone: Bool { !items.isEmpty && left == 0 }
    var isStarted: Bool { items.contains { $0.amount > 0 } }
}

struct StudyPlan: Codable, Hashable {
    let today: String
    /// Days until the ISEE.
    let daysLeft: Int
    /// The last week and the next, oldest first.
    var days: [StudyDay]

    func day(_ day: String) -> StudyDay? { days.first { $0.day == day } }

    /// The countdown on `day`, which may be later than the plan was fetched.
    func daysLeft(on day: String) -> Int {
        let days = Calendar.current.dateComponents([.day], from: DashboardDates.date(today), to: DashboardDates.date(day)).day ?? 0
        return daysLeft - days
    }

    mutating func check(_ item: String, on day: String, done: Bool) {
        guard let d = days.firstIndex(where: { $0.day == day }), let i = days[d].items.firstIndex(where: { $0.id == item }) else { return }
        days[d].items[i].amount = done ? days[d].items[i].goal : 0
        days[d].items[i].met = done
    }
}

extension ChatStore {
    /// Today's things to do, with this device's own count of what's been done
    /// wherever that's ahead of the website's.
    func studyToday(_ today: String) -> StudyDay? {
        guard var day = plan?.day(today) else { return nil }
        day.items = day.items.map { item in
            let unit = switch item.kind {
            case "reading": "count"
            case "formulas": item.unit
            default: "ms"
            }
            return item.with(atLeast: studiedHere(item, on: today), in: unit)
        }
        return day
    }

    /// Milliseconds of Vocab, a number of Reading passages, or Formulas in whichever the item asks for.
    private func studiedHere(_ item: StudyItem, on day: String) -> Int? {
        guard !isDemo, let ownerID else { return nil }
        switch item.kind {
        case "vocab":
            guard let overview = vocab?.overview, overview.today == day else { return nil }
            return overview.day?.ms
        case "formulas":
            guard FormulasStore.shared.owner == ownerID, day == MathStore.day() else { return nil }
            // (Minutes from a website from before mastery.)
            if item.isTimed { return FormulasStore.shared.kept(day) }
            let mine = FormulasStore.shared.today
            return mine.isDone ? item.goal : min(mine.done, item.goal - 1)
        case "reading":
            return ReadingStore.shared.owner == ownerID ? ReadingStore.shared.done(on: day).count : nil
        default:
            return nil
        }
    }

    /// The plan as the website has it now. With no connection, what was kept last time stays.
    func refreshPlan() async {
        guard !asParent else { return }
        let asked = using
        defer { if using == asked { planLoaded = true } }
        if isDemo {
            if plan == nil { plan = DemoStudyPlan.plan }
            return
        }
        // What this device has to say for itself.
        if let ownerID {
            FormulasStore.shared.open(for: ownerID)
            ReadingStore.shared.open(for: ownerID)
        }
        async let words: Void = refreshVocab()
        if let fresh = await planCall("GET"), using == asked { keep(fresh) }
        await words
    }

    /// Checks something off, or takes it back. It shows at once; false when it couldn't be saved, and then it's as it was.
    func check(_ item: StudyItem, on day: String, done: Bool) async -> Bool {
        let asked = using
        plan?.check(item.id, on: day, done: done)
        if isDemo { return true }
        let body: [String: Any] = ["day": day, "item": item.id, "done": done]
        let fresh = await planCall("POST", body: try? JSONSerialization.data(withJSONObject: body))
        guard using == asked else { return true }
        if let fresh { keep(fresh) } else { plan?.check(item.id, on: day, done: !done) }
        return fresh != nil
    }

    private func keep(_ fresh: StudyPlan) {
        plan = fresh
        if let data = try? JSONEncoder().encode(fresh) { save(data, as: "plan") }
    }

    private func planCall(_ method: String, body: Data? = nil) async -> StudyPlan? {
        guard let token = try? await client.auth.session.accessToken else { return nil }
        var request = URLRequest(url: Self.websiteURL.appending(path: "tuttles/api/today"))
        request.httpMethod = method
        request.timeoutInterval = 30
        authorize(&request, token: token)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(StudyPlan.self, from: data)
    }
}

/// Made-up days for `--demo`: `--today-done` has everything done, `--today-off` is a day off, and `--today-reading` a Reading day.
@MainActor
enum DemoStudyPlan {
    static var plan: StudyPlan {
        let args = CommandLine.arguments
        return StudyPlan(today: MathStore.day(), daysLeft: 19,
                         days: days(done: args.contains("--today-done") ? 3 : 1, off: args.contains("--today-off"), reading: args.contains("--today-reading")))
    }

    /// The last week, with `done` of today's three finished.
    static func days(done: Int, off: Bool = false, reading: Bool = false) -> [StudyDay] {
        let today = MathStore.day()
        return (-6...0).map { back in
            let day = VocabDay.add(today, back)
            if back == 0 ? off : back == -3 { return StudyDay(day: day, off: true, items: []) }
            let done = back == 0 ? done : back == -5 ? 1 : 3
            return StudyDay(day: day, off: false, items: [
                .init(id: "vocab", kind: "vocab", title: "Vocab", detail: "", unit: "ms", goal: 600_000, amount: done > 0 ? 622_000 : 0, met: done > 0, byHand: false),
                .init(id: "formulas", kind: "formulas", title: "Formulas", detail: "About 4 minutes. It gets shorter as you master them.",
                      unit: "count", goal: 12, amount: done > 1 ? 12 : 5, met: done > 1, byHand: false),
                reading
                    ? .init(id: "section", kind: "reading", title: "Reading Comprehension section", detail: "6 passages, here in Tuttles. The test gives you 35 minutes for them.",
                            unit: "count", goal: 6, amount: done > 2 ? 6 : 2, met: done > 2, byHand: false)
                    : .init(id: "section", kind: "section", title: "Quantitative Reasoning section", detail: "On Test Innovators: 37 questions in 35 minutes.",
                            unit: "count", goal: 1, amount: done > 2 ? 1 : 0, met: done > 2, byHand: true),
            ])
        }
    }
}
