import Charts
import SwiftUI

/// One day's practice on one entry, as the progress chart adds it up.
struct PracticedDay {
    /// yyyy-MM-dd
    let date: String
    let seconds: Int
}

/// One point on the progress chart: a week's practice, and the total by its end.
struct PracticeWeek: Identifiable, Equatable {
    /// The Monday it starts on, at midnight UTC (a calendar day, not a moment).
    let start: Date
    let seconds: Int
    let totalSeconds: Int
    var id: Date { start }
    var totalHours: Double { Double(totalSeconds) / 3600 }
}

/// The website's Practice Progress chart (getPieceCumulativeData in
/// src/app/practice/reports/actions.ts). Keep the two in step.
enum PracticeProgress {
    /// Every week from the first with practice through `today`'s, quiet ones
    /// included, each with the running total. Empty when there's none.
    static func weeks(_ days: [PracticedDay], today: String) -> [PracticeWeek] {
        var byWeek: [Date: Int] = [:]
        for day in days where day.seconds > 0 {
            guard let start = weekStart(day.date) else { continue }
            byWeek[start, default: 0] += day.seconds
        }
        guard var start = byWeek.keys.min(), let thisWeek = weekStart(today) else { return [] }
        var weeks: [PracticeWeek] = []
        var total = 0
        while start <= thisWeek {
            let seconds = byWeek[start] ?? 0
            total += seconds
            weeks.append(PracticeWeek(start: start, seconds: seconds, totalSeconds: total))
            // UTC has no clock changes, so a week is always this long.
            start += 7 * 86_400
        }
        return weeks
    }

    /// The Monday on or before a yyyy-MM-dd.
    static func weekStart(_ day: String) -> Date? {
        guard let date = PracticeDay.parse(day) else { return nil }
        // Sunday is 1, so Monday is none back and Sunday six.
        let back = (PracticeDay.utc.component(.weekday, from: date) + 5) % 7
        return date - Double(back) * 86_400
    }

    /// The weeks labelled under the chart: the first, then evenly spaced, no
    /// more than `count`.
    static func labelled(_ weeks: [PracticeWeek], count: Int = 4) -> [Date] {
        let step = max(1, Int((Double(weeks.count) / Double(count)).rounded(.up)))
        return stride(from: 0, to: weeks.count, by: step).map { weeks[$0].start }
    }

    /// "Nov 9"
    static func label(_ start: Date) -> String {
        start.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day())
    }
}

/// How practice on a piece has added up, week by week, opened from the
/// long-press sheet. A movement can also show its whole work.
struct PracticeProgressView: View {
    let piece: Piece
    let store: PracticeStore

    private enum Phase { case loading, loaded([PracticeWeek]), failed }

    /// On a movement: the whole work rather than just this one.
    @State private var wholeWork = false
    @State private var phase = Phase.loading
    @State private var attempt = 0
    @State private var selected: Date?

    private struct Request: Equatable { let wholeWork: Bool; let attempt: Int }

    var body: some View {
        VStack(spacing: 16) {
            if store.hasMovements(piece) && !piece.wholeWork {
                Picker("Show", selection: $wholeWork) {
                    Text("This movement").tag(false)
                    Text("Whole work").tag(true)
                }
                .pickerStyle(.segmented)
            }
            switch phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ContentUnavailableView {
                    Label("Couldn't load the chart", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Check your connection and try again.")
                } actions: {
                    Button("Try again") { attempt += 1 }
                }
            case .loaded(let weeks) where weeks.isEmpty:
                ContentUnavailableView("No practice yet", systemImage: "chart.line.uptrend.xyaxis", description: Text("Time it once and it shows here."))
            case .loaded(let weeks):
                readout(weeks)
                chart(weeks)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .navigationTitle("Practice progress")
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.inline)
        // The sheet's glass, as on the settings it came from.
        .containerBackground(.clear, for: .navigation)
        .task(id: Request(wholeWork: wholeWork, attempt: attempt)) {
            phase = .loading
            selected = nil
            do {
                let weeks = try await store.progress(for: piece, wholeWork: wholeWork || piece.wholeWork)
                try Task.checkCancellation()
                phase = .loaded(weeks)
            } catch {
                // Switched away: the next request has the screen now.
                if !Task.isCancelled { phase = .failed }
            }
        }
    }

    private var subtitle: String {
        wholeWork ? piece.workID.flatMap { store.worksByID[$0] } ?? piece.name : piece.name
    }

    private func selectedWeek(_ weeks: [PracticeWeek]) -> PracticeWeek? {
        selected.flatMap { at in
            weeks.min { abs($0.start.timeIntervalSince(at)) < abs($1.start.timeIntervalSince(at)) }
        }
    }

    /// The total so far, or the week under a finger.
    private func readout(_ weeks: [PracticeWeek]) -> some View {
        let picked = selectedWeek(weeks)
        let shown = picked ?? weeks[weeks.count - 1]
        return VStack(alignment: .leading, spacing: 2) {
            Text(QuickLog.total(shown.totalSeconds))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(picked.map { "Week of \(PracticeProgress.label($0.start)): \(QuickLog.total($0.seconds))" }
                 ?? "Since the week of \(PracticeProgress.label(weeks[0].start))")
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func chart(_ weeks: [PracticeWeek]) -> some View {
        let picked = selectedWeek(weeks)
        return Chart {
            ForEach(weeks) { week in
                AreaMark(x: .value("Week", week.start), y: .value("Hours", week.totalHours))
                    .foregroundStyle(LinearGradient(
                        colors: [PracticeStyle.done.opacity(0.32), PracticeStyle.done.opacity(0.04)],
                        startPoint: .top, endPoint: .bottom
                    ))
                LineMark(x: .value("Week", week.start), y: .value("Hours", week.totalHours))
                    .foregroundStyle(PracticeStyle.done)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .interpolationMethod(.monotone)
            if let picked {
                RuleMark(x: .value("Week", picked.start))
                    .foregroundStyle(.secondary.opacity(0.4))
            }
            // A lone week is a point: there's no line to draw.
            if let dot = picked ?? (weeks.count == 1 ? weeks[0] : nil) {
                PointMark(x: .value("Week", dot.start), y: .value("Hours", dot.totalHours))
                    .foregroundStyle(PracticeStyle.done)
                    .symbolSize(90)
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: PracticeProgress.labelled(weeks)) { value in
                AxisGridLine()
                AxisValueLabel(anchor: .top) {
                    if let start = value.as(Date.self) { Text(PracticeProgress.label(start)) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let hours = value.as(Double.self) { Text("\(hours.formatted())h") }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 340)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
