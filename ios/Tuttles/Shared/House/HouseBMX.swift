import SceneKit
import simd

// The BMX track: in the field south of the town, between the hills, at the
// end of a trail that leaves Russell St opposite the museum. As it comes
// it's a dirt oval with two small bumps in it. The rest is for the family
// to buy, a piece at a time, as the town's other projects are bought
// (HouseProjects.swift): four proper rollers, banks round the bends, a
// tabletop, a start hill, a clock over the line, and one very big jump on a
// line of its own. Everything that's ridden over is a shape of
// HouseDirt.swift; riding is HouseRides.swift and HouseWalk.swift.

enum HouseBMX {
    // MARK: The plan

    /// The middle of the oval; half the length of a straight; and how far round each bend is, to the middle of the track.
    static let middle = SIMD2<Float>(0, 112)
    static let half: Float = 17
    static let bend: Float = 12
    static let wide: Float = 4
    /// The home straight (the nearer the town, ridden east) and the back straight (ridden west).
    static let home: Float = middle.y - bend, back: Float = middle.y + bend
    /// Where the start and finish line crosses the home straight.
    static let line: Float = -8

    /// Everywhere there is to walk out here: the track, and the ground the trail comes through from Russell St.
    static let walk = HouseGround.Box(lo: SIMD2(-44, HouseTown.south + 9), hi: SIMD2(34, 134))

    /// The trail down from Russell St to the gate, at the middle of the home straight. It wanders a little.
    static let trail: [SIMD2<Float>] = {
        let top = HouseTown.south + HouseTown.roadWidth / 2 + HouseTown.walk, foot = home - wide / 2
        return (0...24).map { i -> SIMD2<Float> in
            let t = Float(i) / 24
            return SIMD2(1.6 * sin(t * 2 * .pi), top + (foot - top) * t)
        }
    }()
    static let trailWidth: Float = 2.2
    /// Where the post with its name on stands, at the top of the trail.
    static let trailSign = SIMD2<Float>(-2.6, HouseTown.south + HouseTown.roadWidth / 2 + HouseTown.walk + 1.2)

    /// How far east or west of the town's middle line the trail is, this far south.
    static func trail(at z: Float) -> Float {
        let top = trail[0].y, foot = trail[trail.count - 1].y
        return 1.6 * sin(min(max((z - top) / (foot - top), 0), 1) * 2 * .pi)
    }

    /// The middle of the track, all the way round, the way it's ridden: east along the home straight, round
    /// the east bend, west along the back, and round the west bend.
    static let oval: [SIMD2<Float>] = {
        var out: [SIMD2<Float>] = []
        for i in 0...16 { out.append(SIMD2(-half + 2 * half * Float(i) / 16, home)) }
        for i in 1..<24 {
            let a = -Float.pi / 2 + .pi * Float(i) / 24
            out.append(SIMD2(half, middle.y) + SIMD2(cos(a), sin(a)) * bend)
        }
        for i in 0...16 { out.append(SIMD2(half - 2 * half * Float(i) / 16, back)) }
        for i in 1..<24 {
            let a = Float.pi / 2 + .pi * Float(i) / 24
            out.append(SIMD2(-half, middle.y) + SIMD2(cos(a), sin(a)) * bend)
        }
        return out
    }()

    /// The way down off the start hill: where it joins the home straight, and the way it's ridden.
    static let slip = SIMD2<Float>(-14, home), slipWay = SIMD2<Float>(cos(0.61), sin(0.61))
    /// The line of its own the big jump is on, south of the back straight: ridden west.
    static let jumpLine: Float = back + 6.1, jumpFrom: Float = 26, jumpTo: Float = -30

    // MARK: What's ridden over

    /// The two small bumps the back straight comes with.
    static let bumps: [HouseDirt.Shape] = [6, -2].map { .roller(at: SIMD2($0, back), yaw: -.pi / 2, long: 3, wide: wide, high: 0.28) }

    /// What each thing that's bought puts on the ground.
    static func shapes(of id: String) -> [HouseDirt.Shape] {
        switch id {
        case "bmx-rollers":
            return [11, 5.5, 0, -5.5].map { .roller(at: SIMD2($0, back), yaw: -.pi / 2, long: 3.4, wide: wide, high: 0.55) }
        case "bmx-berms":
            return [HouseDirt.Shape(at: SIMD2(half, middle.y), .bank(inner: bend - 0.4, outer: bend + 2.4, back: 1.3, from: -.pi / 2 + 0.12, to: .pi / 2 - 0.12, high: 1.0)),
                    HouseDirt.Shape(at: SIMD2(-half, middle.y), .bank(inner: bend - 0.4, outer: bend + 2.4, back: 1.3, from: .pi / 2 + 0.12, to: 1.5 * .pi - 0.12, high: 1.0))]
        case "bmx-table":
            return [.table(at: SIMD2(1, home), yaw: .pi / 2, long: 9, wide: wide, high: 0.9, up: 0.4, down: 0.3)]
        case "bmx-hill":
            return [.table(at: slip - slipWay * 10, yaw: atan2(slipWay.x, slipWay.y), long: 11, wide: 3.6, high: 1.8, up: 0.42, down: 0.4)]
        case "bmx-double":
            return [HouseDirt.Shape(at: SIMD2(0, jumpLine), .run(yaw: -.pi / 2, long: 4.2, wide: 3.4, profile: [SIMD2(0, 0), SIMD2(1, 1.5)], shoulder: 0.45)),
                    .table(at: SIMD2(-16.5, jumpLine), yaw: -.pi / 2, long: 9, wide: 3.4, high: 1.2, up: 0.3, down: 0.7)]
        default:
            return []
        }
    }

    /// All there is to ride over at the track, with these bought.
    static func dirt(built: [String]) -> [HouseDirt.Shape] {
        (built.contains("bmx-rollers") ? [] : bumps) + built.flatMap { shapes(of: $0) }
    }

    // MARK: What's bought

    static let projects: [HouseProjects.Project] = [
        .init(id: "bmx-rollers", name: "The Rhythm Section", blurb: "Four proper rollers down the back straight of the BMX track, in place of the two little bumps.",
              cost: 300, place: .bmxRollers, model: "bmx-rollers", done: "The rhythm section's in. Keep your speed up and you'll hardly touch the ground.", site: false),
        .init(id: "bmx-berms", name: "The Berms", blurb: "Banks of earth round both bends of the BMX track, to go round high.",
              cost: 400, place: .bmxBerms, model: "bmx-berms", done: "Both bends are banked. Round you go.", site: false),
        .init(id: "bmx-table", name: "The Tabletop", blurb: "A jump on the home straight of the BMX track, with a flat top for whoever comes up short.",
              cost: 500, place: .bmxTable, model: "bmx-table", done: "The tabletop's built. The faster you go at it, the further on you land.", site: false),
        .init(id: "bmx-hill", name: "The Start Hill", blurb: "A hill with a gate on top, by the BMX track's first bend: ride up the back of it and come down onto the home straight flying.",
              cost: 600, place: .bmxHill, model: "bmx-hill", done: "The start hill's up. It's higher from the top.", site: false),
        .init(id: "bmx-clock", name: "The Lap Clock", blurb: "A clock over the line at the BMX track. It times every lap and remembers your best.",
              cost: 400, place: .bmxClock, model: "bmx-clock", done: "The lap clock's ticking. Cross the line to start it.", site: false),
        .init(id: "bmx-double", name: "The Big One", blurb: "A line of its own beside the BMX track: one very big jump, and a hill to come down on.",
              cost: 900, place: .bmxDouble, model: "bmx-double", done: "The Big One's built. Nobody has to.", site: false),
    ]

    // MARK: To look at

    private static let dirtHex = "c9a06c", packedHex = "b78b58"

    /// What's always there: the track, the trail to it, the line across it, and the gate.
    static func land() -> SCNNode {
        let holder = SCNNode()
        holder.name = "bmx"
        func lay(_ geometry: SCNGeometry, _ hex: String, _ y: Float) {
            geometry.materials = [HouseTown.flat(hex)]
            let node = SCNNode(geometry: geometry)
            node.castsShadow = false
            node.position.y = SCNFloat(y)
            holder.addChildNode(node)
        }
        lay(HouseTown.ribbon(trail, width: trailWidth, closed: false), "d6b480", HouseTown.walkY)
        lay(HouseTown.ribbon(oval, width: wide, closed: true), dirtHex, HouseTown.roadY)
        lay(HouseTown.ribbon([slip - slipWay * 18, slip + slipWay * 1.5], width: 3.6, closed: false), dirtHex, HouseTown.roadY)
        lay(HouseTown.ribbon([SIMD2(jumpFrom, jumpLine), SIMD2(jumpTo, jumpLine)], width: 3.4, closed: false), dirtHex, HouseTown.roadY)
        lay(HouseTown.ribbon([SIMD2(line, home - wide / 2), SIMD2(line, home + wide / 2)], width: 0.3, closed: false), "f4efe2", HouseTown.paintY)
        // The gate, where the trail comes in: two posts, a board between them with its name on, and a few flags.
        let wood = MathMat.color("8a5a3a")
        let gate = SCNNode()
        for s: Float in [-1, 1] { gate.add(MathShape.box(0.16, 3.0, 0.16, wood), s * 1.9, 1.5, 0) }
        let face = MathMat.sign("BMX TRACK", ink: "fff7e6", paper: "c8442e", width: 512, height: 96)
        let red = MathMat.color("c8442e")
        gate.add(MathShape.faced(3.9, 0.62, 0.08, [face, red, face, red, red, red]), 0, 2.75, 0)
        for (i, hex) in ["ffd23a", "3f8fd6", "f4efe2", "5aa85f", "ffd23a"].enumerated() {
            let flag = MathShape.box(0.26, 0.2, 0.012, MathMat.color(hex))
            gate.add(flag, -1.3 + Float(i) * 0.65, 2.3, 0)
        }
        let foot = trail[trail.count - 1]
        holder.add(gate, foot.x, 0, foot.y - 2.6)
        // Its name on a post where the trail leaves Russell St, facing whoever's looking: as Oak Knoll Path has.
        let post = SCNNode()
        let green = MathMat.color("3f7a4a")
        let name = MathMat.sign("BMX Track", ink: "fff7e6", paper: "3f7a4a", width: 512, height: 96)
        post.add(MathShape.faced(2.3, 0.5, 0.08, [name, green, green, green, green, green]), 0, 2.15, 0)
        post.add(MathShape.box(0.13, 2.4, 0.13, wood), 0, 1.2, -0.11)
        holder.add(post, trailSign.x, 0, trailSign.y, ry: .pi / 4)
        // A stack of old tyres inside each bend, for something to go round.
        let rubber = MathMat.color("2d2f33")
        for s: Float in [-1, 1] {
            for (n, y) in [Float(0.11), 0.33, 0.55].enumerated() {
                let tyre = SCNNode(geometry: SCNTorus(ringRadius: 0.36, pipeRadius: 0.11))
                tyre.geometry?.materials = [rubber]
                holder.add(tyre, s * (half + 1.2) + Float(n) * 0.04, y, middle.y)
            }
        }
        return holder
    }

    /// The posts of the gate, the tyres, and the post at the top of the trail: what's in the way of somebody walking.
    static let ground: [HouseGround.Post] = {
        let foot = trail[trail.count - 1]
        return [-1, 1].map { HouseGround.Post(at: SIMD2(foot.x + Float($0) * 1.9, foot.y - 2.6), radius: 0.16) }
            + [-1, 1].map { HouseGround.Post(at: SIMD2(Float($0) * (half + 1.2), middle.y), radius: 0.5) }
            + [HouseGround.Post(at: trailSign, radius: 0.2)]
    }()

    /// Whether a tree can stand here: not on the trail, and not about the gate.
    static func clear(_ x: Float, _ z: Float) -> Bool {
        guard z > HouseTown.south, x > -8, x < 8 else { return true }
        return abs(x - trail(at: z)) > trailWidth / 2 + 1.5 && simd_distance(SIMD2(x, z), trailSign) > 2.5
    }

    /// Every key of HouseTownProps that's the track's.
    static let propKeys = ["bmx:bumps"] + projects.map(\.model)

    /// What the walkabout stands at the track, by key: the bumps it comes with, and each thing that's been bought,
    /// made about the place it's bought at (HouseTown.Place).
    static func made(_ key: String) -> SCNNode? {
        let packed = HouseTown.flat(packedHex)
        if key == "bmx:bumps" { return HouseDirt.mound(bumps, about: .zero, packed) }
        guard let project = projects.first(where: { $0.model == key }) else { return nil }
        let origin = project.place.at
        let node = SCNNode()
        let shapes = shapes(of: project.id)
        if !shapes.isEmpty { node.addChildNode(HouseDirt.mound(shapes, about: origin, packed)) }
        let wood = MathMat.color("8a5a3a"), white = MathMat.color("f4efe2"), red = MathMat.color("c8442e")
        switch project.id {
        case "bmx-hill":
            // The gate on top: two posts and a bar, across the way down.
            let top = slip - slipWay * 10 - origin
            let gate = SCNNode()
            for s: Float in [-1, 1] { gate.add(MathShape.box(0.12, 2.1, 0.12, wood), s * 1.7, 1.05, 0) }
            gate.add(MathShape.box(3.5, 0.14, 0.1, red), 0, 2.1, 0)
            gate.add(MathShape.box(3.5, 0.05, 0.05, white), 0, 1.95, 0)
            node.add(gate, top.x, 1.8, top.y, ry: atan2(slipWay.x, slipWay.y))
        case "bmx-clock":
            // An arch over the line, chequered, with the clock on it.
            let arch = SCNNode()
            for s: Float in [-1, 1] { arch.add(MathShape.box(0.16, 3.3, 0.16, white), 0, 1.65, s * (wide / 2 + 0.45)) }
            for i in 0..<10 {
                arch.add(MathShape.box(0.18, 0.5, (wide + 0.9) / 10, i % 2 == 0 ? MathMat.color("22252a") : white), 0, 3.3, (Float(i) - 4.5) * (wide + 0.9) / 10)
            }
            let dial = MathShape.cylinder(0.42, 0.1, white, segments: 20)
            dial.simdEulerAngles = SIMD3(0, 0, .pi / 2)
            arch.add(dial, -0.12, 3.95, 0)
            arch.add(MathShape.box(0.03, 0.3, 0.04, MathMat.color("22252a")), -0.19, 4.05, 0)
            arch.add(MathShape.box(0.03, 0.04, 0.22, red), -0.19, 3.95, 0.09)
            node.add(arch, line - origin.x, 0, home - origin.y)
        default:
            break
        }
        return node
    }

    // MARK: Laps

    /// Somebody's lap, as far as it's got. A lap is the whole oval, the right way round: over the line going
    /// east, round the east bend, along the back, round the west bend, and over the line again.
    struct Lap {
        enum Event: Equatable {
            case began
            case lapped(seconds: Float)
        }

        /// How far round they've got: nothing (not started), then 1 for over the line, and one more for each of the three places it's taken past.
        private(set) var passed = 0
        private(set) var clock: Float = 0
        private var last: SIMD2<Float>?

        /// A moment more of it, with them now at `p`.
        mutating func step(_ dt: Float, at p: SIMD2<Float>) -> Event? {
            defer { last = p }
            // (Gone off somewhere else, or stopped for a sandwich: it's forgotten.)
            guard simd_distance(p, HouseBMX.middle) < 44, clock < 300 else {
                passed = 0
                clock = 0
                return nil
            }
            if passed > 0 { clock += dt }
            switch passed {
            case 1 where p.x > HouseBMX.half + 4: passed = 2
            case 2 where p.y > HouseBMX.back - 3 && abs(p.x) < HouseBMX.half: passed = 3
            case 3 where p.x < -HouseBMX.half - 4: passed = 4
            default: break
            }
            guard let last, last.x < HouseBMX.line, p.x >= HouseBMX.line, simd_distance(last, p) < 3,
                  abs(p.y - HouseBMX.home) < HouseBMX.wide / 2 + 0.6 else { return nil }
            let done = passed == 4 ? clock : nil
            passed = 1
            clock = 0
            return done.map { .lapped(seconds: $0) } ?? .began
        }
    }

    /// A lap's time, as it's said: "14.2 seconds", "1 minute 4.0".
    static func time(_ seconds: Float) -> String {
        let tenths = Int((seconds * 10).rounded())
        return tenths >= 600 ? "\(tenths / 600) minute\(tenths >= 1200 ? "s" : "") \(String(format: "%.1f", Float(tenths % 600) / 10))" : "\(String(format: "%.1f", Float(tenths) / 10)) seconds"
    }
}
