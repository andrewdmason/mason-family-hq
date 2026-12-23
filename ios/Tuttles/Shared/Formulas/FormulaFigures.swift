import Foundation

/// The shapes on the formula sheet and in its questions, in the drawing
/// language Math's figures use (MathDiagram). Labels are letters on the sheet
/// and measurements in a question.
enum FormulaFigure {
    private typealias Item = MathDiagram.Item

    private static func poly(_ pts: [[Double]], fill: String? = "light") -> Item { Item(t: "poly", pts: pts, closed: true, fill: fill) }
    private static func line(_ a: [Double], _ b: [Double], dash: Bool = false) -> Item { Item(t: "line", a: a, b: b, dash: dash) }
    private static func text(_ s: String, _ x: Double, _ y: Double, _ anchor: String = "c") -> Item { Item(t: "text", at: [x, y], s: s, size: "l", anchor: anchor) }

    static func rectangle(_ l: String, _ w: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [poly([[22, 5], [78, 5], [78, 38], [22, 38]]), text(l, 50, 44), text(w, 81, 21.5, "l")])
    }

    static func square(_ s: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [poly([[33, 4], [67, 4], [67, 38], [33, 38]]), text(s, 50, 44), text(s, 70, 21, "l")])
    }

    static func triangle(_ b: String, _ h: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [
            poly([[18, 38], [82, 38], [42, 4]]), line([42, 4], [42, 38], dash: true),
            Item(t: "rightAngle", a: [42, 4], b: [82, 38], at: [42, 38]), text(h, 45, 25, "l"), text(b, 50, 44),
        ])
    }

    static func parallelogram(_ b: String, _ h: String, side: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [
            poly([[14, 38], [68, 38], [84, 6], [30, 6]]), line([30, 6], [30, 38], dash: true),
            Item(t: "rightAngle", a: [30, 6], b: [68, 38], at: [30, 38]), text(h, 33, 22, "l"), text(b, 44, 44), text(side, 79, 24, "l"),
        ])
    }

    static func trapezoid(_ top: String, _ bottom: String, _ h: String) -> MathDiagram {
        MathDiagram(w: 100, h: 56, items: [
            poly([[14, 44], [86, 44], [66, 11], [32, 11]]), line([32, 11], [32, 44], dash: true),
            Item(t: "rightAngle", a: [32, 11], b: [86, 44], at: [32, 44]), text(h, 35, 28, "l"), text(top, 49, 5), text(bottom, 50, 50),
        ])
    }

    static func circle(radius: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [
            Item(t: "circle", fill: "light", c: [50, 25], r: 22), line([50, 25], [72, 25]), Item(t: "dot", at: [50, 25]), text(radius, 61, 20.5),
        ])
    }

    static func circle(diameter: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [
            Item(t: "circle", fill: "light", c: [50, 25], r: 22), line([28, 25], [72, 25]), Item(t: "dot", at: [50, 25]), text(diameter, 50, 20),
        ])
    }

    static func box(_ l: String, _ w: String, _ h: String) -> MathDiagram {
        MathDiagram(w: 100, h: 56, items: [
            poly([[24, 16], [62, 16], [62, 44], [24, 44]]), poly([[24, 16], [38, 5], [76, 5], [62, 16]], fill: nil),
            poly([[62, 16], [76, 5], [76, 33], [62, 44]], fill: nil), text(l, 43, 50), text(h, 21, 30, "r"), text(w, 71, 42, "l"),
        ])
    }

    static func cylinder(_ r: String, _ h: String) -> MathDiagram {
        func oval(_ y: Double) -> [[Double]] { (0..<48).map { let a = Double($0) / 48 * 2 * .pi; return [50 + 18 * cos(a), y + 5 * sin(a)] } }
        return MathDiagram(w: 100, h: 58, items: [
            poly(oval(48), fill: nil), line([32, 12], [32, 48]), line([68, 12], [68, 48]), poly(oval(12)),
            line([50, 12], [68, 12]), text(r, 58, 3), text(h, 71, 31, "l"),
        ])
    }

    /// A triangle with its angles written in, or what's asked for as "?".
    static func angles(_ a: String, _ b: String, _ c: String) -> MathDiagram {
        MathDiagram(w: 100, h: 50, items: [poly([[12, 44], [88, 44], [44, 4]]), text(a, 26, 39), text(b, 73, 39), text(c, 45, 16)])
    }

    static func rightTriangle(_ a: String, _ b: String, _ c: String) -> MathDiagram {
        MathDiagram(w: 100, h: 52, items: [
            poly([[26, 40], [78, 40], [26, 5]]), Item(t: "rightAngle", a: [26, 5], b: [78, 40], at: [26, 40]),
            text(a, 23, 23, "r"), text(b, 52, 46), text(c, 55, 18, "l"),
        ])
    }

    /// Two angles side by side: on a straight line, or in a square corner.
    static func pair(_ a: String, _ b: String, corner: Bool) -> MathDiagram {
        if corner {
            return MathDiagram(w: 100, h: 50, items: [
                line([32, 44], [32, 5]), line([32, 44], [76, 44]), line([32, 44], [66, 12]),
                Item(t: "rightAngle", a: [32, 5], b: [76, 44], at: [32, 44]), text(a, 42, 20), text(b, 57, 36),
            ])
        }
        return MathDiagram(w: 100, h: 46, items: [line([10, 38], [90, 38]), line([50, 38], [70, 6]), Item(t: "dot", at: [50, 38]), text(a, 38, 30), text(b, 70, 30)])
    }

    static func clock(_ hour: Int) -> MathDiagram {
        let a = Double(hour) * .pi / 6
        var items = [Item(t: "circle", fill: "light", c: [50, 27], r: 25), line([50, 27], [50, 10]),
                     line([50, 27], [50 + 11 * sin(a), 27 - 11 * cos(a)]), Item(t: "dot", at: [50, 27])]
        for n in 1...12 {
            let at = Double(n) * .pi / 6
            items.append(Item(t: "text", at: [50 + 21 * sin(at), 27 - 21 * cos(at)], s: "\(n)", size: "s", anchor: "c"))
        }
        return MathDiagram(w: 100, h: 54, items: items)
    }

    /// A regular polygon cut into triangles from one corner.
    static func polygon(_ n: Int, cut: Bool) -> MathDiagram {
        let pts = (0..<n).map { i -> [Double] in
            let a = (Double(i) / Double(n) - 0.25) * 2 * .pi
            return [50 + 23 * cos(a), 26 + 23 * sin(a)]
        }
        return MathDiagram(w: 100, h: 52, items: [poly(pts)] + (cut ? (2..<(n - 1)).map { line(pts[0], pts[$0], dash: true) } : []))
    }

    static func slope() -> MathDiagram {
        MathDiagram(w: 100, h: 62, items: [Item(t: "grid", x: 24, y: 4, w: 52, h: 52, xmin: 0, xmax: 5, ymin: 0, ymax: 5, segments: [[[0, 1], [4, 3]], [[0, 1], [4, 1]], [[4, 1], [4, 3]]])])
    }
}
