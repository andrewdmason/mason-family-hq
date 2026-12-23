import Foundation
import SceneKit

// The places the run goes through. The track is cut into tiles 24 m long; a
// zone says what a tile of it looks like (the part that stands still, made a
// few ways and then copied, and the part that moves, made fresh), how it's
// lit, and what stands in the way there. The first five are a school on a
// good day. After that it's the same school, wrong: Andrew asked for the
// further you run the stranger it gets, in the way the Vocab bosses are.

/// A tile of track in the scene.
final class MathTile {
    let node = SCNNode()
    let index: Int
    let zone: Int
    var startsVisit = false
    /// Which of the zone's few layouts this one is.
    let variant: Int
    /// The people standing about in it, who need moving each frame.
    var people: [MathCharacter] = []

    init(index: Int, zone: Int, variant: Int) {
        self.index = index
        self.zone = zone
        self.variant = variant
    }

    @discardableResult
    func person(_ look: MathLook, x: Float, z: Float, facing: Float, clip: String = "idle", height: Float = 1.25, y: Float = 0, speed: Float = 1) -> MathCharacter {
        let c = MathCharacter(look: look, height: height, bell: true, crowd: true)
        c.node.position = SCNVector3(x, y, z)
        c.node.eulerAngles.y = SCNFloat(facing)
        c.play(clip, loop: true, speed: speed)
        c.update(Float(((index + 1) * 13 + people.count * 7) % 29) / 29)
        node.addChildNode(c.node)
        people.append(c)
        return c
    }
}

struct MathZone {
    typealias Build = (inout MathRNG) -> SCNNode

    let key: String
    let name: String
    /// How wrong it is, 0 to 1: slows and lowers the music, among other things.
    let mood: Float
    let fog: String
    let fogNear: CGFloat
    let fogFar: CGFloat
    let ambient: (String, CGFloat)
    let sun: (String, CGFloat)
    /// The bed of sound under it (MathAssets/audio/amb-….m4a).
    let sound: String
    /// The part of a tile that stands still: z from 0 down to -24.
    let fixed: (Int, inout MathRNG) -> SCNNode
    /// What moves in it.
    let live: (MathTile, inout MathRNG) -> Void
    let low: [Build]
    let high: [Build]
    let full: [Build]
    /// A bus to run along the roof of.
    var buses = false

    /// The runner's own look, for the place that's full of them.
    nonisolated(unsafe) static var you = MathLook.plain

    static let tileLength: Float = 24
    static let halfWidth: Float = 4.2
    static let variants = 3

    /// The zone for how many questions have been answered this run: the five
    /// ordinary ones in order, then round and round the wrong ones.
    static func index(forLevel level: Int) -> Int {
        level < all.count ? level : 5 + (level - 5) % (all.count - 5)
    }

    static let all: [MathZone] = [hallway, courtyard, cafeteria, gym, library, hallwayAgain, nightCafeteria, redGym, pool, office, detention]
}

// MARK: Shared pieces

private enum Z {
    static func people(_ rng: inout MathRNG) -> MathLook {
        let hairs = ["2b1d14", "5a3a22", "8a5a34", "d9b25f", "c0531f", "101010", "7a4a2a"]
        let skins = ["f6c9a8", "e8b48c", "c98a5e", "8d5a3a", "f3d2b8", "6b4226"]
        let tops = ["873b2c", "527ea1", "56735c", "c0a263", "70577c", "995630", "5e8b86", "e1ddd2", "34495e"]
        let bottoms = ["2c3e50", "34495e", "7f8c8d", "8e6e53", "1f3a6b", "5d4037"]
        return MathLook(head: rng.pick(MathLook.heads), body: rng.pick(["male-a", "male-b", "female-b", "female-f", "female-a"]),
                        hair: rng.pick(hairs), skin: rng.pick(skins), top: rng.pick(tops), bottom: rng.pick(bottoms),
                        shoes: rng.pick(["f2f2f2", "20242c", "e74c3c", "f5c542"]))
    }

    /// The grey teacher, for the places that are full of them.
    static let grey = MathLook(head: "female-d", body: "female-d", hair: "6d6d6d", skin: "d8d2c8", top: "55585c", bottom: "3a3c40", shoes: "1a1a1a")
}

extension MathZone {
    static let hallway = MathZone(
        key: "hallway", name: "Main Hallway", mood: 0,
        fog: "baa993", fogNear: 15, fogFar: 82,
        ambient: ("b4c5dd", 400), sun: ("ffdb9b", 990), sound: "amb-hall",
        fixed: { _, _ in BellSchool.dress("schoolHall") },
        live: { tile, rng in
            BellSchool.hallwayLive(tile, wrong: false)
            for side: Float in [-1, 1] where rng.chance(0.55) {
                let clip = rng.pick(["idle", "idle", "emote-yes", "interact-right", "pick-up"])
                tile.person(Z.people(&rng), x: side * 3.45, z: -rng.range(3, 21), facing: side > 0 ? -.pi / 2 - 0.4 : .pi / 2 + 0.4, clip: clip)
            }
        },
        low: [{ _ in MathProps.wetFloor() }, { MathProps.backpacks(&$0) }, { _ in MathProps.bench() }, { MathProps.bookStack(&$0, books: 5, wide: 1.2) }],
        high: [{ _ in MathProps.strung("PEP RALLY\nFRIDAY", paper: "f1c40f", ink: "20242c") }, { _ in MathProps.strung("BOOK FAIR") },
               { _ in MathProps.strung("NO RUNNING", paper: "ffffff", ink: "d6263a") }],
        full: [{ _ in MathProps.janitorCart() }, { _ in MathProps.lockerBlock("2e86c1") }, { _ in MathProps.teacherDesk() }]
    )

    static let courtyard = MathZone(
        key: "courtyard", name: "The Courtyard", mood: 0,
        fog: "d2dcd9", fogNear: 20, fogFar: 83,
        ambient: ("c4dfeb", 420), sun: ("ffe4bf", 930), sound: "amb-outside",
        fixed: { variant, _ in BellSchool.courtyard(variant) },
        live: { tile, rng in
            if rng.chance(0.6) {
                tile.person(Z.people(&rng), x: 3.65, z: -rng.range(4, 20), facing: -.pi / 2,
                            clip: rng.pick(["idle", "emote-yes"]))
            }
        },
        low: [{ _ in MathProps.hurdle() }, { _ in MathProps.cones() }, { _ in MathProps.bench() }, { MathProps.backpacks(&$0) }],
        high: [{ _ in MathProps.net() }, { _ in MathProps.strung("FIELD DAY", paper: "2ecc71", ink: "ffffff") }, { _ in MathProps.strung("BIKE RACK →", paper: "ffffff", ink: "2e86c1") }],
        full: [{ _ in MathProps.planter() }, { _ in MathProps.janitorCart() }, { _ in MathProps.vending("SODA", color: "2e86c1") }],
        buses: true
    )

    static let cafeteria = MathZone(
        key: "cafeteria", name: "The Cafeteria", mood: 0.05,
        fog: "dbccaf", fogNear: 14, fogFar: 71,
        ambient: ("e3d5ba", 415), sun: ("ffe3ba", 726), sound: "amb-cafeteria",
        fixed: { _, _ in BellSchool.dress("schoolCafeteria") },
        live: { tile, rng in
            for i in 0..<3 where rng.chance(0.7) {
                let side: Float = rng.pick([-1, 1])
                tile.person(Z.people(&rng), x: side * 2.78, z: -4 - Float(i) * 8 + rng.pick([-1.46, 0, 1.46]), facing: side > 0 ? .pi / 2 : -.pi / 2, clip: "sit", y: 0.12)
            }
            // Steam off the counter.
            let steam = SCNParticleSystem()
            steam.soft()
            steam.birthRate = 6
            steam.particleLifeSpan = 3
            steam.particleSize = 0.28
            steam.particleColor = PlatformColor(white: 1, alpha: 0.09)
            steam.particleVelocity = 0.5
            steam.emittingDirection = SCNVector3(0, 1, 0)
            steam.spreadingAngle = 20
            steam.blendMode = .alpha
            let source = SCNNode()
            source.addParticleSystem(steam)
            tile.node.add(source, rng.pick([-3.3, 3.3]), 1, -rng.range(3, 20))
        },
        low: [{ _ in MathProps.bench("e9d8a6") }, { r in
            // Preserve obstacle RNG consumption when replacing the three carton offsets.
            for _ in 0..<3 { _ = r.range(-0.05, 0.05) }
            return MathProps.milk()
        }, { _ in MathProps.wetFloor() }],
        high: [{ _ in MathProps.strung("LUNCH LINE\nFORMS HERE", paper: "ffffff", ink: "d35400") }, { _ in MathProps.strung("TRAYS ↓", paper: "d35400", ink: "ffffff") }],
        full: [{ MathProps.lunchTable(&$0) }, { _ in MathProps.vending("SNAX") }, { _ in MathProps.fridge() }]
    )

    static let gym = MathZone(
        key: "gym", name: "The Gym", mood: 0.05,
        fog: "bdac92", fogNear: 14, fogFar: 75,
        ambient: ("b8cad7", 396), sun: ("ffe6bf", 864), sound: "amb-gym",
        fixed: { _, _ in BellSchool.dress("schoolGym") },
        live: { tile, rng in
            if tile.startsVisit { tile.node.addChildNode(BellSchool.dress("schoolScore")) }
            for _ in 0..<2 where rng.chance(0.7) {
                let side: Float = rng.pick([-1, 1])
                let step = rng.int(4)
                tile.person(Z.people(&rng), x: side * (4.35 + Float(step) * 0.712), z: -rng.range(2, 22), facing: side > 0 ? -.pi / 2 : .pi / 2, clip: rng.pick(["sit", "emote-yes"]), y: 0.49 + Float(step) * 0.46)
            }
            // Ropes from the roof, swaying.
            for side: Float in [-1, 1] where rng.chance(0.6) {
                let rope = BellMesh.node("schoolRope", shadows: false)
                tile.node.add(rope, side * 3.4, 8, -rng.range(4, 20))
                rope.runAction(.repeatForever(.sequence([.rotateTo(x: 0.08, y: 0, z: 0.1, duration: 1.8), .rotateTo(x: -0.08, y: 0, z: -0.1, duration: 1.8)])))
            }
        },
        low: [{ _ in MathProps.hurdle("2e86c1") }, { MathProps.ballRack(&$0) },
              { _ in MathProps.cones() }, { _ in MathProps.singleMat() }],
        high: [{ _ in MathProps.net() }, { _ in MathProps.strung("LIMBO", paper: "f39c12", ink: "ffffff") }],
        full: [{ _ in MathProps.matPile() }, { _ in MathProps.vault() }, { _ in MathProps.lockerBlock("f39c12") }]
    )

    static let library = MathZone(
        key: "library", name: "The Library", mood: 0.12,
        fog: "4b3528", fogNear: 9, fogFar: 69,
        ambient: ("ffe4c1", 391), sun: ("ffb477", 698), sound: "amb-hall",
        fixed: { _, _ in BellSchool.dress("schoolLibrary") },
        live: { tile, rng in
            let dust = SCNParticleSystem()
            dust.soft()
            dust.birthRate = 14
            dust.particleLifeSpan = 8
            dust.particleSize = 0.035
            dust.particleColor = PlatformColor(red: 1, green: 0.93, blue: 0.75, alpha: 0.75)
            dust.particleVelocity = 0.12
            dust.spreadingAngle = 180
            dust.emitterShape = SCNBox(width: 8, height: 4, length: 24, chamferRadius: 0)
            dust.blendMode = .additive
            let source = SCNNode()
            source.addParticleSystem(dust)
            tile.node.add(source, 0, 2.4, -12)
            if rng.chance(0.5) {
                // The librarian, not pleased.
                let look = MathLook(head: "female-c", body: "female-d", hair: "8d8d93", skin: "f3d2b8", top: "6c3483", bottom: "2c3e50", shoes: "20242c")
                tile.person(look, x: rng.pick([-3.2, 3.2]), z: -rng.range(4, 20), facing: .pi, clip: "emote-no", height: 1.8)
            }
        },
        low: [{ MathProps.bookStack(&$0, books: 6, wide: 1.3) }, { _ in MathProps.bench("7a5230") }, { r in
            let n = SCNNode()
            for i in 0..<3 { n.add(MathProps.bookStack(&r, books: 4, wide: 0.45), Float(i) * 0.5 - 0.5, 0, 0) }
            return n
        }],
        high: [{ _ in MathProps.strung("RETURNS", paper: "f7f1dc", ink: "7b1e2b", posts: "b98a52") }, { _ in MathProps.strung("OVERDUE", paper: "7b1e2b", ink: "f7f1dc", posts: "b98a52") }],
        full: [{ _ in MathProps.bookcase() }, { _ in MathProps.globe() }, { _ in MathProps.bookcase() }]
    )

    static let hallwayAgain = MathZone(
        key: "hallway-again", name: "The Hallway Again", mood: 0.45,
        fog: "243643", fogNear: 8, fogFar: 59,
        ambient: ("7fadc7", 215), sun: ("a9d3dd", 530), sound: "amb-strange",
        fixed: { _, _ in BellSchool.dress("schoolHall", after: true) },
        live: { tile, rng in
            BellSchool.hallwayLive(tile, wrong: true)
            // Everyone has their face to the lockers.
            for (x, z): (Float, Float) in [(3.3, -1.5), (-3.3, -7), (3.3, -9.5), (-3.3, -15), (3.3, -22.5)] {
                tile.person(Z.people(&rng), x: x, z: z, facing: x > 0 ? -.pi / 2 : .pi / 2, clip: "static")
            }
            // Except one, who is watching you go by.
            if rng.chance(0.5) {
                let watcher = tile.person(Z.grey, x: rng.pick([-3.3, 3.3]), z: -rng.range(6, 20), facing: 0, clip: "static", height: 1.9)
                watcher.node.eulerAngles.y = SCNFloat(Float.pi)
            }
        },
        low: [{ _ in MathProps.wetFloor() }, { _ in MathProps.deskRow() }, { MathProps.backpacks(&$0) }],
        high: [{ _ in MathProps.strung("YOU ARE LATE", paper: "e8e2d0", ink: "111111") }, { _ in MathProps.strung("AGAIN", paper: "111111", ink: "e8e2d0") }],
        full: [{ _ in MathProps.lockerBlock("5a0f14") }, { _ in MathProps.janitorCart() }, { _ in MathProps.teacherDesk() }]
    )

    static let nightCafeteria = MathZone(
        key: "cafeteria-night", name: "The Cafeteria, After", mood: 0.6,
        fog: "101b29", fogNear: 9, fogFar: 61,
        ambient: ("8fa4ff", 250), sun: ("b8c6ff", 330), sound: "amb-strange",
        fixed: { _, _ in BellSchool.dress("schoolCafeteria", after: true) },
        live: { tile, rng in
            for i in 0..<3 {
                for side: Float in [-1, 1] {
                    tile.person(Z.grey, x: side * 2.78, z: -4 - Float(i) * 8,
                                facing: side > 0 ? -.pi / 2 : .pi / 2, clip: "sit", height: 1.5, y: 0.12)
                }
            }
            // Steel catches a strip of light as each tray rolls.
            for i in 0..<4 {
                let tray = BellMesh.node("schoolTray", shadows: false)
                tile.node.add(tray, rng.range(-2.1, 2.1), rng.range(3.1, 4.3), -3 - Float(i) * 6)
                tray.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: .pi * 2,
                                                       duration: Double(rng.range(9, 17)))))
            }
        },
        low: [{ _ in MathProps.bench("3a4560") }, { _ in MathProps.deskRow() }],
        high: [{ _ in MathProps.strung("SECONDS", paper: "0e1320", ink: "9fb4ff") }, { _ in MathProps.strung("EAT", paper: "0e1320", ink: "9fb4ff") }],
        full: [{ _ in MathProps.vending("MILK", color: "1c2a4a", glow: 1) }, { MathProps.lunchTable(&$0) }]
    )

    static let redGym = MathZone(
        key: "gym-red", name: "The Gym With No Doors", mood: 0.75,
        fog: "26090e", fogNear: 9, fogFar: 52,
        ambient: ("ff9a8a", 300), sun: ("ffc8b8", 360), sound: "amb-strange",
        fixed: { _, _ in BellSchool.dress("schoolGymRed", after: true) },
        live: { tile, _ in
            if tile.startsVisit { tile.node.addChildNode(BellSchool.dress("schoolScore", after: true)) }
            // The bleachers are gone. The crowd stayed.
            for i in 0..<5 {
                for side: Float in [-1, 1] {
                    tile.person(Z.grey, x: side * 3.7, z: -1.5 - Float(i) * 5, facing: side > 0 ? -.pi / 2 : .pi / 2, clip: "static", height: 1.9)
                }
            }
        },
        low: [{ _ in MathProps.hurdle("111111") }, { _ in MathProps.singleMat() }],
        high: [{ _ in MathProps.strung("LET'S ROCK", paper: "0a0303", ink: "ff3b30") }, { _ in MathProps.net() }],
        full: [{ _ in MathProps.matPile() }, { _ in MathProps.curtain() }]
    )

    static let pool = MathZone(
        key: "pool", name: "The Pool", mood: 0.85,
        fog: "144055", fogNear: 8, fogFar: 58,
        ambient: ("79cfef", 370), sun: ("b4e3f5", 510), sound: "amb-strange",
        fixed: { _, _ in BellSchool.dress("schoolPool") },
        live: { tile, rng in
            let bubbles = SCNParticleSystem()
            bubbles.soft()
            bubbles.birthRate = 10
            bubbles.particleLifeSpan = 6
            bubbles.particleSize = 0.052
            bubbles.particleSizeVariation = 0.025
            bubbles.particleColor = PlatformColor(white: 1, alpha: 0.29)
            bubbles.particleVelocity = 1
            bubbles.emittingDirection = SCNVector3(0, 1, 0)
            bubbles.spreadingAngle = 8
            bubbles.emitterShape = SCNBox(width: 8, height: 0.1, length: 24, chamferRadius: 0)
            bubbles.blendMode = .additive
            let source = SCNNode()
            source.addParticleSystem(bubbles)
            tile.node.add(source, 0, 0.2, -12)
            // Lane ropes, floating where the top was.
            for x: Float in [-1.7, 1.7] where rng.chance(0.7) {
                let rope = BellMesh.node("schoolBuoys", shadows: false)
                tile.node.add(rope, x, 5.2, -rng.range(2, 14))
                rope.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.3, z: 0, duration: 3), .moveBy(x: 0, y: -0.3, z: 0, duration: 3)])))
            }
        },
        low: [{ _ in MathProps.deskRow() }, { _ in MathProps.poolRope() }],
        high: [{ _ in MathProps.strung("NO DIVING", paper: "ffffff", ink: "14506a", posts: "d9dde2") }, { _ in MathProps.strung("DEEP END", paper: "14506a", ink: "ffffff", posts: "d9dde2") }],
        full: [{ _ in MathProps.lifeguard() }, { _ in MathProps.lockerBlock("14506a") }]
    )

    static let office = MathZone(
        key: "office", name: "The Office", mood: 0.9,
        fog: "47524e", fogNear: 9, fogFar: 67,
        ambient: ("d7e2d3", 330), sun: ("cbeaf3", 457), sound: "amb-strange",
        fixed: { variant, _ in BellSchool.office(variant) },
        live: { tile, _ in
            for side: Float in [-1, 1] {
                tile.node.add(BellSchool.clock(backwards: tile.index.isMultiple(of: 2)),
                              side * 3.96, 3.57, -12, ry: -side * .pi / 2)
            }
            // Paper, coming down.
            let paper = SCNParticleSystem()
            paper.birthRate = 7
            paper.particleLifeSpan = 7
            paper.particleSize = 0.11
            paper.particleColor = PlatformColor(white: 0.97, alpha: 1)
            paper.particleVelocity = 0.9
            paper.emittingDirection = SCNVector3(0, -1, 0)
            paper.spreadingAngle = 25
            paper.particleAngularVelocity = 90
            paper.particleAngularVelocityVariation = 120
            paper.emitterShape = SCNBox(width: 8, height: 0.1, length: 24, chamferRadius: 0)
            let source = SCNNode()
            source.addParticleSystem(paper)
            tile.node.add(source, 0, 6, -12)
            // Clerks, stamping.
            for i in 0..<3 {
                let side: Float = (i + tile.index) % 2 == 0 ? -1 : 1
                var clerk = Z.grey
                clerk.head = "male-d"
                clerk.body = "male-d"
                tile.person(clerk, x: side * 2.83, z: (side < 0 ? -4 : -1.9) - Float(i) * 8, facing: side > 0 ? -.pi / 2 : .pi / 2, clip: "interact-right", height: 1.7)
            }
        },
        low: [{ r in
            for _ in 0..<4 { _ = r.range(0, 0.5) }
            return MathProps.paperStack()
        }, { _ in MathProps.deskRow() }],
        high: [{ _ in MathProps.strung("TAKE A NUMBER", paper: "f7f1dc", ink: "2a2d2e") }, { _ in MathProps.strung("FORM 27B", paper: "f7f1dc", ink: "2a2d2e") },
               { _ in MathProps.strung("WINDOW CLOSED", paper: "2a2d2e", ink: "f7f1dc") }],
        full: [{ MathProps.filingCabinet(&$0) }, { _ in MathProps.teacherDesk() }, { MathProps.filingCabinet(&$0) }]
    )

    static let detention = MathZone(
        key: "detention", name: "Detention", mood: 1,
        fog: "06090c", fogNear: 5, fogFar: 44,
        ambient: ("e3dece", 220), sun: ("ffedc6", 600), sound: "amb-strange",
        fixed: { _, _ in BellSchool.dress("schoolDetention", after: true) },
        live: { tile, _ in
            // Every desk has you in it.
            let you = MathZone.you
            for row in 0..<6 {
                for side: Float in [-1, 1] {
                    tile.person(you, x: side * 2.89, z: -2 - Float(row) * 4, facing: side > 0 ? .pi / 2 : -.pi / 2, clip: "sit", y: 0.12, speed: 0)
                }
            }
        },
        low: [{ _ in MathProps.deskRow() }],
        high: [{ _ in MathProps.strung("STAY", paper: "000000", ink: "ffffff") }, { _ in MathProps.strung("SIT", paper: "000000", ink: "ffffff") }],
        full: [{ _ in MathProps.teacherDesk() }, { _ in MathProps.towerOfDesks() }]
    )

    /// The doorway into this zone, across the track.
    func gate() -> SCNNode {
        let n = BellMesh.node("schoolGate", shadows: false)
        let sign = MathMat.sign(name.uppercased(), ink: "eee6d0", paper: mood > 0.3 ? "131922" : "1c3445",
                                width: 768, height: 110, glow: 0.38, font: "AvenirNext-DemiBold")
        n.add(BellProps.panel(sign, width: 5.1, height: 0.73), 0, 5.25, 0.36)
        return n
    }
}
