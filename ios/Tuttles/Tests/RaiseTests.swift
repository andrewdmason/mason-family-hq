import XCTest
@testable import Tuttles

/// When a likely stanine counts as raised, and that it's celebrated and paid the once.
final class RaiseTests: XCTestCase {
    private func kid(_ sections: [(SectionKind, Double, Double)]) -> ReadinessPayload.Kid {
        .init(id: "k", name: "Kid", level: .middle, sections: sections.map { .init(kind: $0.0, now: .init(low: $0.1, high: $0.2), days: []) })
    }
    private let key = StanineMark.key(.middle, .verbal)

    func testAFirstEstimateIsWhereItStartsAndNotARaise() throws {
        let first = Raise.find(kid([(.verbal, 0.55, 0.75)]), feats: ["words": 9])
        XCTAssertTrue(first.raises.isEmpty)
        XCTAssertNotNil(StanineMark(first.starts, key))
        // The same again is nothing new, and nothing to keep.
        let again = Raise.find(kid([(.verbal, 0.55, 0.75)]), feats: first.starts)
        XCTAssertTrue(again.raises.isEmpty && again.starts.isEmpty)
        // One there's too little to say about has no start.
        let none = ReadinessPayload.Kid(id: "k", name: "Kid", level: .middle, sections: [.init(kind: .math, now: nil, days: [])])
        XCTAssertTrue(Raise.find(none, feats: [:]).starts.isEmpty)
    }

    func testUpIsPastTheBestAndADipAndRecoveryIsNot() throws {
        var state = HouseState()
        state.feats = Raise.find(kid([(.verbal, 0.55, 0.75)]), feats: [:]).starts
        let raise = try XCTUnwrap(Raise.find(kid([(.verbal, 0.68, 0.86)]), feats: state.feats).raises.first)
        XCTAssertEqual(raise.kind, .verbal)
        XCTAssertGreaterThan(raise.to.low, raise.from.low)
        state.apply(.feats(raise.to.feats(raise.key)))
        XCTAssertTrue(state.pay(key: raise.payKey, coins: RaisePay.coins, gems: RaisePay.gems, from: "stanine", day: "d"))
        XCTAssertTrue(Raise.find(kid([(.verbal, 0.55, 0.75)]), feats: state.feats).raises.isEmpty)
        XCTAssertTrue(Raise.find(kid([(.verbal, 0.68, 0.86)]), feats: state.feats).raises.isEmpty)
        // An older copy of the house, done again on this one, takes nothing back; nor is it paid twice.
        state.apply(.feats(raise.from.feats(raise.key)))
        XCTAssertEqual(StanineMark(state.feats, key), raise.to)
        XCTAssertFalse(state.pay(key: raise.payKey, coins: RaisePay.coins, gems: RaisePay.gems, from: "stanine", day: "e"))
    }

    func testUpIsAHigherNumberWithNeitherEndLower() {
        let best = StanineMark(low: 4, high: 6, share: 650)
        XCTAssertFalse(StanineMark(low: 3, high: 7, share: 655).isUp(on: best), "wider")
        XCTAssertFalse(StanineMark(low: 4, high: 6, share: 670).isUp(on: best), "not by a whole one")
        XCTAssertTrue(StanineMark(low: 4, high: 7, share: 670).isUp(on: best))
        // The best may be from the estimate itself, whose middle was further along the same stanines than what's sent.
        XCTAssertTrue(StanineMark(low: 5, high: 6, share: 640).isUp(on: best))
    }

    func testTheTriumphIsASound() {
        let samples = VocabChestSound.samples(.triumph)
        XCTAssertGreaterThan(Double(samples.count) / VocabChestSound.rate, 5)
        XCTAssertLessThanOrEqual(samples.reduce(0) { max($0, abs($1)) }, 1)
        XCTAssertFalse(samples.contains { $0.isNaN })
    }
}
