import SwiftUI

// After a miss, before the stars: a screen of its own for the question that
// ended the run (Andrew: "dedicate a view to teaching them why they got that
// answer wrong and how to think about it right"). Why their choice wasn't
// it, how to think it through, and one idea to keep, typed out to be read
// along with. The way on to what the run earned waits for the last letter.

/// A miss's lesson as it's typed: each line, in reading order.
private struct MathLessonScript {
    let said: TypedPiece
    let why: TypedPiece?
    let steps: [TypedPiece]
    let answer: TypedPiece
    let idea: TypedPiece?
    let total: Double
    /// Where each line starts, to keep the one being typed in view.
    var marks: [Double] { ([said, why].compactMap(\.self) + steps + [answer] + [idea].compactMap(\.self)).map(\.from) }

    init(question q: MathQuestion, chosen: Int?) {
        var script = TypeScript()
        let lesson = MathTeach.lesson(q.id)
        let picked = chosen.flatMap { q.choices.indices.contains($0) ? q.choices[$0] : nil }
        // Typed: why, and how to think about it. What they said, the answer and the yellow idea
        // card just show (Andrew: the idea comes in whole).
        said = script.add(math: picked.map { "You said " + $0 + "." } ?? "You ran out of time.", typed: false)
        why = picked.flatMap { MathTeach.why(q.id, choice: $0) }.map { script.add(math: $0) }
        // Without a lesson written for it, the bank's own worked answer.
        let lines = lesson?.steps ?? q.explanation.components(separatedBy: "\n").filter { !$0.isEmpty }
        steps = lines.map { script.add(math: $0) }
        answer = script.add(math: "The answer is " + q.choices[q.answer] + ".", typed: false)
        idea = lesson.map { script.add(math: $0.idea, typed: false) }
        total = script.total
    }
}

struct MathLessonView: View {
    let ending: MathSession.Ending
    let question: MathQuestion
    let next: () -> Void
    @State private var typed = false

    var body: some View {
        let script = MathLessonScript(question: question, chosen: ending.chosen)
        ZStack {
            // As the results: the hallway still there, blurred and well back.
            Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).ignoresSafeArea()
            Color.black.opacity(0.45).ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        Text("Caught")
                            .font(.system(size: 46, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.top, 24)
                        if !ending.line.isEmpty {
                            Text("“\(ending.line)”")
                                .font(.system(.body, design: .serif).italic())
                                .foregroundStyle(.white.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                        Typewriter(total: script.total, done: $typed) {
                            card(script)
                                .background { TypedFollow(marks: script.marks, proxy: proxy) }
                        }
                        Color.clear.frame(height: 110)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            VStack {
                Spacer()
                Button(action: next) {
                    Label("See your stars", systemImage: "star.fill")
                        .font(.system(.title3, design: .rounded).weight(.black)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .opacity(typed ? 1 : 0.45)
                }
                .disabled(!typed)
                .keyboardShortcut(.defaultAction)
                .glassEffect(typed ? .regular.tint(TuttlesLook.accent).interactive() : .regular, in: .capsule)
                .animation(.snappy, value: typed)
                .accessibilityHint(typed ? "" : "Waits until the lesson is read")
                .padding(.horizontal, 16)
                .padding(.top, 36)
                .padding(.bottom, 12)
                .background {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.45),
                                           .init(color: .black.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: typed) { _, now in now }
    }

    private func card(_ script: MathLessonScript) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ending.chosen == nil ? "The one you ran out of time on" : "The one that got you")
                .font(.system(.caption, design: .rounded).weight(.heavy))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            // The question as they saw it: that's already been read.
            MathQuestionBody(question: question, size: 18)

            Divider()

            // What they said, and why it isn't it.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: ending.chosen == nil ? "clock.fill" : "xmark.circle.fill").foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 6) {
                    TypedMath(piece: script.said, size: 17, weight: .bold)
                    if let why = script.why { TypedMath(piece: why, size: 17).id(why.from) }
                }
            }
            .id(script.said.from)

            // How to think about it, a step at a time.
            VStack(alignment: .leading, spacing: 10) {
                Text("How to think about it")
                    .font(.system(.caption, design: .rounded).weight(.heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(TuttlesLook.accent)
                    .typedAppear(script.steps.first ?? script.answer)
                ForEach(Array(script.steps.enumerated()), id: \.offset) { n, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(n + 1)")
                            .font(.system(.footnote, design: .rounded).weight(.heavy))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(TuttlesLook.accent, in: .circle)
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                            .typedAppear(step)
                        TypedMath(piece: step, size: 17)
                    }
                    .id(step.from)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).typedAppear(script.answer)
                    TypedMath(piece: script.answer, size: 17, weight: .heavy)
                }
                .id(script.answer.from)
            }

            // One thing to keep.
            if let idea = script.idea {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(.yellow)
                    TypedMath(piece: idea, size: 16, weight: .semibold)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.yellow.opacity(0.14), in: .rect(cornerRadius: 16, style: .continuous))
                .typedAppear(idea)
                .id(idea.from)
            } else {
                Text("It'll come round again.")
                    .font(.system(.caption, design: .serif).italic())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 14)
    }
}
