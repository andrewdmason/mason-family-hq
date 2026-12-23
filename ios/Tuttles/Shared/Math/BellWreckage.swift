import Foundation
import SceneKit
import simd

/// A purely visual rigid-body pass over the exact prop that was struck.
/// Time comes from the catch sequence so hit-stop also freezes every splinter.
final class BellWreckage {
    private typealias V = SIMD3<Float>

    // A cut splits several material layers. Sections bearing the same group
    // move together, including runtime text, hinges, paint and other fittings.
    private struct Layer: Decodable {
        struct Section: Decodable {
            let group: String
            let low, high: V
            let indices: Data
        }
        let name: String
        let count: Int
        let extra: Data
        let chunks: [Section]
    }

    private static let cuts: [String: [Layer]] = {
        do {
            let url = MathAssets.folder.appending(path: "bell/wreckage.bin")
            return try PropertyListDecoder().decode([String: [Layer]].self, from: Data(contentsOf: url))
        } catch {
            assertionFailure("Run scripts/after-the-bell/fracture.py after exporting props. \(error)")
            return [:]
        }
    }()

    private struct Body {
        let node: SCNNode
        let half: V
        let paper: Bool
        let bounce: Float
        var position: V
        var rotation: simd_quatf
        var velocity: V
        var spin: V

        mutating func advance(_ dt: Float) {
            // Sheets catch air on the broad side and spill sideways on edge.
            if paper {
                let normal = rotation.act([0, 1, 0])
                let crosswind = simd_dot(normal, velocity)
                velocity -= normal * (crosswind * min(0.7, abs(crosswind) * dt * 2.2))
            }
            velocity.y -= 9.81 * dt
            position += velocity * dt
            let rate = simd_length(spin)
            if rate > 0.01 {
                rotation = simd_normalize(simd_quatf(angle: rate * dt, axis: spin / rate) * rotation)
            }
            // Distance to the floor changes with orientation. Collision at
            // the lowest corner also imparts a torque away from that corner.
            let up = rotation.inverse.act([0, 1, 0])
            let depth = simd_dot(simd_abs(up), half)
            if position.y < depth {
                position.y = depth
                if velocity.y < 0 {
                    let point = rotation.act(-simd_sign(up) * half)
                    let impulse = min(4, -velocity.y) / max(0.06, simd_length(half))
                    spin += simd_cross(point, V(0, impulse, 0))
                    velocity *= V(0.76, -bounce, 0.76)
                    spin *= 0.58
                }
            }
            if abs(position.x) > 3.65 {
                position.x = position.x.sign == .minus ? -3.65 : 3.65
                velocity.x *= -0.42
                spin *= 0.8
            }
        }
    }

    private var bodies: [Body] = []
    private var rng = MathRNG(seed: 0)

    init() {
        _ = Self.cuts
        bodies.reserveCapacity(60)
    }

    func clear() {
        for body in bodies { body.node.removeFromParentNode() }
        bodies.removeAll(keepingCapacity: true)
    }

    func update(_ dt: Float) {
        guard dt > 0, !bodies.isEmpty else { return }
        let steps = min(8, max(1, Int(ceil(dt * 120))))
        let step = dt / Float(steps)
        for i in bodies.indices {
            for _ in 0..<steps { bodies[i].advance(step) }
            bodies[i].node.simdPosition = bodies[i].position
            bodies[i].node.simdOrientation = bodies[i].rotation
        }
    }

    private final class Piece {
        let node = SCNNode()
        var low = V(repeating: .infinity)
        var high = V(repeating: -.infinity)
    }

    /// Keep the original BLM1 vertex buffers when a material didn't need
    /// new edges. Otherwise append the offline-clipped corners once per layer.
    private func breakApart(_ model: SCNNode, layers: [Layer]) -> [Piece] {
        var pieces: [String: Piece] = [:]
        for layer in layers {
            guard let source = model.childNode(withName: layer.name, recursively: false)?.geometry,
                  let first = source.sources(for: .vertex).first, first.vectorCount == layer.count else {
                assertionFailure("Stale cut data for \(layer.name)")
                continue
            }
            var sources = source.sources
            if !layer.extra.isEmpty {
                let buffer = first.data + layer.extra
                sources = sources.map { item in
                    SCNGeometrySource(data: buffer, semantic: item.semantic, vectorCount: buffer.count / item.dataStride,
                                      usesFloatComponents: true, componentsPerVector: item.componentsPerVector,
                                      bytesPerComponent: 4, dataOffset: item.dataOffset, dataStride: item.dataStride)
                }
            }
            for chunk in layer.chunks {
                let piece = pieces[chunk.group] ?? Piece()
                pieces[chunk.group] = piece
                piece.low = simd_min(piece.low, chunk.low)
                piece.high = simd_max(piece.high, chunk.high)
                let faces = SCNGeometryElement(data: chunk.indices, primitiveType: .triangles,
                                               primitiveCount: chunk.indices.count / 6, bytesPerIndex: 2)
                let g = SCNGeometry(sources: sources, elements: [faces])
                g.materials = source.materials
                let node = SCNNode(geometry: g)
                node.castsShadow = simd_length(chunk.high - chunk.low) > 0.31
                piece.node.addChildNode(node)
            }
        }
        return pieces.keys.sorted().compactMap { pieces[$0] }
    }

    private func launch(_ node: SCNNode, half: V, from contact: V, speed: Float, side: Float,
                        paper: Bool = false, chip: Bool = false, bounce: Float = 0.29) {
        let offset = node.simdPosition - contact
        let size = simd_length(half)
        let direction: Float = abs(offset.x) < 0.1 ? rng.pick([-1, 1]) : offset.x < 0 ? -1 : 1
        let kick = min(1.35, max(0.85, speed / 13))
        // Move the heaviest fragments forward and away from the falling
        // runner. Small pieces near the fracture can ricochet back at camera.
        let impulse = kick / (1 + 0.68 * size + 0.19 * simd_length(offset))
        let lateral = direction * rng.range(1.9, 5.6) - side * 0.55
        let rise = rng.range(2.5, 6.5) - max(0, node.simdPosition.y - 0.55) * 1.18
        let forward = chip && rng.chance(0.36) ? rng.range(1.2, 3.8) : -rng.range(2.0, 7.7)
        var velocity = V(lateral, rise, forward) * impulse
        // Broad faces travel through the point of impact. A cabinet door
        // should never hang directly between the camera and the runner.
        if !chip { velocity.z = min(velocity.z, -3.2 * kick) }
        if paper {
            // The runner's wake peels the sheets off to either side.
            velocity.x = direction * max(3.7, abs(velocity.x))
        }
        let axis = simd_normalize(V(rng.range(-1.2, -0.18), rng.range(-1, 1), rng.range(-1, 1)))
        let spin = axis * (rng.range(6, 14) * impulse / max(0.52, size))
        bodies.append(Body(node: node, half: half, paper: paper, bounce: bounce, position: node.simdPosition,
                           rotation: node.simdOrientation, velocity: velocity, spin: spin))
    }

    func strike(_ obstacle: SCNNode, at contact: SIMD3<Float>, in world: SCNNode,
                speed: Float, side: Float, bus: Bool) {
        clear()
        rng = MathRNG(seed: UInt64(contact.z.bitPattern) ^ UInt64(speed.bitPattern))
        var papers = false
        var glass = bus
        var chips = [SCNMaterial]()
        func fracture(_ model: SCNNode) {
            let name = model.name ?? ""
            if let layers = Self.cuts[name] {
                if ["propsBags", "propsBooks", "propsBookcase", "propsPaperStack", "propsTeacher", "propsDesk",
                    "propsDesks", "propsFiling", "propsLocker"].contains(name) { papers = true }
                if name == "propsVending" { glass = true }
                for piece in breakApart(model, layers: layers) {
                    let center = (piece.low + piece.high) * 0.5
                    let node = piece.node
                    for child in node.childNodes { child.simdPosition = -center }
                    node.simdTransform = model.simdConvertTransform(matrix_identity_float4x4, to: world)
                    node.simdPosition = model.simdConvertPosition(center, to: world)
                    world.addChildNode(node)
                    let half = (piece.high - piece.low) * 0.5 * simd_abs(node.simdScale)
                    launch(node, half: half, from: contact, speed: speed, side: side,
                           bounce: name == "propsBallRack" || name == "propsGlobe" ? 0.66 : 0.29)
                }
            }
            for child in model.childNodes {
                if let material = child.geometry?.firstMaterial {
                    let kind = child.name?.split(separator: "_").first
                    if kind == "wood" || kind == "enamel" || kind == "steel" || kind == "plastic" {
                        chips.append(material)
                    }
                } else {
                    fracture(child)
                }
            }
        }
        if !bus { fracture(obstacle) }

        if papers {
            for _ in 0..<7 {
                let page = BellMesh.node("page", shadows: false)
                for child in page.childNodes {
                    guard let g = child.geometry?.copy() as? SCNGeometry,
                          let m = g.firstMaterial?.copy() as? SCNMaterial else { continue }
                    m.isDoubleSided = true
                    g.firstMaterial = m
                    child.geometry = g
                }
                page.pivot = SCNMatrix4MakeTranslation(0, 0, 0.155)
                page.simdPosition = contact + V(rng.range(-0.24, 0.24), rng.range(-0.1, 0.3), 0)
                world.addChildNode(page)
                launch(page, half: [0.14, 0.003, 0.155], from: contact, speed: speed, side: side, paper: true)
            }
        }
        if chips.isEmpty { chips = [MathMat.color("BDA783"), MathMat.color("D4D2CF")] }
        if bus { chips = [MathMat.color("E6A722"), MathMat.color("8D989F"), MathMat.color("282930")] }
        if glass { chips += [MathMat.color("BDEAF9", glow: 0.38, alpha: 0.72), MathMat.color("5996AB", glow: 0.22)] }
        for i in 0..<(bus ? 36 : 19) {
            let node = SCNNode(geometry: Self.shard.copy() as? SCNGeometry)
            node.geometry?.firstMaterial = rng.pick(chips)
            node.castsShadow = false
            let width = rng.range(0.04, bus ? 0.25 : 0.16)
            node.simdScale = [width, rng.range(0.022, 0.1), rng.range(0.004, 0.022)]
            node.simdPosition = contact + V(rng.range(-0.25, 0.25), rng.range(-0.1, 0.25), rng.range(-0.16, 0.16))
            if bus {
                node.simdPosition.x = obstacle.simdPosition.x + side * 0.84
                if i.isMultiple(of: 5) {
                    node.simdScale = [0.06, 0.02, rng.range(0.33, 0.68)]
                    node.simdPosition.y = 1.25
                    node.geometry?.firstMaterial = chips[1]
                }
            }
            world.addChildNode(node)
            launch(node, half: node.simdScale * 0.5, from: contact, speed: speed, side: side, chip: true)
        }
    }

    /// The second shock dislodges small pieces of grout at the new cracks.
    func chipFloor(at hip: SIMD3<Float>, in world: SCNNode) {
        for i in 0..<19 {
            let piece = SCNNode(geometry: Self.shard.copy() as? SCNGeometry)
            piece.geometry?.firstMaterial = MathMat.color(i.isMultiple(of: 3) ? "B1A58D" : "6A6056")
            let angle = Float(i) * 2.4 + rng.range(-0.4, 0.4)
            let width = rng.range(0.022, 0.094)
            let ray = V(cos(angle), 0, sin(angle))
            piece.simdScale = [width, width * 0.22, width * 0.61]
            piece.simdPosition = V(hip.x, 0.034, hip.z) + ray * rng.range(0.09, 0.35)
            piece.castsShadow = false
            world.addChildNode(piece)
            let velocity = ray * rng.range(0.7, 2.3) + V(0, rng.range(0.77, 2.18), 0)
            bodies.append(Body(node: piece, half: piece.simdScale * 0.5, paper: false, bounce: 0.33,
                               position: piece.simdPosition, rotation: piece.simdOrientation,
                               velocity: velocity, spin: V(8, 5, rng.range(-16, 16))))
        }
    }

    // A closed, tapered shard with flat face normals. Different scale ratios
    // yield everything from curled strips of trim to short chips of enamel.
    private static let shard: SCNGeometry = {
        let points: [V] = [[-0.5, -0.5, 0.5], [0.5, 0.15, 0.38], [-0.26, 0.5, 0.48],
                           [-0.5, -0.46, -0.4], [0.45, 0.11, -0.5], [-0.22, 0.46, -0.41]]
        var vertices = [SCNVector3](), normals = [SCNVector3]()
        for face in [[0,1,2], [3,5,4], [0,3,4], [0,4,1], [1,4,5], [1,5,2], [2,5,3], [2,3,0]] {
            let a = points[face[0]], b = points[face[1]], c = points[face[2]]
            let normal = simd_normalize(simd_cross(b - a, c - a))
            vertices += [SCNVector3(a), SCNVector3(b), SCNVector3(c)]
            normals += Array(repeating: SCNVector3(normal), count: 3)
        }
        let uv = Array(repeating: [CGPoint.zero, CGPoint(x: 0.15, y: 0), CGPoint(x: 0, y: 0.08)], count: 8).flatMap { $0 }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: uv)],
                           elements: [SCNGeometryElement(indices: Array(UInt16(0)..<24), primitiveType: .triangles)])
    }()
}
