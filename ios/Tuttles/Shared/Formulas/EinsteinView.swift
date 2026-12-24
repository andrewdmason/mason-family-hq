import SwiftUI

// Beat Einstein on the screen (its rules are EinsteinGame.swift): the problem
// comes down towards Einstein at the bottom; under him are the names to pick
// from, and then the pieces to build with. One he solves stays up, with the
// formula, until they've looked at it.

struct EinsteinView: View {
    let level: VocabLevel
    let close: () -> Void
    @State private var game: EinsteinGame
    @State private var dice = Dice()
    @State private var last: Date?
    @State private var paused = false
    @State private var started = false
    @State private var bestBefore = 0
    @State private var streak = 0
    @State private var shakes = 0
    @State private var won = 0
    @State private var cardHeight: CGFloat = 0
    /// `--einstein-auto` plays by itself, for a look at it, and lets him have every sixth.
    private static let plays = CommandLine.arguments.contains("--einstein-auto")
    private let formulas = FormulasStore.shared
    private let sound = VocabChestSound.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still

    init(level: VocabLevel, close: @escaping () -> Void) {
        self.level = level
        self.close = close
        _game = State(initialValue: EinsteinGame(level: level))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly).font(.headline).buttonStyle(.glass).buttonBorderShape(.circle)
                    .keyboardShortcut(.cancelAction)
                if !game.isOver {
                    Button(paused ? "Keep going" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") { paused ? resume() : pause() }
                        .labelStyle(.iconOnly).font(.headline).buttonStyle(.glass).buttonBorderShape(.circle)
                        .disabled(game.outcome != nil)
                    Spacer()
                    Text(game.points.formatted())
                        .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                        .accessibilityLabel("\(game.points) points")
                } else {
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            if game.isOver {
                EinsteinOver(points: game.points, bestBefore: bestBefore, lost: game.lost, again: start, close: close)
            } else {
                playing
            }
        }
        .background { VocabBackdrop(mood: game.isOver ? .done : game.outcome == .beaten ? .right : game.outcome == .solvedByEinstein ? .miss : .calm) }
        .modifier(PracticeClocked(practice: formulas))
        .onAppear { if !started { sound.prepare(); start() } }
        .onDisappear {
            // Stopped partway counts too.
            formulas.finishEinstein(points: game.points)
            sound.rest()
        }
        .onChange(of: phase) { _, phase in if phase != .active, game.outcome == nil, !game.isOver { pause() } }
    }

    // MARK: Playing

    private var playing: some View {
        VStack(spacing: 0) {
            TimelineView(.animation(paused: paused || game.outcome != nil)) { context in
                GeometryReader { place in field(place.size) }
                    .onChange(of: context.date) { _, now in tick(now) }
            }
            .clipped()
            .overlay { if paused { pausedCard } }
            panel
                .frame(height: 256, alignment: .top)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .disabled(paused)
                .opacity(paused ? 0 : 1)
        }
        .vocabColumn()
    }

    private static let einstein: CGFloat = 112

    private func field(_ size: CGSize) -> some View {
        let drop = max(0, size.height - Self.einstein - cardHeight + 10)
        return ZStack(alignment: .top) {
            HStack(alignment: .bottom, spacing: 12) {
                EinsteinFace(mood: game.outcome == .beaten ? .amazed : game.outcome == .solvedByEinstein ? .smug : .thinking)
                    .frame(width: 102, height: Self.einstein)
                    .scaleEffect(game.outcome == nil || still ? 1 : 1.08, anchor: .bottom)
                    .animation(.spring(duration: 0.3, bounce: 0.5), value: game.outcome)
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomLeading) { stage }
            .overlay(alignment: .bottomTrailing) { marks }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity, alignment: .bottom)
            if let problem = game.problem, !paused {
                card(problem, room: size.height)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                    .modifier(EinsteinShake(times: CGFloat(shakes)))
                    .offset(y: drop * problem.y)
                    .opacity(game.outcome == .beaten ? 0 : 1)
                    .scaleEffect(game.outcome == .beaten && !still ? 1.25 : 1)
                    .animation(.easeOut(duration: 0.35), value: game.outcome)
                    .id(problem.id)
                if game.outcome == .beaten {
                    Text("+\(won)")
                        .font(.system(size: 48, weight: .heavy, design: .rounded))
                        .foregroundStyle(VocabLook.rightText)
                        .padding(.top, 40 + drop * problem.y)
                        .transition(.opacity)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var stage: some View {
        Text("Level \(game.stage)").font(.headline).padding(.bottom, 8)
    }

    /// How many Einstein's solved, of the three that end it.
    private var marks: some View {
        HStack(spacing: 5) {
            ForEach(0..<EinsteinGame.losses, id: \.self) { i in
                Image(systemName: i < game.lost.count ? "xmark.circle.fill" : "circle")
                    .foregroundStyle(i < game.lost.count ? AnyShapeStyle(VocabLook.wrong) : AnyShapeStyle(.secondary))
            }
        }
        .font(.headline)
        .padding(.bottom, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Einstein has solved \(game.lost.count) of \(EinsteinGame.losses)")
    }

    private func card(_ problem: EinsteinGame.Problem, room: CGFloat) -> some View {
        VStack(spacing: 8) {
            MathText(problem.prompt, size: 19, weight: .semibold)
            if let figure = problem.figure {
                let height = min(118, max(76, room * 0.26))
                MathDiagramView(diagram: figure)
                    .frame(width: height * figure.w / figure.h, height: height)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 340)
        .background {
            RoundedRectangle(cornerRadius: 20).fill(Color(light: .white, dark: Color(red: 0.17, green: 0.15, blue: 0.16)))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        }
        .overlay {
            // Nearly his.
            if problem.y > 0.7 { RoundedRectangle(cornerRadius: 20).strokeBorder(VocabLook.amber, lineWidth: 3) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private var pausedCard: some View {
        VStack(spacing: 14) {
            Text("Paused").font(.title.weight(.bold))
            Button("Keep going", action: resume).buttonStyle(.glassProminent).tint(TuttlesLook.accent).font(.headline)
        }
        .padding(28)
        .vocabGlass(radius: 24)
    }

    // MARK: The answers

    @ViewBuilder private var panel: some View {
        if let problem = game.problem {
            if game.outcome == .solvedByEinstein {
                solved(problem.formula)
            } else if problem.isPicked {
                building(problem)
            } else {
                picking(problem)
            }
        }
    }

    private func picking(_ problem: EinsteinGame.Problem) -> some View {
        VStack(spacing: 10) {
            Text("Which formula?").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(problem.names, id: \.self) { name in
                    let out = problem.ruledOut.contains(name)
                    Button { take(game.pick(name)) } label: {
                        Text(FormulaSheet.formula(name)?.name ?? "")
                            .font(.body.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8)
                            .strikethrough(out)
                            .foregroundStyle(out ? .secondary : .primary)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity).frame(height: 76)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .vocabGlass(tint: out ? VocabLook.wrong.opacity(0.14) : nil, radius: 20)
                    .disabled(out)
                }
            }
        }
    }

    private func building(_ problem: EinsteinGame.Problem) -> some View {
        VStack(spacing: 14) {
            Text(problem.formula.name).font(.headline)
            ViewThatFits(in: .horizontal) {
                ForEach([22.0, 18, 15], id: \.self) { size in
                    FormulaBoard(problem: problem, size: size, isRight: game.outcome == .beaten) { slot in
                        game.lift(slot)
                        Haptics.tap()
                    }
                }
            }
            .frame(minHeight: 60)
            EinsteinTray(spacing: 10) {
                ForEach(problem.tray.indices, id: \.self) { i in
                    let used = problem.filled.contains(i)
                    Button { take(game.place(i)) } label: { FormulaPiece(latex: problem.tray[i], size: 21) }
                        .buttonStyle(.plain)
                        .opacity(used ? 0 : 1)
                        .disabled(used || game.outcome != nil)
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: problem.filled)
    }

    private func solved(_ formula: Formula) -> some View {
        VStack(spacing: 10) {
            Text("Einstein got it").font(.headline).foregroundStyle(.secondary)
            FormulaMath(latex: formula.latex, size: 28)
            MathText(formula.say, size: 17)
            Spacer(minLength: 0)
            PracticeButton("Next") { next() }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: What happens

    private func start() {
        started = true
        bestBefore = formulas.einsteinBest
        game = EinsteinGame(level: level)
        paused = false
        streak = 0
        next()
    }

    private func next() {
        formulas.touch()
        last = nil
        game.next(known: formulas.known, using: &dice)
        if game.isOver {
            formulas.finishEinstein(points: game.points)
            sound.play(game.points > bestBefore ? .fanfare : .counted, volume: 0.8)
        }
    }

    private func pause() {
        paused = true
        last = nil
    }

    private func resume() {
        formulas.touch()
        last = nil
        paused = false
    }

    private func tick(_ now: Date) {
        guard !paused, game.outcome == nil, !game.isOver else { return }
        defer { last = now }
        guard let last else { return }
        // A hitch doesn't hand him one.
        take(game.step(min(0.1, now.timeIntervalSince(last))), byHand: false)
        if Self.plays { play() }
    }

    private func play() {
        guard game.outcome == nil, let p = game.problem, p.id % 6 != 0 else { return }
        let at = p.y * p.fall
        guard p.isPicked else {
            if at > 1 { take(game.pick(p.build.id)) }
            return
        }
        let placed = p.filled.count { $0 != nil }
        guard at > 1.8 + 0.6 * Double(placed), let slot = p.filled.firstIndex(of: nil) else { return }
        if let piece = p.tray.indices.first(where: { p.tray[$0] == p.build.pieces[slot] && !p.filled.contains($0) }) { take(game.place(piece)) }
    }

    private func take(_ events: [EinsteinGame.Event], byHand: Bool = true) {
        if byHand {
            formulas.touch()
            Haptics.tap()
        }
        for event in events {
            switch event {
            case .picked:
                sound.play(.flip, volume: 0.6)
            case .wrongPick, .wrongBuild:
                streak = 0
                sound.play(.wrong, volume: 0.6)
                if !still { withAnimation(.linear(duration: 0.3)) { shakes += 1 } }
            case .beat(let points):
                won = points
                streak += 1
                sound.play(.climb((streak - 1) % VocabChestSound.Sound.climbSteps), volume: 0.7)
                // A moment to see it whole, and his face.
                let id = game.problem?.id
                Task {
                    try? await Task.sleep(for: .seconds(1.1))
                    if game.problem?.id == id, game.outcome == .beaten { next() }
                }
            case .levelUp:
                sound.play(.counted, volume: 0.8)
            case .einstein:
                streak = 0
                sound.play(.slam)
            }
        }
    }
}

// MARK: - The pieces

/// A loose piece of a formula.
private struct FormulaPiece: View {
    let latex: String
    let size: CGFloat
    var isRight = false

    var body: some View {
        FormulaMath(latex: latex, size: size)
            .fixedSize()
            .padding(.horizontal, size * 0.5)
            .frame(minWidth: size * 2.3, minHeight: size * 2.2)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(isRight ? VocabLook.right.opacity(0.35) : Color(light: .white, dark: Color(red: 0.24, green: 0.21, blue: 0.22)))
                    .shadow(color: .black.opacity(0.16), radius: 3, y: 2)
            }
            .contentShape(.rect)
    }
}

/// The formula being put together: what's written already, and a place for each piece.
private struct FormulaBoard: View {
    let problem: EinsteinGame.Problem
    let size: CGFloat
    let isRight: Bool
    let lift: (Int) -> Void

    var body: some View { row(problem.build.board, from: 0) }

    private func row(_ parts: [FormulaBuild.Part], from first: Int) -> AnyView {
        // Which slot each part starts at.
        let starts = parts.indices.map { first + parts.prefix($0).map(\.slots).reduce(0, +) }
        return AnyView(HStack(spacing: size * 0.28) {
            ForEach(parts.indices, id: \.self) { i in
                switch parts[i] {
                case .ink(let latex): FormulaMath(latex: latex, size: size).fixedSize()
                case .slot: slot(starts[i], size)
                case .power: slot(starts[i], size * 0.8).offset(x: -size * 0.2, y: -size * 0.8)
                case .over(let top, let bottom):
                    VStack(spacing: 5) {
                        row(top, from: starts[i])
                        Rectangle().fill(.primary).frame(height: 2)
                        row(bottom, from: starts[i] + top.map(\.slots).reduce(0, +))
                    }
                    .fixedSize()
                }
            }
        })
    }

    @ViewBuilder private func slot(_ i: Int, _ size: CGFloat) -> some View {
        if let latex = problem.piece(i) {
            Button { lift(i) } label: { FormulaPiece(latex: latex, size: size * 0.92, isRight: isRight) }
                .buttonStyle(.plain)
                .allowsHitTesting(!isRight)
        } else {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(width: size * 2.1, height: size * 2)
                .accessibilityLabel("Empty")
        }
    }
}

/// Rows of pieces, each row in the middle.
private struct EinsteinTray: Layout {
    var spacing: CGFloat

    private func rows(_ subviews: Subviews, _ width: CGFloat) -> [[(view: LayoutSubview, size: CGSize)]] {
        var rows: [[(view: LayoutSubview, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                rows.append([])
                x = 0
            }
            rows[rows.count - 1].append((view, size))
            x += size.width + spacing
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        let rows = rows(subviews, width)
        return CGSize(width: width, height: rows.map { $0.map(\.size.height).max() ?? 0 }.reduce(0, +) + spacing * CGFloat(rows.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, bounds.width) {
            let height = row.map(\.size.height).max() ?? 0
            var x = bounds.midX - (row.map(\.size.width).reduce(0, +) + spacing * CGFloat(row.count - 1)) / 2
            for (view, size) in row {
                view.place(at: CGPoint(x: x, y: y + (height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += height + spacing
        }
    }
}

private struct EinsteinShake: GeometryEffect {
    var times: CGFloat
    var animatableData: CGFloat { get { times } set { times = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(times * .pi * 4), y: 0))
    }
}

// MARK: - Over

private struct EinsteinOver: View {
    let points: Int
    let bestBefore: Int
    /// The formulas he got.
    let lost: [String]
    let again: () -> Void
    let close: () -> Void
    @State private var opened: Formula?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(points.formatted())
                            .font(.system(size: 64, weight: .heavy, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(points > bestBefore ? "points, your best yet" : bestBefore == 0 ? "points" : "points. Your best is \(bestBefore.formatted()).")
                            .font(.title3).foregroundStyle(points > bestBefore ? VocabLook.rightText : .secondary)
                    }
                    Spacer(minLength: 8)
                    EinsteinFace(mood: points > bestBefore ? .amazed : .smug).frame(width: 110, height: 120)
                }
                Text("The ones Einstein got").font(.title3.weight(.semibold))
                VStack(spacing: 10) {
                    // The same one can get away twice.
                    let formulas = lost.enumerated().filter { lost.firstIndex(of: $0.element) == $0.offset }.compactMap { FormulaSheet.formula($0.element) }
                    ForEach(formulas) { formula in
                        Button { opened = formula } label: { FormulaRow(formula: formula) }
                            .buttonStyle(.plain)
                            .vocabGlass(radius: 20)
                    }
                }
            }
            .padding(20)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                PracticeButton("Play again", action: again)
                Button("Done", action: close).font(.headline).padding(.bottom, 10)
            }
        }
        .sheet(item: $opened) { formula in
            NavigationStack { FormulaCardView(formula: formula) { opened = nil } }
        }
    }
}
