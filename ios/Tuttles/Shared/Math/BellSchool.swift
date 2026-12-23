import Foundation
import QuartzCore
import SceneKit

/// The first and second visits share the same geometry. In particular the dent
/// and the tear in the banner stay in exactly the same place.
enum BellSchool {
    private static func artwork(_ name: String, normal: String? = nil, roughness: String? = nil,
                                matte: CGFloat = 0.72, light: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.name = name
        m.lightingModel = .physicallyBased
        func texture(_ slot: SCNMaterialProperty, _ suffix: String) {
            slot.contents = BellMesh.image("school-\(suffix).jpg")
            slot.mipFilter = .linear
            slot.maxAnisotropy = 4
        }
        texture(m.diffuse, name)
        if let normal { texture(m.normal, normal) }
        if let roughness { texture(m.roughness, roughness) }
        else { m.roughness.contents = matte }
        if light > 0 {
            texture(m.emission, name)
            m.emission.intensity = light
        }
        return m
    }

    static func dress(_ name: String, after: Bool = false) -> SCNNode {
        let module = BellMesh.node(name, shadows: false)
        for child in module.childNodes {
            let mat: SCNMaterial
            switch child.name {
            case "custom_9B9582":
                mat = artwork(after ? "again" : "floor", normal: "floor-n", roughness: "floor-r",
                              light: after ? 0.06 : 0.25)
            case "custom_CCE8F5":
                mat = artwork(after ? "void" : "glass", normal: "glass-n", matte: 0.14, light: after ? 0.22 : 1.88)
            case "custom_305979":
                mat = artwork("locker", normal: "locker-n", matte: 0.33)
                mat.metalness.contents = 0.18
            case "custom_18314A":
                mat = artwork("banner", light: 0.14)
                mat.isDoubleSided = true
            case "custom_24362F": mat = artwork(after ? "rooms-again" : "rooms", light: 0.24)
            case "custom_DBD2B8": mat = artwork(after ? "posters-again" : "posters")
            case "custom_51504B": mat = artwork("road", roughness: "road-r")
            case "custom_AFCDD0": mat = poolSurface(wall: false)
            case "custom_79989F": mat = poolSurface(wall: true)
            case "custom_A4977B":
                mat = artwork("lunch", normal: "lunch-n", roughness: "lunch-r")
            case "custom_172B2A": mat = artwork("desks", light: 0.11)
            case "custom_172B29": mat = artwork("lines", light: 0.22)
            case "custom_263E37": mat = artwork("blackboard", light: 0.39)
            case "custom_79563C": mat = artwork("books", light: 0.07)
            case "custom_5D1F20": mat = artwork("carpet")
            case "custom_A58251": mat = artwork("court", normal: "court-n", matte: 0.26)
            case "custom_592622": mat = artwork("red", normal: "court-n", matte: 0.21, light: 0.1)
            case "custom_131414": mat = artwork(after ? "score-late" : "score", light: 1.23)
            case let key? where key.hasPrefix("lamp_FFF4"):
                mat = SCNMaterial()
                let lamp = MathLookKit.color(after ? "9dc5cf" : "fff5d1")
                mat.lightingModel = .physicallyBased
                mat.diffuse.contents = lamp
                mat.emission.contents = lamp
                mat.emission.intensity = after ? 0.97 : 3.15
            case "window_FFE8C3" where after:
                mat = artwork("void", normal: "glass-n", light: 0.28)
            default: continue
            }
            // Material slots belong to the geometry, which the loader shares.
            // Copy only its header, leaving the vertex and index buffers shared.
            child.geometry = child.geometry?.copy() as? SCNGeometry
            child.geometry?.firstMaterial = mat
        }
        return module
    }

    /// Caustics drift across the grout and lane marks independently of their UVs.
    private static func poolSurface(wall: Bool) -> SCNMaterial {
        let m = artwork(wall ? "pool-wall" : "pool", normal: "pool-n", matte: 0.28)
        m.emission.contents = BellMesh.image("school-caustic.jpg")
        m.emission.wrapS = .repeat
        m.emission.wrapT = .repeat
        m.emission.mipFilter = .linear
        m.emission.intensity = wall ? 0.61 : 0.24
        let drift = CABasicAnimation(keyPath: "contentsTransform")
        drift.fromValue = NSValue(scnMatrix4: SCNMatrix4Identity)
        drift.toValue = NSValue(scnMatrix4: SCNMatrix4MakeTranslation(1, 1, 0))
        drift.duration = wall ? 13 : 19
        drift.repeatCount = .infinity
        m.emission.addAnimation(drift, forKey: "caustic")
        return m
    }

    static func courtyard(_ variant: Int) -> SCNNode {
        let n = dress("schoolYard")
        if variant == 0 {
            n.add(MathProps.bench(), 4.46, 0, -9, ry: -.pi / 2)
        } else {
            n.add(MathProps.bus(), -5.6, 0, variant == 1 ? -14 : -8)
        }
        return n
    }

    static func office(_ variant: Int) -> SCNNode {
        let n = dress("schoolOffice", after: true)
        let sign = MathMat.sign(variant == 0 ? "NOW SERVING    3" : "NOW SERVING    4",
                                ink: "f8683d", paper: "1f1613", width: 512, height: 128,
                                glow: 1.12, font: "Menlo-Bold")
        n.add(BellProps.panel(sign, width: 3.19, height: 0.76), 0, 4.47, -13.89)
        return n
    }

    static func clock(backwards: Bool) -> SCNNode {
        let clock = BellMesh.node("schoolClock", shadows: false)
        let hand = BellMesh.node("schoolSecond", shadows: false)
        clock.add(hand, 0, 0, 0.1)
        let angle: CGFloat = (backwards ? 1 : -1) * .pi / 30
        hand.runAction(.repeatForever(.sequence([
            .rotateBy(x: 0, y: 0, z: angle, duration: 0.1), .wait(duration: 0.9)
        ])))
        return clock
    }

    static func hallwayLive(_ tile: MathTile, wrong: Bool) {
        if tile.startsVisit || tile.index == 0 {
            tile.node.addChildNode(dress("schoolBanner"))
        }
        for z: Float in [-4, -12, -20] {
            tile.node.add(clock(backwards: wrong), 4.04, 3.13, z, ry: -.pi / 2)
        }
    }
}
