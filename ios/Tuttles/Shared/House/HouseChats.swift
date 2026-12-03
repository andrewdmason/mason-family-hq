import Foundation
import SceneKit

// Everybody in the town has something to say, and something to say back to.
//
// The neighbours have a little menu of their own now: their news, themselves,
// and once a day, for a kid, one of the words he's learning in Vocab, put to
// him as a question with three answers. Get it right and they give something,
// each their own thing: Fennel a find from his collection, the Admiral a
// sailor's wage, Dumpling a treat for the pets, Stilts seeds out of his hat,
// Chip coins into the town's project in his name, Bramble coins out of the
// mud, Professor Ellie a fee for his scholarship; Sir Reginald sets three in
// a row, and pays a gem for all three. Get it wrong and they tell him what it
// means, and there's another tomorrow.
//
// The people out walking have names, stop when they're spoken to, and talk:
// Dash the jogger, Marjorie and her dog Biscuit, Mr Plum, Nell who bakes all
// night, Gus with the post, Tilly (who's eight, and will duel you for a word),
// Wendell with his binoculars, and Higgins, the big place's butler. The odd
// things going on can be talked to as well (the gnomes set a word for a gem),
// and Charlie and Pippy have thoughts when they're patted.
//
// All of it goes on the walkabout's said card (HouseWalkViews.swift): typed
// out, babbled in the speaker's voice (HouseBabble.swift), with up to three
// replies, picked by tapping or with 1, 2 and 3 on the Mac. What's paid is
// paid once a day, by key, the way everything in the house is
// (`HouseStore.pay`, `HouseOp.mark`), so a second device can't pay it again.

enum HouseChats {
    // MARK: Asking a word

    /// What's given for a word got right.
    enum Gift: Equatable {
        case coins(Int)
        /// A gem, for the hardest asking.
        case gem
        /// A find, as if picked up about the town.
        case find
        /// A treat for the pets.
        case treat
        /// Two packets of seeds.
        case seeds
        /// Coins put into the town project that's being saved for, in his name (or into his purse, with every project built).
        case chip(Int)
    }

    /// Somebody who'll put one of his words to him, and what they say about it.
    struct Asker {
        /// For the keys it's kept by: "nb:pim", "walk:tilly", "odd:gnomes".
        let key: String
        let who: String
        let voice: HouseVoice?
        var symbol = "bubble.left.fill"
        /// How a word's asked: {word}. One a question, in order, when there's more than one in a row.
        let ask: [String]
        /// Said for one right on the way to the last: {word}.
        var onward: [String] = []
        /// Said for it right (the last, when there's more than one): what they give is told under it.
        let right: [String]
        /// Said for it wrong: {word}, {meaning}.
        let wrong: [String]
        /// Said when today's has been asked.
        let again: String
        let gift: Gift
        /// How many in a row it takes.
        var rounds = 1
        /// What the reply that asks for it says.
        var offer = "Got a word for me?"
    }

    /// What's said for a word: {word}, {Word} and {meaning} filled in.
    static func fill(_ template: String, word: String, meaning: String = "") -> String {
        var plain = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        while plain.hasSuffix(".") { plain.removeLast() }
        if let first = plain.first, first.isUppercase, plain.dropFirst().first?.isLowercase ?? true { plain = first.lowercased() + plain.dropFirst() }
        return template.replacingOccurrences(of: "{Word}", with: word.capitalizedFirst).replacingOccurrences(of: "{word}", with: word)
            .replacingOccurrences(of: "{meaning}", with: plain)
    }

    /// Which word to ask somebody about today: the same all day, different for each who asks, and never one already
    /// asked in the same go.
    static func word(for key: String, me: String, day: String, round: Int, from words: [HuzzWord], not asked: [String]) -> HuzzWord? {
        let pool = words.filter { !asked.contains($0.word) }
        guard !pool.isEmpty else { return nil }
        return pool[Int(HouseFinds.seed(key + me, day + ":\(round)") % UInt64(pool.count))]
    }

    /// Three things it might mean, in an order of their own: what it does mean, and two it doesn't (the ones Vocab has
    /// down as easy to mistake it for, or failing that what other words mean). The right one's index with them.
    static func options(for word: HuzzWord, from words: [HuzzWord], seed: UInt64) -> (texts: [String], right: Int) {
        var rng = MathRNG(seed: seed)
        var wrong = word.wrong.map(\.text).filter { $0.lowercased() != word.right.lowercased() }.shuffled(using: &rng)
        for other in words.shuffled(using: &rng) where wrong.count < 2 && other.word != word.word && other.right.lowercased() != word.right.lowercased()
            && !wrong.contains(other.right) {
            wrong.append(other.right)
        }
        // (With almost nothing to choose from, a couple it plainly isn't.)
        for filler in ["a kind of cheese", "very loud indeed"] where wrong.count < 2 { wrong.append(filler) }
        var texts = [word.right] + wrong.prefix(2)
        texts.shuffle(using: &rng)
        return (texts.map { "It means \($0)." }, texts.firstIndex(of: word.right) ?? 0)
    }

    /// The key a day's asking is kept by, whether it went right or not; and the key what's given is paid by.
    static func asked(_ key: String, _ day: String) -> String { "\(key):q:\(day)" }
    static func paid(_ key: String, _ day: String) -> String { "\(key):\(day)" }

    // MARK: The neighbours

    struct Neighbour {
        /// What they open with, the first time in a day.
        let hello: [String]
        /// Themselves.
        let about: [String]
        let asker: (HouseNeighbours.Resident) -> Asker
    }

    static func neighbour(_ id: String) -> Neighbour? { neighbours[id] }

    private static func asker(_ r: HouseNeighbours.Resident, _ gift: Gift, ask: [String], right: [String], wrong: [String], again: String,
                              onward: [String] = [], rounds: Int = 1, offer: String = "Got a word for me?") -> Asker {
        Asker(key: "nb:\(r.id)", who: r.name, voice: .resident(r.id), ask: ask, onward: onward, right: right, wrong: wrong, again: again,
              gift: gift, rounds: rounds, offer: offer)
    }

    private static let neighbours: [String: Neighbour] = [
        "fennel": Neighbour(
            hello: ["Psst. Over here. No, here. Got a minute? You've got a minute.",
                    "Ah, the very person. I've heard things. Some of them were about you."],
            about: ["I used to be a pet, you know. Somebody's room had a spot for a fox. Then the rules changed, and I grew. Now I have a doorstep. It's better.",
                    "I keep a list of who's been where. It's for nobody. It's a very long list.",
                    "Foxes don't steal. We find things before other people have finished losing them."],
            asker: { asker($0, .find,
                           ask: ["Here's one I picked up. What do you reckon \u{201C}{word}\u{201D} means?",
                                 "Quick, before anyone hears: \u{201C}{word}.\u{201D} What's it mean?"],
                           right: ["Sharp. Nearly as sharp as a fox. Here, I found this. Don't ask where.",
                                   "That's it exactly. You've earned a little something from my collection."],
                           wrong: ["Close, but no. \u{201C}{Word}\u{201D} means {meaning}. Keep that under your hat.",
                                   "Not that. It means {meaning}. Now you know something most of the street doesn't."],
                           again: "That's today's secret word. Come back tomorrow. I'll have heard another.") }),
        "pim": Neighbour(
            hello: ["Ah. A new recruit. At ease. Well, mostly at ease.",
                    "Report! Anything to report? No? Splendid. Neither have I."],
            about: ["Admiral of the Avalon fleet. There is no fleet. There's a bath, and a boat in it.",
                    "I've sailed the seven seas. Then I sailed them again, the other way round, to be thorough.",
                    "Penguins can't fly. We were too busy being in charge."],
            asker: { asker($0, .coins(20),
                           ask: ["Inspection! Define \u{201C}{word}.\u{201D} Smartly, now.",
                                 "A question from the ship's log: what does \u{201C}{word}\u{201D} mean?"],
                           right: ["Correct! A sailor's wage for a sailor's answer.",
                                   "Spot on. Promoted. Here, from the ship's purse."],
                           wrong: ["As you were. \u{201C}{Word}\u{201D} means {meaning}. Learn it by the next watch.",
                                   "Negative. It's {meaning}. Back to your bunk, and study."],
                           again: "One inspection a day, sailor. Same time tomorrow.") }),
        "dumpling": Neighbour(
            hello: ["Oh. Hello. Have you eaten? I have. Twice.",
                    "Mm? Oh, it's you. Sit down. Everybody should sit down more."],
            about: ["I eat bamboo, mostly. And biscuits. And bamboo biscuits, which I invented.",
                    "I'm not lazy. I'm saving my energy for something. I'll know it when I see it.",
                    "My step gets the sun all afternoon. That's why I live here. That and the step."],
            asker: { asker($0, .treat,
                           ask: ["I've been chewing on a word. \u{201C}{word}.\u{201D} What does it mean? Take your time. I am.",
                                 "Before my nap: what's \u{201C}{word}\u{201D} mean, do you think?"],
                           right: ["Mm. Yes. That's it. Here, a treat for the pets. I was saving it. I wasn't, but here.",
                                   "You're clever. Clever people get a treat for Charlie and Pippy. That's the rule. I made it up just now."],
                           wrong: ["Ooh, no. \u{201C}{Word}\u{201D} means {meaning}. It's all right. I get things wrong all the time. Mostly lunch.",
                                   "Not quite. It's {meaning}. Have a sit, and think about it."],
                           again: "I've only got the one word in me a day. And it's been had. Tomorrow.") }),
        "stilts": Neighbour(
            hello: ["Hello down there! Lovely day up here. Probably down there too.",
                    "I saw you coming from three streets away. You walk very purposefully."],
            about: ["I eat the leaves off the tops of trees. Nobody else wants them. It works out.",
                    "I keep seeds in my hat. Things blow up here, and I catch them.",
                    "I've never seen my own feet. I'm told they're nice."],
            asker: { asker($0, .seeds,
                           ask: ["A word blew up here this morning. \u{201C}{word}.\u{201D} Do you know what it means?",
                                 "From up here, tell me: what does \u{201C}{word}\u{201D} mean?"],
                           right: ["Right! Here, some seeds I caught. Plant them somewhere I can see.",
                                   "Well done, down there! Have some seeds out of my hat."],
                           wrong: ["Ah, no. \u{201C}{Word}\u{201D} means {meaning}. It's easy to miss things from down there.",
                                   "Not that one. It means {meaning}. I'll throw you another tomorrow."],
                           again: "Nothing else has blown up here today. Try me tomorrow.") }),
        "chip": Neighbour(
            hello: ["You look like somebody who appreciates a good plank.",
                    "Busy, busy. Never too busy to chat. Slightly too busy. Go on."],
            about: ["Built my own house. And the one next door. And the one next door to that, which nobody's asked for.",
                    "Wood, mostly. Sometimes more wood. I'm a simple builder.",
                    "I chew things to the right size. That's not cheating. That's measuring with teeth."],
            asker: { asker($0, .chip(25),
                           ask: ["Pop quiz, builder's rules: what's \u{201C}{word}\u{201D} mean?",
                                 "A word for the toolbox: \u{201C}{word}.\u{201D} What does it mean?"],
                           right: ["Square and level! I'm chipping in for you. Chip chips in. Ha.",
                                   "Solid work. That's worth a few coins towards something. In your name."],
                           wrong: ["Wobbly. \u{201C}{Word}\u{201D} means {meaning}. Measure twice, answer once.",
                                   "Not quite load-bearing. It's {meaning}. I'll have another tomorrow."],
                           again: "One a day, or the toolbox gets untidy. Tomorrow.") }),
        "reginald": Neighbour(
            hello: ["Ah. You. Do stand there. Not too near the topiary.",
                    "Good day. One has been expecting somebody. You'll do."],
            about: ["The big place was my grandfather's. He was also a lion. It runs in the family.",
                    "One has a butler called Higgins. He walks up and down the drive, so one knows the drive is still there.",
                    "One doesn't do anything, exactly. One presides.",
                    "One has let the south wing to a reading group. Very quiet people. They pay in candles. One has never had so many candles."],
            asker: { asker($0, .gem,
                           ask: ["Very well. Question the first: what does \u{201C}{word}\u{201D} mean?",
                                 "Question the second: \u{201C}{word}.\u{201D} Its meaning, please.",
                                 "And the third, and final, question: \u{201C}{word}\u{201D}?"],
                           right: ["Three out of three. Remarkable. Higgins! The gem.",
                                   "All three. One is very nearly impressed. Do take a gem."],
                           wrong: ["No. \u{201C}{Word}\u{201D} means {meaning}. The examination is over. One examines again tomorrow.",
                                   "Incorrect. It's {meaning}. That concludes today's examination."],
                           again: "One examines once a day. Come back tomorrow. Do wipe your feet.",
                           onward: ["Correct. Higgins, note it down.", "Correct again. Steady, now."],
                           rounds: 3, offer: "Sit your examination") }),
        "bramble": Neighbour(
            hello: ["Mind the moss. Hello. Mind it, though.",
                    "Oh, it's you. The park says hello. I say hello as well, separately."],
            about: ["I dig. It's what I'm for. Truffles, mostly. Coins, sometimes. A boot, once.",
                    "Every bench in this park has a name. I named them. Don't tell them.",
                    "I've been in this park longer than the park has."],
            asker: { asker($0, .coins(15),
                           ask: ["I dug up a word. \u{201C}{word}.\u{201D} What's it mean?",
                                 "Here's a word with mud on it: \u{201C}{word}.\u{201D} Know what it means?"],
                           right: ["That's it. Here, I dug these up. Coins grow in the funniest places.",
                                   "Spot on. Have a few coins out of the mud. Wipe them first."],
                           wrong: ["Wrong end of the stick. \u{201C}{Word}\u{201D} means {meaning}.",
                                   "Nope. It's {meaning}. Dig a little deeper next time."],
                           again: "That's all I've dug up today. The ground needs a rest.") }),
        "ellie": Neighbour(
            hello: ["Welcome, welcome. Please don't touch the exhibits. Or me.",
                    "Ah, a visitor! We get so few that aren't pigeons."],
            about: ["I never forget anything. It's very tiring. I remember the dust on every plinth.",
                    "The museum holds what the family's done: words mastered, numbers mastered, things found. Some plinths are still waiting for you.",
                    "I was a pet once, in somebody's room. Now I'm a professor. Promotions are strange."],
            asker: { asker($0, .coins(20),
                           ask: ["A question for the collection: what does \u{201C}{word}\u{201D} mean?",
                                 "Let's test your scholarship. \u{201C}{word},\u{201D} if you please?"],
                           right: ["Excellent scholarship. The museum pays its experts. Not much. This much.",
                                   "Quite right. A small fee, for your expertise."],
                           wrong: ["Ah, no. \u{201C}{Word}\u{201D} means {meaning}. I'd write that down. I don't need to.",
                                   "Not quite. It's {meaning}. Come back tomorrow: the museum's open every day."],
                           again: "One question a day, or the scholars complain. Tomorrow.") }),
    ]

    // MARK: The people out walking

    struct Walker {
        let name: String
        let voice: HouseVoice
        let hello: [String]
        /// Things to ask them, and what they say.
        let topics: [(ask: String, answer: String)]
        /// One who'll put a word to him.
        var asker: Asker? = nil
    }

    /// Everybody out walking, in the order the town sets them going (HouseBustle.start): three round Avalon (the
    /// jogger, the one with the dog, and one more), three round the streets outside (the third a kid), one in the
    /// park, and one up and down the big place's drive.
    static let walkers: [Walker] = [
        Walker(name: "Dash", voice: HouseVoice(pitch: 190, range: 5, pace: 0.75, size: 1.0, breath: 0.3),
               hello: ["Hi! Can't stop! I can, actually. I just don't like to.", "Morning! Is it morning? I've been running since Tuesday."],
               topics: [("Where are you running to?", "Round. Then round again. The trick is never to arrive anywhere."),
                        ("Do you ever stop?", "Once, in 2019. Didn't care for it. Everything just stood there."),
                        ("Can I come?", "Course! Keep up! You won't, nobody does, but it's lovely of you to try.")]),
        Walker(name: "Marjorie", voice: HouseVoice(pitch: 215, range: 5, pace: 1.1, size: 1.05, wobble: 0.2),
               hello: ["Oh, hello, dear. Say hello, Biscuit. He won't. He's shy.", "Biscuit, look, a friend! He's wagging. That's a yes."],
               topics: [("What's your dog called?", "Biscuit. He came with that name. He came with a lot of opinions too."),
                        ("Can I pat Biscuit?", "Go on. Behind the ears. There. Now you're friends for life. He's very loyal. And easily bribed."),
                        ("Where are you going?", "Round Avalon, twice a day. Biscuit has to check every lamppost. They might have changed.")]),
        Walker(name: "Mr Plum", voice: HouseVoice(pitch: 120, range: 4, pace: 1.25, size: 0.92, wobble: 0.3, breath: 0.18),
               hello: ["Ah. Hello, young person. Have you noticed the weather? I have. I write it down.",
                       "Good day. Seventeen degrees and a light breeze. I measured it with my elbow."],
               topics: [("Why do you write the weather down?", "So I know what it was. Nobody else keeps track. Somebody has to."),
                        ("What's it going to do tomorrow?", "Weather. Almost certainly. I'd bet my umbrella on it."),
                        ("How long have you lived here?", "Since before the street had a name. We called it The Street. It was very confusing.")]),
        Walker(name: "Nell", voice: HouseVoice(pitch: 230, range: 5, pace: 1.0, size: 1.08),
               hello: ["Oh! You made me jump. I'm usually the only one about. I bake at night.",
                       "Hello! Off to the bakery. Or back from it. I lose track."],
               topics: [("Why do you bake at night?", "Bread doesn't sleep. So neither do I. Somebody has to keep it company."),
                        ("What's the best thing you make?", "Cinnamon buns. I make sixty. Fifty-nine get to the shop."),
                        ("Aren't you tired?", "Always. But the town smells of bread in the morning, and that's me. That's worth it.")]),
        Walker(name: "Gus", voice: HouseVoice(pitch: 140, range: 4, pace: 0.95, size: 0.95, growl: 0.1),
               hello: ["Post! Nothing for you, sorry. Nothing for anyone. I just like walking the round.",
                       "Afternoon! Lovely day for delivering. Every day is."],
               topics: [("Have you got any letters for me?", "Not today. But the day's not over. Letters turn up when they're ready."),
                        ("What's the strangest thing you've delivered?", "A parcel addressed to the moon. I left it with Stilts. He's nearest."),
                        ("Do dogs chase you?", "Biscuit does. Then he forgets why and walks with me instead. We're friends now.")]),
        Walker(name: "Tilly", voice: HouseVoice(pitch: 330, range: 7, pace: 0.85, size: 1.3),
               hello: ["Hi! I'm Tilly. I'm eight. I'm the best at words on this whole street.",
                       "Oh, it's you! Want a word duel? I always win. Nearly always."],
               topics: [("Who are you?", "Tilly! I live round the corner. I've got a library card AND a bike."),
                        ("What are you doing?", "Walking round and round until something interesting happens. Something usually does.")],
               asker: Asker(key: "walk:tilly", who: "Tilly", voice: HouseVoice(pitch: 330, range: 7, pace: 0.85, size: 1.3),
                            ask: ["Word duel! Ready? What does \u{201C}{word}\u{201D} mean? No looking!",
                                  "OK. Hard one. \u{201C}{word}.\u{201D} Go!"],
                            right: ["Aww! You got it! OK, fine, you win. Here's my lucky coins.",
                                    "Ugh, right again! You're nearly as good as me. Take these."],
                            wrong: ["Ha! I win! \u{201C}{Word}\u{201D} means {meaning}. Rematch tomorrow?",
                                    "Nope! It's {meaning}. One nil to me!"],
                            again: "We've had our duel today. Rematch tomorrow! I'm practising.",
                            gift: .coins(10), offer: "Word duel!")),
        Walker(name: "Wendell", voice: HouseVoice(pitch: 110, range: 3, pace: 1.3, size: 0.9, breath: 0.25),
               hello: ["Shh. Hello. Shh. There's a bird.", "Oh, hello. I'm watching the birds. They're watching me back."],
               topics: [("What are you looking at?", "A robin. Or a leaf. It's hard to tell from here. I'm giving it the benefit of the doubt."),
                        ("Can I look through your binoculars?", "Of course. There. That's a pigeon. Isn't it magnificent? It isn't. But look at it trying."),
                        ("What's your favourite bird?", "The heron. It stands very still for hours. Like me. We understand each other.")]),
        Walker(name: "Higgins", voice: HouseVoice(pitch: 125, range: 2, pace: 1.2, size: 0.92),
               hello: ["Good day. Higgins, butler to Sir Reginald. One walks the drive.",
                       "Ah. A visitor. Sir Reginald is at home. He is always at home."],
               topics: [("Who are the people in the hoods?", "A reading group, one is told. Sir Reginald has let them the south wing. One has no opinion about hoods. None whatsoever."),
                        ("Why do you walk up and down the drive?", "So Sir Reginald knows the drive is still there. It always is. One checks."),
                        ("What's Sir Reginald like?", "Very grand. Very particular. If you answer his three questions, he gives a gem. He enjoys it, though he'd never say."),
                        ("Do you like being a butler?", "One is very good at it. Being good at things is a kind of liking them.")]),
    ]

    // MARK: Odd things going on

    struct Odd {
        let voice: HouseVoice?
        let replies: [(say: String, back: String)]
        var asker: Asker? = nil
    }

    static func odd(_ scene: HouseBustle.Scene) -> Odd {
        switch scene {
        case .saucer:
            Odd(voice: HouseVoice(pitch: 520, range: 9, pace: 0.8, size: 1.4, wobble: 1.2),
                replies: [("Wave at the saucer", "A small green hand waves back. The cow doesn't wave. The cow is busy."),
                          ("Shout: \u{201C}Put the cow down!\u{201D}", "A voice from above: \u{201C}We are only borrowing it.\u{201D} The cow has been here before."),
                          ("Ask the cow if it's all right", "\u{201C}Moo,\u{201D} says the cow, which you take to mean yes. It does this every Thursday.")])
        case .ducks:
            Odd(voice: HouseVoice(pitch: 380, range: 6, pace: 0.7, size: 1.3, growl: 0.2, breath: 0.25),
                replies: [("Quack at them", "The one at the front quacks back. They all stop. They all look at you. Then on they go, in step."),
                          ("Ask where they're going", "The last one says: \u{201C}Pond.\u{201D} Ducks always know where the pond is. Even before there is one."),
                          ("Count them", "Seven. You count again. Eight. Again: seven. One of them is very good at hiding.")])
        case .sofa:
            Odd(voice: HouseVoice(pitch: 150, range: 4, pace: 1.05, size: 0.95),
                replies: [("Which house is it for?", "\u{201C}Number nine,\u{201D} says the one at the front. There is no number nine. \u{201C}Then we'll keep looking,\u{201D} says the one at the back."),
                          ("Want a hand?", "\u{201C}No thank you. It's not heavy. It's just a long way.\u{201D}"),
                          ("Why don't you sit down on it?", "They look at each other. Nobody's ever asked. They sit. \u{201C}Oh,\u{201D} says one. \u{201C}Oh, that's nice.\u{201D} Then they pick it up again.")])
        case .gnomes:
            Odd(voice: HouseVoice(pitch: 260, range: 2, pace: 1.3, size: 1.25, wobble: 0.6, breath: 0.3),
                replies: [("Say hello", "Eight voices, all at once, very quietly: \u{201C}Hello.\u{201D} Then nothing. Then, still: \u{201C}Hello.\u{201D}"),
                          ("Back away slowly", "You back away. They don't move. They don't need to.")],
                asker: Asker(key: "odd:gnomes", who: "Gnomes", voice: HouseVoice(pitch: 260, range: 2, pace: 1.3, size: 1.25, wobble: 0.6, breath: 0.3),
                             symbol: "questionmark.bubble.fill",
                             ask: ["\u{201C}We want a word,\u{201D} say the gnomes, together. \u{201C}\u{2018}{Word}.\u{2019} Tell us what it means, and the ring will give you something.\u{201D}"],
                             right: ["The gnomes nod, all eight at once. When you look down, there's a gem in the grass. When you look up, they're all facing the other way."],
                             wrong: ["The gnomes sigh, all eight. \u{201C}\u{2018}{Word}\u{2019} means {meaning}. Come back when the ring comes back.\u{201D}"],
                             again: "\u{201C}You have had your word today,\u{201D} say the gnomes. \u{201C}We will see you again.\u{201D} They will.",
                             gift: .gem, offer: "Ask what they want"))
        case .bear:
            Odd(voice: nil,
                replies: [("Nod again", "It nods again. You nod again. This could go on all afternoon. It does, for a while."),
                          ("Sit down next to it", "You sit. The bear shifts up to make room. The two of you look at the park for a bit. It's a good park."),
                          ("Ask if it's cold", "The bear thinks about it for a long time. Then it shrugs, which is a lot of bear moving at once.")])
        case .cat:
            Odd(voice: HouseVoice(pitch: 165, range: 4, pace: 1.0, size: 0.95),
                replies: [("Ask the firefighter", "\u{201C}Every Thursday,\u{201D} says the firefighter. \u{201C}She climbs up, we come out, she watches us put the ladder up, then she climbs down on her own. We're not sure who's winning.\u{201D}"),
                          ("Call the cat", "The cat looks at you. Then at the ladder. Then away, at nothing, for a long time. That's a no."),
                          ("Ring the bell", "DING. Everybody on Avalon looks out of their windows. The cat looks very pleased with you.")])
        }
    }

    // MARK: The pets

    static func petVoice(_ name: String) -> HouseVoice {
        name == "Pippy" ? HouseVoice(pitch: 430, range: 6, pace: 1.0, size: 1.35, wobble: 0.5, breath: 0.2, volume: 0.35)
            : HouseVoice(pitch: 360, range: 8, pace: 0.7, size: 1.3, breath: 0.25, volume: 0.35)
    }

    /// What one of them's thinking, patted.
    static func thought(_ name: String, turn: Int) -> String {
        let lines = name == "Pippy"
            ? ["Pippy's deciding whether to let you do that again. Maybe.",
               "Pippy looks at you as if you've said something silly. You haven't said anything.",
               "Pippy has knocked something off a table today. She won't say where.",
               "Pippy purrs, remembers herself, and stops."]
            : ["Charlie's thinking about running. Fast. Then a nap. Then running in his sleep.",
               "Charlie had an idea. It was about a squirrel. It's gone now.",
               "Charlie leans on you with his whole weight, which isn't much, but it's all of it.",
               "Charlie's thinking about the sofa. All of it. Specifically, all of it."]
        return lines[turn % lines.count]
    }
}

// MARK: - Talking

extension HouseWalkabout {
    /// Something said with replies to it: each runs what comes next.
    func converse(_ said: Said, _ options: [(say: String, then: () -> Void)]) {
        var said = said
        said.replies = options.map(\.say)
        answering = options.map(\.then)
        self.said = said
    }

    // MARK: The neighbours

    /// Walk up to one of the neighbours: hello, the first time in a day, and then whatever they've got to say; and what
    /// there is to say back.
    func talk(_ id: String) {
        guard let resident = HouseNeighbours.residents.first(where: { $0.id == id }) else { return }
        let turn = turns[id, default: 0]
        turns[id] = turn + 1
        let day = MathStore.day()
        var text: String, footnote: String?
        if turn == 0, let script = HouseChats.neighbour(id) {
            text = script.hello[Int(HouseFinds.seed(id, day) % UInt64(script.hello.count))]
        } else {
            let line = HouseNeighbours.line(resident, turn: turn - 1, day: day, words: words, news: news())
            text = line.text
            footnote = line.word.map { "\($0.word): \($0.meaning)" }
        }
        footnote = footnote ?? promise(resident)
        menu(resident, text, footnote: footnote)
        MathAudio.shared.play("tap", volume: 0.5)
        hop("res:\(id)")
    }

    /// What there is to say to one of them: a word (a kid's own question, once a day), the news, themselves.
    private func menu(_ resident: HouseNeighbours.Resident, _ text: String, footnote: String?) {
        let id = resident.id, day = MathStore.day()
        let said = Said(who: resident.name, text: text, symbol: "bubble.left.fill", footnote: footnote, voice: .resident(id))
        var options: [(String, () -> Void)] = []
        if let script = HouseChats.neighbour(id) {
            let asker = script.asker(resident)
            if role == "kid", !vocab.isEmpty, !house.state.done.contains(HouseChats.asked(asker.key, day)) {
                options.append((asker.offer, { [weak self] in self?.ask(asker, then: { self?.menu(resident, $0, footnote: $1) }) }))
            } else if role != "kid", !words.isEmpty {
                // (The grown-ups hear the word, and what it means: nothing's asked of them.)
                options.append(("What's the word today?", { [weak self] in
                    guard let self else { return }
                    let n = turns[id, default: 0]
                    turns[id] = n + 1
                    let line = HouseNeighbours.line(resident, turn: 2 * n, day: day, words: words, news: [])
                    menu(resident, line.text, footnote: line.word.map { "\($0.word): \($0.meaning)" })
                }))
            }
            options.append(("What's new?", { [weak self] in
                guard let self else { return }
                let items = self.news(), n = turns[id, default: 0]
                turns[id] = n + 1
                menu(resident, items.isEmpty ? resident.chatter[n % resident.chatter.count] : items[n % items.count], footnote: nil)
            }))
            options.append(("Tell me about you", { [weak self] in
                guard let self else { return }
                let n = turns[id, default: 0]
                turns[id] = n + 1
                let about = script.about + resident.chatter
                menu(resident, about[n % about.count], footnote: nil)
            }))
        }
        converse(said, options)
    }

    /// What one of them gives for a word right, to say under what they say.
    private func promise(_ resident: HouseNeighbours.Resident) -> String? {
        guard role == "kid", let script = HouseChats.neighbour(resident.id) else { return nil }
        let asker = script.asker(resident)
        guard !house.state.done.contains(HouseChats.asked(asker.key, MathStore.day())) else { return nil }
        guard !vocab.isEmpty else { return "Learn some words in Vocab, and the neighbours will ask you about them." }
        let reward = describe(asker.gift)
        return asker.rounds > 1 ? "Get \(asker.who)'s \(asker.rounds) questions right for \(reward), once a day."
            : "Get \(asker.who)'s word right for \(reward), once a day."
    }

    private func describe(_ gift: HouseChats.Gift) -> String {
        switch gift {
        case .coins(let n): "\(n) coins"
        case .gem: "a gem"
        case .find: "something from his collection"
        case .treat: "a treat for the pets"
        case .seeds: "seeds for your garden"
        case .chip(let n): unbuilt() == nil ? "\(n) coins" : "\(n) coins towards the town's project"
        }
    }

    /// The town project being saved for: the first that isn't built.
    private func unbuilt() -> HouseProjects.Project? {
        let town = self.town
        return HouseProjects.all.first { (town.projects[$0.id] ?? 0) < $0.cost }
    }

    // MARK: A word, asked

    /// Somebody puts one of his words to him (or, `round` on, the next of several in a row). `then` is told what's
    /// said after, for whoever asked to carry on from (their menu); nil, and the card just says it.
    func ask(_ asker: HouseChats.Asker, round: Int = 0, asked: [String] = [], then: ((String, String?) -> Void)? = nil) {
        let day = MathStore.day()
        let key = HouseChats.asked(asker.key, day)
        guard round > 0 || !house.state.done.contains(key) else { return say(asker, asker.again, footnote: nil, then: then) }
        guard let word = HouseChats.word(for: asker.key, me: me, day: day, round: round, from: vocab, not: asked) else {
            return say(asker, "Learn a few words in Vocab first. Then I'll have something to ask you.", footnote: nil, then: then)
        }
        let rounds = min(asker.rounds, vocab.count)
        let options = HouseChats.options(for: word, from: vocab, seed: HouseFinds.seed(asker.key + me + word.word, day))
        let text = HouseChats.fill(asker.ask[min(round, asker.ask.count - 1)], word: word.word)
        let footnote = rounds > 1 ? "Question \(round + 1) of \(rounds)." : nil
        converse(Said(who: asker.who, text: text, symbol: "questionmark.bubble.fill", footnote: footnote, voice: asker.voice),
                 options.texts.indices.map { n in (options.texts[n], { [weak self] in
                     self?.answered(asker, word: word, right: n == options.right, round: round, rounds: rounds, asked: asked + [word.word], then: then)
                 }) })
    }

    private func answered(_ asker: HouseChats.Asker, word: HuzzWord, right: Bool, round: Int, rounds: Int, asked: [String],
                          then: ((String, String?) -> Void)?) {
        let day = MathStore.day()
        // Asked, right or wrong: once a day.
        if round == 0 { house.perform(.mark(key: HouseChats.asked(asker.key, day))) }
        var rng = MathRNG(seed: HouseFinds.seed(asker.key + word.word, day))
        guard right else {
            MathAudio.shared.play("deny", volume: 0.45)
            let text = HouseChats.fill(asker.wrong[rng.int(asker.wrong.count)], word: word.word, meaning: word.meaning)
            say(asker, text, footnote: "Another word tomorrow.", then: then)
            sent()
            return
        }
        if round + 1 < rounds {
            MathAudio.shared.play("equip", volume: 0.5)
            let onward = asker.onward.isEmpty ? "Right." : asker.onward[min(round, asker.onward.count - 1)]
            let next = HouseChats.word(for: asker.key, me: me, day: day, round: round + 1, from: vocab, not: asked)
            guard next != nil else { return given(asker, rng: &rng, then: then) }
            // (A moment to take it in: then the next.)
            said = Said(who: asker.who, text: onward, symbol: "checkmark.bubble.fill", footnote: "\(round + 1) right so far.", voice: asker.voice)
            answering = []
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.4))
                guard let self, self.said?.who == asker.who, self.said?.text == onward else { return }
                self.ask(asker, round: round + 1, asked: asked, then: then)
            }
            return
        }
        given(asker, rng: &rng, then: then)
    }

    private func given(_ asker: HouseChats.Asker, rng: inout MathRNG, then: ((String, String?) -> Void)?) {
        let day = MathStore.day()
        let got = give(asker.gift, key: HouseChats.paid(asker.key, day), day: day)
        MathAudio.shared.play(asker.gift == .gem ? "goal" : "equip", volume: 0.6)
        say(asker, asker.right[rng.int(asker.right.count)], footnote: got, then: then)
        sent()
    }

    /// Give what's given for a word right, the once for its key: what's been given, to say under it.
    private func give(_ gift: HouseChats.Gift, key: String, day: String) -> String? {
        var rng = MathRNG(seed: HouseFinds.seed(key, me))
        switch gift {
        case .coins(let n):
            return house.pay(key: key, coins: n, gems: 0, from: "neighbours") ? "+\(n) coins" : nil
        case .gem:
            return house.pay(key: key, coins: 0, gems: 1, from: "neighbours") ? "+1 gem" : nil
        case .treat:
            return house.perform(.treat(key: key)) ? "A treat for the pets, in your pockets." : nil
        case .seeds:
            let kind = HouseGarden.kinds[rng.int(HouseGarden.kinds.count)]
            guard house.perform(.mark(key: key)) else { return nil }
            house.perform(.pocket(what: "seed:\(kind.id)", by: 2))
            return "Two packets of \(kind.name) seeds, in your pockets."
        case .find:
            let kinds = HouseFinds.kinds.filter { $0.sort == .ground || $0.sort == .dig }
            guard !kinds.isEmpty else { return nil }
            let kind = kinds[rng.int(kinds.count)]
            let first = (house.state.found[kind.id] ?? 0) == 0
            guard house.perform(.find(kind: kind.id, key: key)) else { return nil }
            let found = house.state.found.count
            if first, found % HouseFinds.prizeEvery == 0, house.pay(key: "finds:\(found)", coins: HouseFinds.prize, gems: 0, from: "finds") {
                tell("\(found) kinds of find: \(HouseFinds.prize) coins.")
            }
            return "\(first ? "A new find" : "A find"): \(kind.name.lowercased()). In your pockets, and your book."
        case .chip(let n):
            guard let project = unbuilt() else { return give(.coins(n), key: key, day: day) }
            guard house.perform(.mark(key: key)) else { return nil }
            let share = min(n, project.cost - (town.projects[project.id] ?? 0))
            guard share > 0 else { return nil }
            house.post("chip", data: .init(project: project.id, coins: share))
            return "\(share) coins into \(project.name.lowercased()), in your name."
        }
    }

    /// What somebody who asks says: on a card of its own, or (`then`) carried on from where they asked.
    private func say(_ asker: HouseChats.Asker, _ text: String, footnote: String?, then: ((String, String?) -> Void)?) {
        if let then { return then(text, footnote) }
        answering = []
        said = Said(who: asker.who, text: text, symbol: asker.symbol, footnote: footnote, voice: asker.voice)
    }

    // MARK: The people out walking

    /// Stop one of the people out walking for a chat: they stand and face you until the card goes.
    func talkToWalker(_ n: Int) {
        guard HouseChats.walkers.indices.contains(n) else { return }
        let walker = HouseChats.walkers[n]
        stage.bustle.hold(n)
        holding = n
        let day = MathStore.day()
        MathAudio.shared.play("tap", volume: 0.5)
        // (Higgins has something else to say to anybody who's seen under the High Hood's hood. CultWalk.swift.)
        if walker.name == "Higgins", let knows = cult.higgins { return walkerChat(n, knows, asked: []) }
        walkerChat(n, walker.hello[Int(HouseFinds.seed(walker.name, day) % UInt64(walker.hello.count))], asked: [])
    }

    private func walkerChat(_ n: Int, _ text: String, footnote: String? = nil, asked: [String]) {
        let walker = HouseChats.walkers[n]
        var options: [(String, () -> Void)] = []
        if let asker = walker.asker, role == "kid", !vocab.isEmpty, !house.state.done.contains(HouseChats.asked(asker.key, MathStore.day())) {
            options.append((asker.offer, { [weak self] in self?.ask(asker, then: { self?.walkerChat(n, $0, footnote: $1, asked: asked) }) }))
        }
        for topic in walker.topics where !asked.contains(topic.ask) && options.count < 3 {
            options.append((topic.ask, { [weak self] in self?.walkerChat(n, topic.answer, asked: asked + [topic.ask]) }))
        }
        var footnote = footnote
        if footnote == nil, let asker = walker.asker, role == "kid", !vocab.isEmpty, !house.state.done.contains(HouseChats.asked(asker.key, MathStore.day())) {
            footnote = "Win \(walker.name)'s word duel for \(describe(asker.gift)), once a day."
        }
        converse(Said(who: walker.name, text: text, symbol: "bubble.left.fill", footnote: footnote, voice: walker.voice), options)
    }

    // MARK: Odd things

    /// Walk up to something odd going on: what's to be seen, and what to do about it.
    func lookAt(_ scene: HouseBustle.Scene) {
        MathAudio.shared.play("tap", volume: 0.5)
        oddChat(scene, scene.said.text, asked: [])
    }

    private func oddChat(_ scene: HouseBustle.Scene, _ text: String, footnote: String? = nil, asked: [String]) {
        let odd = HouseChats.odd(scene)
        var options: [(String, () -> Void)] = []
        if let asker = odd.asker, role == "kid", !vocab.isEmpty, !house.state.done.contains(HouseChats.asked(asker.key, MathStore.day())) {
            options.append((asker.offer, { [weak self] in self?.ask(asker, then: { self?.oddChat(scene, $0, footnote: $1, asked: asked + [asker.offer]) }) }))
        }
        for reply in odd.replies where !asked.contains(reply.say) && options.count < 3 {
            options.append((reply.say, { [weak self] in self?.oddChat(scene, reply.back, asked: asked + [reply.say]) }))
        }
        converse(Said(who: scene.said.who, text: text, symbol: "questionmark.bubble.fill", footnote: footnote, voice: odd.voice), options)
    }

    // MARK: Helpers

    /// One of the town's figures gives a little hop.
    func hop(_ key: String) {
        guard let body = stage.prop(key)?.childNode(withName: "body", recursively: false) else { return }
        let hop = SCNAction.sequence([.moveBy(x: 0, y: 0.25, z: 0, duration: 0.12), .moveBy(x: 0, y: -0.25, z: 0, duration: 0.14)])
        hop.timingMode = .easeOut
        body.runAction(hop)
    }
}
