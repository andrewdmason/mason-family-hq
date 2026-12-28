import XCTest
@testable import Tuttles

/// Reminders of a day of Vocab left part way, and the two minutes one opens (VocabNudges.swift).
@MainActor
final class VocabNudgesTests: XCTestCase {
    private let rule = VocabNudgeRule(every: 60, until: 21)
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: hour, minute: minute))!
    }

    func testHourlyUntilNine() {
        XCTAssertEqual(rule.times(stopped: at(17, 30), now: at(17, 30)), [at(18, 30), at(19, 30), at(20, 30)])
        XCTAssertEqual(rule.times(stopped: at(18), now: at(18)).last, at(21), "nine itself is allowed")
        // The app opened and nothing done: the ones still to come stay where they were.
        XCTAssertEqual(rule.times(stopped: at(17, 30), now: at(19)), [at(19, 30), at(20, 30)])
        XCTAssertEqual(rule.times(stopped: at(20, 30), now: at(20, 30)), [])
        XCTAssertEqual(rule.times(stopped: at(22), now: at(22)), [])
    }

    func testTheHourStartsAgainOnlyWithMoreDone() {
        typealias Stopped = VocabNudges.Stopped
        let kid = UUID()
        let first = Stopped.now(nil, owner: kid, day: "2026-12-28", answered: 12, at: at(9))
        XCTAssertEqual(Stopped.now(first, owner: kid, day: "2026-12-28", answered: 12, at: at(10)), first)
        XCTAssertEqual(Stopped.now(first, owner: kid, day: "2026-12-28", answered: 20, at: at(10)).at, at(10))
        XCTAssertEqual(Stopped.now(first, owner: UUID(), day: "2026-12-28", answered: 12, at: at(10)).at, at(10))
    }

    func testWhenAStretchIsOver() {
        func day(_ n: Int) -> VocabOverview.Goal { .init(answered: n, goal: 90, done: n >= 90) }
        var stretch = VocabStretch(before: day(40), now: at(9))
        XCTAssertFalse(stretch.isOver(day: day(50), now: at(9, 1)))
        XCTAssertTrue(stretch.isOver(day: day(50), now: at(9, 2)))
        XCTAssertFalse(stretch.isOver(day: day(42), now: at(9, 5)), "left lying there")
        XCTAssertTrue(stretch.isOver(day: day(90), now: at(9, 1)), "the day's done")
        // Time away isn't counted.
        stretch.pause(at(9, 1))
        XCTAssertFalse(stretch.isOver(day: day(50), now: at(12)))
        stretch.resume(at(12))
        XCTAssertFalse(stretch.isOver(day: day(50), now: at(12).addingTimeInterval(59)))
        XCTAssertTrue(stretch.isOver(day: day(50), now: at(12, 1)))
    }

    /// Its coins go straight in; a chest's still wait for the day's questions.
    func testAStretchPaysAtOnce() {
        XCTAssertTrue(VocabPay.stretch(UUID(), day: "2026-12-28").atOnce)
        XCTAssertFalse(VocabPay.chest(.gold, session: "a", day: "2026-12-28").atOnce)
    }

    /// A plan from before there were any, and one with them.
    func testThePlanSaysWho() throws {
        func plan(_ more: String) throws -> StudyPlan {
            try JSONDecoder().decode(StudyPlan.self, from: Data(#"{"today":"2026-12-28","daysLeft":14,"days":[]\#(more)}"#.utf8))
        }
        XCTAssertNil(try plan("").nudges)
        XCTAssertNil(try plan(#","nudges":null"#).nudges)
        XCTAssertEqual(try plan(#","nudges":{"every":60,"until":21}"#).nudges, rule)
    }
}
