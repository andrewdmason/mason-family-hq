import SwiftUI

// Times tables' screens: the grid that fills in as facts are learned, with
// the day's five minutes; a round, typed answers with every miss taught and
// put right before moving on; and the dash, sixty seconds of the facts already
// learned against their own best.

struct TimesHomeView: View {
    @Environment(ChatStore.self) private var store
    @State private var playing: Playing?
    @State private var opened: TimesFact?
    private let times = TimesStore.shared

    private enum Playing: Identifiable {
        case round, dash
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PracticeTodayCard(practice: times)
                TimesGridCard(known: times.known) { opened = $0 }
                dash
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            PracticeButton("Practice") { playing = .round }
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle("Times Tables")
        .kidUsing(store.actingKid)
        .task { open() }
        .cover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } }), onDismiss: send) {
            switch playing {
            case .round: TimesRoundView { playing = nil }
            case .dash: TimesDashView { playing = nil }
            case nil: EmptyView()
            }
        }
        .sheet(item: $opened) { fact in
            TimesFactSheet(fact: fact, known: times.known[fact.id]) { opened = nil }
        }
    }

    private func open() {
        if store.isDemo {
            if times.known.isEmpty { times.openEmpty(known: CommandLine.arguments.contains("--times-new") ? [:] : DemoTimes.known, best: 17) }
            // For trying it out: straight into a round or a dash.
            if CommandLine.arguments.contains("--times-start") { playing = .round }
            if CommandLine.arguments.contains("--times-dash") { playing = .dash }
            return
        }
        if let owner = store.ownerID { times.open(for: owner) }
        send()
    }

    private func send() { Task { await times.send(store) } }

    private var dash: some View {
        let ready = TimesRules.ready(times.known).count
        let open = ready >= TimesRules.dashNeeds
        return Button { playing = .dash } label: {
            HStack(spacing: 14) {
                Image(systemName: open ? "bolt.fill" : "lock.fill").font(.title2)
                    .foregroundStyle(open ? TuttlesLook.accent : .secondary)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("60-second dash").font(.headline)
                    Text(!open ? "Opens when \(TimesRules.dashNeeds) facts are green. You have \(ready)."
                         : times.best > 0 ? "Your best is \(times.best). Beat it." : "How many can you get? Only facts you've learned.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if open { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
            }
            .padding(18)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .vocabGlass(radius: 22)
        .disabled(!open)
    }
}

// MARK: - The grid

enum TimesLook {
    static func fill(_ standing: TimesKnown.Standing) -> Color {
        switch standing {
        case .new: Color.primary.opacity(0.06)
        case .learning: VocabLook.amber.opacity(0.55)
        case .nearly: VocabLook.right.opacity(0.38)
        case .known: Color(red: 0.13, green: 0.50, blue: 0.31)
        }
    }
    static func name(_ standing: TimesKnown.Standing) -> String {
        switch standing {
        case .new: "Not met yet"
        case .learning: "Learning"
        case .nearly: "Nearly"
        case .known: "Known"
        }
    }
}

/// Every fact in its place, 2 to 12 each way: the answer shows once it's nearly known.
struct TimesGrid: View {
    let standing: (TimesFact) -> TimesKnown.Standing
    var open: ((TimesFact) -> Void)? = nil

    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            GridRow {
                header("×")
                ForEach(TimesFact.numbers, id: \.self) { header("\($0)") }
            }
            .accessibilityHidden(true)
            ForEach(TimesFact.numbers, id: \.self) { row in
                GridRow {
                    header("\(row)").accessibilityHidden(true)
                    ForEach(TimesFact.numbers, id: \.self) { column in cell(row, column) }
                }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity).frame(minHeight: 18)
    }

    private func cell(_ row: Int, _ column: Int) -> some View {
        let fact = TimesFact(row, column)
        let standing = standing(fact)
        return RoundedRectangle(cornerRadius: 5)
            .fill(TimesLook.fill(standing))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if standing.rawValue >= TimesKnown.Standing.nearly.rawValue {
                    Text("\(fact.product)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                        .fontWidth(.condensed)
                        .foregroundStyle(standing == .known ? .white : .primary)
                }
            }
            .contentShape(.rect)
            .onTapGesture { open?(fact) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row) times \(column), \(TimesLook.name(standing))")
            .accessibilityAddTraits(open == nil ? [] : .isButton)
    }
}

private struct TimesGridCard: View {
    let known: [String: TimesKnown]
    let open: (TimesFact) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your grid").font(.title2.weight(.bold))
                Spacer()
                Text("\(TimesRules.count(known)) of \(TimesFact.all.count) known")
                    .font(.headline).monospacedDigit().foregroundStyle(.secondary)
            }
            TimesGrid(standing: { known[$0.id]?.standing ?? .new }, open: open)
            HStack(spacing: 14) {
                ForEach([TimesKnown.Standing.learning, .nearly, .known], id: \.self) { s in
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 3).fill(TimesLook.fill(s)).frame(width: 12, height: 12)
                        Text(TimesLook.name(s))
                    }
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            Text("Get one right, fast, on different days and it turns solid green. 7 × 8 and 8 × 7 count as one.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .vocabGlass(radius: 24)
    }
}

/// One fact, opened from the grid.
private struct TimesFactSheet: View {
    let fact: TimesFact
    let known: TimesKnown?
    let close: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("\(fact.name) = \(fact.product)")
                        .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    TimesTrickView(trick: fact.trick)
                    if let known, known.seen > 0 {
                        Text("\(TimesLook.name(known.standing)). Asked \(known.seen) time\(known.seen == 1 ? "" : "s"), missed \(known.missed).")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", action: close) } }
        }
        .modifier(PracticeClocked(practice: TimesStore.shared))
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 440)
        #endif
    }
}

/// How to work a fact out, with the dots it's about.
private struct TimesTrickView: View {
    let trick: TimesFact.Trick
    var dots: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(trick.text).font(.title3).fixedSize(horizontal: false, vertical: true)
            // The long side across, so the dots come out big; the split goes with the table's side.
            let sideways = trick.rows > trick.columns
            let down = min(trick.rows, trick.columns), across = max(trick.rows, trick.columns)
            let split = trick.split ?? trick.rows
            let size = min(dots / CGFloat(down), 280 / CGFloat(across), 24)
            VStack(spacing: size * 0.25) {
                ForEach(0..<down, id: \.self) { row in
                    HStack(spacing: size * 0.25) {
                        ForEach(0..<across, id: \.self) { column in
                            Circle()
                                .fill((sideways ? column : row) < split ? TuttlesLook.accent : VocabLook.amber)
                                .frame(width: size * 0.75, height: size * 0.75)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(down) rows of \(across) dots")
        }
    }
}

// MARK: - Answering

/// The number keys, big enough for thumbs. On the Mac the keyboard does it too.
private struct TimesPad: View {
    let press: (Character) -> Void
    let delete: () -> Void
    let enter: () -> Void

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(["123", "456", "789"], id: \.self) { row in
                GridRow { ForEach(Array(row), id: \.self) { digit($0) } }
            }
            GridRow {
                key("Delete", action: delete) { Image(systemName: "delete.left") }
                digit("0")
                key("Enter", action: enter) { Image(systemName: "return") }
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private func digit(_ c: Character) -> some View {
        key(String(c)) { press(c) } label: { Text(String(c)) }
    }

    private func key(_ name: String, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            label()
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity).frame(height: 52)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .vocabGlass(radius: 16)
        .accessibilityLabel(name)
    }
}

/// The digits typed so far, and when they make an answer: as soon as there are
/// as many as the answer has, or on Enter.
private struct TimesTyped {
    var digits = ""
    var value: Int? { Int(digits) }

    mutating func press(_ c: Character, for answer: Int) -> Int? {
        guard digits.count < 3 else { return nil }
        digits.append(c)
        return digits.count >= String(answer).count ? value : nil
    }
}

private extension View {
    /// Typing on a real keyboard.
    func timesKeys(_ press: @escaping (Character) -> Void, delete: @escaping () -> Void, enter: @escaping () -> Void) -> some View {
        modifier(TimesKeys(press: press, delete: delete, enter: enter))
    }
}

private struct TimesKeys: ViewModifier {
    let press: (Character) -> Void
    let delete: () -> Void
    let enter: () -> Void
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
            .onKeyPress(phases: .down) { key in
                if key.key == .return { enter(); return .handled }
                if key.key == .delete || key.key == .deleteForward { delete(); return .handled }
                guard let c = key.characters.first, ("0"..."9").contains(c) else { return .ignored }
                press(c)
                return .handled
            }
    }
}

/// "7 × 8 = 56", with what they've typed where the answer goes.
private struct TimesQuestion: View {
    let card: TimesCard
    let typed: String
    var color: Color = .primary
    var size: CGFloat = 56

    var body: some View {
        HStack(spacing: size * 0.2) {
            Text("\(card.left) ×")
            if card.form == .factor { box } else { Text("\(card.right)") }
            Text("=")
            if card.form == .factor { Text("\(card.fact.product)") } else { box }
        }
        .font(.system(size: size, weight: .bold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.spoken)\(typed.isEmpty ? "" : ". \(typed)")")
    }

    private var box: some View {
        Text(typed.isEmpty ? " " : typed)
            .foregroundStyle(color)
            .frame(minWidth: size * (card.answer >= 100 ? 1.95 : 1.4))
            .background(alignment: .bottom) { Capsule().fill(color.opacity(0.5)).frame(height: 4) }
    }
}

private struct TimesTop<Middle: View>: View {
    let close: () -> Void
    @ViewBuilder let middle: Middle

    var body: some View {
        HStack(spacing: 14) {
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .font(.headline)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .keyboardShortcut(.cancelAction)
            middle
            PracticeClockLabel(practice: TimesStore.shared)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
}

// MARK: - A round

struct TimesRoundView: View {
    let close: () -> Void
    @State private var round = TimesRound(day: MathStore.day())
    @State private var dice = Dice()
    @State private var card: TimesCard?
    @State private var typed = TimesTyped()
    @State private var shownAt = Date.now
    /// What they answered wrong; nil inside when they said they don't know it.
    @State private var miss: Miss?
    @State private var solved = false
    @State private var answered = 0
    @State private var right = 0
    @State private var missed: [TimesFact] = []
    @State private var before: [String: TimesKnown] = [:]
    private let times = TimesStore.shared

    private struct Miss: Equatable { let gave: Int? }

    var body: some View {
        VStack(spacing: 0) {
            TimesTop(close: close) {
                ProgressView(value: min(Double(answered), Double(TimesRules.roundSize)), total: Double(TimesRules.roundSize))
                    .tint(TuttlesLook.accent)
                    .accessibilityLabel("\(answered) answered")
            }
            if let card { asking(card) } else { summary }
        }
        .background { VocabBackdrop(mood: card == nil ? .done : solved ? .right : miss != nil ? .miss : .calm) }
        .animation(.snappy(duration: 0.2), value: miss)
        .animation(.snappy(duration: 0.2), value: solved)
        .modifier(PracticeClocked(practice: times))
        .onAppear { if card == nil, answered == 0 { start() } }
    }

    private func start() {
        round = TimesRound(day: MathStore.day())
        before = times.known
        answered = 0
        right = 0
        missed = []
        next()
    }

    private func next() {
        typed = TimesTyped()
        miss = nil
        solved = false
        card = round.next(times.known, using: &dice)
        shownAt = .now
    }

    private func asking(_ card: TimesCard) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    TimesQuestion(card: card, typed: typed.digits, color: solved ? VocabLook.rightText : .primary, size: miss == nil ? 60 : 44)
                        .padding(.top, miss == nil ? 60 : 8)
                    if let miss { teach(card, miss) }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .vocabColumn()
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            if miss == nil {
                Button("I don't know") { check(card, nil) }
                    .font(.headline)
                    .padding(.vertical, 8)
                    .disabled(solved)
            }
            TimesPad { press($0) } delete: { delete() } enter: { enter() }
        }
        .timesKeys { press($0) } delete: { delete() } enter: { enter() }
    }

    private func teach(_ card: TimesCard, _ miss: Miss) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(card.solved).font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
            if let gave = miss.gave, let why = card.why(gave) {
                Text(why).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            TimesTrickView(trick: card.fact.trick, dots: 110)
            Text("Now you: type \(card.answer).").font(.headline).foregroundStyle(TuttlesLook.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .vocabGlass(radius: 22)
    }

    private func press(_ c: Character) {
        guard let card, !solved else { return }
        if let answer = typed.press(c, for: card.answer) { check(card, answer) }
    }

    private func delete() {
        guard !solved, !typed.digits.isEmpty else { return }
        typed.digits.removeLast()
    }

    private func enter() {
        guard let card, !solved, let answer = typed.value else { return }
        check(card, answer)
    }

    private func check(_ card: TimesCard, _ answer: Int?) {
        guard !solved else { return }
        let good = answer == card.answer
        if miss != nil {
            // Copying it out: right moves on, anything else tries again.
            times.touch()
            if good { settle(after: 0.6) } else { typed = TimesTyped() }
            return
        }
        times.touch()
        times.answered(card, right: good, ms: Int(Date.now.timeIntervalSince(shownAt) * 1000))
        round.answered(card, right: good)
        answered += 1
        if good {
            right += 1
            settle(after: 0.45)
        } else {
            if !missed.contains(card.fact) { missed.append(card.fact) }
            miss = Miss(gave: answer)
            typed = TimesTyped()
        }
    }

    /// A moment to see it's right, then on.
    private func settle(after seconds: Double) {
        solved = true
        let at = answered
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if answered == at, solved { next() }
        }
    }

    private var summary: some View {
        let known = times.known
        let risen = TimesFact.all.filter { (known[$0.id]?.standing.rawValue ?? 0) >= 2 && (known[$0.id]?.standing.rawValue ?? 0) > (before[$0.id]?.standing.rawValue ?? 0) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(right) of \(answered)").font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(risen.isEmpty ? "right" : "right, and \(risen.count) more green on your grid").font(.title3).foregroundStyle(.secondary)
                }
                TimesGrid(standing: { known[$0.id]?.standing ?? .new })
                    .padding(16)
                    .vocabGlass(radius: 24)
                if !missed.isEmpty {
                    Text("Coming back next time").font(.title3.weight(.semibold))
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(missed) { Text("\($0.name) = \($0.product)") }
                    }
                    .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                }
                PracticeTodayCard(practice: times)
            }
            .padding(20)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                PracticeButton("Another round") { times.touch(); start() }
                Button("Done", action: close).font(.headline).padding(.bottom, 10)
            }
        }
    }
}

// MARK: - The dash

struct TimesDashView: View {
    let close: () -> Void
    @State private var dice = Dice()
    @State private var facts: [TimesFact] = []
    @State private var recent: [TimesFact] = []
    @State private var card: TimesCard?
    @State private var typed = TimesTyped()
    @State private var ends: Date?
    @State private var right = 0
    /// The right answer to the one just missed, up for a moment.
    @State private var showing: String?
    @State private var missed: [TimesFact] = []
    @State private var over = false
    @State private var isBest = false
    @State private var bestBefore = 0
    private let times = TimesStore.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            TimesTop(close: close) { Spacer() }
            if over { summary } else if let card, let ends { racing(card, ends) } else { ready }
        }
        .background { VocabBackdrop(mood: over ? .done : showing != nil ? .miss : .calm) }
        .modifier(PracticeClocked(practice: times))
        // Leaving the app stops the race: it doesn't count.
        .onChange(of: phase) { _, phase in if phase == .background, !over { ends = nil; card = nil } }
        .task(id: ends) {
            guard let ends else { return }
            try? await Task.sleep(for: .seconds(max(0, ends.timeIntervalSinceNow)))
            if !Task.isCancelled { finish() }
        }
    }

    private var ready: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "bolt.fill").font(.system(size: 54)).foregroundStyle(TuttlesLook.accent)
            Text("60 seconds").font(.largeTitle.weight(.bold))
            Text(times.best > 0 ? "Your best is \(times.best)." : "Only facts you've learned. Go fast.").font(.title3).foregroundStyle(.secondary)
            Spacer()
            PracticeButton("Go", action: start)
        }
    }

    private func start() {
        facts = TimesRules.ready(times.known)
        guard !facts.isEmpty else { return close() }
        right = 0
        missed = []
        recent = []
        over = false
        showing = nil
        bestBefore = times.best
        next()
        ends = Date.now.addingTimeInterval(Double(TimesRules.dashSeconds))
    }

    private func next() {
        let choices = facts.filter { !recent.suffix(min(5, facts.count - 1)).contains($0) }
        let fact = dice.pick(choices.isEmpty ? facts : choices)
        recent.append(fact)
        typed = TimesTyped()
        showing = nil
        card = TimesCard(fact, flipped: dice.int(0...1) == 1)
    }

    private func racing(_ card: TimesCard, _ ends: Date) -> some View {
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let left = max(0, ends.timeIntervalSince(context.date))
                HStack {
                    Text("\(right)").contentTransition(.numericText()).accessibilityLabel("\(right) right")
                    Spacer()
                    Text("\(Int(left.rounded(.up)))").foregroundStyle(left <= 10 ? VocabLook.wrong : .secondary)
                        .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
                }
                .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                .padding(.horizontal, 28)
            }
            Spacer()
            TimesQuestion(card: card, typed: typed.digits, size: 60).padding(.horizontal, 20)
            Text(showing ?? " ").font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(VocabLook.wrong).padding(.top, 18)
            Spacer()
            TimesPad { press($0) } delete: { if !typed.digits.isEmpty { typed.digits.removeLast() } } enter: { if let v = typed.value { check(v) } }
        }
        .vocabColumn()
        .timesKeys { press($0) } delete: { if !typed.digits.isEmpty { typed.digits.removeLast() } } enter: { if let v = typed.value { check(v) } }
    }

    private func press(_ c: Character) {
        guard let card, showing == nil else { return }
        if let answer = typed.press(c, for: card.answer) { check(answer) }
    }

    private func check(_ answer: Int) {
        guard let card, showing == nil, !over else { return }
        times.touch()
        let good = answer == card.answer
        times.dashed(card.fact, right: good)
        if good {
            withAnimation(.snappy) { right += 1 }
            next()
            return
        }
        if !missed.contains(card.fact) { missed.append(card.fact) }
        showing = card.solved
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            if showing != nil, !over { next() }
        }
    }

    private func finish() {
        guard !over, ends != nil else { return }
        isBest = times.finishDash(right)
        over = true
        ends = nil
        card = nil
    }

    private var summary: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(right)").font(.system(size: 72, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(isBest ? (bestBefore > 0 ? "right. That beats your best of \(bestBefore)." : "right. That's the one to beat.")
                         : "right. Your best is \(times.best).")
                        .font(.title3).foregroundStyle(isBest ? VocabLook.rightText : .secondary)
                }
                if !missed.isEmpty {
                    Text("Missed").font(.title3.weight(.semibold))
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(missed) { Text("\($0.name) = \($0.product)") }
                    }
                    .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                }
                PracticeTodayCard(practice: times)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                PracticeButton("Go again") { times.touch(); start() }
                Button("Done", action: close).font(.headline).padding(.bottom, 10)
            }
        }
    }
}

/// Some way in, for `--demo`: the easy tables known, a few being learned.
@MainActor
enum DemoTimes {
    static var known: [String: TimesKnown] {
        let day = MathStore.day()
        return Dictionary(uniqueKeysWithValues: TimesFact.all.prefix(38).enumerated().map { i, fact in
            let stage = i < 20 ? 3 : i < 30 ? 2 : 1
            return (fact.id, TimesKnown(stage: stage, seen: 6, missed: stage == 1 ? 1 + i % 4 : 0, due: day, moved: VocabDay.add(day, -1), at: i))
        })
    }
}
