import SwiftUI

/// A game's top 10, today's and of all time: Math's stars and Times Tables'
/// points. Games, not players, so one good day can fill it.
struct TopTen: View {
    struct Row: Identifiable {
        let id: UUID
        let name: String
        let me: Bool
        let score: Int
        let at: Date
    }

    let today: [Row]
    let all: [Row]
    /// The game just over, picked out if it's there.
    let just: UUID?
    /// What one's called, when there are none: "runs".
    var games = "games"
    /// By each score.
    var symbol: String?
    /// What it's written in.
    var ink = Color.primary
    var spot = Color.yellow.opacity(0.28)
    @State private var allTime = false

    var body: some View {
        let rows = allTime ? all : today
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Top 10", systemImage: symbol ?? "trophy.fill")
                    .font(.system(.headline, design: .rounded).weight(.heavy))
                    .foregroundStyle(ink)
                Spacer()
                Picker("Which", selection: $allTime) {
                    Text("Today").tag(false)
                    Text("All time").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 170)
            }
            if rows.isEmpty {
                Text(allTime ? "No \(games) yet." : "No \(games) yet today.")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.7))
                    .padding(.vertical, 6)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { place, row in
                HStack(spacing: 10) {
                    Text("\(place + 1)")
                        .font(.system(.subheadline, design: .rounded).weight(.heavy).monospacedDigit())
                        .foregroundStyle(ink.opacity(0.6))
                        .frame(width: 22, alignment: .trailing)
                    Text(row.name)
                        .font(.system(.subheadline, design: .rounded).weight(row.me ? .heavy : .medium))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    if allTime {
                        Text(row.at.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption)
                            .foregroundStyle(ink.opacity(0.55))
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 6) {
                        if let symbol { Image(systemName: symbol) }
                        Text(row.score.formatted())
                    }
                    .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(ink)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(row.id == just ? spot : .clear, in: .rect(cornerRadius: 10))
                .accessibilityElement(children: .combine)
            }
        }
    }
}
