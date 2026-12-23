import SwiftUI

// The parents' side of Practice Tests: each kid's sections and how they went,
// and going through one's misses together. The answer stays hidden until it's
// asked for, so the kid can explain it first.

struct ParentSectionsPayload: Codable {
    struct Kid: Codable, Identifiable {
        let id: String
        let name: String
        let level: VocabLevel
        let plan: [SectionSlot]
        var results: [SectionResult]
        let sections: [PracticeSection]

        func section(_ id: String) -> PracticeSection? { sections.first { $0.id == id } }
    }
    var kids: [Kid]
}

@MainActor
@Observable
final class ParentSections {
    static let shared = ParentSections()
    private(set) var kids: [ParentSectionsPayload.Kid] = []
    private(set) var loaded = false
    /// The last tick couldn't be saved.
    private(set) var problem = false

    func load(_ store: ChatStore) async {
        defer { loaded = true }
        if store.isDemo {
            // What the kids have done in the demo, with the ticks made here.
            let ticked = Dictionary(uniqueKeysWithValues: kids.map { kid in
                (kid.id, Dictionary(uniqueKeysWithValues: kid.results.map { ($0.section, $0.reviewed) }))
            })
            kids = DemoSections.kids.map { kid in
                var kid = kid
                for i in kid.results.indices {
                    if let reviewed = ticked[kid.id]?[kid.results[i].section] { kid.results[i].reviewed = reviewed }
                }
                return kid
            }
            return
        }
        guard let token = try? await store.client.auth.session.accessToken else { return }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/parent/sections"))
        request.timeoutInterval = 60
        // No kid named: the parents' own look at both.
        store.authorize(&request, token: token)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let payload = try? SectionStore.decoder.decode(ParentSectionsPayload.self, from: data) else { return }
        kids = payload.kids
    }

    /// Tick a question as gone over, or take the tick off.
    func toggle(_ question: Int, kid: String, section: String, _ store: ChatStore) async {
        guard let k = kids.firstIndex(where: { $0.id == kid }), let r = kids[k].results.firstIndex(where: { $0.section == section }) else { return }
        let before = kids[k].results[r].reviewed
        let reviewed = before.contains(question) ? before.filter { $0 != question } : (before + [question]).sorted()
        kids[k].results[r].reviewed = reviewed
        problem = false
        guard !store.isDemo else { return }
        struct Body: Encodable { let kid: String; let section: String; let reviewed: [Int] }
        if let token = try? await store.client.auth.session.accessToken, let body = try? JSONEncoder().encode(Body(kid: kid, section: section, reviewed: reviewed)) {
            var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/parent/sections"))
            request.httpMethod = "POST"
            request.timeoutInterval = 20
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            store.authorize(&request, token: token)
            request.httpBody = body
            if let (_, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 { return }
        }
        // Not saved: the tick comes off again rather than looking as if it was.
        problem = true
        if let k = kids.firstIndex(where: { $0.id == kid }), let r = kids[k].results.firstIndex(where: { $0.section == section }),
           kids[k].results[r].reviewed == reviewed { kids[k].results[r].reviewed = before }
    }
}

/// Both kids' sections: the ones taken, the newest first, and what's next.
struct ParentSectionsView: View {
    @Environment(ChatStore.self) private var store
    private let sections = ParentSections.shared

    var body: some View {
        PageList {
            if sections.kids.isEmpty {
                if sections.loaded {
                    ContentUnavailableView("Couldn't load the practice tests", systemImage: "wifi.slash", description: Text("Check your connection and try again."))
                } else {
                    Section { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40) }
                }
            }
            ForEach(sections.kids) { kid in
                Section {
                    if kid.results.isEmpty { Text("\(kid.name) hasn't taken a section yet.").foregroundStyle(.secondary) }
                    ForEach(kid.results.sorted { $0.at > $1.at }, id: \.section) { result in
                        if let section = kid.section(result.section) {
                            NavigationLink(value: Route.sectionResult(kid: kid.id, section: result.section)) {
                                SectionRow(result: result, note: note(result, section))
                            }
                        }
                    }
                } header: {
                    Text("\(kid.name), \(kid.level.name)")
                } footer: {
                    if let next = kid.plan.first {
                        Text("Next: \(next.kind.name)\(next.section == nil ? ", once there are questions for it" : ""). \(kid.plan.count) to go.")
                    }
                }
            }
        }
        .navigationTitle("Practice Tests")
        .task { await sections.load(store) }
        .refreshable { await sections.load(store) }
    }

    private func note(_ result: SectionResult, _ section: PracticeSection) -> String {
        let misses = result.misses(in: section)
        guard !misses.isEmpty else { return "Every one right" }
        let done = misses.count { result.reviewed.contains($0) }
        return done == misses.count ? "Gone over together" : "\(misses.count - done) to go over together"
    }
}

/// One section with the kid beside you: the score, then its questions one at a time.
struct ParentSectionView: View {
    let kid: String
    let id: String
    @Environment(ChatStore.self) private var store
    /// The question being gone over; nil on the score.
    @State var open: Int?
    @State private var showAll = false
    private let sections = ParentSections.shared

    var body: some View {
        Group {
            if let who = sections.kids.first(where: { $0.id == kid }), let section = who.section(id),
               let result = who.results.first(where: { $0.section == id }) {
                page(who, section, result)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background { VocabBackdrop(mood: .calm) }
        .enlargesPictures(question: open)
        .inlineTitle()
        .task { if sections.kids.isEmpty { await sections.load(store) } }
    }

    @ViewBuilder private func page(_ who: ParentSectionsPayload.Kid, _ section: PracticeSection, _ result: SectionResult) -> some View {
        let misses = result.misses(in: section)
        let shown = showAll ? Array(section.questions.indices) : misses
        VStack(spacing: 0) {
            if let open {
                HStack(spacing: 12) {
                    Button { self.open = nil } label: { Label("Score", systemImage: "chart.bar").frame(height: 28) }.buttonStyle(.glass)
                    Spacer()
                    Picker("Show", selection: $showAll) {
                        Text("Misses").tag(false)
                        Text("All").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                    .onChange(of: showAll) { if !showAll, !misses.contains(open) { self.open = misses.first } }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                SectionStrip(items: shown.map {
                    .init(id: $0, mark: !misses.contains($0) ? .right : result.reviewed.contains($0) ? .done : .wrong)
                }, current: open) { self.open = $0 }
                .padding(.horizontal, 10)
                ParentQuestionView(name: who.name, section: section, result: result, index: open, missed: misses.contains(open),
                                   problem: sections.problem, tick: { tick(open, shown, result) }, next: { self.open = shown.first { $0 > open } })
                    .id(open)
            } else {
                score(who, section, result, misses)
            }
        }
        .navigationTitle("\(who.name) · \(section.kind.name)")
    }

    private func tick(_ question: Int, _ shown: [Int], _ result: SectionResult) {
        Task { await sections.toggle(question, kid: kid, section: id, store) }
        // Ticked: on to the next one.
        if !result.reviewed.contains(question) { open = shown.first { $0 > question } }
    }

    private func score(_ who: ParentSectionsPayload.Kid, _ section: PracticeSection, _ result: SectionResult, _ misses: [Int]) -> some View {
        let left = misses.filter { !result.reviewed.contains($0) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionScore(section: section, result: result)
                if !misses.isEmpty {
                    let again = misses.filter { result.retried[$0] >= 0 }
                    let got = again.count { result.retried[$0] == section.questions[$0].answer }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("The misses").font(.headline)
                        if again.count < misses.count { Text("\(who.name) still has \(misses.count - again.count) to try again alone.") }
                        if !again.isEmpty {
                            Text("\(got) of \(again.count) came right on a second try without the clock.")
                            if got > 0 { Text("Those are often rushing or misreading.") }
                            if got < again.count { Text("Start with the ones missed twice. They need teaching.") }
                        }
                        Divider()
                        ForEach(misses, id: \.self) { index in
                            Button { open = index } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Image(systemName: result.reviewed.contains(index) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(result.reviewed.contains(index) ? VocabLook.right : .secondary)
                                    Text("\(index + 1). \(section.questions[index].skill)")
                                    Spacer(minLength: 8)
                                    Text(SectionMiss(section, result, index).label).foregroundStyle(.secondary)
                                }
                                .contentShape(.rect)
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ReadingLook.paper, in: .rect(cornerRadius: 24, style: .continuous))
                }
                if section.isOriginal {
                    Text("Original practice questions, not from a published test.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .vocabColumn()
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            PracticeButton(misses.isEmpty ? "Look through the questions" : left.isEmpty ? "Look at the misses again" : "Go over \(left.count) with \(who.name)") {
                showAll = misses.isEmpty
                open = left.first ?? misses.first ?? 0
            }
        }
    }
}

/// How a question was missed, which says what to do about it.
struct SectionMiss {
    let label: String
    let ask: String

    /// Quicker than this and it was hardly read.
    static let rushedMs = 8_000

    init(_ section: PracticeSection, _ result: SectionResult, _ index: Int) {
        let answer = section.questions[index].answer
        let first = result.picked[index], second = result.retried[index]
        if second == answer {
            label = "Got it second time"
            ask = "Right on the second try. Ask what was different the second time, and what would have caught it the first."
        } else if second >= 0 {
            label = first < 0 ? "Blank, then missed" : "Missed twice"
            ask = "Missed again with no clock, so this one needs teaching. Work through it together from the first step."
        } else if first < 0 {
            label = "Left blank"
            ask = "Left blank. Ask what made it hard to start, and have a go at it together."
        } else if result.questionMs[index] < Self.rushedMs {
            label = "Rushed"
            ask = "Answered in \(max(1, result.questionMs[index] / 1000)) seconds. Ask for it to be read out loud before trying again."
        } else {
            label = "Missed"
            ask = "Ask what made \(SectionChoiceRow.letter(first)) look right before you show the answer."
        }
    }
}

private struct ParentQuestionView: View {
    let name: String
    let section: PracticeSection
    let result: SectionResult
    let index: Int
    let missed: Bool
    let problem: Bool
    let tick: () -> Void
    let next: () -> Void
    @State private var shown = false

    private var question: SectionQuestion { section.questions[index] }

    var body: some View {
        let first = result.picked[index], second = result.retried[index]
        VStack(spacing: 0) {
            SectionPage(section: section, index: index, showsProof: shown) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(question.skill) · \(VocabRules.clock(result.questionMs[index]))\(result.late.contains(index) ? ", after time was up" : "")")
                            .foregroundStyle(.secondary)
                        if missed { Label(SectionMiss(section, result, index).ask, systemImage: "bubble.left.and.text.bubble.right") }
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    SectionQuestionBody(question: question, kind: section.kind)
                    VStack(spacing: 9) {
                        ForEach(Array(question.choices.enumerated()), id: \.offset) { at, choice in
                            SectionChoiceRow(index: at, choice: choice, math: section.kind.hasMath, look: look(at, first, second), note: note(at, first, second))
                        }
                    }
                    if shown {
                        SectionLesson(question: question, kind: section.kind, picks: [first, second].filter { $0 >= 0 && $0 != question.answer })
                    } else {
                        Button { withAnimation(.snappy) { shown = true } } label: {
                            Text("Show the answer and why").frame(maxWidth: .infinity).frame(height: 32)
                        }
                        .buttonStyle(.glass)
                    }
                    if result.reviewed.contains(index) {
                        HStack {
                            Label("Gone over together", systemImage: "checkmark.circle.fill").foregroundStyle(VocabLook.rightText)
                            Spacer()
                            Button("Undo", action: tick)
                        }
                        .font(.subheadline)
                    }
                    if problem { Text("That tick couldn't be saved. Check your connection and try again.").font(.footnote).foregroundStyle(VocabLook.wrong) }
                }
            }
            if missed, !result.reviewed.contains(index) {
                PracticeButton("We went over this", action: tick)
            } else {
                PracticeButton("Next", action: next)
            }
        }
    }

    private func note(_ at: Int, _ first: Int, _ second: Int) -> String? {
        if at == first { return second >= 0 ? "First pick" : "\(name)'s pick" }
        // (Which one was picked the second time gives the answer away if it was right.)
        return at == second && (shown || second != question.answer) ? "Second try" : nil
    }

    private func look(_ at: Int, _ first: Int, _ second: Int) -> SectionChoiceRow.Look {
        if shown, at == question.answer { return .right }
        if missed, at == first || (at == second && second != question.answer) { return .wrong }
        return shown ? .quiet : .open
    }
}
