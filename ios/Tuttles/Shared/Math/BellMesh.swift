import Foundation
import SceneKit

/// BLM1 is the static export from scripts/after-the-bell/bell.py. Each material
/// has a single interleaved buffer. Cloning a prop shares all GPU resources.
enum BellMesh {
    private static let folder = MathAssets.folder.appending(path: "bell")
    private static let lock = NSRecursiveLock()
    private static var models: [String: SCNNode] = [:]
    private static var materials: [String: SCNMaterial] = [:]
    private static var pictures: [String: PlatformImage] = [:]

    static func image(_ name: String) -> PlatformImage? {
        lock.lock()
        defer { lock.unlock() }
        if let image = pictures[name] { return image }
        let image = PlatformImage(contentsOfFile: folder.appending(path: name).path)
        pictures[name] = image
        return image
    }

    static func node(_ name: String, shadows: Bool = true) -> SCNNode {
        lock.lock()
        defer { lock.unlock() }
        if models[name] == nil {
            guard let data = try? Data(contentsOf: folder.appending(path: name + ".bell"), options: .mappedIfSafe),
                  let source = decode(data) else {
                assertionFailure("Missing or corrupt Blender export: \(name)")
                return SCNNode()
            }
            source.name = name
            models[name] = source
        }
        let copy = models[name]!.clone()
        if !shadows {
            for part in copy.childNodes { part.castsShadow = false }
        }
        return copy
    }

    private static func decode(_ data: Data) -> SCNNode? {
        var pos = 0
        func uint() -> Int {
            defer { pos += 4 }
            return data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: pos, as: UInt32.self).littleEndian) }
        }
        guard data.count >= 8, uint() == 0x314d4c42 else { return nil }
        let count = uint()
        let root = SCNNode()
        for _ in 0..<count {
            guard pos + 56 <= data.count else { return nil }
            let name = String(decoding: data[pos..<(pos + 48)].prefix { $0 != 0 }, as: UTF8.self)
            pos += 48
            let n = uint(), indices = uint()
            let stride = 48
            let end = pos + n * stride
            guard n > 0, indices % 3 == 0, end + indices * 4 <= data.count else { return nil }
            let vertices = data.subdata(in: pos..<end)
            pos = end + indices * 4
            func source(_ semantic: SCNGeometrySource.Semantic, _ offset: Int, _ size: Int) -> SCNGeometrySource {
                SCNGeometrySource(data: vertices, semantic: semantic, vectorCount: n, usesFloatComponents: true,
                                  componentsPerVector: size, bytesPerComponent: 4, dataOffset: offset, dataStride: stride)
            }
            let faces = SCNGeometryElement(data: data.subdata(in: end..<pos), primitiveType: .triangles,
                                           primitiveCount: indices / 3, bytesPerIndex: 4)
            let g = SCNGeometry(sources: [source(.vertex, 0, 3), source(.normal, 12, 3),
                                          source(.texcoord, 24, 2), source(.color, 32, 4)], elements: [faces])
            g.firstMaterial = material(name)
            let node = SCNNode(geometry: g)
            node.name = name
            root.addChildNode(node)
        }
        return pos == data.count ? root : nil
    }

    private struct Finish {
        let bump: String
        let metres: Float
        let depth: CGFloat
        let roughness: CGFloat
        let metal: CGFloat
        init(_ bump: String, _ metres: Float, _ depth: CGFloat, _ roughness: CGFloat, _ metal: CGFloat = 0) {
            self.bump = bump
            self.metres = metres
            self.depth = depth
            self.roughness = roughness
            self.metal = metal
        }
    }

    private static let finishes: [String: Finish] = [
        "enamel": Finish("paint", 0.74, 0.35, 0.35, 0.16),
        "steel": Finish("brushed", 0.6, 0.38, 0.28, 0.75),
        "brass": Finish("brushed", 0.28, 0.22, 0.23, 0.72),
        "wood": Finish("oak", 1.8, 0.64, 0.51),
        "fabric": Finish("weave", 0.24, 0.55, 0.89),
        "plastic": Finish("paint", 0.6, 0.14, 0.37),
        "rubber": Finish("grain", 0.4, 0.56, 0.75),
        "paper": Finish("grain", 0.36, 0.15, 0.88),
        "concrete": Finish("grain", 1.8, 0.75, 0.84),
        "terrazzo": Finish("stone", 1.45, 0.29, 0.25),
        "plaster": Finish("grain", 0.97, 0.5, 0.76),
        "brick": Finish("brick", 1.2, 0.8, 0.85),
        "glass": Finish("rain", 1.3, 0.32, 0.11, 0.5),
        "chalk": Finish("grain", 0.9, 0.46, 0.78),
        "tile": Finish("tile", 2.4, 0.8, 0.25),
        "water": Finish("ripple", 2.7, 0.9, 0.12, 0.34),
        "grass": Finish("grain", 1.8, 0.97, 0.92),
        "asphalt": Finish("stone", 1.6, 0.92, 0.78),
        "ceramic": Finish("paint", 0.8, 0.1, 0.22)
    ]

    private static func material(_ name: String) -> SCNMaterial {
        if let hit = materials[name] { return hit }
        let parts = name.split(separator: "_")
        let kind = String(parts.first ?? "")
        let color = MathLookKit.color(String(parts.last ?? "ffffff"))
        let m = SCNMaterial()
        m.name = name
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = 0.65
        if let finish = finishes[kind] {
            func texture(_ slot: SCNMaterialProperty, _ suffix: String, _ intensity: CGFloat) {
                slot.contents = image("surface-\(finish.bump)-\(suffix).jpg")
                slot.contentsTransform = SCNMatrix4MakeScale(SCNFloat(1 / finish.metres), SCNFloat(1 / finish.metres), 1)
                slot.wrapS = .repeat
                slot.wrapT = .repeat
                slot.minificationFilter = .linear
                slot.mipFilter = .linear
                slot.maxAnisotropy = 4
                slot.intensity = intensity
            }
            texture(m.normal, "n", finish.depth)
            texture(m.multiply, "a", 1)
            texture(m.roughness, "r", finish.roughness)
            m.metalness.contents = finish.metal
        } else if kind == "lamp" || kind == "window" {
            m.emission.contents = color
            m.emission.intensity = kind == "lamp" ? 1.65 : 1.05
            m.roughness.contents = 0.18
        }
        materials[name] = m
        return m
    }
}
