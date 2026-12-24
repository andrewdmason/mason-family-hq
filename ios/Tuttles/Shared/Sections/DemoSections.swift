import Foundation

/// Sections for the demo and the tests, short ones made from the banks in the app. Quantitative Reasoning, the
/// one they've already taken, is as long as the real one, so it has a stanine.
@MainActor
enum DemoSections {
    static func section(_ kind: SectionKind, _ level: VocabLevel) -> PracticeSection {
        let passages = Array(ReadingBank.passages(level).prefix(2))
        let questions: [SectionQuestion] = switch kind {
        case .verbal: verbal
        case .reading: passages.enumerated().flatMap { at, passage in
            passage.questions.map { q in
                SectionQuestion(id: q.id, skill: q.kind.name, stem: q.stem,
                                choices: q.choices.map { SectionChoice(text: $0.text, why: $0.why, trap: $0.trap?.name) },
                                answer: q.answer, why: q.why, tip: q.kind.tip, passage: at, evidence: q.evidence)
            }
        }
        case .quantitative, .math: maths(kind == .math ? "ma" : "qr", level)
        }
        return PracticeSection(id: kind == .reading ? "reading:" + passages.map(\.id).joined(separator: "+") : "tuttles-demo-\(kind.rawValue)",
                               level: level, kind: kind, minutes: kind == .verbal ? 4 : kind == .quantitative ? 35 : 12, title: "Demo", source: "Written for Tuttles", questions: questions,
                               passages: kind == .reading ? passages.map { .init(title: $0.title, paragraphs: $0.paragraphs) } : [])
    }

    private static func maths(_ part: String, _ level: VocabLevel) -> [SectionQuestion] {
        let all = MathBank.questions(level).filter { $0.section == part }
        let long = part == "qr"
        let some = all.filter { $0.diagram != nil }.prefix(long ? 8 : 4) + all.filter { $0.diagram == nil && $0.type != "comparison" }.prefix(long ? 18 : 6)
        var made = (some + all.filter { $0.type == "comparison" }.prefix(long ? 11 : 2)).map { q in
            let lesson = MathTeach.lesson(q.id)
            return SectionQuestion(id: q.id, skill: q.type == "comparison" ? "Comparisons" : q.topic.capitalized, stem: q.prompt,
                                   columnA: q.columnA, columnB: q.columnB,
                                   choices: q.choices.enumerated().map { SectionChoice(text: $1, why: $0 == q.answer ? nil : lesson?.wrong[$1] ?? "Not this one.") },
                                   answer: q.answer, why: q.explanation, steps: lesson?.steps, tip: lesson?.idea, diagram: q.diagram)
        }
        #if DEBUG
        // `--sections-picture=<file.png>`: the first question asks about that picture, to see how one reads.
        let flag = "--sections-picture="
        if let path = CommandLine.arguments.first(where: { $0.hasPrefix(flag) })?.dropFirst(flag.count),
           let picture = FileManager.default.contents(atPath: String(path)), let q = made.first {
            made[0] = SectionQuestion(id: "picture", skill: q.skill, stem: "Which figure comes next in the pattern?",
                                      choices: q.choices, answer: q.answer, why: q.why, image: picture.base64EncodedString())
        }
        #endif
        return made
    }

    private static var verbal: [SectionQuestion] {
        func one(_ skill: String, _ stem: String, _ answer: String, _ wrong: [(String, String)], _ why: String) -> SectionQuestion {
            let choices = [SectionChoice(text: wrong[0].0, why: wrong[0].1), SectionChoice(text: answer),
                           SectionChoice(text: wrong[1].0, why: wrong[1].1), SectionChoice(text: wrong[2].0, why: wrong[2].1)]
            return SectionQuestion(id: stem, skill: skill, stem: stem, choices: choices, answer: 1, why: why, tip: "Say your own word first, then find the choice closest to it.")
        }
        return [
            one("Synonyms", "CANDID", "honest", [("candied", "It only looks like candid."), ("secret", "That's nearly the opposite."), ("cheerful", "A candid person may be gloomy.")], "Candid means open and honest."),
            one("Synonyms", "SCARCE", "rare", [("scary", "It only sounds like scarce."), ("plentiful", "That's the opposite."), ("tiny", "Scarce is about how many, not how big.")], "Scarce means hard to find."),
            one("Synonyms", "RELUCTANT", "unwilling", [("relaxed", "It only looks like reluctant."), ("eager", "That's the opposite."), ("sleepy", "Someone tired may be reluctant, but it isn't what it means.")], "Reluctant means not wanting to."),
            one("Sentence completion", "Because the trail was so _____, the hikers had to rest every few minutes.", "steep", [("scenic", "A pretty view doesn't tire you out."), ("level", "A level trail would be easy."), ("famous", "Being well known doesn't make it hard.")], "Resting every few minutes says the climb was hard."),
            one("Sentence completion", "Although the puppy looked _____, it had just chewed through a pair of shoes.", "innocent", [("guilty", "Although needs a contrast with what it did."), ("hungry", "That doesn't contrast with chewing shoes."), ("large", "Its size isn't the surprise.")], "Although sets up a contrast: it looked as if it had done nothing."),
        ]
    }

    /// Finished a while ago, to the minute: a few wrong, one blank, some tried again.
    static func result(_ section: PracticeSection, daysAgo: Int, tried: Bool = true, asOf today: Date = .now) -> SectionResult {
        let attempt = SectionAttempt(section)
        func seconds(on index: Int) -> Double { index % 5 == 1 ? 5 : 31 }
        // Counted back from the finish, so one taken late in the evening doesn't end on the next day.
        var now = today.addingTimeInterval(-Double(daysAgo) * 86_400 - section.questions.indices.map(seconds).reduce(0, +))
        attempt.run(at: now)
        for (index, question) in section.questions.enumerated() {
            attempt.go(to: index, at: now)
            now += seconds(on: index)
            if index % 7 == 4 { continue }
            attempt.pick(index % 5 == 1 || index % 6 == 3 ? (question.answer + 1) % 4 : question.answer, at: now)
        }
        var result = attempt.finish(at: now)
        if tried {
            for (n, miss) in result.misses(in: section).enumerated() {
                result.retried[miss] = n % 2 == 0 ? section.questions[miss].answer : (section.questions[miss].answer + 2) % 4
            }
        }
        return result
    }

    static func payload(_ level: VocabLevel) -> SectionStore.Payload {
        let all = SectionKind.allCases.map { section($0, level) }
        let quant = all[1]
        let plan = [all[0], all[2], all[3]].map { SectionSlot(kind: $0.kind, section: $0.id) }
            + [.verbal, .quantitative, .reading, .math].map { SectionSlot(kind: $0, section: nil) }
        return .init(level: level, plan: plan, sections: all, results: [result(quant, daysAgo: 1, tried: false)])
    }

    /// What each kid has taken in the demo, for the parents.
    static var kids: [ParentSectionsPayload.Kid] {
        [DemoFamily.oscar, DemoFamily.sebastian].map { kid in
            let store = SectionStore.shared
            store.openDemo(kid)
            var results = store.results
            // One miss of the one taken before the demo began has been gone over.
            if let last = results.indices.last, let section = store.section(results[last].section) {
                results[last].reviewed = Array(results[last].misses(in: section).prefix(1))
            }
            return .init(id: kid.id.uuidString.lowercased(), name: kid.name, level: kid.level, plan: store.plan,
                         results: results, sections: results.compactMap { store.section($0.section) })
        }
    }
}
