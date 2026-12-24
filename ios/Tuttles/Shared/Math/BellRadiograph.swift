import SceneKit
import simd

/// A second, rigid skin for the brief exposure during a crash. Each group in
/// radiograph.blend was modelled in the same bind space as the jersey. The
/// distal pieces have matching fracture surfaces halfway along the shaft.
final class BellRadiograph {
    private let joints: [SCNNode]
    private let skin: [SCNNode]
    private var pieces: [Int: SCNNode] = [:]
    private var offsets: [Int: SIMD3<Float>] = [:]
    private let loose = SCNNode()
    private var start = SIMD3<Float>.zero
    private var separating = false
    private var bone = 0
    private var side: Float = 1
    private var launch: Float = 0

    init(joints: [SCNNode], skin: [SCNNode], bind: [Float]) {
        self.joints = joints
        self.skin = skin
        let plate = BellMesh.node("radiograph", shadows: false)
        for part in plate.childNodes {
            guard let key = part.name?.split(separator: "_").last.flatMap({ Int($0) }),
                  let g = part.geometry?.copy() as? SCNGeometry else { continue }
            let j = key % 100
            let k = j * 3
            part.simdPosition = -SIMD3(bind[k], bind[k+1], bind[k+2])
            part.geometry = g
            part.isHidden = true
            joints[j].addChildNode(part)
            pieces[key] = part
            offsets[key] = part.simdPosition
        }
        loose.name = "radiograph.flight"
    }

    private static let boneLight = light("6AA3CE", "86DFFF")
    private static let stressLight = light("FF863F", "FFB959")

    private static func light(_ base: String, _ glow: String) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = MathLookKit.color(base).shaded(0.38)
        m.emission.contents = MathLookKit.color(glow)
        m.emission.intensity = 1.17
        // Thin, luminous edges keep the bones legible against both dark
        // lockers and sunlit airborne pages, like a backlit radiograph.
        m.shaderModifiers = [.surface: """
        #pragma body
        float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        _surface.emission.rgb *= 0.40 + 2.7 * pow(1.0 - min(1.0, facing), 1.5);
        """]
        return m
    }

    func prepare(under node: SCNNode) {
        // The normal skin hides this shader during the initial scene upload.
        // Include both finishes in the offscreen warm-up before the run.
        for (i, finish) in [Self.boneLight, Self.stressLight].enumerated() {
            guard let geometry = pieces[i]?.geometry?.copy() as? SCNGeometry else { continue }
            geometry.firstMaterial = finish
            let sample = SCNNode(geometry: geometry)
            sample.opacity = i == 0 ? 1 : 0.55
            node.addChildNode(sample)
        }
    }

    func begin(low: Bool, side: Float, speed: Float) {
        self.side = side
        // The L chain starts at 3, the R at 9. The runner faces -Z.
        bone = (side < 0 ? 4 : 10) + (low ? 3 : 0)
        launch = min(2.8, speed * 0.16)
        for (key, piece) in pieces {
            let loaded = key == bone || key == bone + 100 || key == bone + 1
            piece.geometry?.firstMaterial = loaded ? Self.stressLight : Self.boneLight
        }
    }

    /// Match the current animated pose at the instant the joint separates.
    /// Keep the hand/foot and the broken end together as one tumbling mass.
    private func split(in world: SCNNode) {
        let joint = joints[bone], tip = joints[bone + 1]
        let end = tip.simdConvertPosition(.zero, to: world)
        start = simd_mix(joint.simdConvertPosition(.zero, to: world), end, SIMD3(repeating: 0.82))
        world.addChildNode(loose)
        loose.simdPosition = start
        loose.opacity = 1
        loose.simdOrientation = simd_quatf(angle: 0, axis: [0,1,0])
        for key in [bone + 100, bone + 1] {
            guard let piece = pieces[key] else { continue }
            let transform = piece.simdConvertTransform(matrix_identity_float4x4, to: loose)
            loose.addChildNode(piece)
            piece.simdTransform = transform
        }
        separating = true
    }

    private func join() {
        guard separating else { return }
        for key in [bone + 100, bone + 1] {
            guard let piece = pieces[key] else { continue }
            let joint = joints[key % 100]
            joint.addChildNode(piece)
            piece.simdTransform = matrix_identity_float4x4
            piece.simdPosition = offsets[key]!
        }
        loose.removeFromParentNode()
        separating = false
    }

    private func expose(_ amount: Float) {
        for mesh in skin {
            mesh.isHidden = amount >= 1
            mesh.opacity = CGFloat(1 - amount)
        }
        for piece in pieces.values {
            piece.isHidden = amount <= 0
            piece.opacity = CGFloat(amount)
        }
    }

    func reset() {
        join()
        expose(0)
    }

    /// Applied after clip sampling so the saved rig never accumulates a pose.
    func tumble(time t: Float, flight u: Float, recover: Float, low: Bool, world: SCNNode) {
        let load = min(1, t * 11) * (1 - recover)
        joints[0].simdPosition.y = 0.502 - 0.224 * recover
        func pose(_ index: Int, _ pitch: Float, _ twist: Float, _ tilt: Float) {
            let q = simd_quatf(angle: twist, axis: [0,1,0]) * simd_quatf(angle: tilt, axis: [0,0,1])
                * simd_quatf(angle: pitch, axis: [1,0,0])
            joints[index].simdOrientation = simd_slerp(joints[index].simdOrientation, q, load)
        }
        let curl = sin(Float.pi * u)
        let jolt = max(0, 1 - abs(t - 0.67) * 11)
        pose(0, 0, 0, 0)
        pose(1, 0.12 + (low ? 0.63 : -0.26) * curl + 0.21 * jolt, -0.2 * side * curl, 0)
        pose(2, 0.29 * curl + 0.35 * jolt, 0.28 * side, 0.14)
        for k in [3, 9] {
            let s: Float = k == 3 ? 1 : -1
            let whip = sin(u * 5.3 + s * side)
            pose(k, -0.74 * curl + 1.1 * whip * curl, s * 0.2, s * (0.82 + 0.6 * curl + 0.18 * jolt))
            pose(k+1, -0.31 - 0.78 * curl * (1 - whip), 0, 0)
            pose(k+2, 0.36 * whip, 0, 0)
            pose(k+3, -0.24 - 0.66 * curl + 0.57 * s * curl - 0.23 * jolt, 0, 0.26 * s)
            pose(k+4, 0.31 + (0.88 + s * 0.71) * curl + 0.3 * jolt, 0, 0)
            pose(k+5, -0.16 + 0.19 * whip, 0, 0)
        }
        expose(max(0, min(1, (t - 0.074) / 0.085, (1.035 - t) / 0.1)))
        guard t >= 0.22, t < 0.93 else { join(); return }
        if !separating { split(in: world) }
        let dt = t - 0.22
        let r = min(1, max(0, (t - 0.72) / 0.21))
        let back = r * r * (3 - 2 * r)
        var p = start + SIMD3(side * 1.01, 2.15 - 9.2 * dt, -launch * 0.72) * dt
        if p.y < 0.095 { p.y = 0.095 + (0.095 - p.y) * 0.12 }
        let target = joints[bone+1].simdConvertPosition(.zero, to: world)
        loose.simdPosition = simd_mix(p, target, SIMD3(repeating: back))
        loose.simdOrientation = simd_quatf(angle: dt * 14 * side, axis: simd_normalize(SIMD3(1, 0.4, side)))
        loose.opacity = CGFloat(1 - back)
    }
}
