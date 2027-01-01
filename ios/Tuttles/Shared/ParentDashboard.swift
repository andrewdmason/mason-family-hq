import Charts
import SwiftUI

// The Parent Dashboard: the parents' one look at how the kids are doing
// (/tuttles/api/parent/dashboard, src/lib/tuttles/dashboard.ts). Both kids at
// once, no picking between them (Andrew, 2026-11-30): first whether each has done
// today's studying, as the kid sees it on Today (Andrew, 2026-12-23), then the minutes each
// spent on Vocab, Reading and Formulas on each of the last seven days (Andrew,
// 2026-12-17 and 23), then today's against each one's goal and how many were right, then the last four weeks of each as charts, then the words each kid needs to work on, a
// line a word. Only This week sits beside it in the menu.

struct DashboardPayload: Decodable {
    struct Day: Decodable, Hashable, Identifiable {
        let day: String
        let vocabMs: Int
        let vocabAnswered: Int
        let vocabCorrect: Int
        let vocabDone: Bool
        let mathAnswered: Int
        let mathCorrect: Int
        let mastered: Int
        /// Reading passages finished, and their questions. Nil from an older website.
        var readingDone: Int? = nil
        var readingAnswered: Int? = nil
        var readingCorrect: Int? = nil
        /// Time spent on those passages. Nil from an older website.
        var readingMs: Int? = nil
        /// Time on Formulas (the quiz and the sheet), and its questions, right on the first try. Nil from an older website.
        var formulasMs: Int? = nil
        var formulasAnswered: Int? = nil
        var formulasCorrect: Int? = nil
        /// The day's formulas were all done. Nil from an older website.
        var formulasMet: Bool? = nil
        /// Time on Times tables, and its questions. Nil from an older website.
        var timesMs: Int? = nil
        var timesAnswered: Int? = nil
        var timesCorrect: Int? = nil
        /// The day's right answers were all there. Nil from an older website.
        var timesMet: Bool? = nil
        var id: String { day }
        var date: Date { DashboardDates.date(day) }
        var vocabMinutes: Double { Double(vocabMs) / 60_000 }
        var passages: Int { readingDone ?? 0 }
        var formulasMinutes: Double { Double(formulasMs ?? 0) / 60_000 }
        var formulasDone: Bool { formulasMet ?? ((formulasMs ?? 0) >= FormulaRules.dailyMs) }
    }
    struct Week: Decodable, Hashable, Identifiable {
        let start: String
        let vocabMs: Int
        let vocabAnswered: Int
        let vocabCorrect: Int
        let vocabDaysDone: Int
        let mathAnswered: Int
        let mathCorrect: Int
        let masteredGained: Int
        var id: String { start }
    }
    struct Word: Decodable, Hashable, Identifiable {
        let id: String
        let title: String
        let kind: String
        let pos: String
        let meaning: String
        let example: String
        let hook: String
        let misses: Int
        /// "trouble" (missed again and again) or "due" (up for review now, not yet sure).
        let reason: String
    }
    /// Math, past the day-by-day: what's going wrong, and their bests.
    struct Math: Decodable, Hashable {
        struct Topic: Decodable, Hashable {
            /// "qr" (Quantitative Reasoning) or "ma" (Mathematics Achievement).
            let section: String
            let topic: String
            let answered: Int
            let correct: Int
            let avgMs: Int
        }
        struct Miss: Decodable, Hashable {
            /// The question's id in the bank (Shared/Math/MathBank.swift).
            let question: String
            let topic: String
            let section: String
            let at: String
            let timedOut: Bool
        }
        struct Best: Decodable, Hashable {
            let score: Int
            let waves: Int
            let depth: Int
            let streak: Int
        }
        /// Days in a row with the day's twenty answered.
        let streak: Int
        /// The few topics they get wrong most, the worst first.
        let topics: [Topic]
        /// The questions missed lately, the newest first.
        let misses: [Miss]
        let best: Best
        let runs: Int
        let answeredTotal: Int
        let correctTotal: Int
    }
    /// What's in their purse, and how big the house has got.
    struct House: Decodable, Hashable {
        let coins: Int
        let gems: Int
        let rooms: Int
    }
    /// How well each times tables fact is known.
    struct Times: Decodable, Hashable {
        struct Stuck: Decodable, Hashable {
            /// "7x8" (TimesFact.id).
            let fact: String
            let missed: Int
        }
        let known: Int
        let total: Int
        /// The falling game: the most points in one, and the highest level reached.
        let best: Int
        let top: Int
        /// Each fact met, and its stage (TimesKnown.stage).
        let stages: [String: Int]
        /// The ones missed most that still aren't known.
        let stuck: [Stuck]
        /// How long a right answer usually takes, and the ones that are right but slow.
        let usualMs: Int?
        struct Slow: Decodable, Hashable {
            let fact: String
            let ms: Int
        }
        let slow: [Slow]
        /// Every fact met, and how long a right answer takes, lately; 0 when there hasn't been one. Nil from an older website.
        var speeds: [String: Int]? = nil
    }
    /// Today's formulas, and how well each one is known (FormulaMastery.swift).
    struct Formulas: Decodable, Hashable {
        struct Today: Decodable, Hashable {
            let done: Int
            let total: Int
        }
        let today: Today
        let mastered: Int
        let total: Int
        let known: [String: FormulaKnown]
    }
    struct Kid: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        let level: String
        let totalWords: Int
        let mastered: Int
        let days: [Day]
        let weeks: [Week]
        let practice: [Word]
        /// The words they're to master by the test, how that's going, and of the mastered ones asked again in
        /// refreshers, how many they still had. Nil from an older website.
        struct Goal: Codable, Hashable {
            let target: Int
            let mastered: Int
            let by: String
            let pace: VocabStanding.Pace
            let off: Int
            let refresher: VocabStanding.Refresher?
            let kept: Int
            let checked: Int

            var standing: VocabStanding { .init(target: target, mastered: mastered, by: by, pace: pace, off: off, refresher: refresher) }
        }
        var goal: Goal? = nil
        /// What each day asks of them for the ISEE, the last week and the next (StudyPlan.swift). Nil from an older website.
        var study: [StudyDay]? = nil
        /// Questions missed on practice sections that a parent hasn't gone over with them yet. Nil from an older website.
        var toReview: Int? = nil
        /// Days in a row with Vocab's questions done. These three are nil from an older website.
        var vocabStreak: Int? = nil
        var math: Math? = nil
        /// Nil too when they've never opened the house.
        var house: House? = nil
        /// Nil until they've answered one.
        var times: Times? = nil
        /// Nil from an older website.
        var formulas: Formulas? = nil

        /// Times tables is for both of them (Andrew, 2026-12-23). False only from a website that doesn't have it yet.
        var doesTimes: Bool { days.contains { $0.timesMs != nil } }
    }
    let today: String
    let kids: [Kid]
    /// Days until the ISEE. Nil from an older website.
    var daysLeft: Int? = nil
}

enum DashboardDates {
    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// A tick a week along the bottom of a chart, with its date.
    static var weekAxis: some AxisContent {
        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
            AxisGridLine()
            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
        }
    }

    /// A day as the website writes it ("2026-11-26"), as noon that day here.
    static func date(_ day: String) -> Date {
        (parser.date(from: day) ?? .now).addingTimeInterval(12 * 3600)
    }
}

extension ChatStore {
    /// The Parent Dashboard's numbers. Nil with no connection, or for anyone but a parent.
    func loadDashboard() async -> DashboardPayload? {
        if isDemo { return DemoDashboard.payload }
        guard let token = try? await client.auth.session.accessToken else { return nil }
        var request = URLRequest(url: Self.websiteURL.appending(path: "tuttles/api/parent/dashboard"))
        request.timeoutInterval = 60
        // No kid named: this is the parents' own look at both kids.
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(DashboardPayload.self, from: data)
    }
}

struct ParentDashboardView: View {
    @Environment(ChatStore.self) private var store
    @State private var payload: DashboardPayload?
    @State private var loaded = false

    var body: some View {
        PageList {
            if let payload, !payload.kids.isEmpty {
                ParentDashboardSections(payload: payload)
            } else if loaded {
                ContentUnavailableView("Couldn't load the dashboard", systemImage: "wifi.slash",
                                       description: Text("Pull down to try again."))
            } else {
                Section { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40) }
            }
        }
        .navigationTitle("Parent Dashboard")
        // On coming back to it too: going over the last of the misses finishes a section.
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        async let ready: Void = Readiness.shared.loadFamily(store)
        await ParentSections.shared.settled()
        if let fresh = await store.loadDashboard() {
            payload = fresh
            if store.isDemo { await ParentSections.shared.load(store) } else { ParentSections.shared.counted(fresh) }
        }
        await ready
        loaded = true
    }
}

/// The page's sections, given the numbers: today's studying, the week's minutes, today, the charts, the words.
struct ParentDashboardSections: View {
    let payload: DashboardPayload

    var body: some View {
        DashboardStudy(payload: payload)
        DashboardGoal(kids: payload.kids)
        DashboardReadiness()
        DashboardMinutes(kids: payload.kids)
        DashboardToday(payload: payload)
        DashboardFormulas(kids: payload.kids)
        DashboardTimes(kids: payload.kids)
        DashboardCharts(kids: payload.kids)
        DashboardWords(kids: payload.kids)
    }
}

/// Each kid's color on the page: the dot by their name and their bars and lines in the charts.
enum DashboardKids {
    static let palette: [Color] = [.blue, .orange, .green, .purple]
    static func color(_ index: Int) -> Color { palette[index % palette.count] }
    static func colors(_ kids: [DashboardPayload.Kid]) -> [Color] { kids.indices.map(color) }
}

/// How many of a day's (or a week's) answers were right, as a whole percent.
enum DashboardScore {
    static func percent(_ right: Int, of total: Int) -> Int {
        total == 0 ? 0 : Int((Double(right) / Double(total) * 100).rounded())
    }

    /// Green when it's going well, red when it isn't, plain in between.
    static func color(_ right: Int, of total: Int) -> Color {
        let p = percent(right, of: total)
        return p >= 85 ? .green : p < 60 ? .red : .secondary
    }

    /// For each day, the share right over the seven days up to it: a day on
    /// its own is too few answers to say much. Nil while those seven have none.
    static func trailing(_ days: [DashboardPayload.Day], _ score: (DashboardPayload.Day) -> (right: Int, total: Int)) -> [(date: Date, percent: Int)] {
        days.indices.compactMap { i in
            let window = days[max(0, i - 6)...i].map(score)
            let total = window.reduce(0) { $0 + $1.total }
            guard total > 0 else { return nil }
            return (days[i].date, percent(window.reduce(0) { $0 + $1.right }, of: total))
        }
    }
}

/// Vocab, Reading, Formulas and Times tables, where a chart tells them apart by color: not the kids'
/// colors, which the other charts use.
enum DashboardSubject: String, CaseIterable, Identifiable {
    case vocab = "Vocab", reading = "Reading", formulas = "Formulas", times = "Times Tables"
    var id: String { rawValue }

    /// Nil when an older website doesn't send it.
    func ms(_ day: DashboardPayload.Day) -> Int? {
        switch self {
        case .vocab: day.vocabMs
        case .reading: day.readingMs
        case .formulas: day.formulasMs
        case .times: day.timesMs
        }
    }

    /// The ones a kid does.
    static func of(_ kid: DashboardPayload.Kid) -> [DashboardSubject] {
        allCases.filter { $0 != .times || kid.doesTimes }
    }

    /// Picked to tell apart when color-blind, and to stand out from the page, light and dark.
    func color(_ scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.vocab, .dark): Color(red: 0x7D / 255, green: 0x7A / 255, blue: 0xFF / 255)
        case (.vocab, _): Color(red: 0x58 / 255, green: 0x56 / 255, blue: 0xD6 / 255)
        case (.reading, .dark): Color(red: 0x1F / 255, green: 0xA3 / 255, blue: 0xB8 / 255)
        case (.reading, _): Color(red: 0x1A / 255, green: 0x93 / 255, blue: 0xA8 / 255)
        case (.formulas, .dark): Color(red: 0xD9 / 255, green: 0x82 / 255, blue: 0x2B / 255)
        case (.formulas, _): Color(red: 0xC2 / 255, green: 0x57 / 255, blue: 0x0C / 255)
        case (.times, .dark): Color(red: 0xE0 / 255, green: 0x5C / 255, blue: 0x9A / 255)
        case (.times, _): Color(red: 0xB8 / 255, green: 0x2E / 255, blue: 0x73 / 255)
        }
    }

    /// Whole minutes, as the Today table counts them: "12", "0", and "<1" for a start that didn't come to one.
    static func minutes(_ ms: Int) -> String {
        ms > 0 && ms < 60_000 ? "<1" : "\(ms / 60_000)"
    }

    /// A week's worth: "45 min", "1 hr 5 min".
    static func total(_ ms: Int) -> String {
        let minutes = ms / 60_000
        guard minutes >= 60 else { return "\(self.minutes(ms)) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(minutes % 60) min"
    }
}

/// How each kid is doing with the words they're to master by the test, and
/// how many of the mastered ones they still had when a refresher asked again.
private struct DashboardGoal: View {
    let kids: [DashboardPayload.Kid]

    var body: some View {
        // (Nothing from an older website.)
        if kids.contains(where: { $0.goal != nil }) {
            Section {
                #if os(macOS)
                HStack(alignment: .top, spacing: 28) { ForEach(kids) { card($0) } }.padding(.vertical, 6)
                #else
                ForEach(kids) { card($0).padding(.vertical, 6) }
                #endif
            } header: {
                Text("Vocab words mastered")
            }
        }
    }

    @ViewBuilder
    private func card(_ kid: DashboardPayload.Kid) -> some View {
        if let goal = kid.goal {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(kid.name).font(.headline)
                    Spacer(minLength: 8)
                    Text("\(goal.mastered) of \(goal.target)").font(.headline.monospacedDigit())
                }
                ProgressView(value: Double(min(goal.mastered, goal.target)), total: Double(max(1, goal.target))).tint(VocabLook.right)
                HStack {
                    Text(goal.standing.paceText).foregroundStyle(goal.standing.tint)
                    Spacer(minLength: 8)
                    if goal.checked > 0 {
                        Text("Refreshers: \(goal.kept) of \(goal.checked) right").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

/// The top of the page: how long each kid spent on Vocab, Reading and
/// Formulas on each of the last seven days. A chart a kid, to the same scale, the minutes
/// written over every bar so there's no axis to read them off.
private struct DashboardMinutes: View {
    let kids: [DashboardPayload.Kid]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Section {
            #if os(macOS)
            HStack(alignment: .top, spacing: 28) { ForEach(kids) { chart($0) } }
                .padding(.vertical, 6)
            #else
            ForEach(kids) { chart($0).padding(.vertical, 6) }
            #endif
        } header: {
            Text("Minutes a day, last 7 days")
        } footer: {
            Text("The goal is the day's questions of Vocab\(kids.contains(where: \.doesTimes) ? ", the day's Times Tables" : "") and the day's Formulas. Reading counts once a passage is finished, 20 minutes at most for each.")
        }
    }

    private func week(_ kid: DashboardPayload.Kid) -> [DashboardPayload.Day] { Array(kid.days.suffix(7)) }

    /// The top of every kid's chart, so a bar as tall means as long; some room over the tallest for its number.
    private var top: Double {
        let most = kids.flatMap(week).flatMap { day in DashboardSubject.allCases.compactMap { $0.ms(day) } }.max() ?? 0
        return max(10, Double(most) / 60_000) * 1.15
    }

    private func chart(_ kid: DashboardPayload.Kid) -> some View {
        let days = week(kid)
        return VStack(alignment: .leading, spacing: 4) {
            Text(kid.name).font(.headline)
            // Which color is which, with the seven days' total of each.
            // Two to a line once there are four: a phone hasn't the width.
            let subjects = DashboardSubject.of(kid)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: subjects.count > 3 ? 2 : 3),
                      alignment: .leading, spacing: 6) {
                ForEach(subjects) { subject in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(subject.color(scheme)).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(subject.rawValue).fontWeight(.medium)
                            let spent = days.compactMap(subject.ms)
                            if !spent.isEmpty {
                                Text(DashboardSubject.total(spent.reduce(0, +))).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.footnote.monospacedDigit())
            .lineLimit(1)
            .padding(.bottom, 6)
            Chart {
                ForEach(days) { day in
                    ForEach(DashboardSubject.of(kid)) { subject in
                        if let ms = subject.ms(day) {
                            BarMark(x: .value("Day", day.day), y: .value("Minutes", Double(ms) / 60_000))
                                .position(by: .value("Subject", subject.rawValue), axis: .horizontal, span: .ratio(0.86))
                                .foregroundStyle(subject.color(scheme))
                                .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                                .annotation(position: .top, spacing: 2) {
                                    Text(DashboardSubject.minutes(ms))
                                        .font(.caption2.weight(ms > 0 ? .semibold : .regular).monospacedDigit())
                                        .fontWidth(.condensed)
                                        .foregroundStyle(ms > 0 ? Color.primary : Color.secondary)
                                        .fixedSize()
                                }
                                .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))), \(subject.rawValue)")
                                .accessibilityValue("\(DashboardSubject.minutes(ms)) minutes")
                        }
                    }
                }
            }
            .chartXScale(domain: days.map(\.day))
            .chartYScale(domain: 0...top)
            .chartYAxis {
                AxisMarks(values: [0]) { _ in AxisGridLine() }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let day = value.as(String.self) {
                            let today = day == days.last?.day
                            Text(today ? "Today" : DashboardDates.date(day).formatted(.dateTime.weekday(.abbreviated)))
                                .font(.caption.weight(today ? .semibold : .regular))
                                .foregroundStyle(today ? Color.primary : Color.secondary)
                        }
                    }
                }
            }
            .chartLegend(.hidden)
            .frame(height: 140)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Today, both kids in one table: a row for each thing they do, with its goal,
/// and how much of it each kid did and how many of the answers were right.
private struct DashboardToday: View {
    let payload: DashboardPayload

    /// Math's questions a day (MathStore.dayGoal).
    static let mathGoal = 20

    private struct Done {
        let amount: Int
        let met: Bool
        let right: Int
        let total: Int
    }

    private struct Row: Identifiable {
        let name: String
        let goal: String
        let unit: String
        /// Whether it's something this kid does.
        var isFor: (DashboardPayload.Kid) -> Bool = { _ in true }
        let done: (DashboardPayload.Day) -> Done
        var id: String { name }
    }

    private static let rows: [Row] = [
        Row(name: "Vocab", goal: "the day's questions", unit: "questions") {
            Done(amount: $0.vocabAnswered, met: $0.vocabDone, right: $0.vocabCorrect, total: $0.vocabAnswered)
        },
        Row(name: "Reading", goal: "\(ReadingRules.daily) passages", unit: "passages") {
            Done(amount: $0.passages, met: $0.passages >= ReadingRules.daily, right: $0.readingCorrect ?? 0, total: $0.readingAnswered ?? 0)
        },
        Row(name: "Formulas", goal: "the day's set", unit: "minutes", isFor: { ($0.formulas?.today.total ?? 1) > 0 }) {
            Done(amount: Int($0.formulasMinutes), met: $0.formulasDone, right: $0.formulasCorrect ?? 0, total: $0.formulasAnswered ?? 0)
        },
        Row(name: "Times Tables", goal: "right answers", unit: "right answers", isFor: \.doesTimes) {
            Done(amount: $0.timesCorrect ?? 0, met: $0.timesMet ?? false, right: $0.timesCorrect ?? 0, total: $0.timesAnswered ?? 0)
        },
        Row(name: "Math", goal: "\(mathGoal) questions", unit: "questions") {
            Done(amount: $0.mathAnswered, met: $0.mathAnswered >= mathGoal, right: $0.mathCorrect, total: $0.mathAnswered)
        },
    ]

    var body: some View {
        Section {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    ForEach(Array(payload.kids.enumerated()), id: \.element.id) { index, kid in
                        HStack(spacing: 6) {
                            Circle().fill(DashboardKids.color(index)).frame(width: 8, height: 8)
                            Text(kid.name).font(.body.weight(.semibold)).lineLimit(1)
                        }
                        .accessibilityHidden(true)
                    }
                }
                ForEach(Self.rows.filter { payload.kids.contains(where: $0.isFor) }) { row in
                    GridRow(alignment: .top) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(row.name).font(.subheadline.weight(.semibold))
                            Text(row.goal).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.top, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHidden(true)
                        ForEach(payload.kids) { kid in
                            let done = kid.days.last { $0.day == payload.today }.map(row.done)
                                ?? Done(amount: 0, met: false, right: 0, total: 0)
                            if row.isFor(kid) {
                                cell(done)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(spoken(kid, row, done))
                            } else {
                                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Today in detail")
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("A check is the day's goal met. Under each, how many were right; for Formulas, on the first try.")
                if let daysLeft = payload.daysLeft, daysLeft >= 0 { Text(VocabRules.countdown(daysLeft: daysLeft)) }
            }
        }
    }

    private func cell(_ done: Done) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("\(done.amount)")
                    .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(done.amount > 0 ? Color.primary : Color.secondary)
                if done.met {
                    Image(systemName: "checkmark.circle.fill").font(.footnote).foregroundStyle(.green)
                }
            }
            Group {
                if done.total > 0 {
                    Text("\(DashboardScore.percent(done.right, of: done.total))% · \(done.right)/\(done.total)")
                        .foregroundStyle(DashboardScore.color(done.right, of: done.total))
                } else {
                    Text("–").foregroundStyle(.secondary)
                }
            }
            .font(.footnote.monospacedDigit())
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func spoken(_ kid: DashboardPayload.Kid, _ row: Row, _ done: Done) -> String {
        "\(kid.name), \(row.name): \(done.amount) \(row.unit)\(done.met ? ", goal met" : "")"
            + (done.total > 0 ? ", \(done.right) of \(done.total) right" : "")
    }
}

/// Which times tables each kid who's doing them knows, on the same grid they
/// see themselves, the ones they keep missing, and how long each one takes them.
private struct DashboardTimes: View {
    let kids: [DashboardPayload.Kid]

    var body: some View {
        ForEach(kids.filter(\.doesTimes)) { kid in
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(kid.times?.known ?? 0) of \(kid.times?.total ?? TimesFact.all.count) known").font(.headline)
                        Spacer()
                        if let best = kid.times?.best, best > 0 {
                            Text("Best game: \(best.formatted()), level \(kid.times?.top ?? 1)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    TimesGrid { TimesKnown(stage: kid.times?.stages[$0.id] ?? 0).standing }
                        .frame(maxWidth: 420)
                    if let stuck = kid.times?.stuck, !stuck.isEmpty {
                        Text("**Missing most:** \(stuck.compactMap { TimesFact.fact($0.fact)?.name }.joined(separator: ", "))")
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    TimesSpeedsButton(title: "\(kid.name)'s average times", ms: kid.times?.speeds ?? [:])
                }
                .padding(.vertical, 6)
            } header: {
                Text("\(kid.name)'s times tables")
            } footer: {
                Text("Solid green is known: right in under \(TimesRules.quickMs / 1000) seconds on different days. Pale green is nearly there, amber is being learned, and gray hasn't come up yet.")
            }
        }
    }
}

/// The last four weeks of each, both kids on every chart: how much a day (Vocab's
/// minutes are at the top of the page instead), and how much of it was right.
private struct DashboardCharts: View {
    let kids: [DashboardPayload.Kid]

    private struct Point: Identifiable {
        let kid: String
        let date: Date
        let value: Double
        var id: String { "\(kid) \(date.timeIntervalSince1970)" }
    }

    var body: some View {
        Section {
            accuracy { ($0.vocabCorrect, $0.vocabAnswered) }
            mastered
        } header: {
            Text("Vocab, last four weeks")
        }
        Section {
            amount("Passages a day", goal: Double(ReadingRules.daily)) { Double($0.passages) }
            accuracy { ($0.readingCorrect ?? 0, $0.readingAnswered ?? 0) }
        } header: {
            Text("Reading, last four weeks")
        }
        Section {
            amount("Minutes a day", goal: nil) { $0.formulasMinutes }
            accuracy { ($0.formulasCorrect ?? 0, $0.formulasAnswered ?? 0) }
        } header: {
            Text("Formulas, last four weeks")
        }
        Section {
            amount("Questions a day", goal: Double(DashboardToday.mathGoal)) { Double($0.mathAnswered) }
            accuracy { ($0.mathCorrect, $0.mathAnswered) }
        } header: {
            Text("Math, last four weeks")
        } footer: {
            Text("% right is each day with the six before it, so a day with only a few answers doesn't swing it.")
        }
    }

    private var names: [String] { kids.map(\.name) }

    private func amount(_ title: String, goal: Double?, _ value: @escaping (DashboardPayload.Day) -> Double) -> some View {
        let points = kids.flatMap { kid in kid.days.map { Point(kid: kid.name, date: $0.date, value: value($0)) } }
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium))
            Chart {
                ForEach(points) { p in
                    BarMark(x: .value("Day", p.date, unit: .day), y: .value(title, p.value))
                        .foregroundStyle(by: .value("Kid", p.kid))
                        .position(by: .value("Kid", p.kid))
                }
                if let goal {
                    RuleMark(y: .value("Goal", goal))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                }
            }
            .chartForegroundStyleScale(domain: names, range: DashboardKids.colors(kids))
            .chartLegend(position: .top, alignment: .trailing)
            .chartXAxis { DashboardDates.weekAxis }
            .frame(height: 130)
        }
        .padding(.vertical, 4)
    }

    private func accuracy(_ score: @escaping (DashboardPayload.Day) -> (Int, Int)) -> some View {
        let points = kids.flatMap { kid in
            DashboardScore.trailing(kid.days) { let s = score($0); return (s.0, s.1) }
                .map { Point(kid: kid.name, date: $0.date, value: Double($0.percent)) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("% right").font(.subheadline.weight(.medium))
            if points.isEmpty {
                Text("No answers yet.").font(.footnote).foregroundStyle(.secondary)
            } else {
                Chart(points) { p in
                    LineMark(x: .value("Day", p.date, unit: .day), y: .value("% right", p.value))
                        .foregroundStyle(by: .value("Kid", p.kid))
                        .interpolationMethod(.monotone)
                }
                .chartForegroundStyleScale(domain: names, range: DashboardKids.colors(kids))
                .chartLegend(.hidden)
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
                    }
                }
                .chartXAxis { DashboardDates.weekAxis }
                .frame(height: 100)
            }
        }
        .padding(.vertical, 4)
    }

    private var mastered: some View {
        let points = kids.flatMap { kid in kid.days.map { Point(kid: kid.name, date: $0.date, value: Double($0.mastered)) } }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Words mastered").font(.subheadline.weight(.medium))
                Spacer()
                // (Said already, over their goals.)
                if !kids.contains(where: { $0.goal != nil }) {
                    Text(kids.map { "\($0.name) \($0.mastered) of \($0.totalWords)" }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Chart(points) { p in
                LineMark(x: .value("Day", p.date, unit: .day), y: .value("Mastered", p.value))
                    .foregroundStyle(by: .value("Kid", p.kid))
                    .interpolationMethod(.stepEnd)
            }
            .chartForegroundStyleScale(domain: names, range: DashboardKids.colors(kids))
            .chartLegend(.hidden)
            .chartXAxis { DashboardDates.weekAxis }
            .frame(height: 100)
        }
        .padding(.vertical, 4)
    }
}

/// The words each kid needs to work on, a line a word: the word and how many
/// times they've missed it. Side by side on the Mac; a section each on the phone.
private struct DashboardWords: View {
    let kids: [DashboardPayload.Kid]

    var body: some View {
        #if os(macOS)
        Section {
            HStack(alignment: .top, spacing: 28) {
                ForEach(Array(kids.enumerated()), id: \.element.id) { index, kid in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle().fill(DashboardKids.color(index)).frame(width: 8, height: 8)
                            Text(kid.name).font(.headline)
                        }
                        .padding(.bottom, 2)
                        if kid.practice.isEmpty { empty(kid) }
                        ForEach(kid.practice) { word in
                            Divider()
                            line(word)
                        }
                        Divider()
                        allWords(kid).padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("Words to work on")
        } footer: {
            footer
        }
        #else
        ForEach(kids) { kid in
            Section {
                if kid.practice.isEmpty { empty(kid) }
                ForEach(kid.practice) { line($0) }
                allWords(kid)
            } header: {
                Text("\(kid.name)'s words to work on")
            } footer: {
                if kid.id == kids.last?.id { footer }
            }
        }
        #endif
    }

    private func line(_ word: DashboardPayload.Word) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(word.title).font(.system(.body, design: .serif).weight(.semibold))
            Spacer()
            Text(word.misses > 0 ? "missed \(word.misses)×" : "due for review")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }

    private func empty(_ kid: DashboardPayload.Kid) -> some View {
        Text("Nothing \(kid.name) is stuck on right now.").foregroundStyle(.secondary)
    }

    /// Every word and where it stands (VocabListView), with each one's meaning.
    @ViewBuilder private func allWords(_ kid: DashboardPayload.Kid) -> some View {
        if let id = UUID(uuidString: kid.id) {
            NavigationLink(value: Route.vocabList(kid: id, name: kid.name)) {
                Label("All of \(kid.name)'s words", systemImage: "list.bullet")
            }
        }
    }

    private var footer: some View {
        Text("The words they keep missing come first, then ones up for review they aren't sure of yet. The lists change as they practice.")
    }
}

/// Made-up numbers for `--demo`.
@MainActor
enum DemoDashboard {
    static var payload: DashboardPayload {
        let calendar = Calendar(identifier: .gregorian)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        format.locale = Locale(identifier: "en_US_POSIX")
        // (Before either kid's stores are opened: this opens both.)
        let queues = Dictionary(uniqueKeysWithValues: DemoSections.kids.map { ($0.id, $0.queue.count) })
        func kid(_ who: DemoFamily.Kid, seed: Int) -> DashboardPayload.Kid {
            DemoFamily.open(who)
            let id = who.id.uuidString.lowercased(), name = who.name, level = who.level.rawValue
            var mastered = 40 + seed
            var days: [DashboardPayload.Day] = (0..<28).map { i in
                let day = format.string(from: calendar.date(byAdding: .day, value: i - 27, to: .now) ?? .now)
                let played = (i + seed) % 5 != 0
                let ms = played ? (6 + (i * 7 + seed) % 8) * 60_000 : 0
                if played, i % 2 == 0 { mastered += 1 + (i + seed) % 3 }
                let math = played ? 10 + (i * 3 + seed) % 18 : 0
                let passages = played ? (i + seed) % 4 : 0
                let questions = passages * (level == "lower" ? 5 : 6)
                return .init(day: day, vocabMs: ms, vocabAnswered: ms / 12_000, vocabCorrect: ms / 15_000, vocabDone: ms >= 600_000,
                             mathAnswered: math, mathCorrect: math * (2 + (i + seed) % 3) / 5, mastered: mastered,
                             readingDone: passages, readingAnswered: questions, readingCorrect: max(0, questions - (i + seed) % 4),
                             readingMs: passages * (250 + (i * 37 + seed * 20) % 120) * 1000,
                             formulasMs: played ? (3 + (i * 5 + seed) % 4) * 60_000 + 20_000 : 0,
                             formulasAnswered: played ? 14 + (i + seed) % 8 : 0, formulasCorrect: played ? 11 + (i + seed) % 5 : 0,
                             timesMs: i > 19 && played ? (3 + (i * 3) % 4) * 60_000 : 0,
                             timesAnswered: i > 19 && played ? 48 + i : 0, timesCorrect: i > 19 && played ? 38 + i : 0)
            }
            days[27] = today(who, mastered: mastered)
            let weeks: [DashboardPayload.Week] = stride(from: 0, to: 28, by: 7).map { at in
                let slice = days[at..<at + 7]
                return .init(start: slice.first!.day, vocabMs: slice.map(\.vocabMs).reduce(0, +), vocabAnswered: slice.map(\.vocabAnswered).reduce(0, +),
                             vocabCorrect: slice.map(\.vocabCorrect).reduce(0, +), vocabDaysDone: slice.filter(\.vocabDone).count,
                             mathAnswered: slice.map(\.mathAnswered).reduce(0, +), mathCorrect: slice.map(\.mathCorrect).reduce(0, +),
                             masteredGained: slice.last!.mastered - (at == 0 ? 40 + seed : days[at - 1].mastered))
            }
            let words: [DashboardPayload.Word] = [
                .init(id: "w:benevolent", title: "benevolent", kind: "word", pos: "adj", meaning: "kind and generous",
                      example: "The benevolent neighbor shoveled everyone's walk.", hook: "bene- means good, as in benefit.", misses: 5, reason: "trouble"),
                .init(id: "w:candid", title: "candid", kind: "word", pos: "adj", meaning: "honest and direct",
                      example: "She gave a candid answer about the test.", hook: "A candid camera catches you as you really are.", misses: 3, reason: "trouble"),
                .init(id: "w:diligent", title: "diligent", kind: "word", pos: "adj", meaning: "careful and hard-working",
                      example: "A diligent student checks every answer.", hook: "", misses: 1, reason: "due"),
                .init(id: "w:ordeal", title: "ordeal", kind: "word", pos: "noun", meaning: "a very painful or difficult experience",
                      example: "", hook: "", misses: 2 + seed, reason: "trouble"),
                .init(id: "w:petty", title: "petty", kind: "word", pos: "adj", meaning: "small and unimportant",
                      example: "", hook: "", misses: 2, reason: "trouble"),
                .init(id: "w:foster", title: "foster", kind: "word", pos: "verb", meaning: "to encourage the growth of",
                      example: "", hook: "", misses: 0, reason: "due"),
            ]
            // Questions out of the bank for its level, so the misses read as they were asked.
            let lower = level == "lower"
            let math = DashboardPayload.Math(
                streak: seed, topics: [
                    .init(section: "qr", topic: lower ? "patterns" : "ratios", answered: 12, correct: 5, avgMs: 48000),
                    .init(section: "ma", topic: lower ? "measurement" : "geometry", answered: 18, correct: 10, avgMs: 52000),
                    .init(section: "ma", topic: "fractions", answered: 20, correct: 15, avgMs: 31000),
                ],
                misses: [
                    .init(question: lower ? "L-0007" : "M-0013", topic: lower ? "geometry" : "fractions", section: lower ? "ma" : "qr", at: "2026-11-25T18:00:00Z", timedOut: lower),
                    .init(question: lower ? "L-0012" : "M-0021", topic: lower ? "patterns" : "ratios", section: "qr", at: "2026-11-24T18:00:00Z", timedOut: false),
                ],
                best: .init(score: 12_000 + seed * 2140, waves: 4 + seed, depth: 4 + seed, streak: 4 + seed), runs: 36 + seed, answeredTotal: 237, correctTotal: 166)
            let formulas = FormulasStore.shared.known, tables = TimesStore.shared.known
            let set = FormulaRules.today(lower ? .lower : .middle, known: formulas, on: MathStore.day())
            return .init(id: id, name: name, level: level, totalWords: 200, mastered: days.last!.mastered, days: days, weeks: weeks,
                         practice: words.sorted { ($0.reason == "trouble" ? 1 : 0, $0.misses) > ($1.reason == "trouble" ? 1 : 0, $1.misses) },
                         goal: .init(target: 200, mastered: days.last!.mastered, by: "2027-01-10", pace: seed == 1 ? .ahead : .behind, off: 4 + seed, refresher: nil,
                                     kept: 17 + seed, checked: 20),
                         study: DemoStudyPlan.days(who), toReview: queues[id],
                         vocabStreak: seed + 1, math: math, house: .init(coins: 640 * seed, gems: seed, rooms: 2 + seed),
                         times: .init(known: TimesRules.count(tables), total: 66, best: 1_720, top: 4, stages: tables.mapValues(\.stage),
                                      stuck: [.init(fact: "4x7", missed: 4), .init(fact: "9x9", missed: 3), .init(fact: "4x8", missed: 3)],
                                      usualMs: 2900, slow: [], speeds: tables.mapValues(\.ms)),
                         formulas: .init(today: .init(done: set.done, total: set.total), mastered: FormulaRules.mastered(lower ? .lower : .middle, known: formulas),
                                         total: FormulaSheet.formulas(lower ? .lower : .middle).count, known: formulas))
        }
        return .init(today: format.string(from: .now), kids: [
            kid(DemoFamily.oscar, seed: 1),
            kid(DemoFamily.sebastian, seed: 3),
        ], daysLeft: DemoFamily.daysLeft)
    }

    /// Today as it's gone in the demo. The kid's stores have to be open.
    private static func today(_ kid: DemoFamily.Kid, mastered: Int) -> DashboardPayload.Day {
        let day = MathStore.day(), answered = DemoVocab.answered(kid.id)
        let formulas = FormulasStore.shared.day(day), times = TimesStore.shared.day(day), read = ReadingStore.shared.done(on: day)
        return .init(day: day, vocabMs: answered * 12_000, vocabAnswered: answered, vocabCorrect: answered * 4 / 5,
                     vocabDone: DemoVocab.goal(kid.level, answered).done,
                     mathAnswered: 0, mathCorrect: 0, mastered: mastered,
                     readingDone: read.count, readingAnswered: read.map(\.total).reduce(0, +), readingCorrect: read.map(\.correct).reduce(0, +),
                     readingMs: read.map(\.ms).reduce(0, +), formulasMs: formulas.ms, formulasAnswered: formulas.answered,
                     formulasCorrect: formulas.correct, formulasMet: FormulasStore.shared.today.isDone,
                     timesMs: times.ms, timesAnswered: times.answered, timesCorrect: times.correct,
                     timesMet: times.correct >= DemoTimes.goal(kid.level, TimesStore.shared.known))
    }
}
