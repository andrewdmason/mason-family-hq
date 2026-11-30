import SceneKit

// The Huzz House's own people, as they stand about it: Nana in her chair's
// corner of the porch, and each of the girls wherever she is at this time of
// day (HuzzHouse.spot): by the water, at the net, at her easel, at the end
// of the pier. Each turns to whoever's playing when they come near and
// gives a wave, and has her name over her when they're close enough to want
// to know it. One who's moved to Avalon isn't here: she's at home there, one
// of that house's own (HouseShown.partner).
//
// Like the town's other comings and goings (HouseBustle.swift) everybody's
// made once, when the town comes on screen (`start`), and from then on only
// the renderer's thread moves, shows or hides them (`step`): who should be
// where is left for it under the lock (`set`).

final class HuzzCast {
    let node = SCNNode()

    private final class Figure {
        let id: String
        let figure: MathCharacter
        let holder = SCNNode()
        let sign: SCNNode
        /// Where she should be, if she's out.
        var spot: HuzzHouse.Spot?
        var yaw: Float = 0
        /// In the scene: put there by the renderer's thread, the first time she's out.
        var staged = false
        var near = false
        var waving: Float = 0

        init(id: String, name: String, look: MathLook, height: Float) {
            self.id = id
            figure = MathCharacter(look: look, height: height)
            figure.play("idle")
            HouseLook.physical(figure.node)
            // (A figure faces away as it's made: turned, so that turning its holder to 0 faces it south.)
            figure.node.simdEulerAngles.y = .pi
            holder.addChildNode(figure.node)
            holder.name = "huzz:\(id)"
            sign = HouseProps.sign([name])
            sign.enumerateHierarchy { n, _ in n.geometry?.materials.forEach { $0.lightingModel = .constant } }
            sign.simdScale = SIMD3(repeating: 0.34)
            sign.simdPosition = SIMD3(0, height + 0.5, 0)
            sign.castsShadow = false
            holder.addChildNode(sign)
        }
    }

    private let lock = NSLock()
    private var figures: [Figure] = []
    private var started = false
    /// Who's out, and where: left here by whoever knows (`set`), taken up by the renderer's thread.
    private var wanted: [String: HuzzHouse.Spot] = [:]
    private var cheered: [String] = []

    init() {
        node.name = "huzz"
    }

    /// Everybody's made, out of sight. Once: asked again, it does nothing.
    func start() {
        lock.lock()
        let was = started
        started = true
        lock.unlock()
        guard !was else { return }
        var made: [Figure] = [Figure(id: "nana", name: "Nana Huzz", look: HuzzHouse.nanaLook, height: HuzzHouse.nanaTall)]
        for girl in HuzzHouse.girls { made.append(Figure(id: girl.id, name: girl.name, look: girl.look, height: girl.tall)) }
        // (None's in the scene yet. The renderer's thread puts each in, where she stands, the first time she's out; and
        // from then on it alone moves, shows and hides her. Anything said of a figure from here once it's in the scene
        // can land after what the renderer's said, and leave her out of sight for good.)
        lock.lock()
        figures = made
        lock.unlock()
    }

    /// Who's out and where, as it now stands. Anybody not named has gone in (or lives somewhere else).
    func set(_ places: [String: HuzzHouse.Spot]) {
        lock.lock()
        wanted = places
        lock.unlock()
    }

    /// Where one of them is standing just now, if she's out.
    func place(of id: String) -> HuzzHouse.Spot? {
        lock.lock(); defer { lock.unlock() }
        return wanted[id]
    }

    /// Something's gone well: she hops, and hearts go up from her.
    func delight(_ id: String) {
        lock.lock()
        cheered.append(id)
        lock.unlock()
    }

    /// A moment of their day, on the renderer's thread.
    func step(_ dt: Float, player: SIMD3<Float>?) {
        lock.lock()
        let all = figures, places = wanted, cheers = cheered
        cheered = []
        lock.unlock()
        for who in all {
            guard let spot = places[who.id] else {
                if who.staged { who.holder.isHidden = true }
                who.spot = nil
                continue
            }
            if who.spot != spot {
                who.spot = spot
                who.yaw = spot.yaw
            }
            who.holder.simdPosition = SIMD3(spot.at.x, spot.high, spot.at.y)
            who.holder.isHidden = false
            if !who.staged {
                who.staged = true
                who.holder.simdEulerAngles.y = spot.yaw
                node.addChildNode(who.holder)
            }
            // Whoever's playing comes near: she turns to them and waves, the once; and her name shows.
            var facing = spot.yaw, close = false
            if let player {
                let gap = SIMD2(player.x - spot.at.x, player.z - spot.at.y), far = simd_length(gap)
                close = far < 9
                if far < 5.5, far > 0.2 { facing = atan2(gap.x, gap.y) }
                let near = far < 4.5
                if near, !who.near, who.figure.has("emote-yes") {
                    who.figure.play("emote-yes", restart: true)
                    who.waving = 1.3
                }
                who.near = near
            } else {
                who.near = false
            }
            who.sign.isHidden = !close
            var turn = facing - who.yaw
            while turn > .pi { turn -= 2 * .pi }
            while turn < -.pi { turn += 2 * .pi }
            who.yaw += turn * min(1, dt * 6)
            who.holder.simdEulerAngles.y = who.yaw
            if who.waving > 0 {
                who.waving -= dt
                if who.waving <= 0 { who.figure.play("idle") }
            }
            if cheers.contains(who.id) {
                if who.figure.has("jump") { who.figure.play("jump", restart: true) } else if who.figure.has("emote-yes") { who.figure.play("emote-yes", restart: true) }
                who.waving = 1.1
                if let hearts = HouseTownProps.made("hearts") {
                    hearts.simdPosition = SIMD3(0, 1.5, 0)
                    hearts.constraints = [SCNBillboardConstraint()]
                    hearts.castsShadow = false
                    hearts.enumerateHierarchy { n, _ in n.geometry?.materials.forEach { $0.lightingModel = .constant } }
                    who.holder.addChildNode(hearts)
                    hearts.runAction(.sequence([.group([.moveBy(x: 0, y: 1.0, z: 0, duration: 1.5), .sequence([.wait(duration: 1.0), .fadeOut(duration: 0.5)])]), .removeFromParentNode()]))
                }
            }
            who.figure.update(dt)
        }
    }

    /// Who's showing, for the tests.
    var out: [String] {
        lock.lock(); defer { lock.unlock() }
        return wanted.keys.sorted()
    }
}
