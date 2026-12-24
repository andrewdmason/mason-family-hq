import SceneKit

/// Ground damage and two displaced plumes, one when the obstacle gives way
/// and one where the runner lands. Use the same clock as the tumbling pieces.
final class BellImpactDust {
    private let root = SCNNode()
    private let sparksNode = SCNNode()
    private let scar = SCNNode(geometry: cracks)
    private var origin = SIMD3<Float>.zero
    private var touchdown: SIMD3<Float>?
    private var puffs = [(node: SCNNode, velocity: SIMD3<Float>, delay: Float)]()

    init() {
        root.name = "impact.dust"
        scar.eulerAngles.x = -.pi / 2
        scar.castsShadow = false
        root.addChildNode(scar)
        root.addChildNode(sparksNode)
        var rng = MathRNG(seed: 785)
        for i in 0..<18 {
            let node = SCNNode(geometry: Self.cloud)
            node.castsShadow = false
            node.constraints = [SCNBillboardConstraint()]
            let a = Float(i) * 2.4
            let v = SIMD3(cos(a), rng.range(0.15, 0.72), sin(a)) * rng.range(0.85, 2.2)
            puffs.append((node, v, i < 9 ? 0 : BellImpact.physicalTime(BellImpact.landing)))
            root.addChildNode(node)
        }
    }

    func strike(_ point: SIMD3<Float>, in world: SCNNode, sparks: Bool, reduced: Bool) {
        origin = point
        touchdown = nil
        scar.isHidden = true
        world.addChildNode(root)
        guard sparks, !reduced else { return }
        let grit = SCNParticleSystem()
        grit.soft()
        grit.birthRate = 400
        grit.emissionDuration = 0.06
        grit.loops = false
        grit.particleSize = 0.012
        grit.particleSizeVariation = 0.006
        grit.particleLifeSpan = 0.33
        grit.particleLifeSpanVariation = 0.21
        grit.stretchFactor = 0.014
        grit.orientationMode = .free
        grit.particleVelocity = 4.6
        grit.particleVelocityVariation = 2.8
        grit.acceleration = SCNVector3(0, -12, 0)
        grit.spreadingAngle = 106
        grit.emittingDirection = SCNVector3(0, 0.55, -1)
        grit.particleColor = MathLookKit.color("FFC360")
        grit.blendMode = .additive
        sparksNode.simdPosition = point
        sparksNode.addParticleSystem(grit)
    }

    func advance(_ time: Float, step: Float, landing: SIMD3<Float>) {
        if touchdown == nil, time >= BellImpact.landing {
            let floor = SIMD3(landing.x, 0.029, landing.z)
            touchdown = floor
            scar.simdPosition = floor
            scar.isHidden = false
        }
        scar.simdScale = SIMD3(repeating: min(1, max(0.04, (time - BellImpact.landing) * 11)))
        for (node, v, delay) in puffs {
            let t = step - delay
            node.isHidden = t <= 0 || t >= 0.72
            if node.isHidden { continue }
            let from = delay == 0 ? origin : touchdown ?? landing
            node.simdPosition = from + v * (t / (0.42 + t)) + SIMD3(0, 0.05, -t)
            node.simdScale = SIMD3(repeating: 0.27 + 2.5 * sqrt(t))
            node.opacity = CGFloat(0.17 * min(1, t * 23) * pow(1 - t / 0.72, 1.8))
        }
    }

    func clear() {
        root.removeFromParentNode()
        sparksNode.removeAllParticleSystems()
    }

    private static let cloud: SCNGeometry = {
        let plane = SCNPlane(width: 1.2, height: 0.88)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        m.diffuse.contents = MathMat.image("chalk-cloud", 160, 160) { cg, _ in
            var rng = MathRNG(seed: 808)
            for _ in 0..<160 {
                let a = rng.range(0, 6.28)
                let r = rng.range(0, 57)
                let d = CGFloat(rng.range(3, 20))
                cg.setFillColor(red: 0.89, green: 0.86, blue: 0.79, alpha: 0.087)
                cg.fillEllipse(in: CGRect(x: 80 + CGFloat(sin(a) * r) - d, y: 80 + CGFloat(cos(a) * r) - d,
                                          width: d * 2, height: d * 2))
            }
        }
        plane.firstMaterial = m
        return plane
    }()

    private static let cracks: SCNGeometry = {
        let plane = SCNPlane(width: 2.82, height: 2.82)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        m.diffuse.contents = MathMat.image("impact-fracture", 512, 512) { cg, _ in
            var rng = MathRNG(seed: 98)
            cg.translateBy(x: 256, y: 256)
            for i in 0..<13 {
                let a = Float(i) * 0.483 + rng.range(-0.2, 0.2)
                var p = CGPoint.zero
                let steps = 4 + rng.int(6)
                for j in 0..<steps {
                    let angle = a + rng.range(-0.61, 0.61)
                    let d = rng.range(14, 28)
                    let q = CGPoint(x: p.x + CGFloat(d * cos(angle)), y: p.y + CGFloat(d * sin(angle)))
                    let path = CGMutablePath()
                    path.move(to: p)
                    path.addLine(to: q)
                    if rng.chance(0.36) {
                        path.addLine(to: CGPoint(x: q.x + CGFloat(d * cos(angle + 1.55)),
                                                 y: q.y + CGFloat(d * sin(angle + 1.55))))
                    }
                    cg.setLineWidth(3.5 - 3 * CGFloat(j) / CGFloat(steps))
                    cg.setStrokeColor(gray: 1, alpha: 0.32)
                    cg.translateBy(x: 1.5, y: 1)
                    cg.addPath(path)
                    cg.strokePath()
                    cg.translateBy(x: -1.5, y: -1)
                    cg.setStrokeColor(gray: 0.01, alpha: 0.88)
                    cg.addPath(path)
                    cg.strokePath()
                    p = q
                }
            }
        }
        plane.firstMaterial = m
        return plane
    }()
}
