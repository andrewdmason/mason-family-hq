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

    func testBreakablePropsRetainMaterialsAndCleanUp() {
        let world = SCNNode()
        let effects = BellWreckage()
        var rng = MathRNG(seed: 102)
        let variants = MathZone.all.flatMap { $0.low + $0.high + $0.full }
        var models = variants.map { $0(&rng) }
        models += [MathProps.problemLow(&rng), MathProps.problemFull(&rng), MathProps.problemHigh(&rng),
                   MathProps.bus()]
        for model in models {
            model.simdPosition = [1.7, 0, -73]
            world.addChildNode(model)
            let bus = model.name == "propsBus"
            effects.strike(model, at: [1.7, 0.84, -72.8], in: world, speed: 16.4, side: -1, bus: bus)
            let parts = world.childNodes.filter { $0 !== model }
            if !bus {
                // Trace a real fracture section back to its source material,
                // excluding the additional generic chips and floating pages.
                let sections = parts.filter { $0.name == nil && !$0.childNodes.isEmpty }
                XCTAssertGreaterThan(sections.count, 1, model.name ?? "group")
                for section in sections {
                    XCTAssertNotNil(section.childNodes.first?.geometry?.firstMaterial)
                }
            }
            let positions = parts.map(\.simdPosition)
            effects.update(0.19)
            XCTAssertNotEqual(positions, parts.map(\.simdPosition))
            for part in parts {
                XCTAssertTrue(simd_length(part.simdPosition).isFinite)
                XCTAssertGreaterThanOrEqual(part.simdPosition.y, 0)
            }
            effects.clear()
            XCTAssertEqual(world.childNodes, [model])
            model.removeFromParentNode()
        }
    }

    func testCrashStopsOnPauseAndRestoresRunner() throws {
        for reduced in [false, true] {
            var setup = MathGame.Setup(look: .plain, teacher: .plain)
            setup.seed = 23
            setup.startLevel = 2
            setup.reduceMotion = reduced
            setup.god = false
            setup.auto = false
            let game = MathGame(setup: setup, audio: .shared)
            let renderer = SCNRenderer(device: nil, options: nil)
            var time = 1.0
            func tick(_ frames: Int) {
                for _ in 0..<frames {
                    time += 1.0 / 60
                    game.renderer(renderer, updateAtTime: time)
                }
            }
            let root = game.scene.rootNode
            game.start()
            for _ in 0..<2400 {
                tick(1)
                if game.phase == .caught { break }
            }
            XCTAssertEqual(game.phase, .caught)
            tick(25)
            let loose = root.childNode(withName: "radiograph.flight", recursively: true)
            XCTAssertEqual(loose?.childNodes.count ?? 0, reduced ? 0 : 2)
            let dust = try XCTUnwrap(root.childNode(withName: "impact.dust", recursively: true))
            let p = loose?.simdPosition
            let eye = game.cameraNode.simdPosition
            game.hold(true)
            tick(100)
            XCTAssertEqual(game.phase, .caught)
            XCTAssertEqual(eye, game.cameraNode.simdPosition)
            XCTAssertEqual(p, loose?.simdPosition)
            game.hold(false)
            tick(65)
            XCTAssertEqual(game.phase, .question)
            XCTAssertNil(root.childNode(withName: "radiograph.flight", recursively: true))
            XCTAssertEqual(game.cameraNode.camera?.exposureOffset, 0)
            XCTAssertEqual(game.cameraNode.camera?.vignettingIntensity ?? 0, 0.36, accuracy: 0.001)
            game.answer(correct: true)
            tick(1)
            XCTAssertEqual(game.phase, .running)
            XCTAssertNil(dust.parent)
        }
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
