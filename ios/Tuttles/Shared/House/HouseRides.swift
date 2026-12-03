import SceneKit

// Wheels to rent (Andrew, 2026-12-03): scooters and eBikes left lying about
// the town, along the streets and outside the family's houses, the way they
// are in a real one. Three coins rents whichever's in reach, and then it's
// ridden with the same keys as walking, a great deal faster: it gathers
// speed, takes a corner in a curve and not on the spot, and coasts to a stop
// when it's let go. E hops off, and it's left where it stopped.
//
// Ride one into anything at speed (a wall, a tree, a car, somebody out
// walking, Tuttles, the pond, the bay) and it's a catastrophic wreck: the
// thing's in pieces all over the road, whoever was on it is on their back
// seeing stars for a moment, and the rental's over. The company puts another
// out where that one started, a little later.
//
// Which is ridden, where each has been left and which are wrecked is kept by
// the walkabout for as long as the town's on screen (HouseWalkabout.swift);
// nothing of it goes to the website but the coins. Riding itself is the
// walker's (HouseWalk.swift), on the renderer's thread with the walking.

enum HouseRide {
    enum Kind: String, CaseIterable, Equatable {
        case scooter, bike

        var name: String { self == .scooter ? "scooter" : "eBike" }
        var symbol: String { self == .scooter ? "scooter" : "bicycle" }
        /// Flat out, in metres a second (a run on foot is 5.6), and how quickly it gets there.
        var top: Float { self == .scooter ? 10.5 : 14 }
        var pull: Float { self == .scooter ? 2.2 : 1.6 }
        /// How fast it can be turned flat out, in radians a second; going slower, it turns tighter. The scooter's the
        /// nimble one and the eBike the fast one.
        var turn: Float { self == .scooter ? 3.3 : 2.6 }
        /// How much bigger than it's drawn it's made: the family are short and wide, and what they ride has to be too.
        var size: Float { self == .scooter ? 1.4 : 1.35 }
        /// How far its wheels are from middle to edge, to turn them by how far it's gone.
        var wheel: Float { (self == .scooter ? 0.085 : 0.24) * size }
        /// How high whoever's on it is off the ground: stood on the deck, or sat on the saddle. And how far back.
        var lift: Float { (self == .scooter ? 0.13 : 0.53) * size }
        var back: Float { (self == .scooter ? 0.06 : 0.13) * size }
        /// What it sounds when it's asked to: a horn, a bell.
        var call: String { self == .scooter ? "ride-horn" : "bike-bell" }
    }

    /// What it costs to rent one, in coins.
    static let cost = 3
    /// Into something any faster than this and it's a wreck; slower, it's a bump.
    static let wreckAt: Float = 4.2
    /// How hard the brake stops it, in metres a second each second; and how fast it backs up, with the brake held on after.
    static let brake: Float = 16, backing: Float = 1.6
    /// How hard whoever's in the air is pulled down again: a little less than they would be, for the time it gives them up there.
    static let gravity: Float = 8.5
    /// How long whoever was on it lies there afterwards.
    static let dazed: Float = 2.8
    /// How long before another's put out where a wrecked one started.
    static let replaced: TimeInterval = 40

    /// What was ridden into.
    enum Cause: String { case solid, car, person, tuttles, water }

    /// Something that's happened to whoever's riding, for whoever's running the walkabout to hear of.
    enum Event: Equatable {
        case wrecked(Kind, at: SIMD2<Float>, into: Cause)
        /// Stopped dead by something, too slowly to come to any harm.
        case bumped
        /// The brake's gone on hard, at speed.
        case skidded
        /// Off the top of something, and into the air; and down again.
        case jumped
        case landed
    }

    /// Something that's a wreck of its own sort to ride into: a car, somebody out walking.
    struct Hazard {
        let at: SIMD2<Float>
        let radius: Float
        let cause: Cause
    }

    /// One to rent, where it starts the day: lying on its side, as often as not.
    struct Bay: Equatable {
        let id: String
        let kind: Kind
        let at: SIMD2<Float>
        let yaw: Float
        let lying: Bool
    }

    // MARK: Where they are

    /// Whether one can lie here: nothing standing on the spot, and not on the hill's sides.
    private static func clear(_ p: SIMD2<Float>) -> Bool {
        guard HouseTown.height(at: p) != nil else { return false }
        let ground = HouseTown.ground
        if ground.boxes.contains(where: { $0.holds(p, by: 0.7) }) { return false }
        return !ground.posts.contains { simd_distance($0.at, p) < $0.radius + 0.9 }
    }

    /// The ones about the town: along both sides of Avalon, round the turning circle, on the streets outside, in
    /// the park, by the museum, up at the big place, and two at the end of Bay Rd for the ride back from the beach.
    static let town: [Bay] = {
        // (Just past the pavement, on the verge.)
        let verge: Float = HouseTown.roadWidth / 2 + HouseTown.walk + 0.75
        var wanted: [(id: String, at: SIMD2<Float>, along: SIMD2<Float>)] = []
        for (x, north) in [(Float(14), true), (24, false), (45, true), (57, false), (66, true), (84, false), (95, true)] {
            wanted.append(("avalon-\(Int(x))", SIMD2(x, HouseTown.avalon(x) + (north ? -verge : verge)), SIMD2(1, 0)))
        }
        // The turning circle, on the far side of it from Tuttles.
        let round: Float = HouseTown.bulb + HouseTown.walk + 0.9
        wanted.append(("circle", SIMD2(cos(3.9), sin(3.9)) * round, SIMD2(-sin(3.9), cos(3.9))))
        for x: Float in [14, 51, 90] { wanted.append(("russell-\(Int(x))", SIMD2(x, HouseTown.south - verge), SIMD2(1, 0))) }
        for z: Float in [-12, -50] { wanted.append(("kelsey-\(Int(-z))", SIMD2(HouseTown.west + verge, z), SIMD2(0, 1))) }
        for x: Float in [-6, 78] { wanted.append(("garber-\(Int(x + 10))", SIMD2(x, HouseTown.north + verge), SIMD2(1, 0))) }
        wanted.append(("terrace", SIMD2(HouseTown.east - verge, -30), SIMD2(0, 1)))
        wanted.append(("park", SIMD2(78.4, -50.5), SIMD2(0, 1)))
        wanted.append(("pine", SIMD2(HouseTown.pine + 1.5, 17), SIMD2(0, 1)))
        wanted.append(("square", SIMD2(8.6, 14), SIMD2(1, 0)))
        wanted.append(("bigplace", SIMD2(58.6, -43.4), SIMD2(1, 0)))
        let turn = HouseBay.turn, out = HouseBay.turnRadius + 1.1
        wanted.append(("bay-a", turn + SIMD2(cos(0.9), sin(0.9)) * out, SIMD2(-sin(0.9), cos(0.9))))
        wanted.append(("bay-b", turn + SIMD2(cos(1.5), sin(1.5)) * out, SIMD2(-sin(1.5), cos(1.5))))
        // The BMX track: one where its trail leaves Russell, and three by its gate.
        let top = HouseBMX.trail[0], gate = HouseBMX.trail[HouseBMX.trail.count - 1]
        wanted.append(("bmx-trail", top + SIMD2(3.4, 1.6), SIMD2(1, 0)))
        wanted.append(("bmx-gate-a", gate + SIMD2(4.2, -3.6), SIMD2(1, 0)))
        wanted.append(("bmx-gate-b", gate + SIMD2(-4.4, -3.8), SIMD2(-1, 0)))
        wanted.append(("bmx-gate-c", gate + SIMD2(6.4, -4.6), SIMD2(1, 0)))
        var out_: [Bay] = []
        for (n, want) in wanted.enumerated() {
            // (Along a little, if there's a tree just there.)
            var at = want.at
            for step in [Float(0), 1.6, -1.6, 3.2, -3.2, 4.8, -4.8] where clear(want.at + want.along * step) {
                at = want.at + want.along * step
                break
            }
            var rng = MathRNG(seed: UInt64(n) &* 7919 &+ 31)
            // Scooters and eBikes turn about; two in three are on their sides, any way round.
            out_.append(Bay(id: want.id, kind: n % 2 == 0 ? .scooter : .bike, at: at, yaw: rng.range(0, 2 * .pi), lying: n % 3 != 1))
        }
        return out_
    }()

    /// The two outside a house: a scooter one side of its front path and an eBike the other, clear of the garden.
    static func doorstep(of key: String, door: (at: SIMD2<Float>, out: SIMD2<Float>, side: SIMD2<Float>), open: (SIMD2<Float>) -> Bool) -> [Bay] {
        var out: [Bay] = []
        let facing = atan2(door.out.x, door.out.y)
        for (kind, across, lying) in [(Kind.scooter, Float(-2.9), true), (.bike, 3.0, false)] {
            // (Further out, if something of theirs is built there.)
            for along in [Float(1.5), 3.1, 4.7, 6.3] {
                let p: SIMD2<Float> = door.at + door.out * along + door.side * across
                guard open(p), clear(p) else { continue }
                out.append(Bay(id: "home:\(key):\(kind.rawValue)", kind: kind, at: p, yaw: facing + (lying ? 1.1 : .pi / 2), lying: lying))
                break
            }
        }
        return out
    }

    // MARK: What's said

    /// What's said over the wreckage. `n` picks among them, so it isn't the same twice running.
    static func line(_ kind: Kind, into cause: Cause, n: Int) -> String {
        let it = kind.name
        switch cause {
        case .water: return ["A catastrophic splash. \(it.capitalizedFirst)s don't float. Now you know.", "Glug. The \(it) has gone to live with the fish."][n % 2]
        case .car: return ["Catastrophic. The car's fine. The \(it) is confetti.", "You've hit a car. The car hasn't noticed. The \(it) has."][n % 2]
        case .person: return ["A catastrophic wreck. They're fine. The \(it) will never ride again.", "You nearly got somebody. The \(it) got the worst of it."][n % 2]
        case .tuttles: return "You've hit Tuttles. He felt nothing. He always feels nothing. The \(it) is destroyed."
        case .solid:
            return ["A catastrophic wreck. The \(it) is in more pieces than it came in.", "Catastrophic. There's a wheel still going somewhere.",
                    "A total write-off. The rental people have been told. They sighed.", "That \(it) had its whole life ahead of it.",
                    "A catastrophic wreck. Nobody saw. (Everybody saw.)"][n % 5]
        }
    }

    // MARK: How they look

    private typealias V = SIMD3<Float>

    /// Each sort has one colour all over, so it's known from across the street.
    private static func paint(_ kind: Kind) -> SCNMaterial { HouseLook.plain(MathLookKit.color(kind == .scooter ? "ff6a2b" : "2f9bff"), rough: 0.35) }
    private static let rubber = HouseLook.plain(MathLookKit.color("26282e"), rough: 0.9)
    private static let steel = HouseLook.plain(MathLookKit.color("c9ced6"), rough: 0.3)
    private static let dark = HouseLook.plain(MathLookKit.color("3a3f4a"), rough: 0.6)
    private static let pale = HouseLook.plain(MathLookKit.color("f4f1ea"), rough: 0.5)
    private static let amber = HouseLook.plain(MathLookKit.color("ffd23a"), rough: 0.4)

    /// A rod from one point to another.
    private static func tube(_ a: V, _ b: V, _ radius: Float, _ material: SCNMaterial) -> SCNNode {
        let rod = MathShape.cylinder(radius, simd_distance(a, b), material, segments: 10)
        rod.simdPosition = (a + b) / 2
        rod.simdOrientation = simd_quatf(from: V(0, 1, 0), to: simd_normalize(b - a))
        return rod
    }

    /// A wheel on its axle, to be turned about x: called "wheel".
    private static func wheel(_ radius: Float, _ wide: Float, hub: SCNMaterial) -> SCNNode {
        let holder = SCNNode()
        let tyre = MathShape.cylinder(radius, wide, rubber, segments: 20)
        tyre.simdEulerAngles.z = .pi / 2
        holder.addChildNode(tyre)
        let middle = MathShape.cylinder(radius * 0.62, wide * 1.15, hub, segments: 16)
        middle.simdEulerAngles.z = .pi / 2
        holder.addChildNode(middle)
        // (A spoke across it, so it's seen to turn.)
        holder.addChildNode(MathShape.box(wide * 1.25, radius * 1.5, radius * 0.16, dark))
        holder.name = "wheel"
        return holder
    }

    /// How far over one lies on its side: on its wheels and the end of its handlebar.
    private static func lean(_ kind: Kind) -> Float { kind == .scooter ? atan2(0.57, 0.23) : atan2(0.72, 0.26) }

    /// One of them, facing +z, stood up or lying on its side. It's in parts ("part"), each to go its own way in a wreck.
    static func model(_ kind: Kind, lying: Bool = false) -> SCNNode {
        let body = SCNNode()
        body.name = "body"
        func part(_ at: V = .zero) -> SCNNode {
            let n = SCNNode()
            n.name = "part"
            n.simdPosition = at
            body.addChildNode(n)
            return n
        }
        let color = paint(kind)
        switch kind {
        case .scooter:
            let r: Float = 0.085
            let deck = part(V(0, 0.11, -0.01))
            deck.addChildNode(MathShape.box(0.2, 0.04, 0.6, color, round: 0.015))
            deck.add(MathShape.box(0.16, 0.008, 0.42, dark), 0, 0.024, -0.02)
            // (A guard over the back wheel, to stand on to stop.)
            deck.add(MathShape.box(0.1, 0.02, 0.2, color, round: 0.008), 0, 0.085, -0.3).simdEulerAngles.x = 0.35
            let stem = part(V(0, 0.11, 0.3))
            let high: Float = 0.46
            stem.addChildNode(tube(V(0, 0, 0.03), V(0, high, -0.02), 0.026, pale))
            stem.addChildNode(tube(V(-0.21, high, -0.02), V(0.21, high, -0.02), 0.02, steel))
            for side: Float in [-1, 1] { stem.addChildNode(tube(V(side * 0.13, high, -0.02), V(side * 0.23, high, -0.02), 0.028, rubber)) }
            stem.add(MathShape.box(0.09, 0.05, 0.03, color, round: 0.008), 0, high + 0.02, -0.025)
            stem.add(MathShape.box(0.05, 0.05, 0.02, amber), 0, high - 0.12, 0.005)
            part(V(0, r, 0.37)).addChildNode(wheel(r, 0.06, hub: color))
            part(V(0, r, -0.33)).addChildNode(wheel(r, 0.06, hub: color))
        case .bike:
            let r: Float = 0.24
            let back = V(0, r, -0.44), front = V(0, r, 0.46), crank = V(0, 0.27, -0.04), seat = V(0, 0.5, -0.2), head = V(0, 0.56, 0.31), neck = V(0, 0.44, 0.35)
            let frame = part()
            frame.addChildNode(tube(crank, seat, 0.022, color))
            frame.addChildNode(tube(seat - V(0, 0.07, 0), head - V(0, 0.03, 0), 0.02, color))
            frame.addChildNode(tube(back, crank, 0.016, color))
            frame.addChildNode(tube(back, seat - V(0, 0.07, 0), 0.014, color))
            // The battery, where the down tube would be.
            let battery = MathShape.box(0.075, 0.09, 0.5, amber, round: 0.02)
            battery.simdPosition = (crank + neck) / 2 + V(0, 0.01, 0)
            battery.simdEulerAngles.x = -atan2(neck.y - crank.y, neck.z - crank.z)
            frame.addChildNode(battery)
            frame.add(MathShape.box(0.16, 0.035, 0.26, rubber, round: 0.015), seat.x, seat.y + 0.07, seat.z - 0.01)
            frame.addChildNode(tube(seat, seat + V(0, 0.06, 0), 0.014, steel))
            // (Pedals, either side.)
            frame.addChildNode(tube(crank + V(-0.1, 0, 0), crank + V(0.1, 0, 0), 0.012, steel))
            for side: Float in [-1, 1] {
                let pedal = V(side * 0.12, crank.y - side * 0.07, crank.z + side * 0.05)
                frame.addChildNode(tube(crank + V(side * 0.09, 0, 0), V(side * 0.09, pedal.y, pedal.z), 0.01, steel))
                frame.add(MathShape.box(0.09, 0.02, 0.06, dark), pedal.x, pedal.y, pedal.z)
            }
            let bars = part()
            bars.addChildNode(tube(front, neck, 0.016, steel))
            bars.addChildNode(tube(neck, head + V(0, 0.16, -0.03), 0.018, color))
            let top = head + V(0, 0.16, -0.03)
            bars.addChildNode(tube(top + V(-0.25, 0, -0.03), top + V(0.25, 0, -0.03), 0.016, steel))
            for side: Float in [-1, 1] { bars.addChildNode(tube(top + V(side * 0.17, 0, -0.03), top + V(side * 0.26, 0, -0.03), 0.022, rubber)) }
            // A basket on the front, in the company's colour.
            bars.add(MathShape.box(0.24, 0.13, 0.16, pale, round: 0.02), 0, 0.6, 0.5)
            bars.add(MathShape.box(0.245, 0.03, 0.165, color), 0, 0.655, 0.5)
            part(front).addChildNode(wheel(r, 0.07, hub: steel))
            part(back).addChildNode(wheel(r, 0.07, hub: steel))
        }
        let holder = SCNNode()
        holder.addChildNode(body)
        body.simdScale = V(repeating: kind.size)
        if lying {
            body.simdEulerAngles.z = -lean(kind)
            body.simdPosition.y = 0.03
        }
        return holder
    }

    // MARK: A wreck

    /// Something that glows and doesn't mind the light: a flash, a star.
    private static func glowing(_ hex: String) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = MathLookKit.color(hex)
        return m
    }

    private static let flash = glowing("fff3a0"), soot = glowing("5d6068"), spark = glowing("ffd23a"), foam = glowing("e8f6ff")
    /// (Made once, here: a wreck happens on the renderer's thread, which mustn't ask the shapes' shared store for one.)
    private static let sparkBit: SCNGeometry = {
        let g = SCNBox(width: 0.05, height: 0.05, length: 0.05, chamferRadius: 0)
        g.materials = [spark]
        return g
    }()

    /// Thrown from where it is with this much speed, to land, bounce once and lie still, turning over as it goes.
    private static func thrown(_ node: SCNNode, speed v: V, spin: V, rest: Float, lasting: TimeInterval) {
        let from = node.simdPosition, turned = node.simdEulerAngles, g: Float = 14
        // Up and down to the ground, then once more, a third as high.
        let first = (v.y + sqrt(max(v.y * v.y + 2 * g * max(from.y - rest, 0), 0))) / g
        let hop = v.y.magnitude * 0.38 + 0.6, second = 2 * hop / g
        let fly = SCNAction.customAction(duration: TimeInterval(first + second)) { n, elapsed in
            let t = Float(elapsed)
            var p = from
            if t < first {
                p += V(v.x * t, v.y * t - g * t * t / 2, v.z * t)
                n.simdEulerAngles = turned + spin * t
            } else {
                let u = min(t - first, second)
                p += V(v.x * first, 0, v.z * first) + V(v.x, 0, v.z) * 0.45 * u
                p.y = rest + hop * u - g * u * u / 2
                n.simdEulerAngles = turned + spin * (first + u * 0.5)
            }
            p.y = max(p.y, rest)
            n.simdPosition = p
        }
        node.runAction(.sequence([fly, .wait(duration: lasting), .fadeOut(duration: 0.6), .removeFromParentNode()]))
    }

    /// The thing that was being ridden comes apart: its parts thrown all ways from where it stood (`holder`, in the
    /// town, which they're moved into so they stay put when whoever was on it gets up and goes), with a flash and
    /// smoke over the place; or, in the water, it goes under with a splash. `ahead` is how fast it was going.
    static func scatter(_ mount: SCNNode, into holder: SCNNode, ahead: Float, wet: Bool, rng: inout MathRNG) {
        guard let body = mount.childNode(withName: "body", recursively: false) else { return }
        if wet {
            // Down it goes, nose first, and a ring of white water goes up round it.
            mount.removeFromParentNode()
            holder.addChildNode(mount)
            mount.runAction(.sequence([.group([.moveBy(x: 0, y: -1.3, z: 0.4, duration: 0.9), .rotateBy(x: 0.9, y: 0, z: 0.4, duration: 0.9)]), .removeFromParentNode()]))
            for i in 0..<10 {
                let a = Float(i) / 10 * 2 * .pi
                let drop = MathShape.sphere(rng.range(0.07, 0.13), foam, segments: 6)
                drop.castsShadow = false
                drop.simdPosition = V(cos(a) * 0.25, 0.1, sin(a) * 0.25)
                holder.addChildNode(drop)
                thrown(drop, speed: V(cos(a) * rng.range(1.2, 2.4), rng.range(4, 6.5), sin(a) * rng.range(1.2, 2.4)), spin: .zero, rest: -0.4, lasting: 0)
            }
            return
        }
        for part in body.childNodes where part.name == "part" {
            let at = part.simdConvertPosition(.zero, to: holder)
            part.removeFromParentNode()
            part.simdPosition = at
            part.simdScale = body.simdScale
            holder.addChildNode(part)
            // On the way it was going, mostly, and up; each its own way off that.
            let way = rng.range(-1.1, 1.1), far = rng.range(0.25, 0.75) * max(ahead, 5)
            thrown(part, speed: V(sin(way) * far, rng.range(3.5, 7), cos(way) * far * 0.6 - 1.5), spin: V(rng.range(-9, 9), rng.range(-6, 6), rng.range(-9, 9)),
                   rest: 0.06, lasting: 7)
        }
        mount.removeFromParentNode()
        // The flash of it, and what's left hanging in the air.
        let burst = SCNNode(geometry: MathShape.star)
        burst.geometry = (burst.geometry?.copy() as? SCNGeometry)
        burst.geometry?.materials = [flash]
        burst.constraints = [SCNBillboardConstraint()]
        burst.castsShadow = false
        burst.simdPosition = V(0, 0.7, 0.3)
        burst.simdScale = V(repeating: 0.6)
        holder.addChildNode(burst)
        burst.runAction(.sequence([.group([.scale(to: 5.5, duration: 0.16), .rotateBy(x: 0, y: 0, z: 0.8, duration: 0.16)]), .fadeOut(duration: 0.12), .removeFromParentNode()]))
        for _ in 0..<7 {
            let puff = MathShape.sphere(rng.range(0.16, 0.3), soot, segments: 8)
            puff.castsShadow = false
            puff.opacity = 0.85
            puff.simdPosition = V(rng.range(-0.4, 0.4), rng.range(0.2, 0.7), rng.range(-0.2, 0.6))
            holder.addChildNode(puff)
            let rise = SCNAction.group([.moveBy(x: CGFloat(rng.range(-0.5, 0.5)), y: CGFloat(rng.range(1.2, 2.2)), z: CGFloat(rng.range(-0.5, 0.5)), duration: 1.6),
                                        .scale(by: 2.6, duration: 1.6), .fadeOut(duration: 1.6)])
            rise.timingMode = .easeOut
            puff.runAction(.sequence([.wait(duration: TimeInterval(rng.range(0, 0.15))), rise, .removeFromParentNode()]))
        }
        for _ in 0..<9 {
            let bit = SCNNode(geometry: sparkBit)
            bit.castsShadow = false
            bit.simdPosition = V(0, 0.5, 0.3)
            holder.addChildNode(bit)
            let way = rng.range(0, 2 * .pi)
            thrown(bit, speed: V(sin(way) * rng.range(2, 6), rng.range(4, 9), cos(way) * rng.range(2, 6)), spin: V(12, 9, 5), rest: 0.03, lasting: 0.4)
        }
    }

    /// Stars going round somebody's head, for as long as they're lying there.
    static func stars(over high: Float, lasting: Float) -> SCNNode {
        let ring = SCNNode()
        ring.name = "stars"
        ring.simdPosition = V(0, high, 0)
        for i in 0..<3 {
            let star = SCNNode(geometry: MathShape.star)
            star.simdScale = V(repeating: 0.32)
            star.castsShadow = false
            let a = Float(i) / 3 * 2 * .pi
            star.simdPosition = V(cos(a) * 0.36, 0, sin(a) * 0.36)
            star.constraints = [SCNBillboardConstraint()]
            ring.addChildNode(star)
        }
        ring.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 1.1)))
        ring.runAction(.sequence([.wait(duration: TimeInterval(lasting)), .fadeOut(duration: 0.25), .removeFromParentNode()]))
        return ring
    }
}
