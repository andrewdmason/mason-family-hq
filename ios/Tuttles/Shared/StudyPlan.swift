import Foundation

// What a kid has to do each day to be ready for the ISEE, and how much of it
// is done. The website decides what's asked, day by day
// (src/lib/tuttles/study-plan.ts), so a change to it needs no new app; this
// draws whatever it's sent. The week ahead comes along too, so a device with
// no connection still knows what tomorrow holds.

/// One thing to do on a day.
struct StudyItem: Codable, Hashable, Identifiable {
    let id: String
    /// Where it's done: "vocab", "vocab2" (the second half of a big day of it), "refresher" (of mastered words, in Vocab too), "formulas", "times", "reading", or "section" for a practice test section.
    let kind: String
    var title: String
    var detail: String
    /// "ms" for time spent, "count" for a number of them.
    let unit: String
    let goal: Int
    var amount: Int
    var met: Bool
    /// Done where the app can't see, so they check it off.
    let byHand: Bool
    /// For a half of the day's Vocab: how many of its questions come before this one.
    var after: Int? = nil
    /// How the day's practice section went, once it's been taken. Nil too from an older website.
    var score: Score? = nil

    struct Score: Codable, Hashable {
        let correct: Int
        let total: Int
        /// How many were raced through, if any (rushed in sections.ts).
        var rushed: Int? = nil
    }

    /// The screen it's done on; nil when it isn't one of the app's.
    var route: Route? {
        switch kind {
        case "vocab", "vocab2", "refresher": .vocab
        case "formulas": .formulas
        case "times": .times
        case "reading": .reading
        // (Or on Test Innovators, checked off by hand.)
        case "section": byHand ? nil : .sections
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

    /// The day's section, taken: which it was and how it went, as the website words it. It's done once its misses are gone over.
    func taken(_ result: SectionResult) -> StudyItem {
        var item = self
        let left = result.missesLeft
        item.title = result.kind.testTitle
        item.detail = left > 0 ? "\(left) \(left == 1 ? "miss" : "misses") to go over" : "\(result.correct) of \(result.total) right."
        item.score = .init(correct: result.correct, total: result.total)
        item.met = left == 0
        item.amount = item.met ? goal : 0
        return item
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
            if item.kind == "section" { return item.byHand ? item : sectionHere(item, on: today) }
            let unit = switch item.kind {
            case "reading", "times", "refresher": "count"
            case "formulas", "vocab", "vocab2": item.unit
            default: "ms"
            }
            return item.with(atLeast: studiedHere(item, on: today), in: unit)
        }
        return day
    }

    /// The day's section as this device has it: finished here, or left part way through.
    private func sectionHere(_ item: StudyItem, on day: String) -> StudyItem {
        let sections = SectionStore.shared
        guard let owner = sections.owner, owner == (isDemo ? DemoFamily.using(self).id : ownerID) else { return item }
        // (Gone over on their other device, which this one may not have heard about.)
        if item.met { return item }
        if let last = sections.taken(on: day) { return item.taken(last) }
        guard let attempt = sections.unfinished else { return item }
        var item = item
        item.title = attempt.section.kind.testTitle
        item.detail = "\(VocabRules.clock(max(0, attempt.leftMs()))) left"
        return item
    }

    /// Questions of Vocab, right answers of Times Tables, a number of Reading passages, or Formulas in whichever the item asks for.
    private func studiedHere(_ item: StudyItem, on day: String) -> Int? {
        if item.kind == "times" {
            // Right answers, the demo's too: the count goes up as they play.
            let times = TimesStore.shared
            guard let owner = times.owner, owner == (isDemo ? DemoFamily.using(self).id : ownerID) else { return nil }
            return times.right(on: day)
        }
        guard !isDemo, let ownerID else { return nil }
        switch item.kind {
        case "vocab", "vocab2":
            // (Minutes from a website from before Vocab was counted in questions.)
            guard !item.isTimed, let overview = vocab?.overview, overview.today == day, let goal = overview.day else { return nil }
            if let after = item.after { return goal.done ? item.goal : min(item.goal, max(0, goal.answered - after)) }
            return goal.done ? max(item.goal, goal.answered) : min(goal.answered, item.goal - 1)
        case "refresher":
            guard let overview = vocab?.overview, overview.today == day else { return nil }
            return overview.goal?.refresher == .done ? item.goal : nil
        case "formulas":
            guard FormulasStore.shared.owner == ownerID, day == MathStore.day() else { return nil }
            // (Minutes from a website from before mastery.)
            if item.isTimed { return FormulasStore.shared.kept(day) }
            // (With nothing to do here, the other device may know of something.)
            let mine = FormulasStore.shared.today
            guard mine.total > 0 else { return nil }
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
        async let ready: Void = Readiness.shared.load(self)
        let asked = using
        defer { if using == asked { planLoaded = true } }
        if isDemo {
            let kid = DemoFamily.using(self)
            DemoFamily.open(kid)
            plan = DemoStudyPlan.plan(kid)
            return
        }
        // What this device has to say for itself.
        if let ownerID {
            FormulasStore.shared.open(for: ownerID)
            TimesStore.shared.open(for: ownerID)
            ReadingStore.shared.open(for: ownerID)
            SectionStore.shared.open(for: ownerID)
        }
        async let words: Void = refreshVocab()
        if let fresh = await planCall("GET"), using == asked { keep(fresh) }
        await words
        await ready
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

/// Made-up days for `--demo`, but for today, which is what's been done in it:
/// `--today-done` has everything done, and `--today-off` is a day off.
@MainActor
enum DemoStudyPlan {
    static func plan(_ kid: DemoFamily.Kid) -> StudyPlan {
        StudyPlan(today: MathStore.day(), daysLeft: DemoFamily.daysLeft, days: days(kid))
    }

    /// The last week. The kid's stores have to be open (DemoFamily.open).
    static func days(_ kid: DemoFamily.Kid) -> [StudyDay] {
        let today = MathStore.day(), args = CommandLine.arguments
        return (-6...0).map { back in
            let day = VocabDay.add(today, back)
            if back == 0 ? args.contains("--today-off") : back == -3 { return StudyDay(day: day, off: true, items: []) }
            if back == 0, !args.contains("--today-done") { return StudyDay(day: day, off: false, items: now(kid, today)) }
            let missed = back == -5
            return StudyDay(day: day, off: false, items: vocab(kid, 95) + [
                formulas(done: missed ? 5 : 12, of: 12), tables(done: 20, of: 20),
                section(SectionKind.quantitative.testTitle, missed ? "" : "30 of 37 right.", done: !missed, score: missed ? nil : .init(correct: 30, total: 37)),
            ])
        }
    }

    private static func now(_ kid: DemoFamily.Kid, _ today: String) -> [StudyItem] {
        let set = FormulasStore.shared.today
        let times = TimesStore.shared
        let known = (vocab(kid, DemoVocab.answered(kid.id)) + [formulas(done: set.done, of: set.total),
                     tables(done: times.right(on: today), of: DemoTimes.goal(kid.level, times.known))]).filter { $0.goal > 0 }
        if let last = SectionStore.shared.taken(on: today) { return known + [section("", "", done: false).taken(last)] }
        guard let next = SectionStore.shared.next else { return known }
        return known + [section(next.kind.testTitle, "\(next.minutes) minute\(next.minutes == 1 ? "" : "s")", done: false)]
    }

    private static func vocab(_ kid: DemoFamily.Kid, _ answered: Int) -> [StudyItem] {
        let day = DemoVocab.goal(kid.level, answered)
        guard let parts = day.parts else {
            return [.init(id: "vocab", kind: "vocab", title: "Vocab", detail: day.suggestion ?? "", unit: "count", goal: day.goal, amount: answered, met: day.done, byHand: false)]
        }
        return parts.enumerated().map { n, part in
            .init(id: n == 0 ? "vocab" : "vocab2", kind: n == 0 ? "vocab" : "vocab2", title: "Vocab, part \(n + 1)", detail: "", unit: "count",
                  goal: part.goal, amount: part.answered, met: part.done, byHand: false, after: n == 0 ? 0 : parts[0].goal)
        }
    }

    private static func formulas(done: Int, of total: Int) -> StudyItem {
        .init(id: "formulas", kind: "formulas", title: "Formulas", detail: "",
                     unit: "count", goal: total, amount: done, met: done >= total, byHand: false)
    }

    private static func tables(done: Int, of goal: Int) -> StudyItem {
        .init(id: "times", kind: "times", title: "Times Tables", detail: "", unit: "count", goal: goal, amount: done, met: done >= goal, byHand: false)
    }

    private static func section(_ title: String, _ detail: String, done: Bool, score: StudyItem.Score? = nil) -> StudyItem {
        .init(id: "section", kind: "section", title: title, detail: detail, unit: "count", goal: 1, amount: done ? 1 : 0, met: done, byHand: false, score: score)
    }
}
