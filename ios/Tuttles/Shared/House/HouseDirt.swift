import SceneKit
import simd

// Ground that isn't flat, made to be ridden over: a ramp of boards, a roller
// of packed earth, a tabletop, the bank round the outside of a bend. Each is
// a shape with a height at every point of it. Whoever walks or rides over
// one goes up and down with it (HouseWalk.swift), and whoever rides off the
// top of one at speed is in the air until they come down: that's all a jump
// is. The BMX track is made of them (HouseBMX.swift), and so is Bex's ramp
// by the bay.

enum HouseDirt {
    /// How much higher the ground can be a step on, and still be stepped up: more than this is a wall.
    static let step: Float = 0.35

    /// A piece of ground raised off the flat.
    struct Shape: Equatable {
        enum Kind: Equatable {
            /// Straight: `yaw` is the way it's ridden, and `profile` how high it is from one end to the other, as
            /// (how far along, from 0 to 1; how high) from point to point. `shoulder` is how far in from each side
            /// it comes up to its height: nothing, and its sides are sheer, as boards are.
            case run(yaw: Float, long: Float, wide: Float, profile: [SIMD2<Float>], shoulder: Float)
            /// A bank round a bend, about `at`: nothing at `inner`, `high` at `outer`, and down again in `back`
            /// more; from one angle round to another (as atan2 has them, the second the greater).
            case bank(inner: Float, outer: Float, back: Float, from: Float, to: Float, high: Float)
        }

        /// The middle of it (of the bend it goes round, for a bank).
        let at: SIMD2<Float>
        let kind: Kind
        /// How far from `at` any of it reaches.
        let reach: Float

        init(at: SIMD2<Float>, _ kind: Kind) {
            self.at = at
            self.kind = kind
            switch kind {
            case .run(_, let long, let wide, _, _): reach = hypot(long, wide) / 2 + 0.01
            case .bank(_, let outer, let back, _, _, _): reach = outer + back + 0.01
            }
        }

        /// A ramp up to a sheer drop: boards, to be ridden off the top of.
        static func kicker(at: SIMD2<Float>, yaw: Float, long: Float, wide: Float, high: Float, shoulder: Float = 0) -> Shape {
            Shape(at: at, .run(yaw: yaw, long: long, wide: wide, profile: [SIMD2(0, 0), SIMD2(1, high)], shoulder: shoulder))
        }

        /// A rounded hump right across the track.
        static func roller(at: SIMD2<Float>, yaw: Float, long: Float, wide: Float, high: Float) -> Shape {
            let profile = (0...12).map { i -> SIMD2<Float> in
                let t = Float(i) / 12
                return SIMD2(t, high * pow(sin(.pi * t), 2))
            }
            return Shape(at: at, .run(yaw: yaw, long: long, wide: wide, profile: profile, shoulder: 0.5))
        }

        /// Up, flat along the top, and down: `up` and `down` are how much of its length each slope takes.
        static func table(at: SIMD2<Float>, yaw: Float, long: Float, wide: Float, high: Float, up: Float, down: Float, shoulder: Float = 0.5) -> Shape {
            Shape(at: at, .run(yaw: yaw, long: long, wide: wide, profile: [SIMD2(0, 0), SIMD2(up, high), SIMD2(1 - down, high), SIMD2(1, 0)], shoulder: shoulder))
        }

        /// How high it is at a point: nothing, anywhere off it.
        func height(at p: SIMD2<Float>) -> Float {
            let d = p - at
            guard abs(d.x) <= reach, abs(d.y) <= reach else { return 0 }
            switch kind {
            case .run(let yaw, let long, let wide, let profile, let shoulder):
                let along = SIMD2(sin(yaw), cos(yaw)), across = SIMD2(cos(yaw), -sin(yaw))
                let u = simd_dot(d, along) / long + 0.5, v = abs(simd_dot(d, across))
                guard u >= 0, u <= 1, v <= wide / 2 else { return 0 }
                var high: Float = 0
                for i in 1..<profile.count where u <= profile[i].x {
                    let a = profile[i - 1], b = profile[i]
                    high = a.y + (b.y - a.y) * (b.x > a.x ? (u - a.x) / (b.x - a.x) : 1)
                    break
                }
                guard shoulder > 0 else { return high }
                return high * Self.ease(min((wide / 2 - v) / shoulder, 1))
            case .bank(let inner, let outer, let back, let from, let to, let high):
                let r = simd_length(d)
                guard r > inner, r < outer + back else { return 0 }
                var a = atan2(d.y, d.x)
                while a < from { a += 2 * .pi }
                guard a <= to else { return 0 }
                // (It tails off towards each end of the bend, over five metres.)
                let ends = Self.ease(min(min(a - from, to - a) * r / 5, 1))
                let side = r <= outer ? Self.ease((r - inner) / (outer - inner)) : Self.ease((outer + back - r) / back)
                return high * ends * side
            }
        }

        private static func ease(_ t: Float) -> Float {
            let t = min(max(t, 0), 1)
            return t * t * (3 - 2 * t)
        }
    }

    /// How high the ground's raised at a point, by whichever of these is highest there.
    static func height(at p: SIMD2<Float>, among shapes: [Shape]) -> Float {
        var high: Float = 0
        for shape in shapes { high = max(high, shape.height(at: p)) }
        return high
    }

    // MARK: To look at

    /// Shapes of packed earth, as one thing to see: each a skin over its own heights, with sides to it where it's
    /// sheer. `origin` is where the node's own middle is to be, in the town.
    static func mound(_ shapes: [Shape], about origin: SIMD2<Float>, _ material: SCNMaterial) -> SCNNode {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [Int32] = []
        // (A little over the track's own dirt, so the two don't flicker where it's low.)
        let lift = HouseTown.paintY + 0.006
        func point(_ p: SIMD2<Float>, _ shape: Shape, clampedTo inside: SIMD2<Float>? = nil) -> Int32 {
            let h = shape.height(at: inside ?? p), e: Float = 0.06
            // The way it faces, from how its height changes about it.
            let q = inside ?? p
            let dx = shape.height(at: q + SIMD2(e, 0)) - shape.height(at: q - SIMD2(e, 0))
            let dz = shape.height(at: q + SIMD2(0, e)) - shape.height(at: q - SIMD2(0, e))
            let n = simd_normalize(SIMD3(-dx / (2 * e), 1, -dz / (2 * e)))
            vertices.append(SCNVector3(p.x - origin.x, h + lift, p.y - origin.y))
            normals.append(SCNVector3(n.x, max(n.y, 0.2), n.z))
            return Int32(vertices.count - 1)
        }
        func wall(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ ha: Float, _ hb: Float, facing out: SIMD2<Float>) {
            guard max(ha, hb) > 0.02 else { return }
            let first = Int32(vertices.count)
            for (p, h) in [(a, ha), (b, hb), (b, Float(0)), (a, Float(0))] {
                vertices.append(SCNVector3(p.x - origin.x, h + lift, p.y - origin.y))
                normals.append(SCNVector3(out.x, 0, out.y))
            }
            indices += [first, first + 1, first + 2, first, first + 2, first + 3]
        }
        for shape in shapes {
            switch shape.kind {
            case .run(let yaw, let long, let wide, _, _):
                let along = SIMD2(sin(yaw), cos(yaw)), across = SIMD2(cos(yaw), -sin(yaw))
                let nu = max(2, Int((long / 0.3).rounded(.up))), nv = max(2, Int((wide / 0.4).rounded(.up)))
                // (Its edge is measured a hair inside itself, where it still has a height.)
                func spot(_ i: Int, _ j: Int) -> (p: SIMD2<Float>, inside: SIMD2<Float>) {
                    let u = Float(i) / Float(nu) - 0.5, v = Float(j) / Float(nv) - 0.5
                    let ui = min(max(u, -0.4995), 0.4995), vi = min(max(v, -0.4995), 0.4995)
                    return (shape.at + along * (u * long) + across * (v * wide), shape.at + along * (ui * long) + across * (vi * wide))
                }
                var grid: [[Int32]] = []
                for i in 0...nu { grid.append((0...nv).map { j in point(spot(i, j).p, shape, clampedTo: spot(i, j).inside) }) }
                for i in 0..<nu { for j in 0..<nv {
                    let a = grid[i][j], b = grid[i + 1][j], c = grid[i + 1][j + 1], d = grid[i][j + 1]
                    indices += [a, b, c, a, c, d]
                } }
                // Its four sides, wherever they stand up off the ground.
                for i in 0..<nu {
                    for (j, out) in [(0, -across), (nv, across)] {
                        let a = spot(i, j), b = spot(i + 1, j)
                        wall(a.p, b.p, shape.height(at: a.inside), shape.height(at: b.inside), facing: out)
                    }
                }
                for j in 0..<nv {
                    for (i, out) in [(0, -along), (nu, along)] {
                        let a = spot(i, j), b = spot(i, j + 1)
                        wall(a.p, b.p, shape.height(at: a.inside), shape.height(at: b.inside), facing: out)
                    }
                }
            case .bank(let inner, let outer, let back, let from, let to, _):
                let nr = 10, na = max(8, Int(((to - from) * outer / 0.7).rounded(.up)))
                var grid: [[Int32]] = []
                for i in 0...na {
                    let a = from + (to - from) * Float(i) / Float(na)
                    grid.append((0...nr).map { j in
                        let r = inner + (outer + back - inner) * Float(j) / Float(nr)
                        return point(shape.at + SIMD2(cos(a), sin(a)) * r, shape)
                    })
                }
                for i in 0..<na { for j in 0..<nr {
                    let a = grid[i][j], b = grid[i + 1][j], c = grid[i + 1][j + 1], d = grid[i][j + 1]
                    indices += [a, b, c, a, c, d]
                } }
            }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.castsShadow = false
        return node
    }
}
