import XCTest
#if os(macOS)
@testable import TuttlesMac
#else
@testable import Tuttles
#endif

/// Beat Einstein: every formula that can be built, and the rules of the game.
@MainActor
final class EinsteinTests: XCTestCase {
    private let levels: [VocabLevel] = [.lower, .middle]

    func testEveryBuildHoldsUp() {
        XCTAssertEqual(Set(FormulaBuild.all.map(\.id)).count, FormulaBuild.all.count)
        for build in FormulaBuild.all {
            XCTAssertNotNil(FormulaSheet.formula(build.id), build.id)
            XCTAssertEqual(build.board.map(\.slots).reduce(0, +), build.pieces.count, build.id)
            XCTAssertEqual(build.wrong(build.pieces), [], build.id)
            for other in build.also { XCTAssertEqual(build.wrong(other), [], build.id) }
            // A decoy that's the same as a piece would be a right answer marked wrong, unless every slot for it is taken.
            for i in build.pieces.indices {
                for decoy in build.decoys where !build.pieces.contains(decoy) {
                    var filled = build.pieces
                    filled[i] = decoy
                    XCTAssertEqual(build.wrong(filled), [i], "\(build.id) \(decoy)")
                }
            }
            for latex in build.tray + build.board.flatMap(ink) {
                XCTAssertNotNil(MathRendering.render(latex, fontSize: 20, color: .black, display: true), "\(build.id): \(latex)")
            }
        }
        for level in levels { XCTAssertGreaterThan(FormulaBuild.builds(level).count, 18) }
    }

    private func ink(_ part: FormulaBuild.Part) -> [String] {
        switch part {
        case .ink(let latex): [latex]
        case .slot, .power: []
        case .over(let top, let bottom): (top + bottom).flatMap(ink)
        }
    }

    func testEitherWayRound() {
        let triangle = FormulaBuild.build("triangle-area")!, half = triangle.pieces[0]
        XCTAssertEqual(triangle.wrong(["h", half, "b"]), [])
        XCTAssertEqual(triangle.wrong(["h", "2", "b"]), [1])
        let trapezoid = FormulaBuild.build("trapezoid-area")!
        XCTAssertEqual(trapezoid.wrong(["h", "b_2", "b_1", half]), [])
        XCTAssertEqual(trapezoid.wrong(["h", half, "b_1", "b_2"]), [1, 3])
        let slope = FormulaBuild.build("slope")!
        XCTAssertEqual(slope.wrong(["y_1", "y_2", "x_1", "x_2"]), [])
        XCTAssertFalse(slope.wrong(["y_1", "y_2", "x_2", "x_1"]).isEmpty)
        XCTAssertFalse(slope.wrong(["x_2", "x_1", "y_2", "y_1"]).isEmpty)
    }

    func testTheNames() {
        for level in levels {
            for build in FormulaBuild.builds(level) {
                for seed in 0..<20 {
                    var dice = Dice(seed: UInt64(seed))
                    let names = build.names(level, using: &dice)
                    XCTAssertEqual(Set(names).count, 4, build.id)
                    XCTAssertTrue(names.contains(build.id))
                    XCTAssertTrue(names.allSatisfy { FormulaSheet.formula($0)?.levels.contains(level) == true })
                }
            }
        }
    }

    /// Put the right pieces where they go.
    private func build(_ game: inout EinsteinGame) -> [EinsteinGame.Event] {
        var events: [EinsteinGame.Event] = []
        while game.outcome == nil, let p = game.problem, let slot = p.filled.firstIndex(of: nil) {
            let piece = p.tray.indices.first { p.tray[$0] == p.build.pieces[slot] && !p.filled.contains($0) }!
            events += game.place(piece)
        }
        return events
    }

    func testBeatingHim() {
        for level in levels {
            var game = EinsteinGame(level: level), dice = Dice(seed: 3), seen: Set<String> = []
            for n in 1...60 {
                game.next(known: [:], using: &dice)
                let p = game.problem!
                XCTAssertFalse(p.prompt.isEmpty)
                XCTAssertTrue(game.place(0).isEmpty, "not before the formula's picked")
                XCTAssertEqual(game.pick(p.build.id), [.picked])
                let events = build(&game)
                XCTAssertEqual(game.outcome, .beaten, p.build.id)
                XCTAssertEqual(events.contains(.levelUp(game.stage)), n % EinsteinGame.levelSize == 0)
                seen.insert(p.build.id)
            }
            XCTAssertEqual(game.beaten, 60)
            XCTAssertEqual(game.stage, 13)
            XCTAssertGreaterThan(seen.count, 15)
        }
    }

    func testHeSolvesThree() {
        var game = EinsteinGame(level: .middle), dice = Dice(seed: 1)
        for n in 1...3 {
            game.next(known: [:], using: &dice)
            XCTAssertFalse(game.isOver)
            var events: [EinsteinGame.Event] = [], seconds = 0.0
            while events.isEmpty { events = game.step(0.1); seconds += 0.1 }
            XCTAssertEqual(events, [.einstein])
            XCTAssertEqual(seconds, game.problem!.fall, accuracy: 0.3)
            XCTAssertEqual(game.lost.count, n)
            XCTAssertTrue(game.step(1).isEmpty, "it waits while they look at the formula")
        }
        game.next(known: [:], using: &dice)
        XCTAssertTrue(game.isOver)
    }

    /// Trying every name, or every piece, hands him the problem.
    func testGuessingDoesNotPay() {
        var game = EinsteinGame(level: .middle), dice = Dice(seed: 2)
        game.next(known: [:], using: &dice)
        let p = game.problem!
        for name in p.names where name != p.build.id { XCTAssertEqual(game.pick(name), [.wrongPick]) }
        XCTAssertEqual(game.problem!.y, 3 * EinsteinGame.penalty, accuracy: 0.001)
        XCTAssertEqual(game.pick(p.build.id), [.picked])
        let decoy = p.tray.indices.first { !p.build.pieces.contains(p.tray[$0]) }
        if let decoy {
            var events = game.place(decoy)
            while events.isEmpty {
                let now = game.problem!
                events = game.place(now.tray.indices.first { !now.filled.contains($0) }!)
            }
            XCTAssertEqual(events.first, .wrongBuild)
            XCTAssertTrue(game.problem!.filled.contains(nil), "the wrong ones come back off")
        }
    }

    /// One he solved is back soon, and the ones they don't know come up more.
    func testWhatComesUp() {
        var game = EinsteinGame(level: .middle), dice = Dice(seed: 4)
        game.next(known: [:], using: &dice)
        let first = game.problem!.build.id
        while game.outcome == nil { _ = game.step(1) }
        var after: [String] = []
        for _ in 0..<4 {
            game.next(known: [:], using: &dice)
            after.append(game.problem!.build.id)
            _ = game.pick(after.last!)
            _ = build(&game)
        }
        XCTAssertEqual(after.firstIndex(of: first), EinsteinGame.backAfter)

        var missed = FormulaKnown()
        missed.answered(firstTry: false, on: "2026-12-24")
        var mastered = missed
        mastered.right = 3
        let known = Dictionary(uniqueKeysWithValues: FormulaSheet.all.map { ($0.id, $0.id == "slope" ? missed : mastered) })
        var slopes = 0
        for seed in 0..<400 {
            var dice = Dice(seed: UInt64(seed)), game = EinsteinGame(level: .middle)
            game.next(known: known, using: &dice)
            if game.problem?.build.id == "slope" { slopes += 1 }
        }
        XCTAssertGreaterThan(slopes, 400 / FormulaBuild.builds(.middle).count * 3)
    }

    /// The best is kept, and the game leaves the day's formulas alone.
    func testTheBest() {
        let store = FormulasStore()
        store.openEmpty(level: .middle)
        let before = store.today(.middle)
        store.finishEinstein(points: 120)
        store.finishEinstein(points: 80)
        XCTAssertEqual(store.einsteinBest, 120)
        XCTAssertEqual(store.today(.middle), before)
        XCTAssertTrue(store.known.isEmpty)
    }
}
