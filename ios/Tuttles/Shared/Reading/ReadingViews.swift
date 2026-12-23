import MasonKit
import SwiftUI

// Reading's screens: the list of passages with one button for the next, and a
// passage being done, which has the window to itself: the passage down one
// side with the highlighter, the questions down the other, and the clock
// counting up at the top. Once every question is answered and it's marked,
// the same screen goes over the misses.
//
// A phone has no room for two sides: there the passage has the whole screen
// and the questions are in a panel over the bottom of it, pulled up to answer
// and down to read (ReadingPanel).

enum ReadingLook {
    #if os(macOS)
    static let stem = Font.system(size: 18, weight: .medium)
    static let choice = Font.system(size: 16)
    static let lesson = Font.system(size: 15)
    static let intro = Font.title3
    static let top: CGFloat = 28
    /// A day's circle in the last two weeks: fourteen have to fit across.
    static let day: CGFloat = 26
    #else
    static let stem = Font.headline
    static let choice = Font.body
    static let lesson = Font.callout
    static let intro = Font.subheadline
    static let top: CGFloat = 8
    static let day: CGFloat = 18
    #endif

    #if os(macOS)
    /// From the edges of the window to what's in it.
    static let edge: CGFloat = 20
    /// Which way the passage is from a question's lesson.
    static let toPassage = "arrow.left"
    static let choiceRoom: CGFloat = 13
    #else
    static let edge: CGFloat = 16
    static let toPassage = "arrow.up"
    /// Above and below a choice's words: tight, to see as many at once as there's room for.
    static let choiceRoom: CGFloat = 9
    /// The questions' panel: solid, as the passage runs on underneath it.
    static let panel = Color(light: Color(red: 0.96, green: 0.95, blue: 0.965), dark: Color(white: 0.21))
    #endif

    /// What the passage is read on: solid, so nothing shows through the words.
    static let paper = Color(light: Color(red: 0.995, green: 0.985, blue: 0.97), dark: Color(white: 0.15))
}

// MARK: - Reading, from the menu

/// Reading's first screen: their level's passages in order, the ones done
/// with how they went, and one button at the bottom for the next.
struct ReadingHomeView: View {
    @Environment(ChatStore.self) private var store
    @Environment(SideMenuState.self) private var menu: SideMenuState?
    @State private var level: VocabLevel?
    @State private var attempt: ReadingAttempt?
    /// The passages are being asked for.
    @State private var fetching = false
    private let reading = ReadingStore.shared

    var body: some View {
        Group {
            if let attempt {
                ReadingSessionView(attempt: attempt, finished: { result in
                    reading.record(result)
                    // So the Parent Dashboard counts it (ReadingStore.upload).
                    Task { await reading.upload(store) }
                }, close: { self.attempt = nil })
                    .id(attempt.id)
            } else if let level {
                list(level)
            } else {
                ProgressView("Opening Reading…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle(attempt == nil ? "Reading" : "")
        .kidUsing(store.actingKid)
        .task { await open() }
        // The passages as the website has them now; the list follows if they've changed.
        .task { await fetch() }
        // A passage has the whole window: the sidebar goes, as for a Math run.
        .onChange(of: attempt == nil) { _, closed in
            menu?.locked = !closed
            menu?.running = !closed
        }
        .onDisappear {
            menu?.locked = false
            menu?.running = false
        }
    }

    private func fetch() async {
        guard !fetching else { return }
        fetching = true
        await reading.refreshPassages(store)
        fetching = false
    }

    /// Whose passages these are and at which level: what this device already
    /// knows of them, or else what Vocab says.
    private func open() async {
        store.openHouse()
        if store.isDemo {
            reading.openEmpty()
            let lower = CommandLine.arguments.contains("--reading-lower")
            show(lower ? .lower : .middle)
            return
        }
        if let owner = store.ownerID {
            reading.open(for: owner)
            // Any done here before they were sent, or while there was no connection.
            Task { await reading.upload(store) }
            // And any done on their other device. The first time here that's
            // waited for, or they'd be given the first passage again; but not
            // for long, and the list follows when they do come.
            let refresh = { @MainActor in await reading.refreshResults(store) }
            await ReadingStore.wait(atMost: reading.isEmpty ? .seconds(3) : .zero, for: refresh)
        }
        // A parent as themselves can do either level, and starts at Lower:
        // that's the one with the real passages from the book.
        if store.asParent {
            show(.lower)
            return
        }
        if let known = MathStore.shared.level ?? store.vocab?.overview?.level {
            show(known)
            return
        }
        await store.refreshVocab()
        show(store.vocab?.overview?.level ?? MathStore.shared.level ?? .middle)
    }

    private func show(_ level: VocabLevel) {
        self.level = level
        // For trying it out: straight into the next passage, or one already marked with a miss in it.
        if CommandLine.arguments.contains("--reading-start") { start(level) }
        if CommandLine.arguments.contains("--reading-review"), let first = reading.passages(level).first {
            attempt = .sample(first, level: level, marked: true)
        }
    }

    private func start(_ level: VocabLevel) {
        guard let next = reading.next(level) else { return }
        attempt = ReadingAttempt(passage: next.passage, level: level, number: next.number)
    }

    /// The page: today's three (the goal) up top with the way into the next
    /// passage, the last two weeks under it, then the passages already done,
    /// to look over again. The ones still to come aren't listed: only how many.
    private func list(_ level: VocabLevel) -> some View {
        let passages = reading.passages(level)
        let next = reading.next(level)
        let today = MathStore.day()
        let todays = reading.done(on: today)
        let history = reading.history(level)
        let left = passages.filter { reading.result(for: $0.id) == nil }.count
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    #if os(macOS)
                    Text("Reading Comprehension")
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    #endif
                    Text("\(level.name). Three passages a day. On the test you get about \(VocabRules.clock(ReadingRules.paceMs(level))) for a passage and its \(ReadingRules.questions(level)) questions.")
                        .font(ReadingLook.intro)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.asParent {
                        Picker("Level", selection: Binding(get: { level }, set: { self.level = $0 })) {
                            Text(VocabLevel.lower.name).tag(VocabLevel.lower)
                            Text(VocabLevel.middle.name).tag(VocabLevel.middle)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 320)
                        .padding(.top, 8)
                    }
                }
                .padding(.top, ReadingLook.top)

                if !reading.needsPassages {
                    ReadingToday(todays: todays, next: next, left: left, today: today,
                                 perDay: reading.perDay, streak: reading.streak(today: today))
                }

                if !history.isEmpty {
                    Text("Done").font(.title3.weight(.semibold)).padding(.top, 4)
                    GlassEffectContainer(spacing: 10) {
                        VStack(spacing: 10) {
                            ForEach(history, id: \.passage) { result in
                                if let index = passages.firstIndex(where: { $0.id == result.passage }) {
                                    doneRow(passages[index], result: result, number: index + 1, level: level)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            Group {
                if reading.needsPassages {
                    VStack(spacing: 12) {
                        Text(fetching ? "Getting your passages. This can take a minute if the signal's weak."
                             : "Reading needs the internet once, to get your passages. After that it works without.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button { Task { await fetch() } } label: {
                            Group { if fetching { ProgressView() } else { Text("Try again") } }
                                .font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(TuttlesLook.accent)
                        .disabled(fetching)
                    }
                } else if next != nil {
                    Button { start(level) } label: {
                        Text(todays.count < ReadingRules.daily ? "Start passage \(todays.count + 1) of \(ReadingRules.daily) today" : "Read another passage")
                            .font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(TuttlesLook.accent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Text(passages.isEmpty ? "No passages yet." : "That's every passage for now.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .vocabColumn()
        }
    }

    /// A passage done: open it again to look it over.
    private func doneRow(_ passage: ReadingPassage, result: ReadingResult, number: Int, level: VocabLevel) -> some View {
        let chest = ReadingChest.earned(correct: result.correct, total: result.total)
        return Button {
            attempt = ReadingAttempt(passage: passage, level: level, number: number, result: result)
        } label: {
            HStack(spacing: 14) {
                VocabChestIcon(look: chest.look, open: true, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(passage.title).font(.headline)
                    Text("\(passage.subject) · \(result.at.formatted(.dateTime.weekday(.wide).month().day()))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(result.correct) of \(result.total)").font(.headline).monospacedDigit()
                    Text(VocabRules.clock(result.ms)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
                // (Kept in line: one done on another device has nothing to open.)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .opacity(result.canLookOver ? 1 : 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(result.canLookOver)
        .vocabGlass(radius: 22)
        .accessibilityElement(children: .combine)
    }
}


/// The top of Reading's page: today's three, each slot filled with the chest
/// it won, and the last two weeks of them under it.
struct ReadingToday: View {
    let todays: [ReadingResult]
    let next: (passage: ReadingPassage, number: Int)?
    /// Passages not done yet, at this level.
    let left: Int
    let today: String
    let perDay: [String: Int]
    let streak: Int
    /// Plain sheets for the glass: for a picture of it made without a window.
    var plain = false

    /// Today: a slot for each of the day's three, filled with the chest each won.
    var body: some View {
        VStack(spacing: 20) {
            todayCard
            fortnight
        }
    }

    private var todayCard: some View {
        let done = todays.count >= ReadingRules.daily
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(.title2.weight(.bold))
                Spacer()
                Text("\(min(todays.count, ReadingRules.daily)) of \(ReadingRules.daily)")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(done ? VocabLook.rightText : .secondary)
            }
            HStack(spacing: 12) {
                ForEach(0..<ReadingRules.daily, id: \.self) { slot in
                    daySlot(slot < todays.count ? todays[slot] : nil, isNext: slot == todays.count, number: slot + 1)
                }
            }
            Group {
                if done {
                    Label {
                        Text(todays.count > ReadingRules.daily
                             ? "Today's three are done, and \(todays.count - ReadingRules.daily) more. +\(ReadingPay.dayCoins) coins for the three."
                             : "Today's three are done. +\(ReadingPay.dayCoins) coins for finishing them.")
                    } icon: {
                        Image(systemName: "star.fill").foregroundStyle(VocabLook.gold)
                    }
                    .font(.headline)
                } else if let next {
                    Text("Next: passage \(next.number), \(next.passage.subject.lowercased()). Finish all three for \(ReadingPay.dayCoins) coins more.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Text(left == 0 ? "Every passage is done." : left == 1 ? "1 passage left." : "\(left) passages left.")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .padding(20)
        .readingGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), flat: plain)
    }

    /// One of today's three: the chest it won, or waiting.
    private func daySlot(_ result: ReadingResult?, isNext: Bool, number: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 8) {
            if let result {
                let chest = ReadingChest.earned(correct: result.correct, total: result.total)
                VocabChestIcon(look: chest.look, open: true, size: 64)
                Text("\(result.correct) of \(result.total)").font(.headline).monospacedDigit()
                Text(chest.look.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            } else {
                Text("\(number)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(isNext ? TuttlesLook.accent : Color.secondary.opacity(0.6))
                    .frame(height: 64)
                Text(isNext ? "Next" : "To do").font(.headline).foregroundStyle(isNext ? TuttlesLook.accent : .secondary)
                Text(" ").font(.caption)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background {
            if result == nil {
                shape.strokeBorder(isNext ? TuttlesLook.accent.opacity(0.7) : Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
            } else {
                shape.fill(Color.primary.opacity(0.05))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The last two weeks: a dot a day, full for the three done, part full for some, and the run of days going.
    private var fortnight: some View {
        let counts = perDay
        let letters = ["S", "M", "T", "W", "T", "F", "S"]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("The last two weeks").font(.headline)
                Spacer()
                if streak > 0 {
                    Label(streak == 1 ? "1 day of three" : "\(streak) days in a row", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            HStack(spacing: 0) {
                ForEach((0..<14).reversed(), id: \.self) { back in
                    let day = VocabDay.add(today, -back)
                    let count = counts[day] ?? 0
                    let full = count >= ReadingRules.daily
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().fill(Color.primary.opacity(0.06))
                            Circle()
                                .trim(from: 0, to: min(1, Double(count) / Double(ReadingRules.daily)))
                                .stroke(full ? VocabLook.right : TuttlesLook.accent.opacity(0.7), style: StrokeStyle(lineWidth: ReadingLook.day * 0.15, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            if full {
                                Image(systemName: "checkmark").font(.system(size: ReadingLook.day * 0.46, weight: .black)).foregroundStyle(VocabLook.right)
                            }
                        }
                        .frame(width: ReadingLook.day, height: ReadingLook.day)
                        Text(letters[((VocabDay.number(day) + 4) % 7 + 7) % 7])
                            .font(.caption2.weight(back == 0 ? .heavy : .regular))
                            .foregroundStyle(back == 0 ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(back == 0 ? "Today" : day): \(count) of \(ReadingRules.daily)")
                }
            }
        }
        .padding(20)
        .readingGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous), flat: plain)
    }

}

extension ReadingAttempt {
    /// A passage part done or already marked, for trying the screens out
    /// (`--reading-review`, and the pictures the debug build draws).
    static func sample(_ passage: ReadingPassage, level: VocabLevel, marked: Bool) -> ReadingAttempt {
        let attempt = ReadingAttempt(passage: passage, level: level, number: 1)
        if let first = passage.questions.first, let proof = passage.evidence(for: first).first { attempt.highlight(proof) }
        for (index, question) in passage.questions.enumerated() {
            attempt.go(to: index)
            // Every one right but the second and fourth; unmarked, the last is left to answer.
            if !marked, index == passage.questions.count - 1 { break }
            let wrong = (question.answer + 1) % question.choices.count
            attempt.pick(index == 1 || index == 3 ? wrong : question.answer)
            if !marked, index == 0 { attempt.toggleCross((question.answer + 2) % question.choices.count) }
        }
        if marked { attempt.finish() } else { attempt.go(to: 0) }
        return attempt
    }
}

// MARK: - A passage being done

struct ReadingSessionView: View {
    let attempt: ReadingAttempt
    /// The passage as plain text: for a picture of the screen made without a window.
    var plain = false
    /// It's been marked: keep how it went.
    var finished: (ReadingResult) -> Void = { _ in }
    let close: () -> Void
    @State private var leaving = false
    /// It's just been marked: the score and the chest are being shown off (ReadingReveal).
    @State private var revealing = false
    /// The miss whose lesson has finished typing.
    @State private var typed: Int?
    #if os(iOS)
    /// How far up the questions are. It opens with them down: the passage is read first.
    @State private var panel = ReadingPanel.down
    /// How far the panel's being dragged, up being less than nothing.
    @GestureState private var pull: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
    #endif

    private static let letters = ["A", "B", "C", "D", "E"]

    private var question: ReadingQuestion { attempt.question }
    private var marked: Bool { attempt.isMarked }
    /// The open question is a miss still being read: the way on waits for it.
    private var reading: Bool { marked && !attempt.isRight(attempt.current) && !attempt.seen.contains(attempt.current) }

    private var mood: VocabMood {
        guard marked else { return .calm }
        return attempt.isRight(attempt.current) ? .done : .miss
    }

    var body: some View {
        layout
        .background { VocabBackdrop(mood: mood) }
        .gameBar(false)
        .alert("Leave this passage?", isPresented: $leaving) {
            Button("Keep going", role: .cancel) {}
            Button("Leave", role: .destructive, action: close)
        } message: {
            Text("Your answers and highlights won't be kept, and the passage starts again from the beginning.")
        }
        .overlay {
            if revealing {
                ReadingReveal(rights: attempt.passage.questions.indices.map(attempt.isRight), ms: attempt.result?.ms ?? 0,
                              level: attempt.level, number: attempt.number,
                              dayDone: attempt.result.map(ReadingStore.shared.finishedTheDay) ?? false) {
                    withAnimation(.smooth(duration: 0.45)) { revealing = false }
                }
                .transition(.opacity)
            }
        }
        .readingKeys { key in press(key) }
        .onAppear { attempt.startClock() }
        .animation(.snappy, value: attempt.current)
        .animation(.snappy, value: attempt.picked)
        .animation(.snappy, value: attempt.crossed)
        .animation(.default, value: marked)
    }

    #if os(macOS)
    private var layout: some View {
        VStack(spacing: 0) {
            bar
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 18) {
                    passageColumn
                    questionColumn
                        .frame(width: min(500, max(340, geo.size.width * 0.42)))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }
    #else
    private var layout: some View {
        GeometryReader { geo in
            let settled = panel.height(in: geo.size.height)
            let height = min(ReadingPanel.full.height(in: geo.size.height), max(ReadingPanel.down.height(in: geo.size.height), settled - pull))
            ZStack(alignment: .bottom) {
                ReadingPassageText(passage: attempt.passage.text, marks: attempt.marks,
                                   proof: marked ? attempt.passage.evidence(for: question) : [],
                                   focus: attempt.passage.focus(for: question),
                                   highlighting: attempt.highlighting && !marked, covered: settled,
                                   onHighlight: { attempt.highlight($0) }, onErase: { attempt.erase(at: $0) })
                    .ignoresSafeArea(edges: .bottom)
                questionPanel(room: geo.size.height)
                    .frame(height: height, alignment: .top)
                    .background {
                        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                            .fill(ReadingLook.panel)
                            .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
                            .ignoresSafeArea(edges: .bottom)
                    }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bar
                Divider()
            }
            .background(ReadingLook.paper)
        }
        .background(ReadingLook.paper)
        .animation(.snappy(duration: 0.3), value: panel)
        // The phone would go dark in the middle of a page: there's nothing to touch while reading.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = !marked }
        .onChange(of: marked) { _, marked in
            UIApplication.shared.isIdleTimerDisabled = !marked
            if marked { panel = .half }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { attempt.leave() } else if phase == .active { attempt.comeBack() }
        }
        .onAppear {
            if marked { panel = .half }
            // For trying it out: the questions already up.
            if CommandLine.arguments.contains("--reading-questions") { panel = .half }
        }
        .sensoryFeedback(.selection, trigger: attempt.picked)
        .sensoryFeedback(.selection, trigger: panel)
    }

    /// The questions, over the bottom of the passage: always their numbers,
    /// and pulled up, the one that's open.
    private func questionPanel(room: CGFloat) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 38, height: 5).padding(.top, 8).padding(.bottom, 4)
                HStack(spacing: 0) {
                    numbers
                    Button { panel = panel == .down ? .half : .down } label: {
                        HStack(spacing: 6) {
                            Text(panel == .down ? "Questions" : "Read")
                            Image(systemName: panel == .down ? "chevron.up" : "chevron.down")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TuttlesLook.accent)
                        .frame(height: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(panel == .down ? "Shows the open question" : "Shows the whole passage")
                }
            }
            .padding(.horizontal, 16)
            .overlay(alignment: .bottomLeading) {
                // How the highlighter works, until it's been used.
                if panel == .down, pull == 0, attempt.marks.isEmpty, attempt.highlighting, !marked {
                    Text("Swipe sideways across words to highlight them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 22)
                        .offset(y: 18)
                }
            }
            .contentShape(.rect)
            .simultaneousGesture(panelDrag(room: room))

            // (Kept there when it's down, so a lesson part typed isn't started over by a look at the passage.)
            VStack(spacing: 0) {
                ScrollViewReader { scroll in
                    ScrollView {
                        openQuestion
                            .padding(.horizontal, 16)
                            .padding(.top, 6)
                            .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    // A miss not read yet: its lesson comes up under the answer, where it's typed.
                    .task(id: revealing) {
                        guard reading, !revealing else { return }
                        try? await Task.sleep(for: .seconds(0.9))
                        guard !Task.isCancelled else { return }
                        withAnimation(.smooth) { scroll.scrollTo("lesson", anchor: .top) }
                    }
                }
                .id(attempt.current)
                phoneFoot
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .opacity(panel == .down && pull == 0 ? 0 : 1)
            .accessibilityHidden(panel == .down)
        }
        .clipped()
    }

    private func panelDrag(room: CGFloat) -> some Gesture {
        // (Measured on the screen: the panel itself moves under the finger.)
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($pull) { value, state, _ in state = value.translation.height }
            .onEnded { value in
                let landing = panel.height(in: room) - value.predictedEndTranslation.height
                let nearest = ReadingPanel.allCases.min { abs($0.height(in: room) - landing) < abs($1.height(in: room) - landing) }
                withAnimation(.snappy(duration: 0.3)) { panel = nearest ?? panel }
            }
    }

    /// The open question for a phone. Once it's marked, what was picked and the
    /// answer come first with why under them, and the other choices after.
    private var openQuestion: some View {
        let all = Array(question.choices.enumerated())
        let first = marked ? all.filter { $0.offset == question.answer || $0.offset == attempt.picked[attempt.current] } : all
        let rest = all.filter { one in !first.contains { $0.offset == one.offset } }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if marked { Text(question.kind.name).font(.footnote).foregroundStyle(.secondary) }
                Text(question.stem).font(ReadingLook.stem).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 8) { ForEach(first, id: \.offset) { choice($0.offset, $0.element) } }
            // (Not until the score's been shown off, or the first miss's would be typed out behind it.)
            if marked, !revealing { lesson.id("lesson") }
            if !rest.isEmpty {
                VStack(spacing: 8) { ForEach(rest, id: \.offset) { choice($0.offset, $0.element) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Back one, and the one thing to do next: on to a question still to be
    /// answered, then have it marked, then through the misses.
    private var phoneFoot: some View {
        HStack(spacing: 10) {
            Button { attempt.previous() } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 36)
            }
            .buttonStyle(.glass)
            .disabled(attempt.current == 0)
            .accessibilityLabel("Previous question")

            if marked {
                Button {
                    if let miss = attempt.nextMiss { attempt.go(to: miss) } else { close() }
                } label: {
                    Text(attempt.nextMiss != nil ? "Next miss" : "Done").font(.headline).frame(maxWidth: .infinity).frame(height: 36)
                }
                .readingButton(prominent: true, flat: false)
                .disabled(reading)
                .accessibilityHint(reading ? "Waits until this one is read" : "")
            } else if attempt.isComplete {
                Button(action: finish) {
                    Text("Finish and mark it").font(.headline).frame(maxWidth: .infinity).frame(height: 36)
                }
                .readingButton(prominent: true, flat: false)
            } else {
                Button { if let next = attempt.nextUnanswered { attempt.go(to: next) } } label: {
                    Text(attempt.nextUnanswered == nil ? "Answer this one to finish" : "Next question")
                        .font(.headline).frame(maxWidth: .infinity).frame(height: 36)
                }
                .readingButton(prominent: true, flat: false)
                .disabled(attempt.nextUnanswered == nil)
            }
        }
    }
    #endif

    /// Have it marked, once every question's answered.
    private func finish() {
        guard attempt.isComplete, !marked else { return }
        // The score goes up first: marked before it, the first miss's lesson
        // would be there for a moment, and count as read when it's covered.
        withAnimation(.easeIn(duration: 0.35)) { revealing = true }
        if let result = attempt.finish() { finished(result) }
    }

    // MARK: The top

    /// Close, which passage and how far along, and the clock.
    private var bar: some View {
        HStack(spacing: 12) {
            Button {
                // Nothing to lose once it's marked, or before anything's been done.
                if marked || (attempt.answered == 0 && attempt.marks.isEmpty) { close() } else { leaving = true }
            } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 40, height: 40)
                    // A plain button only takes clicks on what's drawn: the whole circle, not just the cross.
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .readingGlass(in: .circle, interactive: true, flat: plain)
            .accessibilityLabel("Close")

            VStack(alignment: .leading, spacing: 2) {
                Text(marked ? attempt.passage.title : "Passage \(attempt.number)").font(.headline)
                    .lineLimit(1)
                Text(progress)
                    .lineLimit(1)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(attempt.answered)))
            }
            Spacer(minLength: 8)

            #if os(iOS)
            if !marked {
                Button { attempt.highlighting.toggle() } label: {
                    Image(systemName: "highlighter")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 40, height: 40)
                        .background(attempt.highlighting ? AnyShapeStyle(Color(platform: ReadingInk.mark)) : AnyShapeStyle(Color.primary.opacity(0.07)), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Highlighter")
                .accessibilityValue(attempt.highlighting ? "On" : "Off")
            }
            #endif

            // The clock: from nothing, counting up, stopped when it's marked.
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let ms = attempt.elapsedMs(at: timeline.date)
                Label(VocabRules.clock(ms), systemImage: "stopwatch")
                    .font(.headline)
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .readingGlass(in: .capsule, flat: plain)
                    .accessibilityLabel(marked ? "Took \(VocabRules.clock(ms))" : "\(VocabRules.clock(ms)) so far")
            }
        }
        .padding(.horizontal, ReadingLook.edge)
        .padding(.vertical, ReadingLook.edge / 2)
    }

    /// Under the passage's name: how far along, or how it came out.
    private var progress: String {
        #if os(iOS)
        // (No room for the level as well, nor for the Mac's summary of the score.)
        if let result = attempt.result { return "\(result.correct) of \(result.total) right" }
        return "\(attempt.answered) of \(attempt.count) answered"
        #else
        return marked ? "\(attempt.level.name) · going over it" : "\(attempt.level.name) · \(attempt.answered) of \(attempt.count) answered"
        #endif
    }

    // MARK: The passage

    #if os(macOS)

    private var passageColumn: some View {
        VStack(spacing: 0) {
            tools
            Divider()
            ReadingPassageText(passage: attempt.passage.text, marks: attempt.marks,
                               proof: marked ? attempt.passage.evidence(for: question) : [],
                               focus: attempt.passage.focus(for: question),
                               highlighting: attempt.highlighting && !marked, plain: plain,
                               onHighlight: { attempt.highlight($0) }, onErase: { attempt.erase(at: $0) })
        }
        .background(ReadingLook.paper, in: .rect(cornerRadius: VocabLook.cardRadius, style: .continuous))
        .clipShape(.rect(cornerRadius: VocabLook.cardRadius, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 18, y: 6)
    }

    /// Above the passage: the highlighter, or once it's marked, what the colours mean.
    private var tools: some View {
        HStack(spacing: 12) {
            if marked {
                if !attempt.marks.isEmpty { swatch(Color(platform: ReadingInk.mark), "Your highlights") }
                swatch(Color(platform: ReadingInk.proof), "What settles this question")
                Spacer(minLength: 0)
            } else {
                Button { attempt.highlighting.toggle() } label: {
                    Label("Highlighter", systemImage: "highlighter")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(attempt.highlighting ? AnyShapeStyle(Color(platform: ReadingInk.mark)) : AnyShapeStyle(Color.primary.opacity(0.07)), in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityValue(attempt.highlighting ? "On" : "Off")
                .help(attempt.highlighting ? "Put the highlighter down" : "Pick up the highlighter")
                Text(attempt.highlighting ? "Drag across the passage to highlight. Click a highlight to take it off."
                     : "The highlighter is down.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if !attempt.marks.isEmpty {
                    Button { attempt.clearMarks() } label: {
                        Text("Clear").padding(.horizontal, 8).padding(.vertical, 6).contentShape(.rect)
                    }
                        .buttonStyle(.plain)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 50)
    }

    private func swatch(_ colour: Color, _ name: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(colour).frame(width: 22, height: 12)
            Text(name).font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: The questions

    private var questionColumn: some View {
        VStack(spacing: 12) {
            if let result = attempt.result { summary(result) }
            numbers
            scrolling {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Question \(attempt.current + 1)\(marked ? " · \(question.kind.name)" : "")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(question.stem)
                        .font(ReadingLook.stem)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                    VStack(spacing: 8) {
                        ForEach(Array(question.choices.enumerated()), id: \.offset) { index, choice in
                            self.choice(index, choice)
                        }
                    }
                    .padding(.top, 16)
                    if marked {
                        lesson.padding(.top, 18)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
                // Each question's views are its own, so nothing animates over from the last one's.
                .id(attempt.current)
            }
            foot
        }
    }

    /// The open question scrolls if it and its lesson are taller than the window.
    @ViewBuilder private func scrolling<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if plain {
            content().frame(maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView(content: content).scrollBounceBehavior(.basedOnSize)
        }
    }

    /// How it came out, once it's marked.
    private func summary(_ result: ReadingResult) -> some View {
        let spare = ReadingRules.paceMs(attempt.level) - result.ms
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(result.correct)").font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("of \(result.total) right").font(.headline)
                }
                Text("Took \(VocabRules.clock(result.ms)). That's \(ReadingRules.pace(ms: result.ms, level: attempt.level)).")
                    .font(.subheadline)
                    .foregroundStyle(spare >= 0 ? VocabLook.rightText : VocabLook.amberText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .readingGlass(in: .rect(cornerRadius: 22, style: .continuous),
                      tint: (result.correct == result.total ? VocabLook.right : VocabLook.amber).opacity(0.14), flat: plain)
        .accessibilityElement(children: .combine)
    }

    #endif

    /// Every question by number: any of them can be opened at any time,
    /// answered or not. After marking they show which were right.
    private var numbers: some View {
        HStack(spacing: 8) {
            ForEach(0..<attempt.count, id: \.self) { index in
                let isCurrent = index == attempt.current
                let isAnswered = attempt.picked[index] != nil
                Button {
                    attempt.go(to: index)
                    #if os(iOS)
                    if panel == .down { panel = .half }
                    #endif
                } label: {
                    Text("\(index + 1)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(marked ? Color.white : isAnswered ? Color.primary : Color.secondary)
                        .frame(width: 34, height: 34)
                        .background {
                            if marked {
                                Circle().fill(attempt.isRight(index) ? VocabLook.right : VocabLook.wrong)
                            } else if isAnswered {
                                Circle().fill(Color.primary.opacity(0.16))
                            } else {
                                Circle().strokeBorder(Color.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                            }
                        }
                        .overlay {
                            if isCurrent { Circle().strokeBorder(TuttlesLook.accent, lineWidth: 2.5).padding(-4) }
                        }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Question \(index + 1)")
                .accessibilityValue(marked ? (attempt.isRight(index) ? "Right" : "Missed") : isAnswered ? "Answered" : "Not answered")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private func choice(_ index: Int, _ choice: ReadingChoice) -> some View {
        let isPicked = attempt.picked[attempt.current] == index
        let isAnswer = marked && question.answer == index
        let isCrossed = !marked && attempt.crossed[attempt.current].contains(index)
        let tint: Color? = isAnswer ? VocabLook.right.opacity(0.42)
            : marked && isPicked ? VocabLook.wrong.opacity(0.36)
            : isPicked ? TuttlesLook.accent.opacity(0.24) : nil

        return HStack(spacing: 0) {
            Button { attempt.pick(index) } label: {
                HStack(spacing: 12) {
                    Text(Self.letters[min(index, Self.letters.count - 1)])
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(isPicked && !marked ? Color.white : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(isPicked && !marked ? AnyShapeStyle(TuttlesLook.accent) : AnyShapeStyle(Color.primary.opacity(0.07)), in: .circle)
                    Text(choice.text)
                        .font(ReadingLook.choice)
                        .strikethrough(isCrossed)
                        .foregroundStyle(isCrossed ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .padding(.vertical, ReadingLook.choiceRoom)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // (Not disabled, which would grey the answer out just when it's to be read.)
            .allowsHitTesting(!marked)
            .accessibilityValue(isPicked ? "Picked" : isCrossed ? "Crossed off" : "")

            Group {
                if isAnswer {
                    Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(VocabLook.rightText)
                } else if marked, isPicked {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(VocabLook.wrong)
                } else if !marked {
                    // Ruling a choice out, the way they would with a pencil on the real test.
                    Button { attempt.toggleCross(index) } label: {
                        Image(systemName: isCrossed ? "arrow.uturn.backward" : "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(isCrossed ? "Bring it back" : "Cross it off")
                    .accessibilityLabel(isCrossed ? "Bring back \(choice.text)" : "Cross off \(choice.text)")
                }
            }
            .frame(width: 48)
        }
        .readingGlass(in: .rect(cornerRadius: 20, style: .continuous), tint: tint, interactive: !marked && !isCrossed, flat: plain)
        .opacity(isCrossed ? 0.55 : marked && !isAnswer && !isPicked ? 0.5 : 1)
    }

    // MARK: Going over it

    /// Under a marked question: for a miss, why their pick was wrong, why the
    /// answer is right and one thing to keep, typed out to read along with
    /// the first time (as Vocab's and Math's misses are). For one they got, a line.
    @ViewBuilder private var lesson: some View {
        let index = attempt.current
        if attempt.isRight(index) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Right", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(VocabLook.rightText)
                Text(question.why).font(ReadingLook.lesson).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if attempt.hadMarked(index) {
                    Label("You'd highlighted the words that settle it.", systemImage: "highlighter")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            let script = ReadingLessonScript(question, picked: attempt.picked[index] ?? -1, hadMarked: attempt.hadMarked(index))
            if attempt.seen.contains(index) {
                missed(script)
            } else {
                Typewriter(total: script.total, done: Binding(get: { typed == index }, set: { done in
                    // (Leaving a miss part read ends its typing too: that isn't having read it.)
                    guard done, attempt.current == index else { return }
                    typed = index
                    attempt.markSeen(index)
                })) {
                    missed(script)
                }
            }
        }
    }

    private func missed(_ script: ReadingLessonScript) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label { TypedText(script.heading) } icon: { Image(systemName: "xmark.circle.fill") }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(VocabLook.amberText)

            // What they picked, the kind of wrong it was, and why.
            VStack(alignment: .leading, spacing: 6) {
                if let trap = script.trap {
                    TypedText(trap)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(VocabLook.wrong.opacity(0.14), in: .capsule)
                        .typedAppear(trap)
                }
                TypedText(script.picked).fixedSize(horizontal: false, vertical: true)
            }

            TypedText(script.answer).fixedSize(horizontal: false, vertical: true)

            // Where to look: it's marked in the passage beside this.
            Label { TypedText(script.proof) } icon: { Image(systemName: ReadingLook.toPassage) }
                .font(.footnote.weight(.medium))
                .foregroundStyle(VocabLook.rightText)
                .typedAppear(script.proof)

            // One thing to hold on to.
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "lightbulb.fill").foregroundStyle(VocabLook.amber)
                TypedText(script.tip).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(VocabLook.amber.opacity(0.13), in: .rect(cornerRadius: 16, style: .continuous))
            .typedAppear(script.tip)
        }
        .font(ReadingLook.lesson)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The foot

    #if os(macOS)
    /// Back and on between questions and, when every one is answered, the
    /// way to have it marked. After that: on to the next miss, then done.
    private var foot: some View {
        HStack(spacing: 10) {
            Button { attempt.previous() } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 40)
            }
            .readingButton(flat: plain)
            .disabled(attempt.current == 0)
            .help("Previous question (←)")
            .accessibilityLabel("Previous question")
            Button { attempt.next() } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 34, height: 40)
            }
            .readingButton(flat: plain)
            .disabled(attempt.current == attempt.count - 1)
            .help("Next question (→)")
            .accessibilityLabel("Next question")

            if marked {
                Button {
                    if let miss = attempt.nextMiss { attempt.go(to: miss) } else { close() }
                } label: {
                    Text(attempt.nextMiss != nil ? "Next miss" : "Done").font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                }
                .readingButton(prominent: true, flat: plain)
                .disabled(reading)
                .keyboardShortcut(.defaultAction)
                .accessibilityHint(reading ? "Waits until this one is read" : "")
            } else {
                let left = attempt.count - attempt.answered
                Button(action: finish) {
                    Text(left == 0 ? "Finish and mark it" : "\(left) left to answer")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .readingButton(prominent: true, flat: plain)
                .disabled(left > 0)
            }
        }
    }

    #endif

    // MARK: Keys

    /// 1 to 4 pick a choice; the arrows move between questions.
    private func press(_ key: GameKey) -> Bool {
        guard !leaving, !revealing else { return false }
        switch key {
        case .left:
            attempt.previous()
            return true
        case .right:
            attempt.next()
            return true
        case .char(let c):
            guard !marked, let number = c.wholeNumberValue, (1...question.choices.count).contains(number) else { return false }
            attempt.pick(number - 1)
            return true
        default:
            return false
        }
    }
}

/// A miss's lesson as it's typed: each line, in reading order.
private struct ReadingLessonScript {
    let heading: TypedPiece
    let trap: TypedPiece?
    let picked: TypedPiece
    let answer: TypedPiece
    let proof: TypedPiece
    let tip: TypedPiece
    let total: Double

    init(_ question: ReadingQuestion, picked index: Int, hadMarked: Bool) {
        let letters = ["A", "B", "C", "D", "E"]
        func letter(_ index: Int) -> String { letters.indices.contains(index) ? letters[index] : "?" }
        let choice = question.choices.indices.contains(index) ? question.choices[index] : nil
        var script = TypeScript()
        heading = script.add("Missed", typed: false)
        trap = choice?.trap.map { script.add($0.name, typed: false) }
        picked = script.add([.init(text: "You picked \(letter(index)). ", bold: true), .init(text: choice?.why ?? "")])
        answer = script.add([.init(text: "The answer is \(letter(question.answer)). ", bold: true), .init(text: question.why)])
        proof = script.add(hadMarked ? "The words that settle it are in green in the passage. You'd highlighted them."
                           : "The words that settle it are in green in the passage.", typed: false)
        tip = script.add([.init(text: "\(question.kind.name). ", bold: true), .init(text: question.kind.tip)], typed: false)
        total = script.total
    }
}

#if os(iOS)
/// How far up a phone's screen the questions are.
enum ReadingPanel: CaseIterable {
    /// Only their numbers, with the passage above.
    case down
    /// The open question, with some of the passage still showing.
    case half
    /// Nearly the whole screen, for a long one.
    case full

    func height(in room: CGFloat) -> CGFloat {
        switch self {
        case .down: 80
        case .half: room * 0.6
        case .full: room * 0.92
        }
    }
}
#endif

// MARK: - Glass, or not

extension View {
    /// Liquid Glass in a shape, optionally tinted. `flat` is for a picture of
    /// the screen drawn without a window, where glass draws nothing at all: a
    /// plain sheet of the same shape stands in for it.
    @ViewBuilder func readingGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false, flat: Bool) -> some View {
        if flat {
            background { shape.fill(Color.white.opacity(0.55)).overlay { shape.fill(tint ?? .clear) } }
        } else {
            let glass = tint.map { Glass.regular.tint($0) } ?? .regular
            glassEffect(interactive ? glass.interactive() : glass, in: shape)
        }
    }

    /// A glass button, the main one in the app's red; `flat` as above.
    @ViewBuilder func readingButton(prominent: Bool = false, flat: Bool) -> some View {
        if flat {
            buttonStyle(.plain)
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .background(prominent ? AnyShapeStyle(TuttlesLook.accent) : AnyShapeStyle(Color.white.opacity(0.55)), in: .capsule)
        } else if prominent {
            buttonStyle(.glassProminent).tint(TuttlesLook.accent)
        } else {
            buttonStyle(.glass)
        }
    }
}

// MARK: - Keys, on the Mac

extension View {
    /// Keys pressed while a passage is open, on the Mac. Like the games'
    /// (`gameKeys`), except that the passage's own text view may be what's in
    /// focus: only somewhere to type is left alone.
    func readingKeys(_ handle: @escaping (GameKey) -> Bool) -> some View {
        #if os(macOS)
        modifier(ReadingKeyMonitor(handle: handle))
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct ReadingKeyMonitor: ViewModifier {
    let handle: (GameKey) -> Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                let handle = handle
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                          (event.window?.firstResponder as? NSText)?.isEditable != true,
                          event.window?.attachedSheet == nil,
                          let key = GameKey(event) else { return event }
                    return MainActor.assumeIsolated { handle(key) } ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}
#endif
