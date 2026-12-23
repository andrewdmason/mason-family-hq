import Charts
import SwiftUI

// How ready each kid is for the ISEE's four sections: the stanines they'd
// likely get, low end to high end, on the kid's Today and at the top of the
// Parent Dashboard (Andrew, 2026-12-23). The website works out the share of a
// real section they'd likely get right (src/lib/tuttles/readiness.ts); the
// stanine is made of it here, as a section taken is (Stanine.swift).
//
// The same picture for a high one and a low one: no red, no green, and the
// sections always in the test's order.

struct ReadinessPayload: Decodable {
    struct Day: Decodable, Hashable {
        let day: String
        /// Shares of the section right, 0 to 1.
        let low: Double
        let high: Double
    }
    struct Share: Decodable, Hashable {
        let low: Double
        let high: Double
    }
    struct Section: Decodable, Hashable {
        let kind: SectionKind
        /// Nil while there's too little to say.
        let now: Share?
        /// Each day there was a range in the last four weeks, the oldest first.
        let days: [Day]
    }
    struct Kid: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        let level: VocabLevel
        let sections: [Section]
    }
    let kids: [Kid]
}

/// The stanines a score would likely fall between.
struct StanineRange: Hashable {
    /// Before rounding, 1 to 9.
    let from: Double
    let to: Double

    /// Nil for a level there are no norms for.
    init?(_ level: VocabLevel, _ kind: SectionKind, low: Double, high: Double) {
        guard let norm = Stanine.Norm.of(level, kind) else { return nil }
        func stanine(_ share: Double) -> Double { min(9, max(1, norm.exact(norm.none + (norm.all - norm.none) * share))) }
        from = stanine(low)
        to = stanine(high)
    }

    var low: Int { Int(from.rounded()) }
    var high: Int { Int(to.rounded()) }
    var text: String { low == high ? "\(low)" : "\(low)–\(high)" }
    var spoken: String { low == high ? "\(low)" : "\(low) to \(high)" }
}

@MainActor
@Observable
final class Readiness {
    static let shared = Readiness()
    /// The kid using the app.
    private(set) var mine: ReadinessPayload.Kid?
    /// Both kids, for the Parent Dashboard.
    private(set) var family: [ReadinessPayload.Kid] = []
    @ObservationIgnored private(set) var whose: ChatStore.Using?
    /// Sections whose likely stanine has gone up, still to be celebrated (Raise.swift).
    var raises: [Raise] = []
    @ObservationIgnored var lookingForRaises = false
    /// Where the kids stood when this device first looked, since it was opened.
    @ObservationIgnored var firstSeen: [String: StanineMark] = [:]

    /// A kid's own. With no connection, what was there stays.
    func load(_ store: ChatStore) async {
        let asked = store.using
        let first = whose != asked
        if first { mine = nil; raises = []; whose = asked }
        if store.isDemo {
            if first, CommandLine.arguments.contains("--raise") { raises = [.demo] }
            return openDemo(DemoFamily.using(store))
        }
        if let fresh = await fetch(store, { store.authorize(&$0, token: $1) }), store.using == asked {
            mine = fresh.first
            // (On its own: nothing on screen waits for it.)
            Task { await lookForRaises(store) }
        }
    }

    func loadFamily(_ store: ChatStore) async {
        if store.isDemo { return openDemoFamily() }
        // No kid named: the parents' own look at both, as with the dashboard's numbers.
        if let fresh = await fetch(store, { $0.setValue("Bearer \($1)", forHTTPHeaderField: "Authorization") }) { family = fresh }
    }

    func openDemo(_ kid: DemoFamily.Kid) { mine = DemoReadiness.kid(kid) }
    func openDemoFamily() { family = [DemoFamily.oscar, DemoFamily.sebastian].map(DemoReadiness.kid) }

    private func fetch(_ store: ChatStore, _ authorize: (inout URLRequest, String) -> Void) async -> [ReadinessPayload.Kid]? {
        guard let token = try? await store.client.auth.session.accessToken else { return nil }
        var request = URLRequest(url: ChatStore.websiteURL.appending(path: "tuttles/api/readiness"))
        request.timeoutInterval = 60
        authorize(&request, token)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(ReadinessPayload.self, from: data).kids
    }
}

/// On a kid's Today.
struct ReadinessCard: View {
    /// A plain sheet instead of glass, for a picture drawn without a window.
    var plain = false

    var body: some View {
        // (Nothing from an older website, or before there's anything to say.)
        if let kid = Readiness.shared.mine, kid.sections.contains(where: { $0.now != nil }) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Likely stanines").font(.headline)
                ReadinessRows(kid: kid, own: true)
            }
            .padding(18)
            .studyCard(plain: plain)
        }
    }
}

/// On the Parent Dashboard, both kids.
struct DashboardReadiness: View {
    private var kids: [ReadinessPayload.Kid] { Readiness.shared.family }

    var body: some View {
        if !kids.isEmpty {
            Section {
                #if os(macOS)
                HStack(alignment: .top, spacing: 28) { ForEach(kids) { card($0) } }.padding(.vertical, 6)
                #else
                ForEach(kids) { card($0).padding(.vertical, 6) }
                #endif
            } header: {
                Text("Likely stanines")
            }
        }
    }

    private func card(_ kid: ReadinessPayload.Kid) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kid.name).font(.headline)
            ReadinessRows(kid: kid)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The four sections and the range for each; a tap shows how they've changed.
private struct ReadinessRows: View {
    let kid: ReadinessPayload.Kid
    /// The kid's own, rather than a parent looking.
    var own = false
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(kid.sections, id: \.kind) { section in
                    let range = section.now.flatMap { StanineRange(kid.level, section.kind, low: $0.low, high: $0.high) }
                    GridRow {
                        Text(section.kind.shortName)
                        StanineScale(range: range)
                        Text(range?.text ?? "Not yet")
                            .fontWeight(range == nil ? .regular : .semibold)
                            .foregroundStyle(range == nil ? .secondary : .primary)
                            .monospacedDigit()
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(section.kind.name)
                    .accessibilityValue(range.map { "Likely stanine \($0.spoken)" } ?? "Not enough practice to say yet")
                }
            }
            .font(.subheadline)
            .lineLimit(1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows how they've changed")
        .sheet(isPresented: $open) { ReadinessHistory(kid: kid, own: own) }
    }
}

enum ReadinessLook {
    /// Not the app's red, which on a score would read as a bad one.
    static let color = Color.blue
}

/// The nine stanines, with the likely ones filled in.
private struct StanineScale: View {
    let range: StanineRange?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...9, id: \.self) { n in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(range.map { ($0.low...$0.high).contains(n) } == true ? AnyShapeStyle(ReadinessLook.color) : AnyShapeStyle(Color.primary.opacity(0.1)))
            }
        }
        .frame(height: 10)
        .frame(maxWidth: .infinity)
    }
}

/// The four ranges, day by day.
struct ReadinessHistory: View {
    let kid: ReadinessPayload.Kid
    var own = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigate) private var navigate

    var body: some View {
        NavigationStack {
            ScrollView {
                ReadinessCharts(kid: kid, openWords: own ? { dismiss(); navigate.go(.vocabProgress) } : nil).padding(20)
            }
            .navigationTitle("Likely stanines")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 520, height: 680)
        #endif
    }
}

struct ReadinessCharts: View {
    let kid: ReadinessPayload.Kid
    /// To Vocab's progress, which has the detail of what Verbal rests on.
    var openWords: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(kid.sections, id: \.kind) { section in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(section.kind.name)
                        Spacer()
                        if let range = section.now.flatMap({ StanineRange(kid.level, section.kind, low: $0.low, high: $0.high) }) { Text(range.text).monospacedDigit() }
                    }
                    .font(.headline)
                    if section.days.isEmpty {
                        Text("Not enough practice to say yet.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        chart(section)
                    }
                    if section.kind == .verbal, let openWords {
                        Button("Your vocab progress", action: openWords).font(.subheadline)
                    }
                }
            }
            Text("An estimate from practice so far. The real score could land outside it.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// The same days across for all four, so they line up; a week at least.
    private var dates: ClosedRange<Date> {
        let days = kid.sections.flatMap(\.days).map { DashboardDates.date($0.day) }
        let last = days.max() ?? .now
        return min(days.min() ?? last, last - 6 * 86_400) - 43_200...last + 43_200
    }

    private func chart(_ section: ReadinessPayload.Section) -> some View {
        Chart(section.days, id: \.day) { day in
            if let range = StanineRange(kid.level, section.kind, low: day.low, high: day.high) {
                BarMark(x: .value("Day", DashboardDates.date(day.day), unit: .day), yStart: .value("Low", range.from), yEnd: .value("High", range.to))
                    .foregroundStyle(ReadinessLook.color)
                    .cornerRadius(3)
                    .accessibilityLabel(DashboardDates.date(day.day).formatted(.dateTime.month().day()))
                    .accessibilityValue(range.spoken)
            }
        }
        .chartXScale(domain: dates)
        .chartYScale(domain: 1...9)
        .chartYAxis { AxisMarks(values: [1, 5, 9]) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated).day()) } }
        .frame(height: 110)
    }
}

/// Made-up ranges for `--demo`. They don't follow what's done in it: that's worked out on the website.
@MainActor
enum DemoReadiness {
    static func kid(_ kid: DemoFamily.Kid) -> ReadinessPayload.Kid {
        // Where each started, how far it's come, how unsure it still is, and since when.
        let sections: [(SectionKind, Double, Double, Double, Int)] = kid.level == .lower
            ? [(.verbal, 0.62, 0.08, 0.11, 24), (.quantitative, 0.66, 0.06, 0.11, 18), (.reading, 0.70, 0.07, 0.10, 21), (.math, 0, 0, 0, 0)]
            : [(.verbal, 0.44, 0.12, 0.10, 26), (.quantitative, 0.68, 0.05, 0.11, 20), (.reading, 0.66, 0.08, 0.10, 15), (.math, 0.72, 0.06, 0.09, 12)]
        let today = MathStore.day()
        return .init(id: kid.id.uuidString.lowercased(), name: kid.name, level: kid.level, sections: sections.map { kind, start, gain, off, count in
            let days = (0..<count).map { i in
                let along = Double(i) / Double(max(1, count - 1))
                let share = start + gain * along, unsure = off + 0.03 * (1 - along)
                return ReadinessPayload.Day(day: VocabDay.add(today, i - count + 1), low: share - unsure, high: min(1, share + unsure))
            }
            return .init(kind: kind, now: days.last.map { .init(low: $0.low, high: $0.high) }, days: days)
        })
    }
}
