import SwiftUI

// The falling game on the screen (its rules are TimesFall.swift): facts come
// down on Tuttles, who's a fire hydrant, and a right answer has him hose it
// out of the air. A new costume every level. When one lands on him it's over:
// the score, what it won, and how to get the one that did it.

struct TimesFallView: View {
    let level: Int
    let close: () -> Void
    @State private var game = TimesFall(start: 1)
    @State private var dice = Dice()
    @State private var typed = ""
    @State private var last: Date?
    @State private var paused = false
    @State private var over: Over?
    @State private var bursts: [Burst] = []
    @State private var levelUpAt: Date?
    @State private var shakes = 0
    @State private var streak = 0
    @State private var missed: [TimesFact] = []
    /// How long each answer took, of those got without a wrong one first.
    @State private var speeds: [Int] = []
    @State private var started = false
    /// One's landed: a moment to see it before the score.
    @State private var landed: TimesFall.Drop?
    /// `--times-auto` plays by itself, for a look at it.
    private static let plays = CommandLine.arguments.contains("--times-auto")
    private let times = TimesStore.shared
    private let sound = VocabChestSound.shared
    @Environment(ChatStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still

    /// A fact just hosed away.
    private struct Burst: Identifiable {
        let id: Int
        let drop: TimesFall.Drop
        let points: Int
        let at: Date
        static let lasts = 0.7
    }

    struct Over {
        let points: Int
        let level: Int
        let cleared: Int
        let isBest: Bool
        let bestBefore: Int
        let coins: Int
        let gem: Bool
        /// The one that landed; nil when they stopped it themselves.
        let landed: TimesCard?
        let id: UUID
    }

    var body: some View {
        VStack(spacing: 0) {
            TimesTop(close: { over == nil && (game.cleared > 0 || landed != nil) ? finish(landed?.card) : close() }) {
                if over == nil, landed == nil {
                    Button(paused ? "Keep going" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") { paused ? resume() : pause() }
                        .labelStyle(.iconOnly)
                        .font(.headline)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                }
                Spacer()
            }
            if let over {
                TimesFallOver(over: over, missed: missed, speeds: speeds, again: { times.touch(); start() }, close: close)
            } else {
                playing
            }
        }
        .background { VocabBackdrop(mood: over != nil ? .done : game.level >= 7 ? .boss : game.level >= 4 ? .miss : .calm) }
        .modifier(PracticeClocked(practice: times))
        .onAppear { if !started { sound.prepare(); start() } }
        .onDisappear { sound.rest() }
        .onChange(of: phase) { _, phase in if phase != .active, over == nil, landed == nil { pause() } }
    }

    // MARK: Playing

    private var playing: some View {
        VStack(spacing: 0) {
            score
            TimelineView(.animation(paused: paused)) { context in
                GeometryReader { place in
                    field(place.size, context.date)
                }
                .onChange(of: context.date) { _, now in tick(now) }
            }
            .clipped()
            .overlay { if paused { pausedCard } }
            .modifier(TimesShake(times: CGFloat(shakes)))
            Text(typed.isEmpty ? " " : typed)
                .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                .frame(minWidth: 96)
                .background(alignment: .bottom) { Capsule().fill(.secondary).frame(height: 3) }
                .padding(.vertical, 4)
                .accessibilityLabel(typed.isEmpty ? "Nothing typed" : typed)
            #if os(macOS)
            // The keyboard's right there: the room's better spent on the fall.
            Text("Type the answer").font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 16)
            #else
            TimesPad { press($0) } delete: { delete() } enter: { enter() }
            #endif
        }
        .vocabColumn()
        .timesKeys { press($0) } delete: { delete() } enter: { enter() }
    }

    private var score: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Level \(game.level)").font(.headline)
                HStack(spacing: 3) {
                    ForEach(0..<TimesLevels.size, id: \.self) { i in
                        Capsule().fill(i < game.inLevel ? AnyShapeStyle(TuttlesLook.accent) : AnyShapeStyle(.quaternary)).frame(width: 9, height: 5)
                    }
                }
                .accessibilityLabel("\(game.inLevel) of \(TimesLevels.size) to the next level")
            }
            Spacer()
            Text(game.points.formatted())
                .font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityLabel("\(game.points) points")
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 6)
    }

    private static let tuttles: CGFloat = 92

    private func spot(_ drop: TimesFall.Drop, _ size: CGSize) -> CGPoint {
        CGPoint(x: 72 + (size.width - 144) * drop.x, y: -26 + (size.height - Self.tuttles) * drop.y)
    }

    private func field(_ size: CGSize, _ now: Date) -> some View {
        let nozzle = CGPoint(x: size.width / 2, y: size.height - Self.tuttles * 0.72)
        return ZStack {
            // As close as one can get.
            Path { p in
                let y = size.height - Self.tuttles
                p.move(to: CGPoint(x: 16, y: y))
                p.addLine(to: CGPoint(x: size.width - 16, y: y))
            }
            .stroke(VocabLook.wrong.opacity(0.35), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 7]))
            ForEach(bursts) { burst in
                let age = now.timeIntervalSince(burst.at) / Burst.lasts
                if age >= 0, age < 1 { water(burst, age, from: nozzle, to: spot(burst.drop, size)) }
            }
            Image("Tuttles\((game.level - 1) % 10 + 1)")
                .resizable().scaledToFit()
                .frame(height: Self.tuttles)
                .position(x: size.width / 2, y: size.height - Self.tuttles / 2)
                .accessibilityHidden(true)
            if !paused {
                ForEach(game.drops) { drop in
                    TimesBlock(drop: drop, solved: drop.id == landed?.id).position(spot(drop, size))
                }
            }
            if let levelUpAt, now.timeIntervalSince(levelUpAt) < 1.6 {
                VStack(spacing: 2) {
                    Text("Level \(game.level)").font(.system(size: 40, weight: .heavy, design: .rounded))
                    Text(TimesLevels.name(game.level)).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                }
                .foregroundStyle(TuttlesLook.accent)
                .opacity(min(1, (1.6 - now.timeIntervalSince(levelUpAt)) * 3))
                .position(x: size.width / 2, y: size.height * 0.42)
                .allowsHitTesting(false)
            }
        }
    }

    private func water(_ burst: Burst, _ age: Double, from: CGPoint, to: CGPoint) -> some View {
        ZStack {
            if age < 0.45 {
                Path { p in
                    p.move(to: from)
                    p.addQuadCurve(to: to, control: CGPoint(x: from.x, y: to.y))
                }
                .trim(from: max(0, age * 4 - 0.8), to: min(1, age * 7))
                .stroke(LinearGradient(colors: [.cyan, .blue.opacity(0.7)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round))
            }
            if !still, age > 0.12 {
                ForEach(0..<10, id: \.self) { i in
                    let angle = Double(i) / 10 * 2 * .pi, out = 26 + 54 * age
                    Circle().fill(.cyan.opacity(1 - age)).frame(width: 9, height: 9)
                        .position(x: to.x + cos(angle) * out, y: to.y + sin(angle) * out + 60 * age * age)
                }
            }
            Text("+\(burst.points)")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(VocabLook.rightText)
                .opacity(1.4 - 1.4 * age)
                .position(x: to.x, y: max(14, to.y - 24 * age))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var pausedCard: some View {
        VStack(spacing: 14) {
            Text("Paused").font(.title.weight(.bold))
            Button("Keep going", action: resume).buttonStyle(.glassProminent).tint(TuttlesLook.accent).font(.headline)
            Button("End the game") { finish(nil) }.font(.subheadline.weight(.semibold))
        }
        .padding(28)
        .vocabGlass(radius: 24)
    }

    // MARK: What happens

    private func start() {
        started = true
        landed = nil
        game = TimesFall(start: level)
        typed = ""
        last = nil
        paused = false
        over = nil
        bursts = []
        levelUpAt = nil
        streak = 0
        missed = []
        speeds = []
    }

    private func pause() {
        paused = true
        last = nil
        typed = ""
    }

    private func resume() {
        times.touch()
        last = nil
        paused = false
    }

    private func tick(_ now: Date) {
        guard !paused, over == nil, landed == nil else { return }
        defer { last = now }
        guard let last else { return }
        // A hitch doesn't drop anything on his head.
        let events = game.step(min(0.1, now.timeIntervalSince(last)), known: times.known, day: MathStore.day(now), using: &dice)
        if bursts.contains(where: { now.timeIntervalSince($0.at) >= Burst.lasts }) {
            bursts.removeAll { now.timeIntervalSince($0.at) >= Burst.lasts }
        }
        take(events)
        if Self.plays, let low = game.lowest, low.y > 0.3 { submit(low.card.answer) }
    }

    private func press(_ c: Character) {
        guard !paused, over == nil, !game.drops.isEmpty, typed.count < 3 else { return }
        typed.append(c)
        guard let value = Int(typed) else { return }
        if game.answers(value) || typed.count >= game.digits { submit(value) }
    }

    private func delete() { if !typed.isEmpty { typed.removeLast() } }
    private func enter() { if !paused, over == nil, let value = Int(typed) { submit(value) } }

    private func submit(_ value: Int) {
        times.touch()
        typed = ""
        take(game.answer(value))
    }

    private func take(_ events: [TimesFall.Event]) {
        for event in events {
            switch event {
            case .hit(let drop, let points):
                streak += 1
                // Higher each time, for as long as they keep it up.
                sound.play(.climb((streak - 1) % VocabChestSound.Sound.climbSteps), volume: 0.7)
                bursts.append(Burst(id: drop.id, drop: drop, points: points, at: .now))
            case .wrong(let drop):
                streak = 0
                sound.play(.wrong, volume: 0.6)
                note(drop.card.fact)
                if !still { withAnimation(.linear(duration: 0.3)) { shakes += 1 } }
            case .levelUp:
                sound.play(.counted, volume: 0.8)
                levelUpAt = .now
            case .landed(let drop):
                note(drop.card.fact)
                landed = drop
                typed = ""
                sound.play(.slam)
                if !still { withAnimation(.linear(duration: 0.4)) { shakes += 1 } }
                Task {
                    try? await Task.sleep(for: .seconds(1.3))
                    if landed != nil { finish(drop.card) }
                }
            case .counted(let card, let right, let ms):
                times.answered(card, right: right, ms: ms)
                if right { speeds.append(ms) }
            }
        }
    }

    private func note(_ fact: TimesFact) { if !missed.contains(fact) { missed.append(fact) } }

    private func finish(_ landed: TimesCard?) {
        guard over == nil else { return }
        times.touch()
        let before = times.best
        let id = UUID()
        let isBest = times.finish(id, points: game.points, level: game.level)
        // Now, so the top 10 has everybody's latest.
        Task { await times.send(store) }
        let coins = TimesPay.coins(points: game.points)
        HouseStore.shared.add(coins: coins, from: "times")
        let gem = game.points >= TimesPay.gemPoints
            && HouseStore.shared.pay(key: TimesPay.gemKey(MathStore.day()), coins: 0, gems: 1, from: "times")
        if landed == nil { sound.play(.counted) }
        if isBest, before > 0 {
            Task { try? await Task.sleep(for: .seconds(0.5)); sound.play(.fanfare, volume: 0.8) }
        }
        over = Over(points: game.points, level: game.level, cleared: game.cleared, isBest: isBest, bestBefore: before, coins: coins, gem: gem, landed: landed, id: id)
    }
}

/// A fact on its way down.
private struct TimesBlock: View {
    let drop: TimesFall.Drop
    /// It landed: what it was.
    var solved = false

    private static let colors: [Color] = [
        Color(red: 0.80, green: 0.18, blue: 0.16), Color(red: 0.10, green: 0.42, blue: 0.72), Color(red: 0.12, green: 0.48, blue: 0.33),
        Color(red: 0.50, green: 0.26, blue: 0.68), Color(red: 0.70, green: 0.36, blue: 0.04), Color(red: 0.06, green: 0.46, blue: 0.50),
    ]

    var body: some View {
        let card = drop.card
        let factor = card.form == .factor
        Text(solved ? card.solved : factor ? "\(card.left) × ? = \(card.fact.product)" : "\(card.left) × \(card.right)")
            .font(.system(size: factor || solved ? 21 : 27, weight: .heavy, design: .rounded)).monospacedDigit()
        .foregroundStyle(.white)
        .fixedSize()
        .padding(.horizontal, 14)
        .frame(minWidth: 96, minHeight: 52)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(Self.colors[drop.id % Self.colors.count].gradient)
                .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
        }
        .overlay {
            // Nearly down: get this one.
            if drop.y > 0.7 { RoundedRectangle(cornerRadius: 14).strokeBorder(.yellow, lineWidth: 3) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.spoken)
    }
}

private struct TimesShake: GeometryEffect {
    var times: CGFloat
    var animatableData: CGFloat { get { times } set { times = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(times * .pi * 4), y: 0))
    }
}

// MARK: - Over

private struct TimesFallOver: View {
    let over: TimesFallView.Over
    let missed: [TimesFact]
    let speeds: [Int]
    let again: () -> Void
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(over.points.formatted())
                        .font(.system(size: 64, weight: .heavy, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(over.isBest ? (over.bestBefore > 0 ? "points. That beats your best of \(over.bestBefore.formatted())." : "points. That's the one to beat.")
                         : "points. Your best is \(TimesStore.shared.best.formatted()).")
                        .font(.title3).foregroundStyle(over.isBest ? VocabLook.rightText : .secondary)
                }
                won
                HStack(alignment: .top, spacing: 12) {
                    stat("\(over.level)", "level")
                    stat("\(over.cleared)", "right")
                    if !speeds.isEmpty {
                        stat((Double(speeds.reduce(0, +)) / Double(speeds.count) / 1000).formatted(.number.precision(.fractionLength(1))) + "s", "each, on average")
                    }
                }
                topTen
                if let landed = over.landed {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("The one that got you").font(.headline).foregroundStyle(.secondary)
                        Text(landed.solved).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                        TimesTrickView(trick: landed.fact.trick, dots: 110)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .vocabGlass(radius: 24)
                }
                let others = missed.filter { $0 != over.landed?.fact }
                if !others.isEmpty {
                    Text("Missed too").font(.title3.weight(.semibold))
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(others) { Text("\($0.name) = \($0.product)") }
                    }
                    .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                }
                TimesTodayCard()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
    }

    private var topTen: some View {
        func rows(_ games: [TimesTopGame]) -> [TopTen.Row] {
            games.map { .init(id: $0.id, name: $0.name, me: $0.me, score: $0.points, at: Date(timeIntervalSince1970: Double($0.at) / 1000)) }
        }
        let board = TimesStore.shared.board()
        return TopTen(today: rows(board.today), all: rows(board.all), just: over.id)
            .padding(14)
            .vocabGlass(radius: 22)
    }

    @ViewBuilder private var won: some View {
        if over.coins > 0 || over.gem {
            HStack(spacing: 18) {
                if over.coins > 0 {
                    HStack(spacing: 8) { VocabCoin(size: 26); Text("+\(over.coins) coins") }
                }
                if over.gem {
                    HStack(spacing: 8) { Image(systemName: "diamond.fill").foregroundStyle(.cyan); Text("+1 gem") }
                }
            }
            .font(.system(.title2, design: .rounded).weight(.bold))
        } else {
            Text("Coins start at \(TimesPay.least) points.").font(.headline).foregroundStyle(.secondary)
        }
    }

    private func stat(_ value: String, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
            Text(name).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .vocabGlass(radius: 18)
        .accessibilityElement(children: .combine)
    }
}
