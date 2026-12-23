import Foundation

extension FormulaSheet {
    /// A list as it's read: "4, 7, 9".
    private static func list(_ numbers: [Int]) -> String { numbers.map(String.init).joined(separator: ", ") }

    /// "1st", "22nd", "13th".
    private static func nth(_ n: Int) -> String {
        let ending = (11...13).contains(n % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th"
        return "\(n)\(ending)"
    }

    /// A number as a plain decimal: 0.4, 12.5.
    private static func dec(_ v: Double) -> String { String(format: "%g", v) }

    /// "+ 5" or "- 5", for a line's equation.
    private static func signed(_ n: Int) -> String { n < 0 ? "- \(-n)" : "+ \(n)" }

    // MARK: Numbers

    static let number: [Formula] = [order, metric, facts, divisibility, squares, powerTimes, powerDivide, powerPower, powerNegative]

    private static let order = Formula(
        id: "order", levels: both, group: .number, name: "Order of operations", latex: "(\\ ) \\to x^2 \\to \\times\\div \\to +-",
        say: "Parentheses, then exponents, then multiply and divide from left to right, then add and subtract from left to right.",
        example: "$3 + 4 \\times 2^2 = 3 + 4 \\times 4 = 3 + 16 = 19$",
        watch: "Multiplying doesn't beat dividing, and adding doesn't beat subtracting. Within a pair, go left to right.",
        recall: ("Which order is right?", [
            FormulaWrong("$(\\ ) \\to \\times\\div \\to x^2 \\to +-$", "Exponents come before multiplying: in $2 \\times 3^2$, the $3^2$ goes first."),
            FormulaWrong("$x^2 \\to (\\ ) \\to \\times\\div \\to +-$", "Parentheses are always first. That's what they're for."),
            FormulaWrong("$(\\ ) \\to x^2 \\to +- \\to \\times\\div$", "Multiplying and dividing come before adding and subtracting."),
        ]),
        makers: [
            { d in
                let a = d.int(2...9), b = d.int(3...9), c = d.int(3...9)
                return FormulaDraft(prompt: "$\(a) + \(b) \\times \(c) = \\ ?$", right: "\(a + b * c)", wrong: [
                    FormulaWrong((a + b) * c, "", "You added first. Multiplying comes before adding."),
                    FormulaWrong(a + b + c, "", "You added all three. One of them is times."),
                    FormulaWrong(a * b + c, "", "You swapped the plus and the times."),
                ], steps: ["Multiply first: $\(b) \\times \(c) = \(b * c)$.", "$\(a) + \(b * c) = \(a + b * c)$"])
            },
            { d in
                let a = d.int(2...9), b = d.int(2...5), c = d.int(3...5)
                return FormulaDraft(prompt: "$\(a) + \(b) \\times \(c)^2 = \\ ?$", right: "\(a + b * c * c)", wrong: [
                    FormulaWrong((a + b) * c * c, "", "You added before you multiplied."),
                    FormulaWrong(a + b * c * b * c, "", "You multiplied before the exponent. Only the \(c) is squared."),
                    FormulaWrong(a + b * c * 2, "", "You did $\(c) \\times 2$. Squared means $\(c) \\times \(c)$."),
                ], steps: ["Exponent first: $\(c)^2 = \(c * c)$.", "Then multiply: $\(b) \\times \(c * c) = \(b * c * c)$.", "Then add: $\(a) + \(b * c * c) = \(a + b * c * c)$"])
            },
            { d in
                let b = d.int(3...9), c = d.int(2...8), a = b + c + d.int(4...15)
                return FormulaDraft(prompt: "$\(a) - \(b) + \(c) = \\ ?$", right: "\(a - b + c)", wrong: [
                    FormulaWrong(a - b - c, "", "You added first and then subtracted it all. Adding and subtracting go left to right."),
                    FormulaWrong(a + b + c, "", "You added everything. The \(b) is taken away."),
                    FormulaWrong(a - b, "", "You stopped early. There's still $+\\ \(c)$ to do."),
                ], steps: ["Left to right: $\(a) - \(b) = \(a - b)$.", "$\(a - b) + \(c) = \(a - b + c)$"])
            },
        ])

    private static let units: [(big: String, small: String, by: Int)] = [("m", "cm", 100), ("km", "m", 1000), ("cm", "mm", 10), ("kg", "g", 1000), ("L", "mL", 1000)]

    private static let metric = Formula(
        id: "metric", levels: both, group: .number, name: "Metric units", latex: "1\\text{ m} = 100\\text{ cm}",
        say: "1 cm is 10 mm, 1 m is 100 cm, 1 km is 1,000 m. 1 kg is 1,000 g, and 1 L is 1,000 mL.",
        example: "3 m is $3 \\times 100 = 300$ cm. 4,000 g is $4000 \\div 1000 = 4$ kg.",
        watch: "The test tells you how many inches are in a foot. It doesn't tell you these.",
        recall: ("Which one is right?", [
            FormulaWrong("1 m = 1,000 cm", "Cent- means a hundred, like cents in a dollar. It's kilo- that's a thousand."),
            FormulaWrong("1 km = 100 m", "Kilo- means a thousand."),
            FormulaWrong("1 cm = 100 mm", "Look at a ruler: 10 little millimeters to a centimeter."),
        ]),
        recallRight: "1 m = 100 cm",
        makers: [
            { d in
                let u = d.pick(units), n = d.int(2...9)
                return FormulaDraft(prompt: "How many \(u.small) are in \(n) \(u.big)?", right: "\(n * u.by) \(u.small)", wrong: [10, 100, 1000].map {
                    FormulaWrong(n * $0, " \(u.small)", "That's \($0) to a \(u.big). There are \(u.by) \(u.small) in 1 \(u.big).")
                } + [FormulaWrong(dec(Double(n) / Double(u.by)), " \(u.small)", "You divided. The smaller unit takes more of them, so multiply.")],
                    steps: ["1 \(u.big) is \(u.by) \(u.small).", "$\(n) \\times \(u.by) = \(n * u.by)$ \(u.small)"])
            },
            { d in
                let u = d.pick(units), n = d.int(2...9), small = n * u.by
                return FormulaDraft(prompt: "How many \(u.big) are the same as \(small) \(u.small)?", right: "\(n) \(u.big)", wrong: [10, 100, 1000].map {
                    FormulaWrong(dec(Double(small) / Double($0)), " \(u.big)", "You divided by \($0). There are \(u.by) \(u.small) in 1 \(u.big).")
                } + [FormulaWrong(small * u.by, " \(u.big)", "You multiplied. The bigger unit takes fewer of them, so divide.")],
                    steps: ["1 \(u.big) is \(u.by) \(u.small).", "$\(small) \\div \(u.by) = \(n)$ \(u.big)"])
            },
        ])

    private static let facts = Formula(
        id: "percent-facts", levels: both, group: .number, name: "Fractions as percents", latex: "\\frac{1}{4} = 0.25 = 25\\%",
        say: "Halves are 50%, quarters 25%, fifths 20%, tenths 10%, eighths 12.5%. A third is about 33%.",
        example: "$\\frac{3}{5}$ is three 20%s: 60%, or 0.6.",
        watch: "Percent means out of 100. To make it a decimal, move the point two places left.",
        recall: ("Which one is right?", [
            FormulaWrong("$\\frac{1}{4} = 0.4 = 40\\%$", "The 4 in $\\frac{1}{4}$ isn't a decimal. Split 1 into four: four quarters in a dollar, 25 cents each."),
            FormulaWrong("$\\frac{1}{4} = 0.14 = 14\\%$", "You can't push the top and bottom together. Divide: $1 \\div 4$."),
            FormulaWrong("$\\frac{1}{4} = 0.25 = 2.5\\%$", "The decimal is right. For the percent, move the point two places."),
        ]),
        makers: [
            { d in
                let (n, b) = d.pick([(1, 2), (1, 4), (3, 4), (1, 5), (2, 5), (3, 5), (4, 5), (3, 10), (7, 10), (9, 10)]), p = 100 * n / b
                return FormulaDraft(prompt: "Write \(frac(n, b)) as a percent.", right: "\(p)%", wrong: [
                    FormulaWrong("\(n)\(b)%", "You pushed the top and bottom together. One part is $100 \\div \(b)$."),
                    FormulaWrong(b, "%", "That's just the bottom number. One part is $100 \\div \(b)$."),
                    FormulaWrong(100 - p, "%", "That's what's left over, the other part of the whole."),
                    FormulaWrong(dec(Double(p) / 10), "%", "The point is in the wrong place. Percent is out of 100."),
                ], steps: ["One part is $100 \\div \(b) = \(100 / b)$ percent.", "$\(n) \\times \(100 / b) = \(p)$ percent"])
            },
            { d in
                let p = d.pick([5, 8, 15, 20, 35, 40, 60, 75, 90])
                return FormulaDraft(prompt: "Write \(p)% as a decimal.", right: dec(Double(p) / 100), wrong: [
                    FormulaWrong(dec(Double(p) / 10), "", "You moved the point one place. It's two, because percent is out of 100."),
                    FormulaWrong(dec(Double(p) / 1000), "", "You moved the point three places. It's two."),
                    FormulaWrong(p, "", "That's \(p) wholes. A percent is out of 100."),
                ], steps: ["Percent means out of 100.", "$\(p) \\div 100 = \(dec(Double(p) / 100))$"])
            },
        ])

    private static let divisibility = Formula(
        id: "divisibility", levels: [.lower], group: .number, name: "What divides evenly", latex: "3 \\text{ and } 9: \\text{ add the digits}",
        say: "By 2 if it ends in an even digit, by 5 if it ends in 0 or 5, by 10 if it ends in 0. By 3 if its digits add up to a multiple of 3, by 9 if they add up to a multiple of 9.",
        example: "471: $4 + 7 + 1 = 12$, a multiple of 3, so 3 goes in evenly.",
        watch: "Ending in 3 doesn't mean 3 goes in: 13 doesn't work.",
        recall: ("How can you tell whether 3 divides a number evenly?", [
            FormulaWrong("It ends in 3", "13 ends in 3 and it doesn't work, but 12 does."),
            FormulaWrong("It's an odd number", "7 is odd and doesn't work. 6 is even and does."),
            FormulaWrong("It ends in 3, 6 or 9", "16 ends in 6 and doesn't work. The last digit isn't enough; add up all of them."),
        ]),
        recallRight: "Its digits add up to a multiple of 3",
        makers: [
            { d in
                let by = d.pick([3, 9]), right = by * d.int((120 / by)...(900 / by))
                func digits(_ n: Int) -> [Int] { String(n).compactMap(\.wholeNumberValue) }
                let others = (0..<8).map { _ in d.int(110...980) }.filter { $0 % by != 0 }
                return FormulaDraft(prompt: "Which number can be divided evenly by \(by)?", right: "\(right)", wrong: others.map { n in
                    FormulaWrong(n, "", "Add the digits: $\(digits(n).map(String.init).joined(separator: " + ")) = \(digits(n).reduce(0, +))$. That isn't a multiple of \(by).")
                }, steps: ["$\(digits(right).map(String.init).joined(separator: " + ")) = \(digits(right).reduce(0, +))$, a multiple of \(by).", "$\(right) \\div \(by) = \(right / by)$"])
            },
        ])

    private static let squares = Formula(
        id: "squares", levels: [.middle], group: .number, name: "Perfect squares", latex: "12^2 = 144 \\quad \\sqrt{144} = 12",
        say: "4, 9, 16, 25, 36, 49, 64, 81, 100, 121, 144, 169, 196, 225: the squares of 2 to 15.",
        example: "$\\sqrt{50}$ is a bit more than 7, because $7^2 = 49$.",
        watch: "A square root isn't half: $\\sqrt{16}$ is 4, not 8.",
        recall: ("Which one is right?", [
            FormulaWrong("$\\sqrt{144} = 72$", "That's half of 144. The root is what times itself makes 144."),
            FormulaWrong("$12^2 = 24$", "That's $12 \\times 2$. Squared is $12 \\times 12$."),
            FormulaWrong("$\\sqrt{144} = 14$", "$14 \\times 14 = 196$, which is too big."),
        ]),
        recallRight: "$\\sqrt{144} = 12$",
        makers: [
            { d in
                let n = d.int(6...15)
                return FormulaDraft(prompt: "$\\sqrt{\(n * n)} = \\ ?$", right: "\(n)", wrong: [
                    FormulaWrong(n + 1, "", "$\(n + 1) \\times \(n + 1) = \((n + 1) * (n + 1))$, which is too big."),
                    FormulaWrong(n - 1, "", "$\(n - 1) \\times \(n - 1) = \((n - 1) * (n - 1))$, which is too small."),
                    FormulaWrong(dec(Double(n * n) / 2), "", "That's half of \(n * n). You want the number that times itself makes \(n * n)."),
                ], steps: ["What times itself is \(n * n)?", "$\(n) \\times \(n) = \(n * n)$"])
            },
            { d in
                let n = d.int(4...13), between = d.int((n * n + 2)...((n + 1) * (n + 1) - 2))
                return FormulaDraft(prompt: "$\\sqrt{\(between)}$ is between which two whole numbers?", right: "\(n) and \(n + 1)", wrong: [
                    FormulaWrong("\(n + 1) and \(n + 2)", "$\(n + 1)^2 = \((n + 1) * (n + 1))$, which is already more than \(between)."),
                    FormulaWrong("\(n - 1) and \(n)", "$\(n)^2 = \(n * n)$, which is still less than \(between)."),
                    FormulaWrong("\(between / 2) and \(between / 2 + 1)", "That's about half of \(between). Think of the squares on either side of it."),
                ], steps: ["$\(n)^2 = \(n * n)$ and $\(n + 1)^2 = \((n + 1) * (n + 1))$.", "\(between) is between them, so its root is between \(n) and \(n + 1)."])
            },
        ])

    private static let powerTimes = Formula(
        id: "power-times", levels: [.middle], group: .number, name: "Multiplying powers", latex: "x^a \\times x^b = x^{a+b}",
        say: "Same base, multiplied: add the exponents.",
        example: "$3^4 \\times 3^2 = 3^6$",
        watch: "Leave the base alone. And it only works when the bases match.",
        recall: ("Which one equals $x^a \\times x^b$?", [
            FormulaWrong("$x^{ab}$", "Write out $x^2 \\times x^3$: that's 5 of them multiplied, not 6."),
            FormulaWrong("$(2x)^{a+b}$", "The exponents add, but the base stays as it is."),
            FormulaWrong("$x^{a-b}$", "Taking away is for dividing."),
        ]),
        recallRight: "$x^{a+b}$",
        makers: [
            { d in
                let x = d.int(2...9), a = d.int(2...7), b = d.int(2...6)
                return FormulaDraft(prompt: "Which one equals $\(x)^{\(a)} \\times \(x)^{\(b)}$?", right: "$\(x)^{\(a + b)}$", wrong: [
                    FormulaWrong("$\(x)^{\(a * b)}$", "You multiplied the exponents. That's for a power of a power. Here, add them."),
                    FormulaWrong("$\(x * x)^{\(a + b)}$", "You multiplied the bases too. The base stays \(x)."),
                    FormulaWrong("$\(x * x)^{\(a * b)}$", "The base stays \(x), and the exponents add."),
                ], steps: ["Same base, so add the exponents: $\(a) + \(b) = \(a + b)$.", "$\(x)^{\(a)} \\times \(x)^{\(b)} = \(x)^{\(a + b)}$"])
            },
        ])

    private static let powerDivide = Formula(
        id: "power-divide", levels: [.middle], group: .number, name: "Dividing powers", latex: "\\frac{x^a}{x^b} = x^{a-b}",
        say: "Same base, divided: subtract the exponents.",
        example: "$\\frac{5^7}{5^3} = 5^4$",
        watch: "Top exponent minus bottom exponent, in that order.",
        recall: ("Which one equals $\\frac{x^a}{x^b}$?", [
            FormulaWrong("$x^{a \\div b}$", "Write out $x^6$ over $x^2$: two cancel and 4 are left, not 3."),
            FormulaWrong("$x^{a+b}$", "Adding is for multiplying."),
            FormulaWrong("$1^{a-b}$", "The base doesn't cancel to 1. Some of the $x$'s are left."),
        ]),
        recallRight: "$x^{a-b}$",
        makers: [
            { d in
                let x = d.int(2...9), b = d.int(2...4), a = b * d.int(2...4)
                return FormulaDraft(prompt: "Which one equals $\\frac{\(x)^{\(a)}}{\(x)^{\(b)}}$?", right: "$\(x)^{\(a - b)}$", wrong: [
                    FormulaWrong("$\(x)^{\(a / b)}$", "You divided the exponents. Subtract them."),
                    FormulaWrong("$\(x)^{\(a + b)}$", "You added the exponents. That's for multiplying."),
                    FormulaWrong("$1^{\(a - b)}$", "The base stays \(x); it doesn't turn into 1."),
                ], steps: ["Same base, so subtract the exponents: $\(a) - \(b) = \(a - b)$.", "That leaves $\(x)^{\(a - b)}$."])
            },
        ])

    private static let powerPower = Formula(
        id: "power-power", levels: [.middle], group: .number, name: "A power of a power", latex: "(x^a)^b = x^{ab}",
        say: "An exponent on an exponent: multiply them.",
        example: "$(2^3)^4 = 2^{12}$",
        watch: "Everything inside the parentheses gets the exponent: $(3x)^2 = 9x^2$.",
        recall: ("Which one equals $(x^a)^b$?", [
            FormulaWrong("$x^{a+b}$", "$(x^2)^3$ is $x^2 \\times x^2 \\times x^2$, which is $x^6$, not $x^5$."),
            FormulaWrong("$b x^a$", "The $b$ says how many times to multiply it by itself, not how many to add up."),
            FormulaWrong("$x^{a-b}$", "Taking away is for dividing."),
        ]),
        recallRight: "$x^{ab}$",
        makers: [
            { d in
                let a = d.int(2...6), b = d.int(2...5)
                return FormulaDraft(prompt: "Which one equals $(x^{\(a)})^{\(b)}$?", right: "$x^{\(a * b)}$", wrong: [
                    FormulaWrong("$x^{\(a + b)}$", "You added the exponents. That's for $x^{\(a)} \\times x^{\(b)}$. Here, multiply."),
                    FormulaWrong("$\(b)x^{\(a)}$", "That's \(b) of them added up. The \(b) means multiplied by itself."),
                    FormulaWrong("$x^{\(a)\(b)}$", "You put the digits side by side. Multiply them."),
                ], steps: ["Multiply the exponents: $\(a) \\times \(b) = \(a * b)$.", "$(x^{\(a)})^{\(b)} = x^{\(a * b)}$"])
            },
            { d in
                let c = d.int(2...5), a = d.int(2...5)
                return FormulaDraft(prompt: "Which one equals $(\(c)x^{\(a)})^2$?", right: "$\(c * c)x^{\(2 * a)}$", wrong: [
                    FormulaWrong("$\(c)x^{\(2 * a)}$", "The \(c) is inside the parentheses, so it gets squared too."),
                    FormulaWrong("$\(2 * c)x^{\(2 * a)}$", "You doubled the \(c). Square it."),
                    FormulaWrong("$\(c * c)x^{\(a + 2)}$", "You added 2 to the exponent. Multiply by 2."),
                ], steps: ["Square the number: $\(c)^2 = \(c * c)$.", "Multiply the exponents: $\(a) \\times 2 = \(2 * a)$."])
            },
        ])

    private static let powerNegative = Formula(
        id: "power-negative", levels: [.middle], group: .number, name: "Zero and negative exponents", latex: "x^0 = 1 \\quad x^{-a} = \\frac{1}{x^a}",
        say: "Anything but zero to the zero is 1. A negative exponent means one over it.",
        example: "$7^0 = 1$ and $2^{-3} = \\frac{1}{8}$.",
        watch: "A negative exponent makes a fraction, not a negative number.",
        recall: ("Which pair is right?", [
            FormulaWrong("$x^0 = 0 \\quad x^{-a} = -x^a$", "Powers of 2 going down are 8, 4, 2, 1, one half: they halve each time and never go below zero."),
            FormulaWrong("$x^0 = x \\quad x^{-a} = \\frac{1}{x^a}$", "The second is right, but $x$ on its own is $x^1$. One step lower is 1."),
            FormulaWrong("$x^0 = 1 \\quad x^{-a} = -x^a$", "The first is right, but a minus in the exponent means one over, not less than zero."),
        ]),
        makers: [
            { d in
                let x = d.int(2...5), a = d.int(2...3), v = a == 2 ? x * x : x * x * x
                return FormulaDraft(prompt: "$\(x)^{-\(a)} = \\ ?$", right: frac(1, v), wrong: [
                    FormulaWrong("$-\(v)$", "The minus doesn't make it less than zero. It means one over."),
                    FormulaWrong("$-\(x * a)$", "That's $\(x) \\times -\(a)$. An exponent isn't times."),
                    FormulaWrong(frac(1, x * a), "One over is right, but $\(x)^\(a)$ is \(v), not \(x * a)."),
                    FormulaWrong("$\(v)$", "That's $\(x)^\(a)$ without the minus. The minus puts it under 1."),
                ], steps: ["$\(x)^{-\(a)}$ is one over $\(x)^\(a)$.", "$\(x)^\(a) = \(v)$, so it's $\\frac{1}{\(v)}$."])
            },
            { d in
                let x = d.int(3...99)
                return FormulaDraft(prompt: "$\(x)^0 = \\ ?$", right: "1", wrong: [
                    FormulaWrong(0, "", "Zero as an exponent doesn't make it zero. Each step down divides by \(x), and $\(x) \\div \(x) = 1$."),
                    FormulaWrong(x, "", "That's $\(x)^1$. One step lower, divide by \(x)."),
                    FormulaWrong(frac(1, x), "That's $\(x)^{-1}$, one step too far down."),
                ], steps: ["$\(x)^1 = \(x)$. One step down divides by \(x).", "$\(x) \\div \(x) = 1$"])
            },
        ])

    // MARK: Percents and rates

    static let percent: [Formula] = [percentOf, percentChange, interest, rate, averageSpeed, proportion]

    private static let percentOf = Formula(
        id: "percent-of", levels: both, group: .percent, name: "Percent of a number", latex: "\\text{part} = \\frac{\\text{percent}}{100} \\times \\text{whole}",
        say: "Turn the percent into a decimal or a fraction, and multiply.",
        example: "30% of 80: $0.30 \\times 80 = 24$.",
        watch: "Find 10% first by moving the point one place, then build from there.",
        recall: ("Which one finds a percent of a number?", [
            FormulaWrong("$\\text{percent} \\times \\text{whole}$", "You have to divide by 100 somewhere: percent means out of 100."),
            FormulaWrong("$\\frac{100}{\\text{percent}} \\times \\text{whole}$", "That's upside down. 25% is 25 over 100."),
            FormulaWrong("$\\text{whole} - \\text{percent}$", "A percent isn't a number to take away. It's a share of the whole."),
        ]),
        recallRight: "$\\frac{\\text{percent}}{100} \\times \\text{whole}$",
        makers: [
            { d in
                let p = d.pick([5, 10, 15, 20, 25, 30, 40, 60, 75]), whole = 20 * d.int(2...12), part = p * whole / 100
                return FormulaDraft(prompt: "What is \(p)% of \(whole)?", right: "\(part)", wrong: [
                    FormulaWrong(whole - part, "", "That's what's left after you take \(p)% off."),
                    FormulaWrong(part * 10, "", "The point slipped one place. Check it: 10% of \(whole) is \(whole / 10)."),
                    FormulaWrong(p, "", "That's the percent itself. \(p)% is only \(p) when the whole is 100."),
                    FormulaWrong(part * 2, "", "That's twice too much. Check it: 10% of \(whole) is \(whole / 10)."),
                ], steps: ["10% of \(whole) is \(whole / 10).", "$\\frac{\(p)}{100} \\times \(whole) = \(part)$"])
            },
            { d in
                let p = d.pick([10, 20, 25, 30, 40, 60, 75, 80]), whole = 20 * d.int(1...8), part = p * whole / 100
                return FormulaDraft(prompt: "\(part) is what percent of \(whole)?", right: "\(p)%", wrong: [
                    FormulaWrong(100 - p, "%", "That's the rest of it, the part that isn't \(part)."),
                    FormulaWrong(part, "%", "That's the part, not its share. Put it over \(whole)."),
                    FormulaWrong(whole - part, "%", "You subtracted. Divide the part by the whole."),
                    FormulaWrong(dec(Double(p) / 10), "%", "The point slipped. 10% of \(whole) is \(whole / 10)."),
                ], steps: ["Part over whole: $\\frac{\(part)}{\(whole)}$.", "$\(part) \\div \(whole) = \(dec(Double(p) / 100))$, which is \(p)%."])
            },
        ])

    private static let percentChange = Formula(
        id: "percent-change", levels: [.middle], group: .percent, name: "Percent change", latex: "\\frac{\\text{new} - \\text{old}}{\\text{old}} \\times 100",
        say: "How much it changed, divided by what it was to begin with.",
        example: "From 40 to 50: up 10, and $10 \\div 40 = 25$%.",
        watch: "Always divide by the old number. Up 20% and then down 20% doesn't get you back.",
        recall: ("Which one gives the percent change?", [
            FormulaWrong("$\\frac{\\text{new} - \\text{old}}{\\text{new}} \\times 100$", "Compare the change with where it started, so the old number goes underneath."),
            FormulaWrong("$\\text{new} - \\text{old}$", "That's how much it changed, but not as a percent of anything."),
            FormulaWrong("$\\frac{\\text{new}}{\\text{old}} \\times 100$", "That gives the new one as a percent of the old. Take the old away first."),
        ]),
        makers: [
            { d in
                let old = d.pick([20, 40, 60, 80, 120, 160, 200]), p = d.pick([5, 10, 15, 20, 25, 30, 40, 50]), up = d.int(0...1) == 0
                let by = old * p / 100, new = up ? old + by : old - by
                return FormulaDraft(prompt: "A price goes from \\$\(old) to \\$\(new). What is the percent \(up ? "increase" : "decrease")?", right: "\(p)%", wrong: [
                    FormulaWrong(by, "%", "It changed by \(by) dollars. As a percent, that's \(by) out of \(old)."),
                    FormulaWrong(up ? 100 + p : 100 - p, "%", "That's the new price as a percent of the old one. How far is it from 100?"),
                    FormulaWrong(Int((Double(by) / Double(new) * 100).rounded()), "%", "You divided by the new price. Divide by the old one."),
                    FormulaWrong(2 * p, "%", "Check it: \(2 * p)% of \(old) is \(2 * by), but it changed by \(by)."),
                ], steps: ["It changed by \(by).", "$\\frac{\(by)}{\(old)} \\times 100 = \(p)$ percent"])
            },
        ])

    private static let interest = Formula(
        id: "interest", levels: [.middle], group: .percent, name: "Simple interest", latex: "I = p \\times r \\times t",
        say: "Money put in, times the rate as a decimal, times the years.",
        example: "\\$200 at 5% for 3 years: $200 \\times 0.05 \\times 3 = 30$ dollars.",
        watch: "That's only the interest. If they ask how much is in the account, add what was put in.",
        recall: ("Which one gives simple interest?", [
            FormulaWrong("$I = p + r + t$", "Dollars, percents and years can't be added. Take the percent once for each year."),
            FormulaWrong("$I = p \\times r$", "That's one year's interest. Multiply by the years."),
            FormulaWrong("$I = \\frac{p \\times r}{t}$", "More years means more interest, so multiply by time."),
        ]),
        makers: [
            { d in
                let p = 100 * d.int(2...9), r = d.int(2...8), t = d.int(2...5), i = p * r * t / 100
                return FormulaDraft(prompt: "\\$\(p) earns \(r)% simple interest a year. How much interest does it earn in \(t) years?", right: "\\$\(i)", wrong: [
                    FormulaWrong("\\$\(p + i)", "That's everything in the account. The question asks only for the interest."),
                    FormulaWrong("\\$\(i / t)", "That's one year. It earns that \(t) times."),
                    FormulaWrong("\\$\(r * t)", "You multiplied the rate by the years, but the percent is of \\$\(p)."),
                ], steps: ["One year: $\(p) \\times \(dec(Double(r) / 100)) = \(i / t)$ dollars.", "\(t) years: $\(i / t) \\times \(t) = \(i)$ dollars"])
            },
        ])

    private static let rate = Formula(
        id: "rate", levels: both, group: .percent, name: "Distance, rate and time", latex: "d = r \\times t",
        say: "Distance is speed times time. So time is distance divided by speed, and speed is distance divided by time.",
        example: "60 miles an hour for 3 hours: $60 \\times 3 = 180$ miles.",
        watch: "The units have to match: miles per hour needs hours, not minutes.",
        recall: ("Which one is right?", [
            FormulaWrong("$d = r + t$", "Going 60 an hour for 3 hours is 60, three times over."),
            FormulaWrong("$d = r \\div t$", "The longer you go, the farther you get, so multiply by time."),
            FormulaWrong("$t = d \\times r$", "Going faster takes less time, so divide the distance by the speed."),
        ]),
        makers: [
            { d in
                let r = 5 * d.int(4...13), t = d.int(2...6)
                return FormulaDraft(prompt: "A train goes \(r) miles an hour for \(t) hours. How far does it go?", right: "\(r * t) miles", wrong: [
                    FormulaWrong(r + t, " miles", "You added. It goes \(r) miles every hour, for \(t) hours: multiply."),
                    FormulaWrong(r * (t - 1), " miles", "That's only \(t - 1) \(t == 2 ? "hour" : "hours")."),
                    FormulaWrong(dec((Double(r) / Double(t) * 10).rounded() / 10), " miles", "You divided. More hours means farther, so multiply."),
                ], steps: ["$d = r \\times t$", "$\(r) \\times \(t) = \(r * t)$ miles"])
            },
            { d in
                let r = 5 * d.int(4...12), t = d.int(2...7), far = r * t
                return FormulaDraft(prompt: "A bus travels \(far) miles at \(r) miles an hour. How long does it take?", right: "\(t) hours", wrong: [
                    FormulaWrong(far - r, " hours", "You subtracted. Ask how many \(r)s fit in \(far)."),
                    FormulaWrong(t + 1, " hours", "Check it: $\(r) \\times \(t + 1) = \(r * (t + 1))$, which is too far."),
                    FormulaWrong(t * 2, " hours", "Check it: $\(r) \\times \(2 * t) = \(r * 2 * t)$, which is too far."),
                ], steps: ["Time is distance divided by speed.", "$\(far) \\div \(r) = \(t)$ hours"])
            },
        ])

    private static let averageSpeed = Formula(
        id: "average-speed", levels: [.middle], group: .percent, name: "Average speed", latex: "\\frac{\\text{total distance}}{\\text{total time}}",
        say: "Add up all the distance, add up all the time, then divide.",
        example: "60 miles in 1 hour, then 60 miles in 2 hours: $120 \\div 3 = 40$ miles an hour.",
        watch: "Don't average the two speeds. The slow part lasts longer, so it counts for more.",
        recall: ("Which one gives the average speed for a whole trip?", [
            FormulaWrong("$\\frac{\\text{speed 1} + \\text{speed 2}}{2}$", "That only works if both parts took the same time."),
            FormulaWrong("$\\text{total distance} \\times \\text{total time}$", "Miles per hour is miles divided by hours."),
            FormulaWrong("$\\frac{\\text{total time}}{\\text{total distance}}$", "That's upside down: hours per mile."),
        ]),
        makers: [
            { d in
                let t1 = d.int(1...3), t2 = t1 + d.int(1...3), avg = 5 * d.int(7...11), k = d.int(1...2) * 5
                // Faster for the short part, slower for the long one, so that it comes out whole.
                let s1 = avg + k * t2, s2 = avg - k * t1, d1 = s1 * t1, d2 = s2 * t2
                return FormulaDraft(prompt: "A car goes \(d1) miles in \(t1) \(t1 == 1 ? "hour" : "hours"), then \(d2) miles in \(t2) hours. What is its average speed for the whole trip?",
                    right: "\(avg) mph", wrong: [
                        FormulaWrong(dec(Double(s1 + s2) / 2), " mph", "You averaged the two speeds. Divide all the miles by all the hours."),
                        FormulaWrong(s1, " mph", "That's the speed of the first part only."),
                        FormulaWrong(s2, " mph", "That's the speed of the second part only."),
                    ], steps: ["All the miles: $\(d1) + \(d2) = \(d1 + d2)$. All the hours: $\(t1) + \(t2) = \(t1 + t2)$.", "$\(d1 + d2) \\div \(t1 + t2) = \(avg)$ mph"])
            },
        ])

    private static let proportion = Formula(
        id: "proportion", levels: [.middle], group: .percent, name: "Proportions", latex: "\\frac{a}{b} = \\frac{c}{d} \\ \\to\\ ad = bc",
        say: "When two fractions are equal, multiplying across the corners gives the same number both ways.",
        example: "$\\frac{3}{4} = \\frac{x}{20}$: $4x = 60$, so $x = 15$.",
        watch: "Keep the same things on top on both sides: miles over inches, miles over inches.",
        recall: ("If $\\frac{a}{b} = \\frac{c}{d}$, which one is true?", [
            FormulaWrong("$ab = cd$", "Multiply across the corners, top of one by the bottom of the other."),
            FormulaWrong("$ac = bd$", "That multiplies top by top. Go corner to corner."),
            FormulaWrong("$a + d = b + c$", "Equal fractions grow by multiplying, not by adding."),
        ]),
        recallRight: "$ad = bc$",
        makers: [
            { d in
                let a = d.int(2...7), b = a + d.int(1...5), k = d.int(3...7)
                return FormulaDraft(prompt: "$\\frac{\(a)}{\(b)} = \\frac{x}{\(b * k)}$. What is $x$?", right: "\(a * k)", wrong: [
                    FormulaWrong(a + b * k - b, "", "You added the same amount to the top and bottom. They have to be multiplied by the same number."),
                    FormulaWrong(k, "", "That's what the bottom was multiplied by. Do the same to the top."),
                    FormulaWrong(b * k, "", "That's the bottom number. $x$ is the top."),
                    FormulaWrong(a * (k + 1), "", "Check the bottom: $\(b) \\times \(k) = \(b * k)$, so it's times \(k)."),
                ], steps: ["Across the corners: $\(b)x = \(a) \\times \(b * k) = \(a * b * k)$.", "$x = \(a * b * k) \\div \(b) = \(a * k)$"])
            },
            { d in
                let u = d.int(2...5), each = 5 * d.int(2...9), n = u + d.int(2...6)
                return FormulaDraft(prompt: "On a map, \(u) cm stands for \(u * each) km. How far apart are two towns that are \(n) cm apart on the map?", right: "\(n * each) km", wrong: [
                    FormulaWrong(u * each + n - u, " km", "You added the extra centimeters. Each one stands for \(each) km."),
                    FormulaWrong(n * u * each, " km", "You multiplied by the whole \(u * each). That's for \(u) cm, not 1."),
                    FormulaWrong(each, " km", "That's what 1 cm stands for. There are \(n)."),
                ], steps: ["1 cm stands for $\(u * each) \\div \(u) = \(each)$ km.", "$\(n) \\times \(each) = \(n * each)$ km"])
            },
        ])

    // MARK: Algebra and patterns

    static let algebra: [Formula] = [pattern, distribute, slope, line, parallel, squareOfSum]

    private static let pattern = Formula(
        id: "pattern", levels: both, group: .algebra, name: "The nth number in a pattern", latex: "\\text{first} + (n - 1) \\times \\text{step}",
        say: "Start at the first number and take one fewer step than the place you want.",
        example: "4, 7, 10, ...: the 20th is $4 + 19 \\times 3 = 61$.",
        watch: "Getting to the 20th number takes 19 steps, not 20.",
        recall: ("A pattern goes up by the same step each time. Which one gives the $n$th number?", [
            FormulaWrong("$\\text{first} + n \\times \\text{step}$", "That's one step too many. The first number takes no steps at all."),
            FormulaWrong("$n \\times \\text{step}$", "That forgets where it starts."),
            FormulaWrong("$\\text{first} \\times n$", "Each number adds the step. It doesn't multiply the first."),
        ]),
        makers: [
            { d in
                let a = d.int(2...12), step = d.int(3...8), n = d.pick([10, 12, 15, 20, 21, 25]), v = a + (n - 1) * step
                return FormulaDraft(prompt: "\(list([a, a + step, a + 2 * step, a + 3 * step])), ... What is the \(nth(n)) number?", right: "\(v)", wrong: [
                    FormulaWrong(v + step, "", "That's one step too many. The \(nth(n)) number is \(n - 1) steps from the first."),
                    FormulaWrong(n * step, "", "You multiplied by the step but forgot it starts at \(a)."),
                    FormulaWrong(v - step, "", "That's one step short."),
                ], steps: ["It goes up by \(step). The \(nth(n)) is \(n - 1) steps from the first.", "$\(a) + \(n - 1) \\times \(step) = \(v)$"])
            },
        ])

    private static let distribute = Formula(
        id: "distribute", levels: both, group: .algebra, name: "Distributive property", latex: "a(b + c) = ab + ac",
        say: "The number outside multiplies everything inside.",
        example: "$6 \\times 14 = 6 \\times 10 + 6 \\times 4 = 84$",
        watch: "Don't stop after the first one inside.",
        recall: ("Which one equals $a(b + c)$?", [
            FormulaWrong("$ab + c$", "The $a$ multiplies the $c$ too, not just the first one."),
            FormulaWrong("$abc$", "$b$ and $c$ are added, not multiplied."),
            FormulaWrong("$a + b + c$", "The $a$ is outside the parentheses, so it's times."),
        ]),
        recallRight: "$ab + ac$",
        makers: [
            { d in
                let a = d.int(3...9), tens = 10 * d.int(2...6), ones = d.int(2...9)
                return FormulaDraft(prompt: "Which one equals $\(a) \\times \(tens + ones)$?", right: "$\(a) \\times \(tens) + \(a) \\times \(ones)$", wrong: [
                    FormulaWrong("$\(a) \\times \(tens) + \(ones)$", "The \(ones) has to be multiplied by \(a) too."),
                    FormulaWrong("$\(a) \\times \(tens) \\times \(ones)$", "\(tens + ones) is \(tens) plus \(ones), not times."),
                    FormulaWrong("$\(a) + \(tens) \\times \(ones)$", "It's \(a) times both parts, added up."),
                ], steps: ["\(tens + ones) is \(tens) and \(ones) more.", "$\(a) \\times \(tens) + \(a) \\times \(ones) = \(a * tens) + \(a * ones) = \(a * (tens + ones))$"])
            },
            { d in
                let two = d.some(2, of: 2...9), a = two[0], b = two[1]
                return FormulaDraft(prompt: "Which one equals $\(a)(x + \(b))$?", right: "$\(a)x + \(a * b)$", wrong: [
                    FormulaWrong("$\(a)x + \(b)$", "The \(a) multiplies the \(b) too."),
                    FormulaWrong("$x + \(a * b)$", "The \(a) multiplies the $x$ too."),
                    FormulaWrong("$\(a)x + \(a + b)$", "You added \(a) and \(b). Multiply them."),
                    FormulaWrong("$\(a * b)x$", "$x$ and \(b) are added, so they stay two separate parts."),
                ], steps: ["$\(a) \\times x = \(a)x$ and $\(a) \\times \(b) = \(a * b)$.", "$\(a)x + \(a * b)$"])
            },
        ])

    private static let slope = Formula(
        id: "slope", levels: [.middle], group: .algebra, name: "Slope between two points", latex: "m = \\frac{y_2 - y_1}{x_2 - x_1}",
        say: "Rise over run: how far up, divided by how far across.",
        example: "$(0, 1)$ to $(4, 3)$: up 2, across 4, so the slope is $\\frac{1}{2}$.",
        watch: "The y's go on top. Start from the same point both times.",
        figure: FormulaFigure.slope(),
        recall: ("Which one gives the slope of a line through two points?", [
            FormulaWrong("$\\frac{x_2 - x_1}{y_2 - y_1}$", "That's upside down. Rise is the y's, and it goes on top."),
            FormulaWrong("$\\frac{y_2 + y_1}{x_2 + x_1}$", "You want how far it went, so subtract."),
            FormulaWrong("$\\frac{y_2 - y_1}{x_1 - x_2}$", "The bottom goes the other way from the top, so the sign comes out wrong."),
        ]),
        recallRight: "$\\frac{y_2 - y_1}{x_2 - x_1}$",
        makers: [
            { d in
                let x = d.int(-3...4), y = d.int(-4...4), run = d.int(1...4), rise = d.pick([-6, -5, -4, -3, -2, 2, 3, 4, 5, 6, 8])
                return FormulaDraft(prompt: "What is the slope of the line through $(\(x), \(y))$ and $(\(x + run), \(y + rise))$?", right: frac(rise, run), wrong: [
                    FormulaWrong(frac(run, rise), "That's upside down: run over rise. The y's go on top."),
                    FormulaWrong(frac(-rise, run), "The sign is off. From left to right this line goes \(rise > 0 ? "up" : "down")."),
                    FormulaWrong(frac(rise + run, 1), "You added the rise and the run. Divide them."),
                    FormulaWrong("$\(rise)$", "That's just the rise. Divide by the run, \(run)."),
                ], steps: ["Rise: from \(y) to \(y + rise) is \(rise). Run: from \(x) to \(x + run) is \(run).", "Rise over run is \(frac(rise, run))."])
            },
        ])

    private static let line = Formula(
        id: "line", levels: [.middle], group: .algebra, name: "Equation of a line", latex: "y = mx + b",
        say: "$m$ is the slope, and $b$ is where the line crosses the y-axis.",
        example: "$y = 3x - 5$ has slope 3 and crosses the y-axis at $-5$.",
        watch: "Get $y$ alone first. In $2y = 6x + 8$, the slope is 3, not 6.",
        recall: ("In $y = mx + b$, what are $m$ and $b$?", [
            FormulaWrong("$m$ is the y-intercept, $b$ is the slope", "Those are swapped. The slope is the one that multiplies $x$."),
            FormulaWrong("$m$ is the slope, $b$ is the x-intercept", "When $x$ is 0, $y$ is $b$. That's on the y-axis."),
            FormulaWrong("$m$ and $b$ are a point on the line", "A point would be an $x$ and a $y$. These say how steep it is and where it starts."),
        ]),
        recallRight: "$m$ is the slope, $b$ is the y-intercept",
        makers: [
            { d in
                let k = d.int(2...5), m = d.pick([-4, -3, -2, 2, 3, 4, 5]), b = d.pick([-6, -5, -3, -2, 1, 3, 4, 6])
                return FormulaDraft(prompt: "What is the slope of the line $\(k)y = \(k * m)x \(signed(k * b))$?", right: "$\(m)$", wrong: [
                    FormulaWrong("$\(k * m)$", "Get $y$ alone first: divide everything by \(k)."),
                    FormulaWrong("$\(b)$", "That's $b$, where it crosses the y-axis. The slope multiplies $x$."),
                    FormulaWrong("$\(k * b)$", "That number stands alone. The slope is the one that multiplies $x$, once $y$ is by itself."),
                    FormulaWrong("$\(k)$", "That's what multiplies $y$. Divide by it to get $y$ alone."),
                ], steps: ["Divide by \(k): $y = \(m)x \(signed(b))$.", "The number with $x$ is the slope: $\(m)$."])
            },
            { d in
                let m = d.pick([-5, -4, -3, -2, 2, 3, 4, 5]), b = d.pick([-7, -6, -4, -2, 2, 4, 6, 7])
                return FormulaDraft(prompt: "Where does the line $y = \(m)x \(signed(b))$ cross the y-axis?", right: "$(0, \(b))$", wrong: [
                    FormulaWrong("$(0, \(m))$", "That's the slope. It crosses at the number that stands alone."),
                    FormulaWrong("$(\(b), 0)$", "That's on the x-axis. On the y-axis, $x$ is 0."),
                    FormulaWrong("$(0, \(-b))$", "The sign goes with the number."),
                ], steps: ["On the y-axis, $x = 0$.", "$y = \(m) \\times 0 \(signed(b)) = \(b)$"])
            },
        ])

    private static let parallel = Formula(
        id: "parallel", levels: [.middle], group: .algebra, name: "Parallel and perpendicular", latex: "m \\parallel m \\quad m \\perp -\\frac{1}{m}",
        say: "Parallel lines have the same slope. For perpendicular lines, flip the slope and change its sign.",
        example: "Slope 2: a parallel line is 2 as well, and a perpendicular one is $-\\frac{1}{2}$.",
        watch: "Do both: flip it and change the sign.",
        recall: ("Lines at right angles to each other have slopes that are what?", [
            FormulaWrong("The same", "That's parallel. The same steepness never meets."),
            FormulaWrong("The same but with opposite signs", "Changing the sign is half of it. Flip the fraction too."),
            FormulaWrong("Flipped upside down", "Flipping is half of it. Change the sign too."),
        ]),
        recallRight: "Flipped, with the opposite sign",
        makers: [
            { d in
                let p = d.pick([-5, -4, -3, -2, 2, 3, 4, 5]), q = d.pick([1, 1, 3, 5, 7]), b = d.int(1...8)
                let m = frac(p, q), up = d.int(0...2) > 0
                let line = "The line $y = \(m.replacingOccurrences(of: "$", with: ""))x + \(b)$ is drawn."
                if up {
                    return FormulaDraft(prompt: "\(line) What is the slope of a line perpendicular to it?", right: frac(-q, p), wrong: [
                        FormulaWrong(frac(q, p), "You flipped it. Change the sign too."),
                        FormulaWrong(frac(-p, q), "You changed the sign. Flip it too."),
                        FormulaWrong(m, "That's parallel. Perpendicular means flip it and change the sign."),
                    ], steps: ["The slope is \(m).", "Flip it and change the sign: \(frac(-q, p))."])
                }
                return FormulaDraft(prompt: "\(line) What is the slope of a line parallel to it?", right: m, wrong: [
                    FormulaWrong(frac(-q, p), "That's perpendicular. Parallel lines are just as steep, so it's the same slope."),
                    FormulaWrong(frac(-p, q), "That slants the other way. Parallel is the same slope."),
                    FormulaWrong(frac(q, p), "No need to flip it. Parallel is the same slope."),
                ], steps: ["Parallel lines have the same slope.", "The slope is \(m)."])
            },
        ])

    private static let squareOfSum = Formula(
        id: "square-of-sum", levels: [.middle], group: .algebra, name: "Square of a sum", latex: "(a + b)^2 = a^2 + 2ab + b^2",
        say: "Square the first, square the second, and add twice the two multiplied.",
        example: "$(x + 3)^2 = x^2 + 6x + 9$",
        watch: "$(a + b)^2$ isn't $a^2 + b^2$. The test loves this one.",
        recall: ("Which one equals $(a + b)^2$?", [
            FormulaWrong("$a^2 + b^2$", "Try 1 and 2: $(1 + 2)^2 = 9$, but $1 + 4 = 5$. The middle is missing."),
            FormulaWrong("$a^2 + ab + b^2$", "You get $ab$ twice, once each way around."),
            FormulaWrong("$2a + 2b$", "That's doubling. Squaring is $(a + b)(a + b)$."),
        ]),
        recallRight: "$a^2 + 2ab + b^2$",
        makers: [
            { d in
                let n = d.int(2...9)
                return FormulaDraft(prompt: "Which one equals $(x + \(n))^2$?", right: "$x^2 + \(2 * n)x + \(n * n)$", wrong: [
                    FormulaWrong("$x^2 + \(n * n)$", "The middle is missing. Write it out: $(x + \(n))(x + \(n))$."),
                    FormulaWrong("$x^2 + \(n)x + \(n * n)$", "You get $\(n)x$ twice, once from each side."),
                    FormulaWrong("$x^2 + \(2 * n)x + \(2 * n)$", "The last number is $\(n) \\times \(n)$, not $\(n) \\times 2$."),
                    FormulaWrong("$2x + \(2 * n)$", "That's doubling, not squaring."),
                ], steps: ["$(x + \(n))(x + \(n))$: $x^2$, then $\(n)x$ twice, then $\(n) \\times \(n)$.", "$x^2 + \(2 * n)x + \(n * n)$"])
            },
            { d in
                let a = d.int(2...6), b = d.int((a + 1)...9)
                return FormulaDraft(prompt: "How much bigger is $(\(a) + \(b))^2$ than $\(a)^2 + \(b)^2$?", right: "\(2 * a * b)", wrong: [
                    FormulaWrong(0, "", "They aren't the same. Work both out: \((a + b) * (a + b)) and \(a * a + b * b)."),
                    FormulaWrong(a * b, "", "It's $2ab$. You get $\(a) \\times \(b)$ twice."),
                    FormulaWrong(2 * (a + b), "", "The extra is twice \(a) times \(b), not twice \(a) plus \(b)."),
                ], steps: ["$(\(a) + \(b))^2 = \((a + b) * (a + b))$ and $\(a)^2 + \(b)^2 = \(a * a + b * b)$.", "The difference is $2 \\times \(a) \\times \(b) = \(2 * a * b)$."])
            },
        ])

    // MARK: Data and chance

    static let data: [Formula] = [mean, meanTotal, median, mode, range, quartiles, chance, notChance, bothChance, counting]

    private static let mean = Formula(
        id: "mean", levels: both, group: .data, name: "Mean (average)", latex: "\\text{mean} = \\frac{\\text{sum}}{\\text{how many}}",
        say: "Add them all up, then divide by how many there are.",
        example: "4, 7, 10: $21 \\div 3 = 7$.",
        watch: "A zero counts as one of the numbers.",
        recall: ("How do you find the mean?", [
            FormulaWrong("Put them in order and take the middle one", "That's the median. Median sounds like medium, the one in the middle."),
            FormulaWrong("Take the smallest from the biggest", "That's the range."),
            FormulaWrong("Find the one that comes up most", "That's the mode. Mode, most."),
        ]),
        recallRight: "Add them up and divide by how many",
        makers: [
            { d in
                let n = d.int(4...5), nums = (0..<n).map { _ in d.int(3...20) }, sum = nums.reduce(0, +)
                // (Only sets that come out whole.)
                guard sum % n == 0 else { return FormulaDraft(prompt: "", right: "", wrong: [], steps: []) }
                let sorted = nums.sorted()
                return FormulaDraft(prompt: "What is the mean of \(list(nums))?", right: "\(sum / n)", wrong: [
                    FormulaWrong(sum, "", "That's the sum. Divide it by how many there are, \(n)."),
                    FormulaWrong(dec(n % 2 == 1 ? Double(sorted[n / 2]) : Double(sorted[n / 2 - 1] + sorted[n / 2]) / 2), "", "That's the median, the middle. For the mean, add and divide."),
                    FormulaWrong(sorted[n - 1] - sorted[0], "", "That's the range, biggest minus smallest."),
                    FormulaWrong(sum / n + 1, "", "Check it: $\(sum / n + 1) \\times \(n) = \((sum / n + 1) * n)$, but they add up to \(sum)."),
                ], steps: ["Add them: \(sum).", "Divide by how many: $\(sum) \\div \(n) = \(sum / n)$"])
            },
        ])

    private static let meanTotal = Formula(
        id: "mean-total", levels: both, group: .data, name: "From the mean back to the total", latex: "\\text{sum} = \\text{mean} \\times \\text{how many}",
        say: "The mean times how many there are gives everything added up. That's how you find a missing number.",
        example: "Four numbers with a mean of 8 add up to $8 \\times 4 = 32$.",
        watch: "Whenever a question gives you a mean, turn it into a total first.",
        recall: ("You know the mean and how many numbers there are. How do you get their sum?", [
            FormulaWrong("$\\text{mean} \\div \\text{how many}$", "The mean came from dividing. To undo that, multiply."),
            FormulaWrong("$\\text{mean} + \\text{how many}$", "The mean is as if every number were the same, so it's that number, over and over."),
            FormulaWrong("$\\text{mean} - \\text{how many}$", "Undo the dividing by multiplying."),
        ]),
        recallRight: "$\\text{mean} \\times \\text{how many}$",
        makers: [
            { d in
                let n = d.int(3...4), m = d.int(7...15), known = (0..<n).map { _ in m + d.int(-4...3) }, total = m * (n + 1), x = total - known.reduce(0, +)
                return FormulaDraft(prompt: "The mean of \(n + 1) numbers is \(m). \(n == 3 ? "Three" : "Four") of them are \(list(known)). What is the last one?", right: "\(x)", wrong: [
                    FormulaWrong(m, "", "It would only be the mean if the others already averaged \(m)."),
                    FormulaWrong(total, "", "That's what all of them add up to. Take away the ones you know."),
                    FormulaWrong(known.reduce(0, +), "", "That's what the ones you know add up to. Take it from the total."),
                ], steps: ["The total is $\(m) \\times \(n + 1) = \(total)$.", "The ones you know make \(known.reduce(0, +)), and $\(total) - \(known.reduce(0, +)) = \(x)$."])
            },
        ])

    private static let median = Formula(
        id: "median", levels: both, group: .data, name: "Median", latex: "\\text{median} = \\text{the middle}",
        say: "Put them in order and take the middle one. With two in the middle, go halfway between them.",
        example: "3, 9, 5 in order is 3, 5, 9: the median is 5.",
        watch: "Put them in order first. The test nearly always gives them mixed up.",
        recall: ("How do you find the median?", [
            FormulaWrong("Add them up and divide by how many", "That's the mean."),
            FormulaWrong("Take the middle one as they're written", "Only once they're in order. Mixed up, the middle one could be anything."),
            FormulaWrong("Find the one that comes up most", "That's the mode. Mode, most."),
        ]),
        recallRight: "Put them in order and take the middle",
        makers: [
            { d in
                let nums = d.some(5, of: 2...30), sorted = nums.sorted()
                return FormulaDraft(prompt: "What is the median of \(list(nums))?", right: "\(sorted[2])", wrong: [
                    FormulaWrong(nums[2], "", "That's the middle one as they're written. Put them in order first."),
                    FormulaWrong(sorted[4] - sorted[0], "", "That's the range."),
                    FormulaWrong(dec(Double(nums.reduce(0, +)) / 5), "", "That's the mean, added up and divided."),
                    FormulaWrong(sorted[3], "", "In order, that's the fourth of five. The middle is the third."),
                ], steps: ["In order: \(list(sorted)).", "The middle one is \(sorted[2])."])
            },
            { d in
                let nums = d.some(4, of: 2...24), sorted = nums.sorted(), mid = sorted[1] + sorted[2]
                return FormulaDraft(prompt: "What is the median of \(list(nums))?", right: dec(Double(mid) / 2), wrong: [
                    FormulaWrong(sorted[1], "", "Two are in the middle, \(sorted[1]) and \(sorted[2]). Go halfway between them."),
                    FormulaWrong(sorted[2], "", "Two are in the middle, \(sorted[1]) and \(sorted[2]). Go halfway between them."),
                    FormulaWrong(dec(Double(nums[1] + nums[2]) / 2), "", "You used the middle two as they're written. Put them in order first."),
                    FormulaWrong(mid, "", "You added the middle two. Halve it to get between them."),
                ], steps: ["In order: \(list(sorted)).", "Halfway between \(sorted[1]) and \(sorted[2]) is \(dec(Double(mid) / 2))."])
            },
        ])

    private static let mode = Formula(
        id: "mode", levels: both, group: .data, name: "Mode", latex: "\\text{mode} = \\text{the most common}",
        say: "The number that comes up most often. Mode, most.",
        example: "2, 5, 5, 8: the mode is 5.",
        watch: "It's the number itself, not how many times it comes up.",
        recall: ("What is the mode?", [
            FormulaWrong("The biggest number", "Most often, not most big."),
            FormulaWrong("The middle number", "That's the median."),
            FormulaWrong("How many times the most common one comes up", "The mode is the number itself, not the count."),
        ]),
        recallRight: "The number that comes up most often",
        makers: [
            { d in
                let four = d.some(4, of: 4...20), m = four[0], nums = ([m, m] + four).shuffled(using: &d), sorted = nums.sorted()
                return FormulaDraft(prompt: "What is the mode of \(list(nums))?", right: "\(m)", wrong: [
                    FormulaWrong(sorted[5], "", "That's the biggest. The mode is the one that comes up most often."),
                    FormulaWrong(3, "", "That's how many times it comes up. The mode is the number itself."),
                    FormulaWrong(dec(Double(sorted[2] + sorted[3]) / 2), "", "That's the median, the middle."),
                    FormulaWrong(sorted[0], "", "That's the smallest."),
                ], steps: ["\(m) comes up three times.", "Nothing else comes up that often, so the mode is \(m)."])
            },
        ])

    private static let range = Formula(
        id: "range", levels: both, group: .data, name: "Range", latex: "\\text{range} = \\text{biggest} - \\text{smallest}",
        say: "How spread out they are: the biggest minus the smallest.",
        example: "3, 11, 6: $11 - 3 = 8$.",
        watch: "Look through the whole list. The biggest isn't always last.",
        recall: ("How do you find the range?", [
            FormulaWrong("$\\text{last} - \\text{first}$", "Only if they're in order. It's the biggest and smallest that matter."),
            FormulaWrong("$\\text{biggest} + \\text{smallest}$", "Range is how far apart they are, so subtract."),
            FormulaWrong("$\\text{sum} \\div \\text{how many}$", "That's the mean."),
        ]),
        recallRight: "$\\text{biggest} - \\text{smallest}$",
        makers: [
            { d in
                let nums = d.some(5, of: 3...40), sorted = nums.sorted()
                return FormulaDraft(prompt: "What is the range of \(list(nums))?", right: "\(sorted[4] - sorted[0])", wrong: [
                    FormulaWrong(sorted[4], "", "That's the biggest. Take the smallest away from it."),
                    FormulaWrong(abs(nums[4] - nums[0]), "", "You used the first and last as they're written. Use the smallest and biggest."),
                    FormulaWrong(sorted[2], "", "That's the median, the middle."),
                    FormulaWrong(sorted[4] + sorted[0], "", "You added them. How far apart means subtract."),
                ], steps: ["The biggest is \(sorted[4]) and the smallest is \(sorted[0]).", "$\(sorted[4]) - \(sorted[0]) = \(sorted[4] - sorted[0])$"])
            },
        ])

    private static let quartiles = Formula(
        id: "quartiles", levels: [.middle], group: .data, name: "Quartiles", latex: "\\text{IQR} = Q_3 - Q_1",
        say: "The median cuts the list in half. The first quartile is the middle of the lower half, and the third is the middle of the upper half.",
        example: "2, 4, 5, 7, 8, 10, 11: the median is 7, $Q_1 = 4$, $Q_3 = 10$, and the IQR is 6.",
        watch: "In a box plot, the ends of the box are the quartiles and the line inside is the median.",
        recall: ("What is the first quartile, $Q_1$?", [
            FormulaWrong("The smallest number", "That's the end of the whisker in a box plot. The first quartile is a quarter of the way in."),
            FormulaWrong("A quarter of the biggest number", "It's a place in the list: the middle of the lower half."),
            FormulaWrong("The middle of the whole list", "That's the median, which is the second quartile."),
        ]),
        recallRight: "The middle of the lower half",
        makers: [
            { d in
                let s = d.some(7, of: 2...40).sorted(), third = d.int(0...1) == 0
                return FormulaDraft(prompt: "What is the \(third ? "third" : "first") quartile of \(list(s))?", right: "\(third ? s[5] : s[1])", wrong: [
                    FormulaWrong(s[3], "", "That's the median. Now find the middle of the \(third ? "upper" : "lower") half."),
                    FormulaWrong(third ? s[1] : s[5], "", "That's the \(third ? "first" : "third") quartile, the middle of the other half."),
                    FormulaWrong(third ? s[6] : s[0], "", "That's the \(third ? "biggest" : "smallest"). You want the middle of the half."),
                ], steps: ["The median is \(s[3]). The \(third ? "upper" : "lower") half is \(list(Array(third ? s[4...6] : s[0...2]))).", "Its middle is \(third ? s[5] : s[1])."])
            },
            { d in
                let s = d.some(7, of: 2...40).sorted()
                return FormulaDraft(prompt: "What is the interquartile range of \(list(s))?", right: "\(s[5] - s[1])", wrong: [
                    FormulaWrong(s[6] - s[0], "", "That's the whole range. The interquartile range goes from $Q_1$ to $Q_3$."),
                    FormulaWrong(s[3], "", "That's the median."),
                    FormulaWrong(s[5], "", "That's $Q_3$. Take $Q_1$ away from it."),
                ], steps: ["$Q_1 = \(s[1])$ and $Q_3 = \(s[5])$.", "$\(s[5]) - \(s[1]) = \(s[5] - s[1])$"])
            },
        ])

    private static let chance = Formula(
        id: "probability", levels: both, group: .data, name: "Probability", latex: "\\frac{\\text{ways you want}}{\\text{all the ways}}",
        say: "How many ways it can go the way you want, out of all the ways it can go.",
        example: "3 red marbles out of 10: $\\frac{3}{10}$.",
        watch: "The bottom is everything, including the ones you want.",
        recall: ("Which one gives a probability?", [
            FormulaWrong("$\\frac{\\text{ways you want}}{\\text{ways you don't}}$", "The bottom is all the ways, the ones you want included."),
            FormulaWrong("$\\frac{\\text{all the ways}}{\\text{ways you want}}$", "That's upside down. A probability is never more than 1."),
            FormulaWrong("$\\frac{1}{\\text{all the ways}}$", "That's only right when just one way is the one you want."),
        ]),
        makers: [
            { d in
                let r = d.int(2...7), b = d.int(2...7), g = d.int(2...7), all = r + b + g
                return FormulaDraft(prompt: "A bag has \(r) red, \(b) blue and \(g) green marbles. You take one without looking. What is the probability that it's red?",
                    right: frac(r, all), wrong: [
                        FormulaWrong(frac(r, b + g), "You put red over the others. The bottom is all the marbles, red included: \(all)."),
                        FormulaWrong("$\\frac{1}{3}$", "There are three colors, but not the same number of each. Count marbles."),
                        FormulaWrong(frac(1, all), "That's one marble in particular. There are \(r) red ones."),
                        FormulaWrong(frac(b + g, all), "That's the probability that it isn't red."),
                    ], steps: ["All the marbles: $\(r) + \(b) + \(g) = \(all)$.", "\(r) of the \(all) are red: \(frac(r, all))."])
            },
        ])

    private static let notChance = Formula(
        id: "not-probability", levels: [.middle], group: .data, name: "Probability of not", latex: "P(\\text{not } A) = 1 - P(A)",
        say: "It happens or it doesn't, so the two add up to 1.",
        example: "If the chance of rain is $\\frac{2}{5}$, the chance of no rain is $\\frac{3}{5}$.",
        watch: "For \"at least one\", it's often quicker to find the chance of none and take it from 1.",
        recall: ("Which one gives the probability that something doesn't happen?", [
            FormulaWrong("$-P(A)$", "A probability is never less than 0."),
            FormulaWrong("$\\frac{1}{P(A)}$", "That comes out bigger than 1, and nothing is more likely than certain."),
            FormulaWrong("$P(A) - 1$", "That's backwards, and it comes out below 0."),
        ]),
        recallRight: "$1 - P(A)$",
        makers: [
            { d in
                let b = d.int(5...12), a = d.int(1...(b - 1))
                return FormulaDraft(prompt: "The probability of winning a game is \(frac(a, b)). What is the probability of not winning?", right: frac(b - a, b), wrong: [
                    FormulaWrong(frac(a, b), "That's the probability of winning. Take it from 1."),
                    FormulaWrong(frac(1, b), "Take the whole \(frac(a, b)) away from 1, not down to one part."),
                    FormulaWrong(frac(b, a), "That's more than 1, and a probability can't be."),
                    FormulaWrong("$\\frac{1}{2}$", "Two things can happen, but they aren't equally likely."),
                ], steps: ["Winning and not winning add up to 1.", "$1 - \\frac{\(a)}{\(b)} = \\frac{\(b - a)}{\(b)}$"])
            },
        ])

    private static let bothChance = Formula(
        id: "both-probability", levels: [.middle], group: .data, name: "Probability of both", latex: "P(A) \\times P(B)",
        say: "For this and that both to happen, multiply.",
        example: "Heads and then a 6: $\\frac{1}{2} \\times \\frac{1}{6} = \\frac{1}{12}$.",
        watch: "If the first one isn't put back, there's one fewer on top and bottom the second time.",
        recall: ("Two things don't affect each other. Which one gives the probability that both happen?", [
            FormulaWrong("$P(A) + P(B)$", "Both happening is less likely than either one, so it can't be more than each."),
            FormulaWrong("$\\frac{P(A) + P(B)}{2}$", "That's between the two. Both happening is less likely than either."),
            FormulaWrong("$P(A) - P(B)$", "Take a share of a share: multiply."),
        ]),
        makers: [
            { d in
                let (one, a) = d.pick([("flip a coin and get heads", 2), ("spin a spinner with 4 equal colors and get blue", 4), ("pick one of 5 cards and get the ace", 5)])
                let (two, b) = d.pick([("roll a die and get a 6", 6), ("pick one of 3 doors and get the prize", 3), ("pick a day of the week and get Monday", 7)])
                return FormulaDraft(prompt: "What is the probability that you \(one), and then \(two)?", right: frac(1, a * b), wrong: [
                    FormulaWrong(frac(a + b, a * b), "You added them. Both happening is less likely than either one, so multiply."),
                    FormulaWrong(frac(1, a + b), "You added the bottoms. Multiply them."),
                    FormulaWrong(frac(1, b), "That's only the second one. The first has to happen too."),
                ], steps: ["\(frac(1, a)) and then \(frac(1, b)).", "$\\frac{1}{\(a)} \\times \\frac{1}{\(b)} = \\frac{1}{\(a * b)}$"])
            },
            { d in
                let r = d.int(3...6), b = d.int(2...6), all = r + b
                return FormulaDraft(prompt: "A bag has \(r) red and \(b) blue marbles. You take one, keep it, and take another. What is the probability that both are red?",
                    right: frac(r * (r - 1), all * (all - 1)), wrong: [
                        FormulaWrong(frac(r * r, all * all), "That's if you put the first one back. You kept it, so there's one fewer."),
                        FormulaWrong(frac(r, all), "That's only the first one."),
                        FormulaWrong(frac(r * (r - 1), all * all), "One fewer marble in the bag, too: the second bottom is \(all - 1)."),
                    ], steps: ["First: $\\frac{\(r)}{\(all)}$. Then one red is gone: $\\frac{\(r - 1)}{\(all - 1)}$.", "$\\frac{\(r)}{\(all)} \\times \\frac{\(r - 1)}{\(all - 1)} = \\frac{\(r * (r - 1))}{\(all * (all - 1))}$, which is \(frac(r * (r - 1), all * (all - 1)))."])
            },
        ])

    private static let counting = Formula(
        id: "counting", levels: [.middle], group: .data, name: "Counting choices", latex: "a \\times b \\times c",
        say: "To count all the combinations, multiply how many choices there are at each step.",
        example: "4 shirts and 3 pairs of pants: $4 \\times 3 = 12$ outfits.",
        watch: "Multiply, don't add: every shirt goes with every pair of pants.",
        recall: ("There are $a$ shirts, $b$ pairs of pants and $c$ hats. How many outfits?", [
            FormulaWrong("$a + b + c$", "That's how many things are in the closet. Every shirt goes with every pair of pants."),
            FormulaWrong("$a \\times b + c$", "Every one of those goes with every hat, too."),
            FormulaWrong("$(a + b + c) \\div 3$", "That's an average. Multiply the choices at each step."),
        ]),
        makers: [
            { d in
                let a = d.int(2...6), b = d.int(2...5), c = d.int(2...4)
                return FormulaDraft(prompt: "A lunch is one of \(a) sandwiches, one of \(b) drinks and one of \(c) desserts. How many different lunches are there?", right: "\(a * b * c)", wrong: [
                    FormulaWrong(a + b + c, "", "You added. Every sandwich goes with every drink, so multiply."),
                    FormulaWrong(a * b, "", "You left out the desserts. Each of those comes with \(c) different ones."),
                    FormulaWrong(a * b + c, "", "Every one of the \(a * b) goes with every dessert, so multiply by \(c)."),
                ], steps: ["Multiply the choices: $\(a) \\times \(b) \\times \(c)$.", "$\(a) \\times \(b) \\times \(c) = \(a * b * c)$"])
            },
        ])
}
