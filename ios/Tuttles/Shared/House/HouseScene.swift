import SceneKit

// The neighbourhood (HouseTown.swift), in 3D, seen in perspective from a
// camera that goes round it. Each house is built from where its owner has
// put its rooms (HouseLayout.swift, HouseBuilt.swift).
//
// The camera's never locked: the town can be dragged about, pinched closer
// or further and turned from anywhere, and how close it is says what's
// shown. From far off the houses are shut, with their roofs on. Close to
// one, it opens on a floor: whichever walls would be in the way come down to
// a stub (the outside ones on the camera's side, and those between rooms),
// with the doors left standing. Closer still, the room in the middle of the
// screen is the one you're in, and it keeps the walls at its back. A floor
// picked is the one shown; those under it are shut with a lid on, and those
// over it are gone. A tap on a house or a room only flies there.
//
// A room's spots have markers only while the card for changing them is up,
// and then the camera's round where its furniture faces. A room being put
// somewhere is held: it shows where it would stand, green where it can and
// red where it can't, and goes with a finger. Only a card over the bottom of
// the screen, or a room in hand, holds what's in focus while the town's
// moved.
//
// A house's outside is its own to choose (HouseCatalog.outside), and the
// town keeps the time of day (HouseSky.swift): at night the lamps in the
// open house are on, and the windows of a shut one are lit.

/// One house to show: whose, and how it stands.
struct HouseShown: Equatable {
    let kid: String
    let name: String
    let mine: Bool
    var state: HouseState
    var look: MathLook
    /// Someone else who lives there too (Mom & Dad's has two).
    var partner: MathLook? = nil
    /// What whoever lives there is called, `look`'s first: nobody named, and it's the house's own name.
    var people: [String] = []

    /// The names of whoever lives there, in the order of `look` and `partner`.
    var dwellers: [String] {
        if !people.isEmpty { return people }
        return [name.split(separator: " ").first.map(String.init) ?? name]
    }
}

final class HouseStage: NSObject, SCNSceneRendererDelegate {
    enum Focus: Equatable {
        case street
        case house(String)
        case room(String, String)
    }

    enum Hit: Equatable {
        case house(String)
        case room(String, String)
        case spot(String, String, String)
        /// A thing in the room that's in focus: whose house, the room and the spot.
        case thing(String, String, String)
        /// One of the family, by name.
        case person(String)
    }

    /// A room in hand, being put somewhere: where it would stand, and why it can't, if it can't.
    struct Held: Equatable {
        var room: String
        var plot: HousePlot
        /// One being bought, not one of theirs being moved.
        var new: Bool
        var trouble: String?
        /// It can go there, but would be better otherwise: its door would be behind something.
        var advice: String? = nil
    }

    let scene = SCNScene()
    let cameraNode = SCNNode()
    /// The town they stand in (HouseTown.swift): its streets, the neighbours, the trees.
    private let land = HouseTown.land()
    /// Everyone's houses, and Mom & Dad's (HouseTown.parents), which is always there.
    private var houses: [HouseShown] = []
    private var lots: [String: HouseTown.Lot] = [:]
    private var built: [String: HouseBuilt] = [:]
    /// Whoever's at home in each, for the renderer's thread to keep moving.
    private var actors: [MathCharacter] = []
    private let lock = NSLock()
    /// The family, each about in their own house when it's open (HouseLife.swift).
    let life = HouseLife()
    /// Everyone else: people out walking, the odd car, and the odd thing going on (HouseBustle.swift).
    let bustle = HouseBustle()
    /// And who lives out at the Huzz House, on the bay (HuzzCast.swift).
    let huzz = HuzzCast()
    /// And the Order's hoods, about the big place and in its hall (CultCast.swift).
    let cult = CultCast()
    /// The floor of the open house that's shown, for the renderer's thread.
    private var lifeFloor: Int?

    /// A card's up over the bottom of the screen, for a spot of the room in focus (or the outside of a house).
    private(set) var lifted = false
    /// What the camera's on: nothing in particular, a house (open), or a room of one.
    private(set) var focus = Focus.street
    /// Told when what's in focus changes, or the floor, or whether the whole town's in view.
    var changed: (() -> Void)?
    /// Waiting for a tap on the room to move: the house stays as it is meanwhile.
    var picking = false
    /// Their own house can be changed (it can't when it's the parents looking).
    private(set) var decorating = false
    /// The spot the card's for ("den.desk"): its marker stands out.
    private(set) var chosen: String?
    /// The house whose outside the card's up for: it stays shut, though the camera's on it.
    private(set) var shut: String?
    /// The time of day over the town.
    private(set) var sky = HouseSky.noon
    /// The floor picked in the open house (nil: the ground floor).
    private(set) var floor: Int?
    /// Pulled right back, to the whole neighbourhood.
    private(set) var wide = false
    private(set) var held: Held?
    private let ghost = SCNNode()
    /// The house and room with markers on its spots.
    private var marked: (kid: String, room: String)?

    /// Where the camera looks, from which way round (0 from the south, a quarter turn from the east) and how far off.
    struct Eye: Equatable {
        var target: SIMD3<Float>
        var yaw: Float
        var distance: Float
    }

    private var eye = Eye(target: .zero, yaw: HouseStage.corner, distance: 200)
    private var goal = Eye(target: .zero, yaw: HouseStage.corner, distance: 200)
    /// How the family's end of the street is framed, before anyone moves it.
    private var home = Eye(target: .zero, yaw: HouseStage.corner, distance: 200)
    /// The camera's been moved from how the street's first shown: dragged, pinched, turned or flown.
    private(set) var moved = false
    /// Where the camera was before the card came up.
    private var beforeLift: Eye?
    private var vantage = HouseVantage(x: 1, z: 1)
    private var aspect: Float = 0.46
    private var last: TimeInterval = 0
    private let sun = SCNNode()
    /// What things were last worked out for on the renderer's thread, so it's only done again when they change.
    private var sent: HouseVantage?

    // Walking about (HouseWalk.swift). Whoever's playing has a figure in the town; the rest are
    // for the renderer's thread, under the lock.
    /// Their figure. Nil until `setPlayer`: the parents looking in have none, nor the tests.
    private(set) var walker: HouseWalker?
    /// The house that's theirs to come home to, and what they're called there.
    private var playerHome: String?
    private var playerName: String?
    /// The camera's going with them. A drag lets go of it; any step takes it back.
    private(set) var following = false
    private var steer = SIMD2<Float>(0, 0)
    /// Whether it's the keys that steer, which drive what's ridden as a car's driven.
    private var driving = false
    private var running = false
    private var ground = HouseGround()
    /// The houses as they stand, for the renderer's thread to ask what's underfoot.
    private var standing: [(kid: String, built: HouseBuilt)] = []
    /// What can be used: what the houses have of their own (stairs, things to sit on), and what whoever's
    /// running the walkabout adds (HouseWalkabout.swift).
    private var fixtures: [String: [HouseTarget]] = [:]
    private var extras: [HouseTarget] = []
    private var targets: [HouseTarget] = []
    /// The one in reach.
    private var reached: HouseTarget?
    /// Told (on the main thread) when what's in reach changes.
    var inReach: ((HouseTarget?) -> Void)?
    /// Where they were when the houses were last asked to show themselves for it.
    private var settledAt = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
    /// The house that's open and the floor shown, for the renderer's thread.
    private var openNow: String?
    /// Whoever else is about, playing somewhere else (HousePresence.swift), by who they are.
    private var visitors: [String: HouseWalker] = [:]
    /// Who lives where and is out: not shown on their step or pottering indoors.
    private var outNames: Set<String> = []
    /// Where the pets live: "Charlie" and "Pippy" to the house each is at.
    private var petHomes: [String: String] = [:]
    /// How far off the camera goes with them from: far enough to see where they're going. (It was 25, which took
    /// in ten metres across; Andrew, 2026-11-30: "the default zoom level when I start walking around feels too close".
    /// Then 44, nineteen metres across; Andrew, 2026-12-03: "still too zoomed in". At 62 it's twenty-six.)
    static let strolling: Float = 62
    /// And from further still on a scooter or an eBike (HouseRides.swift), to see what's coming.
    static let cruising: Float = 78

    // On wheels (HouseRides.swift). Getting on and off is asked for from the main thread and done by the renderer's,
    // with the walking.
    private enum RideOrder {
        case on(HouseRide.Kind, SCNNode)
        case off
    }
    private var rideOrder: RideOrder?
    /// What they're on, as far as anyone's asked: it's so from the moment it's asked for.
    private var ridingNow: HouseRide.Kind?
    /// How far off the camera was before they got on, to go back to.
    private var beforeRide: Float?
    /// The camera's shaken by a wreck, this much, for a moment.
    private var shake: Float = 0
    private var shaken: Float = 0
    /// Who's standing about the town that the walkabout put there (the neighbours): somebody on wheels can hit them.
    private var bystanders: [SIMD2<Float>] = []
    /// Told (on the main thread) when whoever's playing has wrecked what they were riding, and into what.
    var wrecked: ((HouseRide.Kind, HouseRide.Cause) -> Void)?
    /// For the renderer's thread: the motor's being heard, they were in the water, and how many footfalls there've been.
    private var humming = false
    private var wasWet = false
    private var footfalls = 0

    /// How many dots across the sun's shadow map is.
    private static let shadowMap: Float = 2048

    /// The corner the town's first seen from: the south-east, a little round to the south.
    static let corner: Float = 0.68
    /// How far up the camera looks down from.
    private let elevation: Float = 0.66
    /// How much the camera takes in across the screen, in degrees.
    private let fov: Float = 24
    /// A house opens when the camera's this close and on it, and shuts when it's this far.
    private let opens: Float = 64, closes: Float = 74
    /// The room in the middle of the screen is the one you're in when the camera's this close, until it's this far.
    private let near: Float = 26, far: Float = 31
    static let closest: Float = 9

    override init() {
        super.init()
        land.name = "land"
        HouseLook.physical(land)
        // The town's colours were chosen for a flatter light than this: under it they're taken down a little.
        var seen: Set<ObjectIdentifier> = []
        land.enumerateHierarchy { n, _ in
            for m in n.geometry?.materials ?? [] where seen.insert(ObjectIdentifier(m)).inserted { m.multiply.contents = PlatformColor(white: 0.78, alpha: 1) }
        }
        scene.rootNode.addChildNode(land)
        scene.rootNode.addChildNode(ghost)
        let c = SCNCamera()
        c.projectionDirection = .horizontal
        c.fieldOfView = CGFloat(fov)
        c.zNear = 1; c.zFar = 1800
        c.wantsHDR = true
        c.wantsExposureAdaptation = false
        c.exposureOffset = -0.75
        c.screenSpaceAmbientOcclusionIntensity = 1.8
        c.screenSpaceAmbientOcclusionRadius = 0.45
        c.screenSpaceAmbientOcclusionBias = 0.03
        c.screenSpaceAmbientOcclusionDepthThreshold = 0.25
        c.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        c.bloomIntensity = 0.25
        c.bloomThreshold = 0.95
        cameraNode.camera = c
        scene.rootNode.addChildNode(cameraNode)
        light()
        ground.posts = HouseTown.ground.posts
        ground.boxes = HouseTown.ground.boxes
        ground.dirt = HouseProjects.ground(built: []).dirt
        scene.rootNode.addChildNode(bustle.node)
        scene.rootNode.addChildNode(huzz.node)
        scene.rootNode.addChildNode(cult.node)
        // (Nothing's built until there's a street to show: `show`.)
        frame()
    }

    // MARK: Light

    private func light() {
        if sun.light == nil {
            // The sky, to be lit by and to shine in things.
            let size = CGSize(width: 256, height: 128)
            let above = PlatformImage.painted(size, scale: 2) { cg in
                let stops: [(String, CGFloat)] = [("6fa3e6", 0), ("a9c9f0", 0.25), ("e8eef5", 0.48), ("8f9a86", 0.55), ("5f6b52", 1)]
                let colors = stops.map { HouseLook.color($0.0).cgColor } as CFArray
                let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops.map(\.1))!
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            scene.lightingEnvironment.contents = above
            let l = SCNLight()
            l.type = .directional
            l.castsShadow = true
            l.shadowMode = .forward
            l.shadowMapSize = CGSize(width: CGFloat(Self.shadowMap), height: CGFloat(Self.shadowMap))
            l.shadowSampleCount = 16
            l.shadowRadius = 3
            // One shadow map, laid over what the camera's on and kept still against the ground (`place`). Left to
            // fit itself to the view in four parts, as it was, a tree's shadow came and went as whoever was walking
            // moved: each step moved the parts, and a small shadow on the edge of two fell out of both.
            l.automaticallyAdjustsShadowProjection = false
            l.shadowCascadeCount = 1
            l.shadowBias = 1
            sun.light = l
            scene.rootNode.addChildNode(sun)
        }
        // Bright in the day; at night a little moonlight, and the sky hardly lighting anything.
        let day = CGFloat(sky.day)
        sun.light?.color = sky.sun.color
        sun.light?.intensity = 520 + 2080 * day
        sun.light?.shadowColor = PlatformColor(white: 0, alpha: 0.5 + 0.25 * day)
        // (Never so dark a room can't be seen.)
        scene.lightingEnvironment.intensity = 0.36 + 0.39 * day
        tidy()
    }

    func setSky(_ sky: HouseSky) {
        guard sky != self.sky else { return }
        let was = self.sky
        self.sky = sky
        light()
        // The lamps go on and off, and what's through a window changes.
        if was.lit != sky.lit || was.outlook != sky.outlook { rebuild() }
    }

    /// What's behind everything: the sky, or earth when it's a basement that's open.
    private func tidy() {
        let under = opened.flatMap { built[$0]?.showing }.map { $0 < 0 } ?? false
        land.isHidden = under
        propHolder.isHidden = under
        bustle.node.isHidden = under
        huzz.node.isHidden = under
        cult.node.isHidden = under
        // (Nothing else is down there: no street, and nobody else's house.)
        for (kid, b) in built { b.node.isHidden = under && kid != opened }
        scene.background.contents = under ? HouseLook.color("3b2f26") : sky.picture
    }

    // MARK: The houses

    /// The way of showing the street that's under way: a later one stops an earlier one's houses from arriving.
    private var showing = 0

    /// Everyone's houses, as they stand now. Mom & Dad's is added to them.
    /// Only what's changed since they were last shown is built again. `staged`
    /// (as the screen asks for; not the tests), their own house is built at
    /// once and the others one at a time over the next moments, so the street's
    /// there without waiting for all of it.
    func show(_ houses: [HouseShown], staged: Bool = false) {
        // (Mom & Dad's as it's given, with their own looks; or as it comes.)
        let next = houses.filter { $0.kid != HouseTown.parentsID } + [houses.first { $0.kid == HouseTown.parentsID } ?? HouseTown.parents]
        let nextLots = HouseTown.lots(for: next.map { ($0.kid, $0.name) })
        let was = Dictionary(uniqueKeysWithValues: self.houses.map { ($0.kid, $0) })
        // Whoever's gone, or is on another lot now, comes down.
        for kid in Array(built.keys) where !next.contains(where: { $0.kid == kid }) || nextLots[kid] != lots[kid] {
            built[kid]?.node.removeFromParentNode()
            built[kid] = nil
            fixtures[kid] = nil
            lock.lock()
            ground.houses[kid] = nil
            ground.bounds[kid] = nil
            standing = built.map { ($0.key, $0.value) }
            lock.unlock()
        }
        // Their own first, Mom & Dad's (the biggest) last.
        let changed = next.filter { built[$0.kid] == nil || was[$0.kid] != $0 }
            .sorted { ($0.mine ? 0 : $0.kid == HouseTown.parentsID ? 2 : 1) < ($1.mine ? 0 : $1.kid == HouseTown.parentsID ? 2 : 1) }
        self.houses = next
        lots = nextLots
        showing += 1
        let run = showing
        // The family, and where each lives: each kid in their own house, Mom
        // and Dad in theirs, and the pets with whoever's phone it is (or at
        // Mom & Dad's, with a parent looking).
        let parents = HouseTown.parentsID
        var family: [(who: HouseLife.Who, home: String)] = []
        for house in next {
            let grown = house.kid == parents
            for (i, look) in ([house.look] + (house.partner.map { [$0] } ?? [])).enumerated() {
                let name = house.dwellers.indices.contains(i) ? house.dwellers[i] : house.name
                family.append((.person(look, name: name, height: grown ? (i == 0 ? 1.5 : 1.45) : 1.25), house.kid))
            }
        }
        // The pets live with whoever last gave each a treat (HouseTownLog.swift): at Mom & Dad's, until anyone has.
        for (pet, who) in [("Charlie", HouseLife.Who.dog(name: "Charlie")), ("Pippy", HouseLife.Who.cat(name: "Pippy"))] {
            let home = petHomes[pet].flatMap { key in next.contains { $0.kid == key } ? key : nil } ?? parents
            family.append((who, home))
        }
        frame()
        guard staged else {
            life.gather(family)
            for house in changed { rebuild(house.kid) }
            present(animated: false)
            return
        }
        var later: [() -> Void] = [{ [weak self] in self?.life.gather(family) }]
        for (n, house) in changed.enumerated() {
            if n == 0, house.mine { rebuild(house.kid) } else { later.append { [weak self] in self?.rebuild(house.kid) } }
        }
        present(animated: false)
        func step() {
            guard run == showing, !later.isEmpty else { return }
            later.removeFirst()()
            present(animated: false)
            DispatchQueue.main.async(execute: step)
        }
        DispatchQueue.main.async(execute: step)
    }

    /// The family's end of the street: every house that's somebody's, all in
    /// view. Worked out from where their rooms are, not from the houses as
    /// built, so it's the same before they've all arrived.
    private func frame() {
        var lo = SIMD2<Float>(repeating: .greatestFiniteMagnitude), hi = -lo
        for house in houses {
            guard let lot = lots[house.kid] else { continue }
            let reach = HouseBuilt.reach(of: house.state.layout)
            let middle = SIMD2(lot.x, lot.z) + (reach.lo + reach.hi) / 2, radius = simd_length(reach.hi - reach.lo) / 2
            lo = simd_min(lo, middle - SIMD2(repeating: radius))
            hi = simd_max(hi, middle + SIMD2(repeating: radius))
        }
        guard lo.x <= hi.x else { return }
        home = Eye(target: SIMD3((lo.x + hi.x) / 2, 0.8, (lo.y + hi.y) / 2), yaw: Self.corner, distance: fit(simd_length(hi - lo) / 2))
        // Until somebody's moved it, that's what's looked at.
        if !moved {
            lock.lock(); eye = home; goal = home; lock.unlock()
        }
    }

    /// How far off the camera has to be to take in this much, either way from what it looks at.
    /// (With some to spare: what's nearer the camera takes up more of the screen.)
    private func fit(_ radius: Float) -> Float { radius / tan(fov * .pi / 360) * 1.22 }

    /// Build every house again, as they now stand.
    private func rebuild() {
        for b in built.values { b.node.removeFromParentNode() }
        built = [:]
        for house in houses { rebuild(house.kid) }
    }

    private func rebuild(_ kid: String) {
        guard let house = houses.first(where: { $0.kid == kid }), let lot = lots[kid] else { return }
        built[kid]?.node.removeFromParentNode()
        var marks: HouseBuilt.Marked?
        if let marked, marked.kid == kid, house.mine, decorating, lifted { marks = HouseBuilt.Marked(room: marked.room, chosen: chosen) }
        let made = HouseBuilt(house, on: lot, sky: sky, marked: marks)
        built[kid] = made
        scene.rootNode.addChildNode(made.node)
        made.setOut(outNames)
        // What's in the way of anyone walking there, and what there is to use.
        let storeys = HouseGround.storeys(of: made)
        let reach = HouseBuilt.reach(of: made.all)
        let box = HouseGround.Box(lo: SIMD2(lot.x, lot.z) + reach.lo - SIMD2(repeating: 1), hi: SIMD2(lot.x, lot.z) + reach.hi + SIMD2(repeating: 1))
        fixtures[kid] = Self.fixtures(of: made)
        lock.lock()
        actors = built.values.flatMap(\.people)
        ground.houses[kid] = storeys
        ground.bounds[kid] = box
        standing = built.map { ($0.key, $0.value) }
        lock.unlock()
        retarget()
        if let walker, kid == playerHome, !arrived { goHome(following: false) }
        // Built again with them upstairs in it, and no floor under them any more: out to their own step.
        if let walker, arrived, walker.house == kid, walker.floor != 0,
           storeys[walker.floor]?.floored.contains(HouseCell(x: Int(walker.at.x.rounded(.down)), z: Int(walker.at.z.rounded(.down)))) != true {
            goHome(following: following)
        }
    }

    func state(of kid: String) -> HouseState? { houses.first { $0.kid == kid }?.state }

    /// The lot a house is on.
    func lot(of kid: String) -> HouseTown.Lot? { lots[kid] }

    /// One house has changed (something tried in a spot, or bought): build
    /// it again. `popping` is the spot whose thing has just arrived.
    func update(_ house: HouseShown, popping: String? = nil, fading: Bool = true) {
        guard let at = houses.firstIndex(where: { $0.kid == house.kid }) else { return }
        houses[at] = house
        rebuild(house.kid)
        present(animated: false)
        if let popping, let thing = built[house.kid]?.node.childNode(withName: "thing:\(popping)", recursively: true) {
            let was = thing.simdScale
            thing.simdScale = was * 0.82
            let grow = SCNAction.customAction(duration: 0.26) { node, t in
                let k = Float(t / 0.26)
                node.simdScale = was * (0.82 + 0.18 * (1 - pow(1 - k, 3)) + 0.08 * sin(k * .pi))
            }
            thing.runAction(.sequence([grow, .run { $0.simdScale = was }]))
        }
    }

    func setDecorating(_ on: Bool) { decorating = on }

    func setAspect(_ aspect: Float) { self.aspect = max(0.2, aspect) }

    // MARK: What's shown

    /// The house that's open, if one is.
    private var opened: String? {
        switch focus {
        case .street: return nil
        case .house(let kid), .room(let kid, _): return kid == shut ? nil : kid
        }
    }

    /// The floor in view in a house that's open: the one picked, or the ground; or a held room's, wherever that is.
    private func level(_ b: HouseBuilt) -> Int {
        if let held, b.shown.mine { return held.plot.floor }
        let want = floor ?? 0
        return b.floors.contains(want) ? want : 0
    }

    /// Show every house as it should be for what's in focus and where it's seen from.
    private func present(animated: Bool) {
        let open = opened
        for (kid, b) in built {
            var room: String?
            // (Nothing's looked into while a room's in hand: every room shows the same.)
            if case .room(let k, let id) = focus, k == kid, held == nil { room = id }
            b.present(floor: kid == open ? level(b) : nil, view: vantage, focus: room, animated: animated)
        }
        let home = open.flatMap { built[$0] }
        life.move(into: home)
        lock.lock(); lifeFloor = home?.showing; openNow = open; lock.unlock()
        // (Which of the Huzz House's walls are in the way goes by where it's seen from, too.)
        if huzzOpen { showHuzz(animated: animated) }
        if cultOpen || courtOpen { showCult(animated: animated) }
        tidy()
    }

    /// Work out what's in focus from where the camera's going: the house
    /// it's on and close to, and the room in the middle of the screen. Not
    /// while a card or a room in hand holds things as they are.
    private func settle() {
        lock.lock(); let e = goal; let walking = following; lock.unlock()
        let was = focus
        // (Walking, the camera's further off than a room's looked into from: the room they're in is still the one in focus.)
        let near = walking ? max(self.near, Self.cruising + 2) : self.near, far = walking ? max(self.far, Self.cruising + 7) : self.far
        // (And further off than a house opens from, looked at from above: it opens for whoever walks up to it all the same.)
        let opens = walking ? max(self.opens, Self.cruising + 10) : self.opens, closes = walking ? max(self.closes, Self.cruising + 20) : self.closes
        if !lifted && held == nil && !picking {
            let at = SIMD2(e.target.x, e.target.z)
            let current = opened
            var best: (kid: String, gap: Float)?
            for (kid, b) in built {
                let gap = simd_length(at - SIMD2(b.middle.x, b.middle.z)) - b.radius
                let mine = kid == current
                guard e.distance <= (mine ? closes : opens), gap <= (mine ? 9 : 4) else { continue }
                if best == nil || gap < best!.gap { best = (kid, gap) }
            }
            if let best, let b = built[best.kid] {
                var inRoom = false
                if case .room(best.kid, _) = was { inRoom = true }
                if best.kid != current { floor = nil }
                // (A big thing is still what's looked at from further off: the ball field doesn't fit on the screen from as near as a bathroom does.)
                if let room = b.room(under: at, floor: level(b)), let p = b.all[room],
                   e.distance <= max(inRoom ? far : near, Float(max(HouseLayout.size(room, p).width, HouseLayout.size(room, p).depth)) * 3.3 + (inRoom ? 5 : 1)) {
                    focus = .room(best.kid, room)
                } else { focus = .house(best.kid) }
            } else {
                focus = .street
                floor = nil
            }
        }
        present(animated: true)
        sun.light?.maximumShadowDistance = CGFloat(e.distance) * 2.4 + 80
        if focus != was { changed?() }
    }

    // MARK: The camera

    private func place(_ e: Eye) {
        let back = SIMD3(sin(e.yaw) * cos(elevation), sin(elevation), cos(e.yaw) * cos(elevation))
        cameraNode.simdPosition = e.target + back * e.distance
        // Up is always the world's up. (Left to itself `simdLook(at:)` takes the camera's own up
        // from the frame before, and a fast turn then rolls it over a little more every frame.)
        let level = SIMD3<Float>(0, 1, 0), ahead = SIMD3<Float>(0, 0, -1)
        cameraNode.simdLook(at: e.target, up: level, localFront: ahead)
        // The sun goes round with the camera, a little to its right, so the walls at the back are always the lit ones.
        let from = e.yaw + 0.45, high: Float = 0.73 - 0.3 * sky.low
        let toSun = SIMD3(sin(from) * cos(high), sin(high), cos(from) * cos(high))
        // Its shadows are one square of ground under what the camera's on, big enough for all that's in view: so much
        // across the screen, and more up it (a phone held upright sees a long way up the street).
        let across = e.distance * tan(fov * .pi / 360), deep = across / max(aspect, 0.2) / sin(elevation)
        // (In steps, so drawing nearer or further doesn't change it every frame.)
        let reach = max(26, ((hypot(across, deep) * 1.15 + 8) / 8).rounded(.up) * 8)
        sun.simdPosition = e.target + toSun * (reach + 80)
        sun.simdLook(at: e.target, up: level, localFront: ahead)
        // And the square only ever moves by whole dots of the shadow map, along its own two edges: moved by less, every
        // shadow's edge would crawl as the camera went along.
        let dot = 2 * reach / Self.shadowMap
        let right = sun.simdWorldRight, up = sun.simdWorldUp
        let r = simd_dot(e.target, right), u = simd_dot(e.target, up)
        let middle = e.target + right * ((r / dot).rounded() * dot - r) + up * ((u / dot).rounded() * dot - u)
        sun.simdPosition = middle + toSun * (reach + 80)
        if let light = sun.light, Float(light.orthographicScale) != reach {
            light.orthographicScale = CGFloat(reach)
            light.zNear = 1
            light.zFar = CGFloat(2 * reach + 160)
        }
    }

    /// The camera's somewhere new of its own accord: wherever it had been flown doesn't hold any more.
    private func roamed() {
        beforeLift = nil
        moved = true
        let whole = wide
        wide = false
        settle()
        if whole { changed?() }
    }

    /// A finger's dragged this far across the view, which is this high: the town goes with it.
    func drag(by d: CGPoint, height: CGFloat) {
        lock.lock()
        // (And the camera lets go of whoever it was following, until they next take a step.)
        following = false
        let width = Float(max(height, 1)) * aspect
        let perPoint = 2 * goal.distance * tan(fov * .pi / 360) / width
        let right = SIMD3(cos(goal.yaw), 0, -sin(goal.yaw)), away = SIMD3(-sin(goal.yaw), 0, -cos(goal.yaw))
        goal.target -= right * Float(d.x) * perPoint
        goal.target += away * Float(d.y) * perPoint / sin(elevation)
        goal.target = HouseTown.kept(goal.target)
        lock.unlock()
        roamed()
    }

    func pinch(by scale: CGFloat, about: CGPoint = .zero, height: CGFloat = 1) {
        lock.lock()
        goal.distance = min(max(goal.distance / Float(scale), Self.closest), fit(HouseTown.wideReach) * 1.15)
        lock.unlock()
        roamed()
    }

    /// Two fingers turned this far (radians, clockwise positive): the town turns with them.
    func twist(by radians: CGFloat) {
        lock.lock(); goal.yaw += Float(radians); lock.unlock()
        roamed()
    }

    /// Round a quarter at a time (1: to the right), to the next corner that way.
    func turn(_ quarters: Int) {
        lock.lock()
        let step = Float.pi / 2
        let at = (goal.yaw - Self.corner) / step
        goal.yaw = Self.corner + (quarters > 0 ? (at + 1.001).rounded(.down) : (at - 1.001).rounded(.up)) * step
        lock.unlock()
        moved = true
    }

    /// For the simulator: look from this far off, this many quarter turns round from the first corner, at a point this far east and south of where it's looking.
    func peer(distance: Float?, quarters: Float?, east: Float = 0, south: Float = 0) {
        lock.lock()
        if let distance { goal.distance = distance }
        if let quarters { goal.yaw = Self.corner + quarters * .pi / 2 }
        goal.target += SIMD3(east, 0, south)
        eye = goal
        lock.unlock()
        moved = true
        settle()
        changed?()
    }

    /// For the simulator (`--house-gallery 0`): everything in the catalogue that's built in code or comes from
    /// one of the newer packs, set out in rows on bare ground away from the town, twenty to a page, each with
    /// its name, and the camera on them. The pets are on the last page.
    func gallery(page: Int) {
        var seen: Set<HouseItem.Look> = [], items: [HouseItem] = []
        for room in HouseCatalog.everything + [HouseCatalog.outside] { for spot in room.spots { for item in spot.items {
            switch item.look {
            case .made, .model: if seen.insert(item.look).inserted { items.append(item) }
            case .kit(let name, _) where name.first?.isUppercase == true: if seen.insert(item.look).inserted { items.append(item) }
            default: break
            }
        } } }
        let per = 18, columns = 3, gap: Float = 4.4
        // (Up in the air, clear of the hills.)
        let origin = SIMD3<Float>(400, 90, 0)
        let holder = SCNNode()
        holder.name = "gallery"
        let ground = SCNNode(geometry: SCNPlane(width: 60, height: 60))
        ground.geometry?.materials = [HouseLook.plain(HouseLook.color("cfd6c4"), rough: 0.95)]
        ground.simdEulerAngles.x = -.pi / 2
        ground.simdPosition = origin + SIMD3(gap, -0.01, gap * 2.5)
        holder.addChildNode(ground)
        var shown: [(String, SCNNode)] = []
        let slice = items.dropFirst(page * per).prefix(per)
        for item in slice { if let thing = HouseThings.make(item, HouseFinish(), sky: sky) { shown.append((item.id.split(separator: ".").suffix(2).joined(separator: "."), thing)) } }
        if slice.isEmpty {
            let dog = HouseStreetProps.greyhound(), cat = HouseStreetProps.cat()
            for (name, pet) in [("Charlie", dog), ("Pippy", cat)] { HouseLook.physical(pet); shown.append((name, pet)) }
        }
        for (i, entry) in shown.enumerated() {
            let at = origin + SIMD3(Float(i % columns) * gap, 0, Float(i / columns) * gap)
            entry.1.simdPosition = at
            holder.addChildNode(entry.1)
            let label = HouseProps.sign([entry.0])
            HouseLook.physical(label)
            label.simdScale = SIMD3(repeating: 0.55)
            label.simdPosition = at + SIMD3(0, 0.02, 1.9)
            label.simdEulerAngles.x = -.pi / 2
            label.castsShadow = false
            holder.addChildNode(label)
        }
        scene.rootNode.childNode(withName: "gallery", recursively: false)?.removeFromParentNode()
        scene.rootNode.addChildNode(holder)
        print("GALLERY page \(page) of \((items.count + per - 1) / per): \(shown.map(\.0).joined(separator: ", "))")
        lock.lock()
        goal = Eye(target: origin + SIMD3(gap, 0.6, gap * 2.6), yaw: 0.35, distance: 37)
        eye = goal
        lock.unlock()
        moved = true
    }

    /// Where the camera's going.
    var looking: Eye { lock.lock(); defer { lock.unlock() }; return goal }

    /// Fly to the street, a house or a room. From wherever it lands, it can be dragged and pinched away.
    func fly(to: Focus, animated: Bool = true) {
        lock.lock()
        following = false
        switch to {
        case .street:
            // As it's first shown, from the corner it's first seen from.
            goal = Eye(target: home.target, yaw: nearest(Self.corner, to: goal.yaw), distance: home.distance)
        case .house(let kid):
            // (A house that hasn't arrived yet is built now, to fly to.)
            if built[kid] == nil { lock.unlock(); rebuild(kid); lock.lock() }
            guard let b = built[kid] else { lock.unlock(); return }
            goal.target = b.middle + SIMD3(0, 0.8, 0)
            goal.distance = min(max(b.radius * 3.4, 38), opens - 6)
        case .room(let kid, let room):
            if built[kid] == nil { lock.unlock(); rebuild(kid); lock.lock() }
            guard let b = built[kid], let at = b.middle(of: room), let p = b.all[room] else { lock.unlock(); return }
            floor = p.floor
            goal.target = at + SIMD3(0, 0.8, 0)
            // (Far enough off to take in a big one: the pool, the ball field.)
            let (w, d) = HouseLayout.size(room, p)
            goal.distance = max(18, Float(max(w, d)) * 3.3)
        }
        if !animated { eye = goal }
        lock.unlock()
        beforeLift = nil
        moved = to != .street
        focus = to
        if to == .street { floor = nil }
        wide = false
        present(animated: animated)
        changed?()
    }

    /// Pull right back, to the whole neighbourhood.
    func flyToTown(animated: Bool = true) {
        lock.lock()
        following = false
        let m = HouseTown.wideMiddle
        goal = Eye(target: SIMD3(m.x, 0.8, m.z), yaw: goal.yaw, distance: fit(HouseTown.wideReach))
        if !animated { eye = goal }
        lock.unlock()
        moved = true
        focus = .street
        floor = nil
        wide = true
        present(animated: animated)
        changed?()
    }

    /// The turn nearest to where the camera is that's the same way round as `yaw`.
    private func nearest(_ yaw: Float, to now: Float) -> Float {
        yaw + ((now - yaw) / (2 * .pi)).rounded() * 2 * .pi
    }

    /// A card's come up over the bottom of the screen for a spot of a room
    /// (or the outside of the house): the room goes up the screen out of its
    /// way, seen from where its things face, with a marker on every spot.
    func lift(_ kid: String, _ room: String, spot: String) {
        guard let b = built[kid] else { return }
        lock.lock()
        // (The camera's the card's now, not whoever was walking's.)
        following = false
        if beforeLift == nil { beforeLift = goal }
        var to = goal
        // How much ground the top half of the screen takes in: what's looked at goes to the middle of that.
        func raised(_ at: SIMD3<Float>, _ e: Eye) -> SIMD3<Float> {
            let deep = 2 * e.distance * tan(fov * .pi / 360) / aspect / sin(elevation)
            return at + SIMD3(sin(e.yaw), 0, cos(e.yaw)) * deep * 0.2
        }
        if room == HouseCatalog.outside.id {
            to.yaw = nearest(Self.corner, to: goal.yaw)
            to.distance = min(max(b.radius * 4.6, 46), opens + 20)
            to.target = raised(b.middle + SIMD3(0, 2, 0), to)
        } else if let at = b.middle(of: room), let p = b.all[room] {
            // Its things are against its north and west walls as it's drawn: seen from its south-east, they face the camera.
            // (A yard thing has no walls: it's left as it's being looked at.)
            if !HouseLayout.yard(room) { to.yaw = nearest(Self.corner - Float(p.turn) * .pi / 2, to: goal.yaw) }
            let (w, d) = HouseLayout.size(room, p)
            to.distance = 12 + Float(max(w, d)) * 1.1
            to.target = raised(at + SIMD3(0, 0.8, 0), to)
        }
        goal = to
        lock.unlock()
        lifted = true
        if room == HouseCatalog.outside.id {
            shut = kid
            chosen = nil
            marked = nil
            focus = .house(kid)
        } else {
            shut = nil
            chosen = HouseCatalog.key(room, spot)
            marked = (kid, room)
            focus = .room(kid, room)
            floor = b.all[room]?.floor
        }
        rebuild(kid)
        present(animated: true)
        changed?()
    }

    /// The card's gone: the camera goes back to where it was.
    func drop() {
        guard lifted else { return }
        lifted = false
        chosen = nil
        shut = nil
        let kid = marked?.kid
        marked = nil
        lock.lock()
        if let was = beforeLift { goal = was }
        lock.unlock()
        beforeLift = nil
        if let kid { rebuild(kid) }
        settle()
        changed?()
    }

    /// Show a floor of the open house; a room in hand goes to it.
    func setFloor(_ floor: Int?) {
        self.floor = floor
        if var h = held, let floor, floor != h.plot.floor {
            // It goes to the nearest place on that floor it can stand, if there is one: upstairs, by the landing.
            var to = h.plot
            to.floor = floor
            h.plot = mine?.state.place(for: h.room, on: floor, near: to) ?? to
            held = h
            weigh()
        }
        if let kid = opened, let b = built[kid] {
            lock.lock(); goal.target.y = 0.8 + Float(level(b)) * HousePlan.storey; lock.unlock()
        }
        present(animated: true)
        changed?()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(min(max(time - last, 0), 0.1))
        last = time
        tick(dt)
    }

    /// A moment of the town, this long: the camera on its way to where it's going, everyone's walking, the
    /// family's day. (What the renderer does each frame; the tests do it by hand.)
    func tick(_ dt: Float) {
        lock.lock()
        let ease = 1 - exp(-dt * 8)
        eye.target += (goal.target - eye.target) * ease
        eye.yaw += (goal.yaw - eye.yaw) * ease
        eye.distance += (goal.distance - eye.distance) * ease
        var e = eye
        let people = actors
        let shown = lifeFloor
        lock.unlock()
        if stroll(dt, facing: e.yaw) {
            // The camera's gone with them this frame: looked through from where it's got to.
            lock.lock(); e = eye; lock.unlock()
        }
        // A wreck shakes everything for a moment.
        lock.lock()
        let jolt = shake
        shake = jolt < 0.01 ? 0 : jolt * exp(-dt * 5.5)
        lock.unlock()
        if jolt > 0.01 {
            shaken += dt
            e.target += SIMD3(sin(shaken * 71), sin(shaken * 53) * 0.6, cos(shaken * 61)) * jolt * 0.55
        }
        place(e)
        life.step(dt, showing: shown, facing: e.yaw)
        for who in people {
            who.update(dt)
            who.node.simdEulerAngles.y = .pi + e.yaw
        }
        // Which walls are in the way goes by where the camera's got to.
        let now = HouseVantage.from(yaw: e.yaw, was: sent)
        if now != sent {
            sent = now
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.vantage = now
                self.present(animated: true)
            }
        }
    }

    // MARK: Walking about

    /// Whoever's playing: how they look, what they're called, and the house that's theirs to come home
    /// to (a kid's own; Mom & Dad's, for a parent). Their figure's put on its front step the first time.
    func setPlayer(look: MathLook, name: String, home: String, grown: Bool = false) {
        if let walker, playerName == name {
            walker.setLook(look)
        } else {
            walker?.node.removeFromParentNode()
            // (Not in the scene until they've somewhere to stand, `arrive`. And never hidden from here:
            // whether a figure's seen is the renderer's thread's to say, every frame, and a word from this
            // thread can land after its and leave them unseen for good.)
            let made = HouseWalker(look: look, height: grown ? 1.5 : 1.25, name: name)
            lock.lock(); walker = made; lock.unlock()
            arrived = false
        }
        playerHome = home
        playerName = name
        noteOut()
        if !arrived, built[home] != nil { goHome(following: false) }
    }

    /// They've been put somewhere yet.
    private var arrived = false

    /// They've somewhere to stand: their figure goes into the scene, the first time.
    private func arrive(_ walker: HouseWalker) {
        if walker.node.parent == nil { scene.rootNode.addChildNode(walker.node) }
        arrived = true
    }
    /// Whoever else is out, by name: someone playing somewhere else, walking about.
    private var abroad: Set<String> = []

    /// Who isn't to be seen at home: whoever's playing here, and anyone else out walking.
    private func noteOut() {
        var names = abroad
        if let playerName { names.insert(playerName) }
        guard names != outNames else { return }
        outNames = names
        life.setOut(names)
        for b in built.values { b.setOut(names) }
        present(animated: false)
    }

    /// Where the pets live now: "Charlie" and "Pippy", to the house each is at. Mom & Dad's, for one that's not said.
    func setPets(_ homes: [String: String]) {
        guard homes != petHomes else { return }
        petHomes = homes
        // (Who lives where is worked out when the street's shown: `show`.)
        if !houses.isEmpty { show(houses) }
    }

    /// Where the keys point: across the screen and up it, each from -1 to 1. Nothing, with a card up
    /// or a room in hand. `driving`, they're keys and not a stick: on a scooter or an eBike, up goes, down
    /// brakes, and left and right turn it (on foot it's all one).
    func steer(_ way: SIMD2<Float>, running: Bool = false, driving: Bool = false) {
        lock.lock()
        steer = lifted || held != nil || picking ? .zero : way
        self.running = running
        self.driving = driving
        lock.unlock()
    }

    /// Back to their own front step, from wherever they'd got to.
    func goHome(following follow: Bool = true) {
        guard let walker, let home = playerHome, let b = built[home], let step = b.step else { return }
        let origin = SIMD3(b.lot.x, 0, b.lot.z)
        let out = step.outside - step.inside
        walker.place(at: origin + SIMD3(step.outside.x, 0, step.outside.z), yaw: atan2(out.x, out.z), house: nil, floor: 0)
        arrive(walker)
        lock.lock()
        // (Home on foot: whatever they were riding is left behind.)
        if ridingNow != nil { rideOrder = .off; ridingNow = nil; beforeRide = nil }
        following = follow
        if follow {
            goal.target = walker.at + SIMD3(0, 0.8, 0)
            goal.distance = Self.strolling
        }
        settledAt = SIMD3(repeating: .greatestFiniteMagnitude)
        lock.unlock()
        if follow {
            floor = nil
            wide = false
            moved = true
            settle()
            changed?()
        }
    }

    /// For the simulator and the tests: put them down somewhere in the town, out of doors, with the camera on them.
    func warp(to p: SIMD2<Float>, yaw: Float = 0) {
        guard let walker else { return }
        // (On the ground there: the top of the hill, if that's where it is.)
        walker.place(at: SIMD3(p.x, HouseTown.height(at: p) ?? 0, p.y), yaw: yaw, house: nil, floor: 0)
        arrive(walker)
        lock.lock()
        if ridingNow != nil { rideOrder = .off; ridingNow = nil; beforeRide = nil }
        following = true
        goal.target = walker.at + SIMD3(0, 0.8, 0)
        goal.distance = Self.strolling
        eye = goal
        settledAt = SIMD3(repeating: .greatestFiniteMagnitude)
        lock.unlock()
        floor = nil
        wide = false
        moved = true
        settle()
        changed?()
    }

    /// Where they are and what they're at, for telling whoever else is about (HousePresence.swift).
    var whereabouts: (at: SIMD3<Float>, yaw: Float, house: String?, floor: Int, doing: HouseWalker.Doing)? {
        guard let walker, arrived else { return nil }
        return (walker.at, walker.yaw, walker.house, walker.floor, walker.doing)
    }

    // MARK: On wheels

    /// What whoever's playing is riding, if anything.
    var riding: HouseRide.Kind? { lock.lock(); defer { lock.unlock() }; return ridingNow }

    /// How fast they're going on it, in metres a second: for the tests.
    var pace: Float { walker?.pace ?? 0 }

    /// They get on a scooter or an eBike, where they stand; the camera draws back to see what's coming.
    func ride(_ kind: HouseRide.Kind) {
        guard walker != nil, arrived else { return }
        // (Made here, on the main thread, as everything that's put in the town is; the renderer's puts it under them.)
        let made = HouseRide.model(kind)
        HouseLook.physical(made)
        lock.lock()
        rideOrder = .on(kind, made)
        if ridingNow == nil, goal.distance < Self.cruising {
            beforeRide = goal.distance
            goal.distance = Self.cruising
        }
        ridingNow = kind
        settledAt = SIMD3(repeating: .greatestFiniteMagnitude)
        lock.unlock()
    }

    /// They get off it, and stand where it stopped: where that is and which way it's facing, for it to be left there.
    @discardableResult
    func hopOff() -> (at: SIMD2<Float>, yaw: Float)? {
        guard let walker else { return nil }
        lock.lock()
        guard ridingNow != nil else { lock.unlock(); return nil }
        rideOrder = .off
        ridingNow = nil
        unride()
        lock.unlock()
        return (SIMD2(walker.at.x, walker.at.z), walker.yaw)
    }

    /// Under the lock: the camera comes back in to where it was before they got on, if it's where riding put it.
    private func unride() {
        if let back = beforeRide, abs(goal.distance - Self.cruising) < 1 { goal.distance = back }
        beforeRide = nil
        settledAt = SIMD3(repeating: .greatestFiniteMagnitude)
    }

    /// Who the walkabout's stood about the town, out of doors: in the way of anything on wheels.
    func setBystanders(_ at: [SIMD2<Float>]) {
        lock.lock(); bystanders = at; lock.unlock()
    }

    /// What the town's had built that's in the way, or can be stood on (HouseProjects.swift).
    func setBuilt(posts: [HouseGround.Post], bridges: [HouseGround.Box], decks: [(at: SIMD2<Float>, radius: Float, high: Float)], dirt: [HouseDirt.Shape]) {
        lock.lock()
        ground.built = posts
        ground.bridges = bridges
        ground.dirt = dirt
        self.decks = decks
        // (A bridge is a jetty: boards a little over the water.)
        platforms = HouseTown.platforms + bridges.map { ($0, HouseTownProps.pondJettyEnd.y) }
        lock.unlock()
    }

    /// How far round the BMX track whoever's playing has got (the renderer's thread's), and who's told when they're
    /// over the line: what's happened, and what they were on.
    private var lap = HouseBMX.Lap()
    var lapped: ((HouseBMX.Lap.Event, HouseRide.Kind?) -> Void)?

    /// Round places raised off the ground (the bandstand's deck), and square ones (the museum's floor, a jetty).
    private var decks: [(at: SIMD2<Float>, radius: Float, high: Float)] = []
    private var platforms: [(box: HouseGround.Box, high: Float)] = HouseTown.platforms

    /// A moment of everyone's walking, on the renderer's thread. True if the camera's going with whoever's playing.
    private func stroll(_ dt: Float, facing: Float) -> Bool {
        lock.lock()
        let steer = self.steer, running = self.running, driving = self.driving, houses = standing, decks = self.decks, platforms = self.platforms
        var ground = self.ground
        let others = Array(visitors.values), walker = self.walker
        let open = openNow, shown = lifeFloor
        var follow = following
        var all = targets
        let robed = self.robed
        let order = rideOrder, bystanders = self.bystanders
        rideOrder = nil
        lock.unlock()
        /// Indoors (or upstairs, or down) they're seen when that house is open on that floor; out of doors, always.
        func hidden(_ who: HouseWalker) -> Bool {
            if let house = who.house { return open != house || shown != who.floor }
            if who.floor != 0 { return true }
            return (shown ?? 0) < 0
        }
        for other in others {
            other.drift(dt)
            other.node.isHidden = hidden(other)
        }
        // The town goes about its business, whoever's watching; and nobody walks through a car.
        bustle.step(dt, player: walker.flatMap { arrived && $0.floor == 0 ? $0.at : nil })
        huzz.step(dt, player: walker.flatMap { arrived && $0.floor == 0 ? $0.at : nil })
        cult.step(dt, player: walker.flatMap { arrived && $0.floor == 0 ? $0.at : nil })
        ground.moving = bustle.inTheRoad
        guard let walker, arrived else { return false }
        // The Order's robe goes on and comes off here, where their figure's this thread's to change.
        if walker.robed != robed {
            var robe: SCNNode?
            if robed {
                let made = HouseCult.figure(robe: "2c2338", trim: "b08d3c", tall: walker.height * 1.06)
                HouseLook.physical(made)
                robe = made
            }
            walker.wear(robe)
        }
        // On to a scooter or off it, as was asked.
        switch order {
        case .on(let kind, let made): walker.mount(kind, made)
        case .off: walker.dismount()
        case nil: break
        }
        // On wheels, everybody who's about is in the way as well, and each is a wreck of its own sort.
        var hazards: [HouseRide.Hazard] = []
        if walker.riding != nil, walker.floor == 0 {
            hazards = ground.moving.map { HouseRide.Hazard(at: $0.at, radius: $0.radius, cause: .car) }
            let people = bustle.afoot + bystanders + cult.about(inside: false).map(\.at)
                + others.filter { $0.floor == 0 && $0.house == nil }.map { SIMD2($0.at.x, $0.at.z) }
            for p in people {
                ground.moving.append(HouseGround.Post(at: p, radius: 0.34))
                hazards.append(HouseRide.Hazard(at: p, radius: 0.34, cause: .person))
            }
            hazards.append(HouseRide.Hazard(at: HouseTuttles.spot, radius: HouseTuttles.radius, cause: .tuttles))
            // (The town's pond and its fountain are the round things it's built that are this big: HouseProjects.ground.)
            for post in ground.built where post.radius > 1.5 { hazards.append(HouseRide.Hazard(at: post.at, radius: post.radius, cause: .water)) }
        }
        let rode = walker.riding
        let moved = walker.step(dt, steer: steer, running: running, facing: facing, ground: ground, hazards: hazards, driving: driving) { p, _, floor in
            let under = Self.surface(p, floor, houses, decks, platforms)
            return (under.y, under.wet)
        }
        if moved, walker.floor == 0 {
            walker.house = Self.surface(SIMD2(walker.at.x, walker.at.z), 0, houses, decks, platforms).house
        }
        // Round the BMX track, a lap's a lap, whatever it's done on (HouseBMX.swift).
        if walker.floor == 0, let event = lap.step(dt, at: SIMD2(walker.at.x, walker.at.z)) {
            let on = walker.riding
            DispatchQueue.main.async { [weak self] in self?.lapped?(event, on) }
        }
        walker.node.isHidden = hidden(walker)
        hearThem(walker, rode: rode, moved: moved, running: running, under: Self.surface(SIMD2(walker.at.x, walker.at.z), walker.floor, houses, decks, platforms))
        // Doors open for whoever comes up to them and shut behind them, and whoever's playing hears their own.
        var opened = 0, shut = 0
        for (kid, b) in houses {
            let origin = SIMD2(b.lot.x, b.lot.z)
            func here(_ who: HouseWalker) -> (at: SIMD2<Float>, floor: Int)? {
                guard who.floor == 0 || who.house == kid else { return nil }
                return (SIMD2(who.at.x, who.at.z) - origin, who.floor)
            }
            var about = others.compactMap(here)
            if kid == open { about += life.abouts() }
            let swung = b.swing(dt, player: here(walker), others: about)
            opened += swung.opened
            shut += swung.shut
        }
        if opened > 0 { MathAudio.shared.play("door-open", volume: 0.5) } else if shut > 0 { MathAudio.shared.play("door-shut", volume: 0.42) }
        // In the museum, what's overhead comes off so they can be seen; out again, it goes back.
        let indoors = walker.floor == 0 && HouseTown.platforms[0].box.holds(SIMD2(walker.at.x, walker.at.z))
        if indoors != inMuseum {
            inMuseum = indoors
            DispatchQueue.main.async { [weak self] in self?.openMuseum(indoors) }
        }
        // And the same at the Huzz House: its roof and the floor upstairs come away, and the walls in the way come down.
        let guest = walker.floor == 0 && HouseBay.block.holds(SIMD2(walker.at.x, walker.at.z))
        if guest != inHuzz {
            inHuzz = guest
            DispatchQueue.main.async { [weak self] in
                self?.huzzOpen = guest
                self?.showHuzz(animated: true)
            }
        }
        // And in the Order's hall, up at the big place.
        let hooded = walker.floor == 0 && HouseCult.hall.holds(SIMD2(walker.at.x, walker.at.z))
        if hooded != inCult {
            inCult = hooded
            DispatchQueue.main.async { [weak self] in
                self?.cultOpen = hooded
                self?.showCult(animated: true)
            }
        }
        // And in the courtyard behind it, which the hall would hide: once that's a court, the hall's opened for them too.
        let courtside = walker.floor == 0 && HouseCult.yard.holds(SIMD2(walker.at.x, walker.at.z))
        if courtside != inYard {
            inYard = courtside
            DispatchQueue.main.async { [weak self] in
                self?.courtOpen = courtside
                self?.showCult(animated: true)
            }
        }
        var began = false
        if simd_length(steer) > 0.05, !follow {
            follow = true
            began = true
        }
        if follow {
            lock.lock()
            following = true
            // (On wheels it looks a little ahead of them, the more the faster they're going.)
            let ahead = SIMD3(sin(walker.yaw), 0, cos(walker.yaw)) * (walker.riding == nil ? 0 : walker.pace * 0.3)
            goal.target = walker.at + SIMD3(0, 0.8, 0) + ahead
            // From far off (the whole street, the map) the camera comes in to walking distance.
            let pacing = ridingNow == nil ? Self.strolling : Self.cruising
            if began, goal.distance > pacing + 12 { goal.distance = pacing }
            lock.unlock()
        }
        // The houses open and shut for where they've got to: asked for every half metre, not every frame.
        if follow, began || simd_distance(walker.at, settledAt) > 0.5 {
            settledAt = walker.at
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if began {
                    self.moved = true
                    self.wide = false
                    self.beforeLift = nil
                }
                self.settle()
                if began { self.changed?() }
            }
        }
        // The people out walking, wherever they've got to, to stop for a chat (HouseChats.swift).
        for person in bustle.about where HouseChats.walkers.indices.contains(person.n) {
            all.append(HouseTarget(id: "walker:\(person.n)", at: SIMD3(person.at.x, 0, person.at.y),
                                   label: "Talk to \(HouseChats.walkers[person.n].name)", reach: 2.2, symbol: "bubble.left.fill"))
        }
        // The Order's hoods, the same: the hall's own for somebody in the hall, the rest for anybody out of doors.
        for hood in cult.about(inside: hooded) {
            all.append(HouseTarget(id: "cult:\(hood.member.id)", at: SIMD3(hood.at.x, 0, hood.at.y),
                                   label: "Talk to \(hood.member.name)", reach: 2.2, symbol: "bubble.left.fill"))
        }
        // What's in reach: the nearest thing that can be used, on the floor they're on. (On wheels, there's only getting off.)
        var best: (target: HouseTarget, gap: Float)?
        if let kind = walker.riding {
            best = (HouseTarget(id: "ride:off", at: .zero, label: "Hop off the \(kind.name)", reach: 0, symbol: "figure.walk"), 0)
        } else if walker.free {
            for target in all where target.floor == walker.floor && (walker.floor == 0 || target.house == walker.house) {
                // (What's in the hall is the hall's: not reached through its wall, from the lawn.)
                if target.id.hasPrefix("cultin:"), !hooded { continue }
                let gap = simd_distance(SIMD2(target.at.x, target.at.z), SIMD2(walker.at.x, walker.at.z))
                if gap <= target.reach, best == nil || gap < best!.gap { best = (target, gap) }
            }
        }
        lock.lock()
        let was = reached
        reached = best?.target
        lock.unlock()
        // (Somebody walking moves every moment: it's still them, and only a different somebody, or a different
        // button, is news.)
        if was.map(Self.button) != best.map({ Self.button($0.target) }) {
            let now = best?.target
            DispatchQueue.main.async { [weak self] in self?.inReach?(now) }
        }
        return follow
    }

    /// What whoever's playing is heard to do, this moment: their footfalls, a splash as they go in the water, the
    /// motor of what they're riding, and the end of it.
    private func hearThem(_ walker: HouseWalker, rode: HouseRide.Kind?, moved: Bool, running: Bool, under: (y: Float, wet: Bool, house: String?)) {
        for event in walker.happened() {
            switch event {
            case .wrecked(let kind, _, let cause):
                lock.lock()
                ridingNow = nil
                shake = 1
                unride()
                lock.unlock()
                MathAudio.shared.play(cause == .water ? "splash" : "wreck", volume: 0.95)
                if cause == .car { MathAudio.shared.play("ride-horn", volume: 0.5, delay: 0.5) }
                DispatchQueue.main.async { [weak self] in self?.wrecked?(kind, cause) }
            case .bumped:
                MathAudio.shared.play("thud", volume: 0.4)
            case .skidded:
                MathAudio.shared.play("skid", volume: 0.4)
            case .jumped:
                MathAudio.shared.play("jump", volume: 0.3)
            case .landed:
                MathAudio.shared.play("thud", volume: 0.3)
            }
        }
        if let kind = walker.riding {
            // The motor whines higher the faster it goes: the eBike's is the deeper.
            let k = min(abs(walker.pace) / kind.top, 1)
            MathAudio.shared.setHum("ride-hum", rate: (kind == .bike ? 0.66 : 0.86) + 0.7 * k, volume: 0.04 + 0.2 * k)
            humming = true
        } else if humming {
            MathAudio.shared.setHum(nil)
            humming = false
        }
        // Into the water (a pool, the bay) with a splash; out of it without one.
        if under.wet != wasWet {
            wasWet = under.wet
            if under.wet, rode == nil, walker.riding == nil { MathAudio.shared.play("splash", volume: 0.45) }
        }
        guard moved, rode == nil, walker.riding == nil, walker.doing == .standing else { return }
        if walker.footfall(every: under.wet ? 0.7 : running ? 1.3 : 0.85) {
            footfalls += 1
            let hard = walker.floor != 0 || under.house != nil || HouseSounds.paved(SIMD2(walker.at.x, walker.at.z))
            HouseSounds.step(on: under.wet ? .wet : hard ? .hard : .soft, running: running, n: footfalls)
        }
    }

    /// What the button for a target shows, without where the target is.
    private static func button(_ target: HouseTarget) -> String { "\(target.id)|\(target.label)|\(target.symbol)|\(target.reach)" }

    /// How high the ground is at a point of the town, whether it's water, and which house it's indoors of.
    private static func surface(_ p: SIMD2<Float>, _ floor: Int, _ houses: [(kid: String, built: HouseBuilt)],
                                _ decks: [(at: SIMD2<Float>, radius: Float, high: Float)],
                                _ platforms: [(box: HouseGround.Box, high: Float)]) -> (y: Float, wet: Bool, house: String?) {
        guard floor == 0 else { return (Float(floor) * HousePlan.storey, false, nil) }
        for (kid, b) in houses {
            guard let room = b.room(under: p, floor: 0) else { continue }
            let shape = HouseLayout.shape(room)
            if room == "pool" {
                // (In from its edge: the paving round it is dry.)
                let dry = [SIMD2<Float>(0.7, 0), SIMD2(-0.7, 0), SIMD2(0, 0.7), SIMD2(0, -0.7)].contains { b.room(under: p + $0, floor: 0) != "pool" }
                return dry ? (0, false, nil) : (-0.55, true, nil)
            }
            if shape.yard { return (shape.lift, false, nil) }
            return (0, false, shape.outdoor ? nil : kid)
        }
        for deck in decks where simd_distance(p, deck.at) < deck.radius { return (deck.high, false, nil) }
        for platform in platforms where platform.box.holds(p) { return (platform.high, false, nil) }
        // (In the bay, off the pier: wading.)
        if HouseBay.depth(p) > 0.6 { return (-HouseBay.wadeDeep, true, nil) }
        // (Up on the big place's hill, or part way up its drive.)
        return (HouseTown.height(at: p) ?? 0, false, nil)
    }

    /// Where each thing that can be sat on or used is, by its target's id.
    private var seats: [String: (at: SIMD3<Float>, yaw: Float, doing: HouseWalker.Doing)] = [:]
    /// The ways up and down each house's stairs, by the target's id.
    private var flights: [String: (kid: String, way: [SIMD3<Float>], to: Int)] = [:]

    /// What a house has of its own to use: the stairs, and everything that can be sat on or used.
    private static func fixtures(of b: HouseBuilt) -> [HouseTarget] {
        var out: [HouseTarget] = []
        let kid = b.shown.kid, origin = SIMD3(b.lot.x, 0, b.lot.z)
        if let flight = b.flightPath {
            let foot = origin + flight.foot, head = origin + flight.head
            if b.all[HouseLayout.landing] != nil {
                out.append(HouseTarget(id: "stairs:\(kid):up", at: foot, label: "Go upstairs", reach: 1.1, house: kid, floor: 0, symbol: "arrow.up.right"))
                out.append(HouseTarget(id: "stairs:\(kid):down", at: head, label: "Go downstairs", reach: 1.1, house: kid, floor: 1, symbol: "arrow.down.right"))
            }
            if b.all[HouseLayout.basement] != nil {
                // Down from behind the flight up, to the middle of the basement and back.
                let top = SIMD3(head.x, 0, head.z), below = origin + b.stand(in: HouseLayout.basement)
                out.append(HouseTarget(id: "stairs:\(kid):cellar", at: top, label: "Go down to the basement", reach: 1.0, house: kid, floor: 0, symbol: "arrow.down.right"))
                out.append(HouseTarget(id: "stairs:\(kid):back", at: below, label: "Go back up", reach: 1.2, house: kid, floor: -1, symbol: "arrow.up.right"))
            }
        }
        for perch in HouseLife.perches(in: b) {
            guard let p = b.all[perch.place] else { continue }
            let thing = perch.name.lowercased()
            let label: String, symbol: String
            switch perch.doing {
            case .sit: (label, symbol) = ("Sit on the \(thing)", "chair.fill")
            case .jump: (label, symbol) = (perch.place == "trampoline" ? "Bounce on the trampoline" : "Shoot some hoops", "figure.jumprope")
            case .swim: (label, symbol) = ("Go for a swim", "figure.pool.swim")
            case .wave: (label, symbol) = ("Climb up", "arrow.up")
            default: (label, symbol) = (perch.place == "diamond" ? "Step up to the plate" : "Use the \(thing)", "hand.tap.fill")
            }
            out.append(HouseTarget(id: "perch:\(kid):\(perch.key)", at: origin + perch.at, label: label, reach: perch.doing == .swim ? 2.4 : 1.5,
                                   house: HouseLayout.yard(perch.place) ? nil : kid, floor: p.floor, symbol: symbol))
        }
        return out
    }

    /// Everything that can be used, as it now stands: what the houses have, and what's been added.
    private func retarget() {
        seats = [:]
        flights = [:]
        for (kid, b) in built {
            let origin = SIMD3(b.lot.x, 0, b.lot.z)
            for perch in HouseLife.perches(in: b) {
                let doing: HouseWalker.Doing
                switch perch.doing {
                case .sit: doing = .sitting
                case .jump: doing = .bouncing(perch.place == "trampoline" ? 1.5 : 0.5)
                case .swim: doing = .swimming
                default: doing = .using
                }
                seats["perch:\(kid):\(perch.key)"] = (origin + perch.at, perch.yaw, doing)
            }
            guard let flight = b.flightPath else { continue }
            let foot = origin + flight.foot, head = origin + flight.head
            flights["stairs:\(kid):up"] = (kid, [foot, head], 1)
            flights["stairs:\(kid):down"] = (kid, [head, foot], 0)
            flights["stairs:\(kid):cellar"] = (kid, [origin + b.stand(in: HouseLayout.basement)], -1)
            flights["stairs:\(kid):back"] = (kid, [SIMD3(head.x, 0, head.z)], 0)
        }
        let all = fixtures.values.flatMap { $0 } + extras
        lock.lock(); targets = all; lock.unlock()
    }

    /// What else there is to use about the town, from whoever's running the walkabout (HouseWalkabout.swift).
    func setTargets(_ more: [HouseTarget]) {
        guard more != extras else { return }
        extras = more
        let all = fixtures.values.flatMap { $0 } + extras
        lock.lock(); targets = all; lock.unlock()
    }

    /// Everything there is to use, anywhere: for the tests.
    var usable: [HouseTarget] { lock.lock(); defer { lock.unlock() }; return targets }

    /// The thing in reach, if there is one.
    var within: HouseTarget? { lock.lock(); defer { lock.unlock() }; return reached }

    /// Use whatever's in reach. The stairs and anything to sit on are seen to here; anything else is
    /// handed back, for whoever knows what it is.
    func act() -> HouseTarget? {
        guard let walker, let target = within else { return nil }
        if let seat = seats[target.id] {
            walker.settle(at: seat.at, yaw: seat.yaw, doing: seat.doing)
            switch seat.doing {
            case .sitting: MathAudio.shared.play("sit", volume: 0.5)
            case .bouncing(let high): MathAudio.shared.play(high > 1 ? "spring" : "jump", volume: 0.5)
            case .swimming: MathAudio.shared.play("splash", volume: 0.6)
            default: MathAudio.shared.play("tap", volume: 0.35)
            }
            return nil
        }
        if let flight = flights[target.id] {
            let to = flight.to
            // (Feet on the stairs: a few steps, one after the other.)
            for n in 0..<4 { MathAudio.shared.play("step-\(n % 4 + 1)", volume: 0.09, delay: 0.1 + Double(n) * 0.2) }
            if flight.way.count == 2 {
                // Up or down the flight, a step at a time. Going down, the floor below is shown first, so they're seen coming.
                if to == 0 { walker.floor = 0; setFloor(nil) }
                walker.house = flight.kid
                walker.follow(flight.way) { [weak self, weak walker] in
                    walker?.floor = to
                    DispatchQueue.main.async { self?.setFloor(to == 0 ? nil : to) }
                }
            } else if let at = flight.way.first {
                walker.place(at: at, house: flight.kid, floor: to)
                setFloor(to == 0 ? nil : to)
            }
            lock.lock(); settledAt = SIMD3(repeating: .greatestFiniteMagnitude); lock.unlock()
            return nil
        }
        return target
    }

    /// A wave, a shake of the head, a hop.
    func emote(_ which: Int) {
        // (On wheels, any of them sounds its horn or its bell.)
        if let kind = riding {
            MathAudio.shared.play(kind.call, volume: 0.6)
            return
        }
        walker?.emote(["emote-yes", "emote-no", "jump"][min(max(which, 0), 2)])
        if which == 2, walker?.doing == .standing { MathAudio.shared.play("jump", volume: 0.35) }
    }

    /// Someone playing somewhere else is here (HousePresence.swift): their figure, walked to where they are.
    func hear(_ id: String, name: String, look: MathLook, grown: Bool, at: SIMD3<Float>, yaw: Float, house: String?, floor: Int, doing: HouseWalker.Doing,
              riding: HouseRide.Kind? = nil) {
        lock.lock(); var who = visitors[id]; lock.unlock()
        if who == nil {
            let made = HouseWalker(look: look, height: grown ? 1.5 : 1.25, name: name)
            made.place(at: at, yaw: yaw, house: house, floor: floor)
            // Their name over them, always: so it's plain it's really them.
            let sign = HouseProps.sign([name])
            sign.enumerateHierarchy { node, _ in node.geometry?.materials.forEach { $0.lightingModel = .constant } }
            sign.simdScale = SIMD3(repeating: 0.36)
            let over: Float = (grown ? 1.5 : 1.25) + 0.55
            sign.simdPosition = SIMD3(0, over, 0)
            sign.constraints = [SCNBillboardConstraint()]
            sign.castsShadow = false
            sign.renderingOrder = 90
            made.node.addChildNode(sign)
            // (Whether they're seen is the renderer's thread's to say: see `setPlayer`.)
            scene.rootNode.addChildNode(made.node)
            lock.lock(); visitors[id] = made; lock.unlock()
            who = made
            abroad.insert(name)
            noteOut()
        }
        who?.setLook(look)
        who?.hear(at: at, yaw: yaw, house: house, floor: floor, doing: doing, riding: riding)
    }

    /// They've gone: home again, as far as the town shows.
    func gone(_ id: String, name: String) {
        lock.lock(); let who = visitors.removeValue(forKey: id); lock.unlock()
        // (Faded and then taken out by the renderer itself: nothing leaves the scene under it.)
        who?.node.runAction(.sequence([.fadeOut(duration: 0.15), .removeFromParentNode()]))
        abroad.remove(name)
        noteOut()
    }

    /// Who's here from somewhere else, for the tests.
    var visiting: [String] { lock.lock(); defer { lock.unlock() }; return visitors.keys.sorted() }

    // MARK: What the walkabout puts in the town

    /// Just outside a house's front door, in the town: where, which way is out, and which way is along the front of the house.
    func door(of kid: String) -> (at: SIMD2<Float>, out: SIMD2<Float>, side: SIMD2<Float>)? {
        guard let b = built[kid], let step = b.step else { return nil }
        let origin = SIMD2(b.lot.x, b.lot.z)
        let a = SIMD2(step.inside.x, step.inside.z), c = SIMD2(step.outside.x, step.outside.z)
        let out = simd_normalize(c - a)
        return (origin + c, out, SIMD2(out.y, -out.x))
    }

    /// Whether a point of the town is open ground: no room of anybody's house on it, and nothing of anybody's yard.
    func open(_ p: SIMD2<Float>) -> Bool {
        !built.values.contains { $0.room(under: p, floor: 0) != nil }
    }

    /// The house that's open, if one is.
    var openHouse: String? { opened }

    /// The houses that are standing: whose each is.
    var standingHouses: [String] { Array(built.keys) }

    /// Where one of the pets is just now, in the town: nil unless the house it lives at is the one that's open.
    func pet(_ name: String) -> SIMD3<Float>? {
        guard let kid = opened, let b = built[kid], let at = life.pet(name) else { return nil }
        return SIMD3(b.lot.x, 0, b.lot.z) + at
    }

    /// Where somebody who lives in a house is just now, by name: about indoors if that house is the one that's open,
    /// and otherwise at its front door. Nil if the house isn't standing.
    func dweller(_ name: String, of kid: String) -> (at: SIMD3<Float>, floor: Int, indoors: Bool)? {
        guard let b = built[kid] else { return nil }
        if opened == kid, let at = life.person(name) {
            let floor = Int(((at.y + 0.25) / HousePlan.storey).rounded(.down))
            return (SIMD3(b.lot.x, 0, b.lot.z) + at, floor, true)
        }
        guard let door = door(of: kid) else { return nil }
        let at = door.at + door.side * Float(0.9)
        return (SIMD3(at.x, 0, at.y), 0, false)
    }

    private let propHolder = SCNNode()
    private var propNodes: [String: SCNNode] = [:]
    /// Whoever's playing is inside the museum: as the renderer's thread last saw, and as the museum's been shown.
    private var inMuseum = false
    private(set) var museumOpen = false

    /// Whoever's playing is inside the Huzz House: as the renderer's thread last saw, and as the house has been shown.
    private var inHuzz = false
    private(set) var huzzOpen = false
    private lazy var huzzUpper = land.childNode(withName: HouseBay.upperName, recursively: true)
    private lazy var huzzWalls: [String: (whole: SCNNode, cut: SCNNode)] = {
        var out: [String: (whole: SCNNode, cut: SCNNode)] = [:]
        for side in HouseBay.sides {
            guard let whole = land.childNode(withName: HouseBay.wallName(side), recursively: true),
                  let cut = land.childNode(withName: HouseBay.wallName(side, low: true), recursively: true) else { continue }
            out[side] = (whole, cut)
        }
        return out
    }()

    /// Show the Huzz House as it should be: all of it, with nobody inside; with somebody in it, its top off and
    /// whichever of its walls stand between them and the camera cut down to a stub.
    private func showHuzz(animated: Bool) {
        if let upper = huzzUpper, upper.isHidden != huzzOpen || upper.hasActions {
            upper.removeAllActions()
            if huzzOpen {
                // (Hidden once it's faded, not taken out: nothing leaves the scene under the renderer.)
                upper.runAction(animated ? .sequence([.fadeOut(duration: 0.25), .hide()]) : .hide())
            } else {
                upper.isHidden = false
                upper.runAction(.fadeIn(duration: animated ? 0.25 : 0))
            }
        }
        let down: [String: Bool] = ["e": vantage.x > 0, "w": vantage.x < 0, "s": vantage.z > 0, "n": vantage.z < 0]
        for (side, wall) in huzzWalls {
            let low = huzzOpen && (down[side] ?? false)
            wall.whole.isHidden = low
            wall.cut.isHidden = !low
        }
    }

    /// Which of the Huzz House's walls are cut down just now, for the tests.
    var huzzCut: [String] { huzzWalls.filter { !$0.value.cut.isHidden }.keys.sorted() }

    /// Whoever's playing is in the Order's hall: as the renderer's thread last saw, and as the hall's been shown.
    private var inCult = false
    private(set) var cultOpen = false
    /// Or they're in the courtyard behind it, where the pool is (and, later, the court).
    private var inYard = false
    private(set) var courtOpen = false
    /// Whether whoever's playing has the Order's robe on, for the renderer's thread to see to.
    private var robed = false
    private lazy var cultUpper = land.childNode(withName: HouseCult.upperName, recursively: true)
    private lazy var cultWalls: [String: (whole: SCNNode, cut: SCNNode)] = {
        var out: [String: (whole: SCNNode, cut: SCNNode)] = [:]
        for side in HouseCult.sides {
            guard let whole = land.childNode(withName: HouseCult.wallName(side), recursively: true),
                  let cut = land.childNode(withName: HouseCult.wallName(side, low: true), recursively: true) else { continue }
            out[side] = (whole, cut)
        }
        return out
    }()

    /// The Order's robe, on or off whoever's playing.
    func setRobed(_ on: Bool) {
        lock.lock(); robed = on; lock.unlock()
    }

    /// Show the Order's hall as it should be, the way the Huzz House is: whole from outside; with somebody in it, the
    /// storey over it off, and whichever walls stand between them and the camera cut down. And with somebody on the
    /// court behind it, seen from the front: the same, and its back wall down too, or there'd be no seeing the game.
    private func showCult(animated: Bool) {
        // (From behind, it's the wing along the back of the courtyard that's in the way: that goes instead.)
        estateBack?.isHidden = courtOpen && courted && vantage.z < 0
        let across = courtOpen && courted && !cultOpen && vantage.z > 0
        let open = cultOpen || across
        if let upper = cultUpper, upper.isHidden != open || upper.hasActions {
            upper.removeAllActions()
            if open {
                upper.runAction(animated ? .sequence([.fadeOut(duration: 0.25), .hide()]) : .hide())
            } else {
                upper.isHidden = false
                upper.runAction(.fadeIn(duration: animated ? 0.25 : 0))
            }
        }
        let down: [String: Bool] = ["e": vantage.x > 0, "w": vantage.x < 0, "s": vantage.z > 0, "n": vantage.z < 0]
        for (side, wall) in cultWalls {
            let low = (open && (down[side] ?? false)) || (across && side == "n")
            wall.whole.isHidden = low
            wall.cut.isHidden = !low
        }
    }

    /// Which of the hall's walls are cut down just now, for the tests.
    var cultCut: [String] { cultWalls.filter { !$0.value.cut.isHidden }.keys.sorted() }

    /// The big place's pool is the Order's pickleball court (HouseCult.swift), or it's a pool again: the water's
    /// taken out of the picture, and out of the way of anybody walking. (The court itself is the walkabout's to stand there.)
    private(set) var courted = false
    private lazy var estatePool = land.childNode(withName: HouseTown.poolName, recursively: true)
    private lazy var estateBack = land.childNode(withName: HouseTown.backName, recursively: true)

    func setCourt(_ on: Bool) {
        guard on != courted else { return }
        courted = on
        estatePool?.isHidden = on
        let pool = HouseTown.pool
        lock.lock()
        ground.boxes = HouseTown.ground.boxes.filter { !on || $0.lo != pool.lo || $0.hi != pool.hi }
        lock.unlock()
        showCult(animated: false)
    }

    /// Take the museum's beams and pediment away (somebody's inside, and couldn't be seen for them), or put them back.
    private func openMuseum(_ open: Bool) {
        museumOpen = open
        guard let roof = propNodes["museum"]?.childNode(withName: HouseTownProps.museumRoof, recursively: false) else { return }
        roof.removeAllActions()
        if open {
            // (Hidden once it's faded, not taken out: nothing leaves the scene under the renderer.)
            roof.runAction(.sequence([.fadeOut(duration: 0.25), .hide()]))
        } else {
            roof.isHidden = false
            roof.runAction(.fadeIn(duration: 0.25))
        }
    }

    /// Everything the walkabout has standing about the town, as it should be now. A thing's key says all
    /// there is to say about it: one that's still wanted stays as it is, one that isn't goes, a new one's made.
    func setProps(_ props: [HouseProp]) {
        if propHolder.parent == nil {
            propHolder.name = "walkabout"
            scene.rootNode.addChildNode(propHolder)
        }
        let wanted = Set(props.map(\.key))
        for (key, node) in propNodes where !wanted.contains(key) {
            // (Hidden first, taken out a moment later: nothing leaves the scene under the renderer.)
            node.isHidden = true
            node.runAction(.sequence([.wait(duration: 0.05), .removeFromParentNode()]))
            propNodes[key] = nil
        }
        for prop in props where propNodes[prop.key] == nil {
            guard let node = Self.make(prop) else { continue }
            node.name = "prop:\(prop.key)"
            node.simdPosition = prop.at
            node.simdEulerAngles.y = prop.yaw
            if prop.scale != 1 { node.simdScale = SIMD3(repeating: prop.scale) }
            propHolder.addChildNode(node)
            propNodes[prop.key] = node
            // (The museum, arriving with somebody already inside it.)
            if prop.key == "museum", museumOpen { node.childNode(withName: HouseTownProps.museumRoof, recursively: false)?.isHidden = true }
            if prop.pops {
                let full = node.simdScale
                node.simdScale = full * 0.6
                node.runAction(.customAction(duration: 0.3) { n, t in
                    let k = Float(t / 0.3)
                    n.simdScale = full * (0.6 + 0.4 * (1 - pow(1 - k, 3)) + 0.1 * sin(k * .pi))
                })
            }
        }
    }

    /// One of the walkabout's things, by its key, for making something of it (a hop when it's spoken to).
    func prop(_ key: String) -> SCNNode? { propNodes[key] }

    private static func make(_ prop: HouseProp) -> SCNNode? {
        let node: SCNNode
        if prop.model.hasPrefix("sign|") {
            // A board on two posts, with a few words on it, facing whoever's looking.
            let lines = prop.model.dropFirst(5).split(separator: "|").map(String.init)
            node = SCNNode()
            let board = HouseProps.sign(lines, width: 3.0)
            board.simdPosition = SIMD3(0, 1.55, 0)
            board.simdScale = SIMD3(repeating: 0.62)
            board.constraints = [SCNBillboardConstraint()]
            board.castsShadow = false
            node.addChildNode(board)
            node.add(MathShape.box(0.1, 1.3, 0.1, MathMat.color("8a5a3a")), 0, 0.65, 0)
        } else if prop.model.hasPrefix("resident:") {
            // One of the neighbours: an animal from the pets' pack, grown to somebody's size.
            node = SCNNode()
            let animal = HouseProps.pet(String(prop.model.dropFirst(9)))
            animal.name = "body"
            node.addChildNode(animal)
        } else if let made = HouseTownProps.made(prop.model) {
            node = made
        } else {
            return nil
        }
        HouseLook.physical(node)
        if prop.glows {
            // A glint over it, so it's seen from across the street.
            if let glint = HouseTownProps.made("glint") {
                glint.simdPosition = SIMD3(0, 0.8, 0)
                glint.castsShadow = false
                glint.enumerateHierarchy { n, _ in n.geometry?.materials.forEach { $0.lightingModel = .constant } }
                node.addChildNode(glint)
            }
        }
        return node
    }

    // MARK: A room in hand

    private var mine: HouseShown? { houses.first(where: \.mine) }

    /// Pick a room up to put it somewhere: one of theirs, or one to buy,
    /// starting where it is or at the nearest place it could go.
    func hold(_ room: String) {
        guard let mine, let b = built[mine.kid] else { return }
        let owned = mine.state.plot(of: room) != nil
        guard let p = mine.state.place(for: room) else { return }
        held = Held(room: room, plot: p, new: !owned, trouble: nil)
        picking = false
        floor = p.floor
        weigh()
        lock.lock()
        following = false
        goal.target = b.middle + SIMD3(0, 0.8 + Float(p.floor) * HousePlan.storey, 0)
        goal.distance = min(max(goal.distance, 40), opens - 6)
        lock.unlock()
        focus = .house(mine.kid)
        present(animated: true)
        changed?()
    }

    /// Carry the room in hand to under a finger: its middle follows it, a square metre at a time.
    func carry(to point: CGPoint, in view: SCNView) {
        guard var h = held, let mine, let lot = lots[mine.kid],
              let g = ground(point, in: view, y: Float(h.plot.floor) * HousePlan.storey) else { return }
        let (w, d) = HouseLayout.size(h.room, h.plot)
        let x = Int((g.x - lot.x - Float(w) / 2).rounded()), z = Int((g.y - lot.z - Float(d) / 2).rounded())
        guard x != h.plot.x || z != h.plot.z else { return }
        h.plot.x = x; h.plot.z = z
        held = h
        weigh()
        changed?()
    }

    /// Turn the room in hand a quarter, about its middle.
    func turnHeld() {
        guard var h = held else { return }
        let (w, d) = HouseLayout.size(h.room, h.plot)
        // Its footprint swaps across for back: keep its middle where it was.
        h.plot = HousePlot(h.plot.x + (w - d) / 2, h.plot.z + (d - w) / 2, floor: h.plot.floor, turn: h.plot.turn + 1)
        held = h
        weigh()
        changed?()
    }

    /// Put the room in hand down: nothing's changed by it here (the house is built again when it's theirs).
    func letGo() {
        guard held != nil else { return }
        held = nil
        for child in ghost.childNodes { child.removeFromParentNode() }
        settle()
        changed?()
    }

    /// Whether the room in hand can stand where it's held, and show it there: green if it can, red if not.
    private func weigh() {
        for child in ghost.childNodes { child.removeFromParentNode() }
        guard var h = held, let mine, let lot = lots[mine.kid] else { return }
        h.trouble = mine.state.problem(putting: h.room, at: h.plot)?.message(moving: h.room)
        h.advice = nil
        if h.trouble == nil {
            let door = mine.state.blockedDoor(putting: h.room, at: h.plot)
            if door.blocked {
                h.advice = door.by.map { "It can go here, but the door would be behind the \(HouseLayout.name($0).lowercased())'s things." }
                    ?? "It can go here, but the door would be behind its things. Turn it to keep the door clear."
            }
        }
        held = h
        let shape = HouseLayout.shape(h.room)
        let (w, d) = HouseLayout.size(h.room, h.plot)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = HouseLook.color(h.trouble == nil ? (shape.yard ? "fff06a" : "3fae5a") : "d64534")
        m.transparency = shape.yard ? 0.6 : 0.45
        m.writesToDepthBuffer = false
        // Its floor, and the two walls its things are against, so it's plain which way it faces.
        let batch = HouseBatch()
        let (W, D) = (Float(shape.width), Float(shape.depth))
        batch.box(SIMD3(0.05, 0, 0.05), SIMD3(W - 0.05, 0.25, D - 0.05), m)
        if shape.yard {
            // A kerb all round it, so it shows on the grass.
            for (lo, hi) in [(SIMD3<Float>(0.05, 0.25, 0.05), SIMD3<Float>(W - 0.05, 0.9, 0.2)), (SIMD3(0.05, 0.25, D - 0.2), SIMD3(W - 0.05, 0.9, D - 0.05)),
                             (SIMD3(0.05, 0.25, 0.2), SIMD3(0.2, 0.9, D - 0.2)), (SIMD3(W - 0.2, 0.25, 0.2), SIMD3(W - 0.05, 0.9, D - 0.2))] {
                batch.box(lo, hi, m)
            }
        } else {
            batch.box(SIMD3(0.05, 0.25, 0.05), SIMD3(W - 0.05, 2.2, 0.25), m)
            batch.box(SIMD3(0.05, 0.25, 0.25), SIMD3(0.25, 2.2, D - 0.05), m)
        }
        // Upstairs with nothing up there yet: where the stairs come up is shown, over the hall, since that's
        // what the first room up there has to touch.
        if h.plot.floor == 1, mine.state.plot(of: HouseLayout.landing) == nil, let entry = mine.state.plot(of: HouseLayout.hall) {
            let (lw, ld) = HouseLayout.size(HouseLayout.hall, entry)
            let pale = SCNMaterial()
            pale.lightingModel = .constant
            pale.diffuse.contents = HouseLook.color("ffffff")
            pale.transparency = 0.7
            pale.writesToDepthBuffer = false
            let mark = HouseBatch()
            mark.box(SIMD3(0.1, 0, 0.1), SIMD3(Float(lw) - 0.1, 0.3, Float(ld) - 0.1), pale)
            let landing = mark.node(shadows: false)
            landing.simdPosition = SIMD3(lot.x + Float(entry.x), HousePlan.storey + 0.03, lot.z + Float(entry.z))
            ghost.addChildNode(landing)
            let sign = HouseProps.sign(["Stairs"])
            sign.enumerateHierarchy { node, _ in node.geometry?.materials.forEach { $0.lightingModel = .constant } }
            sign.simdScale = SIMD3(repeating: 0.9)
            sign.simdPosition = SIMD3(lot.x + Float(entry.x) + Float(lw) / 2, HousePlan.storey + 1.6, lot.z + Float(entry.z) + Float(ld) / 2)
            sign.constraints = [SCNBillboardConstraint()]
            sign.castsShadow = false
            sign.renderingOrder = 95
            ghost.addChildNode(sign)
        }
        let body = batch.node(shadows: false)
        body.simdPosition = SIMD3(-W / 2, 0, -D / 2)
        let turned = SCNNode()
        turned.simdPosition = SIMD3(lot.x + Float(h.plot.x) + Float(w) / 2, Float(h.plot.floor) * HousePlan.storey + 0.03, lot.z + Float(h.plot.z) + Float(d) / 2)
        turned.simdEulerAngles.y = -Float(h.plot.turn) * .pi / 2
        turned.addChildNode(body)
        ghost.addChildNode(turned)
    }

    // MARK: Taps

    /// A thing's been tapped: it jumps, and whoever's nearest comes over to it.
    func poke(_ kid: String, _ room: String, _ spot: String) {
        let key = HouseCatalog.key(room, spot)
        guard let b = built[kid], let thing = b.node.childNode(withName: "thing:\(key)", recursively: true), thing.action(forKey: "poke") == nil else { return }
        let hop = SCNAction.sequence([.moveBy(x: 0, y: 0.18, z: 0, duration: 0.12), .moveBy(x: 0, y: -0.18, z: 0, duration: 0.14)])
        hop.timingMode = .easeOut
        let wiggle = SCNAction.sequence([.rotateBy(x: 0, y: 0.18, z: 0, duration: 0.08), .rotateBy(x: 0, y: -0.36, z: 0, duration: 0.12), .rotateBy(x: 0, y: 0.18, z: 0, duration: 0.08)])
        thing.runAction(.group([hop, wiggle]), forKey: "poke")
        life.call(to: room, spot: spot)
    }

    /// Where on a level of the town a point of the screen is.
    private func ground(_ point: CGPoint, in view: SCNView, y: Float) -> SIMD2<Float>? {
        let a = SIMD3<Float>(view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 0)))
        let b = SIMD3<Float>(view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 1)))
        guard abs(b.y - a.y) > 1e-5 else { return nil }
        let t = (y - a.y) / (b.y - a.y)
        guard t > 0 else { return nil }
        let p = a + (b - a) * t
        return SIMD2(p.x, p.z)
    }

    /// What a tap is on: a spot's marker (with the card up); a thing in the
    /// room they're in, which is a tap on its spot; a room of the open
    /// house; or a house.
    func hit(_ point: CGPoint, in view: SCNView) -> Hit? {
        if lifted, let marked, let b = built[marked.kid] {
            var best: (name: String, gap: CGFloat)?
            b.node.enumerateHierarchy { node, _ in
                guard let name = node.name, name.hasPrefix("spot:") else { return }
                let at = view.projectPoint(node.worldPosition)
                let gap = hypot(CGFloat(at.x) - point.x, CGFloat(at.y) - point.y)
                if gap < 36, best == nil || gap < best!.gap { best = (name, gap) }
            }
            if let best {
                let parts = best.name.split(separator: ":").map(String.init)
                if parts.count == 4 { return .spot(parts[1], parts[2], parts[3]) }
            }
        }
        if !lifted, held == nil, !picking, opened != nil {
            // One of the family, anywhere in the open house; or a thing in the room that's in focus.
            if let found = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first {
                if let name = life.who(found.node) { return .person(name) }
                if case .room(let kid, let room) = focus {
                    var node: SCNNode? = found.node
                    while let n = node {
                        if let name = n.name, name.hasPrefix("thing:") {
                            let key = name.dropFirst(6).split(separator: ".").map(String.init)
                            if key.count == 2, key[0] == room { return .thing(kid, room, key[1]) }
                        }
                        node = n.parent
                    }
                }
            }
        }
        if let kid = opened, let b = built[kid], let showing = b.showing,
           let g = ground(point, in: view, y: Float(showing) * HousePlan.storey), let room = b.room(under: g, floor: showing) {
            return .room(kid, room)
        }
        if let g = ground(point, in: view, y: 0) {
            var best: (kid: String, gap: Float)?
            for (kid, b) in built {
                let gap = simd_length(g - SIMD2(b.middle.x, b.middle.z)) - b.radius
                if gap < 1.5, best == nil || gap < best!.gap { best = (kid, gap) }
            }
            if let best { return .house(best.kid) }
        }
        return nil
    }
}
