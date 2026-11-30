import SceneKit

// A stand-in until the real props arrive: a plain block for every key.
enum HouseTownProps {
    static func made(_ key: String) -> SCNNode? {
        let holder = SCNNode()
        holder.add(MathShape.box(0.4, 0.4, 0.4, MathMat.color("d98e6b")), 0, 0.2, 0)
        return holder
    }
    static let keys: [String] = []
    static let museumSize = SIMD2<Float>(18, 11)
    static let museumPlinths: [(at: SIMD3<Float>, hall: String)] = []
}
