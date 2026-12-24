import Foundation
import SceneKit

/// Individually replaceable surfaces on a prop. Geometry and materials remain
/// shared between instances unless this instance carries custom text or dyes.
enum BellProps {
    static func label(_ node: SCNNode, _ text: String, ink: String, stock: String,
                      width: Int = 256, height: Int = 128, glow: CGFloat = 0.14,
                      border: String? = nil, font: String = "AvenirNextCondensed-Bold") -> SCNNode {
        // Measure the glyphs instead of estimating from the number of letters.
        // At this distance a clipped exponent or minus sign changes the equation.
        let key = "bell|\(text)|\(ink)|\(stock)|\(width)x\(height)|\(border ?? "")|\(font)"
        let material = MathMat.drawn(key, width, height, glow: glow) { cg, size in
            let rect = CGRect(origin: .zero, size: size)
            MathLookKit.color(stock).setFill()
            cg.fill(rect)
            if let border {
                let thickness = min(size.height, size.width) * 0.023
                MathLookKit.color(border).setStroke()
                cg.setLineWidth(thickness)
                cg.stroke(rect.insetBy(dx: thickness * 1.9, dy: thickness * 1.9))
            }
            let lines = text.components(separatedBy: "\n")
            let lineHeight = size.height * 0.83 / CGFloat(lines.count)
            let color = MathLookKit.color(ink)
            func lettering(_ line: String, at points: CGFloat) -> NSAttributedString {
                let face = PlatformFont(name: font, size: points) ?? .systemFont(ofSize: points, weight: .bold)
                return NSAttributedString(string: line, attributes: [.font: face, .foregroundColor: color])
            }
            let samples = lines.map { lettering($0, at: 100).size() }
            let w = samples.map(\.width).max() ?? 100
            let h = samples.map(\.height).max() ?? 100
            let points = floor(100 * min(size.width * 0.86 / max(1, w), lineHeight / max(1, h)))
            for (i, line) in lines.enumerated() {
                let string = lettering(line, at: points)
                let y = size.height * 0.085 + CGFloat(i) * lineHeight
                string.draw(at: CGPoint(x: (size.width - string.size().width) * 0.5,
                                        y: y + (lineHeight - string.size().height) * 0.5))
            }
            if font.hasPrefix("Chalkboard") {
                // A second, visual-only seed keeps the eraser residue fixed.
                var chalk = MathRNG(seed: 101)
                for _ in 0..<105 {
                    color.withAlphaComponent(CGFloat(chalk.range(0.013, 0.054))).setFill()
                    let x = CGFloat(chalk.unit()) * size.width
                    let y = CGFloat(chalk.unit()) * size.height
                    cg.fillEllipse(in: CGRect(x: x, y: y, width: CGFloat(chalk.range(8, 98)),
                                              height: CGFloat(chalk.range(1, 9))))
                }
            }
        }
        apply(material, to: node)
        return node
    }

    static func apply(_ material: SCNMaterial, to node: SCNNode) {
        guard let panel = node.childNode(withName: "custom_FEFEFE", recursively: false),
              let geometry = panel.geometry?.copy() as? SCNGeometry else { return }
        geometry.firstMaterial = material
        panel.geometry = geometry
    }

    /// The same UV-mapped front panel as the pickup halo.
    static func panel(_ face: SCNMaterial, width: Float, height: Float) -> SCNNode {
        let panel = BellMesh.node("propsGlow", shadows: false)
        panel.simdScale = [width / 1.47, height / 1.47, 1]
        apply(face, to: panel)
        return panel
    }

    static func glow(_ color: String) -> SCNNode {
        let halo = BellMesh.node("propsGlow", shadows: false)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = SCNParticleSystem.dot
        material.multiply.contents = MathLookKit.color(color)
        material.blendMode = .add
        material.writesToDepthBuffer = false
        apply(material, to: halo)
        halo.constraints = [SCNBillboardConstraint()]
        halo.opacity = 0.67
        return halo
    }

    static func tint(_ node: SCNNode, _ part: String, _ color: String) {
        guard let part = node.childNode(withName: part, recursively: false),
              let geometry = part.geometry?.copy() as? SCNGeometry,
              let material = geometry.firstMaterial?.copy() as? SCNMaterial else { return }
        material.diffuse.contents = MathLookKit.color(color)
        geometry.firstMaterial = material
        part.geometry = geometry
    }

    static func plane() -> SCNNode {
        let node = BellMesh.node("propsPlane", shadows: false)
        for part in node.childNodes {
            guard let geometry = part.geometry?.copy() as? SCNGeometry,
                  let material = geometry.firstMaterial?.copy() as? SCNMaterial else { continue }
            material.emission.contents = material.diffuse.contents
            material.emission.intensity = 0.17
            geometry.firstMaterial = material
            part.geometry = geometry
        }
        return node
    }

    static func board(_ colors: (String, String)) -> SCNNode {
        let deck = BellMesh.node("propsBoard")
        tint(deck, "enamel_CE6031", colors.0)
        tint(deck, "rubber_404245", colors.1)
        return deck
    }

    static func jetpack() -> SCNNode { BellMesh.node("propsJet") }

    static func impact(_ obstacle: SCNNode) {
        guard let mop = obstacle.childNode(withName: "propsMop", recursively: false) else { return }
        mop.runAction(.sequence([.rotateBy(x: -0.39, y: 0, z: 0.22, duration: 0.09),
                                 .rotateBy(x: 0.52, y: 0, z: -0.29, duration: 0.13),
                                 .rotateBy(x: -0.13, y: 0, z: 0.07, duration: 0.11)]))
    }
}
