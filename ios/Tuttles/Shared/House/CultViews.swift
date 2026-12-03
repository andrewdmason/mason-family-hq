import SwiftUI

// The Order's card (HouseCult.swift): how far in they are, what's wanted of
// them next, what they've had out of it so far, and the robe, to put on or
// take off from anywhere. It's in the bar (and by the book, on the phone)
// from the day they take a pamphlet. Once the Order's the Order of the Dink
// it's the club's card: games won, and the way to the court.

struct CultSheet: View {
    let walkabout: HouseWalkabout
    var flat = false

    private var desk: CultDesk { walkabout.cult }
    private static let robe = Color(red: 0.35, green: 0.21, blue: 0.4)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(desk.state.rank == .ended ? "The Order of the Dink" : "The Order of the Hum").font(.system(.title3, design: .rounded).weight(.heavy))
                Spacer()
                HousePurse()
            }
            .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 10)
            #if os(macOS)
            .padding(.trailing, 34)
            #endif
            if flat { pages } else { ScrollView { pages } }
        }
    }

    private var pages: some View {
        let state = desk.state, club = state.rank == .ended
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: club ? "figure.pickleball" : "flame.fill").foregroundStyle(Self.robe)
                    Text(state.rank.title).font(.system(.headline, design: .rounded).weight(.heavy))
                    Spacer()
                    Text(club ? "\(state.wins) game\(state.wins == 1 ? "" : "s") won" : "\(state.truths) said truly").font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(.secondary)
                }
                Text(HouseCult.goal(state)).font(.system(.body, design: .rounded)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Self.robe.opacity(0.12), in: .rect(cornerRadius: 18))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("order.goal")

            row("figure.walk", "Take me there", club ? "To the court, up at the big place." : "To the foot of the drive, where Brother Wick is.") { desk.goThere() }
                .accessibilityIdentifier("order.go")
            if state.rank >= .novice {
                row("tshirt.fill", state.robed ? "Take the robe off" : "Put the robe on",
                    state.robed ? "You, as you were." : "Hood up. Nobody would know you.") { desk.wear(!state.robed) }
                    .accessibilityIdentifier("order.robe")
            }

            section("The way in")
            ForEach(Self.steps, id: \.rank) { step in
                let done = state.rank >= step.rank, reward = HouseCult.reward(step.rank)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Self.robe : Color.secondary.opacity(0.5))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.rank.title).font(.system(.subheadline, design: .rounded).weight(.heavy))
                        Text(done || state.rank.rawValue + 1 == step.rank.rawValue ? step.gives : "\u{2026}")
                            .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if reward.coins > 0 {
                        Text("+\(reward.coins)" + (reward.gems > 0 ? " \u{00B7} \(reward.gems) gem\(reward.gems == 1 ? "" : "s")" : ""))
                            .font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(done ? .secondary : .primary)
                    }
                }
                .padding(.horizontal, 6).padding(.vertical, 3)
                .opacity(done ? 0.75 : 1)
            }

            section("How it works")
            Text(club
                 ? "Every hood will play you one game of pickleball a day. They serve one of your Vocab words: say what it means and the point's yours; get it wrong and it's theirs, and they tell you what it means. First to \(HouseCult.gamePoints) points. A win's \(HouseCult.gameCoins) coins. Nothing's lost by staying away. The hoods will wait. They'll practise."
                 : "Every hood will hear one of your Vocab words a day. Say what it means and it's a word said truly: \(HouseCult.wordCoins) coins, and one nearer the next rank. Get it wrong and they tell you what it means, and hear it again tomorrow. Each rank ends in a Trial of \(HouseCult.trialWords) words, \(HouseCult.trialPass) to pass, one go a day, once Vocab's ten minutes or Math's goal is done. Nothing's lost by staying away. The hoods will wait. They're very good at it.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 24)
    }

    /// Each rank, and what comes with it. (Not said until it's the next one: what's behind the screen is behind the screen.)
    private static let steps: [(rank: CultRank, gives: String)] = [
        (.seeker, "A pamphlet. Something in it's been crossed out."),
        (.postulant, "The hoods will hear a word from you. They'll look at you the whole time."),
        (.novice, "A robe of your own, and the door of the Long Hall."),
        (.acolyte, "The candles are lit, and the Book wants its pages."),
        (.keeper, "The gate in the screen, and whoever's behind it."),
        (.tasted, "The Tasting. It wasn't what anybody hoped."),
        (.ended, "Tuttles knows, the pool's a court, and nine people have a new hobby."),
    ]

    private func section(_ text: String) -> some View {
        Text(text).font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 10)
    }

    private func row(_ symbol: String, _ title: String, _ blurb: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Self.robe).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.headline, design: .rounded).weight(.heavy)).multilineTextAlignment(.leading)
                    Text(blurb).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
