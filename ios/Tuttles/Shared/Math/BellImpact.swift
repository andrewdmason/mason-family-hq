import SceneKit
import simd

/// One short, reversible crash on the renderer's clock. A hit freezes briefly,
/// runs in slow motion through the fracture, then returns to real time. All
/// scene movement, including the debris, stops on pause.
final class BellImpact {
    static let duration: Float = 1.42
    static let landing: Float = 0.65
    private let xray: BellRadiograph?
    private let wreckage = BellWreckage()
    private let dust = BellImpactDust()
    private let still: Bool
    private var low = false
    private(set) var side: Float = 1
    private var force: Float = 0
    private var viewStart = SIMD3<Float>.zero
    private var focusStart = SIMD3<Float>.zero
    private var fovStart: Float = 66
    private var pelvis = SIMD3<Float>.zero

    init(runner: MathCharacter, reduceMotion: Bool) {
        still = reduceMotion
        xray = reduceMotion ? nil : runner.makeRadiograph()
    }

    /// GPU upload alone leaves Metal compiling several shadow and alpha
    /// pipelines on first impact. Draw the materials once at thumbnail size,
    /// with the actual scene lights, before the game clock starts.
    func prepare(in view: SCNView, scene: SCNScene, camera: SCNNode, world: SCNNode) {
        let samples = SCNNode()
        world.addChildNode(samples)
        defer { samples.removeFromParentNode() }
        xray?.prepare(under: samples)
        // Together these cover glass, coated metal, two-sided pages and
        // fabric. Sample the same shared buffers used during play.
        let props = SCNNode()
        props.add(BellMesh.node("propsBags"), -0.7, 0, 0)
        props.add(BellMesh.node("propsVending"), 0.7, 0, 0)
        samples.addChildNode(props)
        let debris = BellWreckage()
        debris.strike(props, at: [0, 0.6, 0], in: samples, speed: 12, side: 1, bus: false)
        props.removeFromParentNode()
        debris.chipFloor(at: .zero, in: samples)
        let chalk = BellImpactDust()
        chalk.strike([0, 0.4, 0], in: samples, sparks: !still, reduced: still)
        chalk.advance(0.73, step: 0.45, landing: .zero)
        let renderer = SCNRenderer(device: view.device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        _ = renderer.snapshot(atTime: 0, with: CGSize(width: 40, height: 80),
                              antialiasingMode: view.antialiasingMode)
    }

    static func physicalTime(_ t: Float) -> Float {
        max(0, t - 0.04) * 0.36 + max(0, t - 0.40) * 0.64
    }

    private func smooth(_ t: Float, _ a: Float, _ b: Float) -> Float {
        let f = min(1, max(0, (t - a) / (b - a)))
        return f * f * (3 - 2 * f)
    }

    func start(obstacle: SCNNode, in world: SCNNode, camera: SCNNode, contact: SIMD3<Float>,
               speed: Float, low: Bool, bus: Bool, side: Float, audio: MathAudio) {
        self.low = low
        self.side = side
        force = min(1, max(0, (speed - 10) / 13))
        viewStart = camera.simdPosition
        focusStart = viewStart + camera.simdWorldFront * 4.7
        fovStart = Float(camera.camera?.fieldOfView ?? 66)
        let sound: String
        switch obstacle.name {
        case "propsVending", "propsBus": sound = "break-glass"
        case "propsCart", "propsLocker", "propsFridge", "propsFiling", "propsBallRack",
             "propsHurdle", "propsMilk", "propsStand", "propsNet": sound = "break-metal"
        default: sound = "break-wood"
        }
        audio.play(sound)
        xray?.begin(low: low, side: side, speed: speed)
        wreckage.strike(obstacle, at: contact, in: world, speed: speed, side: side, bus: bus)
        dust.strike(contact, in: world, sparks: sound != "break-wood", reduced: still)
    }

    /// The runner is articulated about the hips. A shin impact arrests the
    /// feet first, a shoulder impact throws the chest back. Don't add the
    /// screen-space kick to the game's authoritative distance or lane.
    func pose(_ t: Float, dt: Float, runner: MathCharacter, in world: SCNNode) {
        let step = Self.physicalTime(t)
        let delta = step - Self.physicalTime(t - dt)
        wreckage.update(delta)
        let u = min(1, step / Self.physicalTime(Self.landing))
        let recover = smooth(t, 0.84, 1.23)
        let arc = 4 * u * (1 - u)
        let bounce = max(0, t - Self.landing)
        let lift = max(0, bounce * (1.92 - 8.6 * bounce))
        let swing = smooth(t, 0.04, 0.65)
        let feet = runner.node.simdPosition
        let slide = side * (0.27 + 0.23 * force) * swing * (1 - recover)
        let height = 0.627 - 0.44 * u + arc * (low ? 0.61 : 0.42) + lift
        pelvis = feet + SIMD3(slide, height, 0)
        let fall = 1 - recover
        if !still {
            let figure = runner.figure
            // The sitting clip already lowers the pelvis by 0.224 model units.
            figure.pivot = SCNMatrix4MakeTranslation(0, 0.502, 0)
            figure.simdPosition = SIMD3(slide, height + 0.44 * recover, 0)
            let travel: Float = low ? -1.5 * .pi : .pi / 2
            let pitch = travel * (0.53 * u + 0.47 * swing) - lift * 2.3 - recover * (.pi / 2)
            let yaw = side * (-0.52 * arc + 1.24 * swing) * fall
            let bank = side * arc * (low ? -0.42 : 0.53)
            figure.simdOrientation = simd_quatf(angle: yaw, axis: [0,1,0])
                * simd_quatf(angle: bank, axis: [0,0,1])
                * simd_quatf(angle: pitch, axis: [1,0,0])
                * simd_quatf(angle: .pi, axis: [0,1,0])
            xray?.tumble(time: t, flight: u, recover: recover, low: low, world: world)
        }
        if t >= Self.landing, t - dt < Self.landing, !still {
            wreckage.chipFloor(at: pelvis, in: world)
        }
        dust.advance(t, step: step, landing: pelvis)
    }

    func camera(_ node: SCNNode, time t: Float, at feet: SIMD3<Float>) {
        guard !still, let lens = node.camera else { return }
        let plunge = smooth(t, 0.01, 0.34)
        let exit = smooth(t, 0.84, Self.duration)
        let roll = smooth(t, 0.1, 0.76)
        let kick = sin(t * 59) * exp(-t * 12)
        let after = max(0, t - Self.landing)
        let slam = sin(after * 49) * exp(-after * 11)
        let stress = smooth(t, 0.05, 0.19) * (1 - smooth(t, 0.76, 1.04))
        let track = feet + SIMD3(side * (0.6 + 0.63 * roll), 1.22 + 0.68 * roll, 2.91 - 0.68 * roll)
        let target = pelvis + SIMD3(0, 0.07 + 0.13 * roll, 0)
        var eye = simd_mix(viewStart, track, SIMD3(repeating: plunge))
        var look = simd_mix(focusStart, target, SIMD3(repeating: plunge))
        eye += SIMD3(side * 0.12 * kick, 0.17 * kick - 0.12 * slam, 0.08 * kick)
        eye = simd_mix(eye, feet + SIMD3(side * 3.2, 4.2, 5.5), SIMD3(repeating: exit))
        look = simd_mix(look, feet + SIMD3(0, -2.2, -1.5), SIMD3(repeating: exit))
        node.simdPosition = eye
        node.simdLook(at: look, up: [0,1,0], localFront: [0,0,-1])
        let cant = side * (0.065 * kick + 0.035 * slam - 0.098 * stress)
        node.simdOrientation *= simd_quatf(angle: cant, axis: [0,0,1])
        lens.fieldOfView = CGFloat(fovStart + (53 - fovStart) * plunge + 9 * exit + 4 * kick)
        lens.exposureOffset = CGFloat(-0.66 * stress)
        lens.vignettingIntensity = CGFloat(0.36 + 0.17 * stress)
        lens.bloomIntensity = CGFloat(0.28 + 0.61 * stress)
    }

    func settle(camera: SCNNode) {
        xray?.reset()
        camera.camera?.exposureOffset = 0
        camera.camera?.vignettingIntensity = 0.36
        camera.camera?.bloomIntensity = 0.28
    }

    func settleDebris(_ dt: Float) { wreckage.update(dt) }

    func clear() {
        wreckage.clear()
        dust.clear()
    }
}
