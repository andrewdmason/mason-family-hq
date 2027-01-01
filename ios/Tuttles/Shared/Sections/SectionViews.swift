import SwiftUI

// Practice Tests, for a kid: today's section and the ones to come, taking one
// against the clock, and then its misses, each tried again before it's explained.

struct SectionsHomeView: View {
    @Environment(ChatStore.self) private var store
    @Environment(SideMenuState.self) private var menu: SideMenuState?
    @State private var attempt: SectionAttempt?
    /// One that's been taken, open to look over.
    @State private var opened: String?
    /// A parent as themselves can take either level's.
    @State private var level = VocabLevel.lower
    private let sections = SectionStore.shared

    var body: some View {
        Group {
            if let attempt {
                SectionSessionView(attempt: attempt, finished: { result in
                    sections.record(result)
                    opened = result.section
                    self.attempt = nil
                    Task { await sections.sync(store, level: asked) }
                }, close: { self.attempt = nil })
                    .id(attempt.id)
            } else if let opened, let section = sections.section(opened), let result = sections.result(opened) {
                SectionOutcomeView(section: section, result: result, retry: { question, choice in
                    sections.retry(opened, question: question, choice: choice)
                    // The last of them finishes the day's section, so the website hears now.
                    if sections.result(opened)?.missesLeft == 0 { Task { await sections.sync(store, level: asked) } }
                }, close: {
                    self.opened = nil
                    Task {
                        await sections.sync(store, level: asked)
                        await Readiness.shared.practiced(store)
                    }
                })
                .id(opened)
            } else {
                list
            }
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle(attempt == nil && opened == nil ? "Practice Tests" : "")
        .kidUsing(store.actingKid)
        .task { await open() }
        // A section has the whole window: the sidebar goes, as for a Math run.
        .onChange(of: attempt == nil && opened == nil) { _, closed in
            menu?.locked = !closed
            menu?.running = !closed
        }
        .onDisappear {
            menu?.locked = false
            menu?.running = false
        }
    }

    private var asked: VocabLevel? { store.asParent ? level : nil }

    private func open() async {
        if store.isDemo {
            sections.openDemo(DemoFamily.using(store))
            if CommandLine.arguments.contains("--sections-start") {
                let kind = CommandLine.arguments.compactMap(SectionKind.init(rawValue:)).first
                attempt = sections.plan.compactMap(\.section).compactMap(sections.section).first { kind == nil || $0.kind == kind }.map { SectionAttempt($0) }
            }
            if CommandLine.arguments.contains("--sections-review") { opened = sections.results.first?.section }
            return
        }
        guard let owner = store.ownerID else { return }
        sections.open(for: owner)
        if store.asParent, let known = sections.level { level = known }
        await sections.sync(store, level: asked)
    }

    private var list: some View {
        let today = MathStore.day()
        let done = sections.done(on: today)
        let unfinished = sections.unfinished
        let next = unfinished?.section ?? sections.next
        let last = sections.taken(on: today)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                #if os(macOS)
                Text("Practice Tests").font(.system(.largeTitle, design: .serif).weight(.semibold))
                #endif
                if store.asParent {
                    Picker("Level", selection: $level) {
                        Text(VocabLevel.lower.name).tag(VocabLevel.lower)
                        Text(VocabLevel.middle.name).tag(VocabLevel.middle)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 320)
                    .onChange(of: level) { Task { await sections.sync(store, level: level) } }
                }
                todayCard(last: last, next: next, unfinished: unfinished)
                coming(doneToday: !done.isEmpty, next: next)
                taken
            }
            .padding(.horizontal, 20)
            .padding(.top, ReadingLook.top)
            .padding(.bottom, 24)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            // Once the day's is done another is only there if they want it, up in the card.
            if let last, unfinished == nil, last.missesLeft > 0, sections.section(last.section) != nil {
                PracticeButton("Go over \(last.missesLeft) \(last.missesLeft == 1 ? "miss" : "misses")") { opened = last.section }
            } else if let next, done.isEmpty || unfinished != nil {
                PracticeButton(unfinished != nil ? "Keep going" : "Start the clock") { attempt = unfinished ?? SectionAttempt(next) }
            }
        }
    }

    private func todayCard(last: SectionResult?, next: PracticeSection?, unfinished: SectionAttempt?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let last, unfinished == nil, last.missesLeft > 0 {
                Text("Today's section").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Label(last.kind.name, systemImage: last.kind.icon).font(.title2.weight(.bold))
                Text("\(last.correct) of \(last.total) right. Go over the misses to finish it.")
            } else if let last, unfinished == nil {
                Label("Today's section is done", systemImage: "checkmark.circle.fill").font(.title3.weight(.bold)).foregroundStyle(VocabLook.rightText)
                Text("\(last.kind.name): \(last.correct) of \(last.total) right.").foregroundStyle(.secondary)
                if let next { Button("Take another") { attempt = SectionAttempt(next) }.buttonStyle(.glass) }
            } else if let next {
                Text(unfinished == nil ? "Today's section" : "Part way through").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Label(next.kind.name, systemImage: next.kind.icon).font(.title2.weight(.bold))
                if let unfinished {
                    Text("\(unfinished.answered) of \(unfinished.count) answered, \(VocabRules.clock(max(0, unfinished.leftMs()))) left on the clock.")
                } else {
                    Text("\(next.questions.count) questions in \(next.minutes) minutes")
                }
            } else if !sections.asked {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            } else if sections.plan.isEmpty, !sections.results.isEmpty {
                Text("That's every section. You're ready.").font(.title3.weight(.bold))
            } else {
                Text("No section yet").font(.title3.weight(.bold))
                Text("Connect to the internet and open this again to get one.").foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .vocabGlass(radius: 24)
    }

    /// The rest of the order, one a day from here.
    @ViewBuilder private func coming(doneToday: Bool, next: PracticeSection?) -> some View {
        let rest = doneToday ? sections.plan : sections.plan.filter { $0.section == nil || $0.section != next?.id }
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Coming up").font(.headline)
                ForEach(Array(rest.enumerated()), id: \.offset) { offset, slot in
                    HStack(spacing: 12) {
                        Image(systemName: slot.kind.icon).foregroundStyle(TuttlesLook.accent).frame(width: 24)
                        Text(slot.kind.shortName)
                        Spacer(minLength: 8)
                        Text(DashboardDates.date(VocabDay.add(MathStore.day(), offset + 1)).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }
            .padding(20)
            .vocabGlass(radius: 24)
        }
    }

    @ViewBuilder private var taken: some View {
        if !sections.results.isEmpty {
            Text("Taken").font(.title3.weight(.semibold))
            ForEach(sections.results, id: \.section) { result in
                let section = sections.section(result.section)
                Button { opened = result.section } label: {
                    SectionRow(result: result, note: section.flatMap { section in
                        if result.misses(in: section).isEmpty { return nil }
                        let left = result.toTryAgain(in: section).count
                        return left == 0 ? "Misses gone over" : "\(left) to go over"
                    })
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(section == nil)
                .vocabGlass(radius: 22)
            }
        }
    }
}

/// One that's been taken, in a list.
struct SectionRow: View {
    let result: SectionResult
    var note: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: result.kind.icon).font(.title3).foregroundStyle(TuttlesLook.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.kind.shortName).font(.headline)
                Text([result.at.formatted(.dateTime.month(.abbreviated).day()), note].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(result.correct) of \(result.total)").font(.headline).monospacedDigit()
                if let stanine = result.stanine {
                    Text("Est. stanine \(stanine.text)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                        .accessibilityLabel("Estimated stanine \(stanine.spoken)")
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Taking one

struct SectionSessionView: View {
    let attempt: SectionAttempt
    let finished: (SectionResult) -> Void
    let close: () -> Void
    @State private var timeUp = false
    /// The time running out is said once.
    @State private var told = false
    @State private var finishing = false
    /// The ones raced through, when finishing is turned down for them.
    @State private var rushed: [Int] = []
    @State private var sendingBack = false
    @State private var highlighting = true
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            bar
            SectionStrip(items: (0..<attempt.count).map {
                .init(id: $0, mark: attempt.saved.picked[$0] >= 0 ? .answered : .blank, flagged: attempt.saved.flagged.contains($0) || attempt.rushedLeft().contains($0))
            }, current: attempt.current) { attempt.go(to: $0) }
            .padding(.horizontal, 10)
            SectionPage(section: attempt.section, index: attempt.current, marks: attempt.marks, highlighting: highlighting, startsDown: true,
                        onHighlight: { attempt.highlight($0) }, onErase: { attempt.erase(at: $0) }, onPassageOnly: { attempt.showing(passageOnly: $0) }) {
                question
            }
            foot
        }
        .background { VocabBackdrop(mood: .calm) }
        .enlargesPictures(question: attempt.current)
        .gameBar(false)
        .readingKeys(press)
        .onAppear {
            told = attempt.isOver()
            attempt.run()
        }
        .onDisappear {
            attempt.stop()
            SectionStore.shared.keep(attempt)
        }
        .onChange(of: phase) { _, phase in
            #if os(iOS)
            // Away from the app the clock waits. (A Mac's window losing the front isn't away.)
            if phase == .active { attempt.run() } else { attempt.stop() }
            #else
            if phase != .active { attempt.leave() } else if attempt.saved.left != nil { attempt.back() }
            #endif
            SectionStore.shared.keep(attempt)
        }
        .onChange(of: attempt.saved.picked) { SectionStore.shared.keep(attempt) }
        .onChange(of: attempt.current) { SectionStore.shared.keep(attempt) }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.selection, trigger: attempt.saved.picked)
        #endif
        .task(id: phase) {
            while !told, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                if !told, attempt.isOver() {
                    told = true
                    finishing = false
                    sendingBack = false
                    timeUp = true
                }
            }
        }
        .alert("Time's up", isPresented: $timeUp) {
            Button("Mark it now") { mark() }
            Button("Finish the rest") {}
        } message: {
            Text(attempt.blanks.isEmpty ? "Every question is answered."
                 : "\(attempt.blanks.count) still blank. On the real test you'd stop here. You can finish them for practice, and the score will show what you had in time.")
        }
        .alert("You rushed \(rushed.count) \(rushed.count == 1 ? "question" : "questions")", isPresented: $sendingBack, presenting: rushed.first) { first in
            Button("Go to question \(first + 1)") { attempt.go(to: first) }
        } message: { _ in
            Text("There's \(VocabRules.clock(max(0, attempt.leftMs()))) left. Work \(rushed.count == 1 ? "it" : "them") out, then finish.")
        }
        .alert(attempt.blanks.isEmpty ? "Finish the section?" : "\(attempt.blanks.count) still blank", isPresented: $finishing) {
            if let first = attempt.blanks.first {
                Button("Go to question \(first + 1)") { attempt.go(to: first) }
            }
            Button(attempt.blanks.isEmpty ? "Finish and mark it" : "Mark it anyway", role: attempt.blanks.isEmpty ? nil : .destructive) { mark() }
            Button("Keep working", role: .cancel) {}
        } message: {
            Text(attempt.blanks.isEmpty ? "If there's time left, check the ones you flagged first."
                 : "The ISEE takes nothing off for a wrong answer, so a guess is always better than a blank.")
        }
        .animation(.snappy, value: attempt.saved.picked)
        .animation(.snappy, value: attempt.saved.crossed)
    }

    private func mark() { finished(attempt.finish()) }

    private func finish() {
        rushed = attempt.sendBack()
        if rushed.isEmpty { finishing = true } else { sendingBack = true }
        SectionStore.shared.keep(attempt)
    }

    private var bar: some View {
        HStack(spacing: 12) {
            SectionCloseButton(label: "Leave for now", action: close)
            VStack(alignment: .leading, spacing: 1) {
                Text(attempt.section.kind.shortName).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(attempt.answered) of \(attempt.count)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                    .accessibilityLabel("\(attempt.answered) of \(attempt.count) answered")
            }
            Spacer(minLength: 4)
            if !attempt.section.passages.isEmpty {
                tool("highlighter", on: highlighting, color: Color(platform: ReadingInk.mark), label: "Highlighter") { highlighting.toggle() }
            }
            tool(attempt.saved.flagged.contains(attempt.current) ? "flag.fill" : "flag", on: attempt.saved.flagged.contains(attempt.current),
                 color: VocabLook.amber.opacity(0.35), label: "Flag to come back to") { attempt.toggleFlag() }
            // What's left, running down; past it, how far over.
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let left = attempt.leftMs(at: timeline.date)
                Text(left >= 0 ? VocabRules.clock(left) : "+\(VocabRules.clock(left))")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(left < 0 ? VocabLook.wrong : left < 300_000 ? VocabLook.amberText : .primary)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(ReadingLook.paper, in: .capsule)
                    .accessibilityLabel(left >= 0 ? "\(VocabRules.clock(left)) left" : "\(VocabRules.clock(left)) over")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func tool(_ icon: String, on: Bool, color: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.subheadline.weight(.semibold)).frame(width: 40, height: 40)
                .background(on ? AnyShapeStyle(color) : AnyShapeStyle(ReadingLook.paper), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "On" : "Off")
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionQuestionBody(question: attempt.question, kind: attempt.section.kind)
            VStack(spacing: 9) {
                ForEach(Array(attempt.question.choices.enumerated()), id: \.offset) { index, choice in
                    SectionChoiceRow(index: index, choice: choice, math: attempt.section.kind.hasMath,
                                     look: attempt.picked == index ? .picked : attempt.crossed.contains(index) ? .crossed : .open,
                                     pick: { attempt.pick(index) }, cross: { attempt.toggleCross(index) })
                }
            }
        }
    }

    private var foot: some View {
        let last = attempt.current == attempt.count - 1
        return HStack(spacing: 10) {
            Button { attempt.go(to: attempt.current - 1) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 36)
            }
            .buttonStyle(.glass)
            .disabled(attempt.current == 0)
            .accessibilityLabel("Previous question")
            // Finishing is there from the last question, or once they're all answered.
            if last || attempt.blanks.isEmpty {
                Button(action: finish) { Text("Finish").font(.headline).frame(maxWidth: .infinity).frame(height: 36) }
                    .buttonStyle(.glassProminent).tint(TuttlesLook.accent)
            }
            if let next = attempt.following() {
                Button { attempt.go(to: attempt.following() ?? next) } label: { Text("Next").font(.headline).frame(maxWidth: .infinity).frame(height: 36) }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: 680)
    }

    /// 1 to 4 pick a choice; the arrows move between questions.
    private func press(_ key: GameKey) -> Bool {
        guard !timeUp, !finishing, !sendingBack else { return false }
        switch key {
        case .left: attempt.go(to: attempt.current - 1)
        case .right: attempt.go(to: attempt.current + 1)
        case .char(let c):
            guard let number = c.wholeNumberValue, (1...4).contains(number) else { return false }
            attempt.pick(number - 1)
        default: return false
        }
        return true
    }
}

struct SectionCloseButton: View {
    var label = "Close"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 40, height: 40)
                .background(ReadingLook.paper, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Going over it

/// How it came out, then its misses one at a time.
struct SectionOutcomeView: View {
    let section: PracticeSection
    let result: SectionResult
    let retry: (Int, Int) -> Void
    let close: () -> Void
    /// The question being gone over; nil on the score.
    @State var open: Int?
    /// Just missed again: there's why to be read before going on.
    @State private var reading = false

    var body: some View {
        let misses = result.misses(in: section)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                SectionCloseButton { if open == nil { close() } else { open = nil } }
                VStack(alignment: .leading, spacing: 1) {
                    Text(section.kind.name).font(.headline).lineLimit(1)
                    // (The score's own page says it large.)
                    if open != nil { Text("\(result.correct) of \(result.total) right").font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            if let open {
                SectionStrip(items: misses.map { .init(id: $0, mark: result.isGoneOver($0) ? .done : .wrong) }, current: open) { if !reading { self.open = $0 } }
                    .padding(.horizontal, 10)
                SectionMissView(section: section, result: result, index: open, reading: $reading, retry: { retry(open, $0) },
                                isLast: misses.last == open, next: { next(after: open, misses) })
                    .id(open)
            } else {
                score(misses)
            }
        }
        .background { VocabBackdrop(mood: open == nil ? .done : .calm) }
        .enlargesPictures(question: open)
        .gameBar(false)
    }

    private func score(_ misses: [Int]) -> some View {
        let left = result.toTryAgain(in: section)
        return ScrollView {
            SectionScore(section: section, result: result)
                .padding(20)
                .vocabColumn()
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if let first = left.first ?? misses.first {
                PracticeButton(left.isEmpty ? "Look at the misses again" : "Go over \(left.count) \(left.count == 1 ? "miss" : "misses")") { open = first }
            } else {
                PracticeButton("Every one right. Done", action: close)
            }
        }
    }

    private func next(after index: Int, _ misses: [Int]) { open = misses.first { $0 > index } }
}

/// A miss: tried again with their first pick crossed out, then why.
private struct SectionMissView: View {
    let section: PracticeSection
    let result: SectionResult
    let index: Int
    @Binding var reading: Bool
    let retry: (Int) -> Void
    let isLast: Bool
    let next: () -> Void
    @State private var shown = Date.now
    /// Picked before it could have been read: not taken, and said so.
    @State private var tooQuick = false

    private var question: SectionQuestion { section.questions[index] }
    private var first: Int { result.picked[index] }
    private var second: Int { result.retried[index] }
    private var tried: Bool { second >= 0 }

    var body: some View {
        VStack(spacing: 0) {
            SectionPage(section: section, index: index, showsProof: tried) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(heading).font(.subheadline.weight(.semibold)).foregroundStyle(tried && second == question.answer ? VocabLook.rightText : VocabLook.amberText)
                        .fixedSize(horizontal: false, vertical: true)
                    SectionQuestionBody(question: question, kind: section.kind)
                    VStack(spacing: 9) {
                        ForEach(Array(question.choices.enumerated()), id: \.offset) { at, choice in
                            SectionChoiceRow(index: at, choice: choice, math: section.kind.hasMath, look: look(at),
                                             note: at == first ? "First pick" : nil,
                                             pick: tried || at == first ? nil : { pick(at) })
                        }
                    }
                    if tried {
                        SectionLesson(question: question, kind: section.kind, picks: [first, second].filter { $0 >= 0 && $0 != question.answer })
                    }
                }
            }
            if tried { PracticeButton(isLast ? "Done" : "Next miss", action: next).disabled(reading) }
        }
        .task(id: reading) {
            guard reading else { return }
            try? await Task.sleep(for: .seconds(SectionRush.readingSeconds(question, picks: [first, second])))
            reading = false
        }
        .onDisappear { reading = false }
    }

    private func pick(_ choice: Int) {
        guard Date.now.timeIntervalSince(shown) * 1000 >= Double(SectionRush.quickMs(section.kind)) else {
            tooQuick = true
            return
        }
        reading = choice != question.answer
        withAnimation(.snappy) { retry(choice) }
    }

    private var heading: String {
        if tried { return second == question.answer ? "Got it this time" : "Not that one either. Here's how it works." }
        if tooQuick { return "Too quick. Read it through, then pick." }
        return first < 0 ? "You left this one blank. Have a go now, with no clock." : "\(SectionChoiceRow.letter(first)) wasn't it. Try again, with no clock."
    }

    private func look(_ at: Int) -> SectionChoiceRow.Look {
        guard tried else { return at == first ? .crossed : .open }
        return at == question.answer ? .right : at == second || at == first ? .wrong : .quiet
    }
}
