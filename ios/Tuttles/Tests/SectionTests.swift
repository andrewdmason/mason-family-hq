import XCTest
@testable import Tuttles

/// Practice test sections (Tuttles/Shared/Sections): the clock, the marking, and what's kept.
@MainActor
final class SectionTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_798_000_000)

    func testTheClockGoesToTheOpenQuestionAndWaitsWhileAway() {
        let attempt = SectionAttempt(DemoSections.section(.verbal, .lower))
        attempt.run(at: start)
        attempt.go(to: 1, at: start + 10)
        attempt.stop(at: start + 15)
        XCTAssertEqual(attempt.spentMs(at: start + 500), 15_000)
        attempt.run(at: start + 600)
        XCTAssertEqual(attempt.spentMs(at: start + 605), 20_000)
        let result = attempt.finish(at: start + 605)
        XCTAssertEqual(Array(result.questionMs.prefix(2)), [10_000, 10_000])
    }

    func testAnAnswerAfterTimeIsRightButNotInTime() {
        let section = DemoSections.section(.verbal, .lower)
        let attempt = SectionAttempt(section)
        attempt.run(at: start)
        attempt.pick(section.questions[0].answer, at: start + 5)
        attempt.go(to: 1, at: start + 6)
        let after = start + Double(section.minutes * 60) + 1
        XCTAssertTrue(attempt.isOver(at: after))
        attempt.pick(section.questions[1].answer, at: after)
        let result = attempt.finish(at: after)
        XCTAssertEqual([result.correct, result.inTime, result.total], [2, 1, 5])
        XCTAssertEqual(result.late, [1])
        // What's blank is a miss, and none of them has been tried again.
        XCTAssertEqual(result.misses(in: section), [2, 3, 4])
        XCTAssertEqual(result.toTryAgain(in: section), [2, 3, 4])
    }

    func testPickingAgainPutsItDownAndCrossingOffTakesThePickAway() {
        let attempt = SectionAttempt(DemoSections.section(.math, .middle))
        attempt.pick(2)
        attempt.pick(2)
        XCTAssertNil(attempt.picked)
        attempt.pick(1)
        attempt.toggleCross(1)
        XCTAssertNil(attempt.picked)
        XCTAssertEqual(attempt.crossed, [1])
        attempt.pick(1)
        XCTAssertEqual(attempt.crossed, [])
    }

    /// Every step is kept with when it was, through leaving and coming back, and goes with the result.
    func testWhatWasDoneIsKeptStepByStep() throws {
        let section = DemoSections.section(.reading, .lower)
        var attempt = SectionAttempt(section)
        attempt.run(at: start)
        attempt.showing(passageOnly: false, at: start + 40)
        attempt.pick(1, at: start + 50)
        attempt.pick(2, at: start + 55)
        attempt.pick(2, at: start + 56)
        attempt.toggleCross(0, at: start + 57)
        attempt.toggleFlag(at: start + 58)
        attempt.go(to: 1, at: start + 60)
        attempt.stop(at: start + 70)
        attempt.stop(at: start + 71)
        // Closed, and opened again a minute after they left.
        attempt = SectionAttempt(section, saved: try JSONDecoder().decode(SectionAttempt.Saved.self, from: JSONEncoder().encode(attempt.saved)))
        attempt.run(at: start + 130)
        // Another window in front on a Mac: the clock runs on.
        attempt.leave(at: start + 135)
        attempt.back(at: start + 140)
        let result = attempt.finish(at: start + 150)
        attempt.stop(at: start + 151)
        let steps = try XCTUnwrap(result.steps)
        XCTAssertEqual(steps.map(\.do), [.open, .question, .pick, .pick, .clear, .cross, .flag, .open, .away, .back, .away, .back, .finish])
        XCTAssertEqual(steps.map(\.at), [0, 40, 50, 55, 56, 57, 58, 60, 70, 70, 75, 80, 90].map { $0 * 1000 })
        XCTAssertEqual(steps.map(\.q), [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(steps.compactMap(\.pick), [1, 2, 2, 0])
        XCTAssertEqual(steps.compactMap(\.away), [60_000, 5000])
        XCTAssertEqual(attempt.saved.steps?.count, steps.count)
        XCTAssertEqual(result.ms, 90_000)
    }

    func testAnAttemptComesBackAsItWas() throws {
        let section = DemoSections.section(.reading, .lower)
        let attempt = SectionAttempt(section)
        attempt.run(at: start)
        attempt.pick(3, at: start + 4)
        attempt.highlight(0..<6)
        attempt.toggleFlag()
        attempt.go(to: 7, at: start + 9)
        attempt.stop(at: start + 12)
        let kept = try JSONDecoder().decode(SectionAttempt.Saved.self, from: JSONEncoder().encode(attempt.saved))
        let back = SectionAttempt(section, saved: kept)
        XCTAssertEqual(back.current, 7)
        XCTAssertEqual(back.saved.picked[0], 3)
        XCTAssertEqual(back.saved.flagged, [0])
        XCTAssertFalse(back.saved.marks[0].isEmpty)
        XCTAssertEqual(back.spentMs(), 12_000)
    }

    func testTheNextOneIsTheFirstWithQuestionsAndLeavesTheOrderOnceTaken() {
        let store = SectionStore()
        store.open(DemoSections.payload(.lower))
        let next = store.next!
        XCTAssertEqual(next.kind, .verbal)
        store.record(DemoSections.result(next, daysAgo: 0, tried: false))
        XCTAssertNotEqual(store.next?.id, next.id)
        XCTAssertEqual(store.done(on: MathStore.day()).map(\.section), [next.id])
        // Reading's passages are kept back for the section to come.
        XCTAssertEqual(store.passages, Set(ReadingBank.passages(.lower).prefix(2).map(\.id)))
        // The website not having heard yet doesn't bring it back.
        store.take(DemoSections.payload(.lower))
        XCTAssertNotEqual(store.next?.id, next.id)
    }

    func testOnlyTheFirstSecondTryCountsAndNeitherDevicesIsLost() {
        let store = SectionStore()
        let payload = DemoSections.payload(.lower)
        store.open(payload)
        let result = store.results[0], section = store.section(result.section)!
        let misses = result.misses(in: section)
        store.retry(section.id, question: misses[0], choice: 2)
        store.retry(section.id, question: misses[0], choice: 1)
        XCTAssertEqual(store.result(section.id)?.retried[misses[0]], 2)
        var other = payload.results[0]
        other.retried[misses[1]] = 0
        store.take(.init(level: .lower, plan: payload.plan, sections: payload.sections, results: [other]))
        XCTAssertEqual(store.result(section.id)?.retried[misses[0]], 2)
        XCTAssertEqual(store.result(section.id)?.retried[misses[1]], 0)
    }

    /// Andrew, 2026-12-24: the review is the most important part, so the day's section isn't done without it.
    func testASectionCountsOnceItsMissesAreGoneOver() {
        let store = SectionStore()
        store.open(DemoSections.payload(.lower))
        let section = store.next!, today = MathStore.day()
        store.record(DemoSections.result(section, daysAgo: 0, tried: false))
        let misses = store.taken(on: today)!.misses(in: section)
        let item = StudyItem(id: "section", kind: "section", title: "", detail: "", unit: "count", goal: 1, amount: 0, met: false, byHand: false)
        var seen = item.taken(store.taken(on: today)!)
        XCTAssertEqual([seen.met, seen.amount == 0], [false, true])
        XCTAssertEqual(seen.score?.total, section.questions.count)
        for (done, miss) in misses.enumerated() {
            XCTAssertEqual(store.taken(on: today)?.missesLeft, misses.count - done)
            XCTAssertEqual(store.taken(on: today)?.missesLeft, store.taken(on: today)?.toTryAgain(in: section).count)
            store.retry(section.id, question: miss, choice: 0)
        }
        seen = item.taken(store.taken(on: today)!)
        XCTAssertEqual([seen.met, seen.amount == 1], [true, true])
        // Another taken after it and not gone over doesn't undo the day.
        store.record(DemoSections.result(store.next!, daysAgo: 0, tried: false))
        XCTAssertEqual(store.taken(on: today)?.section, section.id)
    }

    /// Andrew, 2027-01-01: going over them with a parent counts too, with any the kid did alone.
    func testMissesGoneOverWithAParentCount() {
        let store = SectionStore()
        let payload = DemoSections.payload(.lower)
        store.open(payload)
        let section = store.next!, today = MathStore.day()
        store.record(DemoSections.result(section, daysAgo: 0, tried: false))
        var heard = store.taken(on: today)!
        let misses = heard.misses(in: section)
        store.retry(section.id, question: misses[0], choice: 0)
        // One of the two gone over both ways: it's still only one.
        for reviewed in [Array(misses.dropLast()), misses] {
            heard.reviewed = reviewed
            store.take(.init(level: .lower, plan: payload.plan, sections: payload.sections, results: [heard]))
            XCTAssertEqual(store.taken(on: today)?.missesLeft, misses.count - reviewed.count)
            XCTAssertEqual(store.taken(on: today)?.toTryAgain(in: section).count, misses.count - reviewed.count)
        }
    }

    /// Most of it worked, then the rest tapped through with a quarter of an hour left.
    func testRacingThroughTheEndIsSentBackBeforeItCanFinish() {
        let section = DemoSections.section(.quantitative, .middle), worked = 24
        let attempt = SectionAttempt(section)
        var now = start
        attempt.run(at: now)
        for (index, question) in section.questions.enumerated() {
            attempt.go(to: index, at: now)
            now += index < worked ? 48 : 2
            attempt.pick(index < worked || index % 4 == 0 ? question.answer : (question.answer + 1) % 4, at: now)
        }
        let raced = Array(worked..<section.questions.count)
        XCTAssertEqual(attempt.sendBack(at: now), raced)
        // Next goes round those, and one opened and left again is still to do.
        attempt.go(to: raced[0], at: now)
        now += 5
        XCTAssertEqual(attempt.following(at: now), raced[1])
        attempt.go(to: raced[1], at: now)
        now += 20
        XCTAssertEqual(attempt.sendBack(at: now), raced.filter { $0 != raced[1] })
        XCTAssertEqual(attempt.following(at: now), raced[2])
        for index in raced where index != raced[1] {
            attempt.go(to: index, at: now)
            now += 20
        }
        XCTAssertEqual(attempt.sendBack(at: now), [])
        XCTAssertEqual(attempt.finish(at: now).rushed(in: section), [])
    }

    func testQuickAndRightOrGuessingInTheLastMinuteIsntRushing() {
        let section = DemoSections.section(.quantitative, .middle)
        func taken(_ each: Double, last: Double, right: Bool) -> (SectionAttempt, Date) {
            let attempt = SectionAttempt(section)
            var now = start
            attempt.run(at: now)
            for (index, question) in section.questions.enumerated() {
                attempt.go(to: index, at: now)
                now += index < 30 ? each : last
                attempt.pick(index < 30 || right ? question.answer : (question.answer + 1) % 4, at: now)
            }
            return (attempt, now)
        }
        let (quick, a) = taken(30, last: 5, right: true)
        XCTAssertEqual(quick.sendBack(at: a), [])
        // 30 questions of 69 seconds leaves half a minute for the last seven.
        let (guessing, b) = taken(69, last: 2, right: false)
        XCTAssertEqual(guessing.sendBack(at: b), [])
        XCTAssertEqual(guessing.finish(at: b).rushed(in: section), [])
        let (racing, c) = taken(30, last: 2, right: false)
        XCTAssertEqual(racing.finish(at: c).rushed(in: section), Array(30..<37))
    }

    /// Questions a passage's worth of time never went on.
    func testAPassageNotReadIsRushed() {
        let section = DemoSections.section(.reading, .lower)
        let attempt = SectionAttempt(section)
        var now = start
        attempt.run(at: now)
        for (index, question) in section.questions.enumerated() {
            attempt.go(to: index, at: now)
            now += question.passage == 0 ? 40 : 9
            attempt.pick(question.passage == 0 ? question.answer : (question.answer + 1) % 4, at: now)
        }
        XCTAssertEqual(attempt.finish(at: now).rushed(in: section), section.questions.indices.filter { section.questions[$0].passage == 1 })
    }

    /// Every section's misses in one queue, the oldest first, each out of it once it's been gone over.
    func testTheReviewQueueGathersEverySectionsMisses() {
        let old = DemoSections.section(.math, .lower), new = DemoSections.section(.verbal, .lower)
        var first = DemoSections.result(old, daysAgo: 2)
        let second = DemoSections.result(new, daysAgo: 1)
        func queue() -> [ReviewQuestion] {
            ParentSectionsPayload.Kid(id: "k", name: "K", level: .lower, plan: [], results: [second, first], sections: [new, old]).queue
        }
        let misses = first.misses(in: old)
        XCTAssertEqual(queue(), misses.map { .init(section: old.id, index: $0) } + second.misses(in: new).map { .init(section: new.id, index: $0) })
        first.reviewed = [misses[0]]
        XCTAssertEqual(queue().first, .init(section: old.id, index: misses[1]))
        XCTAssertFalse(queue().contains(.init(section: old.id, index: misses[0])))
    }

    func testTheWebsitesAnswerIsRead() throws {
        let json = """
        {"level":"lower","plan":[{"kind":"verbal","section":null},{"kind":"math","section":"m1"}],
         "sections":[{"id":"m1","level":"lower","kind":"math","minutes":30,"title":"Set 1","source":"S","passages":[],
           "questions":[{"id":"q1","skill":"Fractions","stem":"$1+1$","choices":[{"text":"2"},{"text":"3","why":"No."},{"text":"4","why":"No."},{"text":"5","why":"No."}],"answer":0,"why":"It is."}]}],
         "results":[{"section":"v1","level":"lower","kind":"verbal","picked":[1],"retried":[-1],"questionMs":[900],"late":[],"correct":0,"inTime":0,"total":1,"ms":900,"at":"2026-12-24T20:00:00Z","reviewed":[0]}]}
        """
        let store = SectionStore()
        store.open(try SectionStore.decoder.decode(SectionStore.Payload.self, from: Data(json.utf8)))
        XCTAssertEqual(store.next?.id, "m1")
        XCTAssertEqual(store.results.first?.reviewed, [0])
    }

    /// However near midnight it is, a demo one counts for the day it says.
    func testADemoResultIsOnItsOwnDay() {
        let midnight = Calendar.current.startOfDay(for: .now)
        for minutes in [-10.0, 5] {
            let now = midnight.addingTimeInterval(minutes * 60)
            for daysAgo in 0...1 {
                let result = DemoSections.result(DemoSections.section(.quantitative, .lower), daysAgo: daysAgo, asOf: now)
                XCTAssertEqual(MathStore.day(result.at), MathStore.day(now.addingTimeInterval(-Double(daysAgo) * 86_400)))
            }
        }
    }

    func testHowAMissHappenedSaysWhatToDo() {
        let section = DemoSections.section(.math, .lower)
        let result = DemoSections.result(section, daysAgo: 0)
        let labels = Set(result.misses(in: section).map { SectionMiss(section, result, $0).label })
        XCTAssertTrue(labels.contains("Got it second time"))
        XCTAssertTrue(labels.contains("Missed twice") || labels.contains("Blank, then missed"))
    }

    /// ERB's own sample report, a fifth-grade applicant's: scaled 832, 821, 855 and 871 came out as stanines 4, 4, 6 and 7.
    func testTheStaninesOfERBsSampleReport() {
        func stanine(_ scaled: Double, _ quarter: Double, _ half: Double, _ threeQuarters: Double) -> Double {
            Stanine.Norm(none: 0, all: 0, quarter: quarter, half: half, threeQuarters: threeQuarters).exact(scaled).rounded()
        }
        XCTAssertEqual(stanine(832, 827, 841, 858), 4)
        XCTAssertEqual(stanine(821, 815, 832, 851), 4)
        XCTAssertEqual(stanine(855, 829, 846, 862), 6)
        XCTAssertEqual(stanine(871, 836, 849, 864), 7)
    }

    func testAnEstimatedStanineIsOneOrTwoAndOnlyForAWholeSection() throws {
        for level in [VocabLevel.lower, .middle] {
            for kind in SectionKind.allCases {
                XCTAssertNil(Stanine(level, kind, right: 5, of: 19))
                let all = try (0...30).map { try XCTUnwrap(Stanine(level, kind, right: $0, of: 30)) }
                XCTAssertTrue(all.allSatisfy { (1...9).contains($0.low) && (0...1).contains($0.high - $0.low) })
                XCTAssertTrue(zip(all, all.dropFirst()).allSatisfy { $0.low <= $1.low && $0.high <= $1.high })
                XCTAssertEqual(all[0].low, 1)
                XCTAssertEqual(all[30].high, 9)
            }
        }
        // 24 of 40 is 21 of the 35 that count: scaled 860, a little under the middle eighth-grade applicant's 870.
        XCTAssertEqual(Stanine(.middle, .verbal, right: 24, of: 40)?.text, "4–5")
    }

    func testTheStanineIsOnWhatWasRightInTheTime() {
        let section = DemoSections.section(.quantitative, .middle)
        XCTAssertEqual(section.questions.count, 37)
        let result = DemoSections.result(section, daysAgo: 0)
        XCTAssertEqual(result.stanine, Stanine(.middle, .quantitative, right: result.inTime, of: 37))
        // The Parent Dashboard's line says the same.
        let item = StudyItem(id: "section", kind: "section", title: "", detail: "", unit: "count", goal: 1, amount: 0, met: false, byHand: false)
        XCTAssertNotNil(result.stanine)
        XCTAssertEqual(item.taken(result).score?.stanine(.middle), result.stanine)
        XCTAssertNotNil(DemoSections.result(DemoSections.section(.quantitative, .lower), daysAgo: 0).stanine)
        XCTAssertNil(DemoSections.result(DemoSections.section(.verbal, .lower), daysAgo: 0).stanine)
    }

    #if os(iOS)
    /// Four figures in a row open zoomed in, and a double tap fits them all; two by two, they fit from the start.
    func testAWidePictureOpensZoomedIn() {
        func open(_ size: CGSize) -> ZoomingPicture.Scroller {
            let view = ZoomingPicture.Scroller(UIGraphicsImageRenderer(size: size).image { _ in })
            view.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
            view.layoutIfNeeded()
            return view
        }
        let wide = open(CGSize(width: 1200, height: 340))
        XCTAssertEqual(wide.zoomScale, 2)
        XCTAssertGreaterThan(wide.contentSize.width, wide.bounds.width)
        UIView.performWithoutAnimation { wide.doubleTapped(UITapGestureRecognizer()) }
        XCTAssertEqual(wide.zoomScale, 1, accuracy: 0.01)
        let square = open(CGSize(width: 600, height: 680))
        XCTAssertEqual(square.zoomScale, 1)
        XCTAssertLessThanOrEqual(square.contentSize.width, square.bounds.width)
    }
    #endif
}
