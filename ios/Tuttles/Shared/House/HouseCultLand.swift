import SceneKit

// What the Order's built (HouseCult.swift): the big place's south wing as the
// Long Hall, which somebody robed can walk into. Outside it's all there:
// white walls like the rest of the house, curtained windows that glow a
// little, banners by the door, a brazier each side of it and a notice that
// says READING GROUP. Step in and the roof comes away and the walls in the
// way come down (HouseStage.showCult), and there's the nave: benches,
// seven candles on stands, a lectern with the Book of Drips, robes on pegs;
// then a screen with a gate in it, and behind that the Sanctum: a table
// with a very clean cloth, the Elder Valve up out of the floor, the Sacred
// Chalice on its plinth (an egg cup) and a shelf of milk, for after.
//
// And what the Order's made of: a hood's figure (a robe, a hood with
// nothing in it but two lit eyes, hands in its sleeves, and a paddle that's
// out of sight until it's pickleball), and the few things the walkabout
// stands about for them (a shut door, a flame, a lost page, the Chalice,
// and the court the pool becomes, with its net, its board and a ball).

extension HouseCult {
    // MARK: The hall

    /// The Long Hall, on the hill: everything of it that's always there.
    static func land() -> SCNNode {
        let all = SCNNode(), shell = SCNNode(), upper = SCNNode(), inside = SCNNode()
        all.name = "cult"
        var whole: [String: SCNNode] = [:], cut: [String: SCNNode] = [:]
        for side in sides { whole[side] = SCNNode(); cut[side] = SCNNode() }
        let H = HouseTown.hillHigh
        let plaster = MathMat.color("f1ede2"), lid = MathMat.color("b9b3a4"), frame = MathMat.color("f6f1e4"), curtain = MathMat.color("4b3a66", glow: 0.35)
        let wood = MathMat.color("5b4032"), darkWood = MathMat.color("3a2a24"), iron = MathMat.color("2a2630"), gold = MathMat.color("e2c36a")
        let plum = MathMat.color("5a3566"), crimson = MathMat.color("7a1f2a"), stone = MathMat.color("8c8496"), wax = MathMat.color("f6efd9")
        func put(_ into: SCNNode, _ w: Float, _ h: Float, _ l: Float, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) {
            into.add(MathShape.box(w, h, l, m), x, H + y, z)
        }
        let lo = hall.lo, hi = hall.hi, wide = hi.x - lo.x, deep = hi.y - lo.y, mx = (lo.x + hi.x) / 2, mz = (lo.y + hi.y) / 2

        // Its floor: dark boards, and a runner down the middle from the door to the altar.
        put(shell, wide - 0.1, 0.02, deep - 0.1, MathMat.color("4a3b33"), mx, 0.012, mz)
        put(inside, hi.x - 0.6 - (altar.x + 0.7), 0.012, 1.1, crimson, (hi.x - 0.6 + altar.x + 0.7) / 2, 0.03, door.y)
        for s: Float in [-1, 1] { put(inside, hi.x - 0.6 - (altar.x + 0.7), 0.013, 0.06, gold, (hi.x - 0.6 + altar.x + 0.7) / 2, 0.031, door.y + s * 0.52) }

        // The walls: each whole, and as the stub it's cut down to.
        for (side, box) in walls {
            let w = box.hi.x - box.lo.x, d = box.hi.y - box.lo.y, x = (box.lo.x + box.hi.x) / 2, z = (box.lo.y + box.hi.y) / 2
            put(whole[side]!, w, storey, d, plaster, x, storey / 2, z)
            put(cut[side]!, w, stub, d, plaster, x, stub / 2, z)
            put(cut[side]!, w + 0.04, 0.06, d + 0.04, lid, x, stub + 0.03, z)
        }
        // Over the doorway, its frame, and a lamp above it.
        put(whole["e"]!, wall, storey - 2.45, doorWide, plaster, hi.x - wall / 2, 2.45 + (storey - 2.45) / 2, door.y)
        for s: Float in [-1, 1] { put(whole["e"]!, 0.4, 2.5, 0.14, darkWood, hi.x - wall / 2, 1.25, door.y + s * (doorWide / 2 - 0.07)) }
        put(whole["e"]!, 0.4, 0.14, doorWide, darkWood, hi.x - wall / 2, 2.45, door.y)
        whole["e"]!.add(MathShape.sphere(0.17, MathMat.color("c9a0ff", glow: 0.9), segments: 10), hi.x + 0.22, H + 2.85, door.y)
        // (The door itself, standing open into the hall. Shut, it's the walkabout's: `prop("door")`.)
        put(inside, 1.5, 2.3, 0.1, darkWood, hi.x - wall - 0.8, 1.15, door.y - doorWide / 2 + 0.06)

        // A banner each side of the door, with the Order's sign on it: a drop, in a ring.
        func banner(_ into: SCNNode, x: Float, z: Float, alongX: Bool, high: Float = 1.75, tall: Float = 2.3, wide: Float = 0.95) {
            let cloth = alongX ? MathShape.box(wide, tall, 0.05, plum) : MathShape.box(0.05, tall, wide, plum)
            into.add(cloth, x, H + high, z)
            let rod = alongX ? MathShape.box(wide + 0.2, 0.06, 0.07, gold) : MathShape.box(0.07, 0.06, wide + 0.2, gold)
            into.add(rod, x, H + high + tall / 2, z)
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.26, pipeRadius: 0.03))
            ring.geometry?.materials = [gold]
            // (A torus lies flat as it's made: stood up, and turned to face out of the cloth.)
            ring.eulerAngles = alongX ? SCNVector3(Float.pi / 2, 0, 0) : SCNVector3(0, 0, Float.pi / 2)
            let out: Float = 0.04
            into.add(ring, x + (alongX ? 0 : out), H + high + 0.3, z + (alongX ? out : 0))
            let drop = MathShape.sphere(0.1, MathMat.color("9fe0ff", glow: 0.4), segments: 10)
            drop.scale = SCNVector3(1, 1.35, 1)
            into.add(drop, x + (alongX ? 0 : out), H + high + 0.27, z + (alongX ? out : 0))
        }
        for z: Float in [door.y - 1.95, door.y + 1.95] { banner(whole["e"]!, x: hi.x + 0.04, z: z, alongX: false) }

        // Windows along the south side, curtained, with a light behind.
        var a: Float = 1.8
        while a + 1 < wide {
            put(whole["s"]!, 1.5, 1.3, 0.1, frame, lo.x + a, 1.9, hi.y + 0.03)
            put(whole["s"]!, 1.3, 1.1, 0.1, curtain, lo.x + a, 1.9, hi.y + 0.06)
            a += 3
        }
        // Lamps along the north wall indoors, and a banner at the far end, over the valve.
        for x: Float in [35.2, 38, 41.5, 44.5, 47.5, 50.5] {
            put(whole["n"]!, 0.08, 0.3, 0.14, iron, x, 2.15, lo.y + wall + 0.07)
            whole["n"]!.add(MathShape.sphere(0.1, MathMat.color("ffb86a", glow: 0.95), segments: 8), x, H + 2.38, lo.y + wall + 0.12)
        }
        banner(whole["w"]!, x: lo.x + wall + 0.04, z: door.y, alongX: false, high: 1.7, tall: 2.5, wide: 1.7)

        // What comes away while somebody's inside: the top of the walls, and the roof.
        let rest = high - storey
        put(upper, wide, rest, deep, plaster, mx, storey + rest / 2, mz)
        put(upper, wide + 0.5, 0.3, deep + 0.5, lid, mx, high + 0.15, mz)
        // (A row of small pennants along its east edge, so it's plain from the gravel which wing isn't Sir Reginald's.)
        for i in 0..<7 {
            let z = lo.y + 0.5 + Float(i) * (deep - 1) / 6
            put(upper, 0.05, 0.42, 0.3, i % 2 == 0 ? plum : crimson, hi.x + 0.28, high - 0.05, z)
        }

        // The benches, down both sides.
        for pew in pews {
            put(inside, 0.46, 0.08, pewSize.y, wood, pew.x, 0.45, pew.y)
            put(inside, 0.08, 0.55, pewSize.y, wood, pew.x + 0.23, 0.72, pew.y)
            for s: Float in [-1, 1] { put(inside, 0.46, 0.45, 0.08, darkWood, pew.x, 0.225, pew.y + s * (pewSize.y / 2 - 0.04)) }
        }
        // The seven candles on their stands: unlit as they're built (a flame's the walkabout's to put on one).
        for candle in candles {
            inside.add(MathShape.cylinder(0.14, 0.04, iron, segments: 10), candle.x, H + 0.03, candle.y)
            inside.add(MathShape.cylinder(0.03, 1.25, iron, segments: 8), candle.x, H + 0.64, candle.y)
            inside.add(MathShape.cylinder(0.11, 0.035, iron, segments: 10), candle.x, H + 1.27, candle.y)
            inside.add(MathShape.cylinder(0.045, 0.2, wax, segments: 8), candle.x, H + 1.38, candle.y)
        }
        // The lectern, with the Book of Drips open on it.
        inside.add(MathShape.cylinder(0.22, 0.06, darkWood, segments: 12), lectern.x, H + 0.04, lectern.y)
        inside.add(MathShape.cylinder(0.07, 1.0, darkWood, segments: 8), lectern.x, H + 0.55, lectern.y)
        let desk = SCNNode()
        desk.add(MathShape.box(0.7, 0.06, 0.5, darkWood), 0, 0, 0)
        desk.add(MathShape.box(0.56, 0.1, 0.4, crimson), 0, 0.07, 0)
        desk.add(MathShape.box(0.52, 0.03, 0.36, wax), 0, 0.135, 0)
        desk.add(MathShape.box(0.02, 0.035, 0.36, gold), 0, 0.14, 0)
        desk.eulerAngles = SCNVector3(0, 0, 0.42)
        inside.add(desk, lectern.x, H + 1.1, lectern.y)
        // Robes on pegs by the door.
        put(inside, 1.8, 0.07, 0.07, darkWood, pegs.x, 1.78, pegs.y - 0.2)
        for (i, hex) in ["5a3566", "4a2f5c", "6b2f4f"].enumerated() {
            let x = pegs.x - 0.6 + Float(i) * 0.6, cloth = MathMat.color(hex)
            put(inside, 0.42, 1.2, 0.12, cloth, x, 1.12, pegs.y - 0.1)
            inside.add(MathShape.sphere(0.17, cloth, segments: 10), x, H + 1.72, pegs.y - 0.08)
        }

        // The screen across the hall, low enough to see over, and the arch its gate hangs in.
        for box in screens {
            let d = box.hi.y - box.lo.y, z = (box.lo.y + box.hi.y) / 2
            put(inside, wall, 1.0, d, wood, gate.x, 0.5, z)
            put(inside, wall + 0.08, 0.07, d + 0.04, gold, gate.x, 1.03, z)
        }
        for s: Float in [-1, 1] { put(inside, 0.2, 2.7, 0.2, darkWood, gate.x, 1.35, gate.y + s * (doorWide / 2 + 0.1)) }
        put(inside, 0.2, 0.2, doorWide + 0.4, darkWood, gate.x, 2.7, gate.y)
        let sign = SCNNode(geometry: SCNTorus(ringRadius: 0.2, pipeRadius: 0.028))
        sign.geometry?.materials = [gold]
        sign.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        inside.add(sign, gate.x, H + 3.05, gate.y)

        // The Sanctum. A table, with a very clean cloth and two candles that are always lit.
        put(inside, 0.9, 0.95, 1.9, MathMat.color("3a3340"), altar.x, 0.475, altar.y)
        put(inside, 0.98, 0.04, 1.98, MathMat.color("fbfbf6"), altar.x, 0.97, altar.y)
        for s: Float in [-1, 1] {
            inside.add(MathShape.cylinder(0.05, 0.3, wax, segments: 8), altar.x, H + 1.14, altar.y + s * 0.7)
            let flame = MathShape.sphere(0.055, MathMat.color("ffd23a", glow: 1), segments: 8)
            flame.scale = SCNVector3(1, 1.5, 1)
            inside.add(flame, altar.x, H + 1.36, altar.y + s * 0.7)
        }
        inside.add(MathShape.cylinder(0.2, 0.07, gold, segments: 14), altar.x, H + 1.03, altar.y)
        // The Elder Valve: a great pipe up out of a grating in the floor, a wheel on it, a dial, and a glow from below.
        let pipe = MathMat.color("5f8f84"), brass = MathMat.color("c9a24a"), red = MathMat.color("b5261c")
        inside.add(MathShape.cylinder(1.0, 0.03, iron, segments: 24), valve.x, H + 0.03, valve.y)
        let glow = MathShape.cylinder(0.86, 0.02, MathMat.color("7dffb0", glow: 0.9), segments: 24)
        glow.name = "cult-glow"
        inside.add(glow, valve.x, H + 0.05, valve.y)
        for i in 0..<6 {
            let across = MathShape.box(1.9, 0.035, 0.07, iron)
            inside.add(across, valve.x, H + 0.07, valve.y - 0.75 + Float(i) * 0.3)
        }
        inside.add(MathShape.cylinder(0.45, 2.3, pipe, segments: 20), valve.x, H + 1.2, valve.y)
        for y: Float in [0.5, 1.9] { inside.add(MathShape.cylinder(0.56, 0.12, pipe, segments: 20), valve.x, H + y, valve.y) }
        for y: Float in [0.5, 1.9] { for i in 0..<8 {
            let ang = Float(i) / 8 * 2 * .pi
            inside.add(MathShape.cylinder(0.04, 0.2, brass, segments: 6), valve.x + sin(ang) * 0.5, H + y, valve.y + cos(ang) * 0.5)
        } }
        inside.add(MathShape.sphere(0.47, pipe, segments: 20), valve.x, H + 2.35, valve.y)
        let wheel = SCNNode(geometry: SCNTorus(ringRadius: 0.42, pipeRadius: 0.05))
        wheel.geometry?.materials = [red]
        wheel.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        inside.add(wheel, valve.x + 0.62, H + 1.25, valve.y)
        for turn: Float in [0, .pi / 2] {
            let spoke = MathShape.box(0.05, 0.84, 0.05, red)
            spoke.eulerAngles = SCNVector3(turn, 0, 0)
            inside.add(spoke, valve.x + 0.62, H + 1.25, valve.y)
        }
        put(inside, 0.2, 0.08, 0.08, brass, valve.x + 0.52, 1.25, valve.y)
        let dial = MathShape.cylinder(0.16, 0.04, wax, segments: 16)
        dial.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        inside.add(dial, valve.x + 0.47, H + 2.0, valve.y + 0.2)
        put(inside, 0.03, 0.13, 0.02, red, valve.x + 0.5, 2.03, valve.y + 0.22)
        // The plinth the Chalice stands on (the Chalice is the walkabout's: `prop("chalice")`).
        inside.add(MathShape.cylinder(0.34, 0.08, stone, segments: 14), plinth.x, H + 0.05, plinth.y)
        inside.add(MathShape.cylinder(0.24, 0.8, stone, segments: 14), plinth.x, H + 0.47, plinth.y)
        inside.add(MathShape.cylinder(0.32, 0.07, stone, segments: 14), plinth.x, H + 0.9, plinth.y)
        put(inside, 0.5, 0.07, 0.5, crimson, plinth.x, 0.96, plinth.y)
        // A shelf of milk. Forty bottles. For after.
        put(inside, 2.5, 0.07, 0.5, wood, milk.x, 0.82, milk.y - 0.1)
        for s: Float in [-1, 1] { put(inside, 0.08, 0.8, 0.46, darkWood, milk.x + s * 1.15, 0.4, milk.y - 0.1) }
        let cap = MathMat.color("3f7fb5"), white = MathMat.color("fbfbf6")
        for row in 0..<2 { for i in 0..<10 {
            let x = milk.x - 1.05 + Float(i) * 0.233, z = milk.y - 0.2 + Float(row) * 0.2
            inside.add(MathShape.cylinder(0.065, 0.24, white, segments: 8), x, H + 0.98, z)
            inside.add(MathShape.cylinder(0.04, 0.06, cap, segments: 8), x, H + 1.13, z)
        } }

        func made(_ node: SCNNode, _ name: String? = nil, shadows: Bool = true) -> SCNNode {
            let flat = node.flattenedClone()
            flat.castsShadow = shadows
            flat.name = name
            return flat
        }
        all.addChildNode(made(shell, shadows: false))
        all.addChildNode(made(inside))
        all.addChildNode(made(upper, upperName))
        for side in sides {
            all.addChildNode(made(whole[side]!, wallName(side)))
            // (The stubs are out of sight until somebody's inside: HouseStage.showCult.)
            let stubs = made(cut[side]!, wallName(side, low: true), shadows: false)
            stubs.isHidden = true
            all.addChildNode(stubs)
        }
        all.addChildNode(outside())
        return all
    }

    /// By the door: a brazier each side, burning, and the notice.
    private static func outside() -> SCNNode {
        let holder = SCNNode()
        let H = HouseTown.hillHigh
        let iron = MathMat.color("2a2630"), post = MathMat.color("3a2a24")
        for brazier in braziers {
            let stand = SCNNode()
            for i in 0..<3 {
                let a = Float(i) / 3 * 2 * .pi
                let leg = MathShape.cylinder(0.03, 0.95, iron, segments: 6)
                leg.eulerAngles = SCNVector3(cos(a) * 0.22, 0, -sin(a) * 0.22)
                stand.add(leg, sin(a) * 0.1, 0.46, cos(a) * 0.1)
            }
            stand.add(MathShape.cylinder(0.32, 0.14, iron, segments: 14), 0, 0.95, 0)
            let fire = SCNNode()
            for (i, hex) in ["ff7a2a", "ffb03a", "ffe07a"].enumerated() {
                let lick = MathShape.sphere(0.2 - Float(i) * 0.05, MathMat.color(hex, glow: 1), segments: 10)
                lick.scale = SCNVector3(1, 1.5 + Float(i) * 0.3, 1)
                fire.add(lick, Float(i) * 0.04 - 0.04, 0.16 + Float(i) * 0.1, Float(i % 2) * 0.05)
            }
            fire.castsShadow = false
            // (It flickers: kept apart from the stand, which is made one thing.)
            let flicker = SCNAction.sequence([.scale(to: 1.12, duration: 0.19), .scale(to: 0.92, duration: 0.23), .scale(to: 1.04, duration: 0.14)])
            fire.runAction(.repeatForever(flicker))
            let whole = stand.flattenedClone()
            whole.addChildNode(fire)
            fire.position = SCNVector3(0, 1.0, 0)
            holder.add(whole, brazier.x, H, brazier.y)
        }
        // The notice. It says what Sir Reginald thinks it is.
        let board = SCNNode()
        let top = MathMat.sign("READING GROUP", ink: "f6efd9", paper: "5a3566", width: 512, height: 110)
        let under = MathMat.sign("Thursdays. And all other days.", ink: "5a3566", paper: "f6efd9", width: 512, height: 72)
        let plum = MathMat.color("5a3566"), cream = MathMat.color("f6efd9")
        board.add(MathShape.faced(2.0, 0.44, 0.07, [top, plum, plum, plum, plum, plum]), 0, 1.75, 0.08)
        board.add(MathShape.faced(2.0, 0.3, 0.07, [under, cream, cream, cream, cream, cream]), 0, 1.36, 0.08)
        board.add(MathShape.box(0.12, 2.0, 0.12, post), 0, 1.0, 0)
        holder.add(board.flattenedClone(), notice.x, H, notice.y, ry: HouseStage.corner)
        return holder
    }

    // MARK: A hood

    /// A cone from a ring on the ground up to a smaller one (or a point), by hand: SceneKit's own, wider at the
    /// bottom, comes out black.
    private static func cone(_ bottom: Float, _ top: Float, _ high: Float, _ material: SCNMaterial, sides: Int = 14) -> SCNNode {
        let mesh = HouseMesh()
        for i in 0..<sides {
            let a0 = Float(i) / Float(sides) * 2 * .pi, a1 = Float(i + 1) / Float(sides) * 2 * .pi
            let b0 = SIMD3(sin(a0) * bottom, 0, cos(a0) * bottom), b1 = SIMD3(sin(a1) * bottom, 0, cos(a1) * bottom)
            let t0 = SIMD3(sin(a0) * top, high, cos(a0) * top), t1 = SIMD3(sin(a1) * top, high, cos(a1) * top)
            if top > 0.001 { mesh.quad(b0, b1, t1, t0) } else { mesh.tri(b0, b1, SIMD3(0, high, 0)) }
        }
        let m = material.copy() as! SCNMaterial
        m.isDoubleSided = true
        return SCNNode(geometry: mesh.geometry(m))
    }

    /// One of the Order, as they stand: `tall` metres of robe and hood, facing south, with a "body" inside that can
    /// be bobbed and bowed. Nothing in the hood but the dark, and two eyes.
    static func figure(robe: String, trim: String, tall: Float, carries: String? = nil, crowned: Bool = false, eyes: String = "e8ff9a") -> SCNNode {
        let holder = SCNNode(), body = SCNNode()
        body.name = "body"
        holder.addChildNode(body)
        let cloth = MathMat.color(robe), edge = MathMat.color(trim), dark = MathMat.color("07060a")
        // The robe, to the ground, with a hem; the shoulders; a rope round the middle.
        body.add(cone(0.42, 0.17, 1.28, cloth), 0, 0, 0)
        body.add(cone(0.435, 0.42, 0.08, edge), 0, 0, 0)
        let shoulders = MathShape.sphere(0.24, cloth, segments: 14)
        shoulders.scale = SCNVector3(1.3, 0.62, 0.98)
        body.add(shoulders, 0, 1.25, 0)
        body.add(MathShape.cylinder(0.262, 0.045, edge, segments: 16), 0, 0.86, 0)
        body.add(MathShape.box(0.035, 0.34, 0.035, edge), 0.12, 0.68, 0.25)
        // The hood: round, with a point to the back of it, and the dark where a face would be.
        let hood = MathShape.sphere(0.25, cloth, segments: 16)
        hood.scale = SCNVector3(1, 1.08, 1.06)
        body.add(hood, 0, 1.5, 0)
        let point = cone(0.17, 0, crowned ? 0.5 : 0.36, cloth, sides: 10)
        point.eulerAngles = SCNVector3(-0.95, 0, 0)
        body.add(point, 0, 1.62, -0.1)
        let face = MathShape.sphere(0.19, dark, segments: 14)
        face.scale = SCNVector3(0.9, 1, 0.72)
        face.geometry?.materials = [{ let m = dark.copy() as! SCNMaterial; m.lightingModel = .constant; return m }()]
        face.name = "cult-face"
        body.add(face, 0, 1.49, 0.11)
        let lit = MathMat.color(eyes, glow: 1)
        for s: Float in [-1, 1] {
            let eye = MathShape.sphere(0.028, lit, segments: 8)
            eye.name = "cult-eye"
            body.add(eye, s * 0.066, 1.51, 0.245)
        }
        // Arms down to a muff of sleeve across the front: nobody's seen their hands.
        let muff = MathShape.cylinder(0.1, 0.46, cloth, segments: 10)
        muff.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        body.add(muff, 0, 0.98, 0.24)
        for s: Float in [-1, 1] {
            let arm = MathShape.cylinder(0.09, 0.4, cloth, segments: 8)
            arm.eulerAngles = SCNVector3(0.75, 0, s * 0.2)
            body.add(arm, s * 0.25, 1.1, 0.13)
            body.add(MathShape.cylinder(0.103, 0.03, edge, segments: 10), s * 0.2, 0.98, 0.24).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        }
        // The Order's sign on a cord.
        body.add(MathShape.sphere(0.045, MathMat.color("e2c36a"), segments: 8), 0, 1.16, 0.215)
        if crowned {
            body.add(MathShape.cylinder(0.262, 0.04, MathMat.color("e2c36a"), segments: 18), 0, 1.6, 0.0)
        }
        switch carries {
        case "candle":
            body.add(MathShape.cylinder(0.03, 0.24, MathMat.color("f6efd9"), segments: 8), 0, 1.16, 0.33)
            let flame = MathShape.sphere(0.045, MathMat.color("ffd23a", glow: 1), segments: 8)
            flame.scale = SCNVector3(1, 1.5, 1)
            body.add(flame, 0, 1.33, 0.33)
        case "pamphlets":
            let stack = MathShape.box(0.2, 0.05, 0.27, MathMat.color("fbfbf6"))
            stack.eulerAngles = SCNVector3(0.5, 0, 0)
            body.add(stack, 0, 1.06, 0.35)
        case "book":
            body.add(MathShape.box(0.28, 0.36, 0.08, MathMat.color("7a1f2a")), 0, 1.06, 0.34)
            body.add(MathShape.box(0.24, 0.32, 0.085, MathMat.color("f6efd9")), 0.015, 1.06, 0.34)
        case "quill":
            let pad = MathShape.box(0.24, 0.03, 0.3, MathMat.color("fbfbf6"))
            pad.eulerAngles = SCNVector3(0.6, 0, 0)
            body.add(pad, 0, 1.06, 0.35)
            let feather = MathShape.box(0.03, 0.36, 0.07, MathMat.color("ffffff"))
            feather.eulerAngles = SCNVector3(0.3, 0, -0.5)
            body.add(feather, 0.12, 1.22, 0.36)
        default: break
        }
        // A pickleball paddle, up out of the right sleeve: there all along, and out of sight until it's wanted (CultCast).
        let paddle = SCNNode()
        paddle.name = paddleName
        paddle.add(MathShape.cylinder(0.022, 0.16, MathMat.color("2a2630"), segments: 8), 0, 0.08, 0)
        paddle.add(MathShape.box(0.2, 0.25, 0.022, MathMat.color("e58a3a"), round: 0.02), 0, 0.28, 0)
        paddle.add(MathShape.box(0.21, 0.03, 0.026, MathMat.color("fbfbf6")), 0, 0.39, 0)
        paddle.eulerAngles = SCNVector3(0.2, 0, -0.35)
        paddle.isHidden = true
        body.add(paddle, 0.33, 1.0, 0.16)
        body.simdScale = SIMD3(repeating: tall / 1.78)
        return holder
    }

    static let paddleName = "cult-paddle"

    static func figure(of member: Member) -> SCNNode {
        figure(robe: member.robe, trim: member.trim, tall: member.tall, carries: member.carries, crowned: member.id == "hood",
               eyes: member.id == "hood" ? "ffcf6a" : member.id == "cinder" ? "ff9a6a" : "e8ff9a")
    }

    // MARK: What the walkabout stands about

    static let propKeys = ["cult:door", "cult:gate", "cult:flame", "cult:page", "cult:chalice", "cult:firstball", "cult:court", "cult:rally", "cult:ball"]

    /// How long the court's painted, and how wide; how far the Kitchen comes out from the net; and how high a ball's hit from.
    static let courtSize = SIMD2<Float>(10.2, 2.5), kitchen: Float = 1.7, hitHigh: Float = 0.95

    /// A ball, to be thrown about: yellow, with holes, named so whoever wants it can find it.
    private static func ball() -> SCNNode {
        let ball = MathShape.sphere(0.075, MathMat.color("e9f04a", glow: 0.35), segments: 12)
        ball.name = "ball"
        ball.castsShadow = false
        return ball
    }

    /// A ball's flight along the court, from `from` to `to` (metres east of the net), up to `peak` on the way, in `time`.
    static func flight(from: Float, to: Float, peak: Float = 1.7, land: Float = hitHigh, time: TimeInterval = 0.75) -> SCNAction {
        .customAction(duration: time) { node, t in
            let k = Float(t) / Float(time)
            let y = hitHigh + (land - hitHigh) * k + (peak - max(hitHigh, land)) * 4 * k * (1 - k)
            node.simdPosition = SIMD3(from + (to - from) * k, y, 0)
        }
    }

    /// One of the Order's things, by its key.
    static func prop(_ key: String) -> SCNNode? {
        let holder = SCNNode()
        let darkWood = MathMat.color("3a2a24"), iron = MathMat.color("2a2630"), gold = MathMat.color("e2c36a")
        switch key {
        case "cult:door":
            // The hall's door, shut: dark wood, iron bands, the Order's sign.
            holder.add(MathShape.box(0.14, 2.38, doorWide - 0.14, darkWood), 0, 1.19, 0)
            for y: Float in [0.5, 1.9] { holder.add(MathShape.box(0.16, 0.1, doorWide - 0.14, iron), 0, y, 0) }
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.2, pipeRadius: 0.028))
            ring.geometry?.materials = [gold]
            ring.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            holder.add(ring, 0.09, 1.3, 0)
            let drop = MathShape.sphere(0.075, MathMat.color("9fe0ff", glow: 0.4), segments: 10)
            drop.scale = SCNVector3(1, 1.35, 1)
            holder.add(drop, 0.09, 1.28, 0)
        case "cult:gate":
            // The gate in the screen, shut: iron bars.
            var z = -doorWide / 2 + 0.1
            while z <= doorWide / 2 - 0.05 {
                holder.add(MathShape.cylinder(0.028, 2.4, iron, segments: 6), 0, 1.2, z)
                z += 0.2
            }
            for y: Float in [0.35, 1.4, 2.35] { holder.add(MathShape.box(0.05, 0.06, doorWide, iron), 0, y, 0) }
            holder.add(MathShape.box(0.1, 0.18, 0.14, gold), 0, 1.25, 0)
        case "cult:flame":
            let flame = MathShape.sphere(0.06, MathMat.color("ffd23a", glow: 1), segments: 8)
            flame.scale = SCNVector3(1, 1.6, 1)
            holder.add(flame, 0, 0.08, 0)
            holder.add(MathShape.sphere(0.17, MathMat.color("ffb03a", glow: 0.8, alpha: 0.22), segments: 10), 0, 0.08, 0)
            holder.castsShadow = false
            holder.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.21), .scale(to: 0.9, duration: 0.17), .scale(to: 1.05, duration: 0.26)])))
        case "cult:page":
            // A page of the Book, where the wind left it.
            let sheet = MathShape.box(0.34, 0.012, 0.46, MathMat.color("f6efd9"))
            sheet.eulerAngles = SCNVector3(0.12, 0.5, 0.08)
            holder.add(sheet, 0, 0.05, 0)
            for i in 0..<5 { holder.add(MathShape.box(0.22, 0.004, 0.02, MathMat.color("5a3566")), 0, 0.066, -0.14 + Float(i) * 0.07, ry: 0.5) }
        case "cult:chalice":
            // The Sacred Chalice: an egg cup, in gold, with a chicken on it. Stood on its plinth, far too small for it.
            let metal = MathMat.color("f0cf6a", glow: 0.25)
            let cup = SCNNode()
            cup.add(MathShape.cylinder(0.075, 0.02, metal, segments: 14), 0, 0.01, 0)
            cup.add(MathShape.cylinder(0.022, 0.07, metal, segments: 8), 0, 0.055, 0)
            let bowl = MathShape.sphere(0.07, metal, segments: 14)
            bowl.scale = SCNVector3(1, 0.9, 1)
            cup.add(bowl, 0, 0.14, 0)
            cup.add(MathShape.cylinder(0.062, 0.012, MathMat.color("7a1f2a"), segments: 14), 0, 0.185, 0)
            // (The chicken.)
            cup.add(MathShape.sphere(0.022, MathMat.color("fff1b8"), segments: 8), 0, 0.14, 0.066)
            cup.add(MathShape.sphere(0.008, MathMat.color("e58a3a"), segments: 6), 0, 0.14, 0.088)
            cup.scale = SCNVector3(1.7, 1.7, 1.7)
            cup.eulerAngles = SCNVector3(0, HouseStage.corner, 0)
            cup.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.05, z: 0, duration: 1.2), .moveBy(x: 0, y: -0.05, z: 0, duration: 1.2)])))
            holder.addChildNode(cup)
        case "cult:firstball":
            // What's on the plinth once the egg cup's gone back to the kitchen: the club's first ball, on a cushion.
            holder.add(MathShape.box(0.3, 0.07, 0.3, MathMat.color("5a3566"), round: 0.03), 0, 0.035, 0)
            holder.add(ball(), 0, 0.14, 0)
        case "cult:court":
            // The pool, drained and painted: a pickleball court, its net across the middle, and the club's board at the east end.
            let green = MathMat.color("3f8f5a"), blue = MathMat.color("2f6fa8"), orange = MathMat.color("d9763a"), white = MathMat.color("fbfbf6")
            let pool = court.hi - court.lo, long = courtSize.x, wide = courtSize.y
            let flat = SCNNode()
            flat.add(MathShape.box(pool.x, 0.02, pool.y, MathMat.color("d9d2c0")), 0, 0.012, 0)
            flat.add(MathShape.box(pool.x - 0.3, 0.02, pool.y - 0.16, green), 0, 0.018, 0)
            flat.add(MathShape.box(long, 0.02, wide, blue), 0, 0.024, 0)
            flat.add(MathShape.box(kitchen * 2, 0.02, wide, orange), 0, 0.028, 0)
            func stripe(_ w: Float, _ l: Float, _ x: Float, _ z: Float) { flat.add(MathShape.box(w, 0.02, l, white), x, 0.033, z) }
            for s: Float in [-1, 1] {
                stripe(long, 0.05, 0, s * wide / 2)
                stripe(0.05, wide, s * long / 2, 0)
                stripe(0.05, wide, s * kitchen, 0)
                stripe(long / 2 - kitchen, 0.05, s * (kitchen + (long / 2 - kitchen) / 2), 0)
            }
            let ground = flat.flattenedClone()
            ground.castsShadow = false
            holder.addChildNode(ground)
            let net = SCNNode()
            for s: Float in [-1, 1] { net.add(MathShape.cylinder(0.045, 1.0, iron, segments: 8), 0, 0.5, s * (pool.y / 2 - 0.08)) }
            net.add(MathShape.box(0.02, 0.72, pool.y - 0.2, MathMat.color("20202a", alpha: 0.45)), 0, 0.5, 0)
            net.add(MathShape.box(0.035, 0.06, pool.y - 0.2, white), 0, 0.89, 0)
            holder.addChildNode(net.flattenedClone())
            // The board: what they are now, and what they were.
            let plum = MathMat.color("5a3566"), cream = MathMat.color("f6efd9")
            let sign = SCNNode()
            let top = MathMat.sign("THE ORDER OF THE DINK", ink: "f6efd9", paper: "5a3566", width: 512, height: 110)
            let under = MathMat.sign("formerly of the Hum", ink: "5a3566", paper: "f6efd9", width: 512, height: 72)
            sign.add(MathShape.faced(2.0, 0.44, 0.07, [top, plum, plum, plum, plum, plum]), 0, 1.75, 0.08)
            sign.add(MathShape.faced(2.0, 0.3, 0.07, [under, cream, cream, cream, cream, cream]), 0, 1.36, 0.08)
            sign.add(MathShape.box(0.12, 2.0, 0.12, darkWood), 0, 1.0, 0)
            let at = board - courtMid
            holder.add(sign.flattenedClone(), at.x, 0, at.y, ry: HouseStage.corner)
        case "cult:rally":
            // Two of them are always at it: the ball, over the net and back, for ever.
            let lob = ball()
            let west = courtWest.x - courtMid.x + 0.45, east = courtEast.x - courtMid.x - 0.45
            lob.simdPosition = SIMD3(west, hitHigh, 0)
            lob.runAction(.repeatForever(.sequence([flight(from: west, to: east, time: 1.15), .wait(duration: 0.2), flight(from: east, to: west, time: 1.15), .wait(duration: 0.2)])))
            holder.addChildNode(lob)
        case "cult:ball":
            // The ball of a game that's on: the walkabout sends it where each point goes (CultWalk.swift).
            let served = ball()
            served.simdPosition = SIMD3(courtWest.x - courtMid.x + 0.45, hitHigh, 0)
            holder.addChildNode(served)
        default: return nil
        }
        return holder
    }
}
