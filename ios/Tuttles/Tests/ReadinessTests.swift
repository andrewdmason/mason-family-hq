import XCTest
@testable import Tuttles

/// The likely stanines (Tuttles/Shared/Sections/Readiness.swift). How the shares are worked out is checked on the website's side.
@MainActor
final class ReadinessTests: XCTestCase {
    func testReadsWhatTheWebsiteSends() throws {
        let json = """
        {"today":"2026-12-28","kids":[{"id":"a","name":"Oscar","level":"lower","sections":[
          {"kind":"verbal","now":{"low":0.489,"high":0.732},"days":[{"day":"2026-12-28","low":0.489,"high":0.732}]},
          {"kind":"quantitative","now":null,"days":[]}]}]}
        """
        let kid = try XCTUnwrap(JSONDecoder().decode(ReadinessPayload.self, from: Data(json.utf8)).kids.first)
        XCTAssertEqual(kid.level, .lower)
        XCTAssertEqual(kid.sections[0].days.first?.day, "2026-12-28")
        XCTAssertNil(kid.sections[1].now)
    }

    func testTheRangeIsMadeOfTheSameStaninesAsASection() throws {
        for level in [VocabLevel.lower, .middle] {
            for kind in SectionKind.allCases {
                for right in stride(from: 4, through: 36, by: 4) {
                    let share = Double(right) / 40
                    let section = try XCTUnwrap(Stanine(level, kind, right: right, of: 40))
                    let range = try XCTUnwrap(StanineRange(level, kind, low: share, high: share))
                    XCTAssertEqual(range.low, range.high)
                    XCTAssertTrue((section.low...section.high).contains(range.low), "\(level) \(kind) \(right)")
                }
            }
        }
    }

    func testTheRangeStaysOnTheScale() throws {
        let all = try XCTUnwrap(StanineRange(.lower, .verbal, low: 0, high: 1))
        XCTAssertEqual([all.low, all.high], [1, 9])
        XCTAssertNil(StanineRange(.adult, .verbal, low: 0.4, high: 0.6))
    }
}
