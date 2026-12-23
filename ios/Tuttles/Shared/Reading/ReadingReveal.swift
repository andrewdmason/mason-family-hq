import SwiftUI

// What a finished passage is worth, and the show of it (Andrew, 2026-11-30).
// After "Finish and mark it" the window goes dark: a drumroll, then each
// answer is turned over in turn, a chime climbing the scale for each one
// right and a thud for each wrong, then the score slams down with a flash and
// a shake. Then the chest it won drops in and is opened (VocabChestOpening),
// and after that the misses are gone over as before.
//
// Every answer right is a gold chest: 100 coins and a gem. One wrong is
// silver, 50; anything less is bronze, 25 (ReadingPay). The day's third
// passage has the day's 50 in its chest too. The coins are theirs
// as soon as it's marked (ReadingStore.record), whether or not this is
// watched to the end. A click hurries it along; Reduce Motion gets it all at once.

/// The chest a passage wins.
enum ReadingChest: String, Codable, CaseIterable {
    case bronze, silver, gold

    static func earned(correct: Int, total: Int) -> ReadingChest {
        if correct >= total { return .gold }
        return correct == total - 1 ? .silver : .bronze
    }

    var coins: Int {
        switch self {
        case .bronze: 25
        case .silver: 50
        case .gold: 100
        }
    }

    var gems: Int { self == .gold ? 1 : 0 }

    var look: ChestLook {
        switch self {
        case .bronze: ChestLook(name: "Bronze chest", tint: Color(red: 0.80, green: 0.50, blue: 0.26), isGold: false)
        case .silver: VocabChest.silver.look
        case .gold: VocabChest.gold.look
        }
    }

    /// Said over the score once it lands.
    var cheer: String {
        switch self {
        case .gold: "Every one right!"
        case .silver: "One away from perfect"
        case .bronze: "Passage done"
        }
    }

    /// Under the coins: what the next one up holds.
    var hint: String {
        switch self {
        case .gold: "Every one right: \(Self.gold.coins) coins and a gem."
        case .silver: "Every one right is a gold chest: \(Self.gold.coins) coins and a gem."
        case .bronze: "One wrong is silver, \(Self.silver.coins) coins. Every one right is gold: \(Self.gold.coins) and a gem."
        }
    }
}

/// The score, shown off: from "Finish and mark it" to the chest opened.
struct ReadingReveal: View {
    /// Which of the questions were right, in order.
    let rights: [Bool]
    let ms: Int
    let level: VocabLevel
    let number: Int
    /// This was the day's third passage: its chest has the day's 50 in it as well.
    let dayDone: Bool
    /// Straight to the score, nothing moving: Reduce Motion, and pictures made of it.
    var settled = false
    /// On to going over the misses.
    let done: () -> Void

    init(rights: [Bool], ms: Int, level: VocabLevel, number: Int, dayDone: Bool = false, settled: Bool = false,
         atChest: Bool = false, done: @escaping () -> Void) {
        self.rights = rights
        self.ms = ms
        self.level = level
        self.number = number
        self.dayDone = dayDone
        self.settled = settled
        self.done = done
        // Settled, it's drawn as it ends up: every card turned and the score down (or the chest, for a picture of that).
        if settled {
            _stage = State(initialValue: atChest ? .chest : .scored)
            _turned = State(initialValue: rights.count)
            _tally = State(initialValue: rights.filter { $0 }.count)
        }
    }

    private enum Stage: Int, Comparable {
        case arriving, rolling, marking, slammed, scored, chest
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var stage = Stage.arriving
    /// How many have been turned over.
    @State private var turned = 0
    /// How many of those were right.
    @State private var tally = 0
    /// Bumped to shake one tile (a miss) or the whole screen (the score landing).
    @State private var tileShakes: [Int] = []
    @State private var shake = 0
    @State private var flash = 0.0
    @State private var flashTint = Color.white
    @State private var sparks: [Spark] = []
    @State private var hurry = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var sound: VocabChestSound { .shared }

    private var correct: Int { rights.filter { $0 }.count }
    private var total: Int { rights.count }
    private var chest: ReadingChest { .earned(correct: correct, total: total) }
    private var still: Bool { settled || reduceMotion }

    /// A burst of light off a tile that was right.
    private struct Spark: Identifiable {
        let id = UUID()
        let tile: Int
        let start: Date
    }

    var body: some View {
        ZStack {
            if stage == .chest {
                VocabChestOpening(look: chest.look, coins: chest.coins + (dayDone ? ReadingPay.dayCoins : 0), gems: chest.gems,
                                  note: "They're yours to spend.",
                                  hint: dayDone ? "Today's three passages are done: \(ReadingPay.dayCoins) coins more in this one." : chest.hint,
                                  done: done)
                    .transition(.opacity)
            } else {
                scoreStage
                    .transition(.opacity)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .task { await run() }
        .onDisappear { sound.rest() }
    }

    // MARK: The stage

    private var scoreStage: some View {
        GeometryReader { geo in
            let size = geo.size
            let tile = min(96, (size.width - 80) / CGFloat(max(1, total)) - 14)
            let row = size.height * 0.40
            ZStack {
                backdrop(size)
                if !still { rays(size: size, centre: CGPoint(x: size.width / 2, y: size.height * 0.62)) }

                heading.position(x: size.width / 2, y: size.height * 0.17)

                // The answers, a card each.
                ForEach(0..<total, id: \.self) { index in
                    card(index, size: tile)
                        .position(tilePoint(index, tile: tile, width: size.width, y: row))
                        .offset(y: stage == .arriving ? -size.height * 0.7 : 0)
                        .animation(.spring(duration: 0.6, bounce: 0.4).delay(0.06 * Double(index)), value: stage == .arriving)
                }
                if !still {
                    sparkLayer(tile: tile, width: size.width, y: row)
                }

                score.position(x: size.width / 2, y: size.height * 0.64)

                foot.position(x: size.width / 2, y: size.height * 0.86)

                Color.clear
                    .overlay { flashTint.opacity(flash) }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                if chest == .gold, stage >= .slammed, !still { VocabConfetti() }
            }
            .modifier(VocabShake(travel: 16, animatableData: CGFloat(shake)))
        }
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture {
            // A click hurries it on; it doesn't skip the score itself.
            if stage < .slammed { hurry = true }
        }
    }

    private func backdrop(_ size: CGSize) -> some View {
        let lit = stage >= .slammed
        let glow = lit ? chest.look.tint : Color(red: 0.36, green: 0.30, blue: 0.85)
        return ZStack {
            Color(red: 0.03, green: 0.03, blue: 0.08)
            RadialGradient(colors: [glow.opacity(lit ? 0.7 : 0.35), glow.opacity(lit ? 0.18 : 0.08), .clear],
                           center: UnitPoint(x: 0.5, y: 0.55), startRadius: 10, endRadius: size.height * (lit ? 0.8 : 0.55))
                .animation(.easeOut(duration: 0.6), value: lit)
        }
        .ignoresSafeArea()
    }

    /// Light turning behind the score, brighter once it's landed.
    private func rays(size: CGSize, centre: CGPoint) -> some View {
        let lit = stage >= .slammed
        let tint = lit ? chest.look.tint.mix(with: .white, by: 0.3) : Color(red: 0.55, green: 0.5, blue: 1)
        return TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let reach = max(size.width, size.height)
                let count = 16
                for ray in 0..<count {
                    let angle = t * (lit ? 0.3 : 0.12) + Double(ray) * 2 * .pi / Double(count)
                    let half = ray % 2 == 0 ? 0.09 : 0.05
                    var path = Path()
                    path.move(to: centre)
                    path.addLine(to: CGPoint(x: centre.x + cos(angle - half) * reach, y: centre.y + sin(angle - half) * reach))
                    path.addLine(to: CGPoint(x: centre.x + cos(angle + half) * reach, y: centre.y + sin(angle + half) * reach))
                    path.closeSubpath()
                    context.fill(path, with: .radialGradient(Gradient(colors: [tint.opacity(lit ? 0.32 : 0.12), .clear]),
                                                             center: centre, startRadius: 0, endRadius: reach * 0.75))
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.5), value: lit)
    }

    private var heading: some View {
        VStack(spacing: 6) {
            Text("Passage \(number) · \(level.name)")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.55))
            Group {
                if stage >= .slammed {
                    Text(chest.cheer)
                        .foregroundStyle(LinearGradient(colors: [.white, chest.look.tint.mix(with: .white, by: 0.3)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: chest.look.tint.opacity(0.8), radius: 16)
                        .transition(.scale(scale: 1.6).combined(with: .opacity))
                } else {
                    Text(stage == .marking ? "Marking…" : "Your answers are in")
                        .foregroundStyle(.white)
                        .contentTransition(.opacity)
                }
            }
            .font(.system(size: 44, weight: .black, design: .rounded))
            // On a phone it's a little smaller, to stay on one line.
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    // MARK: The cards

    private func tilePoint(_ index: Int, tile: CGFloat, width: CGFloat, y: CGFloat) -> CGPoint {
        let gap = tile * 0.18
        let span = CGFloat(total) * tile + CGFloat(total - 1) * gap
        return CGPoint(x: width / 2 - span / 2 + tile / 2 + CGFloat(index) * (tile + gap), y: y)
    }

    /// A question's card: its number face up until it's turned, then right or wrong.
    private func card(_ index: Int, size: CGFloat) -> some View {
        let shown = index < turned
        let right = rights[index]
        let colour = right ? Color(red: 0.20, green: 0.80, blue: 0.45) : Color(red: 0.95, green: 0.30, blue: 0.30)
        return ZStack {
            // The back: just the number.
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                        .strokeBorder(.white.opacity(stage == .marking && index == turned ? 0.9 : 0.18), lineWidth: 2)
                }
                .overlay {
                    Text("\(index + 1)")
                        .font(.system(size: size * 0.42, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .opacity(shown ? 0 : 1)
            // The face: a tick or a cross.
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [colour.mix(with: .white, by: 0.2), colour.mix(with: .black, by: 0.25)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    Image(systemName: right ? "checkmark" : "xmark")
                        .font(.system(size: size * 0.44, weight: .black))
                        .foregroundStyle(.white)
                }
                .shadow(color: colour.opacity(right ? 0.9 : 0.5), radius: right ? 22 : 10)
                .opacity(shown ? 1 : 0)
                // (Drawn turned already, so it reads the right way round once the card has turned.)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .frame(width: size, height: size * 1.22)
        .rotation3DEffect(.degrees(shown ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .scaleEffect(shown && right ? 1.06 : 1)
        .modifier(VocabShake(travel: 10, animatableData: CGFloat(index < tileShakes.count ? tileShakes[index] : 0)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown ? "Question \(index + 1), \(right ? "right" : "wrong")" : "Question \(index + 1)")
    }

    /// Light thrown off each card that came up right: a ring going out and sparks flying.
    private func sparkLayer(tile: CGFloat, width: CGFloat, y: CGFloat) -> some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let now = timeline.date
                for spark in sparks {
                    let life = now.timeIntervalSince(spark.start)
                    guard life >= 0, life < 1.1 else { continue }
                    let centre = tilePoint(spark.tile, tile: tile, width: width, y: y)
                    let k = life / 1.1
                    // The ring.
                    let radius = tile * (0.5 + 1.6 * k)
                    context.stroke(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)),
                                   with: .color(Color(red: 0.5, green: 1, blue: 0.7).opacity(0.8 * (1 - k))), lineWidth: 4 * (1 - k) + 1)
                    // The sparks.
                    for piece in 0..<14 {
                        let angle = Double(piece) / 14 * 2 * .pi + Double(spark.tile)
                        let reach = tile * (0.4 + 1.5 * k) * (0.7 + 0.3 * sin(Double(piece) * 2.3))
                        let p = CGPoint(x: centre.x + cos(angle) * reach, y: centre.y + sin(angle) * reach + 40 * k * k)
                        let r = 4 * (1 - k) + 1
                        context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                                     with: .color((piece % 3 == 0 ? VocabLook.gold : .white).opacity(1 - k)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: The score

    private var score: some View {
        VStack(spacing: 4) {
            if stage >= .slammed {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(correct)")
                        .font(.system(size: 150, weight: .black, design: .rounded))
                    Text("of \(total)")
                        .font(.system(size: 56, weight: .black, design: .rounded))
                        .opacity(0.75)
                }
                .monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [.white, chest.look.tint.mix(with: .white, by: 0.2)], startPoint: .top, endPoint: .bottom))
                .shadow(color: chest.look.tint.opacity(0.9), radius: 30)
                .transition(.asymmetric(insertion: .scale(scale: 3.2).combined(with: .opacity), removal: .opacity))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(correct) of \(total) right")
            } else if stage >= .marking {
                Text("\(tally) right")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.8))
                    .contentTransition(.numericText(value: Double(tally)))
            }
        }
    }

    /// Under the score: the time against the test's pace, then on to the chest.
    private var foot: some View {
        VStack(spacing: 16) {
            if stage >= .scored {
                if dayDone {
                    HStack(spacing: 8) {
                        Image(systemName: "star.fill")
                        Text("Today's three are done · +\(ReadingPay.dayCoins) coins")
                    }
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(VocabLook.gold)
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .background(VocabLook.gold.opacity(0.16), in: .capsule)
                    .overlay { Capsule().strokeBorder(VocabLook.gold.opacity(0.6), lineWidth: 1.5) }
                    .shadow(color: VocabLook.gold.opacity(0.6), radius: 12)
                    .transition(.scale(scale: 1.8).combined(with: .opacity))
                }
                HStack(spacing: 8) {
                    Image(systemName: "timer")
                    Text("\(VocabRules.clock(ms)) · \(ReadingRules.pace(ms: ms, level: level))")
                        .monospacedDigit()
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .transition(.move(edge: .bottom).combined(with: .opacity))

                Button {
                    sound.play(.flip)
                    withAnimation(.smooth(duration: 0.4)) { stage = .chest }
                } label: {
                    HStack(spacing: 10) {
                        VocabChestIcon(look: chest.look, size: 30)
                        Text("Open your \(chest.look.name.lowercased())")
                    }
                    .font(.title3.weight(.heavy))
                    .frame(maxWidth: 420)
                    .frame(height: 48)
                }
                .buttonStyle(.glassProminent)
                .tint(TuttlesLook.accent)
                .keyboardShortcut(.defaultAction)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: Running it

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(hurry ? seconds * 0.3 : seconds))
    }

    private func run() async {
        tileShakes = Array(repeating: 0, count: total)
        guard !settled else { return }
        sound.prepare()
        guard !still else {
            turned = total
            tally = correct
            stage = .scored
            return
        }
        try? await Task.sleep(for: .seconds(0.05))
        withAnimation { stage = .rolling }
        await pause(0.55)
        sound.play(.land)
        await pause(0.25)

        // The roll, while it's "marked".
        withAnimation(.smooth) { stage = .marking }
        sound.play(.drum)
        await pause(1.5)

        for index in 0..<total {
            guard !Task.isCancelled else { return }
            sound.play(.flip, volume: 0.8)
            withAnimation(.spring(duration: 0.5, bounce: 0.35)) { turned = index + 1 }
            await pause(0.2)
            if rights[index] {
                withAnimation(.snappy) { tally += 1 }
                sound.play(.right(min(VocabChestSound.Sound.coinSteps - 1, tally - 1)))
                sparks.append(Spark(tile: index, start: Date()))
            } else {
                sound.play(.wrong)
                withAnimation(.linear(duration: 0.4)) { tileShakes[index] += 1 }
                flashTint = Color(red: 0.9, green: 0.1, blue: 0.1)
                flash = 0.18
                withAnimation(.easeOut(duration: 0.4)) { flash = 0 }
            }
            await pause(0.5)
        }
        await pause(0.35)

        // The score lands.
        sound.play(.slam)
        flashTint = .white
        flash = 0.9
        withAnimation(.spring(duration: 0.55, bounce: 0.45)) { stage = .slammed }
        withAnimation(.linear(duration: 0.5)) { shake += 1 }
        withAnimation(.easeOut(duration: 0.7)) { flash = 0 }
        try? await Task.sleep(for: .seconds(0.45))
        sound.play(chest == .gold ? .fanfare : .counted)
        try? await Task.sleep(for: .seconds(0.6))
        withAnimation(.spring(duration: 0.5, bounce: 0.4)) { stage = .scored }
    }
}
