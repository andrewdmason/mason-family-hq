import XCTest
@testable import Tuttles

/// Reading, the ISEE passages (Tuttles/Shared/Reading): the bank, and the
/// rules of doing a passage that can be checked without the screen.
@MainActor
final class ReadingTests: XCTestCase {
    func testEachLevelsPassagesAreShapedLikeItsTest() {
        for level in [VocabLevel.lower, .middle] {
            let passages = ReadingBank.passages(level)
            XCTAssertGreaterThanOrEqual(passages.count, 3, "\(level)")
            XCTAssertEqual(Set(passages.map(\.id)).count, passages.count, "ids repeat in \(level)")
            for passage in passages {
                // Lower Level asks five questions of a shorter passage, Middle six of a longer one.
                XCTAssertEqual(passage.questions.count, ReadingRules.questions(level), passage.id)
                XCTAssertTrue(ReadingRules.words(level).contains(passage.words), "\(passage.id) is \(passage.words) words")
                XCTAssertEqual(passage.questions.filter { $0.kind == .main }.count, 1, passage.id)
                XCTAssertEqual(Set(passage.questions.map(\.kind)).count, passage.questions.count, "\(passage.id) repeats a kind")
                XCTAssertEqual(Set(passage.questions.map(\.id)).count, passage.questions.count, passage.id)
                for question in passage.questions {
                    XCTAssertEqual(question.choices.count, 4, question.id)
                    XCTAssertTrue(question.choices.indices.contains(question.answer), question.id)
                    for (index, choice) in question.choices.enumerated() {
                        if index == question.answer {
                            XCTAssertNil(choice.trap, question.id)
                            XCTAssertNil(choice.why, question.id)
                        } else {
                            // Every wrong choice says what kind of wrong it is, and why.
                            XCTAssertNotNil(choice.trap, "\(question.id) choice \(index)")
                            XCTAssertFalse((choice.why ?? "").isEmpty, "\(question.id) choice \(index)")
                        }
                    }
                    // What settles it is quoted from the passage, word for word, and can be found there.
                    XCTAssertFalse(question.evidence.isEmpty, question.id)
                    XCTAssertEqual(passage.evidence(for: question).count, question.evidence.count, question.id)
                    XCTAssertFalse(question.why.isEmpty, question.id)
                    if question.kind == .vocab {
                        XCTAssertNotNil(passage.focus(for: question), question.id)
                    }
                }
            }
        }
        // Middle Level's six questions are one of each kind.
        for passage in ReadingBank.passages(.middle) {
            XCTAssertEqual(Set(passage.questions.map(\.kind)), Set(ReadingKind.allCases), passage.id)
        }
    }

    func testAPassagesChestIsGoldForEveryOneRightSilverForOneWrongAndBronzeOtherwise() {
        XCTAssertEqual(ReadingChest.earned(correct: 5, total: 5), .gold)
        XCTAssertEqual(ReadingChest.earned(correct: 4, total: 5), .silver)
        XCTAssertEqual(ReadingChest.earned(correct: 3, total: 5), .bronze)
        XCTAssertEqual(ReadingChest.earned(correct: 0, total: 5), .bronze)
        XCTAssertEqual(ReadingChest.earned(correct: 5, total: 6), .silver)
        XCTAssertEqual([ReadingChest.gold, .silver, .bronze].map(\.coins), [100, 50, 25])
        XCTAssertEqual([ReadingChest.gold, .silver, .bronze].map(\.gems), [1, 0, 0])
        XCTAssertEqual(ReadingPay.key("lb-063-1"), "reading:lb-063-1")
    }

    func testTheDaysThreeAreCountedAndTheirRunOfDays() {
        let store = ReadingStore.shared
        store.openEmpty()
        func result(_ id: String, daysAgo: Int, minutes: Int = 0) -> ReadingResult {
            ReadingResult(passage: id, level: .lower, picked: [], correct: 5, total: 5, ms: 1,
                          at: Date().addingTimeInterval(Double(-daysAgo * 86_400 + minutes * 60)))
        }
        let today = MathStore.day()
        for (index, back) in [1, 1, 1, 2, 2, 2].enumerated() { store.record(result("old\(index)", daysAgo: back)) }
        XCTAssertEqual(store.streak(today: today), 2, "today isn't done yet, so it counts back from yesterday")
        let first = result("a", daysAgo: 0, minutes: -3), second = result("b", daysAgo: 0, minutes: -2), third = result("c", daysAgo: 0, minutes: -1)
        [first, second, third].forEach(store.record)
        XCTAssertEqual(store.done(on: today).map(\.passage), ["a", "b", "c"])
        XCTAssertFalse(store.finishedTheDay(second))
        XCTAssertTrue(store.finishedTheDay(third))
        XCTAssertEqual(store.streak(today: today), 3)
        XCTAssertEqual(ReadingPay.dayKey("2026-11-30"), "readingday:2026-11-30")
        XCTAssertEqual(ReadingPay.dayCoins, 50)
    }

    func testPassagesDoneOnAnotherDeviceArentGivenOutAgain() throws {
        let store = ReadingStore.shared
        store.openEmpty()
        defer { store.openEmpty() }
        let passages = ReadingBank.passages(.middle)
        let here = try XCTUnwrap(ReadingAttempt.sample(passages[0], level: .middle, marked: true).result)
        store.record(here)
        func kept(_ id: String) -> ReadingStore.Kept {
            .init(passage: id, level: .middle, correct: 6, total: 6, ms: 1000, at: Date())
        }
        store.merge([kept(passages[0].id), kept(passages[1].id)])
        // The one done here keeps its choices.
        XCTAssertEqual(store.result(for: passages[0].id), here)
        XCTAssertTrue(here.canLookOver)
        XCTAssertEqual(store.result(for: passages[1].id)?.canLookOver, false)
        XCTAssertEqual(store.next(.middle)?.number, 3)
    }

    func testASlowConnectionIsOnlyWaitedForSoLong() async {
        let clock = ContinuousClock()
        let slow = await clock.measure {
            await ReadingStore.wait(atMost: .milliseconds(200)) { try? await Task.sleep(for: .seconds(5)) }
        }
        XCTAssertLessThan(slow, .seconds(2))
        // What comes back in time is there by the time it's done waiting.
        var came = false
        let quick = await clock.measure { await ReadingStore.wait(atMost: .seconds(5)) { came = true } }
        XCTAssertTrue(came)
        XCTAssertLessThan(quick, .seconds(2))
    }

    func testTimeAwayFromTheAppIsntCounted() throws {
        let passage = try XCTUnwrap(ReadingBank.passages(.lower).first)
        let attempt = ReadingAttempt(passage: passage, level: .lower, number: 1)
        let start = attempt.started
        attempt.leave(at: start.addingTimeInterval(60))
        attempt.comeBack(at: start.addingTimeInterval(3660))
        XCTAssertEqual(Double(attempt.elapsedMs(at: start.addingTimeInterval(3670))), 70_000, accuracy: 5)
    }

    func testTheNextQuestionStillToAnswer() throws {
        let passage = try XCTUnwrap(ReadingBank.passages(.lower).first)
        let attempt = ReadingAttempt(passage: passage, level: .lower, number: 1)
        attempt.pick(0)
        XCTAssertEqual(attempt.nextUnanswered, 1)
        attempt.go(to: 4)
        // Round to the start, past the one that's answered.
        XCTAssertEqual(attempt.nextUnanswered, 1)
        for index in 1..<4 { attempt.go(to: index); attempt.pick(0) }
        attempt.go(to: 4)
        XCTAssertNil(attempt.nextUnanswered)
        XCTAssertFalse(attempt.isComplete)
    }

    func testTheTestsPaceForAPassage() {
        XCTAssertEqual(ReadingRules.paceMs(.lower), 300_000)
        XCTAssertEqual(ReadingRules.paceMs(.middle), 350_000)
        XCTAssertEqual(ReadingRules.pace(ms: 312_000, level: .middle), "0:38 inside the test's pace")
        XCTAssertEqual(ReadingRules.pace(ms: 362_000, level: .lower), "1:02 over the test's pace")
    }

    func testNothingIsMarkedUntilEveryQuestionIsAnswered() throws {
        let passage = try XCTUnwrap(ReadingBank.passages(.middle).first)
        let attempt = ReadingAttempt(passage: passage, level: .middle, number: 1)

        // Any question can be opened without answering the one before.
        attempt.go(to: 4)
        XCTAssertEqual(attempt.current, 4)
        attempt.pick(passage.questions[4].answer)
        attempt.go(to: 0)
        attempt.pick(passage.questions[0].answer)
        XCTAssertEqual(attempt.answered, 2)
        XCTAssertNil(attempt.finish())
        XCTAssertFalse(attempt.isMarked)
        XCTAssertTrue(attempt.misses.isEmpty)

        // The rest answered, two of them wrong.
        for index in [1, 2, 3, 5] {
            attempt.go(to: index)
            let answer = passage.questions[index].answer
            attempt.pick(index == 2 || index == 5 ? (answer + 1) % 4 : answer)
        }
        let started = attempt.elapsedMs(at: Date())
        let result = try XCTUnwrap(attempt.finish(at: Date().addingTimeInterval(200)))
        XCTAssertEqual(result.correct, 4)
        XCTAssertEqual(result.total, 6)
        XCTAssertGreaterThanOrEqual(result.ms, started + 199_000)
        XCTAssertEqual(attempt.misses, [2, 5])
        // It opens on the first miss, and the clock has stopped.
        XCTAssertEqual(attempt.current, 2)
        XCTAssertEqual(attempt.elapsedMs(at: Date().addingTimeInterval(900)), result.ms)

        // Marked, nothing changes any more.
        attempt.pick(passage.questions[2].answer)
        attempt.toggleCross(0)
        attempt.highlight(0..<10)
        XCTAssertEqual(attempt.picked[2], result.picked[2])
        XCTAssertTrue(attempt.crossed[2].isEmpty)
        XCTAssertTrue(attempt.marks.isEmpty)

        // The misses are gone over one after the other.
        XCTAssertEqual(attempt.nextMiss, 5)
        attempt.markSeen(2)
        attempt.go(to: 5)
        XCTAssertNil(attempt.nextMiss)
    }

    func testChoicesCanBeChangedAndCrossedOff() throws {
        let passage = try XCTUnwrap(ReadingBank.passages(.lower).first)
        let attempt = ReadingAttempt(passage: passage, level: .lower, number: 1)
        attempt.pick(0)
        attempt.pick(2)
        XCTAssertEqual(attempt.picked[0], 2)
        // Picked again, it's put down.
        attempt.pick(2)
        XCTAssertNil(attempt.picked[0])

        attempt.toggleCross(1)
        attempt.toggleCross(3)
        XCTAssertEqual(attempt.crossed[0], [1, 3])
        // Crossing off the one picked puts it down; picking one crossed off brings it back.
        attempt.pick(0)
        attempt.toggleCross(0)
        XCTAssertNil(attempt.picked[0])
        attempt.pick(1)
        XCTAssertEqual(attempt.picked[0], 1)
        XCTAssertEqual(attempt.crossed[0], [0, 3])
        // Each question keeps its own.
        attempt.next()
        XCTAssertTrue(attempt.crossed[1].isEmpty)
        XCTAssertNil(attempt.picked[1])
    }

    func testTheHighlighterMarksWholeWords() throws {
        let text = "The quick brown fox.\nIt can't jump."
        // Dragged from the middle of "quick" to the middle of "brown".
        XCTAssertEqual(ReadingMarks.snapped(6..<12, in: text), 4..<15)
        // Space at either end is left out; an apostrophe is part of its word.
        XCTAssertEqual(ReadingMarks.snapped(9..<11, in: text), 10..<15)
        XCTAssertEqual(ReadingMarks.snapped(25..<26, in: text), 24..<29)
        XCTAssertNil(ReadingMarks.snapped(9..<10, in: text))
        // The full stop isn't taken with the word before it.
        XCTAssertEqual(ReadingMarks.snapped(17..<18, in: text), 16..<19)

        var marks = ReadingMarks.adding(4..<9, to: [])
        marks = ReadingMarks.adding(16..<19, to: marks)
        XCTAssertEqual(marks, [4..<9, 16..<19])
        // One that reaches both runs them together.
        marks = ReadingMarks.adding(8..<17, to: marks)
        XCTAssertEqual(marks, [4..<19])
        XCTAssertEqual(ReadingMarks.removing(at: 20, from: marks), marks)
        XCTAssertTrue(ReadingMarks.removing(at: 10, from: marks).isEmpty)

        let passage = try XCTUnwrap(ReadingBank.passages(.lower).first)
        let attempt = ReadingAttempt(passage: passage, level: .lower, number: 1)
        let proof = try XCTUnwrap(passage.evidence(for: passage.questions[1]).first)
        XCTAssertFalse(attempt.hadMarked(1))
        attempt.highlight((proof.lowerBound + 3)..<(proof.lowerBound + 9))
        XCTAssertTrue(attempt.hadMarked(1))
        XCTAssertFalse(attempt.erase(at: proof.upperBound + 40))
        XCTAssertTrue(attempt.erase(at: proof.lowerBound + 5))
        XCTAssertTrue(attempt.marks.isEmpty)
    }

    func testAPassageDoneOpensAgainToLookOver() throws {
        let passage = try XCTUnwrap(ReadingBank.passages(.middle).first)
        let first = ReadingAttempt.sample(passage, level: .middle, marked: true)
        let result = try XCTUnwrap(first.result)
        XCTAssertEqual(result.correct, 4)

        let store = ReadingStore.shared
        store.openEmpty()
        XCTAssertEqual(store.next(.middle)?.number, 1)
        store.record(result)
        XCTAssertEqual(store.next(.middle)?.number, 2)
        XCTAssertEqual(store.result(for: passage.id), result)

        let again = ReadingAttempt(passage: passage, level: .middle, number: 1, result: result)
        XCTAssertTrue(again.isMarked)
        XCTAssertEqual(again.misses, [1, 3])
        XCTAssertEqual(again.current, 1)
        XCTAssertEqual(again.marks, result.marks)
        // Already read once: nothing waits to be typed.
        XCTAssertNil(again.nextMiss)
        store.openEmpty()

        // What's kept reads back the same.
        let data = try JSONEncoder().encode(result)
        XCTAssertEqual(try JSONDecoder().decode(ReadingResult.self, from: data).marks, result.marks)
    }
}
