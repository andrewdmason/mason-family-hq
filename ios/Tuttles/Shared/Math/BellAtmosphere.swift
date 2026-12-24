import Foundation
import SceneKit

/// Local effects follow distance, not a repeating tile animation. They never
/// participate in hit testing, obstacle selection or the question clock.
final class BellAtmosphere {
    private let airplane = BellProps.plane().scaled(1.34)
    private let page = BellMesh.node("page", shadows: false)
    private let corner = BellMesh.node("pageTip", shadows: false)
    private let rain = SCNParticleSystem()
    private let runnerShadow = contact()
    private let teacherShadow = contact()
    private let dust = SCNParticleSystem()
    private let dustSource = SCNNode()
    private var visit: Float = 0
    private var zone = -1
    private var bursts = [SCNNode]()
    private var nextBurst = 0
    private var banks: [Int: [(lamp: SCNNode, d: Float)]] = [:]
    private var shafts: [Int: [(SCNNode, Float)]] = [:]
    private var lastBank: Int?
    private var rightFoot = false

    init(world: SCNNode) {
        airplane.isHidden = true
        world.addChildNode(airplane)
        page.addChildNode(corner)
        page.isHidden = true
        page.eulerAngles.y = -0.46
        world.addChildNode(page)
        rain.soft()
        rain.emitterShape = SCNBox(width: 9, height: 3, length: 17, chamferRadius: 0)
        rain.particleLifeSpan = 0.6
        rain.particleSize = 0.012
        rain.stretchFactor = 0.012
        rain.orientationMode = .free
        rain.emittingDirection = SCNVector3(-0.23, -1, 0.08)
        rain.particleVelocity = 8
        rain.particleVelocityVariation = 1.3
        rain.particleColor = PlatformColor(white: 1, alpha: 0.42)
        rain.isLocal = false
        rain.birthRate = 0
        dustSource.addParticleSystem(rain)
        world.addChildNode(runnerShadow)
        world.addChildNode(teacherShadow)
        dust.soft()
        dust.emitterShape = SCNBox(width: 5.6, height: 3, length: 9, chamferRadius: 0)
        dust.particleLifeSpan = 1.4
        dust.particleSize = 0.018
        dust.particleSizeVariation = 0.008
        dust.isLocal = false
        dust.particleVelocity = 0.12
        dust.spreadingAngle = 100
        dust.particleColor = PlatformColor(red: 1, green: 0.85, blue: 0.58, alpha: 0.48)
        dust.blendMode = .additive
        dustSource.addParticleSystem(dust)
        world.addChildNode(dustSource)
        for _ in 0..<8 {
            let emitter = SCNNode()
            world.addChildNode(emitter)
            bursts.append(emitter)
        }
    }

    private static func contact() -> SCNNode {
        let shadow = SCNPlane(width: 1.08, height: 1.85)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = SCNParticleSystem.dot
        m.multiply.contents = PlatformColor.black
        m.writesToDepthBuffer = false
        m.blendMode = .alpha
        shadow.firstMaterial = m
        let node = SCNNode(geometry: shadow)
        node.eulerAngles.x = -.pi / 2
        node.castsShadow = false
        return node
    }

    func enter(_ index: Int, at distance: Float) {
        zone = index
        visit = distance
        airplane.isHidden = true
        rain.birthRate = index == 1 ? 460 : 0
        page.isHidden = true
        dust.birthRate = index == 0 || index == 4 ? 70 : 0
    }

    func dress(_ tile: MathTile) {
        guard tile.zone == 0 || tile.zone == 5 else { return }
        let origin = Float(tile.index) * MathZone.tileLength
        var row = [(SCNNode, Float)]()
        for (j, key) in ["lamp_FFF4CC", "lamp_FFF4CD", "lamp_FFF4CE"].enumerated() {
            let z = 4 + Float(j) * 8
            if let lamp = tile.node.childNode(withName: key, recursively: true) {
                row.append((lamp, origin + z))
            }
            guard tile.zone == 0 else { continue }
            let shaft = SCNNode(geometry: Self.light)
            shaft.castsShadow = false
            tile.node.add(shaft, 0, 0, 1 - z)
            shafts[tile.index, default: []].append((shaft, origin + z))
        }
        banks[tile.index] = row
    }

    func retire(_ tile: MathTile) {
        banks[tile.index] = nil
        shafts[tile.index] = nil
    }

    /// A soft wedge of light angled along the same ray as the window bake.
    /// The bars fade toward the floor, with a little dust between them.
    private static let light: SCNGeometry = {
        let p = [SCNVector3(-4.14, 4.65, 0), SCNVector3(-4.14, 1.12, 0),
                 SCNVector3(4.1, -2.91, 3.54), SCNVector3(4.1, 0.61, 3.54)]
        let uv = [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1), CGPoint(x: 1, y: 0)]
        let g = SCNGeometry(sources: [.init(vertices: p), .init(textureCoordinates: uv)],
                            elements: [.init(indices: [Int16(0), 1, 2, 0, 2, 3], primitiveType: .triangles)])
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.isDoubleSided = true
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.diffuse.contents = MathMat.image("bell-shaft", 128, 128) { cg, _ in
            for y in 0..<128 {
                let v = CGFloat(y) / 128
                let edge = min(1, sin(.pi * v) * 3)
                let bar = 1 - 0.86 * exp(-pow((v - 0.55) * 34, 2))
                for x in 0..<128 {
                    let t = CGFloat(x) / 128
                    let a = 0.21 * (1 - t) * edge * bar
                    cg.setFillColor(red: 1, green: 0.86, blue: 0.62, alpha: a)
                    cg.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        g.firstMaterial = m
        return g
    }()

    func update(d: Float, x: Float, y: Float, ground: Float, teacher: SIMD3<Float>, danger: Float, running: Bool) {
        runnerShadow.simdPosition = [x, ground + 0.022, -d]
        runnerShadow.opacity = CGFloat(0.64 / (1 + max(0, y - ground) * 1.9))
        teacherShadow.simdPosition = [teacher.x, 0.024, teacher.z]
        teacherShadow.opacity = 0.56
        dustSource.simdPosition = [-0.8, 2.1, -d - 7]
        if !page.isHidden && d > -page.simdPosition.z + 6 { page.isHidden = true }
        guard running else { return }
        for row in shafts.values {
            for (shaft, at) in row {
                let distance = at - d
                shaft.isHidden = distance < -4 || distance > 26
                if !shaft.isHidden { shaft.opacity = CGFloat(min(1, (26 - distance) / 16)) }
            }
        }
        if zone == 0 || zone == 5 {
            let progress = (d - visit - 9) / 23
            airplane.isHidden = !(0...1).contains(progress)
            if !airplane.isHidden {
                // On the return trip the nose still points along the original
                // flight path. Only the parameter runs backwards.
                let t = zone == 0 ? progress : 1 - progress
                let curl = sin(t * .pi)
                airplane.simdPosition = [6.3 * t - 3.15, 3.45 - t + 0.21 * curl, -visit - 34 - 2.3 * t]
                airplane.simdEulerAngles = [-0.12, -1.23, 0.32 * cos(t * 7)]
                let backlight = max(0, 1 - abs(t - 0.36) * 8)
                for part in airplane.childNodes {
                    part.geometry?.firstMaterial?.emission.intensity = CGFloat(0.12 + (zone == 0 ? 0.85 : 0.25) * backlight)
                }
            }
            if danger > 0.48 {
                let bank = Int((d + 4) / 8)
                if lastBank != bank {
                    for lamps in banks.values {
                        for (lamp, location) in lamps where location <= d && !lamp.isHidden {
                            lamp.isHidden = true
                        }
                    }
                    lastBank = bank
                }
            }
        }
    }

    func footstep(x: Float, y: Float, d: Float, landing: Bool = false) {
        rightFoot.toggle()
        // A folded corner catches the wake of a landing and falls back in
        // two beats. The page is flat and never resembles a solid hazard.
        if landing, y < 0.05, [0, 4, 5, 9, 10].contains(zone) {
            page.simdPosition = [x + (x > 0 ? -0.72 : 0.72), 0.025, -d - 0.7]
            page.isHidden = false
            corner.removeAllActions()
            corner.eulerAngles.x = 0
            corner.runAction(.sequence([
                .rotateBy(x: 1.12, y: 0, z: 0, duration: 0.07),
                .rotateBy(x: -0.97, y: 0, z: 0, duration: 0.11),
                .rotateBy(x: 0.13, y: 0, z: 0, duration: 0.05),
                .rotateBy(x: -0.28, y: 0, z: 0, duration: 0.12)
            ]))
        }
        guard zone == 0 || zone == 1 || zone == 8 else { return }
        burst([x + (rightFoot ? 0.1 : -0.1), y + 0.04, -d], chalk: false, strong: landing)
    }

    func chalk(x: Float, d: Float) { burst([x, 0.12, -d], chalk: true, strong: true) }

    private func burst(_ point: SIMD3<Float>, chalk: Bool, strong: Bool) {
        let emitter = bursts[nextBurst]
        nextBurst = (nextBurst + 1) % bursts.count
        emitter.removeAllParticleSystems()
        emitter.simdPosition = point
        let p = SCNParticleSystem()
        p.soft()
        p.birthRate = strong ? 168 : 78
        p.emissionDuration = 0.045
        p.loops = false
        p.particleLifeSpan = chalk ? 0.43 : 0.24
        p.particleSize = chalk ? 0.14 : 0.018
        p.particleSizeVariation = p.particleSize * 0.36
        p.emittingDirection = SCNVector3(0, 1, chalk ? 0 : 0.95)
        p.particleVelocity = strong ? 2.6 : 1.7
        p.particleVelocityVariation = 0.68
        p.spreadingAngle = chalk ? 86 : 48
        p.acceleration = SCNVector3(0, chalk ? -1.2 : -12, 0)
        p.particleColor = PlatformColor(white: 1, alpha: chalk ? 0.21 : 0.41)
        p.blendMode = chalk ? .alpha : .additive
        emitter.addParticleSystem(p)
    }
}
