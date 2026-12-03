import SceneKit

// Walking about. Whoever's playing has a figure of their own in the town:
// the keys (or a thumb on the phone) move it, the camera goes with it, and
// whatever's within reach can be used. It walks on the ground of the town,
// through the front door of any house and from room to room through the
// doorways, up and down the stairs, and out round the yard.
//
// What stands in the way is worked out from the houses as they're built
// (`HouseGround`): every metre of wall with no door in it, the furniture,
// the stairs; and from the town: the neighbours' houses, the big place, the
// trees. A figure is a circle on the ground, pushed back out of anything
// it's walked into, so it slides along a wall rather than stopping dead.
//
// Everything here is in the town's own space: x east and z south, in metres
// (HouseTown.swift). A floor is counted from the ground: 1 upstairs, -1 the
// basement. Indoors, and above or below ground, a figure is in one house,
// and only that house's walls matter to it.

/// What stands in the way of somebody walking.
struct HouseGround {
    struct Wall {
        let a: SIMD2<Float>
        let b: SIMD2<Float>
    }

    /// Something round: a tree's trunk, a chair.
    struct Post {
        let at: SIMD2<Float>
        let radius: Float
    }

    struct Box {
        let lo: SIMD2<Float>
        let hi: SIMD2<Float>

        func holds(_ p: SIMD2<Float>, by margin: Float = 0) -> Bool {
            p.x > lo.x - margin && p.x < hi.x + margin && p.y > lo.y - margin && p.y < hi.y + margin
        }
    }

    /// One floor of one house.
    struct Storey {
        var walls: [Wall] = []
        var posts: [Post] = []
        var boxes: [Box] = []
        /// The squares with floor to stand on, in the town's own squares. Empty for the ground floor,
        /// where the lawn's as good as a floor.
        var floored: Set<HouseCell> = []
    }

    /// Each house's floors, and the ground each house takes up (with a little to spare).
    var houses: [String: [Int: Storey]] = [:]
    var bounds: [String: Box] = [:]
    /// What's always there: the neighbours' houses, the big place, the trees.
    var posts: [Post] = []
    var boxes: [Box] = []
    /// What the town's had built since (HouseProjects.swift): round things to walk round…
    var built: [Post] = []
    /// …and ground that can be walked on though it's inside one of those: the pond's jetty.
    var bridges: [Box] = []
    /// What's in the way only for now: the cars, wherever they've got to.
    var moving: [Post] = []
    /// What's been made of the ground to ride over (HouseDirt.swift): a ramp, the BMX track's jumps.
    var dirt: [HouseDirt.Shape] = []

    /// How much higher than the flat the ground is at a point, for what's been made of it.
    func rise(_ p: SIMD2<Float>) -> Float { dirt.isEmpty ? 0 : HouseDirt.height(at: p, among: dirt) }

    /// How far out a figure reaches from its middle.
    static let reach: Float = 0.27

    /// What one house puts in the way, floor by floor.
    static func storeys(of b: HouseBuilt) -> [Int: Storey] {
        var out: [Int: Storey] = [:]
        let origin = SIMD2(b.lot.x, b.lot.z)
        for f in b.plan.numbers {
            guard let floor = b.plan.floor(f) else { continue }
            var storey = Storey()
            var ways: [SIMD2<Float>] = []
            for e in floor.walls {
                let a = origin + SIMD2(Float(e.x), Float(e.z)), c = a + (e.across ? SIMD2(1, 0) : SIMD2(0, 1))
                switch floor.openings[e] {
                case .door, .arch: ways.append((a + c) / 2)
                default: storey.walls.append(Wall(a: a, b: c))
                }
            }
            if f != 0 {
                for z in 0..<floor.depth { for x in 0..<floor.width where floor.floored(x, z) {
                    storey.floored.insert(HouseCell(x: Int(origin.x.rounded(.down)) + x, z: Int(origin.y.rounded(.down)) + z))
                } }
            }
            // What stands on the floor, as a round thing a little smaller than it is; but nothing
            // in a doorway, whatever the catalogue put there.
            for thing in b.things where Int((thing.at.y / HousePlan.storey).rounded()) == f {
                guard solid(thing.item) else { continue }
                let at = origin + SIMD2(thing.at.x, thing.at.z)
                if ways.contains(where: { simd_distance($0, at) < 0.95 }) { continue }
                storey.posts.append(Post(at: at, radius: min(max(HouseThings.depth(thing.item) * 0.4, 0.2), 0.5)))
            }
            out[f] = storey
        }
        // The stairs, on the ground floor: a block along the hall's wall.
        if let flight = b.flightPath, b.all[HouseLayout.landing] != nil {
            let foot = origin + SIMD2(flight.foot.x, flight.foot.z), head = origin + SIMD2(flight.head.x, flight.head.z)
            let along: SIMD2<Float> = simd_normalize(foot - head)
            let across: SIMD2<Float> = SIMD2(-along.y, along.x) * Float(0.46)
            let top: SIMD2<Float> = head + along * Float(0.2), bottom: SIMD2<Float> = foot - along * Float(0.45)
            let corners: [SIMD2<Float>] = [top + across, top - across, bottom + across, bottom - across]
            let lo = corners.reduce(corners[0]) { simd_min($0, $1) }, hi = corners.reduce(corners[0]) { simd_max($0, $1) }
            out[0, default: Storey()].boxes.append(Box(lo: lo, hi: hi))
        }
        return out
    }

    /// Whether a thing is something to walk round. (Not a rug, a float in the pool, the pool itself.)
    private static func solid(_ item: HouseItem) -> Bool {
        switch item.look {
        case .rug, .art, .window, .food: return false
        case .made(let key):
            let flat = ["deck", "pool", "pool-lagoon", "pool-hot", "diamond", "court", "trampoline", "trampoline-net", "vegpatch", "vegpatch-pumpkins",
                        "vegpatch-flowers", "pond", "float-ring", "float-duck", "float-flamingo", "flowers", "treehouse", "treehouse-pirate", "treehouse-rocket"]
            return !flat.contains(key) && !key.hasPrefix("slab:")
        default: return true
        }
    }

    /// Where somebody who wants to be at `to` ends up, having been at `from`: as near to it as what's
    /// in the way lets them. `house` and `floor` say where they are: indoors, or above or below
    /// ground, only that house matters.
    func settle(_ to: SIMD2<Float>, from: SIMD2<Float>, house: String?, floor: Int) -> SIMD2<Float> {
        let r = Self.reach
        var p = to
        var walls: [Wall] = [], posts: [Post] = [], boxes: [Box] = []
        if floor == 0 {
            posts = self.posts + built + moving
            boxes = self.boxes
            for (kid, storeys) in houses {
                guard let box = bounds[kid], box.holds(p, by: 2), let storey = storeys[0] else { continue }
                walls += storey.walls
                posts += storey.posts
                boxes += storey.boxes
            }
        } else if let house, let storey = houses[house]?[floor] {
            walls = storey.walls
            posts = storey.posts
            boxes = storey.boxes
            // Nothing to stand on there: as far as they'd got, or along whichever way there's floor.
            func on(_ q: SIMD2<Float>) -> Bool { storey.floored.contains(HouseCell(x: Int(q.x.rounded(.down)), z: Int(q.y.rounded(.down)))) }
            if !on(p) {
                if on(SIMD2(p.x, from.y)) { p = SIMD2(p.x, from.y) } else if on(SIMD2(from.x, p.y)) { p = SIMD2(from.x, p.y) } else { return from }
            }
        }
        let onBridge = bridges.contains { $0.holds(p) }
        // Pushed back out of whatever they're in, a few times over: out of one thing may be into the next.
        for _ in 0..<3 {
            for wall in walls {
                let ab = wall.b - wall.a
                let t = min(max(simd_dot(p - wall.a, ab) / simd_length_squared(ab), 0), 1)
                let near = wall.a + ab * t, gap = p - near, far = simd_length(gap)
                guard far < r else { continue }
                if far > 0.0001 { p = near + gap / far * r } else {
                    // Right on it: back the way they came.
                    let back = from - near
                    p = near + (simd_length(back) > 0.0001 ? simd_normalize(back) : SIMD2(0, 1)) * r
                }
            }
            for post in posts {
                if onBridge, built.contains(where: { $0.at == post.at }) { continue }
                let gap = p - post.at, far = simd_length(gap), least = post.radius + r
                guard far < least else { continue }
                p = post.at + (far > 0.0001 ? gap / far : SIMD2(0, 1)) * least
            }
            for box in boxes where box.holds(p, by: r) {
                // Out by the nearest side.
                let sides: [(Float, SIMD2<Float>)] = [(p.x - (box.lo.x - r), SIMD2(box.lo.x - r, p.y)), ((box.hi.x + r) - p.x, SIMD2(box.hi.x + r, p.y)),
                                                      (p.y - (box.lo.y - r), SIMD2(p.x, box.lo.y - r)), ((box.hi.y + r) - p.y, SIMD2(p.x, box.hi.y + r))]
                if let nearest = sides.min(by: { $0.0 < $1.0 }) { p = nearest.1 }
            }
        }
        // The hill's sides are too steep to stand on, and nobody steps up or down more than a kerb: the way
        // up to the big place is its drive.
        if floor == 0 {
            func fine(_ q: SIMD2<Float>) -> Bool {
                guard let high = HouseTown.height(at: q) else { return false }
                return abs(high - (HouseTown.height(at: from) ?? high)) < 0.7
            }
            if !fine(p) {
                if fine(SIMD2(p.x, from.y)) { p = SIMD2(p.x, from.y) } else if fine(SIMD2(from.x, p.y)) { p = SIMD2(from.x, p.y) } else { return from }
            }
        }
        // Never off the edge of the town (or of the way out to the bay), and only a few steps into the water.
        p = HouseTown.afoot(p)
        if floor == 0, !HouseBay.afoot(p) {
            if HouseBay.afoot(SIMD2(p.x, from.y)) { p = SIMD2(p.x, from.y) } else if HouseBay.afoot(SIMD2(from.x, p.y)) { p = SIMD2(from.x, p.y) } else { return from }
        }
        return p
    }
}

/// Something within reach that can be used: where it is, and what using it's called.
struct HouseTarget: Equatable {
    /// What it is, for whoever's told it's been used: "perch:den.sofa", "stairs:up", "find:4".
    let id: String
    /// Where it is, in the town.
    let at: SIMD3<Float>
    /// What the button says: "Sit down", "Water the tulips".
    let label: String
    /// How near they have to be.
    var reach: Float = 1.4
    /// The house it's in, and the floor: nil and 0 for anything out of doors.
    var house: String? = nil
    var floor = 0
    /// A picture for the button.
    var symbol = "hand.point.up.left.fill"
}

/// Something the walkabout stands in the town: a present on a step, a plant in its plot, a find in the
/// grass, a sign at a building site, one of the neighbours.
struct HouseProp: Equatable {
    /// All there is to say about it: two with the same key are the same thing, the same way.
    let key: String
    /// What it is: one of HouseTownProps's ("parcel", "plant:tulip:2"), a sign ("sign|Line|Line") or a neighbour ("resident:animal-fox").
    let model: String
    /// Where it stands in the town, and which way it's turned.
    let at: SIMD3<Float>
    var yaw: Float = 0
    var scale: Float = 1
    /// It arrives with a little bounce.
    var pops = false
    /// A glint hangs over it.
    var glows = false
}

/// Somebody's figure in the town: whoever's playing here, or someone playing somewhere else.
final class HouseWalker {
    /// What they're doing when they're not walking.
    enum Doing: Equatable {
        case standing
        case sitting
        case using
        case bouncing(Float)
        case swimming
        /// Flat on their back where a wreck left them, seeing stars (HouseRides.swift).
        case sprawled
    }

    let node = SCNNode()
    private var figure: MathCharacter
    private(set) var look: MathLook
    let height: Float

    /// Where they are in the town, which way they face (0: south), which house they're in and on which floor.
    private(set) var at = SIMD3<Float>(0, 0, 0)
    private(set) var yaw: Float = 0
    var house: String?
    var floor = 0
    private(set) var doing = Doing.standing
    /// Where they were standing before they sat down, to get up to.
    private var stoodAt: SIMD3<Float>?
    /// Going somewhere of their own accord for a moment: up the stairs.
    private var route: [SIMD3<Float>] = []
    private var after: (() -> Void)?
    private var clock: Float = 0
    private var moving = false

    // On wheels (HouseRides.swift).
    /// What they're riding, if anything, and how fast it's going.
    private(set) var riding: HouseRide.Kind?
    private(set) var pace: Float = 0
    /// The thing itself under them, its wheels, and how far over it's leaning into a turn.
    private var mount: SCNNode?
    private var wheels: [SCNNode] = []
    private var lean: Float = 0
    /// Driven by the keys: how far over the bars are held, and whether the brake's on.
    private var hand: Float = 0
    private var braking = false
    /// Off a jump: how fast they're going up (or coming down), how high over the ground they are, how long
    /// they've been in the air, and how far the nose is up for it.
    private var climb: Float = 0
    private(set) var aloft: Float = 0
    private var air: Float = 0
    private var tilt: Float = 0
    /// Lying where a wreck left them for this much longer, and still sliding this fast.
    private var dazed: Float = 0
    private var flung = SIMD2<Float>(0, 0)
    /// What's happened to them since anybody asked.
    private var events: [HouseRide.Event] = []
    private var rng = MathRNG(seed: 2_026_1203)
    /// How far they've gone on foot since their last footfall was heard.
    private var trod: Float = 0

    static let walk: Float = 3.3, run: Float = 5.6

    init(look: MathLook, height: Float = 1.25, name: String) {
        self.look = look
        self.height = height
        figure = MathCharacter(look: look, height: height)
        figure.play("idle")
        HouseLook.physical(figure.node)
        // (A figure faces away as it's made: turned, so that turning its holder to 0 faces it south.)
        figure.node.simdEulerAngles.y = .pi
        node.addChildNode(figure.node)
        node.name = "who:\(name)"
    }

    /// What they've on over everything, if anything: the Order's robe (HouseCult.swift), hood up, with nothing of them
    /// showing. On the renderer's thread.
    private var garment: SCNNode?
    var robed: Bool { garment != nil }
    func wear(_ robe: SCNNode?) {
        garment?.removeFromParentNode()
        garment = robe
        if let robe { node.addChildNode(robe) }
        figure.node.isHidden = robe != nil
    }

    func setLook(_ new: MathLook) {
        guard new != look else { return }
        look = new
        figure.setLook(new)
        HouseLook.physical(figure.node)
    }

    /// Put them somewhere, standing.
    func place(at: SIMD3<Float>, yaw: Float? = nil, house: String?, floor: Int) {
        self.at = at
        if let yaw { self.yaw = yaw }
        self.house = house
        self.floor = floor
        doing = .standing
        stoodAt = nil
        route = []
        after = nil
        moving = false
        dazed = 0
        flung = .zero
        pace = 0
        node.childNode(withName: "stars", recursively: false)?.runAction(.sequence([.fadeOut(duration: 0.1), .removeFromParentNode()]))
        if let riding { pose(riding) } else { figure.play("idle") }
        apply()
    }

    /// Whether they're free to be steered: not part-way up the stairs, and not flat on their back.
    var free: Bool { route.isEmpty && dazed <= 0 }

    /// Walk them along a way of their own (the stairs), then do something.
    func follow(_ way: [SIMD3<Float>], then: (() -> Void)? = nil) {
        stand()
        route = way
        after = then
        figure.play("walk", speed: 1.2)
        moving = true
    }

    /// Sit down on something, or stand at it and use it, or get in it.
    func settle(at spot: SIMD3<Float>, yaw: Float, doing: Doing) {
        guard route.isEmpty, riding == nil, dazed <= 0 else { return }
        if stoodAt == nil { stoodAt = at }
        at = spot
        self.yaw = yaw
        self.doing = doing
        clock = 0
        moving = false
        switch doing {
        case .sitting: figure.play("sit")
        case .using: figure.play(figure.has("interact-right") ? "interact-right" : "idle")
        case .bouncing: figure.play("jump", speed: 1.2)
        case .swimming, .standing, .sprawled: figure.play("idle")
        }
        apply()
    }

    /// Up again, back where they were standing.
    func stand() {
        guard doing != .standing else { return }
        doing = .standing
        if let stoodAt { at = stoodAt }
        stoodAt = nil
        figure.play("idle")
        apply()
    }

    /// Do something on the spot for a moment: a wave, a hop.
    func emote(_ clip: String) {
        guard doing == .standing, route.isEmpty, !moving, riding == nil else { return }
        if figure.has(clip) { figure.play(clip, restart: true) }
        let hop = SCNAction.sequence([.moveBy(x: 0, y: 0.3, z: 0, duration: 0.13), .moveBy(x: 0, y: -0.3, z: 0, duration: 0.15)])
        hop.timingMode = .easeOut
        figure.node.runAction(hop)
    }

    /// A moment of their walking: `steer` is where the keys point, across and up the screen; `facing`,
    /// where the camera looks from. `driving`, what they're riding is driven as a car is: up the screen goes,
    /// down it brakes, and across it turns the bars, whichever way the screen's looking. `surface` says how
    /// high the ground is where they stand, and what's there (a pool to swim in). True if they've moved.
    @discardableResult
    func step(_ dt: Float, steer: SIMD2<Float>, running: Bool, facing: Float, ground: HouseGround, hazards: [HouseRide.Hazard] = [],
              driving: Bool = false, surface flat: (SIMD2<Float>, String?, Int) -> (y: Float, wet: Bool)) -> Bool {
        // (Out of doors, the ground's as much higher as whatever's been made of it to ride over.)
        func surface(_ p: SIMD2<Float>, _ house: String?, _ floor: Int) -> (y: Float, wet: Bool) {
            let under = flat(p, house, floor)
            return floor == 0 ? (under.y + ground.rise(p), under.wet) : under
        }
        figure.update(dt)
        clock += dt
        // Flat on their back after a wreck, sliding to a stop; then up again.
        if dazed > 0 {
            dazed -= dt
            let was = at
            if simd_length(flung) > 0.05 {
                let here = ground.settle(SIMD2(at.x, at.z) + flung * dt, from: SIMD2(at.x, at.z), house: house, floor: floor)
                if !surface(here, house, floor).wet { at = SIMD3(here.x, surface(here, house, floor).y, here.y) }
                flung *= exp(-dt * 5)
            }
            if dazed <= 0 {
                doing = .standing
                figure.play("idle")
            }
            apply()
            return simd_distance(was, at) > 0.0005
        }
        if let riding { return roll(riding, dt, steer: steer, driving: driving, facing: facing, ground: ground, hazards: hazards, surface: surface) }
        // On a way of their own.
        if !route.isEmpty {
            var left = Self.walk * dt
            while left > 0, let next = route.first {
                let gap = next - at, far = simd_length(gap)
                if far <= left { at = next; left -= far; route.removeFirst() } else {
                    at += gap / far * left
                    if simd_length(SIMD2(gap.x, gap.z)) > 0.01 { yaw = turned(yaw, toward: atan2(gap.x, gap.z), by: dt * 12) }
                    left = 0
                }
            }
            if route.isEmpty {
                moving = false
                figure.play("idle")
                let done = after
                after = nil
                done?()
            }
            apply()
            return true
        }
        let push = simd_length(steer)
        guard push > 0.05 else {
            if moving { moving = false; figure.play("idle") }
            // Up and down on a trampoline; bobbing in the water.
            switch doing {
            case .bouncing(let high):
                let t = (clock * 1.25).truncatingRemainder(dividingBy: 1)
                figure.node.simdPosition.y = high * 4 * t * (1 - t)
            case .swimming:
                figure.node.simdPosition.y = sin(clock * 2.2) * 0.04
            default:
                if !figure.node.hasActions { figure.node.simdPosition.y = 0 }
            }
            return false
        }
        // Any push on the keys and they're up and off.
        if doing != .standing { stand() }
        figure.node.simdPosition.y = 0
        // Up the screen is away from the camera, across it is to the camera's right.
        let away = SIMD2(-sin(facing), -cos(facing)), right = SIMD2(cos(facing), -sin(facing))
        let heading = simd_normalize(right * steer.x + away * steer.y)
        let wet = surface(SIMD2(at.x, at.z), house, floor).wet
        let speed = (running ? Self.run : Self.walk) * min(push, 1) * (wet ? 0.5 : 1)
        // A little at a time, so nothing thin is stepped clean through.
        var here = SIMD2(at.x, at.z)
        var left = speed * dt
        while left > 0 {
            let stride = min(left, 0.1)
            let next = ground.settle(here + heading * stride, from: here, house: house, floor: floor)
            // (Up a slope, but not up the sheer side of a ramp.)
            if floor == 0, ground.rise(next) - ground.rise(here) > HouseDirt.step { break }
            here = next
            left -= stride
        }
        let was = at
        let under = surface(here, house, floor)
        at = SIMD3(here.x, under.y, here.y)
        yaw = turned(yaw, toward: atan2(heading.x, heading.y), by: dt * 12)
        let clip = under.wet ? "idle" : running ? "sprint" : "walk"
        if !moving || figure.playing != clip { figure.play(clip, speed: running ? 1.0 : 1.25) }
        moving = true
        apply()
        trod += simd_distance(was, at)
        return simd_distance(was, at) > 0.0005
    }

    /// Whether a footfall's due: they've gone a stride on foot since the last one.
    func footfall(every stride: Float) -> Bool {
        guard trod >= stride else { return false }
        trod = 0
        return true
    }

    private func apply() {
        node.simdPosition = at
        // (Leant into a turn, on wheels: over about the way they're going, then turned to face it.)
        if abs(lean) > 0.001 || abs(tilt) > 0.001 {
            // (And nose up or down, with the slope they're on or the jump they're off.)
            node.simdOrientation = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: -tilt, axis: SIMD3(1, 0, 0))
                * simd_quatf(angle: lean, axis: SIMD3(0, 0, 1))
        } else {
            node.simdEulerAngles = SIMD3(0, yaw, 0)
        }
    }

    // MARK: On wheels

    /// Get on one. `made` is the thing itself (HouseRide.model), which goes under them. (On the renderer's thread,
    /// as all of this is.)
    func mount(_ kind: HouseRide.Kind, _ made: SCNNode) {
        dismount()
        if doing != .standing { stand() }
        route = []
        after = nil
        dazed = 0
        flung = .zero
        moving = false
        riding = kind
        pace = 0
        lean = 0
        hand = 0
        braking = false
        (climb, aloft, air, tilt) = (0, 0, 0, 0)
        node.addChildNode(made)
        mount = made
        wheels = made.childNodes(passingTest: { n, _ in n.name == "wheel" })
        pose(kind)
        apply()
    }

    /// Off it again, standing where it stopped. The thing itself goes: whoever's keeping track puts one down there.
    func dismount() {
        guard riding != nil else { return }
        riding = nil
        pace = 0
        lean = 0
        (climb, aloft, air, tilt) = (0, 0, 0, 0)
        mount?.removeFromParentNode()
        mount = nil
        wheels = []
        figure.node.simdPosition = .zero
        figure.play("idle")
        apply()
    }

    /// How somebody's stood on a scooter, or sat on an eBike.
    private func pose(_ kind: HouseRide.Kind) {
        switch kind {
        case .scooter:
            figure.play(figure.has("holding-both") ? "holding-both" : "idle")
            figure.node.simdPosition = SIMD3(0, kind.lift, -kind.back)
        case .bike:
            figure.play(figure.has("drive") ? "drive" : "sit")
            figure.node.simdPosition = SIMD3(0, kind.lift, -kind.back)
        }
    }

    /// What's happened to them since this was last asked.
    func happened() -> [HouseRide.Event] {
        defer { events = [] }
        return events
    }

    /// A moment of riding. By a stick it's pointed as walking is, but comes round in a curve and not on the spot;
    /// by the keys (`driving`) it's driven: one to go, one to brake, two to turn the bars. Either way it gathers
    /// speed, and coasts when it's let go. Into anything at speed and it's a wreck.
    private func roll(_ kind: HouseRide.Kind, _ dt: Float, steer: SIMD2<Float>, driving: Bool, facing: Float, ground: HouseGround,
                      hazards: [HouseRide.Hazard], surface: (SIMD2<Float>, String?, Int) -> (y: Float, wet: Bool)) -> Bool {
        let push = min(simd_length(steer), 1)
        var want: Float = 0, turning: Float = 0, stopping = false
        // In the air there's no going faster or slower, and not much turning.
        let flying = aloft > 0.08, grip: Float = flying ? 0.3 : 1
        if driving {
            // By the keys it's driven: up goes, down brakes, across turns the bars. (Two keys at once are each
            // short of the whole way, so they're made up.)
            let gas = min(max(steer.y * 1.5, -1), 1), bars = min(max(steer.x * 1.5, -1), 1)
            hand += (bars - hand) * (1 - exp(-dt * 9))
            if abs(hand) < 0.01, bars == 0 { hand = 0 }
            // Flat out it takes a wide corner, slowly a tight one; stood still, it can be shuffled round.
            let quick = min(abs(pace) / kind.top, 1)
            let rate = kind.turn * (1.05 - 0.45 * quick) * (0.45 + 0.55 * min(abs(pace) / 2, 1)) * grip
            // (To the right is the lesser yaw; and backing up, the bars turn it the other way.)
            let turn = -hand * rate * dt * (pace < -0.05 ? -1 : 1)
            yaw += turn
            turning = dt > 0 ? turn / dt : 0
            if gas > 0.05 {
                want = kind.top * gas * (1 - 0.18 * abs(hand))
            } else if gas < -0.05, !flying {
                if pace > 0.3 {
                    // The brake: hard on at speed, it's heard.
                    if !braking, pace > 5 { events.append(.skidded) }
                    pace = max(0, pace + gas * HouseRide.brake * dt)
                    stopping = true
                } else {
                    // Stopped, and still held: it backs up, at a walk.
                    want = gas * HouseRide.backing
                }
            }
            braking = gas < -0.05
        } else if push > 0.05 {
            let away = SIMD2(-sin(facing), -cos(facing)), right = SIMD2(cos(facing), -sin(facing))
            let heading = simd_normalize(right * steer.x + away * steer.y)
            var off = (atan2(heading.x, heading.y) - yaw).truncatingRemainder(dividingBy: 2 * .pi)
            if off > .pi { off -= 2 * .pi }
            if off < -.pi { off += 2 * .pi }
            // Going slower it turns tighter; stopped, nearly on the spot.
            let rate = kind.turn * (1.9 - 0.9 * pace / kind.top) * grip
            let turn = min(max(off, -rate * dt), rate * dt)
            yaw += turn
            turning = dt > 0 ? turn / dt : 0
            // (Pointed across the way it's going, it eases off until it's come round.)
            want = kind.top * push * (0.45 + 0.55 * max(0, cos(off - turn)))
        }
        if stopping || flying {
            // (The brake's seen to it; or there's nothing under the wheels.)
        } else if want > pace {
            pace += (want - pace) * (1 - exp(-dt * kind.pull))
        } else {
            // Let go, it coasts; and rolls to a stop in the end.
            pace += (want - pace) * (1 - exp(-dt * 1.1))
            pace = max(want, pace - 1.2 * dt)
        }
        if abs(pace) < 0.05, want == 0 { pace = 0 }
        // (Backing up, `pace` is less than nothing, and it goes the way it isn't pointing.)
        let dir = SIMD2(sin(yaw), cos(yaw)), way = pace < 0 ? -dir : dir
        var here = SIMD2(at.x, at.z)
        let was = at
        var left = abs(pace) * dt, gone: Float = 0
        while left > 0 {
            let stride = min(left, 0.1)
            left -= stride
            let goal = here + way * stride
            // Water ahead: slowly, it stops at the edge; at any speed, in it goes.
            if surface(goal, house, floor).wet {
                if pace > 2 { return wreck(kind, at: here, dir: dir, into: .water) }
                pace = 0
                break
            }
            let next = ground.settle(goal, from: here, house: house, floor: floor)
            // (The sheer side of a ramp is a wall, to anybody who isn't over the top of it.)
            let sheer = floor == 0 && ground.rise(next) - ground.rise(here) > HouseDirt.step && surface(next, house, floor).y - at.y > HouseDirt.step
            let made = sheer ? 0 : simd_dot(next - here, way), blocked = 1 - made / stride
            if blocked > 0.5 {
                // The edge of the town, or the foot of the hill: there's no further that way, and no harm done.
                let high = HouseTown.height(at: goal), now = HouseTown.height(at: here) ?? 0
                let edge = HouseTown.afoot(goal) != goal || high == nil || abs((high ?? now) - now) >= 0.7
                if pace > HouseRide.wreckAt, !edge {
                    let hit = hazards.first { simd_distance($0.at, goal) < $0.radius + HouseGround.reach + 0.3 }
                    return wreck(kind, at: here, dir: dir, into: hit?.cause ?? .solid)
                }
                if abs(pace) > 1.2 { events.append(.bumped) }
                pace = 0
                break
            }
            // A glancing blow: along whatever it was, and a good deal slower for it.
            if blocked > 0.08 { pace *= 1 - blocked * 0.3 }
            gone += simd_distance(next, here)
            here = next
        }
        // Up and down with the ground; and off the top of anything fast enough, in the air until they're down again.
        let under = surface(here, house, floor).y
        climb -= HouseRide.gravity * dt
        var high = at.y + climb * dt
        if high <= under + 0.001 {
            if air > 0.3 { events.append(.landed) }
            // A slope's a way up or down, and they're going up or down as fast as it is; a step isn't.
            let rose = under - at.y, slope = abs(rose) <= 0.3 && dt > 0
            let steep = abs(pace) * 1.2
            climb = slope ? min(max(rose / dt, -steep), steep) : 0
            // (Uphill it's slower going, and down it's quicker.)
            if slope, gone > 0.001 { pace -= (pace < 0 ? -1 : 1) * HouseRide.gravity * min(max(rose / gone, -0.8), 0.8) * dt * 0.85 }
            high = under
            air = 0
        } else {
            if air <= 0.12, air + dt > 0.12, high - under > 0.25 { events.append(.jumped) }
            air += dt
        }
        aloft = high - under
        at = SIMD3(here.x, high, here.y)
        let nose = min(max(atan2(climb * (pace < 0 ? -1 : 1), max(abs(pace), 1.5)), -0.7), 0.7)
        tilt += (nose - tilt) * (1 - exp(-dt * 10))
        // Leant into the turn, the more the faster; the wheels go round.
        let over = min(max(-turning * pace * 0.024, -0.42), 0.42)
        lean += (over - lean) * (1 - exp(-dt * 9))
        for wheel in wheels { wheel.simdEulerAngles.x += (pace < 0 ? -gone : gone) / kind.wheel }
        if kind == .scooter { figure.node.simdPosition.y = kind.lift }
        apply()
        return simd_distance(was, at) > 0.0005
    }

    /// It's all over: the thing's in pieces where it stopped (or under the water), and whoever was on it is on their
    /// back a little way off, for a moment.
    private func wreck(_ kind: HouseRide.Kind, at here: SIMD2<Float>, dir: SIMD2<Float>, into cause: HouseRide.Cause) -> Bool {
        let speed = pace
        at = SIMD3(here.x, at.y, here.y)
        riding = nil
        pace = 0
        lean = 0
        (climb, aloft, air, tilt) = (0, 0, 0, 0)
        apply()
        if let mount, let world = node.parent {
            // The pieces are the town's from here on, not theirs: they stay where they fall.
            let holder = SCNNode()
            holder.simdPosition = at
            holder.simdEulerAngles.y = yaw
            world.addChildNode(holder)
            HouseRide.scatter(mount, into: holder, ahead: speed, wet: cause == .water, rng: &rng)
            holder.runAction(.sequence([.wait(duration: 12), .removeFromParentNode()]))
        } else {
            mount?.removeFromParentNode()
        }
        mount = nil
        wheels = []
        doing = .sprawled
        dazed = HouseRide.dazed
        // Thrown back off whatever it was (or sat down in the shallows).
        flung = cause == .water ? .zero : -dir * min(speed, 9) * 0.45
        figure.node.simdPosition = .zero
        figure.play(figure.has("die") ? "die" : "fall", loop: false, restart: true)
        node.addChildNode(HouseRide.stars(over: height * 0.62, lasting: HouseRide.dazed))
        events.append(.wrecked(kind, at: here, into: cause))
        return true
    }

    private func turned(_ from: Float, toward: Float, by: Float) -> Float {
        var d = (toward - from).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return from + d * min(1, by)
    }

    // MARK: Someone playing somewhere else

    /// Where they were last heard to be, and when: they're walked there, not jumped.
    private var heard: (at: SIMD3<Float>, yaw: Float)?

    /// Word's come of where they are now.
    func hear(at: SIMD3<Float>, yaw: Float, house: String?, floor: Int, doing: Doing, riding now: HouseRide.Kind? = nil) {
        // On something, or off it again. (Told on the main thread: what they were on goes of its own accord.)
        if now != riding {
            mount?.runAction(.sequence([.fadeOut(duration: 0.12), .removeFromParentNode()]))
            mount = nil
            wheels = []
            riding = now
            if let now {
                let made = HouseRide.model(now)
                HouseLook.physical(made)
                node.addChildNode(made)
                mount = made
                wheels = made.childNodes(passingTest: { n, _ in n.name == "wheel" })
                pose(now)
            } else {
                figure.node.simdPosition = .zero
                figure.play("idle")
                moving = false
            }
        }
        // A long way from where they were shown (or on another floor): they're just there.
        if simd_distance(at, self.at) > 6 || floor != self.floor || house != self.house {
            place(at: at, yaw: yaw, house: house, floor: floor)
        }
        self.house = house
        self.floor = floor
        heard = (at, yaw)
        if doing != self.doing {
            self.doing = doing
            clock = 0
            switch doing {
            case .sitting: figure.play("sit")
            case .using: figure.play(figure.has("interact-right") ? "interact-right" : "idle")
            case .bouncing: figure.play("jump", speed: 1.2)
            case .sprawled: figure.play(figure.has("die") ? "die" : "fall", loop: false, restart: true)
            case .swimming, .standing: if let riding { pose(riding) } else { figure.play("idle") }
            }
        }
    }

    /// A moment of someone else's walking: towards where they were last heard to be.
    func drift(_ dt: Float) {
        figure.update(dt)
        clock += dt
        guard let heard else { return }
        let gap = heard.at - at, far = simd_length(gap)
        if far > 0.03 {
            // Fast enough to keep up with a run, however rarely word comes.
            let stride = min(far, max(far * 6, Self.walk) * dt)
            at += gap / far * stride
            if let riding {
                if simd_length(SIMD2(gap.x, gap.z)) > 0.02 { yaw = turned(yaw, toward: atan2(gap.x, gap.z), by: dt * 8) }
                for wheel in wheels { wheel.simdEulerAngles.x += stride / riding.wheel }
            } else if doing == .standing {
                if simd_length(SIMD2(gap.x, gap.z)) > 0.02 { yaw = turned(yaw, toward: atan2(gap.x, gap.z), by: dt * 12) }
                if !moving { moving = true; figure.play("walk", speed: 1.25) }
            }
        } else {
            at = heard.at
            yaw = turned(yaw, toward: heard.yaw, by: dt * 10)
            if moving { moving = false; if doing == .standing, riding == nil { figure.play("idle") } }
        }
        switch doing {
        case .bouncing(let high):
            let t = (clock * 1.25).truncatingRemainder(dividingBy: 1)
            figure.node.simdPosition.y = high * 4 * t * (1 - t)
        case .swimming: figure.node.simdPosition.y = sin(clock * 2.2) * 0.04
        default: if riding == nil, !figure.node.hasActions { figure.node.simdPosition.y = 0 }
        }
        apply()
    }
}
