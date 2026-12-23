import XCTest
@testable import Tuttles

/// Today, and what the website sends for it (src/lib/tuttles/study-plan.ts).
final class StudyPlanTests: XCTestCase {
    private let json = """
    {"today":"2026-12-24","daysLeft":18,"days":[
      {"day":"2026-12-23","off":true,"items":[]},
      {"day":"2026-12-24","off":false,"items":[
        {"id":"vocab","kind":"vocab","title":"Vocab","detail":"","unit":"ms","goal":600000,"amount":372000,"met":false,"byHand":false},
        {"id":"formulas","kind":"formulas","title":"Formulas","detail":"","unit":"ms","goal":300000,"amount":300000,"met":true,"byHand":false},
        {"id":"section","kind":"section","title":"Verbal Reasoning section","detail":"On Test Innovators","unit":"count","goal":1,"amount":0,"met":false,"byHand":true},
        {"id":"poem","kind":"poetry","title":"A poem","detail":"","unit":"count","goal":3,"amount":1,"met":false,"byHand":false}]},
      {"day":"2026-12-25","off":false,"items":[]}]}
    """

    private func plan() throws -> StudyPlan { try JSONDecoder().decode(StudyPlan.self, from: Data(json.utf8)) }

    func testDecodesTheWebsitesPlan() throws {
        let plan = try plan()
        let today = try XCTUnwrap(plan.day("2026-12-24"))
        XCTAssertEqual(today.items.map(\.progress), ["6:12 of 10:00", "5:00 of 5:00", nil, "1 of 3"])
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
        XCTAssertEqual(vocab.with(atLeast: 100, in: "ms").amount, 372_000)
        XCTAssertEqual(vocab.with(atLeast: nil, in: "ms"), vocab)
        XCTAssertEqual(vocab.with(atLeast: 400_000, in: "ms").met, false)
        XCTAssertEqual(vocab.with(atLeast: 600_000, in: "ms").met, true)
    }

    /// Time kept here says nothing about a goal the website has come to count in questions.
    func testTimeIsntANumberOfQuestions() {
        let item = StudyItem(id: "formulas", kind: "formulas", title: "Formulas", detail: "", unit: "count", goal: 15, amount: 4, met: false, byHand: false)
        XCTAssertEqual(item.with(atLeast: 90_000, in: "ms"), item)
        XCTAssertEqual(item.with(atLeast: 15, in: "count").met, true)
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
}
