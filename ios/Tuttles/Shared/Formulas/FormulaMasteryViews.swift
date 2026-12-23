import SwiftUI

// How well the formulas are known, to look at: the kid's own card on Formulas'
// page, three dots on every row of the sheet, and for the parents a section of
// the dashboard for each kid with every formula behind it.

extension FormulaKnown.Standing {
    var name: String {
        switch self {
        case .new: "Not met"
        case .missed: "Missed"
        case .learning: "Learning"
        case .mastered: "Mastered"
        }
    }

    var fill: Color {
        switch self {
        case .new: .secondary.opacity(0.22)
        case .missed: VocabLook.amber
        case .learning: VocabLook.right.opacity(0.4)
        case .mastered: VocabLook.right
        }
    }
}

/// All of a level's formulas as one bar, mastered first, with how many of each under it.
struct FormulaMasteryBar: View {
    let level: VocabLevel
    let known: [String: FormulaKnown]
    private static let order: [FormulaKnown.Standing] = [.mastered, .learning, .missed, .new]

    var body: some View {
        let counts = Dictionary(grouping: FormulaSheet.formulas(level)) { known[$0.id]?.standing ?? .new }.mapValues(\.count)
        let shown = Self.order.filter { counts[$0, default: 0] > 0 }
        let all = max(1, counts.values.reduce(0, +))
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { space in
                let width = space.size.width - CGFloat(shown.count - 1) * 2
                HStack(spacing: 2) {
                    ForEach(shown, id: \.self) { s in
                        Rectangle().fill(s.fill).frame(width: max(0, width * CGFloat(counts[s, default: 0]) / CGFloat(all)))
                    }
                }
            }
            .frame(height: 12)
            .clipShape(.capsule)
            .accessibilityHidden(true)
            // Two to a line: four don't fit across a phone.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2), alignment: .leading, spacing: 6) {
                ForEach(shown, id: \.self) { s in
                    HStack(spacing: 6) {
                        Circle().fill(s.fill).frame(width: 9, height: 9)
                        Text("\(s.name) \(counts[s, default: 0])").monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

/// The three days it takes, filled in as they're got; amber when the last answer was a miss.
struct FormulaDots: View {
    let known: FormulaKnown?

    var body: some View {
        let standing = known?.standing ?? .new
        let right = min(known?.right ?? 0, FormulaRules.masteredDays)
        HStack(spacing: 4) {
            if standing == .mastered {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(VocabLook.right)
            } else {
                ForEach(0..<FormulaRules.masteredDays, id: \.self) { i in
                    Circle()
                        .fill(i < right ? VocabLook.right : .clear)
                        .strokeBorder(i < right ? VocabLook.right : standing == .missed ? VocabLook.amber : .secondary.opacity(0.45), lineWidth: 1.5)
                        .frame(width: 10, height: 10)
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(standing == .learning ? "Right on \(right) of \(FormulaRules.masteredDays) days" : standing.name)
    }
}

/// The day's formulas: how many are done and about how long the rest take.
struct FormulaTodayCard: View {
    let today: FormulaToday

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(.title2.weight(.bold))
                Spacer()
                Text("\(today.done) of \(today.total)")
                    .font(.title3.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(today.isDone ? VocabLook.rightText : .secondary)
            }
            ProgressView(value: Double(today.done), total: Double(max(1, today.total)))
                .tint(today.isDone ? VocabLook.right : TuttlesLook.accent)
                .accessibilityHidden(true)
            Text(today.isDone ? "Today's formulas are done."
                 : "\(today.left) to go, about \(today.minutesLeft) minute\(today.minutesLeft == 1 ? "" : "s").")
                .font(.subheadline)
                .foregroundStyle(today.isDone ? VocabLook.rightText : .secondary)
        }
        .padding(20)
        .vocabGlass(radius: 24)
    }
}

/// How many are mastered, on the kid's own page.
struct FormulaMasteryCard: View {
    let level: VocabLevel
    let known: [String: FormulaKnown]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mastered").font(.title2.weight(.bold))
                Spacer()
                Text("\(FormulaRules.mastered(level, known: known)) of \(FormulaSheet.formulas(level).count)")
                    .font(.title3.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            FormulaMasteryBar(level: level, known: known)
            Text("Get one right on the first try on three different days and it's mastered. A miss starts it over. The more you master, the fewer you get each day.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .vocabGlass(radius: 24)
    }
}

// MARK: - For the parents

/// One kid's formulas, opened from the dashboard.
struct FormulaProgress: Hashable {
    let name: String
    let level: VocabLevel
    let known: [String: FormulaKnown]
}

extension DashboardPayload.Kid {
    var formulaProgress: FormulaProgress? {
        formulas.map { FormulaProgress(name: name, level: level == "lower" ? .lower : .middle, known: $0.known) }
    }
}

/// The dashboard's section for each kid: how many are mastered, and the ones they miss most.
struct DashboardFormulas: View {
    let kids: [DashboardPayload.Kid]

    var body: some View {
        let shown = kids.filter { $0.formulas != nil }
        ForEach(shown) { kid in
            if let progress = kid.formulaProgress, let formulas = kid.formulas {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(formulas.mastered) of \(formulas.total) mastered").font(.headline)
                            Spacer()
                            Text("Today: \(formulas.today.done) of \(formulas.today.total)")
                                .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        FormulaMasteryBar(level: progress.level, known: progress.known)
                        let stuck = Self.stuck(progress)
                        if !stuck.isEmpty {
                            Text("**Missing most:** \(stuck.map(\.name).joined(separator: ", "))")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 6)
                    NavigationLink(value: Route.formulaProgress(progress)) {
                        Label("All of \(kid.name)'s formulas", systemImage: "list.bullet")
                    }
                } header: {
                    Text("\(kid.name)'s formulas")
                } footer: {
                    if kid.id == shown.last?.id {
                        Text("Mastered is right on the first try on three different days, and a miss starts the count over. The day's formulas are the ones not mastered yet, \(FormulaRules.mostADay) at most, so it gets shorter as they learn them.")
                    }
                }
            }
        }
    }

    /// The ones missed most that aren't mastered.
    static func stuck(_ progress: FormulaProgress, most: Int = 5) -> [Formula] {
        FormulaSheet.formulas(progress.level)
            .filter { (progress.known[$0.id]?.missed ?? 0) > 0 && progress.known[$0.id]?.standing != .mastered }
            .sorted { (progress.known[$0.id]?.missed ?? 0, $1.id) > (progress.known[$1.id]?.missed ?? 0, $0.id) }
            .prefix(most).map { $0 }
    }
}

/// Every formula and where it stands, the ones to work on first.
struct FormulaProgressView: View {
    let progress: FormulaProgress
    @State private var opened: Formula?

    var body: some View {
        PageList {
            ForEach([FormulaKnown.Standing.missed, .learning, .new, .mastered], id: \.self) { standing in
                let list = FormulaSheet.formulas(progress.level).filter { (progress.known[$0.id]?.standing ?? .new) == standing }
                    .sorted { (progress.known[$0.id]?.missed ?? 0) > (progress.known[$1.id]?.missed ?? 0) }
                if !list.isEmpty {
                    Section("\(standing.name) (\(list.count))") {
                        ForEach(list) { formula in
                            Button { opened = formula } label: { row(formula) }.tint(.primary)
                        }
                    }
                }
            }
        }
        .navigationTitle("\(progress.name)'s formulas")
        .sheet(item: $opened) { formula in
            NavigationStack { FormulaCardView(formula: formula) { opened = nil } }
        }
    }

    private func row(_ formula: Formula) -> some View {
        let known = progress.known[formula.id]
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(formula.name).font(.subheadline.weight(.medium))
                FormulaMath(latex: formula.latex, size: 17)
                if let known, known.missed > 0 {
                    Text("Missed \(known.missed) of \(known.seen)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            FormulaDots(known: known)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Made up, for the demo and trying things out: some of each.
enum DemoFormulas {
    static func known(_ level: VocabLevel) -> [String: FormulaKnown] {
        let today = MathStore.day()
        return Dictionary(uniqueKeysWithValues: FormulaSheet.formulas(level).enumerated().compactMap { i, f in
            switch i % 6 {
            case 0, 1: (f.id, FormulaKnown(right: 3, seen: 3 + i % 2, missed: i % 2, day: VocabDay.add(today, -1), due: VocabDay.add(today, 4), at: 1))
            case 2: (f.id, FormulaKnown(right: 2, seen: 2, day: VocabDay.add(today, -2), due: today, at: 1))
            case 3: (f.id, FormulaKnown(right: 1, seen: 3, missed: 1, day: VocabDay.add(today, -1), due: today, at: 1))
            case 4: (f.id, FormulaKnown(right: 0, seen: 3, missed: 1 + i % 4, day: VocabDay.add(today, -1), due: today, at: 1))
            default: nil
            }
        })
    }
}
