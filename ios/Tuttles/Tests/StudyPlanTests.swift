import XCTest
@testable import Tuttles

/// Today, and what the website sends for it (src/lib/tuttles/study-plan.ts).
final class StudyPlanTests: XCTestCase {
    private let json = """
    {"today":"2026-12-24","daysLeft":18,"days":[
      {"day":"2026-12-23","off":true,"items":[]},
      {"day":"2026-12-24","off":false,"items":[
        {"id":"vocab","kind":"vocab","title":"Vocab","detail":"","unit":"count","goal":50,"amount":31,"met":false,"byHand":false},
        {"id":"formulas","kind":"formulas","title":"Formulas","detail":"","unit":"ms","goal":300000,"amount":300000,"met":true,"byHand":false},
        {"id":"section","kind":"section","title":"Verbal Reasoning section","detail":"On Test Innovators","unit":"count","goal":1,"amount":0,"met":false,"byHand":true},
        {"id":"poem","kind":"poetry","title":"A poem","detail":"","unit":"count","goal":3,"amount":1,"met":false,"byHand":false}]},
      {"day":"2026-12-25","off":false,"items":[]}]}
    """

    private func plan() throws -> StudyPlan { try JSONDecoder().decode(StudyPlan.self, from: Data(json.utf8)) }

    func testDecodesTheWebsitesPlan() throws {
        let plan = try plan()
        let today = try XCTUnwrap(plan.day("2026-12-24"))
        XCTAssertEqual(today.items.map(\.progress), ["31 of 50", "5:00 of 5:00", nil, "1 of 3"])
        // Something this app hasn't heard of is listed, with nowhere to go.
        XCTAssertEqual(today.items.map(\.route), [.vocab, .formulas, nil, nil])
        XCTAssertEqual(today.left, 3)
        XCTAssertFalse(today.isDone)
        XCTAssertNil(plan.day("2026-12-30"))
        // The countdown keeps up when the plan was fetched the day before.
        XCTAssertEqual(plan.daysLeft(on: "2026-12-25"), 17)
    }

    /// Nothing asked isn't a day done: a day off gets no check.
    func testADayOffIsntDone() throws {
        XCTAssertFalse(try XCTUnwrap(plan().day("2026-12-23")).isDone)
    }

    /// This device's own count is used when it's ahead of the website's, and never takes any away.
    func testTheDevicesOwnCount() throws {
        let vocab = try XCTUnwrap(plan().day("2026-12-24")?.items.first)
        XCTAssertEqual(vocab.with(atLeast: 10, in: "count").amount, 31)
        XCTAssertEqual(vocab.with(atLeast: nil, in: "count"), vocab)
        XCTAssertEqual(vocab.with(atLeast: 49, in: "count").met, false)
        XCTAssertEqual(vocab.with(atLeast: 50, in: "count").met, true)
    }

    /// More than fifty questions is two parts, the first filled before the second.
    func testABigDayIsTwoParts() throws {
        func parts(_ answered: Int, of goal: Int) -> [VocabOverview.Goal]? { VocabOverview.Goal(answered: answered, goal: goal, done: answered >= goal).parts }
        XCTAssertNil(parts(20, of: 50))
        XCTAssertEqual(parts(30, of: 90), [.init(answered: 30, goal: 45, done: false), .init(answered: 0, goal: 45, done: false)])
        XCTAssertEqual(parts(48, of: 90), [.init(answered: 45, goal: 45, done: true), .init(answered: 3, goal: 45, done: false)])
        XCTAssertEqual(parts(60, of: 55), [.init(answered: 28, goal: 28, done: true), .init(answered: 32, goal: 27, done: true)])
        let second = try JSONDecoder().decode(StudyItem.self, from: Data(#"{"id":"vocab2","kind":"vocab2","title":"Vocab, part 2","detail":"","unit":"count","goal":45,"amount":3,"met":false,"byHand":false,"after":45}"#.utf8))
        XCTAssertEqual(second.route, .vocab)
        XCTAssertEqual(second.after, 45)
    }

    /// Time kept here says nothing about a goal the website has come to count in questions.
    func testTimeIsntANumberOfQuestions() {
        let item = StudyItem(id: "formulas", kind: "formulas", title: "Formulas", detail: "", unit: "count", goal: 15, amount: 4, met: false, byHand: false)
        XCTAssertEqual(item.with(atLeast: 90_000, in: "ms"), item)
        XCTAssertEqual(item.with(atLeast: 15, in: "count").met, true)
    }

    /// Times Tables goes to its page and counts right answers.
    func testTimesTablesIsRightAnswers() {
        let item = StudyItem(id: "times", kind: "times", title: "Times Tables", detail: "", unit: "count", goal: 40, amount: 12, met: false, byHand: false)
        XCTAssertEqual(item.route, .times)
        XCTAssertEqual(item.progress, "12 of 40")
        XCTAssertEqual(item.with(atLeast: 40, in: "count").met, true)
    }

    func testCheckingOffAndBack() throws {
        var plan = try plan()
        let before = plan
        plan.check("section", on: "2026-12-24", done: true)
        XCTAssertEqual(plan.day("2026-12-24")?.items[2].met, true)
        plan.check("section", on: "2026-12-24", done: false)
        XCTAssertEqual(plan, before)
        plan.check("section", on: "2027-02-01", done: true)
        XCTAssertEqual(plan, before)
    }

    /// The parents' page reads the same days, and does without them from an older website.
    @MainActor func testTheParentDashboardHasThem() {
        XCTAssertTrue(DemoDashboard.payload.kids.allSatisfy { $0.study?.count == 7 })
    }

    /// The day's section is taken in the app, unless it's one to check off.
    func testTheSectionOpensPracticeTests() throws {
        let byHand = try XCTUnwrap(plan().day("2026-12-24")?.items[2])
        XCTAssertNil(byHand.route)
        let here = StudyItem(id: "section", kind: "section", title: "", detail: "", unit: "count", goal: 1, amount: 0, met: false, byHand: false)
        XCTAssertEqual(here.route, .sections)
    }

    /// The demo is one app: what a kid does in it is on their Today and the parents' pages, and only theirs.
    @MainActor func testWhatAKidDoesInTheDemoShowsEverywhere() throws {
        let kid = DemoFamily.oscar, today = MathStore.day()
        func item(_ kid: DemoFamily.Kid, _ id: String) -> StudyItem? {
            DemoFamily.open(kid)
            return DemoStudyPlan.plan(kid).day(today)?.items.first { $0.id == id }
        }
        let before = try XCTUnwrap(item(kid, "formulas")), others = item(DemoFamily.sebastian, "formulas")
        XCTAssertEqual(item(kid, "section")?.met, false)

        DemoFamily.open(kid)
        var dice = Dice(seed: 1)
        for q in FormulaRules.quiz(kid.level, known: FormulasStore.shared.known, on: today, using: &dice).prefix(2) {
            FormulasStore.shared.record(q.formula, firstTry: true)
        }
        let result = DemoSections.result(try XCTUnwrap(SectionStore.shared.next), daysAgo: 0)
        SectionStore.shared.record(result)

        XCTAssertEqual(item(DemoFamily.sebastian, "formulas"), others)
        XCTAssertEqual(item(DemoFamily.sebastian, "section")?.met, false)
        XCTAssertEqual(item(kid, "formulas")?.amount, before.amount + 2)
        XCTAssertEqual(item(kid, "section")?.met, true)
        let dashboard = try XCTUnwrap(DemoDashboard.payload.kids.first { $0.name == "Oscar" })
        XCTAssertEqual(dashboard.study?.last?.items.first { $0.id == "section" }?.detail, "\(result.correct) of \(result.total) right.")
        XCTAssertEqual(dashboard.days.last?.formulasAnswered, before.amount + 2)
        XCTAssertTrue(DemoSections.kids.first { $0.name == "Oscar" }!.results.contains { $0.section == result.section })
        XCTAssertFalse(DemoSections.kids.first { $0.name == "Sebastian" }!.results.contains { MathStore.day($0.at) == today })
    }
}
