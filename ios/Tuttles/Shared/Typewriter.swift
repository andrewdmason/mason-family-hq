import SwiftUI

// Text that types itself out, for what's read after a miss (Andrew: "type out
// the text on the card when they get a wrong answer, so that they actually
// read along"). A lesson is laid out as pieces in reading order; one clock
// runs down all of them, and the way on waits until the last letter is in.
//
// The letters still to come are there from the start, just clear, so the
// card is its full size at once and no word jumps to the next line as it's typed.

/// Something to be typed: a line or a paragraph, in one or more runs.
struct TypedPiece: Hashable {
    struct Run: Hashable {
        var text: String
        /// Maths (MathText): shown whole once the typing reaches it.
        var math = false
        var bold = false
        var dim = false
    }

    let runs: [Run]
    /// Where in the lesson it starts and ends, in letters.
    let from: Double
    let to: Double
    /// For each run, the point at which each of its letters is in (a maths run: the whole of it).
    let marks: [[Double]]

    var plain: String { runs.map(\.text).joined() }
    var isEmpty: Bool { runs.allSatisfy { $0.text.isEmpty } }

    /// How much of each run is in by `units`: its letters, or for maths 0 or 1.
    func shown(at units: Double) -> [Int] {
        marks.map { run in
            // Marks only go up, so the first not yet reached is the count.
            run.firstIndex(where: { $0 > units }) ?? run.count
        }
    }

    /// The words, typed as far as `units` and the rest held clear.
    func text(at units: Double) -> Text {
        var result = Text(verbatim: "")
        for (run, count) in zip(runs, shown(at: units)) {
            let letters = Array(run.text)
            let typed = Self.style(Text(verbatim: String(letters.prefix(count))), run)
            let rest = Self.style(Text(verbatim: String(letters.dropFirst(count))), run).foregroundStyle(Color.clear)
            result = Text("\(result)\(typed)\(rest)")
        }
        return result
    }

    private static func style(_ text: Text, _ run: Run) -> Text {
        var text = text
        if run.bold { text = text.fontWeight(.semibold) }
        if run.dim { text = text.foregroundStyle(.secondary) }
        return text
    }
}

/// A lesson's pieces in reading order, each starting where the last left off.
struct TypeScript {
    private(set) var total: Double = 0

    /// A beat between one piece and the next.
    static let gap: Double = 10
    /// The slowest it types, in letters a second, for a short card.
    static let slowest: Double = 26
    /// The longest a whole card takes to type, however much is on it (Andrew:
    /// about five seconds; at the slowest pace a missed word's card was twenty).
    static let longest: Double = 5

    /// Letters a second for a lesson this long: quick enough to be in by `longest`.
    static func rate(for total: Double) -> Double { max(slowest, total / longest) }

    var seconds: Double { total / Self.rate(for: total) }

    /// `typed: false` is something that isn't typed (a heading, the word
    /// itself): it shows whole the moment the typing gets to it, and takes no time.
    mutating func add(_ text: String, bold: Bool = false, dim: Bool = false, typed: Bool = true) -> TypedPiece {
        add([TypedPiece.Run(text: text, bold: bold, dim: dim)], typed: typed)
    }

    mutating func add(_ runs: [TypedPiece.Run], typed: Bool = true) -> TypedPiece {
        let runs = runs.filter { !$0.text.isEmpty }
        guard !runs.isEmpty else { return TypedPiece(runs: [], from: total, to: total, marks: []) }
        guard typed else {
            return TypedPiece(runs: runs, from: total, to: total, marks: runs.map { [Double](repeating: total, count: $0.math ? 1 : $0.text.count) })
        }
        var at = total + (total > 0 ? Self.gap : 0)
        let from = at
        var marks: [[Double]] = []
        for run in runs {
            if run.math {
                at += 4
                marks.append([at])
                continue
            }
            var run_: [Double] = []
            for letter in run.text {
                at += 1
                run_.append(at)
                // A breath at the end of a sentence, a shorter one at a comma.
                if ".!?".contains(letter) { at += 7 } else if ",;:".contains(letter) { at += 2 }
            }
            marks.append(run_)
        }
        total = at
        return TypedPiece(runs: runs, from: from, to: at, marks: marks)
    }
}

private struct TypedUnitsKey: EnvironmentKey {
    /// Outside a Typewriter, everything is already typed.
    static let defaultValue: Double = .infinity
}

extension EnvironmentValues {
    /// How far the typing has got, in letters.
    var typedUnits: Double {
        get { self[TypedUnitsKey.self] }
        set { self[TypedUnitsKey.self] = newValue }
    }
}

/// A moment before the first letter, while the card comes up.
private let typewriterLead: Double = 0.6

/// Runs the clock for everything typed inside it, and says when it's all in.
struct Typewriter<Content: View>: View {
    let total: Double
    @Binding var done: Bool
    @ViewBuilder let content: Content
    @State private var start = Date().addingTimeInterval(typewriterLead)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40, paused: done)) { timeline in
            content.environment(\.typedUnits, done ? .infinity : timeline.date.timeIntervalSince(start) * TypeScript.rate(for: total))
        }
        .task {
            try? await Task.sleep(for: .seconds(typewriterLead + total / TypeScript.rate(for: total)))
            done = true
        }
    }
}

/// One piece of words, typing.
struct TypedText: View {
    let piece: TypedPiece
    @Environment(\.typedUnits) private var units

    init(_ piece: TypedPiece) { self.piece = piece }

    var body: some View {
        piece.text(at: units)
            .accessibilityLabel(piece.plain)
    }
}

extension View {
    /// Fades in what goes with a piece (an icon, a box behind it) as its typing starts.
    func typedAppear(_ piece: TypedPiece) -> some View { modifier(TypedAppear(from: piece.from)) }
}

private struct TypedAppear: ViewModifier {
    let from: Double
    @Environment(\.typedUnits) private var units

    func body(content: Content) -> some View {
        content
            .opacity(units >= from ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: units >= from)
    }
}

/// Keeps the line being typed in view, when there's more than fits: each line
/// is given `.id(piece.from)`, and this scrolls to the one just started.
struct TypedFollow: View {
    let marks: [Double]
    let proxy: ScrollViewProxy
    @Environment(\.typedUnits) private var units

    var body: some View {
        let reached = units.isFinite ? marks.lastIndex(where: { $0 <= units }) : nil
        Color.clear.onChange(of: reached) { _, now in
            guard let now else { return }
            withAnimation(.smooth) { proxy.scrollTo(marks[now]) }
        }
    }
}
