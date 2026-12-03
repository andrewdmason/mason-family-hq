import SceneKit

// What the walkabout puts in the town: the things left on a doorstep, the
// surprises set out on somebody's lawn, the garden's plots and what grows in
// them, the things lying about to be found, the town's projects (a pond, a
// fountain, a bandstand, the big tree, the playground) and the museum with
// its plinths and what stands on them. All of it is built here in code from
// boxes, tubes and balls, in the same chunky way as the things in the yard.
//
// Everything is in metres, stands on y = 0 with its middle over the origin,
// and faces +z (south), except where it says otherwise: the museum's origin
// is the middle of its front edge, a plant's is the soil it grows from, an
// exhibit's is the top of the plinth it stands on, and the glint's is its own
// middle, for hanging over something. Nothing here is a light; what's lit
// glows.
//
// What stays still is one mesh. What moves is a child with a name, for
// whoever has it to stop or move another way: "sway" (the balloons), "duck"
// (each of the ducks), "drops" (the watering), "heart" (each of the hearts),
// "bug" (what flies or sits in a find), "glint", "rings" (the ripple) and
// "jet" (the fountain's).

enum HouseTownProps {
    // MARK: What there is

    static let parcels = ["parcel", "parcel:blue", "parcel:green", "parcel:gold"]
    static let plantKinds = ["tulip", "daisy", "sunflower", "rose", "carrot", "tomato", "strawberry", "pumpkin"]
    /// What lies about the town, what flies, what's dug up and what's fished out.
    static let findIDs = ["acorn", "pinecone", "feather", "shell", "mushroom", "baseball", "marble", "clover", "bottlecap", "oldkey",
                          "butterfly", "ladybird", "beetle", "dragonfly", "firefly",
                          "fossil", "arrowhead", "oldcoin", "geode", "bone",
                          "goldfish", "trout", "koi", "boot",
                          "conch", "starfish", "seaglass", "sanddollar", "driftwood", "pearl"]
    static let exhibitKinds = ["boss", "book", "cup", "medal", "star", "flame", "none"]

    /// Every key there is, for the gallery and the tests. (A plant's `:gold` is listed only for the
    /// stages it changes, 2 and 3; asked for at 0 or 1 it's the plain one.)
    static let keys: [String] = {
        var all = parcels + ["letter", "bouquet", "cookies", "balloons", "flock", "gnomes", "ducks", "plot", "plot:wet"]
        for kind in plantKinds {
            for stage in 0...3 { all.append("plant:\(kind):\(stage)") }
            for stage in 2...3 { all.append("plant:\(kind):\(stage):gold") }
        }
        all += ["watering", "hearts"]
        all += findIDs.map { "find:\($0)" }
        all += ["dig", "glint", "ripple", "site", "pond", "fountain", "bandstand", "bigtree", "swings", "museum", "plinth"]
        all += exhibitKinds.map { "exhibit:\($0)" }
        all.append("case")
        all.append("tuttles")
        all += HouseCult.propKeys
        all += HouseBMX.propKeys
        return all
    }()

    /// Something the walkabout puts in the town, by key: nil for a key it doesn't know.
    static func made(_ key: String) -> SCNNode? {
        switch key {
        case "parcel": return parcel(nil)
        case "parcel:blue", "parcel:green", "parcel:gold": return parcel(String(key.dropFirst(7)))
        case "letter": return letter()
        case "bouquet": return bouquet()
        case "cookies": return cookies()
        case "balloons": return balloons()
        case "flock": return flock()
        case "gnomes": return gnomes()
        case "ducks": return ducks()
        case "plot": return plot(wet: false)
        case "plot:wet": return plot(wet: true)
        case "watering": return watering()
        case "hearts": return hearts()
        case "dig": return dig()
        case "glint": return glint()
        case "ripple": return ripple()
        case "site": return site()
        case _ where key.hasPrefix("bmx"): return HouseBMX.made(key)
        case "pond": return pond()
        case "fountain": return fountain()
        case "bandstand": return bandstand()
        case "bigtree": return bigTree()
        case "swings": return playground()
        case "museum": return museum()
        case "plinth": return plinth()
        case "case": return glassCase()
        case "tuttles": return HouseTuttles.model()
        case _ where key.hasPrefix("cult:"): return HouseCult.prop(key)
        default: break
        }
        let parts = key.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        // A scooter or an eBike to rent, stood up or on its side (HouseRides.swift).
        if parts[0] == "ride", parts.count >= 2, let kind = HouseRide.Kind(rawValue: parts[1]) { return HouseRide.model(kind, lying: parts.count == 3 && parts[2] == "lying") }
        if parts.count == 2, parts[0] == "find" { return find(parts[1]) }
        if parts.count == 2, parts[0] == "exhibit" { return exhibit(parts[1]) }
        if parts[0] == "plant", parts.count == 3 || (parts.count == 4 && parts[3] == "gold"),
           plantKinds.contains(parts[1]), let stage = Int(parts[2]), (0...3).contains(stage) {
            return plant(parts[1], stage, gold: parts.count == 4 && stage >= 2)
        }
        return nil
    }

    // MARK: Where things are

    /// How high the soil in a plot lies: a plant stands on it.
    static let plotSoil: Float = 0.06
    /// The end of the pond's jetty, in the pond's own space: where someone stands to fish.
    static let pondJettyEnd = SIMD3<Float>(0, 0.3, 2.5)
    /// How high a plinth is: an exhibit, or a find under its case, stands on it.
    static let plinthTop: Float = 0.8

    /// The museum: how much ground it takes (metres across, metres deep).
    static let museumSize = SIMD2<Float>(18, 11)
    /// What the museum's overhead part is called, within it: hidden while somebody's inside.
    static let museumRoof = "roof"
    /// How high its floor is above the ground outside: whoever's inside walks on it, and the plinths stand on it.
    static let museumFloor: Float = 0.45
    /// Where its plinths stand inside it, in the museum's own space (origin: the middle of its front
    /// edge at ground level; +z is out of the front; y is its floor). Each hall's run from the front
    /// row back, and along each row from the west: ten for words, ten for numbers and twelve for
    /// finds, 1.8 apart every way.
    static let museumPlinths: [(at: SIMD3<Float>, hall: String)] = {
        let rows: [Float] = [-3.7, -5.5, -7.3, -9.1]
        let halls: [(String, [Float], Bool)] = [("words", [-7.3, -5.5, -3.7], false), ("numbers", [-1.8, 0, 1.8], false), ("finds", [3.7, 5.5, 7.3], true)]
        var all: [(at: SIMD3<Float>, hall: String)] = []
        for (hall, across, full) in halls {
            for (r, z) in rows.enumerated() {
                // A hall of ten leaves the middle of its two front rows open, to walk in by.
                for (i, x) in across.enumerated() where full || r >= 2 || i != 1 { all.append((SIMD3(x, museumFloor, z), hall)) }
            }
        }
        return all
    }()

    // MARK: Short ways of saying things

    private typealias V = SIMD3<Float>
    private typealias P = SIMD2<Float>

    private static func c(_ hex: String, glow: CGFloat = 0, alpha: CGFloat = 1) -> SCNMaterial { MathMat.color(hex, glow: glow, alpha: alpha) }
    private static func ui(_ hex: String) -> PlatformColor { MathLookKit.color(hex) }

    private static var stock: [String: SCNMaterial] = [:]

    /// Something smooth that catches the sky: a balloon, a wet fish, a rubber duck.
    private static func gloss(_ hex: String, rough: Float = 0.3) -> SCNMaterial { HouseLook.plain(ui(hex), rough: rough) }

    /// Metal of a colour: polished, with a little light of its own so it's never dull.
    private static func metal(_ hex: String, rough: Float = 0.32, glow: CGFloat = 0.18) -> SCNMaterial {
        let key = "metal|\(hex)|\(rough)|\(glow)"
        if let hit = stock[key] { return hit }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = ui(hex)
        m.roughness.contents = NSNumber(value: rough)
        m.metalness.contents = NSNumber(value: 0.7)
        if glow > 0 { m.emission.contents = ui(hex); m.emission.intensity = glow }
        stock[key] = m
        return m
    }

    /// Still water: smooth enough to catch the sky.
    private static func water(_ hex: String = "4aaec0", alpha: CGFloat = 1) -> SCNMaterial {
        let key = "water|\(hex)|\(alpha)"
        if let hit = stock[key] { return hit }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = ui(hex)
        m.roughness.contents = NSNumber(value: 0.14)
        m.metalness.contents = NSNumber(value: 0.1)
        if alpha < 1 {
            m.transparency = alpha
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
        }
        stock[key] = m
        return m
    }

    /// A drawn picture on something polished: a marble's swirl, a coin's face.
    private static func polished(_ key: String, rough: Float, metal: Float, glow: CGFloat = 0, draw: (CGContext, CGSize) -> Void) -> SCNMaterial {
        if let hit = stock["polished|\(key)"] { return hit }
        let picture = MathMat.image(key, 256, 256, draw: draw)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = picture
        m.diffuse.mipFilter = .linear
        m.roughness.contents = NSNumber(value: rough)
        m.metalness.contents = NSNumber(value: metal)
        if glow > 0 { m.emission.contents = picture; m.emission.intensity = glow }
        stock["polished|\(key)"] = m
        return m
    }

    /// What doesn't move, as one mesh, casting its shadow.
    ///
    /// (`flattenedClone` only takes account of where a shape was put in whatever it's directly
    /// inside: put a flower's head on a stalk that's been leaned over, and it ends up at the foot
    /// of the stem. So it's done from the leaves in, one holder at a time, each one flattened
    /// where it stands and then put back where it was. And the mesh it makes doesn't know how big
    /// it is until it's first drawn, so it's told: the size of what it was made from.)
    private static func fused(_ n: SCNNode, shadow: Bool = true) -> SCNNode {
        func squash(_ node: SCNNode) -> SCNNode {
            for child in node.childNodes where !child.childNodes.isEmpty {
                let was = child.simdTransform
                child.simdTransform = matrix_identity_float4x4
                let flat = squash(child)
                flat.simdTransform = was
                node.replaceChildNode(child, with: flat)
            }
            return node.flattenedClone()
        }
        let was = n.simdTransform
        n.simdTransform = matrix_identity_float4x4
        let size = n.boundingBox
        let flat = squash(n)
        flat.boundingBox = size
        flat.simdTransform = was
        flat.castsShadow = shadow
        return flat
    }

    /// Leaned (about x), then rolled (about z), then turned to face (about y).
    @discardableResult
    private static func turned(_ node: SCNNode, x: Float = 0, y: Float = 0, z: Float = 0) -> SCNNode {
        node.simdOrientation = simd_quatf(angle: y, axis: V(0, 1, 0)) * simd_quatf(angle: x, axis: V(1, 0, 0)) * simd_quatf(angle: z, axis: V(0, 0, 1))
        return node
    }

    /// Turn a node that was made lying along `axis` to lie along `direction`.
    private static func aim(_ node: SCNNode, _ axis: V, along direction: V) {
        let length = simd_length(direction)
        guard length > 0.0001 else { return }
        let u = direction / length
        let d = simd_dot(axis, u)
        if d > 0.9999 { return }
        if d < -0.9999 {
            // Straight back the other way: half a turn about anything square to it.
            let other: V = abs(axis.x) < 0.9 ? V(1, 0, 0) : V(0, 1, 0)
            node.simdOrientation = simd_quatf(angle: .pi, axis: simd_normalize(simd_cross(axis, other)))
            return
        }
        node.simdOrientation = simd_quatf(from: axis, to: u)
    }

    /// A round bar from one point to another.
    @discardableResult
    private static func bar(_ n: SCNNode, _ a: V, _ b: V, _ r: Float, _ m: SCNMaterial, segments: Int = 6) -> SCNNode {
        let rod = MathShape.cylinder(r, simd_length(b - a), m, segments: segments)
        rod.simdPosition = (a + b) / 2
        aim(rod, V(0, 1, 0), along: b - a)
        n.addChildNode(rod)
        return rod
    }

    /// A bent bar: one bar after another through the points.
    private static func pipe(_ n: SCNNode, _ points: [V], _ r: Float, _ m: SCNMaterial, segments: Int = 6) {
        guard points.count > 1 else { return }
        for i in 1..<points.count { bar(n, points[i - 1], points[i], r, m, segments: segments) }
    }

    /// A bar that gets thinner: `r0` thick at the first point, `r1` at the second.
    @discardableResult
    private static func taper(_ n: SCNNode, _ a: V, _ b: V, _ r0: Float, _ r1: Float, _ m: SCNMaterial, segments: Int = 8) -> SCNNode {
        let rod = cone(r0, r1, simd_length(b - a), m, segments: segments)
        rod.simdPosition = (a + b) / 2
        aim(rod, V(0, 1, 0), along: b - a)
        n.addChildNode(rod)
        return rod
    }

    /// Where a thing made along y sits, to run from one point to another with `facing` its flat side.
    private static func lay(_ node: SCNNode, _ a: V, _ b: V, across: Float, thick: Float, facing: V) {
        let d = b - a, length = max(simd_length(d), 0.0001)
        let u = d / length
        var w = simd_cross(facing, u)
        if simd_length(w) < 0.001 { w = simd_cross(V(1, 0, 0), u) }
        if simd_length(w) < 0.001 { w = V(0, 0, 1) }
        w = simd_normalize(w)
        let t = simd_cross(w, u)
        let mid = (a + b) / 2
        node.simdTransform = simd_float4x4(SIMD4(w * across, 0), SIMD4(u * length, 0), SIMD4(t * thick, 0), SIMD4(mid, 1))
    }

    /// A leaf, a petal, a fin: a long flat oval from one point to another, `wide` across, its flat side to `facing`.
    @discardableResult
    private static func blade(_ n: SCNNode, _ a: V, _ b: V, _ wide: Float, _ m: SCNMaterial, thick: Float = 0.012, facing: V = V(0, 1, 0), segments: Int = 8) -> SCNNode {
        let leaf = MathShape.sphere(0.5, m, segments: segments)
        lay(leaf, a, b, across: wide, thick: thick, facing: facing)
        n.addChildNode(leaf)
        return leaf
    }

    /// A square beam from one point to another, `w` across and `h` thick, its top to `facing`.
    @discardableResult
    private static func beam(_ n: SCNNode, _ a: V, _ b: V, _ w: Float, _ h: Float, _ m: SCNMaterial, facing: V = V(0, 1, 0)) -> SCNNode {
        let box = MathShape.box(1, 1, 1, m)
        lay(box, a, b, across: w, thick: h, facing: facing)
        n.addChildNode(box)
        return box
    }

    /// A cone, or the foot of one, standing with its middle at the origin: `bottom` and `top` are
    /// how far out it is at each end. (Built here a corner at a time. SceneKit's own cone, when it's
    /// narrower at the top and is flattened with everything else, comes out inside out: black.)
    private static func cone(_ bottom: Float, _ top: Float, _ height: Float, _ m: SCNMaterial, segments: Int = 12) -> SCNNode {
        let mesh = HouseMesh()
        let half = V(0, height / 2, 0)
        // Its side faces out, and up by as much as it narrows.
        let lean = (bottom - top) / max(height, 0.0001)
        for i in 0..<segments {
            let u0 = Float(i) / Float(segments), u1 = Float(i + 1) / Float(segments)
            let a0 = u0 * 2 * .pi, a1 = u1 * 2 * .pi
            let d0 = V(cos(a0), 0, sin(a0)), d1 = V(cos(a1), 0, sin(a1))
            let n0 = simd_normalize(d0 + V(0, lean, 0)), n1 = simd_normalize(d1 + V(0, lean, 0))
            let b0 = d0 * bottom - half, b1 = d1 * bottom - half, t0 = d0 * top + half, t1 = d1 * top + half
            if top > 0.00001 {
                mesh.add(b0, n0, P(u0, 1)); mesh.add(t0, n0, P(u0, 0)); mesh.add(t1, n1, P(u1, 0))
                mesh.add(half, V(0, 1, 0), P(0.5, 0.5)); mesh.add(t1, V(0, 1, 0), P(0.5 + d1.x / 2, 0.5 + d1.z / 2)); mesh.add(t0, V(0, 1, 0), P(0.5 + d0.x / 2, 0.5 + d0.z / 2))
            }
            if bottom > 0.00001 {
                mesh.add(b0, n0, P(u0, 1)); mesh.add(t1, n1, P(u1, 0)); mesh.add(b1, n1, P(u1, 1))
                mesh.add(-half, V(0, -1, 0), P(0.5, 0.5)); mesh.add(b0, V(0, -1, 0), P(0.5 + d0.x / 2, 0.5 + d0.z / 2)); mesh.add(b1, V(0, -1, 0), P(0.5 + d1.x / 2, 0.5 + d1.z / 2))
            }
        }
        return SCNNode(geometry: mesh.geometry(m))
    }

    /// A ring lying flat: `ring` out to the middle of the tube, `tube` thick.
    private static func torus(_ ring: Float, _ tube: Float, _ m: SCNMaterial, segments: Int = 20) -> SCNNode {
        let g = SCNTorus(ringRadius: CGFloat(ring), pipeRadius: CGFloat(tube))
        g.ringSegmentCount = segments
        g.pipeSegmentCount = 8
        g.materials = [m]
        return SCNNode(geometry: g)
    }

    /// A pipe standing up: a wall round a basin, a crown's band.
    private static func tube(_ inner: Float, _ outer: Float, _ h: Float, _ m: SCNMaterial, segments: Int = 24) -> SCNNode {
        let g = SCNTube(innerRadius: CGFloat(inner), outerRadius: CGFloat(outer), height: CGFloat(h))
        g.radialSegmentCount = segments
        g.materials = [m]
        return SCNNode(geometry: g)
    }

    /// A sausage shape, standing up.
    private static func capsule(_ r: Float, _ h: Float, _ m: SCNMaterial) -> SCNNode {
        let g = SCNCapsule(capRadius: CGFloat(r), height: CGFloat(h))
        g.radialSegmentCount = 8
        g.capSegmentCount = 4
        g.materials = [m]
        return SCNNode(geometry: g)
    }

    /// A flat shape cut out round its edge (x across, y up), `depth` thick, facing +z.
    private static func cut(_ points: [P], _ depth: Float, _ m: SCNMaterial, round: Float = 0) -> SCNNode {
        let path = PlatformBezierPath()
        for (i, p) in points.enumerated() {
            let q = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.close()
        let g = SCNShape(path: path, extrusionDepth: CGFloat(depth))
        if round > 0 { g.chamferRadius = CGFloat(round) }
        g.materials = [m]
        return SCNNode(geometry: g)
    }

    /// The same lying on the ground, its edge given as x and z, its face up.
    private static func laid(_ points: [P], _ depth: Float, _ m: SCNMaterial) -> SCNNode {
        let node = cut(points.map { P($0.x, -$0.y) }, depth, m)
        node.simdEulerAngles.x = -.pi / 2
        return node
    }

    /// Round a circle.
    private static func circle(_ r: Float, _ count: Int, from: Float = 0, to: Float = 2 * .pi) -> [P] {
        (0..<count).map { i in
            let a = from + (to - from) * Float(i) / Float(count)
            return P(cos(a) * r, sin(a) * r)
        }
    }

    /// A star's edge: `count` points out to `outer`, in to `inner` between them, the first one up.
    private static func starPoints(_ count: Int, _ outer: Float, _ inner: Float, turn: Float = 0) -> [P] {
        (0..<(count * 2)).map { i in
            let r = i % 2 == 0 ? outer : inner
            let a = Float(i) * .pi / Float(count) + .pi / 2 + turn
            return P(cos(a) * r, sin(a) * r)
        }
    }

    /// A heart's edge, standing on its point at the origin, about `size` across and up.
    private static func heartPoints(_ size: Float) -> [P] {
        (0..<28).map { i in
            let t = Float(i) / 28 * 2 * .pi
            let s = sin(t)
            let x = 16 * s * s * s
            let y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
            return P(x, y + 17) * (size / 32)
        }
    }


    /// Up and down a little, and tipping, the way a thing floats.
    private static func bob(_ node: SCNNode, by: CGFloat = 0.03, every: Double = 1.6, tip: CGFloat = 0.07, after: Double = 0) {
        let up = SCNAction.group([.moveBy(x: 0, y: by, z: 0, duration: every), .rotateTo(x: tip, y: 0, z: -tip, duration: every, usesShortestUnitArc: true)])
        let down = SCNAction.group([.moveBy(x: 0, y: -by, z: 0, duration: every), .rotateTo(x: -tip, y: 0, z: tip, duration: every, usesShortestUnitArc: true)])
        up.timingMode = .easeInEaseOut
        down.timingMode = .easeInEaseOut
        node.runAction(.sequence([.wait(duration: after), .repeatForever(.sequence([up, down]))]))
    }

    // MARK: Drawn surfaces

    /// Boards side by side, running across the picture.
    private static func planks(_ hex: String, _ gap: String, boards: Int = 8) -> SCNMaterial {
        MathMat.drawn("town-planks-\(hex)-\(gap)-\(boards)", 256, 256) { g, size in
            g.fill(hex, CGRect(origin: .zero, size: size))
            let h = size.height / CGFloat(boards)
            for i in 0..<boards {
                if i % 2 == 1 {
                    g.setFillColor(PlatformColor.black.withAlphaComponent(0.07).cgColor)
                    g.fill(CGRect(x: 0, y: CGFloat(i) * h, width: size.width, height: h))
                }
                g.fill(gap, CGRect(x: 0, y: CGFloat(i) * h, width: size.width, height: 3))
            }
        }
    }

    /// Stripes of `b` on `a`, `bands` of them across; `thin` is how much of each band is `b`.
    private static func stripes(_ a: String, _ b: String, _ bands: Int, thin: CGFloat = 0.5) -> SCNMaterial {
        MathMat.drawn("town-stripes-\(a)-\(b)-\(bands)-\(thin)", 256, 16) { g, size in
            g.fill(a, CGRect(origin: .zero, size: size))
            let w = size.width / CGFloat(bands)
            for i in 0..<bands { g.fill(b, CGRect(x: CGFloat(i) * w, y: 0, width: w * thin, height: size.height)) }
        }
    }

    /// Wrapping paper: spots of `dot` on `hex`.
    private static func dots(_ hex: String, _ dot: String) -> SCNMaterial {
        MathMat.drawn("town-dots-\(hex)-\(dot)", 128, 128) { g, size in
            g.fill(hex, CGRect(origin: .zero, size: size))
            g.setFillColor(ui(dot).cgColor)
            for i in 0..<4 {
                for j in 0..<4 {
                    let x = (CGFloat(i) + (j % 2 == 0 ? 0.25 : 0.75)) * size.width / 4, y = (CGFloat(j) + 0.5) * size.height / 4
                    g.fillEllipse(in: CGRect(x: x - 8, y: y - 8, width: 16, height: 16))
                }
            }
        }
    }

    /// Two colours in squares, two by two, to be repeated.
    private static func checker(_ a: String, _ b: String, u: Float, v: Float) -> SCNMaterial {
        MathMat.drawn("town-checker-\(a)-\(b)", 128, 128, u: u, v: v) { g, size in
            g.fill(a, CGRect(origin: .zero, size: size))
            let w = size.width / 2, h = size.height / 2
            g.fill(b, CGRect(x: 0, y: 0, width: w, height: h))
            g.fill(b, CGRect(x: w, y: h, width: w, height: h))
            // The joints between the tiles.
            g.setFillColor(PlatformColor.black.withAlphaComponent(0.12).cgColor)
            for k in 0..<2 {
                g.fill(CGRect(x: CGFloat(k) * w - 1, y: 0, width: 2, height: size.height))
                g.fill(CGRect(x: 0, y: CGFloat(k) * h - 1, width: size.width, height: 2))
            }
        }
    }

    /// Bits of bark, or earth: flecks of two colours on a third.
    private static func flecked(_ hex: String, _ a: String, _ b: String, u: Float, v: Float) -> SCNMaterial {
        MathMat.drawn("town-flecked-\(hex)-\(a)-\(b)", 256, 256, u: u, v: v) { g, size in
            g.fill(hex, CGRect(origin: .zero, size: size))
            var rng = MathRNG(seed: 5)
            for i in 0..<260 {
                g.setFillColor(ui(i % 2 == 0 ? a : b).cgColor)
                let x = CGFloat(rng.unit()) * size.width, y = CGFloat(rng.unit()) * size.height
                g.fill(CGRect(x: x, y: y, width: 6 + CGFloat(rng.unit()) * 10, height: 4 + CGFloat(rng.unit()) * 5))
            }
        }
    }

    // MARK: On the doorstep

    /// A wrapped present standing on y = 0: the box, a ribbon round it both ways, and a bow on top.
    private static func gift(_ w: Float, _ h: Float, _ l: Float, _ paper: SCNMaterial, _ ribbon: SCNMaterial) -> SCNNode {
        let g = SCNNode()
        g.add(MathShape.box(w, h, l, paper, round: 0.012), 0, h / 2, 0)
        let band = min(w, l) * 0.17
        g.add(MathShape.box(w + 0.014, h + 0.014, band, ribbon), 0, h / 2, 0)
        g.add(MathShape.box(band, h + 0.014, l + 0.014, ribbon), 0, h / 2, 0)
        // The bow: a loop each side, the knot, and two ends lying on the lid.
        for s: Float in [-1, 1] {
            let loop = torus(band * 0.62, band * 0.26, ribbon, segments: 10)
            turned(loop, x: .pi / 2, z: s * 0.5)
            g.add(loop, s * band * 0.72, h + band * 0.62, 0)
            blade(g, V(s * band * 0.2, h + 0.012, band * 0.2), V(s * band * 1.3, h + 0.012, band * 1.5), band * 0.55, ribbon, thick: 0.014)
        }
        g.add(MathShape.sphere(band * 0.42, ribbon, segments: 8), 0, h + band * 0.42, 0)
        return g
    }

    /// A parcel left on the step, about 0.45 across: brown paper and red ribbon, or wrapping paper in a colour.
    private static func parcel(_ paper: String?) -> SCNNode {
        let wrap: SCNMaterial, ribbon: SCNMaterial
        switch paper {
        case "blue": (wrap, ribbon) = (dots("3f7fe0", "a9ccff"), c("ffd23a"))
        case "green": (wrap, ribbon) = (dots("36a862", "b9efc8"), c("e0362f"))
        case "gold": (wrap, ribbon) = (dots("f2bd2a", "fff2ad"), c("ffffff"))
        default: (wrap, ribbon) = (c("c79c6c"), c("d6263a"))
        }
        return fused(gift(0.45, 0.3, 0.4, wrap, ribbon))
    }

    /// A cream envelope with a red seal, stood up and leaning back a little against whatever's behind it.
    private static func letter() -> SCNNode {
        let n = SCNNode(), e = SCNNode()
        let cream = c("fff1cf")
        let front = MathMat.drawn("town-envelope", 256, 176) { g, size in
            g.fill("fff1cf", CGRect(origin: .zero, size: size))
            // The flap, folded down to a point.
            g.setFillColor(ui("f6e2b3").cgColor)
            g.move(to: .zero)
            g.addLine(to: CGPoint(x: size.width / 2, y: size.height * 0.6))
            g.addLine(to: CGPoint(x: size.width, y: 0))
            g.closePath()
            g.fillPath()
            g.setStrokeColor(ui("d2b877").cgColor)
            g.setLineWidth(5)
            g.move(to: .zero)
            g.addLine(to: CGPoint(x: size.width / 2, y: size.height * 0.6))
            g.addLine(to: CGPoint(x: size.width, y: 0))
            g.strokePath()
            g.stroke(CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3))
        }
        e.add(MathShape.faced(0.32, 0.22, 0.03, [front, cream, cream, cream, cream, cream]), 0, 0.11, 0)
        let seal = MathShape.cylinder(0.04, 0.014, c("d6263a"), segments: 12)
        seal.simdEulerAngles.x = .pi / 2
        e.add(seal, 0, 0.09, 0.018)
        e.simdEulerAngles.x = -0.32
        n.add(e, 0, 0.004, 0.04)
        return fused(n)
    }

    /// A bunch of flowers in paper, lying with its heads propped up toward the street.
    private static func bouquet() -> SCNNode {
        let n = SCNNode(), b = SCNNode()
        let paper = c("fff7e6"), band = c("ff8fb4"), leaf = c("4f9a45")
        let heads = [c("ff5f8f"), c("ffd23a"), c("e0362f"), c("ffffff"), c("b05fd0"), c("ff9a2f")]
        // Made standing on its point, then laid over.
        b.add(cone(0.02, 0.14, 0.36, paper, segments: 10), 0, 0.18, 0)
        b.add(MathShape.cylinder(0.055, 0.035, band, segments: 10), 0, 0.1, 0)
        var rng = MathRNG(seed: 3)
        for i in 0..<9 {
            let a = Float(i) * 2.4, r: Float = i == 0 ? 0 : (i < 4 ? 0.055 : 0.1)
            let x = cos(a) * r, z = sin(a) * r, y: Float = 0.4 - r * 0.5 + rng.range(-0.01, 0.01)
            b.add(MathShape.sphere(0.047, heads[i % heads.count], segments: 8), x, y, z)
            if i % 2 == 0 { blade(b, V(x * 0.6, 0.3, z * 0.6), V(x * 1.5 + 0.01, 0.43, z * 1.5), 0.05, leaf) }
        }
        b.simdEulerAngles.x = 1.05
        b.simdScale = V(repeating: 1.2)
        n.add(b, 0, 0.04, -0.2)
        return fused(n)
    }

    /// A plate of cookies, about 0.4 across.
    private static func cookies() -> SCNNode {
        let n = SCNNode()
        let china = c("ffffff"), rim = c("9fc4f0"), dough = c("d9a05b"), chip = c("5a3a22")
        n.add(MathShape.cylinder(0.12, 0.02, china, segments: 16), 0, 0.01, 0)
        n.add(cone(0.12, 0.2, 0.03, china, segments: 16), 0, 0.025, 0)
        n.add(torus(0.195, 0.012, rim, segments: 20), 0, 0.04, 0)
        var rng = MathRNG(seed: 9)
        func cookie(_ x: Float, _ y: Float, _ z: Float, _ tip: Float) {
            let k = SCNNode()
            k.add(MathShape.cylinder(0.062, 0.024, dough, segments: 10), 0, 0, 0)
            for _ in 0..<4 {
                let a = rng.range(0, 6.28), r = rng.range(0, 0.04)
                k.add(MathShape.sphere(0.012, chip, segments: 5), cos(a) * r, 0.012, sin(a) * r)
            }
            turned(k, x: tip, y: rng.range(0, 3))
            n.add(k, x, y, z)
        }
        for i in 0..<5 {
            let a = Float(i) * 1.257
            cookie(cos(a) * 0.1, 0.058, sin(a) * 0.1, 0.12)
        }
        cookie(0.02, 0.085, 0.01, -0.1)
        cookie(-0.03, 0.11, 0.03, 0.2)
        return fused(n)
    }

    /// Three balloons on strings from a small weight, about 1.6 tall. The bunch ("sway") leans one way and the other.
    private static func balloons() -> SCNNode {
        let n = SCNNode(), fixed = SCNNode(), bunch = SCNNode()
        fixed.add(cone(0.085, 0.045, 0.09, c("e0362f"), segments: 8), 0, 0.045, 0)
        fixed.add(torus(0.025, 0.008, c("f5c542"), segments: 10), 0, 0.095, 0)
        n.addChildNode(fused(fixed))
        // From the knot on the weight.
        let string = c("f4f1ea")
        let tops: [(V, String)] = [(V(-0.24, 1.2, 0.03), "e0362f"), (V(0.03, 1.36, -0.06), "ffd23a"), (V(0.26, 1.18, 0.07), "3f8fe0")]
        for (p, hex) in tops {
            let skin = gloss(hex, rough: 0.28)
            bar(bunch, .zero, p - V(0, 0.24, 0), 0.006, string, segments: 4)
            bunch.add(MathShape.sphere(0.18, skin, segments: 14), p.x, p.y, p.z).simdScale = V(1, 1.2, 1)
            bunch.add(cone(0.035, 0.008, 0.04, skin, segments: 6), p.x, p.y - 0.225, p.z)
        }
        let sway = fused(bunch)
        sway.name = "sway"
        n.add(sway, 0, 0.1, 0)
        sway.simdEulerAngles = V(0.02, 0, 0.06)
        let over = SCNAction.rotateTo(x: -0.02, y: 0, z: -0.06, duration: 2.6), back = SCNAction.rotateTo(x: 0.02, y: 0, z: 0.06, duration: 2.6)
        over.timingMode = .easeInEaseOut
        back.timingMode = .easeInEaseOut
        sway.runAction(.repeatForever(.sequence([over, back])))
        return n
    }

    // MARK: Surprises on the lawn

    /// One pink plastic flamingo on its two wire legs, about a metre tall, its beak toward +z. `feeding`: its head's down.
    private static func flamingo(feeding: Bool) -> SCNNode {
        let bird = SCNNode()
        let pink = c("ff7fb0"), deep = c("f25f9a"), wire = c("4a4d55"), dark = c("20242c")
        for x: Float in [-0.045, 0.045] { bar(bird, V(x, 0, 0), V(x, 0.52, -0.02), 0.011, wire) }
        bird.add(MathShape.sphere(0.18, pink, segments: 12), 0, 0.62, 0).simdScale = V(0.75, 0.72, 1.25)
        for s: Float in [-1, 1] { bird.add(MathShape.sphere(0.13, deep, segments: 8), s * 0.1, 0.64, -0.04).simdScale = V(0.35, 0.6, 1.15) }
        taper(bird, V(0, 0.62, -0.16), V(0, 0.7, -0.33), 0.07, 0.01, deep, segments: 6)
        let neck: [V], head: V, tip: V
        if feeding {
            neck = [V(0, 0.64, 0.17), V(0, 0.74, 0.33), V(0, 0.56, 0.45), V(0, 0.34, 0.44)]
            (head, tip) = (V(0, 0.3, 0.44), V(0, 0.13, 0.4))
        } else {
            neck = [V(0, 0.66, 0.17), V(0, 0.83, 0.27), V(0, 0.95, 0.2), V(0, 1.04, 0.24)]
            (head, tip) = (V(0, 1.06, 0.27), V(0, 0.93, 0.41))
        }
        pipe(bird, neck, 0.032, pink, segments: 8)
        for p in neck.dropFirst().dropLast() { bird.add(MathShape.sphere(0.032, pink, segments: 6), p.x, p.y, p.z) }
        bird.add(MathShape.sphere(0.06, pink, segments: 10), head.x, head.y, head.z)
        let bend = head + (tip - head) * 0.55 + V(0, 0, 0.03)
        taper(bird, head, bend, 0.035, 0.028, c("ffe3ee"), segments: 6)
        taper(bird, bend, tip, 0.028, 0.008, dark, segments: 6)
        for s: Float in [-1, 1] { bird.add(MathShape.sphere(0.012, dark, segments: 5), s * 0.045, head.y + 0.015, head.z + 0.03) }
        return bird
    }

    /// Seven lawn flamingos over about 3 by 2, each turned its own way, two with their heads down.
    private static func flock() -> SCNNode {
        let n = SCNNode()
        let birds: [(Float, Float, Float, Float, Bool)] = [(-1.3, -0.55, 0.5, 0.95, false), (-0.75, 0.5, -0.9, 0.88, true), (-0.25, -0.3, 2.2, 1.0, false),
                                                             (0.35, 0.75, 0.2, 0.92, false), (0.75, -0.7, -0.5, 0.86, true), (1.3, 0.2, 1.2, 0.97, false),
                                                             (0.1, -0.95, 3.4, 0.9, false)]
        for (x, z, turn, size, feeding) in birds { n.add(flamingo(feeding: feeding).scaled(size), x, 0, z, ry: turn) }
        return fused(n)
    }

    /// One garden gnome, about 0.85 tall to the tip of its hat.
    private static func gnome(hat: String, coat: String) -> SCNNode {
        let g = SCNNode()
        let skin = c("f0c8a8"), beard = c("f6f4ee"), boot = c("3a2f2a")
        for x: Float in [-0.075, 0.075] { g.add(MathShape.sphere(0.065, boot, segments: 8), x, 0.04, 0.06).simdScale = V(1, 0.62, 1.45) }
        g.add(cone(0.18, 0.115, 0.3, c(coat), segments: 12), 0, 0.19, 0)
        g.add(MathShape.cylinder(0.168, 0.04, boot, segments: 12), 0, 0.14, 0)
        g.add(MathShape.box(0.06, 0.05, 0.02, c("f5c542")), 0, 0.14, 0.165)
        for s: Float in [-1, 1] {
            taper(g, V(s * 0.12, 0.31, 0), V(s * 0.19, 0.17, 0.06), 0.05, 0.04, c(coat), segments: 6)
            g.add(MathShape.sphere(0.04, skin, segments: 6), s * 0.195, 0.16, 0.065)
        }
        g.add(MathShape.sphere(0.125, skin, segments: 12), 0, 0.42, 0)
        g.add(MathShape.sphere(0.115, beard, segments: 10), 0, 0.355, 0.07).simdScale = V(1, 1.25, 0.7)
        g.add(MathShape.sphere(0.036, c("e8a888"), segments: 8), 0, 0.43, 0.125)
        for s: Float in [-1, 1] { g.add(MathShape.sphere(0.014, c("20242c"), segments: 5), s * 0.045, 0.46, 0.112) }
        let cap = cone(0.14, 0.006, 0.38, c(hat), segments: 12)
        cap.simdEulerAngles.x = -0.12
        g.add(cap, 0, 0.67, -0.02)
        return g
    }

    /// Five gnomes with their heads together, about 1.5 across. One keeps a lookout over its shoulder.
    private static func gnomes() -> SCNNode {
        let n = SCNNode()
        let looks: [(String, String)] = [("d6263a", "2e6fb5"), ("2e9a5a", "c0463a"), ("d6263a", "3f8f5a"), ("f2b824", "2e6fb5"), ("8a4fc0", "c0463a")]
        for (i, look) in looks.enumerated() {
            let a = Float(i) * 2 * .pi / 5 + 0.3
            let one = gnome(hat: look.0, coat: look.1)
            // Facing the middle, and leaning in; the last one has turned to see who's coming.
            turned(one, x: i == 4 ? 0 : 0.16, y: a + .pi + (i == 4 ? 2.3 : 0))
            n.add(one, sin(a) * 0.5, 0, cos(a) * 0.5)
        }
        return fused(n)
    }

    /// One yellow rubber duck, about 0.3 long, sitting at y = 0 with its beak toward +z.
    private static func rubberDuck() -> SCNNode {
        let d = SCNNode()
        let yellow = gloss("ffd21f", rough: 0.35), orange = c("f08a3c"), black = c("101010")
        d.add(MathShape.sphere(0.13, yellow, segments: 12), 0, 0.07, 0).simdScale = V(0.95, 0.75, 1.25)
        taper(d, V(0, 0.1, -0.11), V(0, 0.19, -0.2), 0.06, 0.012, yellow, segments: 6)
        for s: Float in [-1, 1] { d.add(MathShape.sphere(0.075, yellow, segments: 8), s * 0.105, 0.09, -0.01).simdScale = V(0.4, 0.7, 1.2) }
        d.add(MathShape.sphere(0.088, yellow, segments: 12), 0, 0.2, 0.085)
        d.add(MathShape.sphere(0.042, orange, segments: 8), 0, 0.185, 0.17).simdScale = V(1.25, 0.5, 1.1)
        for s: Float in [-1, 1] { d.add(MathShape.sphere(0.015, black, segments: 6), s * 0.04, 0.228, 0.155) }
        return d
    }

    /// Six rubber ducks in a loose raft about 2 across, on water at y = 0. Each ("duck") bobs in its own time.
    private static func ducks() -> SCNNode {
        let n = SCNNode()
        let raft: [(Float, Float, Float, Float)] = [(-0.8, -0.2, 0.6, 1.0), (-0.3, 0.35, 0.2, 1.1), (0.2, -0.3, 0.9, 0.95), (0.7, 0.2, 0.4, 1.05), (-0.1, -0.8, 1.3, 0.9), (0.45, 0.75, -0.2, 1.0)]
        for (i, (x, z, turn, size)) in raft.enumerated() {
            let holder = SCNNode(), duck = fused(rubberDuck())
            duck.name = "duck"
            holder.addChildNode(duck)
            holder.simdScale = V(repeating: size)
            n.add(holder, x, -0.02, z, ry: turn)
            bob(duck, every: 1.3 + Double(i % 3) * 0.25, after: Double(i) * 0.35)
        }
        return n
    }

    // MARK: The garden

    /// One planting plot: 0.7 square of turned soil with a low wooden edge. `wet`: just watered, and darker for it.
    private static func plot(wet: Bool) -> SCNNode {
        let n = SCNNode()
        let soil = wet ? gloss("3a2619", rough: 0.42) : c("5f4029"), ridge = wet ? gloss("47301f", rough: 0.42) : c("6f4c31")
        let wood = c("b98452"), cap = c("d9a56b")
        n.add(MathShape.box(0.64, plotSoil, 0.64, soil), 0, plotSoil / 2, 0)
        for i in 0..<4 { n.add(MathShape.box(0.6, 0.02, 0.07, ridge, round: 0.01), 0, plotSoil - 0.002, -0.225 + Float(i) * 0.15) }
        for s: Float in [-1, 1] {
            n.add(MathShape.box(0.7, 0.08, 0.04, wood), 0, 0.04, s * 0.33)
            n.add(MathShape.box(0.04, 0.08, 0.62, wood), s * 0.33, 0.04, 0)
            for t: Float in [-1, 1] { n.add(MathShape.box(0.06, 0.1, 0.06, cap), s * 0.33, 0.05, t * 0.33) }
        }
        if wet {
            // What hasn't soaked in yet.
            for (x, z, r) in [(Float(-0.14), Float(0.15), Float(0.075)), (0.16, -0.08, 0.06), (0.02, -0.23, 0.045)] {
                n.add(MathShape.cylinder(r, 0.004, water("6fc4e0"), segments: 10), x, plotSoil + 0.011, z).simdScale = V(1.3, 1, 0.8)
            }
        }
        return fused(n)
    }

    /// The colour each plant's known by: its marker's, and its flowers'.
    private static let plantInk: [String: String] = ["tulip": "e8332f", "daisy": "ffffff", "sunflower": "ffd92e", "rose": "ff5f9e",
                                                     "carrot": "f08a3c", "tomato": "e63a1e", "strawberry": "ff2e55", "pumpkin": "f08a2c"]

    /// A flower's petals: its own colour, or gold with a faint light to it.
    private static func petal(_ hex: String, _ gold: Bool) -> SCNMaterial { gold ? c("ffc21a", glow: 0.45) : c(hex) }

    /// Something growing in a plot, from the soil up (the plot's not part of it). Stage 0 is a mound
    /// with a marker, 1 a sprout, 2 half grown and 3 ready. `gold`: a flower's petals are golden; a
    /// vegetable's the prize one, bigger, with a rosette.
    private static func plant(_ kind: String, _ stage: Int, gold: Bool) -> SCNNode {
        let n = SCNNode()
        let ink = plantInk[kind] ?? "ffffff"
        // The marker stays until there's no mistaking what it is.
        if stage < 3 {
            let at = V(-0.23, 0, -0.21)
            n.add(MathShape.box(0.018, 0.2, 0.01, c("d9a56b")), at.x, 0.1, at.z)
            n.add(MathShape.box(0.115, 0.09, 0.01, c("fff7e6")), at.x, 0.2, at.z + 0.006)
            n.add(MathShape.box(0.085, 0.06, 0.008, c(ink)), at.x, 0.2, at.z + 0.012)
        }
        switch stage {
        case 0:
            n.add(MathShape.sphere(0.13, c("7a5536"), segments: 10), 0, 0, 0).simdScale = V(1, 0.4, 1)
            n.add(MathShape.sphere(0.02, c("e8d8a8"), segments: 5), 0.03, 0.05, 0.02)
        case 1:
            let green = c("7ed957"), stalk = c("5fae52")
            n.add(MathShape.sphere(0.07, c("7a5536"), segments: 8), 0, 0, 0).simdScale = V(1, 0.3, 1)
            bar(n, .zero, V(0, 0.08, 0), 0.012, stalk)
            for s: Float in [-1, 1] { blade(n, V(0, 0.07, 0), V(s * 0.1, 0.14, 0.01), 0.07, green, thick: 0.016) }
        default:
            let full = stage == 3
            switch kind {
            case "tulip": tulips(n, full, gold)
            case "daisy": daisies(n, full, gold)
            case "sunflower": sunflower(n, full, gold)
            case "rose": roses(n, full, gold)
            case "carrot": carrots(n, full, gold)
            case "tomato": tomatoes(n, full, gold)
            case "strawberry": strawberries(n, full, gold)
            default: pumpkin(n, full, gold)
            }
        }
        return fused(n)
    }

    /// Where five of something stand in a plot, or three while they're small.
    private static func spots(_ full: Bool) -> [P] {
        full ? [P(-0.18, -0.14), P(0.17, -0.17), P(0, 0), P(-0.16, 0.17), P(0.18, 0.15)] : [P(-0.15, -0.1), P(0.15, -0.06), P(0, 0.14)]
    }

    /// Tulips: red cups on straight stems, about 0.35 tall; in bud before that.
    private static func tulips(_ n: SCNNode, _ full: Bool, _ gold: Bool) {
        let stem = c("4f9a45"), leaf = c("5fae52"), cup = petal("e8332f", gold), tips = petal("c4221f", gold)
        for (i, s) in spots(full).enumerated() {
            let tall: Float = (full ? 0.25 : 0.15) + Float(i % 3) * 0.02
            let foot = V(s.x, 0, s.y), top = V(s.x, tall, s.y)
            bar(n, foot, top, 0.012, stem)
            for side: Float in [-1, 1] { blade(n, foot, foot + V(side * 0.07, tall * 0.8, side * 0.02), 0.05, leaf) }
            if full {
                n.add(MathShape.sphere(0.052, cup, segments: 8), top.x, top.y + 0.045, top.z).simdScale = V(1, 1.4, 1)
                for k in 0..<3 {
                    let a = Float(k) * 2.094 + Float(i)
                    n.add(cone(0.026, 0.004, 0.055, tips, segments: 5), top.x + cos(a) * 0.028, top.y + 0.1, top.z + sin(a) * 0.028)
                }
            } else {
                n.add(MathShape.sphere(0.022, stem, segments: 6), top.x, top.y + 0.005, top.z)
                n.add(MathShape.sphere(0.026, cup, segments: 6), top.x, top.y + 0.035, top.z).simdScale = V(1, 1.6, 1)
            }
        }
    }

    /// Daisies: white petals round a yellow eye, about 0.3 tall, their faces turned up to the street.
    private static func daisies(_ n: SCNNode, _ full: Bool, _ gold: Bool) {
        let stem = c("4f9a45"), leaf = c("5fae52"), white = petal("ffffff", gold), eye = c(gold ? "c9741a" : "ffc21f")
        for (i, s) in spots(full).enumerated() {
            let tall: Float = (full ? 0.2 : 0.12) + Float(i % 3) * 0.025
            n.add(MathShape.sphere(0.06, leaf, segments: 7), s.x, 0.02, s.y).simdScale = V(1.2, 0.5, 1.2)
            bar(n, V(s.x, 0, s.y), V(s.x, tall, s.y), 0.01, stem)
            if full {
                let head = SCNNode()
                head.add(MathShape.sphere(0.03, eye, segments: 8), 0, 0.006, 0).simdScale = V(1, 0.6, 1)
                for k in 0..<9 {
                    let a = Float(k) * 2 * .pi / 9
                    blade(head, V(cos(a) * 0.018, 0, sin(a) * 0.018), V(cos(a) * 0.08, 0.004, sin(a) * 0.08), 0.034, white, thick: 0.009, segments: 6)
                }
                turned(head, x: 0.55, y: Float(i) * 0.5 - 1)
                n.add(head, s.x, tall + 0.01, s.y)
            } else {
                n.add(MathShape.sphere(0.02, stem, segments: 6), s.x, tall, s.y)
                n.add(MathShape.sphere(0.022, white, segments: 6), s.x, tall + 0.022, s.y).simdScale = V(1, 1.3, 1)
            }
        }
    }

    /// A sunflower, about 1.1 tall, its face to the street; before that a green bud showing yellow.
    private static func sunflower(_ n: SCNNode, _ full: Bool, _ gold: Bool) {
        let stem = c("4f9a45"), leaf = c("5fae52")
        let tall: Float = full ? 0.95 : 0.55
        bar(n, .zero, V(0, tall, 0), full ? 0.024 : 0.018, stem, segments: 8)
        let heights: [Float] = full ? [0.22, 0.42, 0.6, 0.76] : [0.16, 0.3, 0.42]
        for (i, h) in heights.enumerated() {
            let side: Float = i % 2 == 0 ? -1 : 1, reach: Float = full ? 0.24 : 0.16
            blade(n, V(0, h, 0), V(side * reach, h + 0.04, Float(i % 3) * 0.05 - 0.04), reach * 0.6, leaf, thick: 0.014)
        }
        let head = SCNNode()
        if full {
            let petals = petal("ffd92e", gold), seed = c(gold ? "d18a1a" : "6b4a2a", glow: gold ? 0.2 : 0)
            head.add(MathShape.cylinder(0.11, 0.03, stem, segments: 12), 0, -0.012, 0)
            for k in 0..<14 {
                let a = Float(k) * 2 * .pi / 14
                blade(head, V(cos(a) * 0.08, 0, sin(a) * 0.08), V(cos(a) * 0.215, 0.006, sin(a) * 0.215), 0.065, petals, thick: 0.014, segments: 6)
            }
            head.add(MathShape.sphere(0.108, seed, segments: 12), 0, 0.012, 0).simdScale = V(1, 0.3, 1)
            turned(head, x: 1.0)
            n.add(head, 0, tall, 0.035)
        } else {
            head.add(MathShape.sphere(0.06, stem, segments: 8), 0, 0.03, 0)
            head.add(MathShape.sphere(0.036, petal("ffd92e", gold), segments: 8), 0, 0.075, 0)
            for k in 0..<5 {
                let a = Float(k) * 1.257
                blade(head, V(cos(a) * 0.03, 0.03, sin(a) * 0.03), V(cos(a) * 0.075, 0.1, sin(a) * 0.075), 0.04, leaf)
            }
            turned(head, x: 0.35)
            n.add(head, 0, tall, 0)
        }
    }

    /// A rose bush, about 0.5 tall, covered in roses; before that a smaller one in bud.
    private static func roses(_ n: SCNNode, _ full: Bool, _ gold: Bool) {
        let leaves = [c("2f7a3a"), c("3f8f4a"), c("357f3f")], wood = c("5a4032")
        let bloom = petal("ff5f9e", gold), heart = petal("e0337a", gold)
        let k: Float = full ? 1 : 0.62
        bar(n, .zero, V(0, 0.16 * k, 0), 0.02, wood)
        let clumps: [(V, Float)] = [(V(0, 0.2, 0), 0.17), (V(-0.13, 0.27, 0.04), 0.14), (V(0.13, 0.26, -0.03), 0.145), (V(0, 0.35, 0.01), 0.14), (V(0.02, 0.22, 0.14), 0.12)]
        for (i, (p, r)) in clumps.enumerated() { n.add(MathShape.sphere(r * k, leaves[i % 3], segments: 7), p.x * k, p.y * k, p.z * k) }
        let flowers: [V] = [V(0, 0.5, 0.02), V(-0.2, 0.38, 0.1), V(0.21, 0.36, 0.06), V(0.03, 0.34, 0.2), V(-0.1, 0.44, -0.07), V(0.12, 0.45, -0.09), V(-0.16, 0.22, 0.16), V(0.15, 0.2, 0.17)]
        for (i, p) in flowers.enumerated() where full || i < 5 {
            let at = p * k
            if full {
                n.add(MathShape.sphere(0.05, bloom, segments: 8), at.x, at.y, at.z)
                let out = simd_normalize(at - V(0, 0.25, 0)) * 0.028
                n.add(MathShape.sphere(0.03, heart, segments: 6), at.x + out.x, at.y + out.y, at.z + out.z)
            } else {
                n.add(MathShape.sphere(0.022, bloom, segments: 6), at.x, at.y, at.z).simdScale = V(1, 1.4, 1)
            }
        }
    }

    /// A blue rosette on a stick: this one won.
    private static func rosette(_ n: SCNNode, at p: V) {
        let blue = c("2f6fe0"), pale = c("6fa8ff")
        bar(n, p, p + V(0, 0.3, 0), 0.009, c("d9a56b"))
        let r = SCNNode()
        for (radius, depth, m) in [(Float(0.085), Float(0.012), blue), (0.06, 0.018, pale), (0.032, 0.024, c("ffd23a", glow: 0.3))] {
            let disc = MathShape.cylinder(radius, depth, m, segments: 12)
            disc.simdEulerAngles.x = .pi / 2
            r.addChildNode(disc)
        }
        for s: Float in [-1, 1] { beam(r, V(s * 0.02, -0.05, -0.004), V(s * 0.055, -0.19, -0.004), 0.04, 0.006, blue, facing: V(0, 0, 1)) }
        r.simdEulerAngles.x = -0.3
        n.add(r, p.x, p.y + 0.33, p.z + 0.012)
    }

    /// Carrots: feathery tops with orange shoulders showing; the prize one's a whopper.
    private static func carrots(_ n: SCNNode, _ full: Bool, _ prize: Bool) {
        let top = c("4fae4a"), pale = c("6fc45a"), orange = c("f08a3c"), ring = c("d9742c")
        func carrot(_ at: P, _ size: Float) {
            if full {
                // Its shoulders, standing well out of the soil so the orange shows under the leaves.
                n.add(cone(0.045 * size, 0.062 * size, 0.09 * size, orange, segments: 8), at.x, 0.035 * size, at.y)
                n.add(MathShape.cylinder(0.063 * size, 0.01 * size, ring, segments: 8), at.x, 0.045 * size, at.y)
                n.add(MathShape.sphere(0.056 * size, orange, segments: 8), at.x, 0.078 * size, at.y).simdScale = V(1, 0.45, 1)
            }
            let crown = V(at.x, full ? 0.085 * size : 0, at.y), reach: Float = (full ? 0.22 : 0.13) * size
            blade(n, crown, crown + V(0, reach, 0), 0.045 * size, pale)
            for k in 0..<5 {
                let a = Float(k) * 1.257 + at.x * 9
                blade(n, crown, crown + V(cos(a) * reach * 0.5, reach * 0.85, sin(a) * reach * 0.5), 0.045 * size, top)
            }
        }
        if prize {
            carrot(P(0, 0.02), 2.3)
            for s in [P(-0.2, -0.18), P(0.21, -0.2)] { carrot(s, 1) }
            rosette(n, at: V(0.24, 0, 0.22))
        } else {
            for s in spots(true) { carrot(s, 1) }
        }
    }

    /// A tomato plant tied to a stake, hung with red tomatoes; the prize one's are huge.
    private static func tomatoes(_ n: SCNNode, _ full: Bool, _ prize: Bool) {
        let leaves = [c("3f8f4a"), c("4fa052"), c("357f3f")], stem = c("4f9a45"), red = gloss(prize ? "f0321a" : "e63a1e", rough: 0.3)
        let k: Float = full ? (prize ? 1.12 : 1) : 0.66
        bar(n, V(0.04, 0, -0.04), V(0.04, 0.66 * k, -0.04), 0.013, c("c9a26b"))
        bar(n, .zero, V(0, 0.5 * k, 0), 0.016, stem)
        let clumps: [(V, Float)] = [(V(0, 0.17, 0), 0.13), (V(-0.1, 0.3, 0.03), 0.115), (V(0.11, 0.33, -0.02), 0.12), (V(0, 0.46, 0.02), 0.11)]
        for (i, (p, r)) in clumps.enumerated() { n.add(MathShape.sphere(r * k, leaves[i % 3], segments: 7), p.x * k, p.y * k, p.z * k).simdScale = V(1, 0.85, 1) }
        // Tied on, twice.
        for h: Float in [0.25, 0.48] { n.add(torus(0.04, 0.006, c("f4f1ea"), segments: 8), 0.02, h * k, -0.02) }
        if full {
            let fruit: [V] = prize ? [V(0.14, 0.2, 0.1), V(-0.15, 0.25, 0.09), V(0.03, 0.36, 0.15), V(-0.1, 0.46, 0.07), V(0.16, 0.44, 0.03)]
                : [V(0.13, 0.19, 0.08), V(-0.14, 0.22, 0.07), V(0.05, 0.3, 0.14), V(-0.05, 0.4, 0.12), V(0.16, 0.38, 0.04), V(-0.15, 0.4, -0.01), V(0.02, 0.13, 0.13)]
            let r: Float = prize ? 0.085 : 0.048
            for p in fruit {
                n.add(MathShape.sphere(r, red, segments: 10), p.x * k, p.y * k, p.z * k).simdScale = V(1, 0.88, 1)
                n.add(MathShape.cylinder(r * 0.42, 0.008, stem, segments: 5), p.x * k, p.y * k + r * 0.86, p.z * k)
            }
            if prize { rosette(n, at: V(0.25, 0, 0.23)) }
        } else {
            for p in [V(0.1, 0.2, 0.09), V(-0.1, 0.27, 0.08), V(0.03, 0.34, 0.1)] { n.add(MathShape.sphere(0.02, c("ffd92e"), segments: 5), p.x, p.y, p.z) }
            if prize { rosette(n, at: V(0.25, 0, 0.23)) }
        }
    }

    /// A strawberry plant, low and leafy, with its berries lying round it; the prize one's are enormous.
    private static func strawberries(_ n: SCNNode, _ full: Bool, _ prize: Bool) {
        let leaves = [c("3f9a45"), c("4fae4a")], red = c("f0203c"), cap = c("5fbf4a")
        let reach: Float = full ? 0.2 : 0.13
        for k in 0..<7 {
            let a = Float(k) * 2 * .pi / 7
            blade(n, V(0, 0.03, 0), V(cos(a) * reach, 0.1, sin(a) * reach), reach * 0.62, leaves[k % 2], thick: 0.02)
        }
        n.add(MathShape.sphere(0.07, leaves[1], segments: 7), 0, 0.09, 0).simdScale = V(1, 0.6, 1)
        func flower(_ p: V) {
            n.add(MathShape.sphere(0.028, c("ffffff"), segments: 6), p.x, p.y, p.z).simdScale = V(1, 0.45, 1)
            n.add(MathShape.sphere(0.012, c("ffd23a"), segments: 5), p.x, p.y + 0.01, p.z)
        }
        if full {
            let size: Float = prize ? 1.9 : 1
            let count = prize ? 4 : 7
            for k in 0..<count {
                let a = Float(k) * 2 * .pi / Float(count) + 0.5, r: Float = prize ? 0.23 : 0.22 + Float(k % 2) * 0.03
                let berry = SCNNode()
                berry.add(cone(0.012 * size, 0.036 * size, 0.06 * size, red, segments: 8), 0, 0.03 * size, 0)
                berry.add(MathShape.sphere(0.036 * size, red, segments: 8), 0, 0.06 * size, 0).simdScale = V(1, 0.55, 1)
                berry.add(MathShape.cylinder(0.026 * size, 0.008, cap, segments: 5), 0, 0.078 * size, 0)
                // Lying with its point out and its cap to the plant.
                turned(berry, x: -1.25, y: .pi / 2 - a)
                n.add(berry, cos(a) * r, 0.032 * size + 0.006, sin(a) * r)
            }
            flower(V(0.05, 0.13, 0.04))
            if prize { rosette(n, at: V(0.27, 0, -0.24)) }
        } else {
            for p in [V(0.07, 0.13, 0.05), V(-0.08, 0.12, 0.02), V(0, 0.13, -0.08), V(0.12, 0.1, -0.06)] { flower(p) }
            if prize { rosette(n, at: V(0.25, 0, 0.23)) }
        }
    }

    /// A fat pumpkin on its vine; before that the vine, its leaves and a flower. The prize one fills the plot.
    private static func pumpkin(_ n: SCNNode, _ full: Bool, _ prize: Bool) {
        let skin = stripes("f08a2c", "d96a1c", 10, thin: 0.25), stem = c("5f7a2f"), vine = c("3f8f4a"), leaf = c("4fae4a")
        let run: [V] = [V(-0.3, 0.025, -0.26), V(-0.1, 0.03, -0.29), V(0.16, 0.03, -0.24), V(0.29, 0.03, -0.04), V(0.27, 0.03, 0.2), V(0.08, 0.03, 0.29)]
        pipe(n, run, 0.016, vine)
        for (i, p) in run.enumerated() {
            let pad = MathShape.cylinder(0.085, 0.014, leaf, segments: 7)
            turned(pad, x: 0.35, y: Float(i) * 1.1)
            n.add(pad, p.x * 1.02, 0.09, p.z * 1.02)
            bar(n, p, V(p.x * 1.02, 0.085, p.z * 1.02), 0.008, vine, segments: 4)
        }
        if full {
            let r: Float = prize ? 0.29 : 0.2
            let at = prize ? V(-0.02, 0, 0.0) : V(-0.02, 0, 0.04)
            n.add(MathShape.sphere(r, skin, segments: 14), at.x, r * 0.76, at.z).simdScale = V(1, 0.78, 1)
            taper(n, V(at.x, r * 1.5, at.z), V(at.x + 0.03, r * 1.5 + 0.09, at.z - 0.01), r * 0.16, r * 0.1, stem, segments: 6)
            if prize { rosette(n, at: V(0.27, 0, 0.27)) }
        } else {
            n.add(MathShape.sphere(0.06, c("8fbf3a"), segments: 8), 0.02, 0.05, 0.05).simdScale = V(1, 0.8, 1)
            for k in 0..<5 {
                let a = Float(k) * 1.257
                blade(n, V(-0.12, 0.05, 0.1), V(-0.12 + cos(a) * 0.06, 0.09, 0.1 + sin(a) * 0.06), 0.045, c("ffd92e"))
            }
            if prize { rosette(n, at: V(0.25, 0, 0.23)) }
        }
    }

    /// Water from a can: three streams of drops ("drops") in an arc, about 0.5, coming down on the origin from the west.
    private static func watering() -> SCNNode {
        let n = SCNNode(), drops = SCNNode()
        drops.name = "drops"
        let blues = [c("5ab8ff", glow: 0.4), c("a8dcff", glow: 0.4)]
        for (s, spread) in [Float(-0.11), 0, 0.11].enumerated() {
            for i in 0..<6 {
                let t = (Float(i) + 0.5 + Float(s) * 0.3) / 6.4
                let drop = MathShape.sphere(0.02 + Float((i + s) % 2) * 0.006, blues[(i + s) % 2], segments: 6)
                drop.simdScale = V(0.8, 1.4, 0.8)
                drop.castsShadow = false
                drops.add(drop, -0.36 + 0.38 * t, 0.42 + 0.26 * t - 0.64 * t * t, spread * t)
            }
        }
        n.addChildNode(drops)
        return n
    }

    /// Three red hearts ("heart"), one over another and smaller as they go up, about 0.6 in all. They're made still.
    private static func hearts() -> SCNNode {
        let n = SCNNode()
        let red = c("ff3b5c", glow: 0.45)
        for (size, x, y) in [(Float(0.2), Float(0), Float(0.02)), (0.15, 0.07, 0.27), (0.11, -0.04, 0.47)] {
            let heart = cut(heartPoints(size), 0.035, red, round: 0.01)
            heart.name = "heart"
            heart.castsShadow = false
            n.add(heart, x, y, 0)
        }
        return n
    }

    // MARK: Finds

    /// Something about the town to be picked up, a little bigger and brighter than life so it shows
    /// from across the street: lying on the ground, flying over it ("bug"), dug up on a heap of
    /// earth, or fished out.
    private static func find(_ id: String) -> SCNNode? {
        switch id {
        case "acorn", "pinecone", "feather", "shell", "mushroom", "baseball", "marble", "clover", "bottlecap", "oldkey": return lying(id)
        case "butterfly", "dragonfly", "firefly", "ladybird", "beetle": return bug(id)
        case "fossil", "arrowhead", "oldcoin", "geode", "bone": return dug(id)
        case "goldfish", "trout", "koi": return fish(id)
        case "boot": return boot()
        case "conch", "starfish", "seaglass", "sanddollar", "driftwood", "pearl": return washedUp(id)
        default: return nil
        }
    }

    /// What the tide's left on the beach by the Huzz House.
    private static func washedUp(_ id: String) -> SCNNode {
        let n = SCNNode()
        switch id {
        case "conch":
            // A fat spiral, pink inside, with a point to it.
            let body = MathShape.sphere(0.12, c("ffd9c2"), segments: 12)
            body.simdScale = V(1.25, 0.8, 0.85)
            n.add(body, 0, 0.09, 0)
            n.add(cone(0.085, 0.004, 0.2, c("f7b79c"), segments: 9), 0.16, 0.1, 0).simdEulerAngles = V(0, 0, -1.45)
            for i in 0..<4 { n.add(MathShape.sphere(0.03, c("fff1e6"), segments: 6), -0.02 + Float(i) * 0.045, 0.165 - Float(i) * 0.008, 0.02) }
            let lip = MathShape.sphere(0.07, c("f58aa0"), segments: 10)
            lip.simdScale = V(1.1, 0.35, 0.7)
            n.add(lip, -0.06, 0.07, 0.07)
        case "starfish":
            let arm = c("f5843c"), dot = c("ffd9a8")
            for i in 0..<5 {
                let a = Float(i) / 5 * 2 * .pi
                let limb = cone(0.055, 0.012, 0.2, arm, segments: 7)
                limb.simdEulerAngles = V(.pi / 2, -a, 0)
                n.add(limb, sin(a) * 0.11, 0.035, cos(a) * 0.11)
                n.add(MathShape.sphere(0.014, dot, segments: 5), sin(a) * 0.1, 0.075, cos(a) * 0.1)
            }
            let middle = MathShape.sphere(0.07, arm, segments: 10)
            middle.simdScale = V(1, 0.55, 1)
            n.add(middle, 0, 0.04, 0)
        case "seaglass":
            // Three worn pieces: green, pale blue and brown.
            for (i, hex) in ["5fc79a", "a9e3ee", "c9a36a"].enumerated() {
                let piece = MathShape.box(0.11 - Float(i) * 0.02, 0.035, 0.085, MathMat.color(hex, glow: 0.25), round: 0.015)
                n.add(piece, Float(i - 1) * 0.11, 0.022, Float(i % 2) * 0.07, ry: Float(i) * 0.9)
            }
        case "sanddollar":
            n.add(MathShape.cylinder(0.14, 0.028, c("f6efe0"), segments: 20), 0, 0.016, 0)
            for i in 0..<5 {
                let a = Float(i) / 5 * 2 * .pi
                let petal = MathShape.sphere(0.03, c("d9cdb4"), segments: 6)
                petal.simdScale = V(0.7, 0.2, 1.5)
                petal.simdEulerAngles.y = a
                n.add(petal, sin(a) * 0.06, 0.032, cos(a) * 0.06)
            }
        case "driftwood":
            let grey = c("b7ab9a")
            let trunk = MathShape.cylinder(0.05, 0.5, grey, segments: 7)
            trunk.simdEulerAngles = V(0, 0.3, .pi / 2 - 0.08)
            n.add(trunk, 0, 0.06, 0)
            let fork = MathShape.cylinder(0.03, 0.22, grey, segments: 6)
            fork.simdEulerAngles = V(0.6, 0.3, 0.9)
            n.add(fork, 0.1, 0.12, 0.05)
        default:
            // A pearl, in half of the oyster that made it.
            let shell = MathShape.sphere(0.13, c("8f8a80"), segments: 12)
            shell.simdScale = V(1, 0.3, 0.85)
            n.add(shell, 0, 0.03, 0)
            let lining = MathShape.sphere(0.11, c("f3ece4"), segments: 12)
            lining.simdScale = V(1, 0.2, 0.85)
            n.add(lining, 0, 0.055, 0)
            n.add(MathShape.sphere(0.05, MathMat.color("fffaf2", glow: 0.5), segments: 12), 0, 0.105, 0)
        }
        return n
    }

    /// What's dropped, fallen or grown where it lies.
    private static func lying(_ id: String) -> SCNNode {
        let n = SCNNode()
        switch id {
        case "acorn":
            let a = SCNNode()
            a.add(MathShape.sphere(0.085, c("dba25c"), segments: 10), 0, 0, 0).simdScale = V(1, 1.3, 1)
            a.add(cone(0.003, 0.022, 0.04, c("8a5a34"), segments: 6), 0, -0.12, 0)
            a.add(MathShape.sphere(0.094, c("7a4f2a"), segments: 10), 0, 0.072, 0).simdScale = V(1, 0.52, 1)
            a.add(MathShape.cylinder(0.014, 0.06, c("5a3a22"), segments: 6), 0, 0.14, 0)
            turned(a, y: 0.5, z: 1.15)
            n.add(a, 0.02, 0.09, 0)
        case "pinecone":
            let p = SCNNode()
            let radii: [Float] = [0.07, 0.092, 0.096, 0.084, 0.064, 0.04]
            for (i, r) in radii.enumerated() {
                p.add(cone(r, r * 0.5, 0.062, c(i % 2 == 0 ? "8a5a34" : "a8713f"), segments: 7), 0, Float(i) * 0.046, 0, ry: Float(i) * 0.45)
            }
            p.add(MathShape.sphere(0.03, c("a8713f"), segments: 6), 0, 0.27, 0)
            p.add(MathShape.cylinder(0.014, 0.04, c("5a3a22"), segments: 5), 0, -0.045, 0)
            turned(p, y: -0.6, z: 1.2)
            n.add(p, 0.1, 0.095, 0.05)
        case "feather":
            let f = SCNNode()
            func edge(_ from: Float, _ grow: Float) -> [P] {
                let steps = 10
                var points: [P] = []
                for i in 0...steps {
                    let t = from + (1 - from) * Float(i) / Float(steps)
                    points.append(P((0.052 * sin(.pi * pow(t, 0.7)) + 0.004) * grow, t * 0.32))
                }
                for i in (0...steps).reversed() {
                    let t = from + (1 - from) * Float(i) / Float(steps)
                    points.append(P((-0.04 * sin(.pi * pow(t, 0.7)) - 0.004) * grow, t * 0.32))
                }
                return points
            }
            f.addChildNode(cut(edge(0, 1), 0.008, c("3f8fe0")))
            f.add(cut(edge(0.7, 1.02), 0.008, c("eaf6ff")), 0, 0, 0.003)
            bar(f, V(0, -0.07, 0.003), V(0, 0.31, 0.003), 0.007, c("f4f1ea"), segments: 5)
            turned(f, x: -1.2, y: 0.9)
            n.add(f, -0.08, 0.04, 0.09)
        case "shell":
            let s = SCNNode()
            for i in 0..<7 {
                let a = Float(i - 3) * 0.3
                blade(s, .zero, V(sin(a) * 0.25, cos(a) * 0.25, 0), 0.085, c(i % 2 == 0 ? "ffb49a" : "ffe3d3"), thick: 0.045, facing: V(0, 0, 1))
            }
            s.add(MathShape.box(0.1, 0.04, 0.045, c("f09a80"), round: 0.012), 0, -0.004, 0)
            turned(s, x: -0.95, y: 0.4)
            n.add(s, 0, 0.035, 0.09)
        case "mushroom":
            func mushroom(_ k: Float) -> SCNNode {
                let m = SCNNode()
                m.add(cone(0.05, 0.036, 0.15, c("fff4e0"), segments: 8), 0, 0.075, 0)
                m.add(MathShape.cylinder(0.122, 0.022, c("f3e3c4"), segments: 12), 0, 0.146, 0)
                m.add(MathShape.sphere(0.13, c("e0362f"), segments: 12), 0, 0.15, 0).simdScale = V(1, 0.66, 1)
                for (x, z) in [(Float(0), Float(0)), (0.07, 0.03), (-0.06, 0.05), (0.01, -0.08), (-0.04, -0.03), (0.06, -0.06), (0.0, 0.09)] {
                    let up = (max(0, 0.0169 - x * x - z * z)).squareRoot() * 0.66
                    m.add(MathShape.sphere(0.022, c("ffffff"), segments: 6), x, 0.15 + up, z).simdScale = V(1, 0.5, 1)
                }
                return m.scaled(k)
            }
            n.add(mushroom(1), -0.03, 0, 0)
            n.add(mushroom(0.55), 0.13, 0, 0.07, ry: 1)
        case "baseball":
            let b = SCNNode()
            b.addChildNode(MathShape.sphere(0.1, c("fbf7ee"), segments: 14))
            for s: Float in [-1, 1] {
                let seam = torus(0.083, 0.008, c("d6263a"), segments: 18)
                seam.simdEulerAngles.z = .pi / 2
                b.add(seam, s * 0.057, 0, 0)
            }
            turned(b, x: 0.5, y: 0.7, z: 0.3)
            n.add(b, 0, 0.1, 0)
        case "marble":
            let swirl = polished("town-marble", rough: 0.1, metal: 0, glow: 0.3) { g, size in
                g.fill("16b8c8", CGRect(origin: .zero, size: size))
                for (k, hex) in ["ffffff", "ffd23a", "ff4fa0"].enumerated() {
                    g.setStrokeColor(ui(hex).cgColor)
                    g.setLineWidth(20)
                    g.move(to: CGPoint(x: 30 + CGFloat(k) * 80, y: 0))
                    g.addCurve(to: CGPoint(x: 60 + CGFloat(k) * 80, y: size.height),
                               control1: CGPoint(x: 110 + CGFloat(k) * 80, y: size.height * 0.3), control2: CGPoint(x: -20 + CGFloat(k) * 80, y: size.height * 0.7))
                    g.strokePath()
                }
            }
            n.add(MathShape.sphere(0.09, swirl, segments: 16), 0, 0.09, 0).simdEulerAngles = V(0.4, 0.3, 0.5)
        case "clover":
            let k = SCNNode()
            let green = c("3fc24a", glow: 0.15)
            for i in 0..<4 {
                let leaf = cut(heartPoints(0.115), 0.014, green, round: 0.004)
                leaf.simdEulerAngles.z = Float(i) * .pi / 2 + .pi / 4
                k.addChildNode(leaf)
            }
            k.add(MathShape.sphere(0.016, c("8fe07a"), segments: 6), 0, 0, 0.008)
            turned(k, x: -0.85, y: 0.3)
            n.add(k, 0, 0.1, 0)
            bar(n, V(0.03, 0, 0.06), V(0, 0.095, 0.005), 0.01, c("3a9a42"))
        case "bottlecap":
            let top = MathMat.drawn("town-bottlecap", 128, 128) { g, size in
                g.fill("e0362f", CGRect(origin: .zero, size: size))
                g.setStrokeColor(ui("ffffff").cgColor)
                g.setLineWidth(9)
                g.strokeEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 22, dy: 22))
                g.setFillColor(ui("ffd23a").cgColor)
                g.fillEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 44, dy: 44))
            }
            let silver = metal("c9d0d6", glow: 0.1), crimps = stripes("d6dce2", "9aa3ad", 20, thin: 0.5)
            let cap = SCNCylinder(radius: 0.1, height: 0.03)
            cap.radialSegmentCount = 20
            cap.materials = [crimps, top, silver]
            let b = SCNNode()
            b.addChildNode(SCNNode(geometry: cap))
            b.add(cone(0.114, 0.1, 0.022, crimps, segments: 20), 0, -0.02, 0)
            turned(b, x: 0.75, y: 0.4)
            n.add(b, 0, 0.085, 0)
            n.add(MathShape.sphere(0.05, c("9a9ea6"), segments: 7), -0.02, 0.025, -0.05).simdScale = V(1.2, 0.7, 1)
        default:
            // The old key: a ring to hold it by, a long shank and two teeth.
            let k = SCNNode()
            let brass = metal("dba520", glow: 0.25)
            let bow = torus(0.052, 0.015, brass, segments: 14)
            bow.simdEulerAngles.x = .pi / 2
            k.add(bow, -0.11, 0, 0)
            bar(k, V(-0.06, 0, 0), V(0.17, 0, 0), 0.014, brass, segments: 8)
            k.add(MathShape.sphere(0.022, brass, segments: 8), -0.045, 0, 0)
            for x: Float in [0.115, 0.155] { k.add(MathShape.box(0.026, 0.06, 0.02, brass), x, -0.036, 0) }
            turned(k, x: -1.15, y: 0.5)
            n.add(k, 0, 0.05, 0.03)
        }
        return fused(n)
    }

    /// Going in a small figure of eight about where it hangs.
    private static func flutter(_ bug: SCNNode, height: Float, across: Float = 0.13, up: Float = 0.05, every: Double = 3.4) {
        bug.simdPosition = V(0, height, 0)
        let loop = SCNAction.customAction(duration: every) { node, t in
            let a = Float(t) / Float(every) * 2 * .pi
            node.simdPosition = V(sin(a) * across, height + sin(2 * a) * up, cos(a) * across * 0.3)
        }
        bug.runAction(.repeatForever(loop))
    }

    /// A leaf lying a hand's height off the ground, for a bug to sit on: its top is at y = 0.1 over the origin.
    private static func perch(_ n: SCNNode) {
        let leaf = c("4fae4a"), rib = c("8fd45a")
        bar(n, V(-0.19, 0, 0), V(-0.17, 0.07, 0), 0.012, leaf)
        blade(n, V(-0.19, 0.065, 0), V(0.2, 0.1, 0), 0.24, leaf, thick: 0.02)
        bar(n, V(-0.17, 0.076, 0), V(0.18, 0.107, 0), 0.006, rib, segments: 4)
    }

    /// A bug ("bug"): a butterfly, a dragonfly or a firefly in the air over the origin, or a ladybird or a beetle on a leaf.
    private static func bug(_ id: String) -> SCNNode {
        let n = SCNNode(), bug = SCNNode()
        bug.name = "bug"
        let dark = c("20242c")
        switch id {
        case "butterfly":
            let body = capsule(0.013, 0.13, dark)
            body.simdEulerAngles.x = .pi / 2
            bug.addChildNode(body)
            bug.add(MathShape.sphere(0.02, dark, segments: 6), 0, 0, 0.07)
            for s: Float in [-1, 1] { bar(bug, V(s * 0.005, 0.005, 0.08), V(s * 0.04, 0.03, 0.13), 0.003, dark, segments: 4) }
            let fore: [P] = [P(0.012, -0.012), P(0.05, 0.085), P(0.13, 0.11), P(0.16, 0.07), P(0.125, 0.012)]
            let hind: [P] = [P(0.012, -0.005), P(0.105, 0.0), P(0.125, -0.05), P(0.088, -0.098), P(0.035, -0.082), P(0.012, -0.04)]
            let orange = c("ff8a1f", glow: 0.25), yellow = c("ffc61f", glow: 0.25)
            for s: Float in [-1, 1] {
                let wing = SCNNode()
                wing.add(laid(fore.map { P($0.x * s, $0.y) }, 0.005, orange), 0, 0.004, 0)
                wing.add(laid(hind.map { P($0.x * s, $0.y) }, 0.005, yellow), 0, 0, 0)
                wing.add(MathShape.sphere(0.014, c("ffffff"), segments: 5), s * 0.125, 0.007, 0.075).simdScale = V(1, 0.3, 1)
                bug.addChildNode(wing)
                wing.simdEulerAngles.z = s * 0.9
                let down = SCNAction.rotateTo(x: 0, y: 0, z: CGFloat(-s * 0.15), duration: 0.16), up = SCNAction.rotateTo(x: 0, y: 0, z: CGFloat(s * 0.9), duration: 0.16)
                down.timingMode = .easeInEaseOut
                up.timingMode = .easeInEaseOut
                wing.runAction(.repeatForever(.sequence([down, up])))
            }
            bug.simdEulerAngles.y = 0.5
            flutter(bug, height: 0.7)
        case "dragonfly":
            let teal = c("16c2b0", glow: 0.3), wing = c("dff6ff", glow: 0.4, alpha: 0.7)
            taper(bug, V(0, 0, 0.03), V(0, 0, -0.22), 0.016, 0.008, teal, segments: 6)
            bug.add(MathShape.sphere(0.032, c("0f9a8c", glow: 0.2), segments: 8), 0, 0.004, 0.06)
            bug.add(MathShape.sphere(0.026, teal, segments: 8), 0, 0.004, 0.105)
            for s: Float in [-1, 1] {
                bug.add(MathShape.sphere(0.018, c("2a6f3a"), segments: 6), s * 0.02, 0.012, 0.118)
                blade(bug, V(s * 0.01, 0.018, 0.07), V(s * 0.19, 0.03, 0.1), 0.05, wing, thick: 0.004).castsShadow = false
                blade(bug, V(s * 0.01, 0.018, 0.04), V(s * 0.17, 0.03, -0.01), 0.045, wing, thick: 0.004).castsShadow = false
            }
            bug.simdEulerAngles.y = -0.6
            flutter(bug, height: 0.8, across: 0.16, up: 0.04, every: 2.6)
        case "firefly":
            let body = capsule(0.016, 0.07, dark)
            body.simdEulerAngles.x = .pi / 2
            bug.add(body, 0, 0, 0.03)
            bug.add(MathShape.sphere(0.036, c("e2ff4a", glow: 1.4), segments: 8), 0, 0, -0.03).simdScale = V(1, 1, 1.3)
            for s: Float in [-1, 1] { blade(bug, V(s * 0.005, 0.014, 0.03), V(s * 0.075, 0.04, -0.01), 0.035, c("ffffff", alpha: 0.6), thick: 0.004).castsShadow = false }
            // The light round it, coming and going.
            let halo = MathShape.sphere(0.085, c("f4ffb0", alpha: 0.12), segments: 10)
            halo.castsShadow = false
            bug.add(halo, 0, 0, -0.03)
            halo.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.25, duration: 0.9), .fadeOpacity(to: 1, duration: 0.7), .wait(duration: 0.4)])))
            flutter(bug, height: 0.6, across: 0.1, up: 0.06, every: 4.2)
        case "ladybird":
            perch(n)
            let red = gloss("e3262f", rough: 0.25)
            bug.add(MathShape.sphere(0.07, red, segments: 12), 0, 0.008, 0).simdScale = V(1, 0.64, 1.15)
            func on(_ x: Float, _ z: Float) -> V { V(x, 0.008 + 0.64 * max(0, 0.0049 - x * x - (z / 1.15) * (z / 1.15)).squareRoot(), z) }
            for (x, z) in [(Float(0.03), Float(0.03)), (-0.03, 0.03), (0.04, -0.025), (-0.04, -0.025), (0.018, -0.06), (-0.018, -0.06)] {
                let p = on(x, z)
                bug.add(MathShape.sphere(0.014, dark, segments: 6), p.x, p.y, p.z).simdScale = V(1, 0.5, 1)
            }
            bug.add(MathShape.box(0.006, 0.01, 0.13, dark), 0, 0.05, -0.012)
            bug.add(MathShape.sphere(0.036, dark, segments: 8), 0, 0.016, 0.075)
            for s: Float in [-1, 1] { bug.add(MathShape.sphere(0.011, c("ffffff"), segments: 5), s * 0.02, 0.03, 0.098) }
            sit(bug)
        default:
            // A beetle, green and purple as the light catches it, with a horn.
            perch(n)
            let green = metal("2fd07a", rough: 0.25, glow: 0.25), purple = metal("8a4fd8", rough: 0.25, glow: 0.25)
            bug.add(MathShape.sphere(0.066, green, segments: 12), 0, 0.01, -0.02).simdScale = V(0.95, 0.62, 1.35)
            bug.add(MathShape.box(0.005, 0.01, 0.15, dark), 0, 0.05, -0.03)
            bug.add(MathShape.sphere(0.046, purple, segments: 8), 0, 0.012, 0.07).simdScale = V(1.15, 0.62, 0.8)
            bug.add(MathShape.sphere(0.028, dark, segments: 8), 0, 0.012, 0.112)
            taper(bug, V(0, 0.02, 0.12), V(0, 0.075, 0.155), 0.012, 0.004, dark, segments: 5)
            for s: Float in [-1, 1] {
                for z: Float in [-0.06, 0, 0.06] { pipe(bug, [V(s * 0.04, 0.01, z), V(s * 0.085, 0.03, z * 1.3), V(s * 0.11, -0.005, z * 1.5)], 0.005, dark, segments: 4) }
            }
            sit(bug)
        }
        n.addChildNode(bug)
        return n
    }

    /// A bug on its leaf, looking about: turned a little one way and the other.
    private static func sit(_ bug: SCNNode) {
        bug.simdPosition = V(0.02, 0.1, 0)
        bug.simdEulerAngles.y = 0.9
        let one = SCNAction.rotateTo(x: 0, y: 0.45, z: 0, duration: 1.4), other = SCNAction.rotateTo(x: 0, y: 0.9, z: 0, duration: 1.4)
        one.timingMode = .easeInEaseOut
        other.timingMode = .easeInEaseOut
        bug.runAction(.repeatForever(.sequence([.wait(duration: 1.2), one, .wait(duration: 0.8), other])))
    }

    /// Something dug up, shown on the little heap of earth it came out of.
    private static func dug(_ id: String) -> SCNNode {
        let n = SCNNode()
        let earth = c("7a5536"), clod = c("94694a")
        n.add(MathShape.sphere(0.23, earth, segments: 9), 0, 0, 0).simdScale = V(1, 0.42, 0.92)
        for (x, z, r) in [(Float(0.2), Float(0.1), Float(0.05)), (-0.21, 0.06, 0.04), (0.08, 0.2, 0.035), (-0.12, -0.17, 0.045), (0.16, -0.14, 0.03)] {
            n.add(MathShape.sphere(r, clod, segments: 6), x, r * 0.5, z)
        }
        let item = SCNNode()
        switch id {
        case "fossil":
            let stone = c("cbbf9f")
            let face = MathMat.drawn("town-fossil", 256, 256) { g, size in
                g.fill("dbcfb1", CGRect(origin: .zero, size: size))
                g.setStrokeColor(ui("8a7858").cgColor)
                g.setLineCap(.round)
                let mid = CGPoint(x: size.width / 2, y: size.height / 2)
                // The shell's coil, wider as it goes out, and the ribs across its last turn.
                for i in 0..<120 {
                    let t0 = CGFloat(i) / 120, t1 = CGFloat(i + 1) / 120
                    let a0 = t0 * 3.1 * 2 * .pi, a1 = t1 * 3.1 * 2 * .pi, r0 = 8 + t0 * 100, r1 = 8 + t1 * 100
                    g.setLineWidth(6 + t0 * 10)
                    g.move(to: CGPoint(x: mid.x + cos(a0) * r0, y: mid.y + sin(a0) * r0))
                    g.addLine(to: CGPoint(x: mid.x + cos(a1) * r1, y: mid.y + sin(a1) * r1))
                    g.strokePath()
                }
                g.setLineWidth(5)
                for k in 0..<18 {
                    let a = CGFloat(k) / 18 * 2 * .pi
                    g.move(to: CGPoint(x: mid.x + cos(a) * 88, y: mid.y + sin(a) * 88))
                    g.addLine(to: CGPoint(x: mid.x + cos(a) * 122, y: mid.y + sin(a) * 122))
                }
                g.strokePath()
            }
            let disc = SCNCylinder(radius: 0.13, height: 0.05)
            disc.radialSegmentCount = 14
            disc.materials = [stone, face, stone]
            item.addChildNode(SCNNode(geometry: disc))
            turned(item, x: 0.8, y: 0.25)
            n.add(item, 0, 0.17, 0)
        case "arrowhead":
            let edge: [P] = [P(0, 0.14), P(0.065, 0), P(0.038, -0.04), P(0.055, -0.07), P(0.02, -0.07), P(0.02, -0.105),
                             P(-0.02, -0.105), P(-0.02, -0.07), P(-0.055, -0.07), P(-0.038, -0.04), P(-0.065, 0)]
            item.addChildNode(cut(edge, 0.03, c("a9bccb"), round: 0.01))
            item.add(cut([P(0, 0.11), P(0.027, 0), P(0, -0.035), P(-0.027, 0)], 0.012, c("6f8496")), 0, 0, 0.012)
            item.simdScale = V(repeating: 1.35)
            turned(item, x: -0.6, y: 0.2, z: 0.3)
            n.add(item, 0, 0.2, 0.03)
        case "oldcoin":
            let gold = metal("f2c230", glow: 0.25)
            let face = polished("town-coin", rough: 0.35, metal: 0.6, glow: 0.3) { g, size in
                g.fill("f2c230", CGRect(origin: .zero, size: size))
                g.setStrokeColor(ui("b8860b").cgColor)
                g.setLineWidth(12)
                g.strokeEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 26, dy: 26))
                // A star in the middle.
                g.setFillColor(ui("b8860b").cgColor)
                for i in 0..<10 {
                    let r: CGFloat = i % 2 == 0 ? 62 : 26, a = CGFloat(i) * .pi / 5 - .pi / 2
                    let p = CGPoint(x: size.width / 2 + cos(a) * r, y: size.height / 2 + sin(a) * r)
                    if i == 0 { g.move(to: p) } else { g.addLine(to: p) }
                }
                g.closePath()
                g.fillPath()
            }
            let disc = SCNCylinder(radius: 0.11, height: 0.024)
            disc.radialSegmentCount = 18
            disc.materials = [gold, face, gold]
            item.addChildNode(SCNNode(geometry: disc))
            turned(item, x: 0.85, y: -0.2)
            n.add(item, 0, 0.165, 0.01)
        case "geode":
            // A rough grey stone broken open, and full of purple crystal.
            let rock = c("8a8f98"), crystal = c("b98aff", glow: 0.6)
            item.add(cone(0.065, 0.145, 0.13, rock, segments: 8), 0, 0, 0)
            item.add(MathShape.sphere(0.06, c("7b808a"), segments: 6), 0.06, -0.03, 0.02)
            item.add(MathShape.cylinder(0.135, 0.012, c("efe9f7"), segments: 10), 0, 0.064, 0)
            item.add(MathShape.cylinder(0.105, 0.012, c("8a4fd8", glow: 0.5), segments: 10), 0, 0.07, 0)
            var rng = MathRNG(seed: 4)
            for i in 0..<8 {
                let a = Float(i) * 0.785, r: Float = i == 0 ? 0 : rng.range(0.04, 0.08)
                let spike = cone(0.022, 0.003, rng.range(0.04, 0.075), crystal, segments: 5)
                turned(spike, x: rng.range(-0.3, 0.3), z: rng.range(-0.3, 0.3))
                item.add(spike, cos(a) * r, 0.095, sin(a) * r)
            }
            turned(item, x: 0.75, y: 0.3)
            n.add(item, 0, 0.15, 0)
        default:
            // The bone: a shank with two knuckles at each end.
            let ivory = c("f6eeda")
            bar(item, V(-0.11, 0, 0), V(0.11, 0, 0), 0.03, ivory, segments: 8)
            for s: Float in [-1, 1] {
                for t: Float in [-1, 1] { item.add(MathShape.sphere(0.046, ivory, segments: 8), s * 0.125, 0, t * 0.034) }
            }
            turned(item, x: 0.1, y: 0.5, z: 0.25)
            n.add(item, 0, 0.14, 0.02)
        }
        return fused(n)
    }

    /// A fish out of the water, lying on its side with its nose to the west and its back to the north, about 0.4 long.
    private static func fish(_ id: String) -> SCNNode {
        let n = SCNNode(), f = SCNNode()
        let long: Float, deep: Float, body: SCNMaterial, belly: SCNMaterial, fin: SCNMaterial
        switch id {
        case "trout": (long, deep, body, belly, fin) = (0.46, 0.26, gloss("7f9a6e"), gloss("efe6cc"), c("a4ae7c"))
        case "koi": (long, deep, body, belly, fin) = (0.42, 0.3, gloss("fff6ec"), gloss("ffffff"), c("ffe9dc"))
        default: (long, deep, body, belly, fin) = (0.36, 0.44, gloss("ff8a1f"), gloss("ffc267"), c("ffb04a"))
        }
        let thick = long * 0.2, half = long * deep / 2, mid = -long * 0.08
        f.add(MathShape.sphere(0.5, body, segments: 14), mid, thick / 2, 0).simdScale = V(long * 0.8, thick, half * 2)
        f.add(MathShape.sphere(0.5, belly, segments: 12), mid, thick / 2 - 0.004, half * 0.24).simdScale = V(long * 0.74, thick * 0.96, half * 1.66)
        /// How high the fish's upper side is, at a point of it.
        func top(_ x: Float, _ z: Float) -> Float {
            let u = (x - mid) / (long * 0.4), w = z / half
            return thick / 2 + thick / 2 * max(0, 1 - u * u - w * w).squareRoot()
        }
        func patch(_ x: Float, _ z: Float, _ r: Float, _ m: SCNMaterial, long by: Float = 1) {
            f.add(MathShape.sphere(r, m, segments: 8), x, top(x, z) - 0.004, z).simdScale = V(by, 0.3, 1)
        }
        // The tail, the fin on its back, the one under it and the one on its side.
        let fan: Float = id == "goldfish" ? 0.72 : 0.56
        f.add(laid([P(long * 0.26, 0), P(long * 0.5, -half * 2 * fan), P(long * 0.43, 0), P(long * 0.5, half * 2 * fan)], 0.016, fin), 0, thick * 0.5, 0)
        f.add(laid([P(-long * 0.2, -half * 0.8), P(-long * 0.02, -half * 1.5), P(long * 0.15, -half * 0.76)], 0.014, fin), 0, thick * 0.5, 0)
        f.add(laid([P(-long * 0.12, half * 0.84), P(-long * 0.02, half * 1.36), P(long * 0.07, half * 0.8)], 0.014, fin), 0, thick * 0.5, 0)
        blade(f, V(-long * 0.2, top(-long * 0.2, half * 0.25) + 0.004, half * 0.25), V(-long * 0.07, thick * 0.8, half * 0.75), long * 0.09, fin, thick: 0.008)
        let eye = V(-long * 0.37, 0, -half * 0.2)
        f.add(MathShape.sphere(long * 0.04, c("ffffff"), segments: 8), eye.x, top(eye.x, eye.z) - 0.004, eye.z)
        f.add(MathShape.sphere(long * 0.024, c("101010"), segments: 6), eye.x - 0.002, top(eye.x, eye.z) + long * 0.022, eye.z)
        switch id {
        case "trout":
            patch(-long * 0.06, half * 0.08, long * 0.3, c("f08aa0"), long: 1)
            f.childNodes.last?.simdScale = V(1, 0.12, 0.2)
            for (x, z) in [(Float(-0.2), Float(-0.45)), (-0.08, -0.55), (0.04, -0.45), (0.16, -0.35), (-0.14, -0.25), (0.02, -0.2), (0.22, -0.1)] {
                patch(x * long, z * half, long * 0.022, c("3a4a34"))
            }
        case "koi":
            let orange = gloss("ff5a1f")
            patch(-long * 0.22, -half * 0.1, long * 0.13, orange, long: 1.2)
            patch(long * 0.02, half * 0.15, long * 0.12, orange, long: 1.5)
            patch(long * 0.2, -half * 0.15, long * 0.08, orange)
            patch(-long * 0.06, -half * 0.5, long * 0.05, c("20242c"))
        default:
            for (x, z) in [(Float(-0.1), Float(-0.3)), (0.05, -0.15), (-0.02, 0.2)] { patch(x * long, z * half, long * 0.05, gloss("ffa53a")) }
        }
        f.simdEulerAngles.y = 0.3
        n.addChildNode(f)
        return fused(n)
    }

    /// An old boot that's been in the pond a while, in the puddle running out of it.
    private static func boot() -> SCNNode {
        let n = SCNNode(), b = SCNNode()
        let hide = gloss("6b4a30", rough: 0.4), dark = gloss("3a2a1e", rough: 0.4), lace = c("d9c9a0")
        b.add(MathShape.box(0.125, 0.03, 0.31, dark, round: 0.012), 0, 0.015, 0.02)
        b.add(MathShape.box(0.115, 0.1, 0.28, hide, round: 0.04), 0, 0.078, 0.02)
        b.add(MathShape.sphere(0.062, dark, segments: 8), 0, 0.075, 0.125).simdScale = V(0.95, 0.85, 1.1)
        let shaft = SCNNode()
        shaft.add(cone(0.058, 0.068, 0.2, hide, segments: 10), 0, 0.1, 0)
        shaft.add(torus(0.066, 0.012, c("8a6a48"), segments: 12), 0, 0.2, 0)
        shaft.add(MathShape.cylinder(0.058, 0.004, c("1c1512"), segments: 10), 0, 0.2, 0)
        // The tongue hanging out of it.
        blade(shaft, V(0, 0.19, 0.05), V(0, 0.13, 0.11), 0.06, c("8a6a48"), thick: 0.012)
        turned(shaft, x: -0.14, z: 0.12)
        b.add(shaft, 0, 0.11, -0.06)
        for i in 0..<3 { bar(b, V(-0.04, 0.132, 0.01 + Float(i) * 0.04), V(0.04, 0.132, 0.01 + Float(i) * 0.04), 0.006, lace, segments: 4) }
        turned(b, y: 0.6, z: 0.07)
        n.add(b, 0, 0.005, 0)
        let fixed = fused(n)
        let all = SCNNode()
        all.addChildNode(fixed)
        let puddle = MathShape.cylinder(0.24, 0.004, water("7cc9e0"), segments: 16)
        puddle.simdScale = V(1.15, 1, 0.85)
        puddle.castsShadow = false
        all.add(puddle, 0.02, 0.005, 0.03)
        return all
    }

    // MARK: Markers

    /// A place to dig: cracks in the ground in a star, about 0.6 across, and a few pebbles. It lies at y = 0.01.
    private static func dig() -> SCNNode {
        let n = SCNNode()
        let cracks = MathMat.drawn("town-dig", 256, 256, clear: true) { g, size in
            g.clear(CGRect(origin: .zero, size: size))
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            // The earth showing through, darkest in the middle.
            let earth = [ui("6b4a30").withAlphaComponent(0.85).cgColor, ui("6b4a30").withAlphaComponent(0).cgColor] as CFArray
            if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: earth, locations: [0.25, 1]) {
                g.drawRadialGradient(fade, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: 112, options: [])
            }
            // The cracks: six arms, each jinking as it goes and thinning to nothing.
            var rng = MathRNG(seed: 21)
            g.setStrokeColor(ui("2a1c14").cgColor)
            g.setLineCap(.round)
            for arm in 0..<6 {
                var a = CGFloat(arm) * .pi / 3 + CGFloat(rng.range(-0.25, 0.25)), p = mid
                for part in 0..<4 {
                    let step = CGFloat(rng.range(22, 32))
                    let q = CGPoint(x: p.x + cos(a) * step, y: p.y + sin(a) * step)
                    g.setLineWidth(CGFloat(13 - part * 3))
                    g.move(to: p)
                    g.addLine(to: q)
                    g.strokePath()
                    p = q
                    a += CGFloat(rng.range(-0.6, 0.6))
                }
            }
        }
        let card = MathShape.floor(0.7, 0.7, cracks)
        card.castsShadow = false
        n.add(card, 0, 0.01, 0)
        let stones = SCNNode()
        for (x, z, r, hex) in [(Float(0.24), Float(0.14), Float(0.045), "a8a296"), (-0.27, 0.08, 0.035, "8f939b"), (-0.12, -0.26, 0.04, "b3b0a8"), (0.2, -0.2, 0.03, "9a9ea6"), (0.02, 0.3, 0.028, "8f939b")] {
            stones.add(MathShape.sphere(r, c(hex), segments: 6), x, r * 0.45, z).simdScale = V(1.2, 0.65, 1)
        }
        n.addChildNode(fused(stones))
        return n
    }

    /// A sparkle to hang over a find so it's noticed, about 0.25 across, its middle at the origin. It
    /// always faces whoever's looking, and ("glint") swells and shrinks.
    private static func glint() -> SCNNode {
        let n = SCNNode(), pulse = SCNNode(), face = SCNNode()
        pulse.name = "glint"
        let big = cut(starPoints(4, 0.125, 0.028), 0.004, c("fff6b8", glow: 1.3))
        let small = cut(starPoints(4, 0.06, 0.016, turn: .pi / 4), 0.004, c("ffffff", glow: 1.3))
        for star in [big, small] { star.castsShadow = false; face.addChildNode(star) }
        small.simdPosition.z = 0.003
        face.constraints = [SCNBillboardConstraint()]
        pulse.addChildNode(face)
        n.addChildNode(pulse)
        let swell = SCNAction.scale(to: 1.25, duration: 0.55), shrink = SCNAction.scale(to: 0.7, duration: 0.55)
        swell.timingMode = .easeInEaseOut
        shrink.timingMode = .easeInEaseOut
        pulse.runAction(.repeatForever(.sequence([swell, shrink])))
        return n
    }

    /// Rings on the water where a fish is, about 0.8 across, lying at y = 0.01. They ("rings") spread and fade, one after another.
    private static func ripple() -> SCNNode {
        let n = SCNNode(), rings = SCNNode()
        rings.name = "rings"
        for (i, r) in [Float(0.13), 0.25, 0.37].enumerated() {
            let ring = torus(r, 0.014, c("ffffff", glow: 0.5, alpha: 0.75), segments: 28)
            ring.simdScale = V(1, 0.25, 1)
            ring.castsShadow = false
            rings.add(ring, 0, 0.01, 0)
            let out = SCNAction.group([.customAction(duration: 1.5) { node, t in
                let k = Float(t) / 1.5
                node.simdScale = V(0.86 + 0.22 * k, 0.25, 0.86 + 0.22 * k)
            }, .sequence([.fadeOpacity(to: 1, duration: 0.3), .fadeOpacity(to: 0.15, duration: 1.2)])])
            ring.runAction(.sequence([.wait(duration: Double(i) * 0.35), .repeatForever(out)]))
        }
        n.addChildNode(rings)
        return n
    }

    // MARK: The town's projects

    /// Where something's going to be built: rope round four stakes, 4 by 4, with a heap of bricks, a wheelbarrow and a shovel.
    private static func site() -> SCNNode {
        let n = SCNNode()
        let wood = c("c9a26b"), rope = c("f6e7b4"), red = c("e0362f"), steel = c("8d949b")
        n.add(MathShape.faced(3.7, 0.012, 3.7, Array(repeating: c("a98a63"), count: 4) + [flecked("a98a63", "947650", "b89a72", u: 2, v: 2), c("a98a63")]), 0, 0.006, 0)
        let corners: [V] = [V(-2, 0, -2), V(2, 0, -2), V(2, 0, 2), V(-2, 0, 2)]
        for (i, p) in corners.enumerated() {
            n.add(MathShape.box(0.08, 0.78, 0.08, wood), p.x, 0.39, p.z)
            n.add(MathShape.box(0.086, 0.12, 0.086, red), p.x, 0.68, p.z)
            let q = corners[(i + 1) % 4]
            // The rope hangs a little between them, with a rag tied on here and there.
            var run: [V] = []
            for k in 0...6 {
                let t = Float(k) / 6
                run.append(p + (q - p) * t + V(0, 0.6 - 0.36 * t * (1 - t), 0))
            }
            pipe(n, run, 0.013, rope, segments: 5)
            for k in [1, 3, 5] {
                let rag = MathShape.box(0.1, 0.14, 0.01, k == 3 ? c("ffd23a") : red)
                rag.simdEulerAngles.y = i % 2 == 0 ? 0 : .pi / 2
                n.add(rag, run[k].x, run[k].y - 0.08, run[k].z)
            }
        }
        // The bricks, stacked, and a few that never made it onto the stack.
        let bricks = [c("b5553a"), c("c0644a"), c("a84c34")]
        var rng = MathRNG(seed: 6)
        let rows: [(Int, Int)] = [(4, 2), (3, 2), (2, 2), (2, 1)]
        for (layer, (across, back)) in rows.enumerated() {
            for i in 0..<across {
                for j in 0..<back {
                    let x = (Float(i) - Float(across - 1) / 2) * 0.235 + rng.range(-0.01, 0.01), z = (Float(j) - Float(back - 1) / 2) * 0.125
                    n.add(MathShape.box(0.22, 0.075, 0.105, rng.pick(bricks)), -0.95 + x, 0.05 + Float(layer) * 0.078, -0.75 + z, ry: rng.range(-0.04, 0.04))
                }
            }
        }
        for (x, z, turn) in [(Float(-0.3), Float(-0.55), Float(0.6)), (-1.45, -0.3, -0.4), (-0.75, -0.3, 1.3)] {
            n.add(MathShape.box(0.22, 0.075, 0.105, rng.pick(bricks)), x, 0.05, z, ry: turn)
        }
        if let barrow = HouseStreetProps.made("wheelbarrow") { n.add(barrow, 0.95, 0.012, 0.45, ry: -0.7) }
        // The shovel, stuck in beside what it's dug.
        n.add(MathShape.sphere(0.4, c("8f6c48"), segments: 9), -0.55, 0, 1.05).simdScale = V(1.2, 0.42, 1)
        let foot = V(-0.05, 0.02, 0.95), grip = V(0.12, 1.02, 0.8)
        bar(n, foot + (grip - foot) * 0.2, grip, 0.02, wood, segments: 6)
        beam(n, foot - (grip - foot) * 0.06, foot + (grip - foot) * 0.24, 0.2, 0.014, steel, facing: V(0, 0, 1))
        bar(n, grip + V(-0.07, 0, 0), grip + V(0.07, 0, 0), 0.02, red, segments: 6)
        return fused(n)
    }

    /// How far out the pond's edge is, looking from its middle: round, but not quite.
    private static func pondEdge(_ a: Float) -> Float { 4.3 + 0.35 * sin(2 * a + 0.6) + 0.2 * sin(3 * a + 1.9) + 0.12 * sin(5 * a) }

    /// A pond about 9 across: water a hair above the ground, stones and reeds round its rim, lily
    /// pads, a couple of rocks, and a wooden jetty reaching in from the south to fish from.
    private static func pond() -> SCNNode {
        let n = SCNNode(), fixed = SCNNode()
        func outline(_ grow: Float, _ scale: Float = 1) -> [P] {
            (0..<56).map { i in
                let a = Float(i) / 56 * 2 * .pi, r = (pondEdge(a) + grow) * scale
                return P(cos(a) * r, sin(a) * r)
            }
        }
        // The bank, the water, and the deep of it.
        for (points, y, m) in [(outline(0.4), Float(0.008), c("8f7a55")), (outline(0), 0.02, water("4fb2c0")), (outline(-0.6, 0.72), 0.024, water("3a9cb0"))] {
            let layer = laid(points, 0, m)
            layer.castsShadow = false
            n.add(layer, 0, y, 0)
        }
        var rng = MathRNG(seed: 11)
        // Stones all round, but for where the jetty comes in.
        let greys = [c("9a9ea6"), c("b3b0a8"), c("858a93"), c("a8a296")]
        for i in 0..<34 {
            let a = (Float(i) + rng.range(-0.3, 0.3)) / 34 * 2 * .pi
            let r = pondEdge(a) + rng.range(-0.05, 0.3), size = rng.range(0.16, 0.36)
            if abs(a - .pi / 2) < 0.2 { continue }
            let stone = MathShape.sphere(size, rng.pick(greys), segments: 7)
            stone.simdScale = V(1.25, 0.58, 0.95)
            fixed.add(stone, cos(a) * r, size * 0.18, sin(a) * r, ry: rng.range(0, 3))
        }
        // Two rocks standing out of the water.
        for (x, z, size) in [(Float(2.3), Float(1.0), Float(0.55)), (2.85, 0.6, 0.3), (-2.7, -1.5, 0.45)] {
            fixed.add(MathShape.sphere(size, rng.pick(greys), segments: 8), x, size * 0.2, z, ry: rng.range(0, 3)).simdScale = V(1.2, 0.7, 0.95)
        }
        // Reeds in clumps, mostly round the back, some of them bulrushes.
        let reed = [c("5fa04a"), c("4f8f45"), c("74b055")], brown = c("6b4426")
        for a in [Float(3.5), 4.15, 4.75, 5.5, 0.25, 2.75] {
            let r = pondEdge(a) - 0.15
            let at = V(cos(a) * r, 0, sin(a) * r)
            for k in 0..<9 {
                let foot = at + V(rng.range(-0.4, 0.4), 0, rng.range(-0.3, 0.3)), tall = rng.range(0.7, 1.25)
                let tip = foot + V(rng.range(-0.18, 0.18), tall, rng.range(-0.12, 0.12))
                if k % 3 == 0 {
                    bar(fixed, foot, tip, 0.014, reed[1], segments: 5)
                    let head = capsule(0.04, 0.24, brown)
                    aim(head, V(0, 1, 0), along: tip - foot)
                    head.simdPosition = tip
                    fixed.addChildNode(head)
                } else {
                    taper(fixed, foot, tip, 0.03, 0.004, reed[k % 3], segments: 5)
                }
            }
        }
        // The light on the water, here and there.
        for (x, z, long) in [(Float(-2.4), Float(0.2), Float(0.5)), (0.5, 1.3, 0.6), (1.7, -0.5, 0.4), (-0.9, -1.1, 0.55), (2.8, -1.7, 0.35), (0.9, -2.9, 0.45)] {
            let shine = MathShape.floor(long, 0.04, c("ffffff", glow: 0.4, alpha: 0.45))
            shine.castsShadow = false
            n.add(shine, x, 0.028, z)
        }
        // Three lily pads, two of them in flower.
        let pads: [(Float, Float, Float, Bool)] = [(-1.7, 0.7, 0.42, true), (1.3, -1.5, 0.34, false), (-0.5, -2.2, 0.38, true)]
        for (i, (x, z, r, flower)) in pads.enumerated() {
            let pad = laid(circle(r, 14, from: 0.3, to: 2 * .pi - 0.3) + [P(0, 0)], 0.012, c(i == 1 ? "4fae4a" : "3f9f48"))
            turned(pad, x: -.pi / 2, y: Float(i) * 1.9)
            fixed.add(pad, x, 0.036, z)
            guard flower else { continue }
            for k in 0..<7 {
                let a = Float(k) * 2 * .pi / 7
                blade(fixed, V(x + cos(a) * 0.03, 0.05, z + sin(a) * 0.03), V(x + cos(a) * 0.14, 0.13, z + sin(a) * 0.14), 0.08, c(i == 0 ? "ff9ac4" : "ffffff"), thick: 0.03)
            }
            fixed.add(MathShape.sphere(0.045, c("ffd23a"), segments: 6), x, 0.085, z)
        }
        // The jetty: boards on posts, 2.5 long, from the bank at the south edge out over the water.
        let wood = c("a8743f"), post = c("7a5230")
        let end = pondJettyEnd.z - 0.2, shore = end + 2.5, top = pondJettyEnd.y
        let boards = planks("c99a5f", "8a5a3a", boards: 12)
        fixed.add(MathShape.faced(1.2, 0.07, 2.5, [wood, wood, wood, wood, boards, wood]), 0, top - 0.035, (end + shore) / 2)
        for s: Float in [-1, 1] {
            fixed.add(MathShape.box(0.08, 0.12, 2.5, post), s * 0.5, top - 0.13, (end + shore) / 2)
            for (k, z) in [end + 0.12, end + 1.25, shore - 0.15].enumerated() {
                // The two at the end stand up, to tie a boat to.
                let high: Float = k == 0 ? top + 0.38 : top - 0.07
                fixed.add(MathShape.cylinder(0.075, high + 0.1, post, segments: 8), s * 0.56, (high - 0.1) / 2, z)
                if k == 0 { fixed.add(MathShape.cylinder(0.09, 0.04, c("5a3a22"), segments: 8), s * 0.56, high, z) }
            }
        }
        fixed.add(MathShape.box(1.2, 0.15, 0.34, wood), 0, 0.075, shore + 0.17)
        n.addChildNode(fused(fixed))
        return n
    }

    /// A round stone fountain 3.4 across, in two tiers: a basin of water, a bowl over it that runs
    /// over, and a jet out of the top ("jet") that shimmers.
    private static func fountain() -> SCNNode {
        let n = SCNNode(), fixed = SCNNode()
        let stone = c("ddd5c4"), shade = c("beb6a3"), pale = c("ece6d9"), bed = c("2f8fc0")
        let pool = c("4fb8e8", glow: 0.2, alpha: 0.88), falling = c("c8f0ff", glow: 0.5, alpha: 0.8), foam = c("ffffff", glow: 0.5)
        fixed.add(MathShape.cylinder(1.7, 0.1, shade, segments: 28), 0, 0.05, 0)
        fixed.add(tube(1.4, 1.62, 0.5, stone, segments: 28), 0, 0.35, 0)
        fixed.add(torus(1.51, 0.13, pale, segments: 32), 0, 0.6, 0).simdScale = V(1, 0.6, 1)
        fixed.add(MathShape.cylinder(1.42, 0.1, bed, segments: 28), 0, 0.15, 0)
        // The stem, with a collar round it, and the bowl on top.
        fixed.add(cone(0.46, 0.27, 0.6, stone, segments: 14), 0, 0.4, 0)
        fixed.add(torus(0.27, 0.07, pale, segments: 16), 0, 0.72, 0)
        fixed.add(MathShape.cylinder(0.2, 0.62, stone, segments: 12), 0, 1.03, 0)
        fixed.add(cone(0.2, 0.88, 0.3, stone, segments: 24), 0, 1.47, 0)
        fixed.add(torus(0.85, 0.06, pale, segments: 28), 0, 1.62, 0)
        fixed.add(MathShape.cylinder(0.8, 0.02, bed, segments: 24), 0, 1.58, 0)
        fixed.add(cone(0.14, 0.08, 0.34, stone, segments: 10), 0, 1.77, 0)
        fixed.add(MathShape.sphere(0.12, pale, segments: 10), 0, 1.98, 0)
        n.addChildNode(fused(fixed))
        // The water in the basin and in the bowl.
        for (r, y) in [(Float(1.4), Float(0.5)), (0.81, 1.64)] {
            let sheet = MathShape.cylinder(r, 0.014, pool, segments: 28)
            sheet.castsShadow = false
            n.add(sheet, 0, y, 0)
        }
        // Running over the edge of the bowl, and splashing where it lands.
        for i in 0..<8 {
            let t = Float(i) * .pi / 4 + 0.2
            let lip = V(cos(t) * 0.86, 1.66, sin(t) * 0.86), land = V(cos(t) * 1.08, 0.51, sin(t) * 1.08)
            let over = lip + V(cos(t) * 0.14, -0.08, sin(t) * 0.14)
            for (a, b) in [(lip, over), (over, land)] { bar(n, a, b, 0.04, falling, segments: 6).castsShadow = false }
            let splash = MathShape.sphere(0.09, foam, segments: 6)
            splash.castsShadow = false
            n.add(splash, land.x, land.y, land.z)
            splash.runAction(.repeatForever(.sequence([.scale(to: 0.5, duration: 0.3 + Double(i % 3) * 0.1), .scale(to: 1.1, duration: 0.35)])))
        }
        // The jet: straight up out of the top, and falling back in drops.
        let jet = SCNNode()
        jet.name = "jet"
        jet.add(cone(0.1, 0.035, 1.1, falling, segments: 8), 0, 0.55, 0)
        jet.add(MathShape.sphere(0.14, foam, segments: 8), 0, 1.12, 0)
        for i in 0..<6 {
            let t = Float(i) * .pi / 3
            let out = V(cos(t), 0, sin(t))
            pipe(jet, [V(0, 1.1, 0), out * 0.2 + V(0, 1.06, 0), out * 0.36 + V(0, 0.75, 0), out * 0.44 + V(0, 0.25, 0)], 0.022, falling, segments: 4)
        }
        jet.enumerateHierarchy { node, _ in node.castsShadow = false }
        n.add(jet, 0, 2.05, 0)
        let rise = SCNAction.group([.customAction(duration: 0.7) { node, t in
            let k = Float(t) / 0.7
            node.simdScale = V(1 + 0.05 * k, 0.93 + 0.14 * k, 1 + 0.05 * k)
        }, .fadeOpacity(to: 1, duration: 0.7)])
        let fall = SCNAction.group([.customAction(duration: 0.6) { node, t in
            let k = 1 - Float(t) / 0.6
            node.simdScale = V(1 + 0.05 * k, 0.93 + 0.14 * k, 1 + 0.05 * k)
        }, .fadeOpacity(to: 0.8, duration: 0.6)])
        jet.runAction(.repeatForever(.sequence([rise, fall])))
        return n
    }

    /// An eight-sided bandstand about 6.5 across: a deck half a metre up with steps on the south
    /// side, eight posts, a rail, bunting between the posts and a peaked roof with a gold ball on top.
    private static func bandstand() -> SCNNode {
        let n = SCNNode()
        let white = c("f6f1e4"), shade = c("d8cfbb"), boards = c("c99a5f"), slate = c("3a8f8a"), trim = c("2f7570"), gold = c("f5c542", glow: 0.25)
        let radius: Float = 3.25, deck: Float = 0.5, posts: Float = 3.05, high: Float = 2.6
        /// A corner of the octagon, `r` out. The side between the last corner and the first faces the street.
        func corner(_ i: Int, _ r: Float, _ y: Float = 0) -> V {
            let a = (Float(i) + 0.5) * .pi / 4
            return V(sin(a) * r, y, cos(a) * r)
        }
        func ring(_ r: Float) -> [P] { (0..<8).map { i in P(corner(i, r).x, corner(i, r).z) } }
        n.add(laid(ring(radius + 0.06), 0.1, shade), 0, 0.05, 0)
        n.add(laid(ring(radius), deck - 0.06, white), 0, (deck - 0.06) / 2, 0)
        n.add(laid(ring(radius + 0.09), 0.06, boards), 0, deck - 0.03, 0)
        // Steps up the south side.
        let face = radius * cos(.pi / 8)
        for (k, rise) in [Float(0.333), 0.167].enumerated() {
            let z = face + 0.18 + Float(k) * 0.36
            n.add(MathShape.box(1.9, rise - 0.03, 0.36, white), 0, (rise - 0.03) / 2, z)
            n.add(MathShape.box(1.96, 0.03, 0.39, boards), 0, rise - 0.015, z)
        }
        for i in 0..<8 {
            let a = (Float(i) + 0.5) * .pi / 4, p = corner(i, posts), q = corner((i + 1) % 8, posts)
            n.add(MathShape.box(0.16, high, 0.16, white), p.x, deck + high / 2, p.z, ry: a)
            n.add(MathShape.box(0.25, 0.14, 0.25, white), p.x, deck + 0.07, p.z, ry: a)
            n.add(MathShape.box(0.25, 0.1, 0.25, white), p.x, deck + high - 0.05, p.z, ry: a)
            // The beam the roof sits on, and a bracket under it each side of the post.
            beam(n, p + V(0, deck + high + 0.11, 0), q + V(0, deck + high + 0.11, 0), 0.2, 0.22, white)
            let along = simd_normalize(q - p)
            beam(n, p + V(0, deck + high - 0.5, 0), p + along * 0.5 + V(0, deck + high, 0), 0.07, 0.07, white)
            beam(n, q + V(0, deck + high - 0.5, 0), q - along * 0.5 + V(0, deck + high, 0), 0.07, 0.07, white)
            // A rail on every side but the one the steps come up.
            guard i != 7 else { continue }
            beam(n, p + V(0, deck + 0.9, 0), q + V(0, deck + 0.9, 0), 0.1, 0.07, white)
            beam(n, p + V(0, deck + 0.16, 0), q + V(0, deck + 0.16, 0), 0.06, 0.06, white)
            for k in 1..<8 {
                let at = p + (q - p) * (Float(k) / 8)
                n.add(MathShape.box(0.045, 0.72, 0.045, white), at.x, deck + 0.53, at.z, ry: a)
            }
        }
        // The roof: eight slopes up to a point, a rib down each join, and the ball on top.
        let eave = deck + high + 0.22, peak = eave + 1.6, reach: Float = 3.55
        let slopes = HouseMesh()
        for i in 0..<8 {
            let a = corner(i, reach, eave), b = corner((i + 1) % 8, reach, eave)
            slopes.tri(a, b, V(0, peak, 0))
            bar(n, a, V(0, peak + 0.02, 0), 0.05, trim, segments: 5)
            beam(n, a, b, 0.12, 0.12, trim)
        }
        n.addChildNode(SCNNode(geometry: slopes.geometry(slate)))
        n.add(cone(0.3, 0.1, 0.25, trim, segments: 8), 0, peak + 0.02, 0)
        n.add(MathShape.sphere(0.18, gold, segments: 10), 0, peak + 0.28, 0)
        n.add(cone(0.05, 0.005, 0.4, gold, segments: 6), 0, peak + 0.62, 0)
        // Bunting from post to post.
        let colours = ["e0362f", "ffd23a", "3f8fe0", "3fae6a", "ff7fb0"]
        let flags = colours.map { _ in HouseMesh() }
        for i in 0..<8 {
            let p = corner(i, posts - 0.1, deck + high - 0.12), q = corner((i + 1) % 8, posts - 0.1, deck + high - 0.12)
            let along = simd_normalize(q - p)
            var run: [V] = []
            for k in 0...6 {
                let t = Float(k) / 6
                run.append(p + (q - p) * t - V(0, 0.8 * t * (1 - t), 0))
            }
            pipe(n, run, 0.009, white, segments: 4)
            for k in 1...5 {
                let mesh = flags[(i * 2 + k) % colours.count]
                let a = run[k] - along * 0.17, b = run[k] + along * 0.17, tip = run[k] - V(0, 0.42, 0)
                mesh.tri(a, b, tip)
                mesh.tri(b, a, tip)
            }
        }
        for (mesh, hex) in zip(flags, colours) { n.addChildNode(SCNNode(geometry: mesh.geometry(c(hex)))) }
        return fused(n)
    }

    /// The town's Christmas tree, about 7 tall: snow on its boughs, coloured lights, a star, and presents round the foot of it.
    private static func bigTree() -> SCNNode {
        let n = SCNNode()
        let greens = [c("3a9458"), c("46a164")], snow = c("ffffff"), bark = c("6b4a30")
        let lights = ["ff3b3b", "ffd23a", "3f8fff", "3fdf6a", "ff7fd0"].map { c($0, glow: 1.1) }
        n.add(MathShape.cylinder(0.32, 1.0, bark, segments: 8), 0, 0.5, 0)
        // Each tier: where its skirt is, how far out it goes, and how tall it is.
        let tiers: [(Float, Float, Float)] = [(0.7, 2.5, 2.2), (1.9, 2.05, 2.0), (3.0, 1.6, 1.8), (4.0, 1.15, 1.6), (4.9, 0.75, 1.45)]
        var bulb = 0
        for (i, (foot, r, h)) in tiers.enumerated() {
            n.add(cone(r, 0, h, greens[i % 2], segments: 10), 0, foot + h / 2, 0, ry: Float(i) * 0.3)
            // The snow lies on each nearly to its edge, in drifts: fewer sides than the bough has, so its tips show through.
            let k: Float = 0.93
            n.add(cone(r * k, 0, h * k, snow, segments: 7), 0, foot + h - h * k / 2 + 0.07, 0, ry: Float(i) * 0.9)
            // Lights along the skirt, and another string half way up.
            for (out, up) in [(Float(0.97), Float(0.06)), (0.34, 0.7)] {
                let ring = r * out, count = max(4, Int((2 * .pi * ring / 0.7).rounded()))
                for j in 0..<count {
                    let a = (Float(j) + Float(i) * 0.4) / Float(count) * 2 * .pi
                    n.add(MathShape.sphere(0.1, lights[bulb % lights.count], segments: 6), cos(a) * (ring + 0.06), foot + h * up, sin(a) * (ring + 0.06))
                    bulb += 1
                }
            }
        }
        let star = SCNNode(geometry: MathShape.star)
        star.simdScale = V(repeating: 1.3)
        n.add(star, 0, 6.72, 0)
        // Presents, just out from under the lowest boughs.
        let wraps: [(SCNMaterial, SCNMaterial)] = [(dots("3f7fe0", "a9ccff"), c("ffd23a")), (c("e0362f"), c("ffffff")), (dots("36a862", "b9efc8"), c("e0362f")),
                                                   (dots("f2bd2a", "fff2ad"), c("e0362f")), (c("9a5fd0"), c("ffd23a")), (stripes("e0362f", "ffffff", 6, thin: 0.4), c("3fae6a"))]
        var rng = MathRNG(seed: 12)
        for i in 0..<9 {
            let a = Float(i) / 9 * 2 * .pi + 0.9, r = rng.range(2.1, 2.8), size = rng.range(0.45, 0.8)
            let (wrap, ribbon) = wraps[i % wraps.count]
            n.add(gift(size, size * rng.range(0.55, 1.0), size * rng.range(0.75, 1.0), wrap, ribbon), sin(a) * r, 0, cos(a) * r, ry: rng.range(0, 3))
        }
        return fused(n)
    }

    /// The town's playground on a bed of bark, 7 by 5: the yard's swings, slide and see-saw.
    private static func playground() -> SCNNode {
        let n = SCNNode(), fixed = SCNNode()
        let timber = c("8a5a34"), bark = c("b07a45")
        fixed.add(MathShape.faced(6.8, 0.06, 4.8, [bark, bark, bark, bark, flecked("b07a45", "96623a", "c48e58", u: 5, v: 3.5), bark]), 0, 0.03, 0)
        for s: Float in [-1, 1] {
            fixed.add(MathShape.box(7, 0.13, 0.14, timber), 0, 0.065, s * 2.43)
            fixed.add(MathShape.box(0.14, 0.13, 4.72, timber), s * 3.43, 0.065, 0)
        }
        n.addChildNode(fused(fixed))
        // (These move, so they're left as they're made.)
        for (key, x, z, turn) in [("swings", Float(-1.55), Float(-1.1), Float(0)), ("slide", 2.2, -0.2, 0), ("seesaw", -1.4, 1.35, 0.12)] {
            if let thing = HouseYardProps.made(key) { n.add(thing, x, 0.06, z, ry: turn) }
        }
        return n
    }

    // MARK: The museum

    /// What each hall is known by: the colour of its banner and of the line let into its floor.
    private static let hallInk: [(hall: String, word: String, hex: String, x: Float)] = [("words", "WORDS", "2f6fc8", -5.8), ("numbers", "NUMBERS", "c8402f", 0), ("finds", "FINDS", "2f9a58", 5.8)]

    /// The museum: an open-fronted pavilion 18 across and 11 deep, its origin the middle of its
    /// front edge. Two steps up to a chequered floor; six columns between the ends of the side
    /// walls, holding up the outline of a pediment with its name across it; a tall back wall hung
    /// with a banner for each hall; and no roof but its beams, so that whoever's inside can be
    /// seen from above. The side walls are solid to a little over head height and open above
    /// that, for the same reason.
    private static func museum() -> SCNNode {
        // `n` is what's always there; `r`, everything overhead and what holds it up (the beams, the pediment,
        // the columns, the tops of the side walls), which is taken away while somebody's inside so they can be seen.
        let n = SCNNode(), r = SCNNode()
        let stone = c("efe6d0"), pale = c("f8f3e6"), shade = c("d8cdb4"), dark = c("c4b79c"), timber = c("a8703f")
        let wide = museumSize.x, deep = museumSize.y, half = wide / 2, floor = museumFloor
        let wall: Float = 4.1, top = floor + wall, low: Float = 2.0, front: Float = -1.3
        // (The back wall stands well over the beams, so its banners are clear of them from wherever they're seen.)
        let back: Float = 6.6
        // Two steps along the whole front, and the floor.
        n.add(MathShape.box(wide, 0.15, 0.36, shade), 0, 0.075, -0.18)
        n.add(MathShape.box(wide, 0.3, 0.36, stone), 0, 0.15, -0.54)
        let run = deep - 0.72
        let tiles = checker("f4ecd9", "cdbb9e", u: wide / 2, v: run / 2)
        n.add(MathShape.faced(wide, floor, run, [stone, stone, stone, stone, tiles, stone]), 0, floor / 2, -0.72 - run / 2)
        // A line let into the floor round each hall, in its own colour.
        for (i, hall) in hallInk.enumerated() {
            let x0 = -8.4 + Float(i) * 5.8, x1 = x0 + 5.2, z0: Float = -10.25, z1: Float = -2.3, y = floor + 0.006, m = c(hall.hex)
            n.add(MathShape.box(x1 - x0, 0.012, 0.16, m), (x0 + x1) / 2, y, z0)
            n.add(MathShape.box(x1 - x0, 0.012, 0.16, m), (x0 + x1) / 2, y, z1)
            n.add(MathShape.box(0.16, 0.012, z1 - z0 - 0.16, m), x0 + 0.08, y, (z0 + z1) / 2)
            n.add(MathShape.box(0.16, 0.012, z1 - z0 - 0.16, m), x1 - 0.08, y, (z0 + z1) / 2)
        }
        // The back wall, with a ledge along its top and a flat column between the halls.
        n.add(MathShape.box(wide, back, 0.4, stone), 0, floor + back / 2, -deep + 0.2)
        n.add(MathShape.box(wide + 0.2, 0.25, 0.62, pale), 0, floor + back + 0.125, -deep + 0.25)
        n.add(MathShape.box(wide - 0.8, 0.35, 0.08, dark), 0, floor + 0.175, -deep + 0.44)
        for x: Float in [-8.45, -2.9, 2.9, 8.45] { n.add(MathShape.box(0.5, back, 0.14, pale), x, floor + back / 2, -deep + 0.47) }
        for hall in hallInk { n.add(MathShape.box(4.6, 2.7, 0.05, shade), hall.x, floor + 2.1, -deep + 0.425) }
        // The side walls: solid to a little over head height, then piers up to the beam, and a
        // square pier where each ends at the front.
        let sideRun = deep - 0.4 + front - 0.45
        for s: Float in [-1, 1] {
            let x = s * (half - 0.2), z = -deep + 0.4 + sideRun / 2
            n.add(MathShape.box(0.4, low, sideRun, stone), x, floor + low / 2, z)
            n.add(MathShape.box(0.52, 0.1, sideRun, pale), x, floor + low + 0.05, z)
            n.add(MathShape.box(0.08, 0.35, sideRun, dark), s * (half - 0.44), floor + 0.175, z)
            for pz: Float in [-8.4, -6.2, -4.0] { r.add(MathShape.box(0.4, wall - low - 0.45, 0.4, stone), x, floor + low + 0.1 + (wall - low - 0.45) / 2, pz) }
            r.add(MathShape.box(0.4, 0.35, sideRun, stone), x, top - 0.175, z)
            n.add(MathShape.box(0.56, wall, 0.9, stone), s * (half - 0.28), floor + wall / 2, front)
            n.add(MathShape.box(0.66, 0.14, 1.0, pale), s * (half - 0.28), floor + 0.07, front)
            n.add(MathShape.box(0.66, 0.24, 1.0, pale), s * (half - 0.28), top - 0.12, front)
        }
        // Six columns across the front.
        let flutes = stripes("f8f3e6", "e1d8c3", 14, thin: 0.3)
        for i in 0..<6 {
            let x = (Float(i) - 2.5) * 2.5
            n.add(MathShape.box(0.8, 0.14, 0.8, pale), x, floor + 0.07, front)
            n.add(MathShape.cylinder(0.36, 0.1, pale, segments: 16), x, floor + 0.19, front)
            // (The shaft and its capital go with what's overhead: only the foot of each column stays, to walk round.)
            r.add(cone(0.31, 0.26, 3.5, flutes, segments: 16), x, floor + 1.99, front)
            r.add(cone(0.27, 0.36, 0.12, pale, segments: 16), x, floor + 3.8, front)
            r.add(MathShape.box(0.78, 0.24, 0.78, pale), x, floor + 3.98, front)
        }
        // What they hold up: the beam, a ledge, and the pediment. The pediment's only its outline
        // (a solid one hides half the floor from where the town's looked at), with the museum's
        // name on a board across the foot of it and a post up to the point.
        r.add(MathShape.box(wide, 0.45, 0.8, stone), 0, top + 0.225, front)
        r.add(MathShape.box(wide + 0.3, 0.12, 1.0, pale), 0, top + 0.51, front)
        let base = top + 0.57, rise: Float = 2.1
        for s: Float in [-1, 1] { beam(r, V(s * (half + 0.15), base + 0.1, front), V(0, base + rise, front), 0.6, 0.34, pale) }
        r.add(MathShape.box(0.5, 0.42, 0.66, pale), 0, base + rise - 0.02, front)
        r.add(MathShape.box(0.32, rise - 1.2, 0.5, stone), 0, base + 1.0 + (rise - 1.2) / 2, front)
        let name = MathMat.sign("MUSEUM", ink: "4a3a28", paper: "f8f3e6", width: 1024, height: 140, border: "b9ad92", font: "Copperplate-Bold")
        r.add(MathShape.box(7.2, 1.04, 0.36, shade), 0, base + 0.52, front)
        r.add(MathShape.card(6.9, 0.94, name), 0, base + 0.52, front + 0.185)
        // The roof's only its beams: one back from each column, and three across them.
        let beamsFrom = front - 0.4, beamsTo = -deep + 0.4
        for i in 0..<6 {
            let x = (Float(i) - 2.5) * 2.5
            r.add(MathShape.box(0.26, 0.38, beamsFrom - beamsTo, timber), x, top + 0.19, (beamsFrom + beamsTo) / 2)
        }
        for z: Float in [-8.4, -6.2, -4.0] { r.add(MathShape.box(wide - 0.3, 0.2, 0.2, timber), 0, top + 0.48, z) }
        // A banner for each hall, hung from a rod on the back wall.
        for hall in hallInk {
            let cloth = c(hall.hex), gold = c("f5c542", glow: 0.15)
            let z = -deep + 0.5, hang = floor + back - 0.3
            n.add(cut([P(-2.1, 0), P(2.1, 0), P(2.1, -1.75), P(0, -1.3), P(-2.1, -1.75)], 0.04, cloth), hall.x, hang, z)
            n.add(MathShape.box(4.2, 0.06, 0.05, gold), hall.x, hang - 1.2, z + 0.01)
            let rod = MathShape.cylinder(0.05, 4.6, timber, segments: 8)
            rod.simdEulerAngles.z = .pi / 2
            n.add(rod, hall.x, hang + 0.03, z + 0.03)
            for s: Float in [-1, 1] { n.add(MathShape.sphere(0.09, gold, segments: 8), hall.x + s * 2.3, hang + 0.03, z + 0.03) }
            let word = MathMat.sign(hall.word, ink: "ffffff", paper: hall.hex, size: 168, width: 1024, height: 256, font: "Copperplate-Bold")
            n.add(MathShape.card(3.9, 0.975, word), hall.x, hang - 0.62, z + 0.025)
        }
        let whole = SCNNode()
        whole.addChildNode(fused(n))
        let roof = fused(r)
        roof.name = museumRoof
        whole.addChildNode(roof)
        return whole
    }

    /// A stone plinth 0.55 square and 0.8 high, with a brass plate on its front.
    private static func plinth() -> SCNNode {
        let n = SCNNode()
        let stone = c("e6dcc6"), pale = c("f4eedf")
        n.add(MathShape.box(0.55, 0.09, 0.55, pale), 0, 0.045, 0)
        n.add(MathShape.box(0.46, 0.63, 0.46, stone), 0, 0.405, 0)
        n.add(MathShape.box(0.55, 0.08, 0.55, pale), 0, plinthTop - 0.04, 0)
        n.add(MathShape.box(0.26, 0.11, 0.014, metal("d9a520", glow: 0.25)), 0, 0.47, 0.233)
        return fused(n)
    }

    /// A cup with two handles on a wooden foot, standing on y = 0.
    private static func trophy(_ n: SCNNode, _ m: SCNMaterial, wide: Float, tall: Float) {
        n.add(MathShape.box(0.2, 0.05, 0.2, c("5a3a22")), 0, 0.025, 0)
        n.add(MathShape.box(0.15, 0.03, 0.15, m), 0, 0.065, 0)
        n.add(cone(0.055, 0.025, 0.09, m, segments: 10), 0, 0.125, 0)
        n.add(MathShape.sphere(0.036, m, segments: 8), 0, 0.175, 0)
        n.add(cone(0.045, wide, tall, m, segments: 16), 0, 0.185 + tall / 2, 0)
        n.add(torus(wide, 0.012, m, segments: 18), 0, 0.185 + tall, 0)
        for s: Float in [-1, 1] {
            let handle = torus(0.05, 0.011, m, segments: 12)
            handle.simdEulerAngles.x = .pi / 2
            n.add(handle, s * (wide * 0.72 + 0.04), 0.185 + tall * 0.58, 0)
        }
    }

    /// What stands on a plinth for something won, each about 0.45 tall, from the plinth's top up.
    private static func exhibit(_ kind: String) -> SCNNode? {
        let n = SCNNode()
        let gold = metal("f2c230", glow: 0.25), wood = c("5a3a22")
        switch kind {
        case "boss":
            // A gold cup, and a crown on it.
            trophy(n, gold, wide: 0.12, tall: 0.17)
            n.add(MathShape.sphere(0.1, c("d6263a"), segments: 10), 0, 0.36, 0).simdScale = V(1, 0.5, 1)
            n.add(tube(0.085, 0.1, 0.04, gold, segments: 14), 0, 0.385, 0)
            for i in 0..<5 {
                let a = Float(i) * 2 * .pi / 5
                n.add(cone(0.024, 0.004, 0.065, gold, segments: 5), cos(a) * 0.092, 0.435, sin(a) * 0.092)
                n.add(MathShape.sphere(0.015, c(i % 2 == 0 ? "e0362f" : "3f8fe0", glow: 0.4), segments: 6), cos(a) * 0.092, 0.472, sin(a) * 0.092)
            }
        case "cup":
            trophy(n, metal("d5dbe2", rough: 0.25, glow: 0.12), wide: 0.115, tall: 0.22)
        case "book":
            // A thick book lying open on a stand that tips it toward whoever's looking.
            n.add(MathShape.box(0.3, 0.03, 0.22, wood), 0, 0.015, 0)
            n.add(MathShape.box(0.06, 0.2, 0.06, wood), 0, 0.12, -0.03)
            let rest = SCNNode()
            rest.add(MathShape.box(0.46, 0.02, 0.32, wood), 0, 0, 0)
            rest.add(MathShape.box(0.46, 0.03, 0.02, wood), 0, 0.02, 0.15)
            rest.add(MathShape.box(0.43, 0.018, 0.28, c("8a1f2a")), 0, 0.02, 0)
            let text = MathMat.drawn("town-book-page", 128, 160) { g, size in
                g.fill("fff7e6", CGRect(origin: .zero, size: size))
                g.setFillColor(ui("8a7a5a").cgColor)
                for row in 0..<9 { g.fill(CGRect(x: 14, y: 16 + CGFloat(row) * 15, width: row == 8 ? 60 : 100, height: 6)) }
            }
            let paper = c("fff7e6")
            for s: Float in [-1, 1] {
                let pages = MathShape.faced(0.2, 0.05, 0.26, [paper, paper, paper, paper, text, paper])
                pages.simdEulerAngles.z = s * 0.13
                rest.add(pages, s * 0.102, 0.05, 0)
            }
            rest.add(MathShape.box(0.02, 0.012, 0.3, c("d6263a")), 0.01, 0.052, 0.02)
            rest.simdEulerAngles.x = 0.6
            n.add(rest, 0, 0.26, 0.02)
        case "medal":
            // A big medal hung by its ribbon from a little stand.
            n.add(MathShape.box(0.24, 0.04, 0.12, wood), 0, 0.02, 0)
            for s: Float in [-1, 1] { bar(n, V(s * 0.1, 0.04, 0), V(s * 0.1, 0.45, 0), 0.012, gold) }
            bar(n, V(-0.115, 0.45, 0), V(0.115, 0.45, 0), 0.014, gold)
            let ribbon = stripes("2f6fe0", "ffffff", 5, thin: 0.3)
            for s: Float in [-1, 1] { beam(n, V(s * 0.065, 0.45, 0.012), V(0, 0.25, 0.02), 0.055, 0.008, ribbon, facing: V(0, 0, 1)) }
            let disc = MathShape.cylinder(0.1, 0.02, gold, segments: 18)
            disc.simdEulerAngles.x = .pi / 2
            n.add(disc, 0, 0.17, 0.022)
            n.add(cut(starPoints(5, 0.062, 0.027), 0.012, metal("c98a10", glow: 0.2)), 0, 0.17, 0.033)
        case "star":
            n.add(MathShape.box(0.17, 0.04, 0.17, wood), 0, 0.02, 0)
            n.add(cone(0.04, 0.015, 0.05, gold, segments: 8), 0, 0.065, 0)
            bar(n, V(0, 0.04, 0), V(0, 0.2, 0), 0.012, gold)
            let star = SCNNode(geometry: MathShape.star)
            star.simdScale = V(repeating: 0.52)
            n.add(star, 0, 0.3, 0)
        case "flame":
            // A flame in a dish: orange, with the yellow of it showing at the front.
            let orange = c("ff7a1f", glow: 1), yellow = c("ffd84a", glow: 1.1)
            n.add(cone(0.06, 0.11, 0.06, c("3a3d44"), segments: 10), 0, 0.03, 0)
            n.add(MathShape.sphere(0.105, orange, segments: 10), 0, 0.15, 0)
            n.add(cone(0.094, 0, 0.27, orange, segments: 10), 0, 0.32, 0)
            taper(n, V(0.06, 0.16, -0.02), V(0.12, 0.33, -0.03), 0.05, 0, orange)
            taper(n, V(-0.06, 0.15, 0), V(-0.1, 0.27, 0.01), 0.04, 0, orange)
            n.add(MathShape.sphere(0.062, yellow, segments: 8), 0, 0.13, 0.062)
            n.add(cone(0.055, 0, 0.15, yellow, segments: 8), 0, 0.225, 0.062)
        case "none":
            // Nothing's here yet: a folded card with a question mark.
            let card = c("fff7e6")
            let ask = MathMat.sign("?", ink: "8a7a5a", paper: "fff7e6", width: 256, height: 180, border: "d9c9a0")
            for s: Float in [-1, 1] {
                let side = MathShape.faced(0.24, 0.17, 0.008, [ask, card, card, card, card, card])
                turned(side, x: -0.36, y: s > 0 ? 0 : .pi)
                n.add(side, 0, 0.08, s * 0.03)
            }
        default:
            return nil
        }
        return fused(n)
    }

    /// A low glass case to stand over a find on a plinth: 0.55 square and 0.25 high, on y = 0.
    private static func glassCase() -> SCNNode {
        let n = SCNNode(), frame = SCNNode(), panes = SCNNode()
        let edge = metal("b8923a", glow: 0.15), glass = c("cdeeff", alpha: 0.22)
        let half: Float = 0.268, high: Float = 0.25, rail: Float = 0.016
        for s: Float in [-1, 1] {
            for t: Float in [-1, 1] { frame.add(MathShape.box(rail, high, rail, edge), s * half, high / 2, t * half) }
            for y: Float in [rail / 2, high - rail / 2] {
                frame.add(MathShape.box(half * 2, rail, rail, edge), 0, y, s * half)
                frame.add(MathShape.box(rail, rail, half * 2, edge), s * half, y, 0)
            }
            panes.add(MathShape.box(half * 2 - rail, high - rail, 0.004, glass), 0, high / 2, s * half)
            panes.add(MathShape.box(0.004, high - rail, half * 2 - rail, glass), s * half, high / 2, 0)
        }
        panes.add(MathShape.box(half * 2 - rail, 0.004, half * 2 - rail, glass), 0, high - rail / 2, 0)
        n.addChildNode(fused(frame))
        n.addChildNode(fused(panes, shadow: false))
        return n
    }
}
