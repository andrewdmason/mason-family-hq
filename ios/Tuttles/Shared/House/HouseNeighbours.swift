import Foundation
import simd

// The neighbours. The houses along Avalon and Russell that nobody can go
// into have somebody living in each: the animals that used to be sold as
// pets for a room (Andrew, 2026-11-29: no more buying pets), now grown to
// somebody's size and stood at their own front doors, with two more at the
// big place and the park and one keeping the museum. Walk up to one and it
// talks.
//
// What they say is mostly small talk in their own voice, and news of the
// town (how a project's coming on, where the pets are staying). But every
// other thing one of them says uses a word the kid is learning in Vocab
// just now, with what it means, or the sentence Vocab knows it by: the same
// words met again, out in the street, from somebody with a character.
// What there is to say back, and the word each asks a kid once a day for
// something of their own, is HouseChats.swift.

enum HouseNeighbours {
    struct Resident: Equatable, Identifiable {
        let id: String
        let name: String
        /// Which of the pets' models they are.
        let animal: String
        /// How tall they stand, in metres.
        let tall: Float
        /// Where they stand: a neighbour's doorstep by its number, or somewhere of their own.
        let doorstep: Int?
        let at: SIMD2<Float>?
        /// Small talk, in their own voice.
        let chatter: [String]
        /// Ways of bringing a word in: {word}, and one of {meaning} or {example}.
        let means: [String]
        let uses: [String]
    }

    /// A word they're learning: the word, what it means, and a sentence it's used in.
    struct Word: Equatable {
        let word: String
        let meaning: String
        let example: String?
    }

    static let residents: [Resident] = [
        Resident(id: "fennel", name: "Fennel", animal: "animal-fox", tall: 1.05, doorstep: 0, at: nil,
                 chatter: ["I know everything that happens on this street. Ask me nothing; I'll tell you anyway.",
                           "Someone's been leaving presents on doorsteps. I approve. I'd approve more if one were mine.",
                           "I don't sleep. I close my eyes and listen."],
                 means: ["Between us: the word going round is \u{201C}{word}\u{201D}. It means {meaning}. You didn't hear it from me.",
                         "\u{201C}{word}.\u{201D} I heard it through a hedge. {meaning}, apparently."],
                 uses: ["I overheard this, word for word: \u{201C}{example}\u{201D} People will say anything near a fox.",
                        "Listen to this one. \u{201C}{example}\u{201D} That's \u{201C}{word}\u{201D} for you."]),
        Resident(id: "pim", name: "Admiral Pim", animal: "animal-penguin", tall: 0.95, doorstep: 1, at: nil,
                 chatter: ["Fine weather for a march. Every weather is fine for a march.",
                           "I inspect the street at dawn. It has passed, so far.",
                           "Stand up straight. No, it suits you. Carry on."],
                 means: ["Attention! Today's word is \u{201C}{word}\u{201D}: {meaning}. Dismissed.",
                         "In my day we said \u{201C}{word}\u{201D} and we meant it. It means {meaning}."],
                 uses: ["From the ship's log: \u{201C}{example}\u{201D} Note the word \u{201C}{word}\u{201D}. Noted? Good.",
                        "An order is an order. \u{201C}{example}\u{201D} There."]),
        Resident(id: "dumpling", name: "Dumpling", animal: "animal-panda", tall: 1.1, doorstep: 2, at: nil,
                 chatter: ["I was going to do something today. I've had a snack about it instead.",
                           "Is it lunch? It feels like lunch. It always feels like lunch.",
                           "I sat down on Tuesday. It's going very well."],
                 means: ["Mm. \u{201C}{word}.\u{201D} That's {meaning}. I thought it was a kind of noodle.",
                         "Somebody told me \u{201C}{word}\u{201D} means {meaning}. I had to lie down."],
                 uses: ["I read this on a napkin: \u{201C}{example}\u{201D} Good napkin.",
                        "\u{201C}{example}\u{201D} That's got \u{201C}{word}\u{201D} in it. I'd like it with rice."]),
        Resident(id: "stilts", name: "Stilts", animal: "animal-giraffe", tall: 1.5, doorstep: 3, at: nil,
                 chatter: ["I can see your roof from here. It's a good roof.",
                           "The weather's different up here. Slightly ahead of yours.",
                           "Somebody's left a ball on the big place's roof. I'm not saying whose."],
                 means: ["A word drifted up here this morning: \u{201C}{word}.\u{201D} It means {meaning}. Words rise, you know.",
                         "A word blew past just now: \u{201C}{word}.\u{201D} It means {meaning}. I caught it before it got away."],
                 uses: ["I read over somebody's shoulder: \u{201C}{example}\u{201D} I read over everybody's shoulder.",
                        "Here's one from higher up. \u{201C}{example}\u{201D}"]),
        Resident(id: "chip", name: "Chip", animal: "animal-beaver", tall: 0.9, doorstep: 4, at: nil,
                 chatter: ["I could build that. Whatever you're looking at, I could build it.",
                           "Measure twice. Then measure again, because it's fun.",
                           "This street wants a bridge. There's nothing to cross. Details."],
                 means: ["Good solid word, \u{201C}{word}.\u{201D} Means {meaning}. You could build on it.",
                         "I've been using \u{201C}{word}\u{201D} all morning. {meaning}. It holds."],
                 uses: ["Says so on the plans: \u{201C}{example}\u{201D} Can't argue with plans.",
                        "\u{201C}{example}\u{201D} See how \u{201C}{word}\u{201D} carries the whole sentence? That's joinery."]),
        Resident(id: "reginald", name: "Sir Reginald", animal: "animal-lion", tall: 1.2, doorstep: nil, at: SIMD2(56.5, -47.2),
                 chatter: ["The big place has forty rooms. I use two. One's for my hat.",
                           "One does not swim in one's pool. One looks at it.",
                           "Do come by. Not in. By."],
                 means: ["One's word of the day is \u{201C}{word}.\u{201D} It means {meaning}. One uses it sparingly.",
                         "\u{201C}{word}\u{201D}: {meaning}. One had it framed."],
                 uses: ["As one's grandmother used to say: \u{201C}{example}\u{201D} She was a lion of few words. That was most of them.",
                        "One read this in the paper. \u{201C}{example}\u{201D} Quite."]),
        Resident(id: "bramble", name: "Bramble", animal: "animal-hog", tall: 0.8, doorstep: nil, at: SIMD2(83.5, -44),
                 chatter: ["The park grows itself. I just tell it well done.",
                           "Look down more. Half the good things in this town are in the grass.",
                           "If the ground's cracked, something's under it. Bring a shovel."],
                 means: ["Found a word under a leaf: \u{201C}{word}.\u{201D} Means {meaning}. I put the leaf back.",
                         "The moss says \u{201C}{word}\u{201D} means {meaning}. Moss is rarely wrong."],
                 uses: ["It's written on a stone by the path: \u{201C}{example}\u{201D} Somebody took a while over that.",
                        "\u{201C}{example}\u{201D} There's a \u{201C}{word}\u{201D} in there, if you look."]),
        Resident(id: "ellie", name: "Professor Ellie", animal: "animal-elephant", tall: 1.3, doorstep: nil, at: HouseTown.Place.museum.at + SIMD2(2.5, 0.75),
                 chatter: ["Welcome to the museum. Everything in it, one of you did.",
                           "I never forget a plinth. The empty ones are only waiting.",
                           "The Finds hall wants a fossil. I'm told they're in the ground. Most things are."],
                 means: ["I never forget a word. \u{201C}{word}\u{201D}: {meaning}. That one's from this week, I believe.",
                         "We have \u{201C}{word}\u{201D} in the collection. It means {meaning}. Please don't touch it."],
                 uses: ["From the museum's guide book: \u{201C}{example}\u{201D} I wrote the guide book.",
                        "A label I'm rather proud of: \u{201C}{example}\u{201D}"]),
    ]

    /// Where one of them stands, in the town.
    static func spot(of resident: Resident) -> SIMD2<Float>? {
        if let at = resident.at { return at }
        guard let n = resident.doorstep, HouseTown.doorsteps.indices.contains(n) else { return nil }
        return HouseTown.doorsteps[n]
    }

    /// What one of them says: the `turn`th thing they've said today. Every other thing has a word in it, when
    /// there's a word to be had; between those, the town's news (when there's any) and their own small talk.
    static func line(_ resident: Resident, turn: Int, day: String, words: [Word], news: [String]) -> (text: String, word: Word?) {
        var h: UInt64 = 1469598103934665603
        for byte in (resident.id + day).utf8 { h = (h ^ UInt64(byte)) &* 1099511628211 }
        let roll = Int(truncatingIfNeeded: h >> 8) & 0xffff
        if turn % 2 == 0, !words.isEmpty {
            let word = words[(roll + turn / 2) % words.count]
            // The sentence it's known by, when there is one, every other time.
            if let example = word.example, !example.isEmpty, (roll + turn / 2) % 2 == 0 {
                let template = resident.uses[(roll + turn) % resident.uses.count]
                return (fill(template, word, example), word)
            }
            let template = resident.means[(roll + turn) % resident.means.count]
            return (fill(template, word, word.example ?? ""), word)
        }
        if turn % 4 == 1, !news.isEmpty { return (news[(roll + turn) % news.count], nil) }
        return (resident.chatter[(roll + turn / 2) % resident.chatter.count], nil)
    }

    private static func fill(_ template: String, _ word: Word, _ example: String) -> String {
        // (What a word means is said mid-sentence: no capital, no full stop of its own.)
        var meaning = word.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        while meaning.hasSuffix(".") { meaning.removeLast() }
        if let first = meaning.first, first.isUppercase, meaning.dropFirst().first?.isLowercase ?? true { meaning = first.lowercased() + meaning.dropFirst() }
        var sentence = example.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = sentence.last, !".!?".contains(last) { sentence += "." }
        return template.replacingOccurrences(of: "{word}", with: word.word).replacingOccurrences(of: "{meaning}", with: meaning)
            .replacingOccurrences(of: "{example}", with: sentence)
    }
}
