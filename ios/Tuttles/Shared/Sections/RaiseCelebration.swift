import SwiftUI

// A likely stanine's gone up (Raise.swift), and the whole app stops for it. The
// nine stanines stand as a staircase with the ones they had lit; a drumroll,
// they shake, and the light runs up the stairs to where they are now. Then the
// new number lands, with fireworks and a fanfare longer than any of the games
// has, and the coins and the gem come out of the top step.
//
// It's been paid by the time this opens, so nothing rides on watching it. With
// Reduce Motion it's the number, the pay and the fanfare.

struct RaiseCelebration: View {
    let raise: Raise
    let done: () -> Void
    /// Everything as it ends up, for a picture drawn without a window (Mac/DebugRender.swift).
    var finished = false

    private enum Stage: Int, Comparable {
        case standing, rolling, raised, paid, over
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var stage = Stage.standing
    @State private var risen = false
    /// The light's got this far up the stairs.
    @State private var lit = 0
    @State private var tremble = 0
    @State private var tension = 0.0
    @State private var jolt = 0
    @State private var flash = 0.0
    @State private var ring = false
    @State private var poured: Date?
    @State private var banked = 0
    @State private var gemOut = false
    @State private var began = Date()
    @Environment(\.accessibilityReduceMotion) private var still
    private var sound: VocabChestSound { .shared }

    /// Coins to be seen flying: the count goes up by several with each.
    private static let flying = 50
    private static let blue = Color(red: 0.24, green: 0.56, blue: 1.0)

    private func at(_ least: Stage) -> Bool { finished || stage >= least }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let wide = min(size.width - 40, 560)
            let tall = size.height * 0.27
            let base = size.height * 0.68
            let step = wide / 9
            // The top of the highest step that's theirs.
            let top = CGPoint(x: size.width / 2 - wide / 2 + step * (CGFloat(raise.to.high) - 0.5), y: base - tall * Self.height(raise.to.high) - 10)
            let purse = CGPoint(x: size.width / 2, y: size.height * 0.77)
            ZStack {
                backdrop(size)
                if !still, at(.raised) {
                    VocabChestLight(tint: Self.blue, centre: CGPoint(x: size.width / 2, y: size.height * 0.27), open: true)
                        .transition(.opacity)
                    RaiseFireworks(start: began, frozen: finished)
                }
                Circle()
                    .stroke(.white.opacity(0.9), lineWidth: ring ? 2 : 30)
                    .frame(width: 180, height: 180)
                    .scaleEffect(ring ? 8 : 0.3)
                    .opacity(ring || !at(.raised) || finished ? 0 : 1)
                    .position(top)
                    .allowsHitTesting(false)

                stairs(step: step, tall: tall)
                    .modifier(VocabShake(travel: 2 + 7 * tension, animatableData: CGFloat(tremble)))
                    .scaleEffect(1 + 0.05 * tension)
                    .position(x: size.width / 2, y: base - tall / 2)

                words(size)

                if let poured, !still {
                    VocabChestCoins(coins: Self.flying, from: top, to: purse, start: poured, big: true, tint: Self.blue)
                }
                pay.position(purse)

                if at(.over) {
                    Button(action: done) {
                        Text("Continue").font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                    }
                    .modifier(RaiseButton(plain: finished))
                    .keyboardShortcut(.defaultAction)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: 460)
                    .position(x: size.width / 2, y: size.height * 0.89)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                Color.white.opacity(flash).allowsHitTesting(false)
                if at(.raised), !finished { VocabConfetti() }
            }
            .modifier(VocabShake(travel: 14, animatableData: CGFloat(jolt)))
        }
        // (Behind it all, for the edges as it shakes.)
        .background(Color(red: 0.02, green: 0.02, blue: 0.08))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(trigger: tremble) { _, _ in .impact(weight: .medium, intensity: 0.3 + 0.7 * tension) }
        .sensoryFeedback(.impact(weight: .heavy), trigger: jolt)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.6), trigger: banked)
        .sensoryFeedback(trigger: stage) { _, now in now == .over ? .success : nil }
        .task { if !finished { await play() } }
        .onDisappear { sound.rest() }
    }

    // MARK: What's in it

    private func backdrop(_ size: CGSize) -> some View {
        ZStack {
            Color(red: 0.02, green: 0.02, blue: 0.08)
            RadialGradient(colors: [Self.blue.opacity(at(.raised) ? 0.6 : 0.18 + 0.3 * tension), Color.purple.opacity(at(.raised) ? 0.28 : 0.06), .clear],
                           center: UnitPoint(x: 0.5, y: 0.35), startRadius: 10, endRadius: max(size.width, size.height) * 0.7)
        }
    }

    /// How tall a stanine's step is, of the tallest.
    private static func height(_ n: Int) -> CGFloat { 0.24 + 0.76 * CGFloat(n - 1) / 8 }

    private func stairs(step: CGFloat, tall: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(1...9, id: \.self) { n in
                let raised = at(.raised)
                let theirs = raised ? (raise.to.low...raise.to.high).contains(n) : (raise.from.low...raise.from.high).contains(n)
                // The light running up, before it settles on what's theirs.
                let passing = !raised && n <= lit
                let gold = raised && theirs
                ZStack(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 9)
                        .fill(LinearGradient(colors: gold ? [.white, VocabLook.gold, VocabLook.gold.mix(with: .orange, by: 0.5)]
                                             : passing ? [.white, Self.blue]
                                             : theirs ? [Self.blue.mix(with: .white, by: 0.3), Self.blue.opacity(0.75)]
                                             : [.white.opacity(0.18), .white.opacity(0.07)],
                                             startPoint: .top, endPoint: .bottom))
                        .shadow(color: gold ? VocabLook.gold.opacity(0.9) : passing || theirs ? Self.blue.opacity(0.7) : .clear, radius: gold ? 16 : 9)
                    Text("\(n)")
                        .font(.system(size: min(24, step * 0.5), weight: .black, design: .rounded))
                        .foregroundStyle(gold ? Color(red: 0.4, green: 0.22, blue: 0) : .white.opacity(theirs || passing ? 1 : 0.4))
                        .padding(.top, 7)
                }
                .frame(width: step - 5, height: tall * Self.height(n))
                .scaleEffect(x: 1, y: risen || finished ? 1 : 0.01, anchor: .bottom)
                .animation(.spring(duration: 0.5, bounce: 0.4).delay(0.05 * Double(n)), value: risen)
                .frame(width: step)
            }
        }
        .frame(height: tall, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func words(_ size: CGSize) -> some View {
        VStack(spacing: 2) {
            Text(at(.raised) ? "Your \(raise.kind.shortName) score went up!" : raise.kind.shortName)
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .shadow(color: Self.blue, radius: 14)
                .opacity(risen || finished ? 1 : 0)
                .contentTransition(.opacity)
            if at(.raised) {
                VStack(spacing: -4) {
                    Text(raise.to.text)
                        .font(.system(size: min(150, size.height * 0.17), weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, VocabLook.gold], startPoint: .top, endPoint: .bottom))
                        .shadow(color: VocabLook.gold.opacity(0.8), radius: 26)
                    Text("Likely stanine")
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .transition(.scale(scale: 5).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 620)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(at(.raised) ? "Your \(raise.kind.name) score went up. Likely stanine \(raise.to.spoken)." : raise.kind.name)
        .position(x: size.width / 2, y: size.height * 0.235)
    }

    private var pay: some View {
        HStack(spacing: 26) {
            HStack(spacing: 8) {
                VocabCoin(size: 36)
                Text("+\(finished ? RaisePay.coins : banked)").contentTransition(.numericText(value: Double(banked)))
                    .foregroundStyle(LinearGradient(colors: [.white, VocabLook.gold], startPoint: .top, endPoint: .bottom))
            }
            .opacity(at(.paid) ? 1 : 0)
            HStack(spacing: 8) {
                Image(systemName: "diamond.fill")
                Text("+\(RaisePay.gems)")
            }
            .foregroundStyle(LinearGradient(colors: [.white, .cyan], startPoint: .top, endPoint: .bottom))
            .shadow(color: .cyan.opacity(0.8), radius: 14)
            .scaleEffect(gemOut || finished ? 1 : 4)
            .opacity(gemOut || finished ? 1 : 0)
        }
        .font(.system(size: 42, weight: .black, design: .rounded))
        .monospacedDigit()
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(RaisePay.coins) coins and \(RaisePay.gems) gem")
        .accessibilityHidden(!at(.paid))
    }

    // MARK: How it goes

    private func play() async {
        sound.prepare()
        sound.make(.triumph)
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        if still {
            risen = true
            stage = .paid
            banked = RaisePay.coins
            gemOut = true
            await wait(0.6)
            sound.play(.triumph)
            withAnimation { stage = .over }
            return
        }
        await wait(0.2)
        risen = true
        sound.play(.land)
        await wait(1.1)

        // The drumroll, shaking harder all the way.
        withAnimation { stage = .rolling }
        sound.play(.drum)
        for beat in 0..<16 {
            if beat == 5 { sound.play(.wind) }
            withAnimation(.linear(duration: 0.09)) {
                tremble += 1
                tension = Double(beat + 1) / 16
            }
            await wait(0.095)
        }
        // Up the stairs.
        for n in 1...raise.to.high {
            withAnimation(.easeOut(duration: 0.08)) { lit = n }
            sound.play(.right(min(VocabChestSound.Sound.coinSteps - 1, n * VocabChestSound.Sound.coinSteps / 10)), volume: 0.8)
            await wait(0.075 + 0.012 * Double(n))
        }
        guard !Task.isCancelled else { return }

        // And there it is.
        began = Date()
        sound.play(.slam)
        sound.play(.burst, volume: 0.7)
        flash = 1
        withAnimation(.spring(duration: 0.55, bounce: 0.45)) {
            stage = .raised
            tension = 0
        }
        withAnimation(.easeOut(duration: 0.8)) { flash = 0 }
        withAnimation(.easeOut(duration: 1)) { ring = true }
        withAnimation(.linear(duration: 0.5)) { jolt += 1 }
        await wait(0.45)
        sound.play(.triumph)
        await wait(2.3)

        withAnimation { stage = .paid }
        let now = Date()
        poured = now
        for coin in 0..<Self.flying {
            let due = now.addingTimeInterval(VocabChestOpening.leaves(coin, of: Self.flying) + VocabChestOpening.thrown + VocabChestOpening.drawn)
            let left = due.timeIntervalSinceNow
            if left > 0 { await wait(left) }
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.15)) { banked = RaisePay.coins * (coin + 1) / Self.flying }
            if coin % 2 == 0 { sound.coin(coin, of: Self.flying) }
        }
        await wait(0.3)
        sound.play(.gem)
        flash = 0.5
        withAnimation(.spring(duration: 0.55, bounce: 0.55)) { gemOut = true }
        withAnimation(.easeOut(duration: 0.6)) { flash = 0 }
        await wait(0.5)
        withAnimation(.spring(duration: 0.5, bounce: 0.4)) { stage = .over }
    }
}

/// The glass can't be drawn without a window.
private struct RaiseButton: ViewModifier {
    let plain: Bool
    func body(content: Content) -> some View {
        if plain {
            content.buttonStyle(.plain).background(TuttlesLook.accent, in: .capsule)
        } else {
            content.buttonStyle(.glassProminent).tint(TuttlesLook.accent)
        }
    }
}

/// Rockets going up and bursting, for as long as it's on screen.
private struct RaiseFireworks: View {
    let start: Date
    /// A moment in the thick of it, for a picture.
    var frozen = false

    private static let colours: [Color] = [VocabLook.gold, .cyan, .pink, Color(red: 0.45, green: 1, blue: 0.55), .orange, Color(red: 0.75, green: 0.55, blue: 1)]
    private static let climb = 0.55, bloom = 1.7

    var body: some View {
        TimelineView(.animation(paused: frozen)) { timeline in
            Canvas { context, size in
                let t = frozen ? 3 : timeline.date.timeIntervalSince(start)
                context.blendMode = .plusLighter
                // One every fifth of a second to begin with, then every half.
                for rocket in 0..<400 {
                    let leaves = rocket < 14 ? Double(rocket) * 0.2 : 2.8 + Double(rocket - 14) * 0.5
                    let life = t - leaves
                    if life < 0 { break }
                    guard life < Self.climb + Self.bloom else { continue }
                    let to = CGPoint(x: (0.06 + 0.88 * VocabChestOpening.scatter(rocket, 41)) * size.width, y: (0.05 + 0.5 * VocabChestOpening.scatter(rocket, 42)) * size.height)
                    let colour = Self.colours[Int(VocabChestOpening.scatter(rocket, 43) * 5.99)]
                    if life < Self.climb {
                        let k = 1 - pow(1 - life / Self.climb, 2)
                        let y = size.height + (to.y - size.height) * k
                        var tail = Path()
                        tail.move(to: CGPoint(x: to.x, y: y))
                        tail.addLine(to: CGPoint(x: to.x, y: y + 46 * (1 - k) + 8))
                        context.stroke(tail, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        continue
                    }
                    let k = (life - Self.climb) / Self.bloom
                    let reach = (0.13 + 0.12 * VocabChestOpening.scatter(rocket, 44)) * min(size.width, size.height) * 1.3 * (1 - pow(1 - k, 3))
                    var stars = context
                    stars.opacity = 1 - k * k
                    let count = 30
                    for star in 0..<count {
                        let angle = Double(star) / Double(count) * 2 * .pi + Double(rocket)
                        // Two shells, one inside the other, both sagging as they die.
                        let r = reach * (star % 2 == 0 ? 1 : 0.6)
                        let p = CGPoint(x: to.x + cos(angle) * r, y: to.y + sin(angle) * r + 70 * k * k)
                        var trail = Path()
                        trail.move(to: p)
                        trail.addLine(to: CGPoint(x: to.x + cos(angle) * r * 0.8, y: to.y + sin(angle) * r * 0.8 + 60 * k * k))
                        stars.stroke(trail, with: .color(colour.opacity(0.5)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        let dot = 3.2 * (1 - 0.6 * k)
                        stars.fill(Path(ellipseIn: CGRect(x: p.x - dot, y: p.y - dot, width: dot * 2, height: dot * 2)), with: .color(star % 5 == 0 ? .white : colour))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
