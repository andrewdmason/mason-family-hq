import SceneKit
import XCTest
@testable import Tuttles

@MainActor
final class BellRunnerTests: XCTestCase {
    func testArtworkAndNegativeStartingTile() throws {
        let assets = MathAssets.folder.appending(path: "bell")
        let files = try FileManager.default.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)
        let models = files.filter { $0.pathExtension == "bell" }
        XCTAssertGreaterThan(models.count, 50)
        for url in models {
            let name = url.deletingPathExtension().lastPathComponent
            let model = BellMesh.node(name)
            XCTAssertFalse(model.childNodes.isEmpty, name)
            for part in model.childNodes {
                let geometry = try XCTUnwrap(part.geometry)
                XCTAssertNotNil(geometry.firstMaterial, name)
                XCTAssertEqual(geometry.sources(for: .normal).count, 1, name)
                XCTAssertEqual(geometry.sources(for: .texcoord).count, 1, name)
            }
        }
        for zone in MathZone.all.indices {
            var rng = MathRNG(seed: 149)
            let tile = MathTile(index: -1, zone: zone, variant: 0)
            MathZone.all[zone].live(tile, &rng)
            for person in tile.people { person.update(1 / 60) }
        }
    }

    func testHallwayPlaneRetracesFlight() throws {
        let world = SCNNode()
        let effects = BellAtmosphere(world: world)
        let plane = try XCTUnwrap(world.childNode(withName: "propsPlane", recursively: true))
        func sample(_ distance: Float) -> SIMD3<Float> {
            effects.update(d: distance, x: 0, y: 0, ground: 0, teacher: .zero, danger: 0, running: true)
            return plane.simdPosition
        }
        effects.enter(0, at: 0)
        _ = sample(0)
        XCTAssertTrue(plane.isHidden)
        let early = sample(13)
        let late = sample(28)
        XCTAssertFalse(plane.isHidden)
        XCTAssertLessThan(early.x, late.x)
        _ = sample(50)
        XCTAssertTrue(plane.isHidden)
        effects.enter(5, at: 0)
        XCTAssertLessThan(simd_distance(sample(13), late), 0.001)
        XCTAssertLessThan(simd_distance(sample(28), early), 0.001)
    }

    func testRealCatchEscapeAndMiss() {
        // Advance the actual collision simulation, with no autopilot or immunity.
        var setup = MathGame.Setup(look: .plain, teacher: .plain)
        setup.seed = 157
        setup.god = false
        setup.auto = false
        let game = MathGame(setup: setup, audio: .shared)
        let renderer = SCNRenderer(device: nil, options: nil)
        var time = 1.0
        func tick() {
            time += 1.0 / 60
            game.renderer(renderer, updateAtTime: time)
        }
        func waitForQuestion() {
            for _ in 0..<2400 {
                tick()
                if game.phase == .question { return }
            }
            XCTFail("No catch in 40 seconds of unattended running")
        }
        game.start()
        waitForQuestion()
        game.answer(correct: true)
        tick()
        XCTAssertEqual(game.phase, .running)
        waitForQuestion()
        game.answer(correct: false)
        tick()
        XCTAssertEqual(game.phase, .over)
    }
}
