#if DEBUG
import AppKit
import SceneKit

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
        let run = Launch.value("render-run"), town = Launch.value("render-town")
        guard run != nil || town != nil else { return }
        NSApp.setActivationPolicy(.prohibited)
        let parts = (Launch.value("render-size") ?? "1440x900").split(separator: "x").compactMap { Double($0) }
        let size = parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1440, height: 900)
        let owner = UUID(uuidString: "00000000-0000-0000-0000-00000000d0e1")!
        MathStore.shared.open(for: owner, name: "Oscar", level: .lower)
        HouseStore.shared.open(for: owner, name: "Oscar")
        if let run { renderRun(to: run, size: size) }
        if let town { renderTown(to: town, size: size) }
        exit(0)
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
