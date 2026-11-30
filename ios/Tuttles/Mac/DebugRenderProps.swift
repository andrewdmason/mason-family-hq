#if DEBUG
import AppKit
import SceneKit

/// For looking at what the walkabout puts in the town (HouseTownProps) with
/// someone at the Mac: `--render-props=<file.png>` draws one page of them,
/// `--render-page=<n>` says which (0 by default), and `--render-size=<w>x<h>`
/// how big (1600x1000 by default). Each page is a grid of things on bare
/// grass with its key under it and a kid 1.25 m tall beside them for scale,
/// lit as the town is at noon and seen from where the town's first seen from.
/// Small things come a dozen to a page; the big ones one or two.
///
/// To look closer: `--render-keys=<a,b,c>` shows just those keys in a row
/// (`--render-cell=<metres>` apart, `--render-columns=<n>` to a row), `--render-zoom=<x>` brings the camera in,
/// `--render-yaw=<radians>` takes it round, and `--render-look=<x,y,z>` says
/// what it looks at, in metres from the middle of the page.
///
/// `--render-props=check` draws nothing: it makes every key and says how big
/// each came out, and checks the museum's plinths stand clear of each other
/// and of its walls.
///
/// The scene is drawn straight into the picture: no window opens, nothing
/// comes to the front, and it quits. Debug builds only.
@MainActor
enum DebugRenderProps {
    /// One thing on a page: what's written under it, and how it's made.
    private struct Shown {
        var label: String
        var make: () -> SCNNode?
    }

    private struct Page {
        var title: String
        /// How much ground each thing gets, across and front to back.
        var cell: SIMD2<Float>
        var columns: Int
        var things: [Shown]
        /// How big the labels are.
        var print: Float = 0.3
        /// What the camera looks at, from the middle of the page.
        var look = SIMD3<Float>(0.3, 0.4, 0)
    }

    /// Draws it if it was asked for (and the app then quits).
    static func start() {
        guard let path = Launch.value("render-props") else { return }
        NSApp.setActivationPolicy(.prohibited)
        if path == "check" {
            check()
            exit(0)
        }
        let parts = (Launch.value("render-size") ?? "1600x1000").split(separator: "x").compactMap { Double($0) }
        let size = parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1600, height: 1000)
        let all = pages()
        var page: Page
        var number = Launch.value("render-page").flatMap(Int.init) ?? 0
        if let keys = Launch.value("render-keys") {
            let cell = Launch.value("render-cell").flatMap(Float.init) ?? 1.5
            let list = keys.split(separator: ",").map(String.init)
            // (A plant's shown in a plot, and an exhibit on a plinth, as on the pages.)
            let things = list.map { $0.hasPrefix("plant:") ? planted($0) : $0.hasPrefix("exhibit:") ? stood($0) : plain($0) }
            let columns = Launch.value("render-columns").flatMap(Int.init) ?? list.count
            page = Page(title: "picked", cell: SIMD2(cell, cell), columns: columns, things: things, print: min(0.3, cell * 0.2))
            number = -1
        } else {
            guard all.indices.contains(number) else {
                print("PROPS there are \(all.count) pages (0 to \(all.count - 1)): \(all.enumerated().map { "\($0.offset) \($0.element.title)" }.joined(separator: ", "))")
                exit(1)
            }
            page = all[number]
        }
        let (scene, camera) = stage(page, aspect: Float(size.width / size.height))
        draw(scene, camera: camera, size: size, steps: 40, to: path)
        print("PROPS page \(number) of \(all.count) (\(page.title)): \(page.things.map(\.label).joined(separator: ", "))")
        exit(0)
    }

    // MARK: Checking

    /// Every key made and measured, and the museum's plinths checked against its walls and each other.
    private static func check() {
        var wrong = 0
        for key in HouseTownProps.keys {
            guard let node = HouseTownProps.made(key) else {
                print("PROPS WRONG nothing made for \(key)")
                wrong += 1
                continue
            }
            let (lo, hi) = node.boundingBox
            print(String(format: "PROPS %@: %.2f across, %.2f tall, %.2f deep (from y %.2f)", key, Float(hi.x - lo.x), Float(hi.y - lo.y), Float(hi.z - lo.z), Float(lo.y)))
        }
        if Set(HouseTownProps.keys).count != HouseTownProps.keys.count { print("PROPS WRONG a key is listed twice"); wrong += 1 }
        for key in ["plant:tulip:0:gold", "plant:pumpkin:1:gold"] where HouseTownProps.made(key) == nil { print("PROPS WRONG nothing made for \(key)"); wrong += 1 }
        for key in ["", "nothing", "parcel:pink", "plant:tulip", "plant:tulip:4", "plant:fern:1", "plant:tulip:3:silver", "find:nothing", "exhibit:nothing", "find:acorn:gold"] where HouseTownProps.made(key) != nil {
            print("PROPS WRONG something made for \(key)")
            wrong += 1
        }
        // The plinths: how many to a hall, and clear of each other, the walls and the columns.
        let plinths = HouseTownProps.museumPlinths, half = HouseTownProps.museumSize.x / 2, deep = HouseTownProps.museumSize.y
        for (hall, count) in [("words", 10), ("numbers", 10), ("finds", 12)] where plinths.filter({ $0.hall == hall }).count != count {
            print("PROPS WRONG \(hall) has \(plinths.filter { $0.hall == hall }.count) plinths, not \(count)")
            wrong += 1
        }
        var nearest = Float.greatestFiniteMagnitude
        for (i, a) in plinths.enumerated() {
            for b in plinths[(i + 1)...] { nearest = min(nearest, simd_distance(a.at, b.at)) }
            // (A plinth is 0.55 square; the side walls' faces are 0.4 in, the back wall's 0.4, and the columns stand to 1.7 back from the front.)
            let side = half - 0.4 - abs(a.at.x) - 0.275, back = a.at.z + deep - 0.4 - 0.275, front = -1.7 - a.at.z - 0.275
            if min(side, back, front) < 1 || a.at.y != HouseTownProps.museumFloor {
                print(String(format: "PROPS WRONG plinth %d at %.2f, %.2f is %.2f from a wall or a column", i, a.at.x, a.at.z, min(side, back, front)))
                wrong += 1
            }
        }
        if nearest < 1.4 { print("PROPS WRONG two plinths are \(nearest) apart"); wrong += 1 }
        print("PROPS \(HouseTownProps.keys.count) keys, \(plinths.count) plinths (nearest two \(nearest) apart), \(wrong) wrong")
    }

    // MARK: The pages

    private static func plain(_ key: String) -> Shown { Shown(label: key) { HouseTownProps.made(key) } }

    /// A plant in a plot, as it'll be seen.
    private static func planted(_ key: String) -> Shown {
        Shown(label: key) {
            let n = SCNNode()
            if let plot = HouseTownProps.made("plot") { n.addChildNode(plot) }
            if let plant = HouseTownProps.made(key) { n.add(plant, 0, HouseTownProps.plotSoil, 0) }
            return n
        }
    }

    /// Something on a plinth.
    private static func stood(_ key: String) -> Shown {
        Shown(label: key) {
            let n = SCNNode()
            if let plinth = HouseTownProps.made("plinth") { n.addChildNode(plinth) }
            if let thing = HouseTownProps.made(key) { n.add(thing, 0, HouseTownProps.plinthTop, 0) }
            return n
        }
    }

    /// A find under glass on a plinth, made small enough to fit.
    private static func cased(_ find: String) -> SCNNode {
        let n = SCNNode()
        if let plinth = HouseTownProps.made("plinth") { n.addChildNode(plinth) }
        if let thing = HouseTownProps.made(find) { n.add(thing.scaled(0.7), 0, HouseTownProps.plinthTop, 0) }
        if let glass = HouseTownProps.made("case") { n.add(glass, 0, HouseTownProps.plinthTop, 0) }
        return n
    }

    /// Something on a round of water.
    private static func afloat(_ key: String, _ radius: Float) -> Shown {
        Shown(label: key) {
            let n = SCNNode()
            let water = MathShape.cylinder(radius, 0.02, HouseLook.plain(HouseLook.color("4fb2c0"), rough: 0.14, metal: 0.1), segments: 32)
            water.castsShadow = false
            n.add(water, 0, 0.01, 0)
            if let thing = HouseTownProps.made(key) { n.add(thing, 0, 0.02, 0) }
            return n
        }
    }

    private static func pages() -> [Page] {
        var all: [Page] = []
        let small = SIMD2<Float>(1.5, 1.9)
        all.append(Page(title: "doorstep", cell: small, columns: 4, things: HouseTownProps.parcels.map(plain) + ["letter", "bouquet", "cookies", "balloons", "plot", "plot:wet"].map(plain) + [
            Shown(label: "watering") {
                let n = SCNNode()
                if let plot = HouseTownProps.made("plot:wet") { n.addChildNode(plot) }
                if let drops = HouseTownProps.made("watering") { n.add(drops, 0, HouseTownProps.plotSoil, 0) }
                return n
            },
            plain("hearts"),
        ]))
        all.append(Page(title: "surprises", cell: SIMD2(4.6, 3.8), columns: 2, things: [plain("flock"), plain("gnomes"), afloat("ducks", 1.5)], print: 0.5))
        for half in 0..<2 {
            let kinds = HouseTownProps.plantKinds[(half * 4)..<(half * 4 + 4)]
            var things: [Shown] = []
            for kind in kinds { for stage in ["0", "1", "2", "3", "2:gold", "3:gold"] { things.append(planted("plant:\(kind):\(stage)")) } }
            all.append(Page(title: "plants \(half + 1)", cell: SIMD2(1.15, 1.7), columns: 6, things: things, print: 0.27))
        }
        let finds = HouseTownProps.findIDs.map { "find:\($0)" }
        for half in 0..<2 {
            all.append(Page(title: "finds \(half + 1)", cell: SIMD2(1.25, 1.4), columns: 4, things: finds[(half * 12)..<(half * 12 + 12)].map(plain), print: 0.27))
        }
        all.append(Page(title: "markers and exhibits", cell: SIMD2(1.5, 1.9), columns: 4, things: [
            plain("dig"),
            Shown(label: "glint") {
                let n = SCNNode()
                if let find = HouseTownProps.made("find:shell") { n.addChildNode(find) }
                if let glint = HouseTownProps.made("glint") { n.add(glint, 0, 0.6, 0) }
                return n
            },
            afloat("ripple", 0.7), plain("plinth"), Shown(label: "case") { cased("find:oldcoin") },
        ] + HouseTownProps.exhibitKinds.map { stood("exhibit:\($0)") }))
        all.append(Page(title: "site and playground", cell: SIMD2(9, 7), columns: 2, things: [plain("site"), plain("swings")], print: 0.8))
        all.append(Page(title: "pond", cell: SIMD2(11.5, 11.5), columns: 1, things: [plain("pond")], print: 0.8))
        all.append(Page(title: "fountain and bandstand", cell: SIMD2(8.5, 8.5), columns: 2, things: [plain("fountain"), plain("bandstand")], print: 0.8))
        all.append(Page(title: "big tree", cell: SIMD2(10, 10), columns: 1, things: [plain("bigtree")], print: 0.8, look: SIMD3(0, 2.8, 0)))
        let museum = SIMD2<Float>(HouseTownProps.museumSize.x + 3, HouseTownProps.museumSize.y + 4)
        all.append(Page(title: "museum", cell: museum, columns: 1, things: [Shown(label: "museum") { hall(dressed: false) }], print: 1, look: SIMD3(0, 2, 0)))
        all.append(Page(title: "museum, dressed", cell: museum, columns: 1, things: [Shown(label: "museum + plinths") { hall(dressed: true) }], print: 1, look: SIMD3(0, 2, 0)))
        return all
    }

    /// The museum, moved back so its middle's over the origin; `dressed`, with its plinths, something on each, and people in.
    private static func hall(dressed: Bool) -> SCNNode {
        let n = SCNNode(), inside = SCNNode()
        guard let museum = HouseTownProps.made("museum") else { return n }
        inside.addChildNode(museum)
        if dressed {
            let finds = HouseTownProps.findIDs, wins = HouseTownProps.exhibitKinds
            for (i, plinth) in HouseTownProps.museumPlinths.enumerated() {
                let stand = plinth.hall == "finds" ? cased("find:\(finds[(i * 5) % finds.count])") : (stood("exhibit:\(wins[i % wins.count])").make() ?? SCNNode())
                stand.simdPosition = plinth.at
                inside.addChildNode(stand)
            }
            for (x, z, tall, look) in [(Float(-4.6), Float(-4.6), Float(1.25), MathLook.oscar), (0.9, -6.4, 1.5, MathLook.plain), (6.4, -4.6, 1.25, MathLook.sebastian), (2.6, -0.2, 1.5, MathLook.plain)] {
                inside.add(person(look, tall), x, z < -0.72 ? HouseTownProps.museumFloor : 0, z)
            }
        }
        n.add(inside, 0, 0, HouseTownProps.museumSize.y / 2)
        return n
    }

    private static func person(_ look: MathLook = .oscar, _ height: Float = 1.25) -> SCNNode {
        let who = MathCharacter(look: look, height: height)
        // (They're made facing up the track; here they face the street.)
        who.node.simdEulerAngles.y = .pi
        let holder = SCNNode()
        holder.addChildNode(who.node)
        return holder
    }

    // MARK: The scene

    /// The page laid out on grass, lit as the town is, and the camera on it.
    private static func stage(_ page: Page, aspect: Float) -> (SCNScene, SCNNode) {
        let scene = SCNScene()
        let rows = (page.things.count + page.columns - 1) / page.columns
        let wide = Float(page.columns) * page.cell.x, deep = Float(rows) * page.cell.y

        let grass = SCNMaterial()
        grass.lightingModel = .physicallyBased
        grass.diffuse.contents = HouseLook.color("8cc867")
        grass.multiply.contents = PlatformColor(white: 0.78, alpha: 1)
        grass.roughness.contents = NSNumber(value: 0.85)
        grass.metalness.contents = NSNumber(value: 0)
        let ground = MathShape.floor(400, 400, grass)
        ground.castsShadow = false
        scene.rootNode.addChildNode(ground)

        for (i, thing) in page.things.enumerated() {
            let at = SIMD3<Float>((Float(i % page.columns) + 0.5) * page.cell.x - wide / 2, 0, (Float(i / page.columns) + 0.5) * page.cell.y - deep / 2)
            if let node = thing.make() {
                HouseLook.physical(node)
                node.simdPosition = at
                scene.rootNode.addChildNode(node)
            } else {
                print("PROPS nothing made for \(thing.label)")
            }
            let label = HouseProps.sign([thing.label])
            HouseLook.physical(label)
            label.simdScale = SIMD3(repeating: page.print)
            label.simdPosition = at + SIMD3(0, 0.02, page.cell.y * 0.4)
            label.castsShadow = false
            scene.rootNode.addChildNode(label)
        }
        // Someone 1.25 m tall, by the front corner (where nothing's behind them), to judge sizes by.
        let kid = person()
        HouseLook.physical(kid)
        kid.simdPosition = SIMD3(-wide / 2 - 0.4, 0, deep / 2 - 0.3)
        scene.rootNode.addChildNode(kid)

        // The sky, to be lit by and to shine in things, and the sun: as the town has them at noon (HouseStage.light).
        let sky = HouseSky.noon
        let size = CGSize(width: 256, height: 128)
        let above = PlatformImage.painted(size, scale: 2) { cg in
            let stops: [(String, CGFloat)] = [("6fa3e6", 0), ("a9c9f0", 0.25), ("e8eef5", 0.48), ("8f9a86", 0.55), ("5f6b52", 1)]
            let colors = stops.map { HouseLook.color($0.0).cgColor } as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: stops.map(\.1))!
            cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        scene.lightingEnvironment.contents = above
        scene.lightingEnvironment.intensity = 0.75
        scene.background.contents = sky.picture

        // The camera: the town's, from the south-east and looking down.
        let fov: Float = 24, elevation: Float = 0.66
        let yaw = Launch.value("render-yaw").flatMap(Float.init) ?? HouseStage.corner
        let zoom = Launch.value("render-zoom").flatMap(Float.init) ?? 1
        let radius = (wide * wide + deep * deep).squareRoot() / 2 + 0.6
        let distance = radius / tan(fov * .pi / 360) * 1.2 * max(1, 1.6 / aspect) / zoom
        var target = page.look
        if let look = Launch.value("render-look")?.split(separator: ",").compactMap({ Float($0) }), look.count == 3 { target = SIMD3(look[0], look[1], look[2]) }
        let c = SCNCamera()
        c.projectionDirection = .horizontal
        c.fieldOfView = CGFloat(fov)
        c.zNear = 1; c.zFar = 1800
        c.wantsHDR = true
        c.wantsExposureAdaptation = false
        c.exposureOffset = -0.75
        c.screenSpaceAmbientOcclusionIntensity = 1.8
        c.screenSpaceAmbientOcclusionRadius = 0.45
        c.screenSpaceAmbientOcclusionBias = 0.03
        c.screenSpaceAmbientOcclusionDepthThreshold = 0.25
        c.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        c.bloomIntensity = 0.25
        c.bloomThreshold = 0.95
        let camera = SCNNode()
        camera.camera = c
        let back = SIMD3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
        let level = SIMD3<Float>(0, 1, 0), ahead = SIMD3<Float>(0, 0, -1)
        camera.simdPosition = target + back * distance
        camera.simdLook(at: target, up: level, localFront: ahead)
        scene.rootNode.addChildNode(camera)

        let l = SCNLight()
        l.type = .directional
        l.castsShadow = true
        l.shadowMode = .forward
        l.shadowMapSize = CGSize(width: 2048, height: 2048)
        l.shadowSampleCount = 16
        l.shadowRadius = 3
        l.automaticallyAdjustsShadowProjection = true
        l.shadowCascadeCount = 4
        l.shadowCascadeSplittingFactor = 0.5
        l.shadowBias = 1
        l.color = sky.sun.color
        l.intensity = 2600
        l.shadowColor = PlatformColor(white: 0, alpha: 0.75)
        l.maximumShadowDistance = CGFloat(distance) * 1.5 + 50
        let sun = SCNNode()
        sun.light = l
        // (A little to the camera's right, so what faces it is lit.)
        let from = yaw + 0.45, high: Float = 0.73
        sun.simdPosition = target + SIMD3(sin(from) * cos(high), sin(high), cos(from) * cos(high)) * 40
        sun.simdLook(at: target, up: level, localFront: ahead)
        scene.rootNode.addChildNode(sun)
        return (scene, camera)
    }

    /// Straight into a picture, as DebugRender draws the games.
    private static func draw(_ scene: SCNScene, camera: SCNNode, size: CGSize, steps: Int, to path: String) {
        guard let device = MTLCreateSystemDefaultDevice() else { exit(2) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        // Frames a sixtieth of a second apart, so what moves has moved a little.
        let start = CACurrentMediaTime()
        for i in 0..<max(1, steps) {
            renderer.update(atTime: start + Double(i) / 60)
            RunLoop.main.run(until: Date().addingTimeInterval(0.001))
        }
        let image = renderer.snapshot(atTime: start + Double(steps) / 60, with: size, antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
#endif
