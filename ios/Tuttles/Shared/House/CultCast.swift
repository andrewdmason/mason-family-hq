import SceneKit

// The Order's hoods, as they go about (HouseCult.members): one up and down
// the foot of the drive with his pamphlets, one at the hall door, two on
// the gravel, one along the lawn's edge, one by Tuttles with her notebook,
// and three in the hall. They glide more than walk, with a bob to it. Come
// near and whoever it is stops, turns their hood your way and gives a small
// bow; their name shows when you're close enough to want it. Some of them
// can be sent to stand somewhere else for now (round a Keeper in the
// Sanctum; on the court, once the pool's a court), and once it's pickleball
// every one of them has a paddle out.
//
// Like the town's other comings and goings (HouseBustle.swift,
// HuzzCast.swift) everybody's made once, when the town comes on screen
// (`start`), and from then on only the renderer's thread adds, moves, shows
// or hides them (`step`): what's wanted of them is left for it under the
// lock.

final class CultCast {
    let node = SCNNode()

    /// Somewhere one of them's been sent to stand, and what they're turned to there.
    struct Spot: Equatable {
        let at: SIMD2<Float>
        let toward: SIMD2<Float>
    }

    private final class Hood {
        let member: HouseCult.Member
        let holder: SCNNode
        let body: SCNNode?
        let paddle: SCNNode?
        let sign: SCNNode
        var at: SIMD2<Float>
        var high: Float = 0
        var yaw: Float
        /// Which point of their path they're making for, and which way along it they're going.
        var leg = 0
        var forward = true
        var pause: Float = 0
        var clock: Float
        var walking = false
        var near = false
        var bow: Float = 0
        /// In the scene: put there by the renderer's thread, the first time round.
        var staged = false
        /// Sent to stand somewhere else for now.
        var sent: SIMD2<Float>?

        init(_ member: HouseCult.Member, n: Int) {
            self.member = member
            holder = HouseCult.figure(of: member)
            HouseLook.physical(holder)
            holder.name = "cult:\(member.id)"
            body = holder.childNode(withName: "body", recursively: false)
            paddle = holder.childNode(withName: HouseCult.paddleName, recursively: true)
            sign = HouseProps.sign([member.name], ink: "f6efd9", paper: "3b2d4f")
            sign.enumerateHierarchy { n, _ in n.geometry?.materials.forEach { $0.lightingModel = .constant } }
            sign.simdScale = SIMD3(repeating: 0.34)
            sign.simdPosition = SIMD3(0, member.tall + 0.5, 0)
            sign.castsShadow = false
            sign.constraints = [SCNBillboardConstraint()]
            sign.isHidden = true
            holder.addChildNode(sign)
            at = member.path[0]
            yaw = CultCast.rest(member)
            clock = Float(n) * 1.7
            pause = Float(n % 3) * 1.3
            leg = member.path.count > 1 ? 1 : 0
        }
    }

    /// Which way one of them faces, standing: Latch and the High Hood out at whoever's coming, Vellum at his Book,
    /// Quill at Tuttles, and anybody else at whoever's looking.
    private static func rest(_ member: HouseCult.Member) -> Float {
        switch member.id {
        case "latch", "hood": return .pi / 2
        case "vellum": return atan2(HouseCult.lectern.x - member.path[0].x, HouseCult.lectern.y - member.path[0].y)
        case "quill": return atan2(HouseTuttles.spot.x - member.path[0].x, HouseTuttles.spot.y - member.path[0].y)
        default: return HouseStage.corner
        }
    }

    private let lock = NSLock()
    private var hoods: [Hood] = []
    private var started = false
    /// Left here by whoever knows, taken up by the renderer's thread: who's been sent where, and who's stopped to talk.
    private var sent: [String: Spot] = [:]
    private var held: String?
    private var sporting = false
    /// Where each of them has got to, as the renderer's thread last saw.
    private var places: [String: SIMD2<Float>] = [:]

    static let pace: Float = 0.8

    init() {
        node.name = "cult"
    }

    /// Everybody's made, out of sight. Once: asked again, it does nothing.
    func start() {
        lock.lock()
        let was = started
        started = true
        lock.unlock()
        guard !was else { return }
        let made = HouseCult.members.enumerated().map { Hood($1, n: $0) }
        // (None's in the scene yet: the renderer's thread puts each in, and from then on it alone moves them.)
        lock.lock()
        hoods = made
        for hood in made { places[hood.member.id] = hood.at }
        lock.unlock()
    }

    /// Some of them are wanted somewhere else for now (round the Keeper, for the Tasting; on the court); anybody not
    /// named goes back to their own ground.
    func send(_ spots: [String: Spot]) {
        lock.lock()
        sent = spots
        lock.unlock()
    }

    /// It's pickleball now (or it isn't): paddles out, all of them.
    func sport(_ on: Bool) {
        lock.lock()
        sporting = on
        lock.unlock()
    }

    /// One of them stops where they are to talk, until told otherwise.
    func hold(_ id: String?) {
        lock.lock()
        held = id
        lock.unlock()
    }

    /// Who can be walked up to, and where they've got to: the hall's own for somebody in the hall, everybody else
    /// for somebody out of doors.
    func about(inside: Bool) -> [(member: HouseCult.Member, at: SIMD2<Float>)] {
        lock.lock(); defer { lock.unlock() }
        return hoods.compactMap { hood in
            guard hood.member.inside == inside, let at = places[hood.member.id] else { return nil }
            return (hood.member, at)
        }
    }

    /// Where one of them is just now.
    func place(of id: String) -> SIMD2<Float>? {
        lock.lock(); defer { lock.unlock() }
        return places[id]
    }

    /// A moment of their day, on the renderer's thread.
    func step(_ dt: Float, player: SIMD3<Float>?) {
        lock.lock()
        let all = hoods, sent = self.sent, held = self.held, sporting = self.sporting
        lock.unlock()
        var now: [String: SIMD2<Float>] = [:]
        for hood in all {
            let member = hood.member
            hood.clock += dt
            // Whoever's playing, and how far off: indoors and out don't see each other.
            var gap: SIMD2<Float>?
            if let player {
                let p = SIMD2(player.x, player.z)
                if HouseCult.hall.holds(p) == (member.inside && sent[member.id] == nil) { gap = p - hood.at }
            }
            let far = gap.map { simd_length($0) } ?? .infinity
            var facing: Float?
            hood.walking = false
            if let spot = sent[member.id] {
                // Sent somewhere: there, and stood.
                let turned = atan2(spot.toward.x - spot.at.x, spot.toward.y - spot.at.y)
                if hood.sent != spot.at {
                    hood.sent = spot.at
                    hood.at = spot.at
                    hood.yaw = turned
                }
                facing = turned
            } else {
                if hood.sent != nil {
                    // Back on their own ground.
                    hood.sent = nil
                    hood.at = member.path[0]
                    hood.leg = member.path.count > 1 ? 1 : 0
                    hood.forward = true
                }
                if member.path.count > 1, held != member.id, far > 3.2 {
                    if hood.pause > 0 {
                        hood.pause -= dt
                    } else {
                        let goal = member.path[hood.leg], to = goal - hood.at, left = simd_length(to)
                        if left < 0.06 {
                            // There: a look about, and on to the next (back the way they came, from either end).
                            hood.pause = 1.6 + Float((hood.leg * 7 + Int(hood.clock)) % 5) * 0.6
                            if hood.forward, hood.leg == member.path.count - 1 { hood.forward = false }
                            if !hood.forward, hood.leg == 0 { hood.forward = true }
                            hood.leg += hood.forward ? 1 : -1
                        } else {
                            hood.at += to / left * min(left, Self.pace * dt)
                            facing = atan2(to.x, to.y)
                            hood.walking = true
                        }
                    }
                } else if member.path.count == 1 {
                    facing = Self.rest(member)
                }
            }
            // Somebody near: turned to them, and a bow the first time.
            if let gap, far < 5.5, far > 0.2 { facing = atan2(gap.x, gap.y) }
            let near = far < 3.6
            if near, !hood.near { hood.bow = 0.9 }
            hood.near = near
            if let facing {
                var turn = facing - hood.yaw
                while turn > .pi { turn -= 2 * .pi }
                while turn < -.pi { turn += 2 * .pi }
                hood.yaw += turn * min(1, dt * 4)
            }
            if let ground = HouseTown.height(at: hood.at) { hood.high = ground }
            hood.holder.simdPosition = SIMD3(hood.at.x, hood.high, hood.at.y)
            hood.holder.simdEulerAngles.y = hood.yaw
            // The glide: a slow bob, a little sway; and the bow, down and up.
            if let body = hood.body {
                let bob = sin(hood.clock * (hood.walking ? 3.1 : 1.6)) * (hood.walking ? 0.035 : 0.014)
                body.simdPosition.y = bob + 0.02
                var lean: Float = hood.walking ? 0.05 : 0
                if hood.bow > 0 {
                    hood.bow -= dt
                    lean += sin(max(hood.bow, 0) / 0.9 * .pi) * 0.42
                }
                body.simdEulerAngles = SIMD3(lean, 0, sin(hood.clock * 1.3) * 0.025)
            }
            hood.sign.isHidden = far > 9
            if let paddle = hood.paddle, paddle.isHidden == sporting { paddle.isHidden = !sporting }
            if !hood.staged {
                hood.staged = true
                node.addChildNode(hood.holder)
            }
            now[member.id] = hood.at
        }
        lock.lock()
        places = now
        lock.unlock()
    }

    /// Who's been sent somewhere, and whether the paddles are out, for the tests.
    var away: [String] {
        lock.lock(); defer { lock.unlock() }
        return sent.keys.sorted()
    }

    var sporty: Bool {
        lock.lock(); defer { lock.unlock() }
        return sporting
    }
}
