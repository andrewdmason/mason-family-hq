import SwiftUI

// Formulas' screens: the day's formulas with the way into the quiz and the
// sheet, and how many are mastered; the quiz, with every miss explained and put
// right before moving on, and asked again at the end; and the sheet, every formula for their level, to look
// anything up. Plain on purpose (Andrew: "it doesn't need to be super fancy
// or gamified").

/// Formulas, from the menu.
struct FormulasHomeView: View {
    @Environment(ChatStore.self) private var store
    @State private var level: VocabLevel?
    @State private var quiz: Quiz?
    @State private var showingSheet = false
    private let formulas = FormulasStore.shared

    private struct Quiz: Identifiable {
        let id = UUID()
        let questions: [FormulaQuestion]
    }

    var body: some View {
        Group {
            if let level {
                page(level)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle("Formulas")
        .kidUsing(store.actingKid)
        .task { await open() }
        .cover(isPresented: Binding(get: { quiz != nil }, set: { if !$0 { quiz = nil } }), onDismiss: send) {
            if let quiz, let level {
                FormulaQuizView(level: level, questions: quiz.questions) { self.quiz = nil }
            }
        }
        .cover(isPresented: $showingSheet, onDismiss: send) {
            if let level { FormulaSheetView(level: level) { showingSheet = false } }
        }
    }

    /// Whose it is and at which level: what this device already knows, or else what Vocab says.
    private func open() async {
        store.openHouse()
        if store.isDemo {
            // `--formulas-met`: as if they'd been at it a while, so the quiz is mostly on using them.
            let level: VocabLevel = CommandLine.arguments.contains("--formulas-lower") ? .lower : .middle
            formulas.openEmpty(known: CommandLine.arguments.contains("--formulas-met") ? DemoFormulas.known(level) : [:], level: level)
            show(level)
            return
        }
        if let owner = store.ownerID { formulas.open(for: owner) }
        if store.asParent {
            show(.lower)
        } else if let known = MathStore.shared.level ?? store.vocab?.overview?.level {
            show(known)
        } else {
            await store.refreshVocab()
            show(store.vocab?.overview?.level ?? MathStore.shared.level ?? .middle)
        }
        send()
    }

    private func show(_ level: VocabLevel) {
        guard self.level == nil else { return }
        let level: VocabLevel = level == .adult ? .lower : level
        self.level = level
        formulas.use(level)
        // For trying it out: straight into a quiz, or the sheet.
        if CommandLine.arguments.contains("--formulas-start") { start(level) }
        if CommandLine.arguments.contains("--formulas-sheet") { showingSheet = true }
    }

    private func start(_ level: VocabLevel) {
        var dice = Dice()
        let left = FormulaRules.quiz(level, known: formulas.known, on: MathStore.day(), using: &dice)
        quiz = Quiz(questions: left.isEmpty ? FormulaRules.extra(level, known: formulas.known, using: &dice) : left)
    }

    private func send() { Task { await formulas.upload(store, level: level) } }

    private func page(_ level: VocabLevel) -> some View {
        let all = FormulaSheet.formulas(level)
        let today = formulas.today(level)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("\(level.name). The test doesn't give you any formulas, so these are the ones to know by heart.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if store.asParent {
                    Picker("Level", selection: Binding(get: { level }, set: { self.level = $0; formulas.use($0) })) {
                        Text(VocabLevel.lower.name).tag(VocabLevel.lower)
                        Text(VocabLevel.middle.name).tag(VocabLevel.middle)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                FormulaTodayCard(today: today)
                FormulaMasteryCard(level: level, known: formulas.known)
                Button { showingSheet = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "list.bullet.rectangle").font(.title2).foregroundStyle(TuttlesLook.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Formula sheet").font(.headline)
                            Text("All \(all.count), to look up any time, and how close each one is.")
                                .font(.subheadline).foregroundStyle(.secondary)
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
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            PracticeButton(today.isDone ? "Practice more" : today.done > 0 ? "Keep going" : "Start") { start(level) }
        }
    }
}

// MARK: - The quiz

struct FormulaQuizView: View {
    let level: VocabLevel
    @State var questions: [FormulaQuestion]
    let close: () -> Void
    @State private var index = 0
    /// The choices tried and wrong on this question, in the order they were tried.
    @State private var missed: [Int] = []
    @State private var solved = false
    /// The formulas not right first try, this quiz.
    @State private var toReview: [String] = []
    @State private var right = 0
    /// How many it began with: what's after them is the missed ones again.
    @State private var firstTime: Int?
    private var asked: Int { firstTime ?? questions.count }
    @State private var opened: Formula?
    private let formulas = FormulasStore.shared

    private var finished: Bool { index >= questions.count }
    private var question: FormulaQuestion { questions[index] }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .font(.headline)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .keyboardShortcut(.cancelAction)
                ProgressView(value: Double(min(index + (solved ? 1 : 0), questions.count)), total: Double(max(questions.count, 1)))
                    .tint(TuttlesLook.accent)
                    .accessibilityLabel("Question \(min(index + 1, questions.count)) of \(questions.count)")
                Text("\(min(index + 1, questions.count)) of \(questions.count)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            if finished { summary } else { asking }
        }
        .background { VocabBackdrop(mood: finished ? .done : solved ? .right : missed.isEmpty ? .calm : .miss) }
        .animation(.snappy(duration: 0.25), value: missed)
        .animation(.snappy(duration: 0.25), value: solved)
        .modifier(PracticeClocked(practice: FormulasStore.shared))
        .sheet(item: $opened) { formula in
            NavigationStack { FormulaCardView(formula: formula) { opened = nil } }
        }
    }

    private var asking: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MathText(question.prompt, size: 22, weight: .semibold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let figure = question.figure {
                        MathDiagramView(diagram: figure)
                            .frame(maxWidth: 300, maxHeight: 200)
                            .frame(maxWidth: .infinity)
                    }
                    VStack(spacing: 10) {
                        ForEach(question.choices.indices, id: \.self) { choice($0) }
                    }
                    if solved, !missed.isEmpty {
                        worked.id("worked")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .vocabColumn()
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            .onChange(of: solved) { _, solved in
                if solved, !missed.isEmpty { withAnimation { scroll.scrollTo("worked", anchor: .bottom) } }
            }
        }
        .id(index)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if solved, !missed.isEmpty { PracticeButton("Next") { next() } }
        }
    }

    private func choice(_ i: Int) -> some View {
        let choice = question.choices[i]
        let isMissed = missed.contains(i), isRight = solved && i == question.answer
        return Button { pick(i) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    MathText(choice.text, size: 20, weight: .medium, color: isMissed ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isMissed {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(VocabLook.wrong).accessibilityLabel("Wrong")
                    } else if isRight {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(VocabLook.right).accessibilityLabel("Right")
                    }
                }
                // Why it's wrong, right where they picked it; the others are still theirs to try.
                if isMissed, let why = choice.why {
                    MathText(why, size: 17)
                    if i == missed.last, !solved { hint }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .vocabGlass(tint: isMissed ? VocabLook.wrong.opacity(0.14) : isRight ? VocabLook.right.opacity(0.28) : nil, radius: 20)
        // (Not disabled, which would dim the words they need to read.)
        .allowsHitTesting(!isMissed && !solved)
    }

    /// What to go on for another try: the formula, unless that's the answer.
    @ViewBuilder private var hint: some View {
        if let formula = FormulaSheet.formula(question.formula) {
            if !question.isRecall {
                MathText("The formula: $\(formula.latex)$", size: 17, weight: .semibold)
            } else if missed.count > 1 {
                MathText(formula.say, size: 17, weight: .semibold)
            }
            Text("Try again.").font(.subheadline.weight(.semibold)).foregroundStyle(TuttlesLook.accent)
        }
    }

    /// Once they've put a miss right: how it goes, start to finish.
    private var worked: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("That's it.").font(.headline).foregroundStyle(VocabLook.rightText)
            ForEach(question.steps, id: \.self) { MathText($0, size: 18) }
            if let formula = FormulaSheet.formula(question.formula) {
                Button("See \(formula.name)") { opened = formula }.font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .vocabGlass(radius: 20)
    }

    private func pick(_ i: Int) {
        guard !solved, !missed.contains(i) else { return }
        Haptics.tap()
        formulas.touch()
        guard i == question.answer else {
            missed.append(i)
            if missed.count == 1, !toReview.contains(question.formula) { toReview.append(question.formula) }
            return
        }
        solved = true
        let firstTry = missed.isEmpty
        formulas.record(question.formula, firstTry: firstTry)
        guard firstTry else {
            comeBack()
            return
        }
        if index < asked { right += 1 }
        // Right first time: a moment to see it, then on.
        let at = index
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            if index == at, solved { next() }
        }
    }

    /// A miss is asked again at the end, with new numbers, once.
    private func comeBack() {
        if firstTime == nil { firstTime = questions.count }
        guard let known = formulas.known[question.formula], known.owed, let formula = FormulaSheet.formula(question.formula) else { return }
        guard !questions.dropFirst(index + 1).contains(where: { $0.formula == formula.id }) else { return }
        var dice = Dice()
        questions.append(FormulaRules.question(formula, known, using: &dice))
    }

    private func next() {
        formulas.touch()
        missed = []
        solved = false
        index += 1
    }

    // MARK: The end

    private var summary: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(right) of \(asked)").font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("right on the first try").font(.title3).foregroundStyle(.secondary)
                }
                FormulaTodayCard(today: formulas.today(level))
                FormulaMasteryCard(level: level, known: formulas.known)
                if !toReview.isEmpty {
                    Text("To look over").font(.title3.weight(.semibold))
                    VStack(spacing: 10) {
                        ForEach(toReview.compactMap(FormulaSheet.formula)) { formula in
                            Button { opened = formula } label: { FormulaRow(formula: formula) }
                                .buttonStyle(.plain)
                                .vocabGlass(radius: 20)
                        }
                    }
                }
            }
            .padding(20)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                PracticeButton("Practice more", action: again)
                Button("Done", action: close).font(.headline).padding(.bottom, 10)
            }
        }
    }

    private func again() {
        var dice = Dice()
        let left = FormulaRules.quiz(level, known: formulas.known, on: MathStore.day(), using: &dice)
        questions = left.isEmpty ? FormulaRules.extra(level, known: formulas.known, using: &dice) : left
        firstTime = nil
        toReview = []
        right = 0
        index = 0
        formulas.touch()
    }
}

// MARK: - The sheet

/// Every formula for a level, by kind. Tap one for what it means, a picture and an example.
struct FormulaSheetView: View {
    let level: VocabLevel
    let close: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(Formula.Group.allCases) { group in
                        let list = FormulaSheet.formulas(level).filter { $0.group == group }
                        if !list.isEmpty {
                            Text(group.rawValue).font(.title3.weight(.semibold)).padding(.top, 14)
                            ForEach(list) { formula in
                                NavigationLink(value: formula.id) { FormulaRow(formula: formula) }
                                    .buttonStyle(.plain)
                                    .vocabGlass(radius: 20)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .vocabColumn()
            }
            .onScrollPhaseChange { _, phase in if phase == .idle { FormulasStore.shared.touch() } }
            .background { VocabBackdrop(mood: .calm) }
            .navigationTitle("Formula sheet")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", action: close) }
                ToolbarItem(placement: .primaryAction) { PracticeClockLabel(practice: FormulasStore.shared).padding(.horizontal, 6) }
            }
            .navigationDestination(for: String.self) { id in
                if let formula = FormulaSheet.formula(id) { FormulaCardView(formula: formula) }
            }
        }
        .modifier(PracticeClocked(practice: FormulasStore.shared))
    }
}

private struct FormulaRow: View {
    let formula: Formula

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(formula.name).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                FormulaMath(latex: formula.latex, size: 21)
            }
            Spacer(minLength: 0)
            FormulaDots(known: FormulasStore.shared.known[formula.id])
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A formula on a line of its own, made smaller if it wouldn't fit.
struct FormulaMath: View {
    let latex: String
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let math = MathRendering.render(latex, fontSize: size, color: .ink(scheme), display: true) {
            Image(platformImage: math.image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: math.image.size.width, maxHeight: math.image.size.height, alignment: .leading)
                .accessibilityLabel(latex.replacingOccurrences(of: "\\", with: " "))
        } else {
            Text(verbatim: latex)
        }
    }
}

/// One formula, all there is to say about it.
struct FormulaCardView: View {
    let formula: Formula
    /// As a sheet of its own, off the quiz.
    var close: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                FormulaMath(latex: formula.latex, size: 30)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 16)
                    .vocabGlass(radius: 24)
                MathText(formula.say, size: 20, weight: .medium)
                if let figure = formula.figure {
                    MathDiagramView(diagram: figure)
                        .frame(maxWidth: 300, maxHeight: 220)
                        .frame(maxWidth: .infinity)
                }
                part("Example", formula.example)
                part("Watch out", formula.watch)
            }
            .padding(20)
            .vocabColumn()
        }
        .background { VocabBackdrop(mood: .calm) }
        .navigationTitle(formula.name)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if let close {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", action: close) }
            }
        }
        .onAppear { FormulasStore.shared.touch() }
        .onDisappear { FormulasStore.shared.touch() }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 520)
        #endif
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            MathText(text, size: 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
