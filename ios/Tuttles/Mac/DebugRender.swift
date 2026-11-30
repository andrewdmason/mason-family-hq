#if DEBUG
import AppKit
import SceneKit
import SwiftUI

/// For checking how the games look at a Mac window's shape with someone at
/// the Mac: `--render-run=<file.png>` (Math's run, a few seconds in) or
/// `--render-town=<file.png>` (the street, opened on their own house), with
/// `--render-size=<w>x<h>` (1440x900 by default) and `--render-at=<seconds>`
/// (how far into the run, 3 by default). The scene is drawn straight into the
/// picture: no window opens, nothing comes to the front, no sound plays, and
/// it quits. Played as the demo's kid, on a house of its own. Debug builds only.
@MainActor
enum DebugRender {
    /// True if it was asked for (and the app then quits).
    static func start() {
        let run = Launch.value("render-run"), town = Launch.value("render-town"), walk = Launch.value("render-walk")
        let reading = Launch.value("render-reading")
        guard run != nil || town != nil || walk != nil || reading != nil else { return }
        NSApp.setActivationPolicy(.prohibited)
        let parts = (Launch.value("render-size") ?? "1440x900").split(separator: "x").compactMap { Double($0) }
        let size = parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1440, height: 900)
        let owner = UUID(uuidString: "00000000-0000-0000-0000-00000000d0e1")!
        MathStore.shared.open(for: owner, name: "Oscar", level: .lower)
        HouseStore.shared.open(for: owner, name: "Oscar")
        if let reading { renderReading(to: reading, size: size) }
        if let run { renderRun(to: run, size: size) }
        if let town { renderTown(to: town, size: size) }
        if let walk { renderWalk(to: walk, size: size) }
        exit(0)
    }

    /// `--render-reading=<file.png>`: a Reading passage part done, or with `--reading-review` marked and
    /// open on a miss; `--reading-lower` for the Lower Level's, `--render-question=<n>` to open another
    /// question, `--dark` in the dark. Drawn without a window, so plain sheets stand in for the glass
    /// and the passage is plain text rather than the text view, cut off at the bottom instead of scrolling.
    private static func renderReading(to path: String, size: CGSize) {
        let level: VocabLevel = CommandLine.arguments.contains("--reading-lower") ? .lower : .middle
        guard let passage = ReadingBank.passages(level).first else { exit(1) }
        let attempt = ReadingAttempt.sample(passage, level: level, marked: CommandLine.arguments.contains("--reading-review"))
        // (As read already: a lesson being typed has nothing in it at the first moment, which is all a picture sees.)
        attempt.misses.forEach { attempt.markSeen($0) }
        if let question = Launch.value("render-question").flatMap(Int.init) { attempt.go(to: question - 1) }
        let dark = CommandLine.arguments.contains("--dark")
        let view = ReadingSessionView(attempt: attempt, plain: true, close: {})
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-walk=<file.png>`: the town with someone walking about it, as the demo has it (a brother's
    /// house, things left at the door, a pond part paid for). `--render-place=<x>,<z>` puts them down there;
    /// `--render-go=<across>,<up>,<seconds>;…` holds the keys that way for that long, one after another;
    /// `--render-use=<n>` then uses whatever's in reach that many times; `--render-far=<metres>` and
    /// `--render-quarters=<n>` say where it's looked at from; `--render-hour=<h>` the time of day;
    /// `--render-fill=<n>` builds every room; `--render-parent` plays Dad; `--render-pond` has the pond paid for. What they could reach and what was
    /// said is printed, on lines starting WALK.
    private static func renderWalk(to path: String, size: CGSize) {
        func numbers(_ name: String) -> [[Float]] {
            (Launch.value(name) ?? "").split(separator: ";").map { $0.split(separator: ",").compactMap { Float($0) } }
        }
        let stage = HouseStage()
        let house = HouseStore.shared
        let me = owner()
        var theirs = HouseState()
        theirs.rooms = ["bedroom", "living", "kitchen"]
        theirs.settle()
        theirs.garden = ["bed.0": HousePlant(kind: "tulip", planted: "2020-01-01", watered: ["2020-01-02"]), "bed.2": HousePlant(kind: "carrot", planted: MathStore.day())]
        let brother = HouseNeighbour(kid: "brother", name: "Sebastian", me: false, state: theirs, look: .sebastian)
        house.demo(coins: 5000, gems: 40, fill: Launch.value("render-fill").flatMap(Int.init), street: [brother], town: HouseWalkabout.demoTown(me: me, brother: "brother"))
        if CommandLine.arguments.contains("--render-pond") {
            for project in HouseProjects.all { house.post("chip", data: .init(project: project.id, coins: project.cost)) }
            _ = house.perform(.tool("rod", coins: 0))
            _ = house.perform(.tool("net", coins: 0))
        }
        stage.setAspect(Float(size.width / size.height))
        stage.setSky(.at(hour: Launch.value("render-hour").flatMap(Double.init) ?? 15, dayOfYear: 172))
        stage.setDecorating(true)
        let walkabout = HouseWalkabout(stage: stage)
        let grown = CommandLine.arguments.contains("--render-parent")
        walkabout.begin(playing: true, grown: grown)
        walkabout.vocabDone = true
        walkabout.mathDone = true
        walkabout.words = [.init(word: "abundant", meaning: "More than enough.", example: "The garden had an abundant crop of tomatoes"),
                           .init(word: "candid", meaning: "honest and direct", example: nil)]
        var shown = [walkabout.parentsShown(), HouseShown(kid: "brother", name: "Sebastian", mine: false, state: theirs, look: .sebastian)]
        if !grown { shown.append(HouseShown(kid: me, name: house.name, mine: true, state: house.state, look: MathStore.shared.look)) }
        stage.show(shown)
        stage.fly(to: .house(walkabout.home), animated: false)
        // `--render-odd=<scene>` has one of the odd things going on; `--render-quiet` leaves the town empty of people and cars.
        if let odd = Launch.value("render-odd") { walkabout.forcedScene = HouseBustle.Scene(rawValue: odd) }
        if !CommandLine.arguments.contains("--render-quiet") { stage.bustle.start() }
        walkabout.refresh()
        guard let device = MTLCreateSystemDefaultDevice() else { exit(2) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.cameraNode
        renderer.delegate = stage
        var frame = 0
        let start = CACurrentMediaTime()
        func run(_ seconds: Float) {
            for _ in 0..<max(1, Int(seconds * 60)) {
                renderer.update(atTime: start + Double(frame) / 60)
                RunLoop.main.run(until: Date().addingTimeInterval(0.0005))
                frame += 1
            }
        }
        run(0.5)
        if let at = numbers("render-place").first, at.count == 2 { stage.warp(to: SIMD2(at[0], at[1])) }
        // `--render-near=<id>`: put down beside the first thing to use whose id starts that way ("talk:", "sign:pond").
        if let near = Launch.value("render-near") {
            if let target = stage.usable.first(where: { $0.id.hasPrefix(near) }) {
                stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.7, 0.7))
            } else {
                print("WALK nothing to use called \(near): \(Set(stage.usable.map { String($0.id.prefix(while: { $0 != ":" })) }).sorted())")
            }
        }
        for leg in numbers("render-go") where leg.count == 3 {
            stage.steer(SIMD2(leg[0], leg[1]), running: CommandLine.arguments.contains("--render-run-keys"))
            run(leg[2])
            stage.steer(.zero)
            run(0.2)
            walkabout.refresh()
            run(0.1)
            if let w = stage.whereabouts { print(String(format: "WALK leg at=%.2f,%.2f,%.2f house=%@ floor=%d", w.at.x, w.at.y, w.at.z, w.house ?? "-", w.floor)) }
        }
        let uses = Launch.value("render-use").flatMap(Int.init) ?? 0
        for _ in 0..<uses {
            walkabout.refresh()
            run(0.2)
            print("WALK use=\(walkabout.prompt?.label ?? "-")")
            walkabout.said = nil
            walkabout.use()
            run(1.2)
            if let said = walkabout.said { print("WALK said=\(said.who): \(said.text) [\(said.footnote ?? "")]") }
            if let toast = walkabout.toast { print("WALK toast=\(toast)") }
            if let sheet = walkabout.sheet { print("WALK sheet=\(sheet.id)"); walkabout.sheet = nil }
        }
        if let far = Launch.value("render-far").flatMap(Float.init) { stage.pinch(by: CGFloat(stage.looking.distance / far)) }
        if let q = Launch.value("render-quarters").flatMap(Int.init) { for _ in 0..<q { stage.turn(1) } }
        walkabout.refresh()
        run(1.0)
        if let w = stage.whereabouts {
            print(String(format: "WALK at=%.2f,%.2f,%.2f house=%@ floor=%d doing=%@", w.at.x, w.at.y, w.at.z, w.house ?? "-", w.floor, "\(w.doing)"))
        }
        print("WALK prompt=\(walkabout.prompt?.label ?? "-") purse=\(house.coins),\(house.gems)")
        let image = renderer.snapshot(atTime: start + Double(frame) / 60, with: size, antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    private static func renderRun(to path: String, size: CGSize) {
        let session = MathSession()
        session.start()
        let game = session.game
        let at = Launch.value("render-at").flatMap(Double.init) ?? 3
        draw(game.scene, camera: game.cameraNode, delegate: game, size: size, steps: Int(at * 60), to: path)
    }

    private static func renderTown(to path: String, size: CGSize) {
        let stage = HouseStage()
        let house = HouseStore.shared
        stage.setAspect(Float(size.width / size.height))
        stage.setSky(.at(hour: 15, dayOfYear: 172))
        stage.setDecorating(true)
        let me = owner()
        stage.show([HouseShown(kid: me, name: house.name, mine: true, state: house.state, look: MathStore.shared.look)], staged: true)
        stage.fly(to: .house(me), animated: false)
        draw(stage.scene, camera: stage.cameraNode, delegate: stage, size: size, steps: 90, to: path)
    }

    private static func owner() -> String { HouseStore.shared.owner?.uuidString.lowercased() ?? "me" }

    private static func draw(_ scene: SCNScene, camera: SCNNode, delegate: SCNSceneRendererDelegate, size: CGSize, steps: Int, to path: String) {
        guard let device = MTLCreateSystemDefaultDevice() else { exit(2) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        renderer.delegate = delegate
        // Frames a sixtieth of a second apart, as the screen has them, for the game to move on by.
        let start = CACurrentMediaTime()
        for i in 0..<max(1, steps) {
            renderer.update(atTime: start + Double(i) / 60)
            RunLoop.main.run(until: Date().addingTimeInterval(0.001))
        }
        let image = renderer.snapshot(atTime: start + Double(steps) / 60, with: size, antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
#endif
