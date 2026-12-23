import SwiftUI

// How long they take over each times table, the slowest first (Andrew,
// 2026-12-23): the same list for the kid, from Times Tables, and for the
// parents, from the Parent Dashboard.

/// The way in, and the list it opens. `ms` is each fact met and how long a right answer
/// takes, lately; 0 when there hasn't been one.
struct TimesSpeedsButton: View {
    let title: String
    let ms: [String: Int]
    @State private var open = false

    /// The slowest first, those they've never got right before any of them.
    static func ranked(_ ms: [String: Int]) -> [(fact: TimesFact, ms: Int)] {
        TimesFact.all.compactMap { fact in ms[fact.id].map { (fact, $0) } }
            .sorted { ($0.ms == 0 ? Int.max : $0.ms, $0.fact.product) > ($1.ms == 0 ? Int.max : $1.ms, $1.fact.product) }
    }

    var body: some View {
        if !ms.isEmpty {
            Button { open = true } label: {
                HStack {
                    Text("Average times").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) { TimesSpeedsSheet(title: title, ranked: Self.ranked(ms)) }
        }
    }
}

struct TimesSpeedsSheet: View {
    let title: String
    let ranked: [(fact: TimesFact, ms: Int)]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(ranked.enumerated()), id: \.element.fact) { index, row in
                    TimesSpeedRow(place: index + 1, fact: row.fact, ms: row.ms)
                }
            }
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 560)
        #endif
    }
}

struct TimesSpeedRow: View {
    let place: Int
    let fact: TimesFact
    let ms: Int

    var body: some View {
        HStack(spacing: 12) {
            Text("\(place)").font(.subheadline).foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
            Text(fact.name).font(.system(.title3, design: .rounded).weight(.semibold))
            Spacer()
            Text(ms == 0 ? "Not right yet" : "\((Double(ms) / 1000).formatted(.number.precision(.fractionLength(1))))s")
                .fontWeight(.medium)
                .foregroundStyle(ms > 0 && ms <= TimesRules.quickMs ? VocabLook.rightText : .secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}
