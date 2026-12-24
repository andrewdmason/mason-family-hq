import SwiftUI

/// Einstein, the one to beat in EinsteinGame: a cartoon, drawn on a 100 by 110 grid.
struct EinsteinFace: View {
    enum Mood { case thinking, smug, amazed }
    var mood: Mood = .thinking

    private static let hair = Color(red: 0.93, green: 0.93, blue: 0.95), hairLine = Color(red: 0.62, green: 0.63, blue: 0.68)
    private static let skin = Color(red: 0.96, green: 0.80, blue: 0.68), blush = Color(red: 0.90, green: 0.60, blue: 0.50)
    private static let ink = Color(red: 0.20, green: 0.16, blue: 0.16), sweater = Color(red: 0.45, green: 0.33, blue: 0.25)

    var body: some View {
        Canvas { context, size in
            let k = min(size.width / 100, size.height / 110)
            context.translateBy(x: (size.width - 100 * k) / 2, y: size.height - 110 * k)
            context.scaleBy(x: k, y: k)
            draw(&context)
        }
        .accessibilityElement()
        .accessibilityLabel("Einstein")
    }

    private func draw(_ c: inout GraphicsContext) {
        func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Path { Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry)) }
        func line(_ from: CGPoint, _ to: CGPoint, bend: CGPoint) -> Path { Path { $0.move(to: from); $0.addQuadCurve(to: to, control: bend) } }
        let round = StrokeStyle(lineWidth: 2.2, lineCap: .round)

        // Shoulders, in the old sweater.
        c.fill(Path { p in
            p.move(to: CGPoint(x: 12, y: 110))
            p.addQuadCurve(to: CGPoint(x: 50, y: 86), control: CGPoint(x: 16, y: 88))
            p.addQuadCurve(to: CGPoint(x: 88, y: 110), control: CGPoint(x: 84, y: 88))
            p.closeSubpath()
        }, with: .color(Self.sweater))
        c.fill(Path { $0.addLines([CGPoint(x: 40, y: 87), CGPoint(x: 50, y: 100), CGPoint(x: 60, y: 87)]) }, with: .color(.white))

        // The hair: tufts all round the head, standing straight out when he's amazed.
        let reach = mood == .amazed ? 47.0 : 40.0
        var tufts = Path()
        let count = 17
        for i in 0...count {
            let turn = Double.pi * (0.90 + 1.20 * Double(i) / Double(count))
            let out = reach * (i.isMultiple(of: 2) ? 1 : 0.86)
            let tip = CGPoint(x: 50 + cos(turn) * out, y: 50 + sin(turn) * out * 0.98)
            for side in [-0.17, 0.17] {
                let foot = CGPoint(x: 50 + cos(turn + side) * 24, y: 50 + sin(turn + side) * 26)
                if side < 0 { tufts.move(to: foot); tufts.addQuadCurve(to: tip, control: CGPoint(x: 50 + cos(turn - 0.15) * out * 0.9, y: 50 + sin(turn - 0.15) * out * 0.9)) }
                else { tufts.addQuadCurve(to: foot, control: CGPoint(x: 50 + cos(turn + 0.15) * out * 0.9, y: 50 + sin(turn + 0.15) * out * 0.9)) }
            }
            tufts.closeSubpath()
        }
        c.stroke(tufts, with: .color(Self.hairLine), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
        c.fill(oval(50, 46, 29, 29), with: .color(Self.hair))
        c.fill(tufts, with: .color(Self.hair))

        // The head.
        c.fill(oval(25, 60, 5, 7), with: .color(Self.skin))
        c.fill(oval(75, 60, 5, 7), with: .color(Self.skin))
        c.fill(oval(50, 59, 25, 31), with: .color(Self.skin))
        for x in [34.0, 66] { c.fill(oval(x, 68, 5, 3.5), with: .color(Self.blush.opacity(0.45))) }
        let lift = mood == .amazed ? -4.0 : 0
        for y in [36.0, 40] { c.stroke(line(CGPoint(x: 41, y: y + lift), CGPoint(x: 59, y: y + lift), bend: CGPoint(x: 50, y: y + lift - 2.5)), with: .color(Self.blush.opacity(0.7)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round)) }

        // Eyes and brows.
        for side in [-1.0, 1] {
            let x = 50 + side * 10.5
            switch mood {
            case .smug:
                c.stroke(line(CGPoint(x: x - 4.5, y: 57), CGPoint(x: x + 4.5, y: 57), bend: CGPoint(x: x, y: 51)), with: .color(Self.ink), style: round)
            case .thinking, .amazed:
                let big = mood == .amazed ? 6.6 : 5.2
                c.fill(oval(x, 56, big, big), with: .color(.white))
                c.stroke(oval(x, 56, big, big), with: .color(Self.ink.opacity(0.5)), lineWidth: 0.8)
                // Thinking, he's watching what's coming down.
                c.fill(oval(x, mood == .amazed ? 56 : 53.6, 2.5, 2.5), with: .color(Self.ink))
            }
            let brow = (mood == .amazed ? 42.0 : 47) + (mood == .smug ? -1 : 0)
            c.stroke(line(CGPoint(x: x - side * 6, y: brow + 1), CGPoint(x: x + side * 7, y: brow + 1.5), bend: CGPoint(x: x + side, y: brow - 4)),
                     with: .color(Self.hairLine), style: StrokeStyle(lineWidth: 4.2, lineCap: .round))
        }

        // The mouth, under the moustache. Winning, he sticks his tongue out.
        switch mood {
        case .thinking:
            c.stroke(line(CGPoint(x: 45, y: 82), CGPoint(x: 55, y: 82), bend: CGPoint(x: 50, y: 83.5)), with: .color(Self.ink), style: round)
        case .smug:
            c.fill(Path(roundedRect: CGRect(x: 45, y: 77, width: 10, height: 15), cornerRadius: 5), with: .color(Color(red: 0.87, green: 0.33, blue: 0.36)))
            c.stroke(Path { $0.move(to: CGPoint(x: 50, y: 80)); $0.addLine(to: CGPoint(x: 50, y: 87)) }, with: .color(Self.ink.opacity(0.25)), lineWidth: 1)
        case .amazed:
            c.fill(oval(50, 82.5, 4.5, 5), with: .color(Self.ink))
        }
        c.fill(Path { p in
            p.move(to: CGPoint(x: 50, y: 69))
            p.addCurve(to: CGPoint(x: 31, y: 80), control1: CGPoint(x: 42, y: 66), control2: CGPoint(x: 34, y: 72))
            p.addQuadCurve(to: CGPoint(x: 50, y: 77.5), control: CGPoint(x: 41, y: 83))
            p.addQuadCurve(to: CGPoint(x: 69, y: 80), control: CGPoint(x: 59, y: 83))
            p.addCurve(to: CGPoint(x: 50, y: 69), control1: CGPoint(x: 66, y: 72), control2: CGPoint(x: 58, y: 66))
        }, with: .color(Self.hairLine))
        c.fill(oval(50, 66, 5.5, 4.6), with: .color(Self.blush))
    }
}
