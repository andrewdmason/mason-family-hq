import SceneKit

// The bay, west of the town, and the way out to it (Andrew, 2026-11-30: "a
// beach (the bay) over here, and a road leading to a cool beach house called
// the Huzz House"). Bay Rd leaves Kelsey where Palm Ct meets it and winds
// west through the wood to a turning place on the dunes. The Huzz House
// stands there with its back to the water: two floors of white boards and
// teal shutters, a porch across the front, a deck to the west, a boardwalk
// over the sand and a pier out into the bay. On the beach there's a fire
// pit, a net, a few parasols, a lifeguard's chair and a boat pulled up.
//
// Who lives there, and what there is to do about them, is HuzzHouse.swift.
// This file is only the place: where the shore runs, what's sand and what's
// water, what stands where, what's in the way of somebody walking and what
// can be walked on. Like the rest of the land (HouseTown.swift) it's made
// once and never changes.
//
// x is east and z is south, from the middle of the turning circle, as in the
// town. The water's shallow for a few steps and then nobody goes further:
// they wade, they don't swim out.

enum HouseBay {
    // MARK: The plan

    /// Bay Rd's middle, from Kelsey out to its turning place.
    static let road: [SIMD2<Float>] = smooth([
        SIMD2(HouseTown.west - 2.45, HouseTown.palm), SIMD2(-54, 4.6), SIMD2(-66, 1), SIMD2(-78, -6), SIMD2(-90, -14.5), SIMD2(-101, -21), SIMD2(-110.5, -25.2),
    ], every: 1.5)
    static let roadWidth: Float = 4.4
    /// The turning place at the end of it, in front of the house.
    static let turn = SIMD2<Float>(-115.5, -27)
    static let turnRadius: Float = 6.5

    /// Where the land stops, from far off south round to far off north: the water's to the west of it, and north of it at the top.
    static let shore: [SIMD2<Float>] = smooth([
        SIMD2(-230, 520), SIMD2(-185, 330), SIMD2(-160, 190), SIMD2(-152, 110), SIMD2(-153, 55), SIMD2(-155, 15), SIMD2(-154, -10), SIMD2(-151, -32),
        SIMD2(-147, -52), SIMD2(-140, -70), SIMD2(-129, -86), SIMD2(-116, -100), SIMD2(-103, -120), SIMD2(-90, -150), SIMD2(-70, -200), SIMD2(-35, -270),
        SIMD2(30, -360), SIMD2(130, -480),
    ], every: 3)

    /// The middle of the beach: the sand's widest here.
    static let beach = SIMD2<Float>(-150, -38)
    /// The dunes the house stands on: sand, not grass, this far round its middle.
    static let dune = (at: SIMD2<Float>(-127, -36), radius: SIMD2<Float>(27, 23))

    /// The house: its main block and its wing, as lo and hi corners, and how high each is from its floor.
    static let block = HouseGround.Box(lo: SIMD2(-134, -47), hi: SIMD2(-121, -38))
    static let wing = HouseGround.Box(lo: SIMD2(-121, -46), hi: SIMD2(-115, -40))
    static let blockHigh: Float = 6, wingHigh: Float = 3
    /// The porch across the front and the deck down the west side, and how high their boards are.
    static let porch = HouseGround.Box(lo: SIMD2(-135.5, -38), hi: SIMD2(-114.5, -34.5))
    static let deck = HouseGround.Box(lo: SIMD2(-140, -47), hi: SIMD2(-134, -34.5))
    static let deckHigh: Float = 0.45
    /// The front door, in the middle of the main block's south wall.
    static let door = SIMD2<Float>(-127.5, -38)
    /// The pier: out from the sand into the bay, with a square end to it.
    static let pier = HouseGround.Box(lo: SIMD2(-171, -42.2), hi: SIMD2(-149.5, -39.8))
    static let pierEnd = HouseGround.Box(lo: SIMD2(-176, -44.2), hi: SIMD2(-171, -37.8))
    static let pierHigh: Float = 0.5

    /// As far as anyone can walk out here: the wood either side of Bay Rd, the dunes and the beach.
    static let walk = HouseGround.Box(lo: SIMD2(-178, -80), hi: SIMD2(HouseTown.west - 9, 34))
    /// How far into the water anyone wades.
    static let wade: Float = 3.2
    /// How far down they stand in it.
    static let wadeDeep: Float = 0.32

    /// Things on the beach: where each is.
    static let firePit = SIMD2<Float>(-142, -26.5)
    static let net = SIMD2<Float>(-146.5, -14)
    static let lifeguard = SIMD2<Float>(-148.5, -2)
    static let boat = SIMD2<Float>(-146.5, -58.5)
    static let rocks = SIMD2<Float>(-137.5, -72.5)
    static let parasols: [SIMD2<Float>] = [SIMD2(-146.5, -30.5), SIMD2(-144.5, -50.5), SIMD2(-149, -21)]
    /// Luna's easel, on the sand; Juniper's boxes of things growing, by the sun room; and Bex's ramp, on the turning place.
    static let easel = SIMD2<Float>(-148.7, -34.9)
    static let planters = HouseGround.Box(lo: SIMD2(-113.6, -45.4), hi: SIMD2(-110.8, -40.6))
    static let ramp = HouseGround.Box(lo: SIMD2(-118.5, -23.8), hi: SIMD2(-115.9, -21.6))
    /// The ramp as ground: up it from the west, and off the top of it (HouseDirt.swift).
    static let rampShape = HouseDirt.Shape.kicker(at: (ramp.lo + ramp.hi) / 2, yaw: .pi / 2, long: ramp.hi.x - ramp.lo.x, wide: ramp.hi.y - ramp.lo.y, high: 0.95)
    /// The post at the Kelsey end of Bay Rd that says where it goes.
    static let signpost = SIMD2<Float>(HouseTown.west - 5.3, HouseTown.palm + 4.1)

    // MARK: Measuring it

    /// A line through some points, rounded, with a point about every `step` metres.
    static func smooth(_ points: [SIMD2<Float>], every step: Float) -> [SIMD2<Float>] {
        guard points.count > 2 else { return points }
        var out: [SIMD2<Float>] = []
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            let n = max(1, Int((simd_distance(p1, p2) / step).rounded(.up)))
            for k in 0..<n {
                let t = Float(k) / Float(n), t2 = t * t, t3 = t2 * t
                let a: SIMD2<Float> = 2 * p1
                let b: SIMD2<Float> = (p2 - p0) * t
                let c: SIMD2<Float> = (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                let d: SIMD2<Float> = (3 * p1 - p0 - 3 * p2 + p3) * t3
                out.append((a + b + c + d) * 0.5)
            }
        }
        out.append(points[points.count - 1])
        return out
    }

    /// The nearest point of a line to somewhere, how far off it is, and which side it's on (positive: to the right of the way the line goes).
    private static func nearest(_ p: SIMD2<Float>, on line: [SIMD2<Float>]) -> (gap: Float, side: Float) {
        var best: Float = .greatestFiniteMagnitude, side: Float = 1
        for i in 1..<line.count {
            let a = line[i - 1], ab = line[i] - a
            let t = min(max(simd_dot(p - a, ab) / simd_length_squared(ab), 0), 1)
            let gap = simd_distance(p, a + ab * t)
            if gap < best {
                best = gap
                side = ab.x * (p.y - a.y) - ab.y * (p.x - a.x)
            }
        }
        return (best, side)
    }

    /// How far out into the water a point is: positive in the bay, negative on land (by how far it is from the shore).
    static func depth(_ p: SIMD2<Float>) -> Float {
        // (Nowhere near: well inland. The town itself never has to ask.)
        if p.x > -60, p.y > -60 { return -80 }
        let found = nearest(p, on: shore)
        // The shore goes north, and the water's on its left.
        return found.side < 0 ? found.gap : -found.gap
    }

    /// How far a point is from the middle of Bay Rd.
    static func offRoad(_ p: SIMD2<Float>) -> Float { nearest(p, on: road).gap }

    /// How wide the sand is, inland of the shore, abreast of a point: widest at the beach.
    static func sand(at p: SIMD2<Float>) -> Float {
        let far = simd_distance(p, beach) / 42
        return 8 + 11 * exp(-far * far)
    }

    /// On the dunes round the house.
    static func onDune(_ p: SIMD2<Float>, by margin: Float = 0) -> Bool {
        let d = (p - dune.at) / (dune.radius + SIMD2(repeating: margin))
        return simd_length_squared(d) < 1
    }

    /// On the sand: the beach along the shore, or the dunes.
    static func sandy(_ p: SIMD2<Float>) -> Bool {
        let d = depth(p)
        return d <= 0 && (d > -sand(at: p) || onDune(p))
    }

    /// On the boards of the pier.
    static func onPier(_ p: SIMD2<Float>) -> Bool { pier.holds(p) || pierEnd.holds(p) }

    /// Whether somebody on foot can be here, as far as the water goes: on land, on the pier, or only a few steps in.
    static func afoot(_ p: SIMD2<Float>) -> Bool { depth(p) <= wade || onPier(p) }

    /// Whether a tree can stand here: not in the water, on the sand, on the road or round the house.
    static func clear(_ x: Float, _ z: Float) -> Bool {
        // (The town itself is nowhere near any of it.)
        guard x < HouseTown.west - 1 || z < HouseTown.north - 20 else { return true }
        let p = SIMD2(x, z)
        if depth(p) > -(sand(at: p) + 2.5) { return false }
        if onDune(p, by: 3) { return false }
        if offRoad(p) < roadWidth / 2 + 2.6 { return false }
        if simd_distance(p, signpost) < 2.5 { return false }
        return true
    }

    /// Whether a hill can stand here, this wide: not across the shore, and not where anyone walks.
    static func hill(at p: SIMD2<Float>, radius: Float) -> Bool {
        if abs(depth(p)) < radius + 14 { return false }
        let gap = hypot(max(walk.lo.x - p.x, p.x - walk.hi.x, 0), max(walk.lo.y - p.y, p.y - walk.hi.y, 0))
        return gap > radius + 18
    }

    /// The floors out here that are raised off the ground: the porch, the deck and the pier.
    static let platforms: [(box: HouseGround.Box, high: Float)] = [(porch, deckHigh), (deck, deckHigh), (block, deckHigh), (pier, pierHigh), (pierEnd, pierHigh)]

    /// What's in the way of somebody walking: the house's walls and what's in it, and what stands on the beach.
    static let ground: (posts: [HouseGround.Post], boxes: [HouseGround.Box]) = {
        var posts: [HouseGround.Post] = [], boxes: [HouseGround.Box] = [wing] + walls.map(\.box) + furniture
        posts.append(.init(at: firePit, radius: 0.75))
        for s: Float in [-1, 1] { posts.append(.init(at: net + SIMD2(0, s * 4.2), radius: 0.16)) }
        posts.append(.init(at: lifeguard, radius: 0.8))
        boxes.append(.init(lo: boat - SIMD2(0.8, 1.9), hi: boat + SIMD2(0.8, 1.9)))
        for parasol in parasols { posts.append(.init(at: parasol, radius: 0.14)) }
        for rock in rockSpots { posts.append(.init(at: rocks + rock.at, radius: rock.size * 0.8)) }
        posts.append(.init(at: signpost, radius: 0.2))
        posts.append(.init(at: easel + SIMD2(0.3, 0), radius: 0.5))
        // (Her ramp's no wall: it's ridden up, and off the top of. `rampShape`.)
        boxes += [planters]
        // The posts the porch roof stands on.
        for x: Float in [-131.4, -123.6] { posts.append(.init(at: SIMD2(x, porch.hi.y - 0.2), radius: 0.12)) }
        return (posts, boxes)
    }()

    private static let rockSpots: [(at: SIMD2<Float>, size: Float)] = [
        (SIMD2(0, 0), 1.3), (SIMD2(2.1, -0.9), 0.9), (SIMD2(-1.9, -1.2), 1.0), (SIMD2(0.9, -2.6), 1.15), (SIMD2(-2.6, 1.3), 0.7), (SIMD2(3.1, 1.4), 0.6),
    ]

    // MARK: The land

    private static let sandY: Float = -0.0375, waterY: Float = -0.035, shallowY: Float = -0.033, foamY: Float = -0.031

    /// Everything out here that's always there.
    static func land() -> SCNNode {
        let land = SCNNode()
        land.name = "bay"
        for part in [water(), sands(), way(), house(), jetty(), seaside()] { land.addChildNode(part) }
        return land
    }

    /// Which way the water is from each point of the shore.
    private static let seaward: [SIMD2<Float>] = shore.indices.map { i in
        let a = shore[max(i - 1, 0)], b = shore[min(i + 1, shore.count - 1)]
        let along = simd_normalize(b - a)
        return SIMD2(along.y, -along.x)
    }

    /// A band along the shore: from `near` metres out to sea to `far` (negative: inland), at each point of it.
    /// (`lift`: how much higher its far edge is than its near one. The water's is a little, far out, so it
    /// never flickers with the ground under it from a long way off.)
    private static func band(near: (Int) -> Float, far: (Int) -> Float, lift: Float = 0) -> SCNGeometry {
        var vertices: [SCNVector3] = [], indices: [Int32] = []
        for i in shore.indices {
            for (n, reach) in [near(i), far(i)].enumerated() {
                let p = shore[i] + seaward[i] * reach
                vertices.append(SCNVector3(p.x, n == 1 ? lift : 0, p.y))
            }
        }
        for i in 0..<(shore.count - 1) {
            let a = Int32(i * 2), b = Int32((i + 1) * 2)
            indices += [a, b, a + 1, b, b + 1, a + 1]
        }
        return HouseTown.flatGeometry(vertices, faceUp(vertices, indices))
    }

    /// The same triangles, each turned to face the sky: what faces down is lit as if from underneath.
    private static func faceUp(_ vertices: [SCNVector3], _ indices: [Int32]) -> [Int32] {
        var out = indices
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = SIMD3<Float>(vertices[Int(indices[t])]), b = SIMD3<Float>(vertices[Int(indices[t + 1])]), c = SIMD3<Float>(vertices[Int(indices[t + 2])])
            if simd_cross(b - a, c - a).y < 0 { out.swapAt(t + 1, t + 2) }
        }
        return out
    }

    private static func laid(_ geometry: SCNGeometry, _ material: SCNMaterial, _ y: Float) -> SCNNode {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position.y = SCNFloat(y)
        node.castsShadow = false
        return node
    }

    private static func water() -> SCNNode {
        let holder = SCNNode()
        holder.addChildNode(laid(band(near: { _ in 0 }, far: { _ in 900 }, lift: 1.2), HouseTown.flat("3f9fd0"), waterY))
        // Paler where it's shallow, and a line of foam where it meets the sand, coming and going.
        holder.addChildNode(laid(band(near: { _ in 0 }, far: { _ in 7 }), HouseTown.flat("6cc4e2"), shallowY))
        let foam = laid(band(near: { _ in -0.25 }, far: { _ in 0.75 }), HouseTown.flat("fdfdf6"), foamY)
        foam.name = "foam"
        let wash = SCNAction.sequence([.fadeOpacity(to: 0.35, duration: 2.1), .fadeOpacity(to: 1, duration: 2.1)])
        wash.timingMode = .easeInEaseOut
        foam.runAction(.repeatForever(wash))
        holder.addChildNode(foam)
        return holder
    }

    private static func sands() -> SCNNode {
        let holder = SCNNode()
        let dry = HouseTown.flat("f3e3b3"), wet = HouseTown.flat("e2cf9c")
        holder.addChildNode(laid(band(near: { _ in 0.4 }, far: { -sand(at: shore[$0]) }), dry, sandY))
        holder.addChildNode(laid(band(near: { _ in 0.4 }, far: { _ in -2.4 }), wet, sandY + 0.0012))
        // The dunes round the house.
        var vertices: [SCNVector3] = [SCNVector3(dune.at.x, 0, dune.at.y)], indices: [Int32] = []
        let around = 48
        for i in 0..<around {
            let a = Float(i) / Float(around) * 2 * .pi
            // (A little uneven, so it isn't a plate.)
            let k = 1 + 0.06 * sin(a * 5) + 0.04 * cos(a * 3)
            vertices.append(SCNVector3(dune.at.x + cos(a) * dune.radius.x * k, 0, dune.at.y + sin(a) * dune.radius.y * k))
            indices += [0, Int32(1 + i), Int32(1 + (i + 1) % around)]
        }
        holder.addChildNode(laid(HouseTown.flatGeometry(vertices, faceUp(vertices, indices)), dry, sandY))
        // Tufts of dune grass about the edges of it.
        var rng = MathRNG(seed: 0xD00E)
        let tuft = MathMat.color("8fb86a"), pale = MathMat.color("b7cf86")
        let tufts = SCNNode()
        for _ in 0..<70 {
            let a = rng.unit() * 2 * .pi, k = 0.72 + rng.unit() * 0.3
            let p = dune.at + SIMD2(cos(a) * dune.radius.x, sin(a) * dune.radius.y) * k
            guard depth(p) < -3, offRoad(p) > roadWidth / 2 + 1, simd_distance(p, turn) > turnRadius + 1, !porch.holds(p, by: 1.5), !deck.holds(p, by: 1.5),
                  !block.holds(p, by: 1), !wing.holds(p, by: 1), abs(p.x - door.x) > 2.2 || p.y < porch.hi.y || p.y > turn.y else { continue }
            for blade in 0..<4 {
                let lean = (Float(blade) - 1.5) * 0.22, high = 0.45 + rng.unit() * 0.35
                let leaf = MathShape.box(0.06, high, 0.06, blade % 2 == 0 ? tuft : pale)
                leaf.eulerAngles = SCNVector3(SCNFloat(rng.unit() * 0.3 - 0.15), 0, SCNFloat(lean))
                tufts.add(leaf, p.x + lean * 0.5, high / 2 - 0.02, p.y + (rng.unit() - 0.5) * 0.2)
            }
        }
        let grown = tufts.flattenedClone()
        grown.castsShadow = false
        holder.addChildNode(grown)
        return holder
    }

    /// Bay Rd, its turning place, its name and the post at the town end of it.
    private static func way() -> SCNNode {
        let holder = SCNNode()
        let verge = HouseTown.flat("e9dfc4"), tar = HouseTown.flat("6d717c"), paint = HouseTown.flat("f6efd9")
        let named = SIMD2<Float>(-72, -2.2)
        holder.addChildNode(laid(HouseTown.ribbon(road, width: roadWidth + 1.3, closed: false), verge, HouseTown.walkY + 0.0005))
        holder.addChildNode(laid(HouseTown.ribbon(road, width: roadWidth, closed: false), tar, HouseTown.roadY + 0.0005))
        holder.addChildNode(laid(HouseTown.dashes(road, closed: false) { simd_distance($0, named) > 8 && simd_distance($0, turn) > turnRadius + 1 && $0.x < HouseTown.west - 5 },
                                 paint, HouseTown.paintY + 0.0005))
        for (radius, material, y) in [(turnRadius + 0.65, verge, HouseTown.walkY + 0.0005), (turnRadius, tar, HouseTown.roadY + 0.0005)] {
            let disc = MathShape.cylinder(radius, 0.002, material, segments: 40)
            disc.castsShadow = false
            holder.add(disc, turn.x, y, turn.y)
        }
        // Its name, painted on it where it runs straightest, reading from the town.
        let before = road.min { simd_distance($0, named + SIMD2(4, 0)) < simd_distance($1, named + SIMD2(4, 0)) } ?? named
        let after = road.min { simd_distance($0, named - SIMD2(4, 0)) < simd_distance($1, named - SIMD2(4, 0)) } ?? named
        let east = simd_normalize(before - after)
        let painted = HouseTown.name("BAY RD")
        painted.position = SCNVector3(named.x, HouseTown.paintY + 0.003, (before.y + after.y) / 2)
        painted.eulerAngles.y = SCNFloat(atan2(-east.y, east.x))
        painted.scale = SCNVector3(0.8, 0.8, 0.8)
        holder.addChildNode(painted)
        // The path from the turning place up to the porch steps.
        let foot = SIMD2<Float>(door.x, porch.hi.y + 0.95), from = turn + simd_normalize(foot - turn) * (turnRadius - 0.3)
        holder.addChildNode(laid(HouseTown.ribbon([from, foot], width: 1.7, closed: false), HouseTown.flat("d9c9a0"), HouseTown.walkY + 0.001))
        // A post where it leaves Kelsey, with two boards on, facing whoever's looking.
        let post = SCNNode()
        let teal = MathMat.color("2f9c95")
        let top = MathMat.sign("Huzz House", ink: "fffaf0", paper: "2f9c95", width: 512, height: 96)
        let under = MathMat.sign("The Bay", ink: "fffaf0", paper: "3f7fb5", width: 512, height: 96)
        let blue = MathMat.color("3f7fb5")
        post.add(MathShape.faced(2.5, 0.48, 0.08, [top, teal, teal, teal, teal, teal]), -0.5, 2.3, 0)
        post.add(MathShape.faced(2.0, 0.44, 0.08, [under, blue, blue, blue, blue, blue]), -0.3, 1.75, 0)
        post.add(MathShape.box(0.13, 2.6, 0.13, MathMat.color("8a5a3a")), 0.6, 1.3, -0.11)
        holder.add(post, signpost.x, 0, signpost.y, ry: .pi / 4)
        return holder
    }

    // MARK: The house

    /// What comes off the house while whoever's playing is inside it (the floor upstairs, the roof, the roof over the
    /// porch), and the ground floor's walls, a side at a time: whole, or cut down to a stub where it's between them
    /// and whoever's looking (HouseStage.showHuzz).
    static let upperName = "bay-upper"
    static let sides = ["n", "e", "s", "w"]
    static func wallName(_ side: String, low: Bool = false) -> String { "bay-\(low ? "stub" : "wall")-\(side)" }
    /// How high the ground floor is, how high a wall's stub, how thick the walls, and how wide the front doorway.
    static let storey: Float = 3, stub: Float = 0.9, wall: Float = 0.3, doorWide: Float = 1.7

    /// The ground floor's walls, as strips of ground: the south one in two, with the doorway between.
    static let walls: [(side: String, box: HouseGround.Box)] = {
        let lo = block.lo, hi = block.hi, t = wall
        return [("n", .init(lo: lo, hi: SIMD2(hi.x, lo.y + t))), ("w", .init(lo: lo, hi: SIMD2(lo.x + t, hi.y))),
                ("e", .init(lo: SIMD2(hi.x - t, lo.y), hi: hi)),
                ("s", .init(lo: SIMD2(lo.x, hi.y - t), hi: SIMD2(door.x - doorWide / 2, hi.y))),
                ("s", .init(lo: SIMD2(door.x + doorWide / 2, hi.y - t), hi: hi))]
    }()

    /// What stands on the floor indoors and is in the way: the sofa, the low table, the kitchen's counters and its
    /// island, the fridge, the long table and its benches, the stairs, the bookshelf, Nana's chair, the drums.
    static let furniture: [HouseGround.Box] = [
        .init(lo: SIMD2(-133.7, -44.2), hi: SIMD2(-132.5, -40.4)), .init(lo: SIMD2(-131.9, -42.75), hi: SIMD2(-130.5, -41.85)),
        .init(lo: SIMD2(-128.1, -46.7), hi: SIMD2(-122.6, -46.0)), .init(lo: SIMD2(-126.7, -44.7), hi: SIMD2(-124.5, -43.75)),
        .init(lo: SIMD2(-129.2, -46.7), hi: SIMD2(-128.25, -45.9)), .init(lo: SIMD2(-126.8, -41.5), hi: SIMD2(-122.4, -39.3)),
        .init(lo: SIMD2(-122.5, -46.7), hi: SIMD2(-121.3, -43.2)), .init(lo: SIMD2(-130.6, -38.75), hi: SIMD2(-128.6, -38.3)),
        .init(lo: SIMD2(-132.1, -39.9), hi: SIMD2(-131.1, -38.9)), .init(lo: SIMD2(-133.7, -46.7), hi: SIMD2(-132.2, -45.4)),
    ]

    /// Things indoors to look at, each from where they'd stand to: what it is, and where.
    static let looks: [(id: String, label: String, at: SIMD2<Float>)] = [
        ("fridge", "Read the fridge", SIMD2(-128.7, -45.4)), ("stairs", "Read the sign", SIMD2(-123.1, -42.8)),
        ("trophy", "Look at the trophy", SIMD2(-132.9, -39.3)), ("shelf", "Look at the bookshelf", SIMD2(-129.6, -39.3)),
        ("drums", "Hit the drums", SIMD2(-132.2, -44.9)),
    ]

    /// The Huzz House. Outside it's all there. Step in at the front door and the roof and the floor upstairs come away,
    /// the walls in the way come down, and there's the one big room: sofa, kitchen, the long table, the stairs nobody's
    /// allowed up.
    private static func house() -> SCNNode {
        let all = SCNNode(), shell = SCNNode(), upper = SCNNode(), inside = SCNNode()
        var whole: [String: SCNNode] = [:], cut: [String: SCNNode] = [:]
        for side in sides { whole[side] = SCNNode(); cut[side] = SCNNode() }
        let base = deckHigh
        let board = MathMat.color("fbf6ea"), trim = MathMat.color("2f9c95"), roofing = MathMat.color("4a7fa8"), wood = MathMat.color("c8a36b"), dark = MathMat.color("a17c4a")
        let frame = MathMat.color("ffffff"), glass = MathMat.color("a9d6ef"), coral = MathMat.color("f0705a"), stone = MathMat.color("d9d2c0")
        func put(_ into: SCNNode, _ w: Float, _ h: Float, _ l: Float, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) { into.add(MathShape.box(w, h, l, m), x, y, z) }

        let lo = block.lo, hi = block.hi, wide = hi.x - lo.x, deep = hi.y - lo.y, mx = (lo.x + hi.x) / 2, mz = (lo.y + hi.y) / 2
        // Its floor: a low plinth, level with the porch, boarded.
        put(shell, wide, base, deep, stone, mx, base / 2, mz)
        put(shell, wide - 0.2, 0.02, deep - 0.2, MathMat.color("dcc096"), mx, base + 0.01, mz)

        // The ground floor's walls: each whole, and as the stub it's cut down to.
        for (side, box) in walls {
            let w = box.hi.x - box.lo.x, d = box.hi.y - box.lo.y, x = (box.lo.x + box.hi.x) / 2, z = (box.lo.y + box.hi.y) / 2
            put(whole[side]!, w, storey, d, board, x, base + storey / 2, z)
            put(cut[side]!, w, stub, d, board, x, base + stub / 2, z)
            put(cut[side]!, w + 0.04, 0.06, d + 0.04, trim, x, base + stub + 0.03, z)
        }
        // Over the doorway, and the boards at the corners (the north pair with the north wall, the south with the south).
        put(whole["s"]!, doorWide, storey - 2.35, wall, board, door.x, base + 2.35 + (storey - 2.35) / 2, hi.y - wall / 2)
        for (side, z) in [("n", lo.y), ("s", hi.y)] { for x in [lo.x, hi.x] { put(whole[side]!, 0.32, storey, 0.32, trim, x, base + storey / 2, z) } }

        /// A window in a wall that faces south or (`back`) north, with shutters.
        func window(_ into: SCNNode, _ x: Float, _ y: Float, back: Bool = false) {
            let z = back ? lo.y : hi.y, out: Float = back ? -1 : 1
            put(into, 1.5, 1.4, 0.1, frame, x, y, z + out * 0.03)
            put(into, 1.3, 1.2, 0.1, glass, x, y, z + out * 0.06)
            put(into, 0.06, 1.2, 0.1, frame, x, y, z + out * 0.08)
            for s: Float in [-1, 1] { put(into, 0.42, 1.4, 0.08, trim, x + s * 0.98, y, z + out * 0.05) }
        }
        /// And in one that faces east or west.
        func sideWindow(_ into: SCNNode, _ z: Float, _ y: Float, west: Bool) {
            let x = west ? lo.x : hi.x, out: Float = west ? -1 : 1
            put(into, 0.1, 1.4, 1.5, frame, x + out * 0.03, y, z)
            put(into, 0.1, 1.2, 1.3, glass, x + out * 0.06, y, z)
            for s: Float in [-1, 1] { put(into, 0.08, 1.4, 0.42, trim, x + out * 0.05, y, z + s * 0.98) }
        }
        let low = base + 1.55, high = base + 4.55
        for x in [mx - 4.2, mx + 4.2] {
            window(whole["s"]!, x, low)
            window(whole["n"]!, x, low, back: true)
            // A box of flowers under each window at the front.
            put(whole["s"]!, 1.6, 0.26, 0.34, dark, x, low - 0.9, hi.y + 0.2)
            for (i, hex) in ["f08ab0", "ffd23a", "f0705a", "ffffff", "f08ab0"].enumerated() {
                whole["s"]!.add(MathShape.sphere(0.13, MathMat.color(hex), segments: 8), x - 0.6 + Float(i) * 0.3, low - 0.68, hi.y + 0.2)
            }
        }
        for z in [mz - 2.2, mz + 2.2] { sideWindow(whole["w"]!, z, low, west: true) }
        // The front door: its frame, the door itself standing open into the room, a lamp over it and a mat.
        for s: Float in [-1, 1] { put(whole["s"]!, 0.12, 2.4, 0.36, frame, door.x + s * (doorWide / 2 - 0.06), base + 1.2, hi.y - wall / 2) }
        put(whole["s"]!, doorWide, 0.12, 0.36, frame, door.x, base + 2.38, hi.y - wall / 2)
        put(inside, 0.08, 2.2, 1.3, coral, door.x - doorWide / 2 + 0.06, base + 1.1, hi.y - wall - 0.65)
        whole["s"]!.add(MathShape.sphere(0.16, MathMat.color("fff1b8", glow: 0.9), segments: 10), door.x, base + 2.75, hi.y + 0.2)
        put(shell, 1.3, 0.03, 0.75, MathMat.color("3f7fb5"), door.x, base + 0.02, hi.y + 0.6)

        // Upstairs, and the roof: all of it comes away while somebody's inside.
        let up = base + storey, rest = blockHigh - storey
        put(upper, wide, rest, deep, board, mx, up + rest / 2, mz)
        for x in [lo.x, hi.x] { for z in [lo.y, hi.y] { put(upper, 0.3, rest, 0.3, trim, x, up + rest / 2, z) } }
        put(upper, wide + 0.3, 0.22, deep + 0.3, trim, mx, up, mz)
        put(upper, wide + 0.5, 0.25, deep + 0.5, frame, mx, base + blockHigh + 0.12, mz)
        let gable = PlatformBezierPath()
        let half = CGFloat(deep / 2 + 0.55)
        gable.move(to: CGPoint(x: -half, y: 0))
        gable.addLine(to: CGPoint(x: half, y: 0))
        gable.addLine(to: CGPoint(x: 0, y: 2.7))
        gable.close()
        let roof = SCNShape(path: gable, extrusionDepth: CGFloat(wide + 0.9))
        roof.materials = [roofing]
        upper.add(SCNNode(geometry: roof), mx, base + blockHigh + 0.24, mz, ry: .pi / 2)
        put(upper, 0.9, 1.9, 0.9, MathMat.color("c96a52"), lo.x + 2.2, base + blockHigh + 1.6, mz - 1.4)
        put(upper, 1.1, 0.16, 1.1, stone, lo.x + 2.2, base + blockHigh + 2.6, mz - 1.4)
        for x in [mx - 4.2, mx, mx + 4.2] { window(upper, x, high); window(upper, x, high, back: true) }
        for z in [mz - 2.2, mz + 2.2] { sideWindow(upper, z, high, west: false); sideWindow(upper, z, high, west: true) }

        // The wing: one floor, shut, with a terrace on its roof.
        let wlo = wing.lo, whi = wing.hi, wx = (wlo.x + whi.x) / 2, wz = (wlo.y + whi.y) / 2, ww = whi.x - wlo.x, wd = whi.y - wlo.y
        put(shell, ww, base, wd, stone, wx, base / 2, wz)
        put(shell, ww, wingHigh, wd, board, wx, base + wingHigh / 2, wz)
        put(shell, ww + 0.4, 0.2, wd + 0.4, wood, wx, base + wingHigh + 0.1, wz)
        // (A wall of glass to the south and the east: the sun room.)
        for x in [wx - 1.5, wx + 1.5] {
            put(shell, 2.3, 2.0, 0.1, frame, x, base + 1.5, whi.y + 0.03)
            put(shell, 2.1, 1.8, 0.1, glass, x, base + 1.5, whi.y + 0.06)
        }
        for z in [wz - 1.5, wz + 1.5] {
            put(shell, 0.1, 2.0, 2.3, frame, whi.x + 0.03, base + 1.5, z)
            put(shell, 0.1, 1.8, 2.1, glass, whi.x + 0.06, base + 1.5, z)
        }
        let top = base + wingHigh + 0.2
        // A rail round the terrace, and two chairs.
        for x in stride(from: wlo.x, through: whi.x, by: 1.5) { for z in [wlo.y, whi.y] { put(shell, 0.08, 0.9, 0.08, frame, x, top + 0.45, z) } }
        for z in stride(from: wlo.y, through: whi.y, by: 1.5) { put(shell, 0.08, 0.9, 0.08, frame, whi.x, top + 0.45, z) }
        for z in [wlo.y, whi.y] { put(shell, ww, 0.08, 0.08, frame, wx, top + 0.9, z) }
        put(shell, 0.08, 0.08, wd, frame, whi.x, top + 0.9, wz)
        for z in [wz - 1.3, wz + 1.3] {
            put(shell, 0.7, 0.12, 1.5, MathMat.color("fffaf0"), wx - 1.3, top + 0.35, z)
            put(shell, 0.7, 0.5, 0.12, MathMat.color("fffaf0"), wx - 1.3, top + 0.55, z - 0.7)
        }

        // The porch across the front: boards, steps down in front of the door, and a roof over the middle of it on posts.
        func boards(_ box: HouseGround.Box, _ highAt: Float) {
            let w = box.hi.x - box.lo.x, d = box.hi.y - box.lo.y
            put(shell, w, highAt, d, wood, (box.lo.x + box.hi.x) / 2, highAt / 2, (box.lo.y + box.hi.y) / 2)
            // (A darker line between every few boards.)
            var x = box.lo.x + 0.9
            while x < box.hi.x - 0.2 {
                put(shell, 0.04, 0.012, d, dark, x, highAt + 0.004, (box.lo.y + box.hi.y) / 2)
                x += 0.9
            }
        }
        boards(porch, base)
        boards(deck, base)
        put(shell, 3.2, 0.3, 0.45, wood, door.x, 0.15, porch.hi.y + 0.22)
        put(shell, 3.2, 0.15, 0.45, wood, door.x, 0.075, porch.hi.y + 0.67)
        let eave = base + 2.95
        put(upper, 8.4, 0.18, 3.7, roofing, door.x, eave + 0.09, (porch.lo.y + porch.hi.y) / 2 + 0.1)
        for x: Float in [-131.4, -123.6] { put(shell, 0.2, eave - base, 0.2, frame, x, base + (eave - base) / 2, porch.hi.y - 0.2) }
        // Its name over the porch, for anyone coming up the road.
        let name = MathMat.sign("HUZZ HOUSE", ink: "fffaf0", paper: "f0705a", size: 118, width: 1024, height: 192)
        upper.add(MathShape.faced(6.2, 1.15, 0.14, [name, coral, coral, coral, coral, coral]), door.x, eave + 0.8, porch.hi.y - 0.1)
        // A rail along the porch either side of the steps, and round the deck's outer edges.
        func rail(from a: SIMD2<Float>, to b: SIMD2<Float>) {
            let long = simd_distance(a, b), n = max(1, Int((long / 1.4).rounded()))
            for i in 0...n {
                let p = a + (b - a) * (Float(i) / Float(n))
                put(shell, 0.08, 0.85, 0.08, frame, p.x, base + 0.42, p.y)
            }
            let across = abs(b.x - a.x) > abs(b.y - a.y)
            put(shell, across ? long : 0.08, 0.08, across ? 0.08 : long, frame, (a.x + b.x) / 2, base + 0.85, (a.y + b.y) / 2)
        }
        rail(from: SIMD2(porch.lo.x, porch.hi.y), to: SIMD2(door.x - 1.9, porch.hi.y))
        rail(from: SIMD2(door.x + 1.9, porch.hi.y), to: SIMD2(porch.hi.x, porch.hi.y))
        rail(from: SIMD2(porch.hi.x, porch.hi.y), to: SIMD2(porch.hi.x, porch.lo.y))
        rail(from: SIMD2(deck.lo.x, deck.lo.y), to: SIMD2(deck.hi.x, deck.lo.y))
        rail(from: SIMD2(deck.lo.x, deck.lo.y), to: SIMD2(deck.lo.x, -43.2))
        rail(from: SIMD2(deck.lo.x, -38.8), to: SIMD2(deck.lo.x, deck.hi.y))
        rail(from: SIMD2(deck.lo.x, deck.hi.y), to: SIMD2(porch.lo.x, deck.hi.y))
        // A rocking chair on the porch (Nana's) and a swing seat the other side of the door.
        put(shell, 0.8, 0.1, 0.75, dark, -131.6, base + 0.5, -36.6)
        put(shell, 0.8, 0.95, 0.1, dark, -131.6, base + 0.95, -36.95)
        for s: Float in [-1, 1] { put(shell, 0.08, 0.08, 1.1, dark, -131.6 + s * 0.36, base + 0.06, -36.55) }
        put(shell, 1.9, 0.1, 0.7, MathMat.color("fffaf0"), -119.2, base + 0.55, -36.7)
        put(shell, 1.9, 0.7, 0.1, MathMat.color("fffaf0"), -119.2, base + 0.9, -37.05)
        put(shell, 1.7, 0.14, 0.6, MathMat.color("7fd0c8"), -119.2, base + 0.66, -36.65)
        // On the deck: a table with a jug on it, a hammock between two posts, and boards to ride leant on the wall.
        shell.add(MathShape.cylinder(0.75, 0.08, MathMat.color("fffaf0"), segments: 20), -137.2, base + 0.78, -44.6)
        shell.add(MathShape.cylinder(0.07, 0.78, frame, segments: 8), -137.2, base + 0.39, -44.6)
        shell.add(MathShape.cylinder(0.13, 0.3, MathMat.color("ffd23a"), segments: 10), -137.1, base + 0.97, -44.5)
        for z: Float in [-37.3, -41.1] { put(shell, 0.14, 1.5, 0.14, dark, -138.9, base + 0.75, z) }
        put(shell, 0.9, 0.06, 3.5, MathMat.color("f08ab0"), -138.9, base + 0.78, -39.2)
        for (i, hex) in ["ffd23a", "f0705a", "3fb6b0"].enumerated() {
            let surf = MathShape.sphere(1, MathMat.color(hex), segments: 14)
            surf.scale = SCNVector3(0.3, 1.15, 0.05)
            surf.eulerAngles.z = 0.16
            shell.add(surf, lo.x - 0.28, base + 1.15, -45.6 + Float(i) * 0.85, ry: .pi / 2)
        }
        // Lights strung along the front of the porch roof.
        for i in 0...16 {
            let t = Float(i) / 16, sag = sin(t * .pi) * 0.22
            let hexes = ["ffd23a", "f08ab0", "7fd0c8", "fff1b8"]
            upper.add(MathShape.sphere(0.07, MathMat.color(hexes[i % hexes.count], glow: 0.8), segments: 6), door.x - 4.1 + t * 8.2, eave - 0.06 - sag, porch.hi.y - 0.02)
        }
        // A mailbox by the path.
        put(shell, 0.1, 1.0, 0.1, dark, door.x + 2.4, 0.5, porch.hi.y + 2.2)
        put(shell, 0.32, 0.26, 0.5, coral, door.x + 2.4, 1.1, porch.hi.y + 2.2)

        furnish(inside, base)

        func made(_ node: SCNNode, _ name: String? = nil, shadows: Bool = true) -> SCNNode {
            let flat = node.flattenedClone()
            flat.castsShadow = shadows
            flat.name = name
            return flat
        }
        all.addChildNode(made(shell))
        all.addChildNode(made(inside))
        all.addChildNode(made(upper, upperName))
        for side in sides {
            all.addChildNode(made(whole[side]!, wallName(side)))
            // (The stubs are out of sight until somebody's inside: HouseStage.showHuzz.)
            let stubs = made(cut[side]!, wallName(side, low: true), shadows: false)
            stubs.isHidden = true
            all.addChildNode(stubs)
        }
        // (Kept apart from what's made one thing: a cone flattened with the rest comes out black.)
        all.addChildNode(parasol(at: SIMD3(wx + 0.6, top, wz), colours: ("f0705a", "fffaf0"), high: 2.3))
        return all
    }

    /// Indoors: one big room. A sofa and a rug by the west wall with the drums in the corner, the kitchen along the
    /// north wall with its island, the long table everybody eats at, the stairs in the far corner, and Nana's chair
    /// by the door where she can see who comes in.
    private static func furnish(_ inside: SCNNode, _ base: Float) {
        func c(_ hex: String) -> SCNMaterial { MathMat.color(hex) }
        func put(_ w: Float, _ h: Float, _ l: Float, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) { inside.add(MathShape.box(w, h, l, m), x, base + y, z) }
        let north = block.lo.y + wall, south = block.hi.y - wall
        let wood = c("b98a55"), white = c("fffaf0"), steel = c("b9c2c9")
        // The rug, the sofa along the west wall, two beanbags and a low table with last night's pizza box on it.
        put(4.6, 0.02, 3.4, c("3fb6b0"), -130.9, 0.03, -42.3)
        put(4.0, 0.022, 2.8, c("7fd0c8"), -130.9, 0.035, -42.3)
        put(0.95, 0.45, 3.6, c("f0705a"), -133.1, 0.225, -42.3)
        put(0.3, 0.95, 3.6, c("e0604c"), -133.5, 0.475, -42.3)
        for z: Float in [-44.2, -40.4] { put(1.1, 0.65, 0.25, c("e0604c"), -133.1, 0.325, z) }
        for (i, hex) in ["ffd23a", "fffaf0", "3fb6b0"].enumerated() { put(0.5, 0.4, 0.5, c(hex), -133.2, 0.62, -43.4 + Float(i) * 1.1) }
        for (x, z, hex) in [(Float(-129.2), Float(-43.6), "ffd23a"), (-129.4, -41.0, "8f7fe0")] {
            let bag = MathShape.sphere(0.55, c(hex), segments: 12)
            bag.scale = SCNVector3(1, 0.62, 1)
            inside.add(bag, x, base + 0.3, z)
        }
        put(1.4, 0.4, 0.9, wood, -131.2, 0.2, -42.3)
        put(0.6, 0.06, 0.6, c("e9dfc4"), -131.3, 0.43, -42.2)
        // The television on the north wall, and the drums in the corner.
        put(2.2, 1.25, 0.08, c("20242c"), -130.9, 1.75, north + 0.06)
        put(2.0, 1.05, 0.02, c("3f7fb5"), -130.9, 1.75, north + 0.11)
        put(1.6, 0.4, 0.4, wood, -130.9, 0.2, north + 0.25)
        inside.add(MathShape.cylinder(0.42, 0.5, c("e0362f"), segments: 14), -133.0, base + 0.45, -46.1)
        inside.add(MathShape.cylinder(0.26, 0.3, c("e0362f"), segments: 12), -132.5, base + 0.75, -45.75)
        inside.add(MathShape.cylinder(0.3, 0.35, c("e0362f"), segments: 12), -133.3, base + 0.5, -45.65)
        inside.add(MathShape.cylinder(0.33, 0.02, c("f6d36b"), segments: 14), -132.45, base + 1.2, -46.3)
        inside.add(MathShape.cylinder(0.02, 1.2, steel, segments: 6), -132.45, base + 0.6, -46.3)
        // The fridge, with everybody's notes on its door.
        put(0.95, 1.95, 0.8, c("bfe6e0"), -128.72, 0.975, north + 0.4)
        put(0.06, 0.5, 0.04, steel, -128.4, 1.2, north + 0.82)
        for (i, hex) in ["ffd23a", "f08ab0", "fffaf0", "8f7fe0", "ffd23a", "f0705a"].enumerated() {
            put(0.22, 0.22, 0.02, c(hex), -129.0 + Float(i % 3) * 0.26, 1.5 - Float(i / 3) * 0.3, north + 0.81)
        }
        // The kitchen along the north wall: cupboards with a worktop, a stove, a sink, shelves over them.
        put(5.5, 0.9, 0.7, white, -125.35, 0.45, north + 0.35)
        put(5.6, 0.06, 0.76, wood, -125.35, 0.93, north + 0.36)
        put(0.9, 0.04, 0.6, c("20242c"), -126.6, 0.97, north + 0.36)
        for (dx, dz) in [(Float(-0.2), Float(-0.14)), (0.2, -0.14), (-0.2, 0.14), (0.2, 0.14)] {
            inside.add(MathShape.cylinder(0.11, 0.02, c("5a5f6a"), segments: 10), -126.6 + dx, base + 1.0, north + 0.36 + dz)
        }
        inside.add(MathShape.cylinder(0.2, 0.3, c("e0362f"), segments: 12), -126.8, base + 1.15, north + 0.22)
        put(0.8, 0.03, 0.5, steel, -124.4, 0.975, north + 0.36)
        put(0.05, 0.3, 0.05, steel, -124.4, 1.12, north + 0.12)
        put(5.5, 0.06, 0.32, wood, -125.35, 1.9, north + 0.18)
        for (i, hex) in ["ffd23a", "f0705a", "3fb6b0", "fffaf0", "f08ab0", "8f7fe0", "ffd23a", "3fb6b0"].enumerated() {
            inside.add(MathShape.cylinder(0.11, 0.26, c(hex), segments: 8), -127.7 + Float(i) * 0.64, base + 2.06, north + 0.18)
        }
        // The island, with three stools and a cake nobody's allowed to touch.
        put(2.2, 0.9, 0.95, white, -125.6, 0.45, -44.22)
        put(2.4, 0.06, 1.1, wood, -125.6, 0.93, -44.22)
        inside.add(MathShape.cylinder(0.32, 0.18, c("f08ab0"), segments: 16), -125.2, base + 1.05, -44.2)
        inside.add(MathShape.cylinder(0.33, 0.04, white, segments: 16), -125.2, base + 1.16, -44.2)
        inside.add(MathShape.sphere(0.06, c("e0362f"), segments: 8), -125.2, base + 1.22, -44.2)
        for i in 0..<3 {
            inside.add(MathShape.cylinder(0.2, 0.06, c("f0705a"), segments: 12), -126.3 + Float(i) * 0.7, base + 0.62, -43.35)
            inside.add(MathShape.cylinder(0.04, 0.6, steel, segments: 6), -126.3 + Float(i) * 0.7, base + 0.3, -43.35)
        }
        // The long table, a bench down each side, and nine places laid.
        put(4.4, 0.08, 1.2, wood, -124.6, 0.76, -40.4)
        for x: Float in [-126.6, -122.6] { for z: Float in [-40.85, -39.95] { put(0.1, 0.72, 0.1, wood, x, 0.36, z) } }
        for z: Float in [-41.3, -39.5] { put(4.0, 0.08, 0.36, wood, -124.6, 0.45, z); for x: Float in [-126.3, -122.9] { put(0.08, 0.42, 0.3, wood, x, 0.21, z) } }
        for i in 0..<4 { for z: Float in [-40.75, -40.05] {
            inside.add(MathShape.cylinder(0.16, 0.02, white, segments: 12), -126.1 + Float(i) * 1.0, base + 0.81, z)
        } }
        inside.add(MathShape.cylinder(0.16, 0.02, c("f6d36b"), segments: 12), -122.75, base + 0.81, -40.4)
        inside.add(MathShape.cylinder(0.14, 0.34, c("ffd23a"), segments: 10), -124.6, base + 0.97, -40.4)
        // The stairs, up the east wall in the far corner, and what Nana has to say about them.
        for i in 0..<6 { put(1.1, 0.5 * Float(i + 1), 0.56, wood, -121.9, 0.25 * Float(i + 1), -43.5 - Float(i) * 0.56) }
        let sign = MathMat.sign("NO BOYS\nUPSTAIRS", ink: "fffaf0", paper: "e0362f", width: 256, height: 160)
        let red = c("e0362f")
        inside.add(MathShape.faced(0.9, 0.56, 0.05, [sign, red, red, red, red, red]), -121.95, base + 1.2, -43.17)
        put(0.06, 1.0, 0.06, wood, -121.95, 0.5, -43.2)
        // Wren's shelf against the front wall, and Nana's chair and her trophy by the door.
        put(2.0, 1.8, 0.4, wood, -129.6, 0.9, south - 0.22)
        for row in 0..<3 { for i in 0..<9 {
            let hexes = ["3f7fb5", "f0705a", "ffd23a", "5f9a4a", "8f7fe0", "fffaf0", "e0362f", "3fb6b0", "c96a52"]
            put(0.17, 0.38, 0.05, c(hexes[(i + row * 4) % hexes.count]), -130.4 + Float(i) * 0.2, 0.35 + Float(row) * 0.56, south - 0.43)
        } }
        put(0.95, 0.45, 0.95, c("f4b8c8"), -131.6, 0.225, -39.4)
        put(0.95, 0.75, 0.22, c("f4b8c8"), -131.6, 0.6, south - 0.75)
        for s: Float in [-1, 1] { put(0.2, 0.62, 0.95, c("e89ab0"), -131.6 + s * 0.5, 0.31, -39.4) }
        put(0.5, 0.9, 0.5, wood, -133.2, 0.45, -38.85)
        inside.add(MathShape.cylinder(0.13, 0.32, c("f6d36b"), segments: 12), -133.2, base + 1.08, -38.85)
        inside.add(MathShape.sphere(0.2, c("f6d36b"), segments: 12), -133.2, base + 1.36, -38.85)
        inside.add(MathShape.cylinder(0.16, 0.05, c("f6d36b"), segments: 12), -133.2, base + 0.93, -38.85)
    }

    /// A shade for a parasol: a low cone, standing on its rim, a face at a time. (SceneKit's own cone comes out
    /// dark on top when it's wider at the bottom.)
    private static func shade(_ radius: Float, _ high: Float, _ hex: String) -> SCNNode {
        let mesh = HouseMesh()
        let top = SIMD3<Float>(0, high, 0), sides = 16
        for i in 0..<sides {
            let a0 = Float(i) / Float(sides) * 2 * .pi, a1 = Float(i + 1) / Float(sides) * 2 * .pi
            mesh.tri(SIMD3(cos(a0) * radius, 0, sin(a0) * radius), top, SIMD3(cos(a1) * radius, 0, sin(a1) * radius))
        }
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.diffuse.contents = MathLookKit.color(hex)
        material.isDoubleSided = true
        return SCNNode(geometry: mesh.geometry(material))
    }

    /// A parasol: a pole, a shade of one colour with a cap of another, and a knob on top.
    private static func parasol(at: SIMD3<Float>, colours: (String, String), high: Float = 2.2) -> SCNNode {
        let holder = SCNNode()
        holder.add(MathShape.cylinder(0.045, high, MathMat.color("f2f2f2"), segments: 8), 0, high / 2, 0)
        holder.add(shade(1.5, 0.55, colours.0), 0, high - 0.37, 0)
        holder.add(shade(0.62, 0.27, colours.1), 0, high - 0.06, 0)
        holder.add(MathShape.sphere(0.07, MathMat.color(colours.1), segments: 8), 0, high + 0.22, 0)
        holder.simdPosition = at
        return holder
    }

    /// The boardwalk over the sand and the pier out into the bay.
    private static func jetty() -> SCNNode {
        let holder = SCNNode()
        let wood = MathMat.color("c8a36b"), dark = MathMat.color("8a6a44"), rope = MathMat.color("efe6d0")
        func put(_ w: Float, _ h: Float, _ l: Float, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) { holder.add(MathShape.box(w, h, l, m), x, y, z) }
        // Boards laid on the sand from the deck down to the pier, rising to meet it.
        let mz = (pier.lo.y + pier.hi.y) / 2, wide = pier.hi.y - pier.lo.y
        var x = deck.lo.x - 0.3
        while x > pier.hi.x {
            let t = (deck.lo.x - x) / (deck.lo.x - pier.hi.x)
            put(0.5, 0.07, wide - 0.3, wood, x, 0.05 + (pierHigh - 0.09) * max(0, t * 2 - 1), mz)
            x -= 0.62
        }
        // The pier: boards on posts, a square at the end of it, a rope along each side.
        put(pier.hi.x - pier.lo.x, 0.14, wide, wood, (pier.lo.x + pier.hi.x) / 2, pierHigh - 0.07, mz)
        let end = pierEnd
        put(end.hi.x - end.lo.x, 0.14, end.hi.y - end.lo.y, wood, (end.lo.x + end.hi.x) / 2, pierHigh - 0.07, (end.lo.y + end.hi.y) / 2)
        var px = pier.hi.x - 1
        while px > pier.lo.x {
            for s: Float in [-1, 1] {
                holder.add(MathShape.cylinder(0.14, 1.9, dark, segments: 8), px, pierHigh - 0.55, mz + s * (wide / 2 - 0.1))
            }
            px -= 3.6
        }
        for cx in [end.lo.x + 0.2, end.hi.x - 0.2] { for cz in [end.lo.y + 0.2, end.hi.y - 0.2] {
            holder.add(MathShape.cylinder(0.16, 2.6, dark, segments: 8), cx, pierHigh - 0.3, cz)
        } }
        for s: Float in [-1, 1] { put(pier.hi.x - pier.lo.x - 1, 0.05, 0.05, rope, (pier.lo.x + pier.hi.x) / 2, pierHigh + 0.75, mz + s * (wide / 2 - 0.1)) }
        var rx = pier.hi.x - 1
        while rx > pier.lo.x {
            for s: Float in [-1, 1] { put(0.08, 0.8, 0.08, dark, rx, pierHigh + 0.4, mz + s * (wide / 2 - 0.1)) }
            rx -= 3.6
        }
        // A lamp at the end, a bench to sit and look out from, and a rowing boat tied up beside it.
        put(0.1, 2.3, 0.1, dark, end.lo.x + 0.4, pierHigh + 1.15, end.lo.y + 0.4)
        holder.add(MathShape.sphere(0.2, MathMat.color("fff1b8", glow: 1), segments: 10), end.lo.x + 0.4, pierHigh + 2.4, end.lo.y + 0.4)
        put(1.8, 0.1, 0.5, dark, end.lo.x + 2.4, pierHigh + 0.45, end.hi.y - 0.7)
        for s: Float in [-1, 1] { put(0.1, 0.45, 0.4, dark, end.lo.x + 2.4 + s * 0.75, pierHigh + 0.22, end.hi.y - 0.7) }
        holder.addChildNode(rowingBoat(at: SIMD3(end.lo.x + 2.6, -0.12, end.hi.y + 1.5), turned: .pi / 2, hull: "f0705a"))
        let flat = holder.flattenedClone()
        flat.castsShadow = true
        return flat
    }

    /// A rowing boat: a hull, a rim and two seats.
    private static func rowingBoat(at: SIMD3<Float>, turned: Float, hull: String) -> SCNNode {
        let boat = SCNNode()
        let body = MathShape.sphere(1, MathMat.color(hull), segments: 16)
        body.scale = SCNVector3(0.75, 0.45, 1.85)
        boat.add(body, 0, 0.32, 0)
        let inside = MathShape.sphere(1, MathMat.color("efe6d0"), segments: 16)
        inside.scale = SCNVector3(0.62, 0.1, 1.65)
        boat.add(inside, 0, 0.6, 0)
        for z: Float in [-0.6, 0.55] { boat.add(MathShape.box(1.2, 0.07, 0.3, MathMat.color("a17c4a")), 0, 0.62, z) }
        boat.simdPosition = at
        boat.eulerAngles.y = SCNFloat(turned)
        return boat
    }

    /// What's on the beach: the fire pit, the net, parasols and towels, the lifeguard's chair, a boat pulled up, and rocks with a pool among them.
    private static func seaside() -> SCNNode {
        let holder = SCNNode()
        let dark = MathMat.color("8a6a44"), white = MathMat.color("fffaf0")
        func put(_ w: Float, _ h: Float, _ l: Float, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) { holder.add(MathShape.box(w, h, l, m), x, y, z) }
        // The fire pit: a ring of stones, the makings of a fire, and four logs to sit on.
        for i in 0..<10 {
            let a = Float(i) / 10 * 2 * .pi
            let stone = MathShape.sphere(0.2, MathMat.color(i % 2 == 0 ? "b9b3a4" : "9a958a"), segments: 8)
            stone.scale = SCNVector3(1, 0.7, 1)
            holder.add(stone, firePit.x + cos(a) * 0.62, 0.1, firePit.y + sin(a) * 0.62)
        }
        for i in 0..<3 {
            let stick = MathShape.cylinder(0.07, 0.9, MathMat.color("6b4a2f"), segments: 6)
            stick.eulerAngles = SCNVector3(0, SCNFloat(Float(i) * 2.1), SCNFloat(1.0))
            holder.add(stick, firePit.x, 0.25, firePit.y)
        }
        for i in 0..<4 {
            let a = Float(i) / 4 * 2 * .pi + 0.5
            let log = MathShape.cylinder(0.24, 1.5, MathMat.color("8a5a3a"), segments: 10)
            log.eulerAngles = SCNVector3(SCNFloat(Float.pi / 2), SCNFloat(-a), 0)
            holder.add(log, firePit.x + cos(a) * 1.75, 0.24, firePit.y + sin(a) * 1.75)
        }
        // The net, across the sand.
        for s: Float in [-1, 1] { holder.add(MathShape.cylinder(0.07, 2.4, white, segments: 8), net.x, 1.2, net.y + s * 4.2) }
        let mesh = MathMat.drawn("bay-net", 256, 64, u: 6, v: 1, clear: true) { c, s in
            c.setStrokeColor(PlatformColor(white: 1, alpha: 0.9).cgColor)
            c.setLineWidth(5)
            for i in 0...4 { c.stroke(CGRect(x: CGFloat(i) * s.width / 4 - 2.5, y: -10, width: 0.01, height: s.height + 20)) }
            for i in 0...2 { c.stroke(CGRect(x: -10, y: CGFloat(i) * s.height / 2 - 0.01, width: s.width + 20, height: 0.01)) }
        }
        let strung = MathShape.card(8.4, 0.9, mesh)
        strung.castsShadow = false
        holder.add(strung, net.x, 1.9, net.y, ry: .pi / 2)
        put(0.06, 0.07, 8.4, white, net.x, 2.36, net.y)
        let ball = MathShape.sphere(0.24, MathMat.color("ffd23a"), segments: 12)
        holder.add(ball, net.x + 2.2, 0.24, net.y + 1.6)
        // Parasols, each with a towel or two under it.
        let shades = [("3fb6b0", "fffaf0"), ("f0705a", "fffaf0"), ("ffd23a", "fffaf0")], towels = ["f08ab0", "7fd0c8", "ffd23a", "f0705a", "8f7fe0", "fffaf0"]
        let loose = SCNNode()
        for (i, at) in parasols.enumerated() {
            loose.addChildNode(parasol(at: SIMD3(at.x, 0, at.y), colours: shades[i % shades.count]))
            for s in 0..<2 {
                let towel = MathShape.box(0.85, 0.03, 1.8, MathMat.color(towels[(i * 2 + s) % towels.count]))
                holder.add(towel, at.x + (s == 0 ? -0.75 : 0.8), 0.015, at.y + 0.6, ry: s == 0 ? 0.12 : -0.2)
            }
        }
        // The lifeguard's chair: tall, white, with a red ring hung on it.
        for sx: Float in [-0.6, 0.6] { for sz: Float in [-0.55, 0.55] {
            put(0.12, 2.3, 0.12, white, lifeguard.x + sx, 1.15, lifeguard.y + sz)
        } }
        put(1.5, 0.1, 1.35, white, lifeguard.x, 2.3, lifeguard.y)
        put(0.1, 1.0, 1.35, white, lifeguard.x + 0.7, 2.8, lifeguard.y)
        for step in 0..<3 { put(0.1, 0.08, 1.2, white, lifeguard.x - 0.66, 0.55 + Float(step) * 0.55, lifeguard.y) }
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.3, pipeRadius: 0.09))
        ring.geometry?.materials = [MathMat.color("e0362f")]
        ring.eulerAngles = SCNVector3(SCNFloat(Float.pi / 2), 0, 0)
        holder.add(ring, lifeguard.x, 1.5, lifeguard.y + 0.68)
        // A boat pulled up on the sand, and oars beside it.
        holder.addChildNode(rowingBoat(at: SIMD3(boat.x, 0, boat.y), turned: 0.12, hull: "3f7fb5"))
        for s: Float in [-1, 1] { put(0.08, 0.06, 2.6, dark, boat.x + 1.3 + s * 0.15, 0.04, boat.y + 0.2) }
        // Rocks at the north end of the beach, with a pool among them.
        for rock in rockSpots {
            let stone = MathShape.sphere(rock.size, MathMat.color(rock.size > 1 ? "8f8a80" : "a39d92"), segments: 10)
            stone.scale = SCNVector3(1, 0.62, 0.9)
            holder.add(stone, rocks.x + rock.at.x, rock.size * 0.2, rocks.y + rock.at.y, ry: rock.size * 2)
        }
        let pool = MathShape.cylinder(1.25, 0.02, MathMat.color("58b9d8"), segments: 20)
        pool.castsShadow = false
        holder.add(pool, rocks.x + 0.2, 0.012, rocks.y + 1.9)
        // An easel on the sand, facing the bay, with the bay half painted on it.
        let ea = easel
        for s: Float in [-1, 1] {
            let leg = MathShape.box(0.06, 1.7, 0.06, dark)
            leg.eulerAngles.z = SCNFloat(s * 0.16)
            holder.add(leg, ea.x + 0.25, 0.83, ea.y + s * 0.3)
        }
        let back = MathShape.box(0.06, 1.6, 0.06, dark)
        back.eulerAngles.z = SCNFloat(-0.3)
        holder.add(back, ea.x + 0.55, 0.78, ea.y)
        let canvas = MathMat.drawn("bay-canvas", 128, 128) { c, s in
            c.setFillColor(MathLookKit.color("fffaf0").cgColor)
            c.fill(CGRect(origin: .zero, size: s))
            for (i, hex) in ["f6c98a", "8fd0e8", "6cc4e2", "3f9fd0", "2f7fb5"].enumerated() {
                c.setFillColor(MathLookKit.color(hex).cgColor)
                c.fill(CGRect(x: 10, y: 14 + CGFloat(i) * 20, width: s.width - 20 - CGFloat(i == 0 ? 0 : 6 * i), height: 16))
            }
        }
        holder.add(MathShape.faced(0.06, 0.9, 1.1, [white, white, white, canvas, white, white]), ea.x + 0.2, 1.25, ea.y)
        // Boxes of things growing by the sun room: tomatoes on canes, and flowers.
        let soil = MathMat.color("6b4a2f"), leafy = MathMat.color("5f9a4a")
        for (n, z) in [planters.lo.y + 0.7, planters.lo.y + 2.2, planters.lo.y + 3.7].enumerated() {
            let x = (planters.lo.x + planters.hi.x) / 2, w = planters.hi.x - planters.lo.x
            put(w, 0.42, 1.1, MathMat.color("a17c4a"), x, 0.21, z)
            put(w - 0.2, 0.06, 0.9, soil, x, 0.43, z)
            for i in 0..<4 {
                let px = planters.lo.x + 0.45 + Float(i) * (w - 0.9) / 3
                if n == 0 {
                    put(0.04, 1.1, 0.04, dark, px, 0.98, z)
                    holder.add(MathShape.sphere(0.24, leafy, segments: 8), px, 1.0, z)
                    holder.add(MathShape.sphere(0.09, MathMat.color("e0362f"), segments: 8), px + 0.16, 0.95, z + 0.14)
                } else {
                    holder.add(MathShape.sphere(0.2, leafy, segments: 8), px, 0.58, z)
                    holder.add(MathShape.sphere(0.11, MathMat.color(["f08ab0", "ffd23a", "8f7fe0", "fffaf0"][(i + n) % 4]), segments: 8), px, 0.8, z)
                }
            }
        }
        // A ramp by the turning place, and a rail to grind.
        let ply = MathMat.color("d8b27a")
        let wedge = PlatformBezierPath()
        wedge.move(to: CGPoint(x: 0, y: 0))
        wedge.addLine(to: CGPoint(x: 2.6, y: 0))
        wedge.addLine(to: CGPoint(x: 2.6, y: 0.95))
        wedge.close()
        let slope = SCNShape(path: wedge, extrusionDepth: 2.2)
        slope.materials = [ply]
        holder.add(SCNNode(geometry: slope), ramp.lo.x, 0, (ramp.lo.y + ramp.hi.y) / 2)
        put(2.4, 0.06, 0.06, MathMat.color("9aa0a8"), ramp.lo.x + 1.2, 0.42, ramp.lo.y - 1.6)
        for s: Float in [-1, 1] { put(0.06, 0.42, 0.06, MathMat.color("9aa0a8"), ramp.lo.x + 1.2 + s * 1.1, 0.21, ramp.lo.y - 1.6) }
        let flat = holder.flattenedClone()
        flat.castsShadow = true
        // (The parasols are kept apart from what's made one thing: a cone flattened with the rest comes out black.)
        loose.addChildNode(flat)
        return loose
    }
}
