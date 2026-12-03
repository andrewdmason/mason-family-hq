import SceneKit

// The town's comings and goings: people out walking, a car now and then,
// and every so often something odd going on that nobody explains.
//
// The walkers keep to the pavements: round Avalon and its turning circle,
// round the four streets outside, a turn of the park, and somebody from the
// big place up and down its drive. Each stops to wave when whoever's playing
// comes close. After dark most of them have gone in.
//
// The cars go round the outside streets and in and out of Avalon, on the
// right, and stop for anybody in the road.
//
// The odd things are one at a time, a different one (or none) every ten
// minutes by the clock, so it's the same for everyone looking at the same
// moment and there's something to tell each other about: a saucer over the
// park with a cow, ducks crossing in a line, two people carrying a sofa
// nowhere in particular. Each can be walked up to and looked at
// (HouseWalkabout.swift).
//
// Everything's made once, when the town comes on screen (`start`), and from
// then on only the renderer's thread moves it, shows it or hides it
// (`step`): nothing here is added to or taken from the scene afterwards.

final class HouseBustle {
    /// Something odd going on.
    enum Scene: String, CaseIterable {
        case saucer, ducks, sofa, gnomes, bear, cat

        /// Where it is, to walk up to.
        var at: SIMD2<Float> {
            switch self {
            case .saucer: SIMD2(89, -49)
            case .ducks: SIMD2(40, HouseTown.avalon(40))
            case .sofa: SIMD2(24, HouseTown.avalon(24) + 3)
            case .gnomes: SIMD2(-12.5, 14)
            case .bear: SIMD2(86, -47.5)
            case .cat: SIMD2(-6.6, -2.6)
            }
        }

        /// What it's called on the button, and what's said of it.
        var label: String {
            switch self {
            case .saucer: "Look up"
            case .ducks: "Watch the ducks"
            case .sofa: "Ask about the sofa"
            case .gnomes: "Look at the gnomes"
            case .bear: "Look at the bear"
            case .cat: "Look at the fire engine"
            }
        }

        var said: (who: String, text: String) {
            switch self {
            case .saucer: ("Over the park", "A saucer, and a cow going up and down under it. The cow doesn't seem to mind. Nobody will believe you.")
            case .ducks: ("Ducks", "Seven of them, in a line, crossing Avalon. They've somewhere to be. The cars wait.")
            case .sofa: ("The sofa", "\u{201C}Don't ask us. We were told Avalon. Nobody said which house.\u{201D} They've been carrying it since Tuesday.")
            case .gnomes: ("Gnomes", "Eight of them, in a ring. They weren't here yesterday. They're all looking at you.")
            case .bear: ("On the bench", "A polar bear, sitting very still, enjoying the park. It nods. You nod.")
            case .cat: ("The fire engine", "The cat isn't stuck. The cat likes it up there. The fire engine was already here.")
            }
        }

        /// It's only there after dark.
        var night: Bool { self == .saucer }

        /// Which of them is going on at a moment, if any: a different one every ten minutes, and none
        /// about a time in four. (The same for everyone looking at the same moment.)
        static func on(at date: Date, lit: Bool) -> Scene? {
            let slot = Int(date.timeIntervalSince1970 / 600)
            var rng = MathRNG(seed: UInt64(truncatingIfNeeded: slot))
            let pick = rng.int(allCases.count + 2)
            guard pick < allCases.count else { return nil }
            let scene = allCases[pick]
            // (A saucer in broad daylight would be too much.)
            return scene.night && !lit ? .ducks : scene
        }
    }

    let node = SCNNode()
    private let lock = NSLock()
    private var started = false
    private var talkative = false
    private var held: Int?
    /// Who's out and where, as of the last moment.
    private var out: [(n: Int, at: SIMD2<Float>)] = []
    private var strollers: [Stroller] = []
    private var cars: [Car] = []
    private var scenes: [Scene: SCNNode] = [:]
    private var showing: Scene?
    private var lit = false
    private var clock: Float = 0
    // The parts of the odd things that move.
    private var cow: SCNNode?
    private var ducks: [SCNNode] = []
    private var carriers: [MathCharacter] = []
    private var sofa: SCNNode?
    private var gnomes: [SCNNode] = []
    private var bear: SCNNode?

    init() {
        node.name = "bustle"
    }

    // MARK: Ways to go

    /// A way through the town as a line of points, and how far along it each is.
    struct Way {
        let points: [SIMD2<Float>]
        let far: [Float]
        let closed: Bool

        init(_ points: [SIMD2<Float>], closed: Bool) {
            var line = points
            if closed, let first = points.first { line.append(first) }
            var far: [Float] = [0]
            for i in 1..<line.count { far.append(far[i - 1] + simd_distance(line[i], line[i - 1])) }
            (self.points, self.far, self.closed) = (line, far, closed)
        }

        var length: Float { far.last ?? 0 }

        /// Where somebody this far along it is, and which way they're heading.
        func at(_ s: Float) -> (p: SIMD2<Float>, heading: SIMD2<Float>) {
            guard points.count > 1, length > 0 else { return (points.first ?? .zero, SIMD2(0, 1)) }
            var d = s.truncatingRemainder(dividingBy: length)
            if d < 0 { d += length }
            var i = 1
            while i < far.count - 1, far[i] < d { i += 1 }
            let a = points[i - 1], b = points[i]
            let span = max(far[i] - far[i - 1], 0.0001)
            return (a + (b - a) * ((d - far[i - 1]) / span), simd_normalize(b - a))
        }
    }

    /// A line moved sideways: to its left as it goes (negative: to its right).
    private static func beside(_ line: [SIMD2<Float>], by offset: Float, closed: Bool) -> [SIMD2<Float>] {
        let n = line.count
        return (0..<n).map { i in
            let a = line[closed ? (i + n - 1) % n : max(i - 1, 0)], b = line[closed ? (i + 1) % n : min(i + 1, n - 1)]
            let along = simd_normalize(b - a)
            return line[i] + SIMD2(along.y, -along.x) * offset
        }
    }

    /// Part of a circle about the middle of the turning circle, from one angle round to another (0 east, a quarter turn south).
    private static func arc(_ radius: Float, from: Float, to: Float, steps: Int = 16) -> [SIMD2<Float>] {
        (0...steps).map { i in
            let a = from + (to - from) * Float(i) / Float(steps)
            return SIMD2(cos(a), sin(a)) * radius
        }
    }

    /// Avalon between the turning circle and Oak Knoll, west to east, a point every couple of metres.
    private static let avalon: [SIMD2<Float>] = stride(from: Float(10), through: 99, by: 2).map { SIMD2($0, HouseTown.avalon($0)) }
    private static let pavement: Float = HouseTown.roadWidth / 2 + HouseTown.walk / 2
    private static let lane: Float = 1.25

    /// Round Avalon on foot: out along its north pavement, back along its south, and round the turning circle.
    static let avalonRound: Way = {
        let north = beside(avalon, by: pavement, closed: false), south = beside(avalon, by: -pavement, closed: false)
        let round = arc(HouseTown.bulb + HouseTown.walk / 2, from: 0.55, to: 2 * .pi - 0.45)
        return Way(north + south.reversed() + round, closed: true)
    }()

    /// Round the streets outside, on the pavement nearer the houses: along Russell, up Kelsey, along Garber and
    /// down Oak Knoll Terrace to where it stops, then over Avalon and down Oak Knoll Path to Russell again.
    static let streetsRound: Way = {
        let inside = beside(HouseTown.streets, by: -pavement, closed: false)
        // (As they're drawn, the streets start with Russell out east of the town: on foot it's joined at the path's foot.)
        let x = HouseTown.east - pavement, foot = HouseTown.oakKnollPath[HouseTown.oakKnollPath.count - 1]
        let over: [SIMD2<Float>] = [SIMD2(x, HouseTown.avalon(x) - pavement), SIMD2(x, HouseTown.avalon(x) + pavement)]
        var way: [SIMD2<Float>] = [SIMD2(foot.x - 0.9, HouseTown.south - pavement)]
        way += inside.dropFirst(2).dropLast()
        way += over
        way += HouseTown.oakKnollPath
        return Way(way, closed: true)
    }()

    /// A turn of Monkey Island Park.
    static let parkRound: Way = Way((0..<20).map { i -> SIMD2<Float> in
        let a = Float(i) / 20 * 2 * .pi
        return SIMD2(87, -50) + SIMD2(cos(a), sin(a)) * 7.4
    }, closed: true)

    /// Down the big place's drive to Avalon and back up.
    static let driveWay: Way = {
        let down = Array(HouseTown.drive.map(\.at).reversed())
        return Way(down + down.reversed().dropFirst().dropLast(), closed: true)
    }()

    /// How far out along Russell, east of the town, a car turns round and comes back.
    static let turnsRound: Float = 120

    /// In along Russell from out of town, on the right: up Kelsey, along Garber, down Oak Knoll Terrace, into
    /// Avalon, round its turning circle and out again; then back the way it came on the other side of the
    /// road, and off east down Russell, where it turns round out of sight.
    static let carRound: Way = {
        let far = HouseTown.east + turnsRound, south = HouseTown.south
        let inbound = beside(HouseTown.streets, by: -lane, closed: false), outbound = Array(beside(HouseTown.streets, by: lane, closed: false).reversed())
        let west = beside(Array(avalon.reversed()), by: -lane, closed: false), east = beside(avalon, by: -lane, closed: false)
        let round = arc(4.6, from: -0.5, to: -2 * .pi + 0.75, steps: 20)
        let x = HouseTown.east - lane
        // Right into Avalon off the Terrace; and left out of it, back up the Terrace on the far side.
        let into: [SIMD2<Float>] = [SIMD2(x, -6.5), SIMD2(x - 1.8, -3.8)]
        let out: [SIMD2<Float>] = (0...6).map { i -> SIMD2<Float> in
            let a = Float.pi / 2 * (1 - Float(i) / 6)
            return SIMD2(HouseTown.east - 2.75, -3.8) + SIMD2(cos(a), sin(a)) * 4
        }
        // Round at the far end of Russell, from its south side to its north.
        let turn: [SIMD2<Float>] = (1..<8).map { i -> SIMD2<Float> in
            let a = Float.pi / 2 - Float.pi * Float(i) / 8
            return SIMD2(far, south) + SIMD2(cos(a), sin(a)) * lane
        }
        var way: [SIMD2<Float>] = [SIMD2(far, south - lane)]
        way += inbound.dropFirst().dropLast()
        way += into + west + round + east + out
        way += outbound.dropFirst().dropLast()
        way += [SIMD2(far, south + lane)] + turn
        return Way(way, closed: true)
    }()

    // MARK: Who's about

    private final class Stroller {
        /// Which of them it is, in the order they're set going: who they are (HouseChats.walkers).
        let n: Int
        let figure: MathCharacter
        let holder = SCNNode()
        let way: Way
        var s: Float
        let speed: Float
        /// They go the other way round.
        let back: Bool
        /// Still out after dark.
        let night: Bool
        /// A dog trotting along behind.
        var pet: SCNNode?
        var waving: Float = 0
        var rested: Float = 0
        var yaw: Float = 0

        init(n: Int, look: MathLook, height: Float, way: Way, at s: Float, speed: Float, back: Bool, night: Bool) {
            self.n = n
            figure = MathCharacter(look: look, height: height)
            (self.way, self.s, self.speed, self.back, self.night) = (way, s, speed, back, night)
            figure.play(speed > 2.5 ? "sprint" : "walk", speed: speed > 2.5 ? 1.0 : 1.15)
            HouseLook.physical(figure.node)
            figure.node.simdEulerAngles.y = .pi
            holder.addChildNode(figure.node)
        }
    }

    private final class Car {
        let holder = SCNNode()
        var s: Float
        var speed: Float = 0
        var yaw: Float = 0
        var at = SIMD2<Float>(0, 0)

        init(model: String, at s: Float) {
            self.s = s
            let body = HouseProps.kit(model, folder: "cars", scale: 1.35)
            HouseLook.physical(body)
            holder.addChildNode(body)
        }
    }

    private static let hairs = ["3a2a22", "8a5a34", "c0531f", "e0b25a", "20242c", "6b4a3a", "d9d2c0"]
    private static let skins = ["f6c9a8", "e8b48c", "c68a5e", "8d5a3a", "f3c6a2"]
    private static let tops = ["d6263a", "1f3a6b", "3f8a4a", "f5c542", "7a4aa8", "e07a2c", "2c9aa8", "f08ab0", "efe6d0"]
    private static let bottoms = ["20242c", "c9b48a", "2f3b55", "5a4635", "6b7078"]

    private static func someone(_ rng: inout MathRNG) -> MathLook {
        MathLook(head: MathLook.heads[rng.int(MathLook.heads.count)], body: MathLook.bodies[rng.int(MathLook.bodies.count)],
                 hair: hairs[rng.int(hairs.count)], skin: skins[rng.int(skins.count)], top: tops[rng.int(tops.count)],
                 bottom: bottoms[rng.int(bottoms.count)], shoes: "f2f2f2")
    }

    /// Bring the town to life: everyone made and set going. Once: asked again, it does nothing.
    func start() {
        lock.lock()
        let was = started
        lock.unlock()
        guard !was else { return }
        var rng = MathRNG(seed: 0xA7A1_0_BEE)
        var made: [Stroller] = []
        // (way, how many, how fast, whether after dark too)
        let rounds: [(Way, Int)] = [(Self.avalonRound, 3), (Self.streetsRound, 3), (Self.parkRound, 1), (Self.driveWay, 1)]
        for (n, round) in rounds.enumerated() {
            for i in 0..<round.1 {
                let jogger = n == 0 && i == 0, kid = n == 1 && i == 2
                let who = Stroller(n: made.count, look: Self.someone(&rng), height: kid ? 1.2 : 1.42 + rng.unit() * 0.12, way: round.0,
                                   at: round.0.length * (Float(i) + rng.unit() * 0.6) / Float(round.1),
                                   speed: jogger ? 3.1 : kid ? 1.7 : 1.15 + rng.unit() * 0.3, back: i % 2 == 1, night: i == 0 && n < 2)
                // One of them on Avalon has a dog along.
                if n == 0, i == 1 {
                    let dog = HouseProps.pet("animal-dog")
                    HouseLook.physical(dog)
                    who.holder.addChildNode(dog)
                    who.pet = dog
                }
                node.addChildNode(who.holder)
                made.append(who)
            }
        }
        var wheels: [Car] = []
        // (Three, a third of the way round from each other: it's a long way round and back.)
        for (i, model) in ["sedan", "taxi", "van"].enumerated() {
            let car = Car(model: model, at: Self.carRound.length * (Float(i) * 0.33 + 0.1))
            node.addChildNode(car.holder)
            wheels.append(car)
        }
        let odd = oddities()
        for (_, scene) in odd {
            scene.isHidden = true
            node.addChildNode(scene)
        }
        lock.lock()
        strollers = made
        cars = wheels
        scenes = odd
        started = true
        lock.unlock()
    }

    /// Which odd thing is going on (or none), and whether it's dark: said from the main thread, shown by the renderer's.
    func set(scene: Scene?, lit: Bool) {
        lock.lock()
        (showing, self.lit) = (scene, lit)
        lock.unlock()
    }

    /// Whether whoever's playing can stop the people out walking for a chat: set from the main thread.
    var chatty: Bool {
        get { lock.lock(); defer { lock.unlock() }; return talkative }
        set { lock.lock(); talkative = newValue; lock.unlock() }
    }

    /// Stop one of them for a chat, by their number (nil lets them go): they stand and face whoever's playing until let go.
    func hold(_ n: Int?) {
        lock.lock()
        held = n
        lock.unlock()
    }

    /// Who's out walking and can be spoken to just now, and where: kept up by the renderer's thread.
    var about: [(n: Int, at: SIMD2<Float>)] {
        lock.lock()
        defer { lock.unlock() }
        return talkative ? out : []
    }

    /// Where everybody out walking is, whether or not they can be spoken to: for somebody on wheels to hit.
    var afoot: [SIMD2<Float>] {
        lock.lock()
        defer { lock.unlock() }
        return out.map(\.at)
    }

    /// Where the cars are, as round things for somebody on foot to keep out of.
    var inTheRoad: [HouseGround.Post] {
        lock.lock()
        defer { lock.unlock() }
        return cars.map { HouseGround.Post(at: $0.at, radius: 1.25) }
    }

    /// For the tests: how many are out walking, how many cars, and where the cars are.
    var census: (walkers: Int, cars: [SIMD2<Float>]) {
        lock.lock()
        defer { lock.unlock() }
        return (strollers.count, cars.map(\.at))
    }

    // MARK: A moment of it

    /// A moment of the town's comings and goings. `player` is where whoever's playing is, if anyone is.
    func step(_ dt: Float, player: SIMD3<Float>?) {
        lock.lock()
        let (going, people, wheels, odd, on, dark, stopped) = (started, strollers, cars, scenes, showing, lit, held)
        lock.unlock()
        guard going else { return }
        clock += dt
        let near: SIMD2<Float>? = player.map { SIMD2($0.x, $0.z) }
        for who in people {
            let hidden = dark && !who.night
            if who.holder.isHidden != hidden { who.holder.isHidden = hidden }
            guard !hidden else { continue }
            who.figure.update(dt)
            var spot = who.way.at(who.s)
            who.rested += dt
            // Stopped for a chat: they stand, and keep facing whoever stopped them, for as long as it lasts.
            if who.n == stopped {
                if who.waving <= 0, who.figure.has("idle") { who.figure.play("idle") }
                who.waving = max(who.waving, 0.25)
                who.rested = 0
            }
            // Somebody's come close: they stop, turn and wave. (Not again for a while: they've places to be.)
            if who.waving <= 0, who.rested > 14, let near, simd_distance(near, spot.p) < 2.4 {
                who.waving = 2.6
                who.rested = 0
                if who.figure.has("emote-yes") { who.figure.play("emote-yes", restart: true) }
            }
            if who.waving > 0 {
                who.waving -= dt
                if let near {
                    let to: SIMD2<Float> = near - spot.p
                    if simd_length(to) > 0.05 { who.yaw = Self.turned(who.yaw, toward: atan2(to.x, to.y), by: dt * 8) }
                }
                if who.waving <= 0 { who.figure.play(who.speed > 2.5 ? "sprint" : "walk", speed: who.speed > 2.5 ? 1.0 : 1.15) }
            } else {
                who.s += (who.back ? -1 : 1) * who.speed * dt
                spot = who.way.at(who.s)
                let heading: SIMD2<Float> = who.back ? -spot.heading : spot.heading
                who.yaw = Self.turned(who.yaw, toward: atan2(heading.x, heading.y), by: dt * 6)
            }
            who.holder.simdPosition = SIMD3(spot.p.x, HouseTown.height(at: spot.p) ?? 0, spot.p.y)
            who.figure.node.simdEulerAngles.y = .pi + who.yaw
            if let dog = who.pet {
                // A pace or two behind, on a lead that isn't there.
                let behind = SIMD2(-sin(who.yaw), -cos(who.yaw)) * Float(1.1)
                dog.simdPosition = SIMD3(behind.x + 0.35, abs(sin(clock * 9)) * 0.03, behind.y)
                dog.simdEulerAngles.y = who.yaw
            }
        }
        // Who's out, and where, for whoever's playing to stop for a chat.
        let seen = people.filter { !$0.holder.isHidden }.map { (n: $0.n, at: SIMD2($0.holder.simdPosition.x, $0.holder.simdPosition.z)) }
        lock.lock()
        out = seen
        lock.unlock()
        // The ducks are in the road while they're crossing: the cars wait for them.
        var inTheWay: [SIMD2<Float>] = []
        if let near { inTheWay.append(near) }
        // So is anyone out walking, while they cross Avalon from the Terrace to the path.
        for who in people where !who.holder.isHidden {
            let p = SIMD2(who.holder.simdPosition.x, who.holder.simdPosition.z)
            if p.x > HouseTown.east - 6, abs(p.y - HouseTown.avalon(min(p.x, HouseTown.east))) < HouseTown.roadWidth / 2 { inTheWay.append(p) }
        }
        if on == .ducks {
            let road = HouseTown.avalon(Scene.ducks.at.x)
            for duck in ducks where abs(duck.simdPosition.z - road) < 2.8 { inTheWay.append(SIMD2(duck.simdPosition.x, duck.simdPosition.z)) }
        }
        for car in wheels {
            let spot = Self.carRound.at(car.s)
            // Anybody in the road ahead and it stops, and waits.
            let blocked = inTheWay.contains { p in
                let to: SIMD2<Float> = p - spot.p
                let ahead = simd_dot(to, spot.heading), aside = abs(to.x * spot.heading.y - to.y * spot.heading.x)
                return ahead > -0.5 && ahead < 7 && aside < 2.1
            }
            let want: Float = blocked ? 0 : 6.5
            car.speed += (want - car.speed) * (1 - exp(-dt * (blocked ? 6 : 1.4)))
            car.s += car.speed * dt
            let now = Self.carRound.at(car.s)
            car.at = now.p
            car.yaw = Self.turned(car.yaw, toward: atan2(now.heading.x, now.heading.y), by: dt * 5)
            car.holder.simdPosition = SIMD3(now.p.x, 0, now.p.y)
            car.holder.simdEulerAngles.y = car.yaw
        }
        for (scene, holder) in odd {
            let hidden = scene != on
            if holder.isHidden != hidden { holder.isHidden = hidden }
        }
        guard let on else { return }
        switch on {
        case .saucer:
            // The cow goes up, thinks about it, and comes down again.
            cow?.simdPosition.y = 1.3 + 1.1 * sin(clock * 0.7)
            cow?.simdEulerAngles.y = clock * 0.6
        case .ducks:
            // In a line across Avalon and back, each a little behind the one in front.
            let middle = Scene.ducks.at
            for (i, duck) in ducks.enumerated() {
                let t = clock * 0.55 - Float(i) * 0.75
                let across = sin(t * 0.35) * 4.3
                duck.simdPosition = SIMD3(middle.x + Float(i % 2) * 0.12, abs(sin(t * 4)) * 0.04, middle.y + across)
                duck.simdEulerAngles.y = cos(t * 0.35) > 0 ? 0 : .pi
            }
        case .sofa:
            // Up the pavement and back, very slowly, forever.
            let along = sin(clock * 0.09) * 9
            let x = Scene.sofa.at.x + along, facing: Float = cos(clock * 0.09) > 0 ? .pi / 2 : -.pi / 2
            let z = HouseTown.avalon(x) + Self.pavement
            sofa?.simdPosition = SIMD3(x, 0.55 + abs(sin(clock * 5)) * 0.03, z)
            for (i, who) in carriers.enumerated() {
                who.update(dt)
                who.node.simdPosition = SIMD3(x + (i == 0 ? -1.25 : 1.25), 0, z)
                who.node.simdEulerAngles.y = .pi + facing
            }
        case .gnomes:
            // Whichever way they were facing, they're facing whoever's looking now.
            guard let near else { break }
            for gnome in gnomes {
                let to: SIMD2<Float> = near - SIMD2(gnome.simdWorldPosition.x, gnome.simdWorldPosition.z)
                gnome.simdEulerAngles.y = Self.turned(gnome.simdEulerAngles.y, toward: atan2(to.x, to.y), by: dt * 1.2)
            }
        case .bear:
            bear?.simdEulerAngles.y = .pi / 4 + sin(clock * 0.4) * 0.5
        case .cat:
            break
        }
    }

    private static func turned(_ from: Float, toward: Float, by: Float) -> Float {
        var d = (toward - from).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return from + d * min(1, by)
    }

    // MARK: The odd things

    /// Every odd thing, built and standing where it happens.
    private func oddities() -> [Scene: SCNNode] {
        var out: [Scene: SCNNode] = [:]
        func holder(_ scene: Scene) -> SCNNode {
            let n = SCNNode()
            n.name = "odd:\(scene.rawValue)"
            out[scene] = n
            return n
        }
        func lit(_ node: SCNNode) -> SCNNode {
            HouseLook.physical(node)
            return node
        }

        // A saucer over the park, with a beam under it and a cow in the beam.
        let saucer = holder(.saucer)
        let at = Scene.saucer.at
        let craft = HouseProps.lawn("saucer")
        craft.simdScale = SIMD3(repeating: 2.2)
        craft.simdPosition = SIMD3(at.x, 5.2, at.y)
        saucer.addChildNode(lit(craft))
        let beam = SCNNode(geometry: SCNCone(topRadius: 0.5, bottomRadius: 1.7, height: 5.2))
        let glow = SCNMaterial()
        glow.lightingModel = .constant
        glow.diffuse.contents = HouseLook.color("b9ffd9")
        glow.transparency = 0.22
        glow.writesToDepthBuffer = false
        glow.isDoubleSided = true
        beam.geometry?.materials = [glow]
        beam.simdPosition = SIMD3(at.x, 2.6, at.y)
        beam.castsShadow = false
        saucer.addChildNode(beam)
        let beast = lit(HouseProps.pet("animal-cow"))
        beast.simdScale = SIMD3(repeating: 1.6)
        beast.simdPosition = SIMD3(at.x, 1.3, at.y)
        saucer.addChildNode(beast)
        cow = beast

        // Seven ducks, in a line.
        let crossing = holder(.ducks)
        for _ in 0..<7 {
            let duck = lit(HouseProps.made("duck"))
            duck.simdScale = SIMD3(repeating: 0.6)
            crossing.addChildNode(duck)
            ducks.append(duck)
        }

        // Two people and a sofa.
        let moving = holder(.sofa)
        let seat = lit(HouseProps.kit("loungeSofa"))
        seat.simdEulerAngles.y = .pi
        moving.addChildNode(seat)
        sofa = seat
        var rng = MathRNG(seed: 0x50FA)
        for _ in 0..<2 {
            let who = MathCharacter(look: Self.someone(&rng), height: 1.45)
            who.play(who.has("holding-both") ? "holding-both" : "walk")
            HouseLook.physical(who.node)
            moving.addChildNode(who.node)
            carriers.append(who)
        }

        // Eight gnomes in a ring.
        let ring = holder(.gnomes)
        let middle = Scene.gnomes.at
        for i in 0..<8 {
            let a = Float(i) / 8 * 2 * .pi
            let gnome = lit(HouseProps.made("gnome"))
            gnome.simdScale = SIMD3(repeating: 1.5)
            gnome.simdPosition = SIMD3(middle.x + cos(a) * 1.5, 0, middle.y + sin(a) * 1.5)
            ring.addChildNode(gnome)
            gnomes.append(gnome)
        }

        // A polar bear, on the park's bench.
        let bench = holder(.bear)
        let big = lit(HouseProps.pet("animal-polar"))
        big.simdScale = SIMD3(repeating: 2.4)
        big.simdPosition = SIMD3(Scene.bear.at.x + 0.3, 0.42, Scene.bear.at.y + 0.3)
        bench.addChildNode(big)
        bear = big

        // A fire engine on the turning circle, and a cat on top of it.
        let engine = holder(.cat)
        let truck = lit(HouseProps.kit("firetruck", folder: "cars", scale: 1.35))
        let stand = Scene.cat.at
        truck.simdPosition = SIMD3(stand.x, 0, stand.y)
        truck.simdEulerAngles.y = 0.5
        engine.addChildNode(truck)
        let cat = lit(HouseStreetProps.cat())
        cat.simdPosition = SIMD3(stand.x, HouseProps.size("firetruck", folder: "cars", scale: 1.35).y, stand.y)
        cat.simdEulerAngles.y = 0.9
        engine.addChildNode(cat)
        return out
    }
}
