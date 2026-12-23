import SwiftUI

// Math waits for Vocab: the run opens once today's Vocab is done, by
// Vocab's own count (questions answered over every session today,
// VocabOverview.Goal). It locks again the next day.
// Whoever isn't set up for Vocab isn't held back by it, and nor is a parent
// playing as themselves.

/// Whether today's Math run is open yet.
enum MathGate: Equatable {
    /// Still finding out how today's Vocab stands.
    case checking
    case open
    /// Today's Vocab isn't done: how far along it is.
    case locked(VocabOverview.Goal)

    /// How Math stands, from Vocab's first screen for whoever's using the app.
    /// No overview: Vocab isn't set up for them, so there's nothing to wait for.
    static func from(_ overview: VocabOverview?) -> MathGate {
        guard let overview else { return .open }
        guard let day = overview.day else {
            // An older website: a session finished is the day done.
            return overview.isDoneToday ? .open : .locked(.init(answered: 0, goal: VocabRuleSet.dayQuestions, done: false))
        }
        return day.done ? .open : .locked(day)
    }

    var isOpen: Bool { self == .open }
}

extension ChatStore {
    /// Today's Vocab for Math's gate: worked out on the phone from what it
    /// keeps when it can (fresh, and offline), else Vocab's first screen,
    /// fetched if it isn't in yet.
    func mathGate() async -> MathGate {
        // For the simulator: straight to a run, today's Vocab or not.
        if isDemo, CommandLine.arguments.contains("--math-open") { return .open }
        // A parent at their own Math isn't held to Vocab first: that's for the kids.
        if playingAsSelf { return .open }
        if let local = vocabOpenLocal() { return .from(local.home().overview) }
        if vocab == nil { await refreshVocab() }
        if let local = vocabOpenLocal() { return .from(local.home().overview) }
        // Not reached and nothing kept: let them run rather than lock them out for good.
        guard let home = vocab else { return .open }
        return .from(home.overview)
    }

    /// Today against Vocab's questions, for whoever's using the app: from
    /// what the phone keeps, else Vocab's first screen as it last loaded. Nil
    /// for whoever isn't set up for Vocab.
    var vocabDay: VocabOverview.Goal? {
        (vocabOpenLocal()?.home().overview ?? vocab?.overview)?.day
    }
}

/// In place of Run while today's Vocab isn't done: how far along it
/// is, and the way to Vocab.
struct MathLockedCard: View {
    let goal: VocabOverview.Goal

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.title2.weight(.black))
                    .foregroundStyle(TuttlesLook.accent)
                    .frame(width: 46, height: 46)
                    .background(Color.primary.opacity(0.08), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vocab first")
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                    Text("Math opens after \(goal.goal) questions of Vocab today. \(goal.left) to go.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            ProgressView(value: goal.fraction)
                .tint(TuttlesLook.accent)
                .accessibilityLabel("Vocab today")
                .accessibilityValue("\(goal.answered) of \(goal.goal) questions")
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
