import SwiftUI

// The kids' goal in Vocab: two hundred words, every one of them mastered by
// the day before the ISEE (Andrew, 2026-12-27, in place of the stages and
// their bosses, which are the parents' now). The words, and what each day asks
// for, come from the website (src/lib/words/goal.ts); what mastered means and
// what's asked next is src/lib/words/schedule.ts written again in Swift.

/// PackGoal in src/lib/words/offline.ts.
struct VocabGoal: Codable, Hashable {
    /// The first day of it, and the steps behind them then (`steps` below).
    struct Start: Codable, Hashable {
        let day: String
        let steps: Double
    }

    /// The words to master, in the order they're met.
    let words: [String]
    /// The last day of it.
    let by: String
    /// What mastering one takes: right on this many different days since it
    /// was last missed, this long from the first to the last.
    let days: Int
    let span: Int
    let start: Start
    /// How many were mastered when it began.
    let began: Int
    /// The questions each day has asked for.
    let asks: [String: Int]
    let refresherQuestions: Int
    let refresherEvery: Int

    /// What a day asks for; `latest` is the website's last word on it, for a
    /// day it hasn't been reached on yet.
    func ask(on day: String, latest: Int) -> Int {
        asks[day] ?? (day > (asks.keys.max() ?? by) ? latest : VocabRuleSet.dayQuestions)
    }
}

/// How the goal stands (GoalStanding in src/lib/words/goal.ts).
struct VocabStanding: Codable, Hashable {
    enum Pace: String, Codable { case ahead, on, behind }
    enum Refresher: String, Codable { case due, done }

    let target: Int
    let mastered: Int
    let by: String
    let pace: Pace
    /// About how many words ahead or behind, whichever `pace` says.
    let off: Int
    /// Today's refresher: to do, done, or none today.
    let refresher: Refresher?

    var isMet: Bool { mastered >= target }
    var paceText: String {
        if isMet { return "All of them" }
        return switch pace {
        case .on: "On track"
        case .ahead: "\(off) \(off == 1 ? "word" : "words") ahead"
        case .behind: "\(off) \(off == 1 ? "word" : "words") behind"
        }
    }
    var tint: Color { pace == .behind && !isMet ? VocabLook.amberText : VocabLook.rightText }
}

// MARK: - The rules (src/lib/words/schedule.ts and goal.ts)

extension VocabEngine {
    /// The fewest days between two of a word's right answers, and until a mastered one comes round by itself.
    private static let rightGap = 2
    private static let masteredGap = 14
    /// This close to where they should be is on track.
    private static let onTrack = 3

    /// A right answer to one of the kids' words, on a day it hadn't been answered yet (rightAgain).
    static func rightAgain(_ base: VocabProgress, _ counted: VocabProgress, form: String, today: String, now: String, goal: VocabGoal) -> VocabProgress {
        var next = counted
        next.correctDays = base.correctDays + 1
        next.lastCorrectOn = today
        if base.correctDays == 0 {
            next.rightSince = today
            next.formsRight = [form]
        }
        let spread = VocabDay.between(next.rightSince ?? today, today)
        let synonym = !next.item.hasPrefix("w:") || next.formsRight.contains { $0.hasPrefix("syn") }
        if base.stage >= 3 || (next.correctDays >= goal.days && spread >= goal.span && synonym) {
            next.stage = 3
            next.masteredAt = base.masteredAt ?? now
            next.dueOn = VocabDay.add(today, masteredGap)
            return next
        }
        next.stage = min(2, next.correctDays)
        next.dueOn = VocabDay.add(today, next.correctDays < goal.days - 1 ? rightGap : max(rightGap, goal.span - spread))
        return next
    }

    /// Days a word can wait and still be mastered by the last day.
    static func slack(_ p: VocabProgress, _ today: String, _ goal: VocabGoal) -> Int {
        let left = VocabDay.between(today, goal.by)
        if p.correctDays == 0 { return left - goal.span }
        let rest = rightGap * max(0, goal.days - p.correctDays - 1)
        let weekUp = goal.span - VocabDay.between(p.rightSince ?? today, today)
        return weekUp > left ? left - weekUp : left - rest
    }

    /// The next word to ask a kid, out of the ones they're to master (pickGoal).
    static func pickGoal(_ goal: VocabGoal, progress: Progress, today: String, position: Int, total: Int, asked askedList: [String]) -> Pick? {
        let asked = Set(askedList)
        let rows = goal.words.filter { !asked.contains($0) }
        // (In the list's order, which `ordered` keeps where nothing else decides.)
        let met = rows.compactMap { progress[$0] }.filter { $0.seen > 0 }

        // 1. Missed in an earlier session today: the session opens with a few of them.
        if position <= owedFirst(total), let owed = met.first(where: { owedToday($0, today) }) { return Pick(item: owed.item, why: "due") }

        // 2. New words and the ones due, turn about: those with the least time to spare first, and any it's too late for last.
        let open = met.filter { $0.stage < 3 && $0.lastSeenOn < today }
        let due = ordered(open.filter { $0.dueOn <= today }) { a, b in
            let (sa, sb) = (slack(a, today, goal), slack(b, today, goal))
            if (sa < 0) != (sb < 0) { return sb < 0 }
            return sa != sb ? sa < sb : a.dueOn < b.dueOn
        }
        let unmet = VocabDay.between(today, goal.by) >= goal.span ? rows.first { (progress[$0]?.seen ?? 0) == 0 } : nil
        if let unmet, position % 2 == 1 || due.isEmpty { return Pick(item: unmet, why: "new") }
        if let first = due.first { return Pick(item: first.item, why: "due") }

        // 3. All that's due is done: the ones not right yet, today's misses first.
        let learning = ordered(met.filter { $0.stage == 0 }) { a, b in
            let (oa, ob) = (owedToday(a, today), owedToday(b, today))
            return oa != ob ? oa : a.seen < b.seen
        }
        if let first = learning.first { return Pick(item: first.item, why: "extra") }
        // 4. The ones coming up soonest.
        if let first = ordered(open, by: { $0.dueOn < $1.dueOn }).first { return Pick(item: first.item, why: "early") }
        // 5. The mastered ones, the longest since they were asked first; then whatever's left.
        return refresh(met, today) ?? ordered(met) { $0.lastSeenOn < $1.lastSeenOn }.first.map { Pick(item: $0.item, why: "extra") }
    }

    private static func refresh(_ met: [VocabProgress], _ today: String) -> Pick? {
        ordered(met.filter { $0.stage >= 3 && $0.lastSeenOn < today }) { $0.lastSeenOn < $1.lastSeenOn }.first.map { Pick(item: $0.item, why: "known") }
    }

    /// The next word of a refresher: a mastered one, to see that it still is.
    static func pickRefresher(_ goal: VocabGoal, progress: Progress, today: String, asked: [String]) -> Pick? {
        refresh(goal.words.filter { !asked.contains($0) }.compactMap { progress[$0] }, today)
    }

    /// Whether today has a refresher in it. `days` are the ones they've finished one on.
    static func refresher(on today: String, days: [String], mastered: Int, goal: VocabGoal) -> VocabStanding.Refresher? {
        if days.contains(today) { return .done }
        let last = days.filter { $0 < today }.max()
        if mastered < goal.refresherQuestions || last.map({ VocabDay.between($0, today) < goal.refresherEvery }) == true { return nil }
        return .due
    }

    static func mastered(_ goal: VocabGoal, _ progress: Progress) -> Int {
        goal.words.filter { (progress[$0]?.stage ?? 0) >= 3 }.count
    }

    /// How far along the words are in all: a step for each day a word's been right on, up to the three it takes.
    static func steps(_ goal: VocabGoal, _ progress: Progress) -> Int {
        goal.words.reduce(0) { n, id in
            guard let p = progress[id] else { return n }
            return n + (p.stage >= 3 ? goal.days : min(p.correctDays, goal.days - 1))
        }
    }

    /// The steps they should have by the start of a day: quicker at first, since a word needs its first right answer a week before the end.
    static func expected(_ goal: VocabGoal, on today: String) -> Double {
        let whole = VocabDay.between(goal.start.day, goal.by) + 1
        let gone = min(whole, max(0, VocabDay.between(goal.start.day, today)))
        let left = 1 - Double(gone) / Double(whole)
        return goal.start.steps + (Double(goal.words.count * goal.days) - goal.start.steps) * (1 - left * left)
    }

    static func standing(_ goal: VocabGoal, progress: Progress, today: String, refreshed: [String]) -> VocabStanding {
        let mastered = mastered(goal, progress), target = goal.words.count
        let off = Int(((Double(steps(goal, progress)) - expected(goal, on: today)) / Double(goal.days)).rounded(.towardZero))
        let pace: VocabStanding.Pace = mastered >= target || off > onTrack ? .ahead : off < -onTrack ? .behind : .on
        return VocabStanding(target: target, mastered: mastered, by: goal.by, pace: pace, off: abs(off),
                             refresher: refresher(on: today, days: refreshed, mastered: mastered, goal: goal))
    }
}

// MARK: - On screen

/// How many of the words are mastered, against all of them, and whether that's where they should be by now.
struct VocabGoalMeter: View {
    let goal: VocabStanding

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(goal.mastered)")
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(goal.mastered)))
                Text("of \(goal.target) words mastered").font(.title3).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(VocabLook.right)
                        .frame(width: geo.size.width * min(1, Double(goal.mastered) / Double(max(1, goal.target))))
                }
            }
            .frame(height: 14)
            HStack {
                Text(goal.paceText).fontWeight(.semibold).foregroundStyle(goal.tint)
                Spacer()
                Text("by \(DashboardDates.date(goal.by).formatted(.dateTime.month(.wide).day()))").foregroundStyle(.secondary)
            }
            .font(.headline.weight(.regular))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Vocab's first screen for a kid: the goal, today's questions, and the words themselves.
struct VocabGoalHome: View {
    let overview: VocabOverview
    let goal: VocabStanding
    let starting: Bool
    let start: () -> Void
    let refresh: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VocabGoalMeter(goal: goal).padding(20).vocabGlass()
                if let day = overview.day {
                    VStack(alignment: .leading, spacing: 16) {
                        if let parts = day.parts {
                            ForEach(Array(parts.enumerated()), id: \.offset) { n, part in
                                row(part, part.done ? "Part \(n + 1) done" : "Part \(n + 1): \(part.left) to go")
                            }
                        } else {
                            row(day, day.done ? "Done today" : "\(day.left) to go today")
                        }
                    }
                    .padding(20)
                    .vocabGlass()
                }
                NavigationLink(value: Route.vocabList(kid: nil, name: nil)) {
                    HStack {
                        Label("My words", systemImage: "list.bullet")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .font(.body.weight(.medium))
                    .padding(20)
                    .contentShape(.rect)
                    .vocabGlass()
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .vocabColumn()
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if overview.isDoneToday, goal.refresher == .due {
                    main("Refresher", refresh)
                    extra("Do another", start)
                } else if overview.isDoneToday, overview.inProgress == nil {
                    extra("Do another", start)
                } else {
                    main(overview.inProgress != nil || (overview.day?.answered ?? 0) > 0 ? "Keep going" : "Start", start)
                    if goal.refresher == .due { extra("Refresher", refresh) }
                }
            }
            .disabled(starting)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .vocabColumn()
        }
    }

    private func row(_ goal: VocabOverview.Goal, _ title: String) -> some View {
        HStack(spacing: 16) {
            VocabDayRing(goal: goal)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(goal.done ? AnyShapeStyle(VocabLook.rightText) : AnyShapeStyle(.primary))
            Spacer(minLength: 0)
        }
    }

    private func main(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 40) }
            .buttonStyle(.glassProminent)
            .tint(TuttlesLook.accent)
    }

    private func extra(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 34) }
            .buttonStyle(.glass)
    }
}
