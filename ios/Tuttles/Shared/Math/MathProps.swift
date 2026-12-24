import Foundation
import SceneKit

// The aisle has three kinds of obstacles. Low props stay under 0.95 m,
// overhead props clear the runner by at least 1.1 m during a slide and
// full-height props block a whole lane. Source: scripts/after-the-bell/props.py.

enum MathProps {
    static let laneWidth: Float = 1.7

    /// The old model builders drew random values from the same stream as the
    /// track. Keep the draw count stable for hazard selection,
    /// pickup positions and warning times when the prop art changes.
    private static func advance(_ rng: inout MathRNG, _ count: Int) {
        for _ in 0..<count { _ = rng.next() }
    }

    static func towerOfDesks() -> SCNNode {
        let stack = SCNNode()
        for (i, angle) in [Float(0), 0.4, -0.3].enumerated() {
            stack.add(schoolDesk(chair: false), 0, Float(i) * 0.766, 0, ry: angle)
        }
        return stack
    }

    static func planter() -> SCNNode { BellMesh.node("propsPlanter") }
    static func milk() -> SCNNode { BellMesh.node("propsMilk") }
    static func fridge() -> SCNNode { BellMesh.node("propsFridge") }
    static func singleMat() -> SCNNode { BellMesh.node("propsSingleMat") }
    static func vault() -> SCNNode { BellMesh.node("propsVault") }
    static func curtain() -> SCNNode { BellMesh.node("propsCurtain") }
    static func poolRope() -> SCNNode { BellMesh.node("propsPoolRope") }
    static func lifeguard() -> SCNNode {
        BellProps.label(BellMesh.node("propsLifeguard"), "OFF\nDUTY", ink: "9D2D23", stock: "E7E3D8",
                        width: 288, height: 192, border: "9D2D23")
    }
    static func paperStack() -> SCNNode { BellMesh.node("propsPaperStack") }

    // MARK: In the way

    static func wetFloor() -> SCNNode {
        BellProps.label(BellMesh.node("propsWet"), "CAUTION\n⚠\nWET FLOOR", ink: "211F15", stock: "F2B61F",
                        width: 256, height: 288, border: "211F15")
    }

    static func hurdle(_ color: String = "e74c3c") -> SCNNode {
        let hurdle = BellMesh.node("propsHurdle")
        if color != "e74c3c" { BellProps.tint(hurdle, "enamel_9D2D23", color) }
        return hurdle
    }

    static func bench(_ wood: String = "b98a52") -> SCNNode {
        let seat = BellMesh.node("propsBench")
        if wood != "b98a52" { BellProps.tint(seat, "wood_AF7340", wood) }
        return seat
    }

    static func cones() -> SCNNode {
        BellMesh.node("propsCones")
    }

    static func backpacks(_ rng: inout MathRNG) -> SCNNode {
        advance(&rng, 4 * 4)
        return BellMesh.node("propsBags")
    }

    static func bookStack(_ rng: inout MathRNG, books: Int = 5, wide: Float = 0.7) -> SCNNode {
        advance(&rng, 7 * books)
        let stack = BellMesh.node("propsBooks")
        stack.scale = SCNVector3(wide / 1.15, Float(books) / 5, min(1, wide / 0.8))
        return stack
    }

    /// Two posts and something strung between them at head height.
    static func strung(_ text: String, paper: String = "ffffff", ink: String = "d6263a", posts: String = "8b98a8") -> SCNNode {
        let sign = BellMesh.node("propsBanner")
        if posts != "8b98a8" { BellProps.tint(sign, "steel_9EA8AA", posts) }
        return BellProps.label(sign, text, ink: ink, stock: paper, width: 384, height: 168, border: ink)
    }

    static func net() -> SCNNode {
        BellMesh.node("propsNet")
    }

    static func janitorCart() -> SCNNode {
        let cart = BellMesh.node("propsCart")
        let mop = BellMesh.node("propsMop")
        mop.eulerAngles.z = -0.124
        cart.add(mop, -0.65, 0.81, -0.25)
        return cart
    }

    static func lockerBlock(_ color: String) -> SCNNode {
        let lockers = BellMesh.node("propsLocker")
        if color != "2e86c1" { BellProps.tint(lockers, "enamel_294D61", color) }
        return lockers
    }

    static func teacherDesk() -> SCNNode {
        BellProps.label(BellMesh.node("propsTeacher"), "SEE\nME", ink: "ECE8D7", stock: "26443C",
                        width: 384, height: 384, font: "ChalkboardSE-Bold")
    }

    static func vending(_ label: String = "MILK", color: String = "c0392b", glow: CGFloat = 0.6) -> SCNNode {
        let machine = BellMesh.node("propsVending")
        BellProps.tint(machine, "enamel_9D2D23", color)
        return BellProps.label(machine, label, ink: "F5EDD8", stock: color, width: 384, height: 86, glow: glow)
    }

    static func lunchTable(_ rng: inout MathRNG) -> SCNNode {
        advance(&rng, 5 * 3 + 1 + 2 * 3 + 2)
        return BellMesh.node("propsLunch")
    }

    static func matPile() -> SCNNode {
        BellMesh.node("propsMatPile")
    }

    static func ballRack(_ rng: inout MathRNG) -> SCNNode {
        advance(&rng, 3)
        return BellMesh.node("propsBallRack")
    }

    static func bookcase() -> SCNNode {
        BellMesh.node("propsBookcase")
    }

    static func globe() -> SCNNode {
        let stand = BellMesh.node("propsStand")
        let axis = SCNNode()
        axis.eulerAngles.z = 0.362
        stand.add(axis, 0, 1.552, 0)
        let globe = BellMesh.node("propsGlobe")
        axis.addChildNode(globe)
        globe.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 9)))
        return stand
    }

    static func filingCabinet(_ rng: inout MathRNG) -> SCNNode {
        let filing = BellMesh.node("propsFiling")
        if rng.chance(0.5) {
            let pages = paperStack().scaled(0.35)
            filing.add(pages, 0.3, 2.326, -0.1, ry: 0.3)
        }
        return filing
    }

    static func schoolDesk(chair: Bool = true) -> SCNNode {
        BellMesh.node(chair ? "propsSeat" : "propsDesk")
    }

    /// A row of desks across a lane: something to jump.
    static func deskRow() -> SCNNode {
        BellMesh.node("propsDesks")
    }

    static func bus(length: Float = 9) -> SCNNode {
        let bus = BellProps.label(BellMesh.node("propsBus"), "SCHOOL BUS", ink: "221B0C",
                                  stock: "E6A722", width: 384, height: 80)
        bus.scale = SCNVector3(1, 1, length / 9)
        return bus
    }

    /// A plank up to a bus roof.
    static func ramp(height: Float, length: Float) -> SCNNode {
        let ramp = BellMesh.node("propsRamp")
        ramp.scale = SCNVector3(1, height / 2.52, length / 3.6)
        return ramp
    }

    // MARK: Thrown by the teacher

    private static let symbols = ["7", "×", "÷", "½", "π", "%", "√", "x", "=", "+", "3", "9", "<", "¾", "?"]
    private static let sums = ["3x+4=19", "½+¼", "15% of 60", "7×8", "a²+b²", "√81", "x÷4=7", "2³", "0.3×0.2", "5/8 > ?", "P=2l+2w", "n−9=14"]

    private static func numbered(_ symbol: String) -> SCNNode {
        BellProps.label(BellMesh.node("propsTablet"), symbol, ink: "FFF2D7", stock: "992E24",
                        height: 256, glow: 0.34, border: "D79B75")
    }

    /// A numbered block, to jump.
    static func problemLow(_ rng: inout MathRNG) -> SCNNode {
        let block = numbered(rng.pick(symbols))
        advance(&rng, 6)
        let pile = SCNNode()
        pile.add(block, 0, 0.405, 0, ry: rng.range(-0.3, 0.3))
        block.scale = SCNVector3(1.18, 1.18, 1.18)
        if rng.chance(0.5) {
            let small = numbered(rng.pick(symbols))
            advance(&rng, 5)
            small.scale = SCNVector3(0.61, 0.61, 0.61)
            pile.add(small, rng.pick([-0.57, 0.57]), 0.21, rng.range(-0.1, 0.1), ry: rng.range(-0.6, 0.6))
        }
        return pile
    }

    /// A blackboard on wheels with a sum on it: nothing for it but another lane.
    static func problemFull(_ rng: inout MathRNG) -> SCNNode {
        if rng.chance(0.55) {
            return BellProps.label(BellMesh.node("propsPanel"), rng.pick(sums), ink: "F6F2DA",
                                   stock: "243F37", width: 384, height: 448, font: "ChalkboardSE-Bold")
        }
        let tower = SCNNode()
        var y: Float = 0
        for height: Float in [1.14, 0.92, 0.66] {
            let cube = numbered(rng.pick(symbols))
            advance(&rng, 5)
            cube.scale = SCNVector3(height / 0.7, height / 0.688, height / 0.72)
            tower.add(cube, rng.range(-0.08, 0.08), y + height / 2, 0, ry: rng.range(-0.4, 0.4))
            y += height
        }
        return tower
    }

    /// A giant ruler on uprights, to slide under.
    static func problemHigh(_ rng: inout MathRNG) -> SCNNode {
        advance(&rng, 16)
        return BellProps.label(BellMesh.node("propsRuler"), "0    1    2    3    4    5    6    7    8",
                               ink: "24201A", stock: "D8AA6D", width: 512, height: 64)
    }

    /// What's in the air while it's being thrown.
    static func projectile(_ rng: inout MathRNG) -> SCNNode {
        let projectile = numbered(rng.pick(symbols))
        advance(&rng, 5)
        projectile.scale = SCNVector3(0.84, 0.84, 0.84)
        return projectile
    }

    /// Where a thrown problem is about to land.
    static func target() -> SCNNode {
        let ring = MathMat.drawn("target", 128, 128, glow: 1, clear: true) { cg, s in
            cg.clear(CGRect(origin: .zero, size: s))
            cg.setStrokeColor(PlatformColor(red: 1, green: 0.15, blue: 0.2, alpha: 0.95).cgColor)
            cg.setLineWidth(10)
            cg.strokeEllipse(in: CGRect(origin: .zero, size: s).insetBy(dx: 10, dy: 10))
            cg.setLineWidth(5)
            cg.strokeEllipse(in: CGRect(origin: .zero, size: s).insetBy(dx: 36, dy: 36))
            cg.setFillColor(PlatformColor(red: 1, green: 0.15, blue: 0.2, alpha: 0.28).cgColor)
            cg.fillEllipse(in: CGRect(origin: .zero, size: s).insetBy(dx: 10, dy: 10))
        }
        let n = BellMesh.node("propsThrowMark", shadows: false)
        BellProps.apply(ring, to: n)
        n.childNodes.first?.renderingOrder = 5
        return n
    }

    // MARK: Collected

    static func star() -> SCNNode {
        BellMesh.node("propsStar", shadows: false)
    }

    enum Power: String, CaseIterable, Codable {
        case magnet, double, jetpack, springs, board

        var label: String {
            switch self {
            case .magnet: "Magnet"
            case .double: "Double"
            case .jetpack: "Jetpack"
            case .springs: "Springs"
            case .board: "Board"
            }
        }

        var symbol: String {
            switch self {
            case .magnet: "🧲"
            case .double: "2×"
            case .jetpack: "🚀"
            case .springs: "👟"
            case .board: "🛹"
            }
        }

        var seconds: Float {
            switch self {
            case .magnet: 9
            case .double: 12
            case .jetpack: 7
            case .springs: 10
            case .board: 14
            }
        }

        var color: String {
            switch self {
            case .magnet: "e74c3c"
            case .double: "9b59b6"
            case .jetpack: "3498db"
            case .springs: "2ecc71"
            case .board: "f39c12"
            }
        }
    }

    static func power(_ kind: Power) -> SCNNode {
        let holder = SCNNode()
        let model: SCNNode
        switch kind {
        case .magnet: model = BellMesh.node("propsMagnet")
        case .double:
            model = BellProps.label(BellMesh.node("propsDouble"), "2×", ink: "FFEDCA", stock: "673C7E", glow: 0.45)
        case .jetpack:
            model = BellProps.jetpack()
            model.position = SCNVector3(0, -0.86, -0.34)
            model.scale = SCNVector3(1.25, 1.25, 1.25)
        case .springs: model = BellMesh.node("propsSpring")
        case .board:
            model = BellProps.board((kind.color, "20242c"))
            model.eulerAngles = SCNVector3(0.89, 0.56, 0)
        }
        holder.addChildNode(model)
        let pickup = SCNNode()
        pickup.addChildNode(holder)
        pickup.addChildNode(BellProps.glow(kind.color))
        holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.2)))
        return pickup
    }
}
