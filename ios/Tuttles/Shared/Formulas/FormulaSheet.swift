import Foundation

// The sheet: every formula at each level, in the order it's read. The shapes,
// solids and angles are here; numbers, algebra and data in FormulaSheetMore.swift.

enum FormulaSheet {
    static let all: [Formula] = flat + solid + angles + number + percent + algebra + data

    static func formulas(_ level: VocabLevel) -> [Formula] { all.filter { $0.levels.contains(level) } }
    static func formula(_ id: String) -> Formula? { all.first { $0.id == id } }

    static let both: Set<VocabLevel> = [.lower, .middle]

    /// A fraction in its lowest terms, or the whole number it comes to.
    static func frac(_ top: Int, _ bottom: Int) -> String {
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let g = max(1, gcd(abs(top), abs(bottom)))
        let sign = (top < 0) != (bottom < 0) ? "-" : ""
        let t = abs(top) / g, b = abs(bottom) / g
        return b == 1 ? "$\(t == 0 ? "" : sign)\(t)$" : "$\(sign)\\frac{\(t)}{\(b)}$"
    }

    // MARK: Perimeter and area

    static let flat: [Formula] = [rectanglePerimeter, regularPerimeter, rectangleArea, squareArea, triangleArea, parallelogramArea, trapezoidArea,
                                  diameter, circumference, circleArea]

    private static let rectanglePerimeter = Formula(
        id: "rectangle-perimeter", levels: both, group: .flat, name: "Perimeter of a rectangle", latex: "P = 2(l + w)",
        say: "Add the length and the width, then double it: there are two of each side.",
        example: "9 cm by 4 cm: $2(9 + 4) = 26$ cm.",
        watch: "Perimeter is the distance around, so all four sides count, even when only two are labeled.",
        figure: FormulaFigure.rectangle("l", "w"),
        recall: ("Which one gives the perimeter of a rectangle?", [
            FormulaWrong("$P = l \\times w$", "Length times width is the area, the space inside. Perimeter is the distance around the edge."),
            FormulaWrong("$P = l + w$", "That's only one long side and one short side: halfway around. There are two of each."),
            FormulaWrong("$P = 2l + w$", "That has both long sides but only one of the short ones."),
        ]),
        makers: [
            { d in
                let w = d.int(3...9), l = d.int((w + 1)...16)
                return FormulaDraft(prompt: "What is the perimeter of this rectangle?", right: "\(2 * (l + w)) cm", wrong: [
                    FormulaWrong(l + w, " cm", "You added the two sides that are labeled. The other two sides count too, so double it."),
                    FormulaWrong(l * w, " cm", "You multiplied, which gives the area inside. For the distance around, add the sides."),
                    FormulaWrong(2 * l + w, " cm", "You counted both long sides but only one short side."),
                ], steps: ["$P = 2(l + w)$", "$2(\(l) + \(w)) = 2 \\times \(l + w) = \(2 * (l + w))$ cm"], figure: FormulaFigure.rectangle("\(l) cm", "\(w) cm"))
            },
            { d in
                let w = d.int(3...9), l = d.int((w + 1)...15), p = 2 * (l + w)
                return FormulaDraft(prompt: "A rectangle has a perimeter of \(p) inches. It is \(l) inches long. How wide is it?", right: "\(w) inches", wrong: [
                    FormulaWrong(p - l, " inches", "You took away one long side. There's another long side, and then two widths to share what's left."),
                    FormulaWrong(2 * w, " inches", "You took away both long sides, which is right so far. What's left is two widths, so halve it."),
                    FormulaWrong(p / 2, " inches", "Half the perimeter is a length and a width together. Take the length away from it."),
                ], steps: ["Half the perimeter is one length and one width: $\(p) \\div 2 = \(p / 2)$.", "$\(p / 2) - \(l) = \(w)$ inches"])
            },
        ])

    private static let regularPerimeter = Formula(
        id: "regular-perimeter", levels: [.lower], group: .flat, name: "Perimeter when all sides are equal", latex: "P = n \\times s",
        say: "Number of sides times the length of one side. A square is 4 times its side.",
        example: "A pentagon with 6 cm sides: $5 \\times 6 = 30$ cm.",
        watch: "Know the names: pentagon 5, hexagon 6, octagon 8.",
        figure: FormulaFigure.polygon(6, cut: false),
        recall: ("A shape has $n$ equal sides, each $s$ long. Which one gives its perimeter?", [
            FormulaWrong("$P = n + s$", "Adding a number of sides to a length doesn't mean anything. It's $s$, over and over, $n$ times."),
            FormulaWrong("$P = s \\times s$", "Side times side is the area of a square, not the distance around."),
            FormulaWrong("$P = 2(n + s)$", "That looks like the rectangle's formula. Here every side is the same, so it's one side, $n$ times."),
        ]),
        makers: [
            { d in
                let (name, n) = d.pick([("pentagon", 5), ("hexagon", 6), ("octagon", 8), ("equilateral triangle", 3), ("square", 4)]), s = d.int(6...12)
                let a = name.first.map { "aeo".contains($0) } == true ? "An" : "A"
                return FormulaDraft(prompt: "\(a) \(name) has equal sides, each \(s) cm long. What is its perimeter?", right: "\(n * s) cm", wrong: [
                    FormulaWrong((n + 1) * s, " cm", "That's \(n + 1) sides. This shape has \(n)."),
                    FormulaWrong((n - 1) * s, " cm", "That's \(n - 1) sides. This shape has \(n)."),
                    FormulaWrong(n + s, " cm", "You added the number of sides to the length. Multiply them: it's \(s) cm, \(n) times."),
                    FormulaWrong(s * s, " cm", "Side times side is a square's area. Perimeter goes around the edge."),
                ], steps: ["It has \(n) sides.", "$\(n) \\times \(s) = \(n * s)$ cm"])
            },
            { d in
                let s = d.int(5...15), p = 4 * s
                return FormulaDraft(prompt: "The perimeter of a square is \(p) feet. How long is one side?", right: "\(s) feet", wrong: [
                    FormulaWrong(2 * s, " feet", "That's half the perimeter, which is two sides. Divide by 4."),
                    FormulaWrong(p - 4, " feet", "You subtracted 4. The four sides share the perimeter, so divide by 4."),
                    FormulaWrong(4 * p, " feet", "You multiplied by 4. That goes from a side to the perimeter; going back, divide."),
                ], steps: ["A square has 4 equal sides.", "$\(p) \\div 4 = \(s)$ feet"])
            },
        ])

    private static let rectangleArea = Formula(
        id: "rectangle-area", levels: both, group: .flat, name: "Area of a rectangle", latex: "A = l \\times w",
        say: "Length times width.",
        example: "9 cm by 4 cm: $9 \\times 4 = 36$ square cm.",
        watch: "Area comes in square units. For an L shape, cut it into rectangles and add them.",
        figure: FormulaFigure.rectangle("l", "w"),
        recall: ("Which one gives the area of a rectangle?", [
            FormulaWrong("$A = 2(l + w)$", "That's the perimeter: the distance around the edge."),
            FormulaWrong("$A = l + w$", "Adding two sides gives half the distance around. The area counts squares inside: rows times columns."),
            FormulaWrong("$A = \\frac{1}{2} \\times l \\times w$", "Half of length times width is a triangle, which is half of a rectangle."),
        ]),
        makers: [
            { d in
                let w = d.int(3...9), l = d.int((w + 1)...14)
                return FormulaDraft(prompt: "What is the area of this rectangle?", right: "\(l * w) square cm", wrong: [
                    FormulaWrong(2 * (l + w), " square cm", "You found the perimeter, the distance around. Area is the space inside: multiply."),
                    FormulaWrong(l + w, " square cm", "You added the sides. Area is rows of squares, so multiply."),
                    FormulaWrong(2 * l * w, " square cm", "You doubled it. Doubling belongs to the perimeter."),
                ], steps: ["$A = l \\times w$", "$\(l) \\times \(w) = \(l * w)$ square cm"], figure: FormulaFigure.rectangle("\(l) cm", "\(w) cm"))
            },
            { d in
                let w = d.int(3...9), l = d.int((w + 1)...12), a = l * w
                return FormulaDraft(prompt: "A garden is a rectangle with an area of \(a) square feet. It is \(l) feet long. How wide is it?", right: "\(w) feet", wrong: [
                    FormulaWrong(a - l, " feet", "You subtracted. Area is length times width, so undo it by dividing."),
                    FormulaWrong(a / 2, " feet", "You halved the area. Divide it by the length."),
                    FormulaWrong(w + 1, " feet", "Close, but check it: $\(l) \\times \(w + 1) = \(l * (w + 1))$, not \(a)."),
                ], steps: ["Length times width is \(a), so the width is $\(a) \\div \(l)$.", "$\(a) \\div \(l) = \(w)$ feet"])
            },
        ])

    private static let squareArea = Formula(
        id: "square-area", levels: [.lower], group: .flat, name: "Area of a square", latex: "A = s^2",
        say: "Side times itself.",
        example: "7 cm sides: $7^2 = 7 \\times 7 = 49$ square cm.",
        watch: "$s^2$ is $s \\times s$, not $s \\times 2$.",
        figure: FormulaFigure.square("s"),
        recall: ("Which one gives the area of a square with side $s$?", [
            FormulaWrong("$A = 4 \\times s$", "Four sides added up is the perimeter."),
            FormulaWrong("$A = 2 \\times s$", "The little 2 in $s^2$ means times itself, not times 2."),
            FormulaWrong("$A = s^3$", "Three times over is a cube's volume. A flat square only needs two."),
        ]),
        makers: [
            { d in
                let s = d.int(3...12)
                return FormulaDraft(prompt: "What is the area of a square with sides of \(s) inches?", right: "\(s * s) square inches", wrong: [
                    FormulaWrong(4 * s, " square inches", "That's the perimeter, four sides added up. For the area, multiply side by side."),
                    FormulaWrong(2 * s, " square inches", "You doubled the side. Squared means times itself: $\(s) \\times \(s)$."),
                    FormulaWrong(s * s * s, " square inches", "You multiplied three times. That's the volume of a cube."),
                ], steps: ["$A = s^2$", "$\(s) \\times \(s) = \(s * s)$ square inches"])
            },
            { d in
                let s = d.int(5...12), a = s * s
                return FormulaDraft(prompt: "A square has an area of \(a) square cm. How long is one side?", right: "\(s) cm", wrong: [
                    FormulaWrong(FormulaSheet.short(a, over: 4), " cm", "You divided by 4. That works for the perimeter. For the area, find the number that times itself makes \(a)."),
                    FormulaWrong(FormulaSheet.short(a, over: 2), " cm", "You halved it. Find the number that times itself makes \(a)."),
                    FormulaWrong(s + 1, " cm", "Check it: $\(s + 1) \\times \(s + 1) = \((s + 1) * (s + 1))$, not \(a)."),
                ], steps: ["What times itself is \(a)?", "$\(s) \\times \(s) = \(a)$, so the side is \(s) cm."])
            },
        ])

    /// A division as it's written, with one decimal place or two when it isn't whole.
    static func short(_ top: Int, over bottom: Int) -> String { String(format: "%g", Double(top) / Double(bottom)) }

    private static let triangleArea = Formula(
        id: "triangle-area", levels: both, group: .flat, name: "Area of a triangle", latex: "A = \\frac{1}{2} \\times b \\times h",
        say: "Half of base times height. A triangle is half of a rectangle.",
        example: "Base 10 cm, height 6 cm: $\\frac{1}{2} \\times 10 \\times 6 = 30$ square cm.",
        watch: "The height goes straight up from the base and makes a square corner with it. It isn't a slanted side.",
        figure: FormulaFigure.triangle("b", "h"),
        recall: ("Which one gives the area of a triangle?", [
            FormulaWrong("$A = b \\times h$", "Base times height is the whole rectangle around it. The triangle is half of that."),
            FormulaWrong("$A = \\frac{1}{2}(b + h)$", "Half is right, but base and height are multiplied, not added."),
            FormulaWrong("$A = b + b + h$", "Adding lengths gives a distance, not an area."),
        ]),
        makers: [
            { d in
                let b = 2 * d.int(3...8), h = d.int(3...11)
                return FormulaDraft(prompt: "What is the area of this triangle?", right: "\(b * h / 2) square cm", wrong: [
                    FormulaWrong(b * h, " square cm", "That's the whole rectangle, base times height. A triangle is half of it."),
                    FormulaWrong(b + h, " square cm", "You added. Multiply base by height, then halve it."),
                    FormulaWrong(b * h / 4, " square cm", "You halved it twice. Once is enough."),
                    FormulaWrong(2 * b * h, " square cm", "You doubled instead of halving."),
                ], steps: ["$A = \\frac{1}{2} \\times b \\times h$", "$\\frac{1}{2} \\times \(b) \\times \(h) = \\frac{1}{2} \\times \(b * h) = \(b * h / 2)$ square cm"],
                    figure: FormulaFigure.triangle("\(b) cm", "\(h) cm"))
            },
            { d in
                let b = d.int(4...12), h = 2 * d.int(2...6), a = b * h / 2
                return FormulaDraft(prompt: "A triangle has an area of \(a) square inches and a base of \(b) inches. What is its height?", right: "\(h) inches", wrong: [
                    FormulaWrong(h / 2, " inches", "You divided the area by the base but forgot the half. Double the area first."),
                    FormulaWrong(2 * h, " inches", "You doubled once too often. Double the area once, then divide by the base."),
                    FormulaWrong(a - b, " inches", "You subtracted. Double the area, then divide by the base."),
                ], steps: ["Double the area to undo the half: $2 \\times \(a) = \(2 * a)$.", "$\(2 * a) \\div \(b) = \(h)$ inches"])
            },
        ])

    private static let parallelogramArea = Formula(
        id: "parallelogram-area", levels: both, group: .flat, name: "Area of a parallelogram", latex: "A = b \\times h",
        say: "Base times height, where the height is straight up, not along the slant.",
        example: "Base 9 cm, height 5 cm: $9 \\times 5 = 45$ square cm.",
        watch: "They often label the slanted side too. Ignore it for area.",
        figure: FormulaFigure.parallelogram("b", "h", side: "slant"),
        recall: ("Which one gives the area of a parallelogram?", [
            FormulaWrong("$A = b \\times \\text{slant}$", "The slanted side is longer than the shape is tall. Use the height, straight up."),
            FormulaWrong("$A = \\frac{1}{2} \\times b \\times h$", "Half is for triangles. Slide the end of a parallelogram across and it's a whole rectangle."),
            FormulaWrong("$A = 2(b + h)$", "That's a distance around, not an area."),
        ]),
        makers: [
            { d in
                let b = d.int(6...14), h = d.int(4...9), s = h + d.int(1...3)
                return FormulaDraft(prompt: "What is the area of this parallelogram?", right: "\(b * h) square cm", wrong: [
                    FormulaWrong(b * s, " square cm", "You used the slanted side, \(s) cm. The height is the dashed line, \(h) cm."),
                    FormulaWrong(FormulaSheet.short(b * h, over: 2), " square cm", "You halved it. That's for triangles."),
                    FormulaWrong(2 * (b + s), " square cm", "That's the perimeter, the distance around."),
                ], steps: ["The height is the dashed line: \(h) cm.", "$\(b) \\times \(h) = \(b * h)$ square cm"],
                    figure: FormulaFigure.parallelogram("\(b) cm", "\(h) cm", side: "\(s) cm"))
            },
        ])

    private static let trapezoidArea = Formula(
        id: "trapezoid-area", levels: [.middle], group: .flat, name: "Area of a trapezoid", latex: "A = \\frac{1}{2}(b_1 + b_2)h",
        say: "Average the two parallel sides, then multiply by the height.",
        example: "Bases 6 and 10, height 4: $\\frac{1}{2}(6 + 10) \\times 4 = 32$.",
        watch: "The test may print this one beside the question, but it's quicker to know it.",
        figure: FormulaFigure.trapezoid("b₁", "b₂", "h"),
        recall: ("Which one gives the area of a trapezoid?", [
            FormulaWrong("$A = (b_1 + b_2)h$", "That's two trapezoids put together. Take half."),
            FormulaWrong("$A = \\frac{1}{2} b_1 b_2 h$", "The two bases are added, not multiplied: you want the average of them."),
            FormulaWrong("$A = b_1 + b_2 + h$", "Adding lengths gives a distance, not an area."),
        ]),
        makers: [
            { d in
                let top = d.int(3...8), bottom = top + 2 * d.int(1...4), h = d.int(3...9), a = (top + bottom) / 2 * h
                return FormulaDraft(prompt: "What is the area of this trapezoid?", right: "\(a) square cm", wrong: [
                    FormulaWrong(2 * a, " square cm", "You added the bases and multiplied by the height but didn't halve it."),
                    FormulaWrong(bottom * h, " square cm", "You used only the long base. Average the two bases first."),
                    FormulaWrong(top * h, " square cm", "You used only the short base. Average the two bases first."),
                ], steps: ["Average the bases: $\\frac{1}{2}(\(top) + \(bottom)) = \((top + bottom) / 2)$.", "$\((top + bottom) / 2) \\times \(h) = \(a)$ square cm"],
                    figure: FormulaFigure.trapezoid("\(top) cm", "\(bottom) cm", "\(h) cm"))
            },
            { d in
                let top = d.int(4...9), bottom = top + 2 * d.int(1...4), h = d.int(4...9), a = (top + bottom) / 2 * h
                return FormulaDraft(prompt: "A trapezoid has bases of \(top) cm and \(bottom) cm and an area of \(a) square cm. What is its height?", right: "\(h) cm", wrong: [
                    FormulaWrong(FormulaSheet.short(h, over: 2), " cm", "You divided by the bases added up. Divide by their average."),
                    FormulaWrong(2 * h, " cm", "You doubled once too often. Area divided by the average of the bases is the height."),
                    FormulaWrong(h + 1, " cm", "Check it: $\((top + bottom) / 2) \\times \(h + 1) = \((top + bottom) / 2 * (h + 1))$, not \(a)."),
                ], steps: ["The average of the bases is $\\frac{1}{2}(\(top) + \(bottom)) = \((top + bottom) / 2)$.", "$\(a) \\div \((top + bottom) / 2) = \(h)$ cm"])
            },
        ])

    private static let diameter = Formula(
        id: "diameter", levels: both, group: .flat, name: "Radius and diameter", latex: "d = 2r",
        say: "The diameter goes all the way across, through the middle. It's two radiuses.",
        example: "Radius 6 cm: the diameter is $2 \\times 6 = 12$ cm.",
        watch: "Check which one the question gives you before you use it.",
        figure: FormulaFigure.circle(radius: "r"),
        recall: ("Which one is true of a circle with radius $r$ and diameter $d$?", [
            FormulaWrong("$r = 2d$", "That's backwards: the radius is the shorter one, from the middle to the edge."),
            FormulaWrong("$d = r^2$", "The diameter is two radiuses end to end, so double it. Don't square it."),
            FormulaWrong("$d = r + 2$", "Two radiuses means times 2, not plus 2."),
        ]),
        makers: [
            { d in
                let r = d.int(4...15)
                return FormulaDraft(prompt: "What is the diameter of this circle?", right: "\(2 * r) cm", wrong: [
                    FormulaWrong(r, " cm", "That's the radius, from the middle to the edge. The diameter goes all the way across."),
                    FormulaWrong(FormulaSheet.short(r, over: 2), " cm", "You halved it. The diameter is longer than the radius, so double it."),
                    FormulaWrong(r * r, " cm", "You squared it. Double it instead."),
                    FormulaWrong(r + 2, " cm", "You added 2. It's times 2."),
                ], steps: ["$d = 2r$", "$2 \\times \(r) = \(2 * r)$ cm"], figure: FormulaFigure.circle(radius: "\(r) cm"))
            },
            { d in
                let r = d.int(4...15)
                return FormulaDraft(prompt: "What is the radius of this circle?", right: "\(r) cm", wrong: [
                    FormulaWrong(2 * r, " cm", "That's the diameter, all the way across. The radius is half of it."),
                    FormulaWrong(4 * r, " cm", "You doubled the diameter. The radius is shorter, so halve it."),
                    FormulaWrong(2 * r - 2, " cm", "You took away 2. Divide by 2."),
                ], steps: ["The radius is half the diameter.", "$\(2 * r) \\div 2 = \(r)$ cm"], figure: FormulaFigure.circle(diameter: "\(2 * r) cm"))
            },
        ])

    private static let circumference = Formula(
        id: "circumference", levels: [.middle], group: .flat, name: "Circumference of a circle", latex: "C = 2\\pi r = \\pi d",
        say: "The distance around a circle: pi times the diameter. Pi is about 3.14.",
        example: "Radius 5 cm: $2 \\times \\pi \\times 5 = 10\\pi$ cm.",
        watch: "Around is a length, so there's no squaring. If you see $r^2$, that's area.",
        figure: FormulaFigure.circle(radius: "r"),
        recall: ("Which one gives the circumference of a circle?", [
            FormulaWrong("$\\pi r^2$", "That's the area. The square in it means square units, and a distance around isn't in square units."),
            FormulaWrong("$\\pi r$", "That's only halfway around. Use the diameter, or double the radius."),
            FormulaWrong("$2\\pi d$", "The diameter already is two radiuses. This doubles it again."),
        ]),
        recallRight: "$2\\pi r$",
        makers: [
            { d in
                let r = d.int(3...12)
                return FormulaDraft(prompt: "What is the circumference of this circle?", right: "$\(2 * r)\\pi$ cm", wrong: [
                    FormulaWrong("$\(r * r)\\pi$ cm", "You found the area, $\\pi r^2$. Around the edge is $2\\pi r$."),
                    FormulaWrong("$\(r)\\pi$ cm", "That's pi times the radius: halfway around."),
                    FormulaWrong("$\(4 * r)\\pi$ cm", "You doubled twice. Double the radius once."),
                ], steps: ["$C = 2\\pi r$", "$2 \\times \\pi \\times \(r) = \(2 * r)\\pi$ cm"], figure: FormulaFigure.circle(radius: "\(r) cm"))
            },
            { d in
                let r = d.int(3...12), c = 2 * r
                return FormulaDraft(prompt: "The circumference of a circle is $\(c)\\pi$ inches. What is its radius?", right: "\(r) inches", wrong: [
                    FormulaWrong(c, " inches", "That's the diameter: the circumference is $\\pi$ times $d$. The radius is half."),
                    FormulaWrong(2 * c, " inches", "You doubled. Going from the circumference back to the radius, halve."),
                    FormulaWrong(FormulaSheet.short(r, over: 2), " inches", "You halved twice. Once gets you from the diameter to the radius."),
                ], steps: ["$2\\pi r = \(c)\\pi$, so $2r = \(c)$.", "$r = \(r)$ inches"])
            },
        ])

    private static let circleArea = Formula(
        id: "circle-area", levels: [.middle], group: .flat, name: "Area of a circle", latex: "A = \\pi r^2",
        say: "Pi times the radius times the radius.",
        example: "Radius 5 cm: $\\pi \\times 5^2 = 25\\pi$ square cm.",
        watch: "Given the diameter? Halve it before you square it.",
        figure: FormulaFigure.circle(radius: "r"),
        recall: ("Which one gives the area of a circle?", [
            FormulaWrong("$2\\pi r$", "That's the circumference, the distance around. Area needs something squared."),
            FormulaWrong("$\\pi d^2$", "It's the radius that's squared. Squaring the diameter comes out four times too big."),
            FormulaWrong("$(\\pi r)^2$", "Only the $r$ is squared, not the pi."),
        ]),
        recallRight: "$\\pi r^2$",
        makers: [
            { d in
                let r = d.int(3...12)
                return FormulaDraft(prompt: "What is the area of this circle?", right: "$\(r * r)\\pi$ square cm", wrong: [
                    FormulaWrong("$\(2 * r)\\pi$ square cm", "That's $2\\pi r$, the distance around. For area, square the radius."),
                    FormulaWrong("$\(4 * r * r)\\pi$ square cm", "You squared the diameter. Square the radius, \(r)."),
                    FormulaWrong("$\(r)\\pi$ square cm", "You forgot to square the radius."),
                ], steps: ["$A = \\pi r^2$", "$\\pi \\times \(r)^2 = \(r * r)\\pi$ square cm"], figure: FormulaFigure.circle(radius: "\(r) cm"))
            },
            { d in
                let r = d.int(3...10)
                return FormulaDraft(prompt: "This circle is \(2 * r) cm across. What is its area?", right: "$\(r * r)\\pi$ square cm", wrong: [
                    FormulaWrong("$\(4 * r * r)\\pi$ square cm", "You squared the diameter, \(2 * r). Halve it first to get the radius."),
                    FormulaWrong("$\(2 * r)\\pi$ square cm", "That's $\\pi d$, the distance around."),
                    FormulaWrong("$\(2 * r * r)\\pi$ square cm", "Halve the diameter before you square it, not after."),
                ], steps: ["The radius is half of \(2 * r): \(r) cm.", "$\\pi \\times \(r)^2 = \(r * r)\\pi$ square cm"], figure: FormulaFigure.circle(diameter: "\(2 * r) cm"))
            },
        ])

    // MARK: Solids

    static let solid: [Formula] = [boxVolume, cubeVolume, boxSurface, cubeSurface, cylinderVolume]

    private static let boxVolume = Formula(
        id: "box-volume", levels: both, group: .solid, name: "Volume of a box", latex: "V = l \\times w \\times h",
        say: "Length times width times height: how many little cubes fill it.",
        example: "5 by 3 by 2: $5 \\times 3 \\times 2 = 30$ cubic cm.",
        watch: "Volume is in cubic units. A box is also called a rectangular prism.",
        figure: FormulaFigure.box("l", "w", "h"),
        recall: ("Which one gives the volume of a box (a rectangular prism)?", [
            FormulaWrong("$V = l + w + h$", "Adding gives a length. The cubes inside come in layers, so multiply."),
            FormulaWrong("$V = l \\times w$", "That's just the bottom layer's area. Multiply by how tall it is."),
            FormulaWrong("$V = 2(lw + lh + wh)$", "That's the surface area, the wrapping paper. Volume is what's inside."),
        ]),
        makers: [
            { d in
                let w = d.int(2...5), h = d.int(2...6), l = d.int((w + 1)...9), v = l * w * h
                return FormulaDraft(prompt: "What is the volume of this box?", right: "\(v) cubic cm", wrong: [
                    FormulaWrong(l + w + h, " cubic cm", "You added the three sides. Multiply them."),
                    FormulaWrong(l * w, " cubic cm", "That's one layer, length times width. Multiply by the height, \(h)."),
                    FormulaWrong(2 * (l * w + l * h + w * h), " cubic cm", "That's the surface area, all six faces. Volume fills the inside."),
                ], steps: ["$V = l \\times w \\times h$", "$\(l) \\times \(w) \\times \(h) = \(v)$ cubic cm"], figure: FormulaFigure.box("\(l) cm", "\(w) cm", "\(h) cm"))
            },
            { d in
                let w = d.int(2...5), h = d.int(3...8), l = d.int((w + 1)...8), v = l * w * h
                return FormulaDraft(prompt: "A box holds \(v) cubic inches. It is \(l) inches long and \(w) inches wide. How tall is it?", right: "\(h) inches", wrong: [
                    FormulaWrong(v / l, " inches", "You divided by the length only. Divide by the width too."),
                    FormulaWrong(v / w, " inches", "You divided by the width only. Divide by the length too."),
                    FormulaWrong(v - l * w, " inches", "You subtracted the bottom's area. Divide by it."),
                ], steps: ["The bottom is $\(l) \\times \(w) = \(l * w)$ square inches.", "$\(v) \\div \(l * w) = \(h)$ inches"])
            },
        ])

    private static let cubeVolume = Formula(
        id: "cube-volume", levels: [.lower], group: .solid, name: "Volume of a cube", latex: "V = s^3",
        say: "Side times side times side.",
        example: "4 cm sides: $4 \\times 4 \\times 4 = 64$ cubic cm.",
        watch: "$s^3$ is $s \\times s \\times s$, not $s \\times 3$.",
        figure: FormulaFigure.box("s", "s", "s"),
        recall: ("Which one gives the volume of a cube with side $s$?", [
            FormulaWrong("$V = 3 \\times s$", "The little 3 means multiply $s$ by itself three times over, not times 3."),
            FormulaWrong("$V = s^2$", "That's the area of one face. A cube is that many squares, $s$ layers high."),
            FormulaWrong("$V = 6 \\times s^2$", "That's all six faces, the outside. Volume is what's inside."),
        ]),
        makers: [
            { d in
                let s = d.int(2...6)
                return FormulaDraft(prompt: "What is the volume of a cube with sides of \(s) cm?", right: "\(s * s * s) cubic cm", wrong: [
                    FormulaWrong(3 * s, " cubic cm", "You did $\(s) \\times 3$. Cubed means $\(s) \\times \(s) \\times \(s)$."),
                    FormulaWrong(s * s, " cubic cm", "That's one face. Multiply by \(s) once more."),
                    FormulaWrong(6 * s * s, " cubic cm", "That's the area of all six faces. Volume is what's inside."),
                    FormulaWrong(4 * s, " cubic cm", "That's the distance around one face."),
                ], steps: ["$V = s^3$", "$\(s) \\times \(s) \\times \(s) = \(s * s * s)$ cubic cm"])
            },
        ])

    private static let boxSurface = Formula(
        id: "box-surface", levels: both, group: .solid, name: "Surface area of a box", latex: "SA = 2(lw + lh + wh)",
        say: "Find the front, the top and one side, add them, then double: every face has a twin.",
        example: "5 by 3 by 2: $2(15 + 10 + 6) = 62$ square cm.",
        watch: "Six faces, in three matching pairs. It's an area, so square units.",
        figure: FormulaFigure.box("l", "w", "h"),
        recall: ("Which one gives the surface area of a box?", [
            FormulaWrong("$lw + lh + wh$", "That's three faces. A box has six: each of those has a twin on the other side."),
            FormulaWrong("$l \\times w \\times h$", "That's the volume, what fits inside. Surface area is the outside."),
            FormulaWrong("$2(l + w + h)$", "Each face is an area, so its sides have to be multiplied before they're added up."),
        ]),
        recallRight: "$2(lw + lh + wh)$",
        makers: [
            { d in
                let w = d.int(2...4), h = d.int(2...5), l = d.int((w + 1)...7), half = l * w + l * h + w * h
                return FormulaDraft(prompt: "What is the surface area of this box?", right: "\(2 * half) square cm", wrong: [
                    FormulaWrong(half, " square cm", "That's three of the faces. Double it for the matching three."),
                    FormulaWrong(l * w * h, " square cm", "That's the volume. Surface area adds up the six faces."),
                    FormulaWrong(4 * half, " square cm", "You doubled twice. Each face has just one twin."),
                ], steps: ["Three faces: $\(l) \\times \(w) = \(l * w)$, $\(l) \\times \(h) = \(l * h)$, $\(w) \\times \(h) = \(w * h)$.",
                           "Add and double: $2 \\times \(half) = \(2 * half)$ square cm"], figure: FormulaFigure.box("\(l) cm", "\(w) cm", "\(h) cm"))
            },
        ])

    private static let cubeSurface = Formula(
        id: "cube-surface", levels: [.middle], group: .solid, name: "Cubes: surface area and volume", latex: "SA = 6s^2 \\quad V = s^3",
        say: "Six square faces outside; side times side times side inside.",
        example: "Surface area 54: $54 \\div 6 = 9$, so $s = 3$ and $V = 27$.",
        watch: "To get from one to the other, go back to the side first.",
        figure: FormulaFigure.box("s", "s", "s"),
        recall: ("Which are the surface area and volume of a cube?", [
            FormulaWrong("$SA = s^3 \\quad V = 6s^2$", "Those are swapped. The one with $s^3$ is in cubic units, so it's the volume."),
            FormulaWrong("$SA = 4s^2 \\quad V = s^3$", "A cube has six faces: four around, plus the top and bottom."),
            FormulaWrong("$SA = 6s \\quad V = 3s$", "A face is $s \\times s$, not $s$, and the inside is $s \\times s \\times s$."),
        ]),
        makers: [
            { d in
                let s = d.int(2...10)
                return FormulaDraft(prompt: "What is the surface area of a cube with sides of \(s) cm?", right: "\(6 * s * s) square cm", wrong: [
                    FormulaWrong(s * s * s, " square cm", "That's the volume. For the outside, count six faces."),
                    FormulaWrong(4 * s * s, " square cm", "That's four faces. Don't forget the top and the bottom."),
                    FormulaWrong(s * s, " square cm", "That's one face. A cube has six."),
                ], steps: ["One face is $\(s) \\times \(s) = \(s * s)$.", "$6 \\times \(s * s) = \(6 * s * s)$ square cm"])
            },
            { d in
                let s = d.int(2...9), sa = 6 * s * s
                return FormulaDraft(prompt: "A cube has a surface area of \(sa) square inches. What is its volume?", right: "\(s * s * s) cubic inches", wrong: [
                    FormulaWrong(s * s, " cubic inches", "That's one face, \(sa) divided by 6. Find the side, then cube it."),
                    FormulaWrong(sa, " cubic inches", "That's the surface area again. Work back to the side first."),
                    FormulaWrong(3 * s, " cubic inches", "You found the side, \(s), and multiplied by 3. Cube it: $\(s) \\times \(s) \\times \(s)$."),
                ], steps: ["One face: $\(sa) \\div 6 = \(s * s)$, so the side is \(s).", "$\(s)^3 = \(s * s * s)$ cubic inches"])
            },
        ])

    private static let cylinderVolume = Formula(
        id: "cylinder-volume", levels: [.middle], group: .solid, name: "Volume of a cylinder", latex: "V = \\pi r^2 h",
        say: "The area of the circle on the end, times the height.",
        example: "Radius 3, height 5: $\\pi \\times 9 \\times 5 = 45\\pi$.",
        watch: "Every prism works this way: area of the end times the height.",
        figure: FormulaFigure.cylinder("r", "h"),
        recall: ("Which one gives the volume of a cylinder?", [
            FormulaWrong("$2\\pi r h$", "That's the curved side, unrolled into a rectangle. Volume uses the area of the end."),
            FormulaWrong("$\\pi r^2$", "That's one circle on the end. Multiply by how tall it is."),
            FormulaWrong("$\\pi r h^2$", "It's the radius that's squared, because the end is a circle."),
        ]),
        recallRight: "$\\pi r^2 h$",
        makers: [
            { d in
                let r = d.int(2...6), h = d.int(3...10)
                return FormulaDraft(prompt: "What is the volume of this cylinder?", right: "$\(r * r * h)\\pi$ cubic cm", wrong: [
                    FormulaWrong("$\(r * h)\\pi$ cubic cm", "You didn't square the radius. The end is a circle: $\\pi r^2$."),
                    FormulaWrong("$\(2 * r * h)\\pi$ cubic cm", "You doubled the radius instead of squaring it."),
                    FormulaWrong("$\(4 * r * r * h)\\pi$ cubic cm", "You squared the diameter. Square the radius, \(r)."),
                    FormulaWrong("$\(r * r)\\pi$ cubic cm", "That's just the circle. Multiply by the height, \(h)."),
                ], steps: ["The circle: $\\pi \\times \(r)^2 = \(r * r)\\pi$.", "Times the height: $\(r * r)\\pi \\times \(h) = \(r * r * h)\\pi$ cubic cm"],
                    figure: FormulaFigure.cylinder("\(r) cm", "\(h) cm"))
            },
        ])

    // MARK: Angles and triangles

    static let angles: [Formula] = [triangleAngles, quadrilateralAngles, straightLine, rightAngle, clockAngle, polygonAngles, pythagoras, similar]

    private static let triangleAngles = Formula(
        id: "triangle-angles", levels: both, group: .angles, name: "Angles in a triangle", latex: "a + b + c = 180^\\circ",
        say: "The three angles of any triangle add up to 180 degrees.",
        example: "Two angles are 50° and 60°: the third is $180 - 50 - 60 = 70$ degrees.",
        watch: "In an equilateral triangle each one is 60°. In an isosceles triangle, two match.",
        figure: FormulaFigure.angles("a", "b", "c"),
        recall: ("The three angles of a triangle always do what?", [
            FormulaWrong("$a + b + c = 360^\\circ$", "360 is for shapes with four sides. A triangle is half of one."),
            FormulaWrong("$a + b + c = 90^\\circ$", "90 is a single square corner. Three angles come to more than that."),
            FormulaWrong("$a + b = c$", "That only happens in a right triangle. What's always true is what they all add up to."),
        ]),
        makers: [
            { d in
                let a = d.int(30...80), b = d.int(35...75), c = 180 - a - b
                return FormulaDraft(prompt: "What is the missing angle?", right: "\(c)°", wrong: [
                    FormulaWrong(a + b, "°", "That's the two you know added up. Take it away from 180."),
                    FormulaWrong(360 - a - b, "°", "You started from 360, which is for four-sided shapes. A triangle's angles make 180."),
                    FormulaWrong(180 - a, "°", "You took away only one of the angles. Take away the \(b)° too."),
                ], steps: ["$\(a) + \(b) = \(a + b)$", "$180 - \(a + b) = \(c)$ degrees"], figure: FormulaFigure.angles("\(a)°", "\(b)°", "?"))
            },
            { d in
                let base = d.int(35...75), top = 180 - 2 * base
                return FormulaDraft(prompt: "An isosceles triangle has two equal angles of \(base)°. What is the third angle?", right: "\(top)°", wrong: [
                    FormulaWrong(180 - base, "°", "You took away one of them. There are two \(base)° angles."),
                    FormulaWrong(2 * base, "°", "That's the two equal ones added up. Take it away from 180."),
                    FormulaWrong(base, "°", "Only two of them match. The third is whatever is left of 180."),
                    FormulaWrong(360 - 2 * base, "°", "A triangle's angles make 180, not 360."),
                ], steps: ["$2 \\times \(base) = \(2 * base)$", "$180 - \(2 * base) = \(top)$ degrees"])
            },
        ])

    private static let quadrilateralAngles = Formula(
        id: "quadrilateral-angles", levels: [.lower], group: .angles, name: "Angles in a four-sided shape", latex: "a + b + c + d = 360^\\circ",
        say: "The four angles of any four-sided shape add up to 360 degrees.",
        example: "Three angles are 90°, 90° and 70°: the fourth is $360 - 250 = 110$ degrees.",
        watch: "It splits into two triangles, and $180 + 180 = 360$.",
        figure: FormulaFigure.polygon(4, cut: true),
        recall: ("The angles of any four-sided shape always add up to what?", [
            FormulaWrong("$180^\\circ$", "That's a triangle. A four-sided shape is two triangles."),
            FormulaWrong("$400^\\circ$", "Four square corners is $4 \\times 90$, which isn't 400."),
            FormulaWrong("$90^\\circ$", "That's one square corner. A rectangle has four."),
        ]),
        recallRight: "$360^\\circ$",
        makers: [
            { d in
                let a = d.int(70...110), b = d.int(65...105), c = d.int(75...115), left = 360 - a - b - c
                return FormulaDraft(prompt: "Three angles of a four-sided shape are \(a)°, \(b)° and \(c)°. What is the fourth?", right: "\(left)°", wrong: [
                    FormulaWrong(a + b + c, "°", "That's the three you know added up. Take it away from 360."),
                    FormulaWrong(400 - a - b - c, "°", "You started from 400. Four square corners make 360."),
                    FormulaWrong(360 - a - b, "°", "You left out the \(c)°. Take away all three."),
                ], steps: ["$\(a) + \(b) + \(c) = \(a + b + c)$", "$360 - \(a + b + c) = \(left)$ degrees"])
            },
        ])

    private static let straightLine = Formula(
        id: "straight-line", levels: both, group: .angles, name: "Angles on a straight line", latex: "a + b = 180^\\circ",
        say: "Angles side by side on a straight line add up to 180 degrees. They're called supplementary.",
        example: "One is 130°: the other is $180 - 130 = 50$ degrees.",
        watch: "Where two lines cross, the angles straight across from each other are equal.",
        figure: FormulaFigure.pair("a", "b", corner: false),
        recall: ("Two angles sit side by side on a straight line. What's true?", [
            FormulaWrong("$a + b = 90^\\circ$", "90 is a square corner. A straight line is twice that."),
            FormulaWrong("$a + b = 360^\\circ$", "360 goes all the way around. A straight line is half of that."),
            FormulaWrong("$a = b$", "Angles across from each other are equal. Side by side, they share the line."),
        ]),
        makers: [
            { d in
                let a = d.int(95...150)
                return FormulaDraft(prompt: "What is the missing angle?", right: "\(180 - a)°", wrong: [
                    FormulaWrong(360 - a, "°", "You started from 360, all the way around. A straight line is 180."),
                    FormulaWrong(a, "°", "They'd only match if the line stood straight up. Side by side they make 180."),
                    FormulaWrong(a - 90, "°", "You took away a square corner. Take \(a) from 180."),
                ], steps: ["A straight line is 180 degrees.", "$180 - \(a) = \(180 - a)$ degrees"], figure: FormulaFigure.pair("\(a)°", "?", corner: false))
            },
            { d in
                let a = d.int(25...80)
                return FormulaDraft(prompt: "Two lines cross. One of the angles is \(a)°. What is the angle right next to it?", right: "\(180 - a)°", wrong: [
                    FormulaWrong(a, "°", "The one straight across is \(a)° too. The one next to it shares a straight line with it."),
                    FormulaWrong(90 - a, "°", "That would make a square corner. Next to each other they make a straight line, 180."),
                    FormulaWrong(360 - a, "°", "All four angles make 360. Two side by side make 180."),
                ], steps: ["Next to each other, they make a straight line: 180.", "$180 - \(a) = \(180 - a)$ degrees"])
            },
        ])

    private static let rightAngle = Formula(
        id: "right-angle", levels: both, group: .angles, name: "Angles in a square corner", latex: "a + b = 90^\\circ",
        say: "Two angles that make a square corner add up to 90 degrees. They're called complementary.",
        example: "One is 35°: the other is $90 - 35 = 55$ degrees.",
        watch: "Complementary makes a Corner (90). Supplementary makes a Straight line (180).",
        figure: FormulaFigure.pair("a", "b", corner: true),
        recall: ("Two angles are complementary. What's true?", [
            FormulaWrong("$a + b = 180^\\circ$", "That's supplementary: S for Straight. Complementary is C for Corner."),
            FormulaWrong("$a + b = 360^\\circ$", "360 is all the way around."),
            FormulaWrong("$a = b$", "They don't have to match. They have to fill a square corner."),
        ]),
        makers: [
            { d in
                let a = d.int(12...78)
                return FormulaDraft(prompt: "What is the missing angle?", right: "\(90 - a)°", wrong: [
                    FormulaWrong(180 - a, "°", "You started from 180, a straight line. The little square means 90."),
                    FormulaWrong(a, "°", "They don't have to match. Together they make 90."),
                    FormulaWrong(100 - a, "°", "You started from 100. A square corner is 90."),
                ], steps: ["A square corner is 90 degrees.", "$90 - \(a) = \(90 - a)$ degrees"], figure: FormulaFigure.pair("?", "\(a)°", corner: true))
            },
        ])

    private static let clockAngle = Formula(
        id: "clock-angle", levels: [.lower], group: .angles, name: "Angles on a clock", latex: "1 \\text{ hour} = 30^\\circ",
        say: "All the way around is 360 degrees and there are 12 numbers, so from one number to the next is 30.",
        example: "4:00 is 4 numbers apart: $4 \\times 30 = 120$ degrees.",
        watch: "They usually want the smaller angle, the short way around.",
        figure: FormulaFigure.clock(1),
        recall: ("On a clock, how big is the angle from one number to the next?", [
            FormulaWrong("$12^\\circ$", "There are 12 numbers, but each gap is $360 \\div 12$."),
            FormulaWrong("$5^\\circ$", "Five minutes, yes, but in degrees it's $360 \\div 12$."),
            FormulaWrong("$60^\\circ$", "Sixty is how many minutes. The whole circle is 360 degrees, shared by 12."),
        ]),
        recallRight: "$30^\\circ$",
        makers: [
            { d in
                let h = d.pick([1, 2, 3, 4, 5, 7, 8, 9, 10, 11]), gap = min(h, 12 - h)
                return FormulaDraft(prompt: "It's \(h):00. What is the smaller angle between the hands?", right: "\(30 * gap)°", wrong: [
                    FormulaWrong(360 - 30 * gap, "°", "That's the long way around. Count the gaps the short way: \(gap)."),
                    FormulaWrong(5 * gap, "°", "You counted in minutes, five to a number. Each number is 30 degrees."),
                    FormulaWrong(12 * gap, "°", "You multiplied by 12. There are 12 gaps, and each is $360 \\div 12 = 30$ degrees."),
                ], steps: ["The hands are \(gap) \(gap == 1 ? "number" : "numbers") apart.", "$\(gap) \\times 30 = \(30 * gap)$ degrees"], figure: FormulaFigure.clock(h))
            },
        ])

    private static let polygonAngles = Formula(
        id: "polygon-angles", levels: [.middle], group: .angles, name: "Angles in a polygon", latex: "(n - 2) \\times 180^\\circ",
        say: "Two less than the number of sides, times 180, is all the angles added up. For one angle of a regular shape, divide by the number of sides.",
        example: "A hexagon: $4 \\times 180 = 720$, and each angle is $720 \\div 6 = 120$ degrees.",
        watch: "Cut it into triangles from one corner: there are always two fewer triangles than sides.",
        figure: FormulaFigure.polygon(6, cut: true),
        recall: ("Which one gives the inside angles of a shape with $n$ sides, added up?", [
            FormulaWrong("$n \\times 180^\\circ$", "Cut it into triangles from one corner and you get two fewer triangles than sides."),
            FormulaWrong("$360^\\circ \\div n$", "That's one outside angle of a regular shape."),
            FormulaWrong("$(n - 2) \\times 90^\\circ$", "Each piece is a triangle, and a triangle is 180."),
        ]),
        makers: [
            { d in
                let (name, n) = d.pick([("pentagon", 5), ("hexagon", 6), ("octagon", 8), ("decagon (10 sides)", 10)])
                return FormulaDraft(prompt: "What do the inside angles of \(name == "octagon" ? "an" : "a") \(name) add up to?", right: "\((n - 2) * 180)°", wrong: [
                    FormulaWrong(n * 180, "°", "You multiplied by all \(n) sides. It cuts into \(n - 2) triangles."),
                    FormulaWrong((n - 1) * 180, "°", "It's two fewer triangles than sides, not one fewer."),
                    FormulaWrong(360, "°", "That's a four-sided shape, or the outside angles. Use $(n - 2) \\times 180$."),
                ], steps: ["\(n) sides make $\(n) - 2 = \(n - 2)$ triangles.", "$\(n - 2) \\times 180 = \((n - 2) * 180)$ degrees"], figure: FormulaFigure.polygon(n, cut: false))
            },
            { d in
                let (name, n) = d.pick([("pentagon", 5), ("hexagon", 6), ("octagon", 8), ("decagon (10 sides)", 10)]), all = (n - 2) * 180
                return FormulaDraft(prompt: "How big is each inside angle of a regular \(name)?", right: "\(all / n)°", wrong: [
                    FormulaWrong(360 / n, "°", "That's the outside angle. The inside one is 180 minus it."),
                    FormulaWrong(all, "°", "That's all \(n) angles added up. Divide by \(n)."),
                    FormulaWrong(180, "°", "That's a straight line. Find the total, then divide by \(n)."),
                ], steps: ["All of them: $(\(n) - 2) \\times 180 = \(all)$.", "$\(all) \\div \(n) = \(all / n)$ degrees each"], figure: FormulaFigure.polygon(n, cut: false))
            },
        ])

    private static let pythagoras = Formula(
        id: "pythagoras", levels: [.middle], group: .angles, name: "Pythagorean theorem", latex: "a^2 + b^2 = c^2",
        say: "In a right triangle, square the two short sides and add: that's the long side squared.",
        example: "Legs 3 and 4: $9 + 16 = 25$, so the long side is 5.",
        watch: "$c$ is always the longest side, across from the square corner. Learn these: 3-4-5, 5-12-13, 8-15-17, 7-24-25, and their doubles.",
        figure: FormulaFigure.rightTriangle("a", "b", "c"),
        recall: ("In a right triangle with longest side $c$, which one is true?", [
            FormulaWrong("$a + b = c$", "Going straight across is shorter than going around two sides. It's their squares that add up."),
            FormulaWrong("$a^2 + c^2 = b^2$", "The longest side stands on its own, and that's $c$."),
            FormulaWrong("$(a + b)^2 = c^2$", "Square each one first, then add."),
        ]),
        makers: [
            { d in
                let (a, b, c) = d.pick([(3, 4, 5), (6, 8, 10), (5, 12, 13), (8, 15, 17), (9, 12, 15), (12, 16, 20), (7, 24, 25)])
                return FormulaDraft(prompt: "How long is the longest side?", right: "\(c)", wrong: [
                    FormulaWrong(a + b, "", "You added the sides. Square them first, add, then take the square root."),
                    FormulaWrong(c * c, "", "That's $c^2$. Take the square root to get $c$."),
                    FormulaWrong(b + 2, "", "Check it: $\(b + 2)^2 = \((b + 2) * (b + 2))$, but $\(a)^2 + \(b)^2 = \(c * c)$."),
                    FormulaWrong(c + 1, "", "Check it: $\(c + 1)^2 = \((c + 1) * (c + 1))$, but $\(a)^2 + \(b)^2 = \(c * c)$."),
                ], steps: ["$\(a)^2 + \(b)^2 = \(a * a) + \(b * b) = \(c * c)$", "$\\sqrt{\(c * c)} = \(c)$"], figure: FormulaFigure.rightTriangle("\(a)", "\(b)", "?"))
            },
            { d in
                let (a, b, c) = d.pick([(3, 4, 5), (6, 8, 10), (5, 12, 13), (8, 15, 17), (9, 12, 15), (12, 16, 20), (7, 24, 25)])
                return FormulaDraft(prompt: "How long is the missing side?", right: "\(b)", wrong: [
                    FormulaWrong(c - a, "", "You subtracted the sides. Square them first, subtract, then take the square root."),
                    FormulaWrong(b * b, "", "That's the side squared. Take the square root."),
                    FormulaWrong(c + a, "", "You added. The longest side is \(c), so this one has to be shorter."),
                ], steps: ["$\(c)^2 - \(a)^2 = \(c * c) - \(a * a) = \(b * b)$", "$\\sqrt{\(b * b)} = \(b)$"], figure: FormulaFigure.rightTriangle("\(a)", "?", "\(c)"))
            },
        ])

    private static let similar = Formula(
        id: "similar", levels: [.middle], group: .angles, name: "Similar shapes", latex: "k \\to k^2 \\to k^3",
        say: "Make every side $k$ times as long and the area is $k^2$ times as big, and the volume $k^3$ times.",
        example: "Sides 3 times as long: the area is $3^2 = 9$ times, the volume $3^3 = 27$ times.",
        watch: "Similar means the same shape at a different size. The angles stay the same.",
        recall: ("Every side gets $k$ times as long. What happens to the area?", [
            FormulaWrong("$\\times\\ k$", "The sides grow $k$ times both ways, across and up, so it's $k$ twice."),
            FormulaWrong("$\\times\\ 2k$", "It's $k$ times $k$, not $k$ plus $k$."),
            FormulaWrong("$\\times\\ k^3$", "That's volume, which grows in three directions. Area grows in two."),
        ]),
        recallRight: "$\\times\\ k^2$",
        makers: [
            { d in
                let k = d.int(3...5), a = d.int(4...12)
                return FormulaDraft(prompt: "Two rectangles are similar. The sides of the big one are \(k) times as long. The small one's area is \(a) square cm. What is the big one's area?",
                    right: "\(a * k * k) square cm", wrong: [
                        FormulaWrong(a * k, " square cm", "You multiplied by \(k) once. It grows \(k) times across and \(k) times up."),
                        FormulaWrong(a * 2 * k, " square cm", "You multiplied by $2 \\times \(k)$. It's $\(k) \\times \(k)$."),
                        FormulaWrong(a * k * k * k, " square cm", "You used $\(k)^3$, which is for volume."),
                    ], steps: ["The area grows $\(k)^2 = \(k * k)$ times.", "$\(a) \\times \(k * k) = \(a * k * k)$ square cm"])
            },
            { d in
                let k = d.int(2...4), v = d.int(2...6)
                return FormulaDraft(prompt: "Two boxes are similar. The sides of the big one are \(k) times as long. The small one's volume is \(v) cubic cm. What is the big one's volume?",
                    right: "\(v * k * k * k) cubic cm", wrong: [
                        FormulaWrong(v * k, " cubic cm", "You multiplied by \(k) once. It grows in three directions."),
                        FormulaWrong(v * k * k, " cubic cm", "You used $\(k)^2$, which is for area. Volume is $\(k)^3$."),
                        FormulaWrong(v * 3 * k, " cubic cm", "You multiplied by $3 \\times \(k)$. It's $\(k) \\times \(k) \\times \(k)$."),
                    ], steps: ["The volume grows $\(k)^3 = \(k * k * k)$ times.", "$\(v) \\times \(k * k * k) = \(v * k * k * k)$ cubic cm"])
            },
        ])
}
