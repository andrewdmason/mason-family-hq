import SwiftUI

// Times tables' screens: the falling game's way in (the game itself is
// TimesFallView.swift) with a level to start at; the grid that fills in as
// facts are learned, with what the day asks for; and practice, typed answers
// with no clock and every miss taught and put right before moving on.

struct TimesHomeView: View {
    @Environment(ChatStore.self) private var store
    @State private var playing: Playing?
    @State private var opened: TimesFact?
    @State private var start = 1
    private let times = TimesStore.shared

    private enum Playing: Identifiable {
        case game, round
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TimesTodayCard()
                TimesStartCard(start: $start)
                practice
                TimesGridCard(known: times.known) { opened = $0 }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            PracticeButton("Play at level \(start)") {
                times.start = start
                playing = .game
            }
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle("Times Tables")
        .kidUsing(store.actingKid)
        .toolbar { ToolbarItem(placement: .primaryAction) { HousePurse(inBar: true) } }
        .task { open() }
        .cover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } }), onDismiss: send) {
            switch playing {
            case .round: TimesRoundView { playing = nil }
            case .game: TimesFallView(level: start) { playing = nil }
            case nil: EmptyView()
            }
        }
        .sheet(item: $opened) { fact in
            TimesFactSheet(fact: fact, known: times.known[fact.id]) { opened = nil }
        }
    }

    private func open() {
        // The purse its coins go in.
        store.openHouse()
        defer { start = min(max(times.start, TimesLevels.starts.lowerBound), TimesLevels.starts.upperBound) }
        if store.isDemo {
            times.openDemo(DemoFamily.using(store))
            if store.plan == nil { Task { await store.refreshPlan() } }
            // For trying it out: straight into a game or practice.
            if CommandLine.arguments.contains("--times-start") { playing = .round }
            if let at = CommandLine.arguments.firstIndex(of: "--times-play") {
                times.start = CommandLine.arguments.dropFirst(at + 1).first.flatMap { Int($0) } ?? 1
                start = times.start
                playing = .game
            }
            return
        }
        if let owner = store.ownerID { times.open(for: owner) }
        // What the day asks for, when they came straight here.
        if store.plan == nil { Task { await store.refreshPlan() } }
        send()
    }

    private func send() { Task { await times.send(store) } }

    private var practice: some View {
        Button { playing = .round } label: {
            HStack(spacing: 14) {
                Image(systemName: "tortoise.fill").font(.title2).foregroundStyle(TuttlesLook.accent).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Practice first").font(.headline)
                    Text("No clock. It shows you how to get the ones you miss.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(18)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .vocabGlass(radius: 22)
    }
}

private extension ChatStore {
    /// What today asks for of Times Tables. Nil when it asks for none: they know them all, or it's a parent.
    var timesToday: StudyItem? { asParent ? nil : studyToday(MathStore.day())?.items.first { $0.kind == "times" } }
}

/// The day's right answers, when it asks for some.
struct TimesTodayCard: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        if let item = store.timesToday {
            HStack(spacing: 14) {
                StudyMark(item: item)
                Text(item.met ? "Done for today" : "\(item.amount) of \(item.goal) right today").font(.headline).monospacedDigit()
                Spacer(minLength: 0)
            }
            .padding(18)
            .vocabGlass(radius: 22)
            .accessibilityElement(children: .combine)
        }
    }
}

/// The same, small, at the top of a game or a round.
struct TimesTodayLabel: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        if let item = store.timesToday {
            HStack(spacing: 4) {
                if item.met { Image(systemName: "checkmark.circle.fill") }
                Text("\(min(item.amount, item.goal)) of \(item.goal)").monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(item.met ? VocabLook.rightText : .secondary)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today, \(item.amount) of \(item.goal) right")
        }
    }
}

/// The falling game: how it goes, their best, and the level to start at.
private struct TimesStartCard: View {
    @Binding var start: Int
    private let times = TimesStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Don't let them land").font(.title2.weight(.bold))
                    Text("Type each answer before it hits Tuttles. Faster is worth more.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if times.best > 0 {
                        Text("Your best: \(times.best.formatted())").font(.headline).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
                Image("Tuttles\((start - 1) % 10 + 1)").resizable().scaledToFit().frame(width: 76, height: 92).accessibilityHidden(true)
            }
            Text("Start at level").font(.subheadline.weight(.semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(TimesLevels.starts, id: \.self) { level in
                    Button { start = level } label: {
                        Text("\(level)")
                            .font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                            .foregroundStyle(level == start ? .white : .primary)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(level == start ? AnyShapeStyle(TuttlesLook.accent) : AnyShapeStyle(.primary.opacity(0.07)), in: .rect(cornerRadius: 12))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Level \(level)")
                    .accessibilityAddTraits(level == start ? .isSelected : [])
                }
            }
            Text("\(start == 1 ? "" : start <= 8 ? "Adds " : "")\(TimesLevels.name(start)).\(start == 1 ? "" : " Every answer is worth \(start) times as much.")")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(TimesPay.least) points or more wins coins. \(TimesPay.gemPoints.formatted()) wins a gem, once a day.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .vocabGlass(radius: 24)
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
            TimesSpeedsButton(title: "Average times", ms: known.filter { $0.value.seen > 0 }.mapValues(\.ms))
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
            Text("Get one right in under \(TimesRules.quickMs / 1000) seconds on different days and it turns solid green. 7 × 8 and 8 × 7 count as one.")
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
                        Text("\(TimesLook.name(known.standing)). Asked \(known.seen) time\(known.seen == 1 ? "" : "s"), missed \(known.missed).\(known.ms > 0 ? " Takes you about \((Double(known.ms) / 1000).formatted(.number.precision(.fractionLength(1)))) seconds." : "")")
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
struct TimesTrickView: View {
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
struct TimesPad: View {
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

extension View {
    /// Typing on a real keyboard.
    func timesKeys(_ press: @escaping (Character) -> Void, delete: @escaping () -> Void, enter: @escaping () -> Void) -> some View {
        modifier(TimesKeys(press: press, delete: delete, enter: enter))
    }
}

private struct TimesKeys: ViewModifier {
    let press: (Character) -> Void
    let delete: () -> Void
    let enter: () -> Void

    #if os(macOS)
    @State private var monitor: Any?

    /// Heard whatever has the focus, as the other games' keys are (GameKeyMonitor): there's no pad to
    /// fall back on in the falling game.
    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                          !(event.window?.firstResponder is NSText), event.window?.attachedSheet == nil else { return event }
                    let code = event.keyCode, c = event.charactersIgnoringModifiers?.first
                    return MainActor.assumeIsolated {
                        if code == 36 || code == 76 { enter(); return true }
                        if code == 51 || code == 117 { delete(); return true }
                        guard let c, ("0"..."9").contains(c) else { return false }
                        if !event.isARepeat { press(c) }
                        return true
                    } ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
    #else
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
    #endif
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

struct TimesTop<Middle: View>: View {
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
            TimesTodayLabel()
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
                TimesTodayCard()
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

/// Some way in, for `--demo`: the easy tables known, a few being learned.
@MainActor
enum DemoTimes {
    /// Oscar has a way to go; Sebastian has most of them.
    static func known(_ level: VocabLevel) -> [String: TimesKnown] {
        let day = MathStore.day(), done = level == .lower ? 20 : 50, met = level == .lower ? 38 : 66
        return Dictionary(uniqueKeysWithValues: TimesFact.all.prefix(met).enumerated().map { i, fact in
            let stage = i < done ? 3 : i < done + 10 ? 2 : 1
            return (fact.id, TimesKnown(stage: stage, seen: 6, missed: stage == 1 ? 1 + i % 4 : 0, due: day, moved: VocabDay.add(day, -1),
                                       ms: [5200, 4100, 2900, 1700][stage == 3 ? 3 : stage == 2 ? 2 : i % 2] + i * 37 % 600, at: i))
        })
    }

    static func board(_ who: DemoFamily.Kid) -> TimesBoard {
        let now = Int(Date.now.timeIntervalSince1970 * 1000), day = 86_400_000
        func game(_ n: Int, _ kid: DemoFamily.Kid, _ points: Int, _ ago: Int) -> TimesTopGame {
            TimesTopGame(id: UUID(uuidString: "00000000-0000-0000-0001-00000000000\(n)")!, name: kid.name, me: kid.id == who.id, points: points, at: now - ago)
        }
        let today = [game(1, DemoFamily.sebastian, 1_140, 2_000), game(2, DemoFamily.oscar, 620, 1_000)]
        return TimesBoard(today: today, all: [game(3, DemoFamily.sebastian, 1_720, 2 * day), game(4, DemoFamily.oscar, 1_310, day)] + today)
    }

    /// What a day asks for, as the website works it out (timesGoal in src/lib/tuttles/times.ts).
    static func goal(_ level: VocabLevel, _ known: [String: TimesKnown]) -> Int {
        let all = TimesFact.all.count, left = all - TimesRules.count(known)
        return left <= 3 ? 0 : max(10, Int((Double((level == .lower ? 40 : 25) * left) / Double(all) / 5).rounded()) * 5)
    }
}
