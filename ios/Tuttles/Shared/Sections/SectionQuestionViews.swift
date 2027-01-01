import SwiftUI

// What taking a section, going over it and a parent's review of it all draw:
// a question, its choices, the strip of question numbers, and the passage
// beside it for Reading.

/// A question's words: maths typeset where the section has it, and plain where a dollar sign is only that.
struct SectionText: View {
    let text: String
    let math: Bool
    var size: CGFloat
    var weight: Font.Weight = .regular

    var body: some View {
        if math {
            MathText(text, size: size, weight: weight)
        } else {
            Text(verbatim: text).font(.system(size: size, weight: weight)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The question itself: its words, its figure, and a comparison's two columns.
struct SectionQuestionBody: View {
    let question: SectionQuestion
    let kind: SectionKind

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !question.stem.isEmpty {
                SectionText(text: question.stem, math: kind.hasMath, size: 19, weight: .medium)
            }
            if let diagram = question.diagram {
                MathDiagramView(diagram: diagram).frame(maxWidth: 420, maxHeight: 220).frame(maxWidth: .infinity)
            }
            if let picture = question.image { SectionPicture(id: question.id, base64: picture) }
            if let a = question.columnA, let b = question.columnB {
                HStack(alignment: .top, spacing: 10) {
                    column("Column A", a)
                    column("Column B", b)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ title: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            SectionText(text: text, math: kind.hasMath, size: 18, weight: .semibold)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 14))
    }
}

/// One of the four choices.
struct SectionChoiceRow: View {
    enum Look { case open, picked, crossed, wrong, right, quiet }

    let index: Int
    let choice: SectionChoice
    let math: Bool
    var look: Look = .open
    /// A few words at the end of the row: "First pick".
    var note: String?
    /// Nil when it's only to be read.
    var pick: (() -> Void)?
    var cross: (() -> Void)?

    static func letter(_ index: Int) -> String { index < 0 ? "–" : ["A", "B", "C", "D", "E"][min(index, 4)] }

    private var tint: Color {
        switch look {
        case .picked: TuttlesLook.accent.opacity(0.22)
        case .wrong: VocabLook.wrong.opacity(0.24)
        case .right: VocabLook.right.opacity(0.30)
        default: .clear
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Button { pick?() } label: {
                HStack(spacing: 12) {
                    Text(Self.letter(index))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(look == .picked ? Color.white : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(look == .picked ? AnyShapeStyle(TuttlesLook.accent) : AnyShapeStyle(Color.primary.opacity(0.07)), in: .circle)
                    SectionText(text: choice.text, math: math, size: 17)
                        .strikethrough(look == .crossed)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    if look == .right { Image(systemName: "checkmark.circle.fill").foregroundStyle(VocabLook.rightText) }
                    if look == .wrong { Image(systemName: "xmark.circle.fill").foregroundStyle(VocabLook.wrong) }
                }
                .padding(.leading, 14)
                .padding(.trailing, cross == nil ? 14 : 0)
                .padding(.vertical, 11)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(pick != nil)
            if let cross {
                Button(action: cross) {
                    Image(systemName: look == .crossed ? "arrow.uturn.backward" : "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(look == .crossed ? "Bring back \(Self.letter(index))" : "Cross off \(Self.letter(index))")
            }
        }
        .background(tint, in: .rect(cornerRadius: 18, style: .continuous))
        .background(ReadingLook.paper, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.08)) }
        .opacity(look == .crossed || look == .quiet ? 0.55 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityValue(value)
    }

    private var value: String {
        switch look {
        case .picked: "Picked"
        case .crossed: "Crossed off"
        case .wrong: "Wrong"
        case .right: "The answer"
        default: ""
        }
    }
}

/// The question numbers in a row, scrolled to the open one.
struct SectionStrip: View {
    enum Mark { case blank, answered, right, wrong, done }

    struct Item: Identifiable {
        let id: Int
        let mark: Mark
        var flagged = false
    }

    let items: [Item]
    let current: Int
    let open: (Int) -> Void

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) { ForEach(items) { dot($0) } }.padding(.horizontal, 6).padding(.vertical, 8)
            }
            .onAppear { scroll.scrollTo(current, anchor: .center) }
            .onChange(of: current) { withAnimation(.snappy) { scroll.scrollTo(current, anchor: .center) } }
        }
    }

    private func dot(_ item: Item) -> some View {
        Button { open(item.id) } label: {
            Text("\(item.id + 1)")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(item.mark == .right || item.mark == .wrong || item.mark == .done ? Color.white : item.mark == .blank ? Color.secondary : Color.primary)
                .frame(width: 32, height: 32)
                .background {
                    switch item.mark {
                    case .blank: Circle().strokeBorder(Color.primary.opacity(0.25), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    case .answered: Circle().fill(Color.primary.opacity(0.16))
                    case .right, .done: Circle().fill(VocabLook.right)
                    case .wrong: Circle().fill(VocabLook.wrong)
                    }
                }
                .overlay { if item.id == current { Circle().strokeBorder(TuttlesLook.accent, lineWidth: 2.5).padding(-4) } }
                .overlay(alignment: .topTrailing) {
                    if item.flagged { Image(systemName: "flag.fill").font(.system(size: 10)).foregroundStyle(VocabLook.amber).offset(x: 4, y: -4) }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .id(item.id)
        .accessibilityLabel("Question \(item.id + 1)\(item.flagged ? ", flagged" : "")")
        .accessibilityValue(["Not answered", "Answered", "Right", "Missed", "Gone over"][[Mark.blank, .answered, .right, .wrong, .done].firstIndex(of: item.mark) ?? 0])
    }
}

/// A question's page: on its own in a column, or for Reading beside its
/// passage (under it on a phone, in a panel that's pulled up and down).
struct SectionPage<Content: View>: View {
    let section: PracticeSection
    let index: Int
    var marks: [Range<Int>] = []
    /// Show the words that settle it.
    var showsProof = false
    var highlighting = false
    /// The question starts out of the way, so the passage is read first.
    var startsDown = false
    var onHighlight: (Range<Int>) -> Void = { _ in }
    var onErase: (Int) -> Bool = { _ in false }
    /// The question's been put out of the way of the passage, or brought up over it. Never on a Mac, where they're side by side.
    var onPassageOnly: (Bool) -> Void = { _ in }
    @ViewBuilder let content: Content
    #if os(iOS)
    @State private var panel = ReadingPanel.half
    @GestureState private var pull: CGFloat = 0
    #endif

    private var passage: Int? { section.questions[index].passage }

    var body: some View {
        if let passage {
            beside(passage)
        } else {
            scrolling { content.padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: 680).frame(maxWidth: .infinity) }
        }
    }

    /// Once the answer's shown, down to why: it's often off the bottom, and easily never seen.
    private func scrolling(@ViewBuilder _ page: () -> some View) -> some View {
        let page = page()
        return ScrollViewReader { scroll in
            ScrollView { page }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: showsProof) {
                    guard showsProof else { return }
                    Task {
                        // (The lesson has to be laid out before it can be gone to.)
                        try? await Task.sleep(for: .milliseconds(450))
                        withAnimation(.smooth) { scroll.scrollTo(SectionLesson.place, anchor: .top) }
                    }
                }
        }
        .id(index)
    }

    private func words(_ passage: Int, covered: CGFloat = 0) -> some View {
        ReadingPassageText(passage: section.passages[passage].text, marks: marks, proof: showsProof ? section.evidence(index) : [],
                           highlighting: highlighting, covered: covered, onHighlight: onHighlight, onErase: onErase)
            .id(passage)
    }

    private var question: some View {
        scrolling { content.padding(.horizontal, 16).padding(.vertical, 8) }
    }

    #if os(macOS)
    private func beside(_ passage: Int) -> some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: 12) {
                words(passage)
                    .background(ReadingLook.paper)
                    .clipShape(.rect(cornerRadius: VocabLook.cardRadius, style: .continuous))
                question.frame(width: min(500, max(340, geo.size.width * 0.42)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }
    #else
    private func beside(_ passage: Int) -> some View {
        GeometryReader { geo in
            let room = geo.size.height
            let settled = panel.height(in: room)
            let height = min(ReadingPanel.full.height(in: room), max(ReadingPanel.down.height(in: room), settled - pull))
            ZStack(alignment: .bottom) {
                words(passage, covered: settled).background(ReadingLook.paper)
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 38, height: 5).padding(.top, 8)
                        Button { panel = panel == .down ? .half : .down } label: {
                            Label(panel == .down ? "Question \(index + 1)" : "Read the passage", systemImage: panel == .down ? "chevron.up" : "chevron.down")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TuttlesLook.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .contentShape(.rect)
                    .simultaneousGesture(drag(room))
                    question
                        .opacity(panel == .down && pull == 0 ? 0 : 1)
                        .accessibilityHidden(panel == .down)
                }
                .frame(height: height, alignment: .top)
                .clipped()
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                        .fill(ReadingLook.panel)
                        .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
                }
            }
        }
        .animation(.snappy(duration: 0.3), value: panel)
        .onAppear { if startsDown { panel = .down } }
        // A new passage: read it first.
        .onChange(of: passage) { if startsDown { panel = .down } }
        .onChange(of: panel == .down) { _, down in onPassageOnly(down) }
    }

    private func drag(_ room: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($pull) { value, state, _ in state = value.translation.height }
            .onEnded { value in
                let landing = panel.height(in: room) - value.predictedEndTranslation.height
                let nearest = ReadingPanel.allCases.min { abs($0.height(in: room) - landing) < abs($1.height(in: room) - landing) }
                withAnimation(.snappy(duration: 0.3)) { panel = nearest ?? panel }
            }
    }
    #endif
}

/// Why a question's answer is the answer: what was wrong with what they
/// picked, how to work it out, and one thing to keep.
struct SectionLesson: View {
    let question: SectionQuestion
    let kind: SectionKind
    /// The wrong choices they picked, the first go before the second.
    let picks: [Int]

    static let place = "lesson"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(picks, id: \.self) { pick in
                if question.choices.indices.contains(pick), let why = question.choices[pick].why {
                    part("Why not \(SectionChoiceRow.letter(pick))\(question.choices[pick].trap.map { " · \($0)" } ?? "")", why, color: VocabLook.amberText)
                }
            }
            part("Why it's \(SectionChoiceRow.letter(question.answer))", question.why, color: VocabLook.rightText)
            if let steps = question.steps, !steps.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Step by step").font(.subheadline.weight(.semibold))
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)").font(.footnote.weight(.bold)).foregroundStyle(.secondary).frame(width: 16)
                            SectionText(text: step, math: kind.hasMath, size: 16)
                        }
                    }
                }
            }
            if question.passage != nil {
                Text("The words that settle it are in green in the passage.").font(.footnote.weight(.medium)).foregroundStyle(VocabLook.rightText)
            }
            if let tip = question.tip {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(VocabLook.amber)
                    SectionText(text: tip, math: kind.hasMath, size: 16)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(VocabLook.amber.opacity(0.13), in: .rect(cornerRadius: 16, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(Self.place)
    }

    private func part(_ title: String, _ text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            SectionText(text: text, math: kind.hasMath, size: 16)
        }
    }
}

/// How a section came out: the score, the time, and each kind of question.
struct SectionScore: View {
    let section: PracticeSection
    let result: SectionResult

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(result.correct)").font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                Text("of \(result.total) right").font(.title3.weight(.semibold))
            }
            if let stanine = result.stanine {
                Text("Estimated stanine \(stanine.text)").font(.title3.weight(.semibold)).monospacedDigit()
                    .accessibilityLabel("Estimated stanine \(stanine.spoken)")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(time)
                let blank = result.picked.count { $0 < 0 }
                if blank > 0 { Text("\(blank) left blank.") }
                let rushed = result.rushed(in: section).count
                if rushed > 0 { Text("\(rushed) rushed.") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Divider()
            ForEach(result.skills(in: section), id: \.name) { skill in
                HStack(spacing: 12) {
                    Text(skill.name).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                    ProgressView(value: Double(skill.right), total: Double(skill.total))
                        .tint(skill.right * 4 >= skill.total * 3 ? VocabLook.right : VocabLook.amber)
                        .frame(width: 96)
                        .accessibilityHidden(true)
                    Text("\(skill.right) of \(skill.total)").font(.subheadline).monospacedDigit().frame(width: 62, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ReadingLook.paper, in: .rect(cornerRadius: 24, style: .continuous))
    }

    private var time: String {
        let over = result.ms - section.limitMs
        let took = "Took \(VocabRules.clock(result.ms)) of the \(section.minutes) minutes."
        guard over > 0 else { return took }
        return "Took \(VocabRules.clock(result.ms)), \(VocabRules.clock(over)) over. \(result.inTime) right in the time."
    }
}
