import Foundation
import SceneKit
import simd

/// Original weighted cast exported by scripts/after-the-bell/characters.py.
/// All pieces share a bind pose. Head variants share the same student and adult skeleton.
final class BellCharacter {
    struct Clip: Decodable {
        let duration: Float
        let keys: [[Float]]
    }

    private struct Library: Decodable {
        let parts: [String: [Int]]
        let parents: [Int]
        let rest: [Float]
        let clips: [String: Clip]
    }

    private struct Part {
        let geometry: SCNGeometry
        let weights: SCNGeometrySource
        let indices: SCNGeometrySource
    }

    private static let folder = MathAssets.folder.appending(path: "bell")
    private static let library: Library = {
        do {
            return try JSONDecoder().decode(Library.self, from: Data(contentsOf: folder.appending(path: "characters.json")))
        } catch { preconditionFailure("Missing school rig: \(error)") }
    }()

    // Per mesh, vertex records (position/normal/UV), followed by packed
    // pairs of joint weights and indices. Skinning needs tightly packed data.
    private static let parts: [String: Part] = {
        guard let data = try? Data(contentsOf: folder.appending(path: "characters.bin")) else {
            preconditionFailure("Missing characters.bin")
        }
        return library.parts.mapValues { spec in
            let start = spec[0], count = spec[1], length = spec[2]
            let end = start + count * 44
            let positionsEnd = start + count * 32
            let weightsEnd = positionsEnd + count * 8
            let vertices = data.subdata(in: start..<positionsEnd)
            let weights = data.subdata(in: positionsEnd..<weightsEnd)
            let indices = data.subdata(in: weightsEnd..<end)
            func source(_ semantic: SCNGeometrySource.Semantic, _ offset: Int, _ width: Int) -> SCNGeometrySource {
                return SCNGeometrySource(data: vertices, semantic: semantic, vectorCount: count,
                                         usesFloatComponents: true, componentsPerVector: width,
                                         bytesPerComponent: 4, dataOffset: offset, dataStride: 32)
            }
            let faces = SCNGeometryElement(data: data.subdata(in: end..<(end + 2 * length)), primitiveType: .triangles,
                                           primitiveCount: length / 3, bytesPerIndex: 2)
            let mesh = SCNGeometry(sources: [source(.vertex, 0, 3), source(.normal, 12, 3), source(.texcoord, 24, 2)],
                                   elements: [faces])
            let w = SCNGeometrySource(data: weights, semantic: .boneWeights, vectorCount: count,
                                    usesFloatComponents: true, componentsPerVector: 2,
                                    bytesPerComponent: 4, dataOffset: 0, dataStride: 8)
            let b = SCNGeometrySource(data: indices, semantic: .boneIndices, vectorCount: count,
                                    usesFloatComponents: false, componentsPerVector: 2,
                                    bytesPerComponent: 2, dataOffset: 0, dataStride: 4)
            return Part(geometry: mesh, weights: w, indices: b)
        }
    }()

    private let turn: SCNNode
    private var look: MathLook
    private var joints: [SCNNode] = []
    private var rest: [SIMD3<Float>] = []
    private let meshes: [SCNNode]
    private let crowd: Bool
    private let adult: Bool
    private var inverse: [NSValue] = []
    private var from: [simd_quatf] = []
    private var oldHeight: Float = 0
    private var prefix = ""
    var lean: Float = 0
    private var landing = false

    init(under turn: SCNNode, look: MathLook, height: Float, crowd: Bool) {
        self.crowd = crowd
        self.look = look
        self.turn = turn
        adult = height >= 1.58
        turn.simdScale = SIMD3(repeating: height)
        meshes = [SCNNode(), SCNNode()]
        for mesh in meshes {
            turn.addChildNode(mesh)
            mesh.castsShadow = !crowd
        }
        if !crowd { attach("hero") }
    }

    private func attach(_ group: String) {
        prefix = group
        if group == "hero" || group == "crowd" { buildSkeleton() }
        paint(look)
    }

    private func buildSkeleton() {
        guard joints.isEmpty else { return }
        let lib = Self.library
        let world = lib.parents.indices.map { i in
            SIMD3(lib.rest[i * 3], lib.rest[i * 3 + 1], lib.rest[i * 3 + 2])
        }
        rest = lib.parents.enumerated().map { i, p in p < 0 ? world[i] : world[i] - world[p] }
        inverse = world.map { NSValue(scnMatrix4: SCNMatrix4MakeTranslation(SCNFloat(-$0.x), SCNFloat(-$0.y), SCNFloat(-$0.z))) }
        joints = world.map { _ in SCNNode() }
        for (i, p) in lib.parents.enumerated() {
            (p < 0 ? turn : joints[p]).addChildNode(joints[i])
            joints[i].simdPosition = rest[i]
        }
    }

    // The back of the student uniform was unwrapped into the right 3/8
    // of the palette. Keep the saved shirt dye under the woven detailing.
    private static func jersey(_ cg: CGContext, dye: PlatformColor) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x: 640, y: 0)
        cg.clip(to: CGRect(x: 0, y: 0, width: 384, height: 256))
        let shades = [0.64, 0.99, 1.06, 0.95, 0.84, 1.04, 0.74].map { dye.shaded($0).cgColor }
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shades as CFArray,
                              locations: [0, 0.20, 0.45, 0.62, 0.73, 0.80, 1]) {
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
        }
        // The near-black top needs light thread, ivory and yellow need dark.
        let ink = (dye.hsba?.b ?? 0) > 0.92 && (dye.rgba.g > 0.8) ? PlatformColor.black : .white
        func printMark(_ word: String, at y: CGFloat, size: CGFloat, opacity: CGFloat) {
            let font = PlatformFont(name: "AvenirNextCondensed-Heavy", size: size) ?? .systemFont(ofSize: size, weight: .heavy)
            let text = NSAttributedString(string: word, attributes: [
                .font: font, .kern: 1, .foregroundColor: ink.withAlphaComponent(opacity)
            ])
            text.draw(at: CGPoint(x: 192 - text.size().width / 2, y: y))
        }
        printMark("OTTERS", at: 65, size: 15, opacity: 0.75)
        printMark("101", at: 80, size: 37, opacity: 0.48)
        cg.saveGState()
        cg.translateBy(x: -152, y: 2)
        printMark("O", at: 65, size: 22, opacity: 0.8)
        cg.restoreGState()
        cg.setFillColor(ink.withAlphaComponent(0.38).cgColor)
        for x: CGFloat in [98, 286] {
            cg.fill(CGRect(x: x - 1, y: 44, width: 2, height: 208))
        }
        cg.setFillColor(ink.withAlphaComponent(0.19).cgColor)
        cg.fill(CGRect(x: 0, y: 227, width: 384, height: 2))
        cg.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.14)
        for x in stride(from: 0, to: 384, by: 2) {
            cg.fill(CGRect(x: CGFloat(x), y: 0, width: 0.6, height: 256))
        }
        cg.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.05)
        for y in stride(from: 0, to: 256, by: 3) {
            cg.fill(CGRect(x: 0, y: CGFloat(y), width: 384, height: 0.7))
        }
    }

    private static func palette(_ look: MathLook, uniform: Bool) -> PlatformImage {
        var colors = [look.hair, look.skin, look.top, look.bottom, look.shoes,
                      "191917", "ede9dd", "b78a48", "914e42", "331e1b"].map(MathLookKit.color)
        for i in colors.indices {
            switch look.finish {
            case .gold: colors[i] = MathLookKit.color("e4b342")
            case .chrome: colors[i] = MathLookKit.color("bbc9d6")
            case .ghost: colors[i] = MathLookKit.color("c9e7ef")
            case .shadow: colors[i] = i == 9 ? .white : MathLookKit.color("111222")
            case .negative:
                let (r,g,b,_) = colors[i].rgba
                colors[i] = PlatformColor(red: 1-r, green: 1-g, blue: 1-b, alpha: 1)
            case .normal, .neon: break
            }
        }
        let scale: CGFloat = uniform ? 8 : 1
        return PlatformImage.painted(CGSize(width: 128 * scale, height: 32 * scale), opaque: true) { cg in
            if uniform { jersey(cg, dye: colors[2]) }
            cg.scaleBy(x: scale, y: scale)
            for (i, color) in colors.enumerated() {
                let shades = [color.shaded(1.32).cgColor, color.cgColor, color.shaded(0.34).cgColor] as CFArray
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shades,
                                                locations: [0, 0.32, 1]) else { continue }
                cg.saveGState()
                cg.clip(to: CGRect(x: i*8, y: 0, width: 8, height: 32))
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 32), options: [])
                cg.restoreGState()
            }
        }
    }

    func paint(_ look: MathLook) {
        self.look = look
        guard !prefix.isEmpty else { return }
        let style = MathLook.heads.firstIndex(of: look.head) ?? 0
        let keys = [prefix + (adult ? "Adult" : "Student"), prefix + String(style)]
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Self.palette(look, uniform: !adult && !crowd)
        m.diffuse.mipFilter = crowd ? .none : .linear
        m.roughness.contents = 0.72
        switch look.finish {
        case .gold, .chrome:
            m.metalness.contents = 0.82
            m.roughness.contents = 0.26
            m.emission.contents = PlatformColor(white: 0.16, alpha: 1)
        case .ghost:
            m.transparency = 0.55
            m.emission.contents = PlatformColor(white: 0.32, alpha: 1)
        case .neon: m.emission.contents = m.diffuse.contents
        default: break
        }
        for (i, key) in keys.enumerated() {
            guard let part = Self.parts[key] else { continue }
            let mesh = part.geometry.copy() as! SCNGeometry
            mesh.materials = [m]
            meshes[i].skinner = nil
            meshes[i].geometry = mesh
            if prefix == "hero" || prefix == "crowd" {
                meshes[i].skinner = SCNSkinner(baseGeometry: mesh, bones: joints, boneInverseBindTransforms: inverse,
                                              boneWeights: part.weights, boneIndices: part.indices)
            }
        }
    }

    func makeRadiograph() -> BellRadiograph? {
        guard !crowd, !adult else { return nil }
        return BellRadiograph(joints: joints, skin: meshes, bind: Self.library.rest)
    }

    func duration(_ name: String) -> Float? { Self.library.clips[name]?.duration }

    func start(from previous: String, to next: String) {
        landing = next == "sprint" && (previous == "fall" || previous == "jump")
        guard !joints.isEmpty else { return }
        from = joints.map { $0.simdOrientation }
        oldHeight = joints[0].simdPosition.y - rest[0].y
    }

    func sample(_ name: String, time: Float, mix: Float) {
        guard let clip = Self.library.clips[name] else { return }
        // A stationary bystander or a whole room of seated copies uses
        // the pose baked by Blender, with no joints or animation updates.
        if crowd {
            let frozen = name == "sit" || name == "static"
            let group = frozen ? name : "crowd"
            if prefix != group { attach(group) }
            if frozen { return }
        }
        let t = max(0, min(1, time / clip.duration)) * Float(clip.keys.count - 1)
        let i = min(Int(t), clip.keys.count - 2)
        let a = clip.keys[i], b = clip.keys[i+1]
        let f = t - Float(i)
        let offset = a[0] + f * (b[0] - a[0])
        // The simulation owns the feet and takeoff clock. Compress the
        // knees and hips in local space as the first stance foot loads.
        let impact: Float = landing ? sin(min(1, time / 0.21) * .pi) : 0
        if time >= 0.21 { landing = false }
        joints[0].simdPosition.y = rest[0].y + oldHeight + mix * (offset - oldHeight) - 0.042 * impact
        for j in joints.indices {
            let k = 1 + j * 4
            let p = simd_quatf(ix: a[k], iy: a[k+1], iz: a[k+2], r: a[k+3])
            let q = simd_quatf(ix: b[k], iy: b[k+1], iz: b[k+2], r: b[k+3])
            var value = simd_slerp(p, q, f)
            if !crowd && name == "sprint" {
                if j == 1 { value = simd_quatf(angle: -lean * 0.7, axis: [0,1,0]) * value }
                if j == 6 || j == 12 { value = simd_quatf(angle: lean * 0.55, axis: [0,0,1]) * value }
            }
            if mix < 1 && j < from.count { value = simd_slerp(from[j], value, mix) }
            if impact > 0 {
                let pitch: Float
                switch j {
                case 1: pitch = 0.19
                case 6, 8, 12, 14: pitch = -0.32
                case 7, 13: pitch = 0.64
                default: pitch = 0
                }
                value = simd_quatf(angle: impact * pitch, axis: [1,0,0]) * value
            }
            joints[j].simdOrientation = value
        }
    }
}
