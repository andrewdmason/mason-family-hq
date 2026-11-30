import Foundation

// What they say at the Huzz House. Each of the eight has a voice of her
// own: how she says hello to a stranger and to somebody she's fond of, what
// she makes of a present, how she asks what a word means, what she writes
// in a note. And each has six conversations that are hers alone, one for
// each step of getting to know her, with three things he could say back.
// What he says is a way of saying it (HuzzTone), and each of them warms to
// different ways.
//
// In her lines, {name} is his name, {brother} his brother's, {gift} what he
// gave, {place} where they went, {fact} something he told her, {word} a
// word he's learning, {example} the sentence Vocab knows it by, {why} why
// what he took it for is wrong, {thing} what she's lost, {days} how long
// it's been.

struct HuzzTalk: Identifiable, Equatable {
    struct Choice: Equatable {
        let text: String
        let tone: HuzzTone
        let reply: String
    }

    /// "t0", "t1", "t2", "e4", "t6", "e8": the two with an e are the ones that matter most.
    let id: String
    /// Hearts before she'll have it.
    let hearts: Int
    var event = false
    let line: String
    let choices: [Choice]
    /// What it tells him about her, for his book.
    var reveals: String? = nil
}

struct HuzzVoice {
    /// The first thing she ever says to him.
    let hello: String
    let greet: [HuzzStage: [String]]
    let chatter: [String]
    /// What she says back to something he's said or done, by what she makes of it.
    let react: [HuzzTaste: String]
    /// They've something in common; or they haven't, and it's noted.
    let same: String
    let noted: [String]
    /// Bringing up something he told her before.
    let recall: [String]
    let gift: [HuzzTaste: [String]]
    /// The same present as last time.
    let again: String
    /// Saying something with one of his Vocab words in it: round the sentence Vocab knows the word by ({example});
    /// or, for a word with no sentence, about the word itself ({word}).
    let frames: [String]
    let ask: String
    /// He's shown he knows what it means; and he's got it wrong ({why}: what the word he took it for means, or what it does).
    let got: [String]
    let miss: [String]
    let dateYes: String
    let dateGood: String
    let dateOK: String
    let dateBad: String
    /// He's not been for a while.
    let missed: String
    /// His brother's been round.
    let rival: String
    /// Both of the day's goals are done.
    let praise: String
    /// Asked to go steady: yes; not yet; and when she's going steady with his brother.
    let yes: String
    let notYet: String
    let taken: String
    /// Asked to move in.
    let moved: String
    let birthday: String
    /// Notes left at his door: after a present she loved, and after going out.
    let thanks: String
    let after: String
    /// What she's lost on the beach, how she asks, and what she says when it's back.
    let lost: String
    let lostAsk: String
    let lostThanks: String
    /// To Mom or Dad, come to look.
    let parent: String
    let talks: [HuzzTalk]

    func greeting(_ stage: HuzzStage) -> [String] {
        var s = stage
        while true {
            if let lines = greet[s], !lines.isEmpty { return lines }
            guard let lower = HuzzStage(rawValue: s.rawValue - 1) else { return [hello] }
            s = lower
        }
    }
}

enum HuzzScript {
    static func voice(_ id: String) -> HuzzVoice? { voices[id] }

    /// A line with what it's about put in.
    static func fill(_ line: String, _ values: [String: String]) -> String {
        var out = line
        for (key, value) in values { out = out.replacingOccurrences(of: "{\(key)}", with: value) }
        return out
    }

    private static let voices: [String: HuzzVoice] = [
        "marina": marina(), "juniper": juniper(), "zadie": zadie(), "priya": priya(),
        "coco": coco(), "wren": wren(), "luna": luna(), "bex": bex(),
    ]

    private typealias C = HuzzTalk.Choice

    // The voice of all of it (Andrew, 2026-11-30: "we can make the content pg13. They love Adam Sandler and
    // Will Ferrell movies"): loud, dumb, committed, a bit gross, and soft in the middle. Burps, barf, trash
    // talk and people yelling for no reason are all in. The romance itself stays where it was: hearts, a
    // note, a punch on the arm.

    // MARK: Nana Huzz

    static let nanaHello = "WHO'S ON MY PORCH? Oh. A small one. I'm Nana Huzz. This is my house. I won it arm-wrestling a marine in 1974, and I'd do it again, he cried. Eight girls board with me, heaven help me, and every one of them's a lunatic. You can visit. There are rules. Sit. SIT."
    static let nanaRules = "One: you're kind, or I throw you in the bay. I've done it. Ask the mailman. Two: you listen more than you talk. Every one of them has a thing she loves and a thing that makes her want to barf, and she'll tell you which if you shut your pie hole. Three: nobody goes anywhere till your practice is done. I'll know. I always know. It's a gift and a curse. Four: they use big words, these girls. Nod at one you don't know and they'll smell it on you. A girl's got no more hearts for you than words she's heard you get right. So learn your words. Now go say hello. They don't bite. Bex bites."
    static let nanaNight = "IT IS THE MIDDLE OF THE NIGHT. They're asleep, I'm in my curlers, and you've seen too much. Zadie's out there somewhere with that cursed ukulele, and Luna's on my roof again. Go home. Brush your teeth. You smell like a foot."
    static let nanaParent = "You'll be the parents. I've heard all about you. Only the embarrassing parts, don't worry. They're good boys: polite, and they always ask before they borrow the boat. They never bring it back. But they ask."

    /// What Nana has to say today, to somebody who's been told the rules: a hint about one of the girls, different every day.
    static func nanaTip(day: String, who: String) -> String {
        let tips: [String] = [
            "Marina'll take a shell off the beach over anything from a shop. And don't give that girl a candle. She ate the last one. Thought it was cheese.",
            "Juniper likes what grows. Flowers out of your own garden, not a shop's. She can tell. She sniffs them like a bloodhound. It's unsettling.",
            "Zadie wants music, or anything old with a story in it. Do NOT ask her to exercise. She'll write a song about it. Eleven verses. I've lived it.",
            "Priya? Something to take apart. Or a rock with something inside it. Flowers make her sneeze so hard the robot falls over.",
            "Coco's easy: feed her, or give her something to hug. Don't bring her a fish. She screamed for an hour. The fish was already dead. It got deader.",
            "Wren's slow to warm up, and worth it. Books, pens, old keys. Nothing that makes a noise. She'll look at you. You don't want that look. I've seen grown men apologise.",
            "Luna likes anything to do with the sky. If you ever catch a firefly, bring it to her. She'll talk to it for a while first. Let her.",
            "Bex will tell you she doesn't want anything. She wants a whoopee cushion. She has nine. She wants ten. Flowers she'll plant in a boot, out of spite.",
            "A girl remembers what you tell her about yourself. So tell the truth. It's easier to keep track of, and lying makes your ears go red. Yes, yours. Just now.",
            "Showing off never got anybody anywhere on this porch. My late husband showed off once. Fell straight off the pier. Ask them a question. Then SHUT UP and listen.",
            "If one of them's lost something on the beach, she'll say so. Find it, bring it back, and you've a friend for life. Wash your hands after. That beach has seen things.",
            "They'll go out with you once you're proper friends. Three hearts. And not before your practice is done. I don't care if your pants are on fire.",
            "The pier at sunset. The roof for the stars. The fire once it's dark. Timing, dear. It's all timing. That, and not eating beans beforehand.",
            "Every one of them has a birthday. It's in your book once you've met her. A present on the day counts three times over. I don't make the rules. I DO make the rules. It's my house.",
            "When you've a sweetheart, you bring her home to meet your mother and father. Then we'll talk about anybody moving anywhere. I'll need to inspect your bathroom.",
            "Done your ten minutes and your math? Then there's more of them free to talk today. They like a boy who does his work. So do I. I once dumped a man over long division.",
        ]
        return tips[Int(HouseFinds.seed(who, day + ":nana") % UInt64(tips.count))]
    }

    /// What Nana tells Mom or Dad about one of the boys.
    static func nanaReport(name: String, hearts: HuzzState) -> String {
        if let steady = hearts.steady, let girl = HuzzHouse.girl(steady) {
            return hearts.home ? "\(name) and \(girl.name)? She's moved to Avalon. I miss her at breakfast. I don't miss the noise. He's good to her."
                : "\(name)'s going steady with \(girl.name). He asked very nicely. Brought a bracelet. His voice cracked. We all pretended not to hear."
        }
        guard let top = hearts.met.first, let girl = HuzzHouse.girl(top), hearts.bond(top).hearts > 0 else { return "\(name) hasn't been out much yet. Send him over. I've lemonade, and opinions." }
        return "\(name)'s been spending time with \(girl.name). \(hearts.bond(top).hearts) hearts, if you're counting. I am. I've a chart."
    }

    // MARK: Marina

    private static func marina() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "Quick. Biggest wave you've ever seen. And don't lie. I can smell a liar. It smells like sunscreen and fear.", choices: [
                C(text: "Never seen a big one. Take me to one. I'll probably cry.", tone: .bold, reply: "HA! Crying's allowed. Barfing's allowed. Quitting isn't. Dawn. Tomorrow. Bring a towel."),
                C(text: "Fifty feet. Surfed it backwards. Eating a sandwich.", tone: .brag, reply: "What kind of sandwich? ...See, you paused. LIAR. Get out of my ocean."),
                C(text: "My brother cannonballed into the bath once. The ceiling downstairs still has a stain.", tone: .funny, reply: "A BATH TSUNAMI. With property damage! OK. You can stay."),
            ], reveals: "Up at dawn every day. Respects anyone who'll have a go, even badly. Especially badly."),
            HuzzTalk(id: "t1", hearts: 1, line: "I wiped out so hard this morning I swallowed half the bay and burped up a minnow. A LIVE one. Don't laugh.", choices: [
                C(text: "Did you name him? Tell me you named him.", tone: .funny, reply: "Kevin. He's in a jar. He's family now. He's got my eyes."),
                C(text: "Are you OK? That sounds like it hurt.", tone: .kind, reply: "I'm fine. ...Huh. Nobody ever asks. They just point and yell 'DO IT AGAIN.'"),
                C(text: "Sounds like you kind of suck at surfing.", tone: .cool, reply: "Oh, I suck? Paddle out there and say that to the ocean's face, pool boy."),
            ], reveals: "Laughs at her own wipeouts, and likes it when you laugh with her. She has a minnow called Kevin."),
            HuzzTalk(id: "t2", hearts: 2, line: "Everybody here's got a thing. Zadie's got songs. Priya's got robots. I just fall off water for fun. That's not a thing. That's a head injury.", choices: [
                C(text: "It's a thing. I can't even stand up on a boogie board. People clapped out of pity.", tone: .honest, reply: "PITY claps. Oof. OK, that's worse. Lesson, Saturday. Wear a helmet. Wear two."),
                C(text: "You're the bravest person on this beach.", tone: .kind, reply: "Shut up. ...Say it again. Louder. So Bex hears."),
                C(text: "Technically, you fall off a board, onto water.", tone: .smart, reply: "Technically, I'm about to throw you off a pier, onto water."),
            ], reveals: "Worries she's 'just' a surfer. Plain honest words mean more to her than fancy ones."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "OK. Secret. Tell anyone and I'll bury you up to your neck at low tide. I'm scared of the deep bit past the pier. Where you can't see the bottom. Me. The girl who bit a shark. Scared of water.", choices: [
                C(text: "Everyone's scared of something. Thanks for telling me.", tone: .kind, reply: "You didn't laugh. I had a whole punch ready for if you laughed. ...I'm glad it was you I told."),
                C(text: "Let's swim out there together some day. I'll go first. I'll scream the whole way.", tone: .bold, reply: "You'd go first? You swim like a dropped fridge! ...OK. Together. Screaming. Deal."),
                C(text: "Good news: the deep bit's scared of you too. You BIT a SHARK.", tone: .funny, reply: "HA. It should be. ...Thanks. I needed that to be funny."),
            ], reveals: "Her secret: she's afraid of the deep water past the pier."),
            HuzzTalk(id: "t6", hearts: 6, line: "Nana says I talk about you at breakfast. I said I talk about everybody. She said, 'Not with your mouth full of pancake and your face that colour, dear.'", choices: [
                C(text: "I talk about you at breakfast too. My brother threw a waffle at me.", tone: .honest, reply: "Good. I mean, sorry about the waffle. I mean. GOOD."),
                C(text: "Is it about my incredible swimming?", tone: .funny, reply: "It IS about your swimming. I do an impression. Everybody loves it. You drown beautifully."),
                C(text: "Whatever. People talk.", tone: .cool, reply: "Right. Yeah. Whatever. Forget I said anything, dork."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "I found this at dawn. Sea glass. Green. It took the ocean about fifty years to make it this smooth. I want you to have it. That's all. Don't make it weird or I'm taking it back.", choices: [
                C(text: "I'll keep it for ever. Thank you, Marina.", tone: .kind, reply: "For ever's a long time. ...Good. Lose it and I'll end you."),
                C(text: "Fifty years! I got you a smoothie, and it was mostly ice.", tone: .funny, reply: "It was a GREAT smoothie. ...I like you a lot, you idiot. There. Said it. Race you to the pier. Loser's a rotten egg."),
                C(text: "I'm not making it weird. I really like you.", tone: .honest, reply: "...Yeah. Me too. A lot. OK, now it's weird. Good weird. Stop smiling, you look like a dolphin."),
            ], reveals: "She gave you a piece of green sea glass. Lose it and she'll end you."),
        ]
        return HuzzVoice(
            hello: "NEW KID! I'm Marina. See that board with the bite out of it? Shark. I bit it back. We're even.",
            greet: [
                .stranger: ["Oh, you came back. Brave. Dumb. I respect both."],
                .acquaintance: ["Hey, town kid. The water's perfect. It's always perfect. Stop arguing with me, you haven't said anything yet."],
                .friend: ["{name}! Good. I need somebody to lose a race. You've got the legs for it."],
                .close: ["There you are. I saved you the good spot by the fire. I had to wrestle Bex for it. I won. She bit me."],
                .crush: ["Oh. Hi. I wasn't looking up the road for you. I was looking at a... bird. A road bird. Shut up."],
                .steady: ["There's my favourite person on dry land.", "You're late. I only mind a little. Come here. No, I'm going to punch your arm first. OK, now come here."],
                .home: ["MORNING! I've been up three hours. I ran to the bay and back. I told it you say hi. It said 'who?'", "Your house is very far from the ocean. I've started digging. Don't look in the yard."],
            ],
            chatter: ["Tide's going out. Best shells are right after. Also best dead crabs, if you're into that. Bex is into that.", "Nana says I can't surf in a thunderstorm. Nana also wrestled a marine. She doesn't get to talk about safety.",
                      "I beat Bex to the pier this morning. She says she tripped. She didn't trip. I tripped her. Still counts.", "You should see this place at six a.m. Just me and the pelicans. One of them stole my breakfast burrito. We've got beef now. Bird beef."],
            react: [.love: "YES. THAT. Exactly that. Up top.", .like: "Ha. Yeah, OK. I like that.", .meh: "Sure. I guess. My grandpa would've said that, and he's a ghost.", .dislike: "Wow. No. Try that on somebody who can't swim away from you."],
            same: "NO WAY. Me too! OK, we're going to get along. Up top. Too slow.",
            noted: ["Really? Huh. I'd have guessed different. You've got a different-guess kind of face.", "OK. Filing that away. In my brain. There's room."],
            recall: ["I keep thinking about how {fact}. It suits you. Like a weird hat.", "Nana asked about you, so I told her {fact}. Was that a secret? Too late. She's told the mailman."],
            gift: [.love: ["SHUT UP. {gift}? How did you know? I'm keeping this for ever. Kevin, LOOK.", "{gift}! This is the best thing anybody's given me since the board. And I had to bite a shark for the board."],
                   .like: ["{gift}! Nice. Thanks, {name}. Up top."], .meh: ["Oh. {gift}. Thanks. No, really. I'll... put it with my other things."], .dislike: ["{gift}. Huh. Did you mean to give this to Wren? Or a grandma? Or a bin?"]],
            again: "Another one! I'm starting a collection. That's not a complaint. It's a little bit a complaint.",
            frames: ["Nana just looked me dead in the eye and said: \u{201C}{example}\u{201D} Then she walked off. What was THAT about?",
                     "It's on the back of my cereal box, I swear: \u{201C}{example}\u{201D} I've read it nine times. I've got a headache.",
                     "Zadie's new song has this line: \u{201C}{example}\u{201D} She sang it right at my face."],
            ask: "Nana called me '{word}' this morning and I said 'thank you' and now I don't know if I should've punched her. What does it mean?",
            got: ["YES. That. You actually LISTEN. Do you know how rare that is? Kevin doesn't even listen.", "Right?! That's what I thought. OK, you've got a brain in there. Up top."],
            miss: ["...What? No. {why} Were you even listening? I'm going surfing. Alone.", "Nope. {why} Wow. I'm going to go and talk to Kevin. He's a fish, and he'd have got that."],
            dateYes: "YES. I thought you'd never ask. I was about to ask you, and I ask badly. I just yell.",
            dateGood: "That was the BEST. Same time tomorrow? I'm not joking. I'll come to your house. I know where it is. Nana has a chart.",
            dateOK: "That was fun. You're all right, {name}. For a pool boy.",
            dateBad: "Well. That was a thing we did. In a place. With our one afternoon.",
            missed: "{days} DAYS! I thought a shark got you. I was going to go and bite it. Don't DO that.",
            rival: "{brother} was out here earlier. He's faster than you in the sand. I timed it. I've got a stopwatch and no mercy.",
            praise: "Nana says you did all your practice today. Look at you, big brain. Now you get to play. Race you. GO. I already started.",
            yes: "You're asking me? With a BRACELET? ...Yes. Obviously yes, you beautiful idiot. Put it on me before I drop it. I'm going to punch your arm now. That's how I say it back.",
            notYet: "WHOA. Slow down, town kid. You've barely seen me wipe out. Ask me again when you know me better.",
            taken: "I'm with {brother}. You know that. But I'll still race you. And beat you. Both of you. At once.",
            moved: "Leave the beach? For you? ...Yes. But we're coming back every single day, and Kevin's coming with us. He needs his own room.",
            birthday: "IT'S MY BIRTHDAY AND THE WAVES ARE FOUR FEET. This is the best day of the year. Nobody talk to me. Everybody talk to me.",
            thanks: "{name}. I looked at the {gift} about forty times today. Kevin's jealous. Thank you. M.",
            after: "Best day in ages. Let's do {place} again. Soon. I've already told Kevin. M.",
            lost: "lucky shark tooth",
            lostAsk: "{name}! I've lost my lucky shark tooth on the sand. It's the one I took off the shark. I can't surf without it. I mean I CAN. I'll just die.",
            lostThanks: "MY TOOTH! You found it! You're my lucky thing now. Don't tell the tooth. It's sensitive. It's been through a lot.",
            parent: "Hi! You're their mom and dad? They're good in the water. Mostly the shallow bit. One of them screams like a kettle. I won't say which.",
            talks: talks)
    }

    // MARK: Juniper

    private static func juniper() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "Oh, hello. Don't move. There's a ladybird on your shoe, and she's deciding about you. She's a terrible judge of character. She likes Bex.", choices: [
                C(text: "What do I do? I don't want to squash her.", tone: .kind, reply: "Just hold still. ...There. She likes you. She's peed on your shoe a little. That's how you know."),
                C(text: "How do you know it's a she?", tone: .curious, reply: "I don't! I just think it's polite to guess. I called the mailman 'ma'am' for a year. He was very nice about it."),
                C(text: "It's a bug. I'll shake it off.", tone: .cool, reply: "Oh. Please don't. ...I'll take her. Come on, Deborah. We don't need him."),
            ], reveals: "Careful with every living thing, and names all of them. Notices if you're careful too."),
            HuzzTalk(id: "t1", hearts: 1, line: "The tomatoes aren't coming up. I've sung to them, I've read to them, I've told them I'm not angry, just disappointed.", choices: [
                C(text: "What do you sing to a tomato?", tone: .curious, reply: "Sea shanties, mostly. And once, by accident, the national anthem. One of them stood up."),
                C(text: "Maybe they need more sun. Want help moving the boxes?", tone: .kind, reply: "You'd help? ...Yes, please. You take that end. Lift with your legs. Marina lifted with her face. Don't ask."),
                C(text: "I grew a pumpkin bigger than this house.", tone: .brag, reply: "Did you. And where is it now? ...That's what I thought. The tomatoes heard that, by the way."),
            ], reveals: "Grows things in the boxes by the sun room, and talks to them. Likes help more than advice."),
            HuzzTalk(id: "t2", hearts: 2, line: "Do you ever just sit somewhere, very still, and wait to see what comes along? I did it for six hours once. A crab moved into my shoe.", choices: [
                C(text: "Not really. Show me how.", tone: .curious, reply: "Sit. Shh. Breathe like a log. ...There. A heron. See? It was there the whole time. Judging us."),
                C(text: "Honestly, I'd last about a minute. Then I'd fart and ruin it.", tone: .honest, reply: "That's the most honest thing anyone's ever said to me. The heron farts too. I've heard it. We don't discuss it."),
                C(text: "Sitting's for old people.", tone: .cool, reply: "Nana sits. Nana also knows where every bird on this bay sleeps, and could bench-press you."),
            ], reveals: "Could sit and watch the bay for hours. A crab once moved into her shoe. Honesty goes a long way with her."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "Can I show you something? Under the porch. There's a cat, and she's had kittens. Four. I haven't told Nana. I haven't told anyone. I've been stealing ham.", choices: [
                C(text: "I won't tell a soul. What do they need? I can steal ham.", tone: .kind, reply: "A saucer of water, and quiet, and more ham. ...I knew I could show you. I knew it. You've got ham-stealing eyes."),
                C(text: "Which one's your favourite? What are their names?", tone: .curious, reply: "The grey one. Like your Pippy. I've called her Moss. The loud one's yours to name. He screams at walls."),
                C(text: "We should tell Nana. It's her porch. And her ham.", tone: .honest, reply: "...You're right. I know you're right. Will you come with me? She's less scary if there's two of us to throw in the bay."),
            ], reveals: "Her secret: there are four kittens under the porch, living on stolen ham. You named the loud one."),
            HuzzTalk(id: "t6", hearts: 6, line: "I planted something for you. I'm not telling you what. You'll have to keep coming back to see. That's not a trick. It's a little bit a trick.", choices: [
                C(text: "I was going to keep coming back anyway.", tone: .honest, reply: "Oh. ...Good. That's. Good. I'll water it twice. I've gone red, haven't I? Deborah's laughing at me."),
                C(text: "Is it a pumpkin? Tell me it's a giant pumpkin.", tone: .funny, reply: "It is NOT a pumpkin. You'll see. It's slow. The best things are. Except tacos. Tacos are fast and also the best."),
                C(text: "I'll water it with you, every day.", tone: .kind, reply: "Then it'll come up gold. That's how it works here. I checked. I asked a bee."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "It came up. What I planted. Forget-me-nots. I think you know why. I'm not very good at saying things with my mouth. So I grew it. It took three weeks, and a slug ate the first draft.", choices: [
                C(text: "I couldn't forget you if I tried, Juniper.", tone: .kind, reply: "...I'm going to remember you said that for a very long time. Deborah heard it too. She's a witness."),
                C(text: "You grew a whole sentence. That's better than saying it.", tone: .smart, reply: "It took three weeks. Talking would've been quicker. This was truer. And the slug has been dealt with."),
                C(text: "I like you too. A lot. Said it. No slug required.", tone: .honest, reply: "Oh! Well. ...I like you so much the tomatoes are embarrassed. One of them fell off."),
            ], reveals: "She grew you forget-me-nots. A slug ate the first draft."),
        ]
        return HuzzVoice(
            hello: "Oh! Hello. I'm Juniper. Mind the seedlings. And the snail. His name's Gary and he's going through something.",
            greet: [
                .stranger: ["Hello again. The ladybirds remember you. Deborah's still not sure."],
                .acquaintance: ["Oh, it's you. Good. I was hoping somebody'd come who doesn't shout. Marina shouted at a carrot this morning."],
                .friend: ["{name}. Come and see what's come up since yesterday. One of the radishes looks like Nana. I'm not going to eat it."],
                .close: ["I saved you the first strawberry. Don't tell Coco. She'll make me turn it into jam, and it's too young."],
                .crush: ["Oh. You're here. I had a whole thing I was going to say, and now it's gone, and I've just said 'hello' to a rake."],
                .steady: ["There you are. Everything's better with you standing in it. Not that bit. That's manure.", "I picked you something. It's only a daisy. It's a very good daisy. I interviewed several."],
                .home: ["Good morning. I've watered everything. Including the dog, a little. He stood in the way. He seemed to like it.", "Your garden's happier than it's ever been. So am I. Gary's moved in too. I hope that's all right. He's under the sink."],
            ],
            chatter: ["The bees were up early. That means sun all day. Or they're angry. It's fifty-fifty with bees.", "A sunflower turns to follow the sun all day. I think that's the most loyal thing I've ever heard. Charlie does it with ham.",
                      "Marina walked through the bean row again. The beans forgive her. I've made a list. She's on it.", "There's a heron that fishes off the rocks at five. He's never caught anything. He keeps coming. He's my hero. He's an idiot. Both."],
            react: [.love: "Oh, that's lovely. That's exactly right. I'm going to tell the tomatoes.", .like: "I like that. I like that a lot, actually.", .meh: "Mm. Maybe. Gary wouldn't have.", .dislike: "Oh. I wouldn't have. That's a slug thing to say."],
            same: "Me too. I knew there was something about you. Deborah knew first.",
            noted: ["Oh, that's interesting. I'll remember that. I've a very good memory. Ask me about any worm.", "Really? I'd like to hear more about that. Not now. I'm holding a snail."],
            recall: ["I was weeding, and I thought about how {fact}. I laughed, and pulled up a carrot by mistake.", "You told me {fact}. I've been turning it over, like compost. That's a compliment. Compost is the best thing I know."],
            gift: [.love: ["{gift}! Oh. Oh, {name}. Did you grow these? I'm putting them by my bed. Gary, look. GARY. He's looking.", "{gift}. How did you know? I'm going to look after this properly. I've already named it."],
                   .like: ["{gift}. That's so thoughtful. Thank you."], .meh: ["Oh, {gift}. Thank you. I'll find a place for it. Somewhere."], .dislike: ["Oh. {gift}. That's... kind of you to think of me. I'm going to bury it, respectfully."]],
            again: "The same again. That's all right. I like things that come back every year. Like tulips. And that rash.",
            frames: ["The seed packet says, and I'm reading it exactly: \u{201C}{example}\u{201D} I don't think it's about seeds.",
                     "Gary and I heard Nana say this through the window: \u{201C}{example}\u{201D} Gary's been quiet ever since.",
                     "I found a note in the compost. It says: \u{201C}{example}\u{201D} Who composts a note?"],
            ask: "Nana said the garden looks '{word}' this year. I smiled, but she might have been insulting my beans. Do you know what it means?",
            got: ["Yes. That's it exactly. You listen like a plant. That's the highest thing I can say.", "Oh, good. You understood. Deborah said you would. I owe her an aphid."],
            miss: ["Oh. No. {why} That's all right. I just need to go and stand with the beans for a while.", "Mm. No. {why} I think Gary and I will finish this conversation on our own."],
            dateYes: "With you? I'd like that. Let me wash the soil off my hands. And my elbows. And, somehow, my neck.",
            dateGood: "That was a perfect afternoon. I'm going to press a flower from today in a book. And possibly that sandwich.",
            dateOK: "That was nice. Thank you for asking me.",
            dateBad: "It's all right. Not every seed comes up. Some of them a bird eats and poops out in another county.",
            missed: "It's been {days} days. The beans noticed. So did I. Gary cried. Snails cry out of their whole body.",
            rival: "{brother} came by and watered my tomatoes. That was sweet of him. He also sat on one. Less sweet.",
            praise: "You've done all your practice. You look lighter. It suits you. Like a plant that's just been repotted.",
            yes: "A bracelet? For me? ...Yes. Yes. I've been hoping you'd ask since the kittens. I'm going to hug you now. I smell of compost. That's just what's happening.",
            notYet: "Oh. That's so kind. But things need time to grow. You can't yell at a bean. I've tried. Ask me later?",
            taken: "I'm with {brother}. But I'm glad you and I are friends. Truly. You can still steal ham with me.",
            moved: "A garden of our own? On Avalon? ...Yes. I'm bringing the forget-me-nots. And Gary. And Deborah. And about nine hundred worms.",
            birthday: "It's my birthday. The apple tree flowered this morning. I think it knew. I hugged it. I got a splinter somewhere I'd rather not say.",
            thanks: "Dear {name}. The {gift} is by my window, where the sun finds it first. Gary approves. Thank you. Juniper.",
            after: "Dear {name}. I pressed a flower from {place}. It's in the big dictionary, under H, for happy. Next to a flat spider. Sorry. Juniper.",
            lost: "trowel with the red handle",
            lostAsk: "{name}, have you seen my trowel? The red-handled one. I took it to the beach to dig for clams, and a seagull looked at me funny, and I ran.",
            lostThanks: "My trowel! Oh, thank you. It was my grandpa's. He dug his way out of a wedding with it. Long story.",
            parent: "Hello. You must be very proud of them. They're gentle with the seedlings. One of them apologised to a worm. That tells you a lot.",
            talks: talks)
    }

    // MARK: Zadie

    private static func zadie() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "STOP. Don't move. I need a word that rhymes with 'orange'. It is an EMERGENCY. People could DIE. Musically.", choices: [
                C(text: "Door hinge.", tone: .funny, reply: "DOOR HINGE. Oh, you're good. You're in the song now. You don't get a say. You're verse two."),
                C(text: "Nothing rhymes with orange. That's the whole problem with it.", tone: .honest, reply: "FINALLY. Somebody who'll tell me the truth. Everyone else here just claps. I'll use 'yellow'. Yellow can't hurt me."),
                C(text: "I don't do rhymes.", tone: .cool, reply: "Everybody does rhymes. You just said 'do' and 'you' in your head. Got you. That's a hit single."),
            ], reveals: "Always writing a song. Will put you in it, like it or not."),
            HuzzTalk(id: "t1", hearts: 1, line: "I wrote a song about Nana's lemonade. It has eleven verses and a flute solo. I don't own a flute. I do it with my mouth. Nobody will listen to the end.", choices: [
                C(text: "I've got time. Play all eleven. Do the mouth flute.", tone: .bold, reply: "ALL eleven? You MEAN it? Sit. SIT. Verse one. Hold my juice."),
                C(text: "Eleven might be a lot. Play me the best three.", tone: .honest, reply: "...That's actually good advice. Ugh. I hate it. Fine. Four, seven and nine. Seven's the one where I cry."),
                C(text: "Is one of them just the word 'lemon'?", tone: .funny, reply: "Verse six. Forty-one times. How did you KNOW? It's the best one. It's a journey."),
            ], reveals: "Wants someone who'll listen to the whole song, and tell her the truth about it."),
            HuzzTalk(id: "t2", hearts: 2, line: "Everybody thinks I'm loud because I like it. Sometimes I'm loud so nobody notices I'm nervous. Like right now. I've said this at a normal volume and I HATE it.", choices: [
                C(text: "I do that too. With jokes. And once with a fart.", tone: .honest, reply: "A STRATEGIC FART. You DO get it. OK. We see each other. That's the deal now. No take-backs."),
                C(text: "What are you nervous about?", tone: .curious, reply: "Playing for real people. Not Nana. People who could boo. Nana only boos a little."),
                C(text: "You? Nervous? No way.", tone: .cool, reply: "See, that's what everybody says. Never mind. LA LA LA. I'm fine. I'm LOUD and FINE."),
            ], reveals: "Loud when she's nervous. She's afraid of playing for a real audience."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "Nobody's seen this. It's my notebook. The REAL songs, not the lemonade ones. Read one. Just one. Don't look at me while you do. I'm going to stand over here and sweat.", choices: [
                C(text: "This one's really good, Zadie. This line here.", tone: .honest, reply: "That line? That's my FAVOURITE line. ...You actually read it. People just say 'nice' and hand it back like a hot potato."),
                C(text: "Thank you for trusting me with this.", tone: .kind, reply: "Don't be nice about it! I'll cry, and then I'll have to write a song about crying, and it'll be MY BEST WORK, and I'll owe you."),
                C(text: "Is this one about Bex? It's about Bex, isn't it.", tone: .funny, reply: "It's about a SEAGULL. ...It's a little bit about Bex. The seagull steals a sandwich and has no regrets."),
            ], reveals: "Her secret: a notebook of real songs. You've read one. One's about a seagull who is Bex."),
            HuzzTalk(id: "t6", hearts: 6, line: "There's a talent night at the bandstand. If the town ever builds the bandstand. I want to play. I keep writing my name on the sheet and then eating the sheet.", choices: [
                C(text: "Sign up. I'll be in the front row. Stop eating the sheet.", tone: .bold, reply: "The FRONT row? Where I can see your FACE? ...OK. OK. Front row. Don't laugh. Don't blink. Blink normally."),
                C(text: "Play for just me first. Practice audience.", tone: .kind, reply: "Just you. ...That I could do. I think that I could do. You'll have to clap like forty people."),
                C(text: "What's the worst that could happen?", tone: .curious, reply: "I forget the words, my pants fall down and a pelican heckles me. ...Which would be a GREAT song."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "I wrote one about you. It doesn't rhyme. That's how I know it's true. Also nothing rhymes with your name, I checked for a week. Do you want to hear it? You can say no. Don't say no.", choices: [
                C(text: "I want to hear it more than anything.", tone: .honest, reply: "OK. Here goes. ...'He listened to all eleven verses.' That's the first line. That's the whole reason. I'm going to throw up. In a good way."),
                C(text: "Does it have a verse that's just my name, forty-one times?", tone: .funny, reply: "Verse six. OBVIOUSLY. It's the best one. I cry at number thirty."),
                C(text: "Only if I can hold the notebook for you.", tone: .kind, reply: "You'd hold it? My hands are shaking like a wet dog, so. Yes. Please."),
            ], reveals: "She wrote a song about you. It doesn't rhyme. Verse six is your name forty-one times."),
        ]
        return HuzzVoice(
            hello: "A NEW FACE! I'm Zadie. I'll need your name, your star sign and something that rhymes with you. Take your time. You've got four seconds.",
            greet: [
                .stranger: ["You again! I haven't got your rhyme yet. I've got 'shoe'. It's not good. I know it's not good."],
                .acquaintance: ["Hey, hey. Want to hear eight bars of something? Too late, I'm already doing it."],
                .friend: ["{name}! I wrote a bridge and it's a disaster. It's a bridge to nowhere. People will fall off it. Come and tell me."],
                .close: ["There's my front row. Sit. I've warmed up. I've done the mouth flute."],
                .crush: ["Oh no. You're here, and I've forgotten every chord I know, and one I didn't."],
                .steady: ["HERE HE COMES. Cue the strings. I don't have strings. I'll hum the strings.", "I was just humming you. That's a thing I do now. It's disgusting. I love it."],
                .home: ["GOOD MORNING! Your kitchen has amazing echo. I've tested it. Since five. Your brother came over to complain. I sang at him.", "I wrote the dog a theme song. He hates it. He left the room. He came back with the cat, for backup."],
            ],
            chatter: ["The waves are in four-four time today. Yesterday was a waltz. Tuesday was jazz. Nobody enjoyed Tuesday.", "Bex put a rubber duck in my ukulele. It sounds better. Don't tell her. I'll never hear the end of it.",
                      "Nana says no drums before nine. The pots and pans are a grey area. Her head was a mistake. I've apologised.", "I'm writing a song for every girl in this house. Wren's is very quiet. Marina's is just yelling. Bex's has been banned."],
            react: [.love: "OH. That's going in a song. That's going in ALL the songs.", .like: "Ha! Yes. I like that. That's a B-flat kind of thing to say.", .meh: "Mm. It doesn't quite scan.", .dislike: "YIKES. Wrong note. That was a kazoo at a funeral."],
            same: "SHUT UP. Same. We're a duet. I call melody.",
            noted: ["Interesting. That's a verse, that is.", "Noted. Literally. I wrote it down. On my arm. In pen."],
            recall: ["I'm writing a verse about how {fact}. It's going well. It's got a key change.", "Remember you told me {fact}? I told Coco. She said 'aww'. I said I KNOW. We screamed a bit."],
            gift: [.love: ["{gift}?! Do you know how long I've wanted this? I'm writing you a thank-you song. Three verses, minimum. And a mouth flute solo.", "{gift}! You GET me. Nobody gets me. Nana got me a sweater with a duck on it."],
                   .like: ["{gift}! That's great. Thanks, {name}."], .meh: ["Oh! {gift}. Cool. Thanks. It's... an object."], .dislike: ["{gift}. Hm. Is this a hint? It feels like a hint. I don't like the hint."]],
            again: "An ENCORE! The same again. I respect a callback.",
            frames: ["New lyric. Tell me if it works: \u{201C}{example}\u{201D} I'm going to sing it at Nana.",
                     "Wren said this to me, with her whole face: \u{201C}{example}\u{201D} I think it was about my drumming.",
                     "I heard it on the radio between two songs: \u{201C}{example}\u{201D} It's been in my head for an HOUR."],
            ask: "I need a word for the second verse, and Wren says '{word}'. She wouldn't say what it means. She just looked at me. What does it mean?",
            got: ["YES! You GET it! You're a co-writer now. Two per cent. Of nothing. But still.", "EXACTLY. Oh, thank goodness, somebody with ears. That's going in verse two."],
            miss: ["...No. NO. {why} Wrong note! That was a kazoo at a funeral. I need to go and lie down on the drums.", "Oh, YIKES. {why} I can't even look at you. I'm going to go and sing to a crab."],
            dateYes: "YES! Wait, let me get my ukulele. No. Yes. I'm bringing it. Don't try to stop me. Nana tried once.",
            dateGood: "That was a whole ALBUM. Start to finish. No skips. I'd buy the T-shirt.",
            dateOK: "That was fun! A solid B-side.",
            dateBad: "Well. Not every gig goes great. I once played to a dog, and he left.",
            missed: "{days} days without an audience. I played to a crab. He left. Sideways. It was the meanest way he could've left.",
            rival: "{brother} sat through nine verses yesterday. NINE. Just so you know where the record stands. He cried at seven.",
            praise: "You finished your practice? Then you've earned a concert. Sit. No, closer. No, too close. There.",
            yes: "Is that a BRACELET? Are you ASKING? YES. Hold on. I need a second. I'm going to be so loud about this. NANA. NANA! HE ASKED! ...OK. I'm back. Yes.",
            notYet: "Whoa, whoa. We're only on the first verse. You can't skip to the big finish. Ask me at the chorus.",
            taken: "I'm with {brother}. You get the friend songs. They're good ones! Less mouth flute.",
            moved: "Move in? With my DRUMS? Does your house know what it's agreeing to? Do your NEIGHBOURS? ...Yes. A thousand times, with a key change.",
            birthday: "IT'S MY BIRTHDAY! I've written myself a song. It's eleven verses. You're in four. Everyone else is in one, as a group.",
            thanks: "{name}! The {gift}! I've played nothing else all night. Nana's asked me to stop. Then she begged. I won't. Z",
            after: "I wrote four lines about {place} already. You're in two of them. A pelican's in the other two. Z",
            lost: "lucky guitar pick",
            lostAsk: "{name}! DISASTER. My lucky pick's gone. The green one. I threw my arms out on the beach for a big finish, and it just... left.",
            lostThanks: "MY PICK. You HERO. You absolute LEGEND. This is going in the song. This IS the song.",
            parent: "HELLO, PARENTS! Your sons have excellent taste in music. Mine. One of them asked for an encore. I think. He might have said 'no more'.",
            talks: talks)
    }

    // MARK: Priya

    private static func priya() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "Hold this. Not like that. Like that. Good. Don't point it at your face. What do you think it is?", choices: [
                C(text: "No idea. What does it do?", tone: .curious, reply: "Nothing, yet! That's the right question, though. It's going to fold laundry. So far it's folded a sock and Nana's cat. The cat's fine."),
                C(text: "A robot arm? That's a servo, isn't it?", tone: .smart, reply: "...You know what a servo is. OK. You can hold things for me any time. You've just been promoted over Bex. Bex ate a battery."),
                C(text: "Easy. I could build that in a day.", tone: .brag, reply: "Great. Here's a screwdriver. I'll wait. ...That's the wrong end. That's the wrong end of everything."),
            ], reveals: "Always building. Likes a good question better than a confident answer."),
            HuzzTalk(id: "t1", hearts: 1, line: "I ran the numbers. Bex has moved my screwdriver forty-one times this month. Twice into the freezer. Once into a pie. I need a trap.", choices: [
                C(text: "What kind of trap? I'm in.", tone: .curious, reply: "A bell on a string. Simple. Classic. You hold the string. If it rings, we tackle her. I've calculated the angles."),
                C(text: "Put glitter in the toolbox. She'll wear the evidence for a month.", tone: .funny, reply: "Glitter. That's diabolical. That's a war crime. I love it. I'm writing that down."),
                C(text: "Maybe just ask her to stop?", tone: .honest, reply: "...I hadn't thought of that. That's embarrassingly sensible. She'll say no. But I'll have it in writing."),
            ], reveals: "Counts everything. Has a long-running war with Bex over a screwdriver."),
            HuzzTalk(id: "t2", hearts: 2, line: "People think I like machines more than people. Machines just say what's wrong with them. People make you guess. Nana said 'I'm FINE' on Tuesday and it meant nine different things.", choices: [
                C(text: "What's wrong with me? I'll say it straight.", tone: .honest, reply: "Ha! Nothing, as far as I can measure. And I've been measuring. Your left sock's inside out. That's it."),
                C(text: "I'll always tell you. No guessing. Deal?", tone: .kind, reply: "Deal. That's the most useful thing anybody's ever offered me. I'd shake your hand, but mine's glued to this."),
                C(text: "So what's wrong with the robot?", tone: .curious, reply: "Its elbow. See? You asked, and it told me. With smoke. Why can't everyone be like that?"),
            ], reveals: "Finds people confusing. Loves it when you just say what you mean."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "I entered the county science fair last year. I came last. Not second. LAST. Behind a potato with a wire in it. I've never told anybody here. I told them I didn't enter.", choices: [
                C(text: "Last place means you finished something. Show me what it was.", tone: .kind, reply: "It was a clock that ran backwards. On purpose. It also caught fire. Less on purpose. ...You'd really like to see it?"),
                C(text: "What went wrong? Maybe we can fix it.", tone: .curious, reply: "The judges didn't get it. Or it was bad. Or it was the fire. I'd like to find out which. With you. And an extinguisher."),
                C(text: "Edison failed a thousand times before the light bulb.", tone: .smart, reply: "A thousand and one, counting mine. And he never lost to a potato. ...Thank you. That helps more than it should."),
            ], reveals: "Her secret: she came last in the science fair, behind a potato, and told nobody."),
            HuzzTalk(id: "t6", hearts: 6, line: "I've been collecting data. I'm happier on days you come by. It's a strong effect. I checked for other causes. I made the robot check too. It wrote 'OBVIOUSLY' and fell over.", choices: [
                C(text: "What were the other causes?", tone: .curious, reply: "Pancakes, sunshine and whether Bex was out. It's you. It's definitely you. Pancakes came a close second. Don't get cocky."),
                C(text: "Same here. I didn't make a graph, though.", tone: .honest, reply: "I made a graph. Do you want to see the graph? It goes up. There's a dip where you had that haircut."),
                C(text: "That's the nicest science anyone's done about me.", tone: .funny, reply: "It's peer-reviewed. Nana looked at it and said, 'Well, duh.'"),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "I built you something. It's a box. When you open it, it plays the noise the bay makes at night. So you can hear here from there. I'm not good at... this. So I built it. It took nineteen tries. Try twelve bit me.", choices: [
                C(text: "How does it work? Show me everything.", tone: .curious, reply: "You want to know how it WORKS. Of course you do. That's why it's you. Don't touch the red wire. That's where try twelve lives."),
                C(text: "It's the best thing anybody's ever made me.", tone: .kind, reply: "It took nineteen tries. Don't tell anyone it took nineteen tries. Tell them four. Four's a cool number."),
                C(text: "I like you too, Priya. That's what the box says, right?", tone: .honest, reply: "...Yes. That's what the box says. You read the manual. Nobody reads the manual. Good."),
            ], reveals: "She built you a box that plays the sound of the bay at night. Don't touch the red wire."),
        ]
        return HuzzVoice(
            hello: "Hello. Priya. Don't touch the table. Everything on it is exactly where I want it, even the mess. Especially the mess. The mess is load-bearing.",
            greet: [
                .stranger: ["You're back. Good. I need somebody to hold a thing. It might spark. It'll definitely spark."],
                .acquaintance: ["Oh, it's you. Can you count to three slowly? I'm testing a timer. If you smell burning, count faster."],
                .friend: ["{name}. Perfect timing. Actually four minutes late, but perfect. I've adjusted for it. I've adjusted for you."],
                .close: ["I saved a job for you. It's the fun one. You get to wear the goggles."],
                .crush: ["Hi. I've dropped my screwdriver three times since you walked up. That's new. I'd like it to stop. I wouldn't."],
                .steady: ["My favourite variable.", "There you are. I was eighty per cent sure you'd come by. I'm very glad about the eighty. The other twenty was me being dramatic."],
                .home: ["Morning. I've fixed your toaster. It wasn't broken. It's better now. It's also faster. Stand back when it pops. Further.", "Your house has eleven squeaky floorboards. I've labelled them. Your brother stepped on number six and screamed. Unrelated."],
            ],
            chatter: ["If you drop toast, it lands butter-down sixty-two per cent of the time. I've been dropping a lot of toast. Coco's stopped speaking to me.", "The robot can fold one sock. One. I've never been prouder. Then it punched a lamp.",
                      "Luna says the stars are poetry. They're hydrogen. Both can be true, I suppose. She also licked a rock. That can't be true and yet it is.", "I've calculated how many grains of sand are on this beach. Roughly. Don't ask Marina. She says 'lots' and then eats some to check."],
            react: [.love: "Yes. Correct. That's exactly it. Ten out of ten.", .like: "That's good. I like how you think.", .meh: "Inconclusive.", .dislike: "No. That doesn't follow at all. Even the robot's embarrassed, and it punched a lamp."],
            same: "Really? Same result here. That's a statistically pleasing coincidence. I'm going to need a minute.",
            noted: ["Interesting. I've made a note. I have a folder on you. It's not weird. It's a normal folder.", "Hm. I wouldn't have predicted that. Good. I like being wrong about you. Only you."],
            recall: ["I was soldering, and I remembered that {fact}. I laughed and burnt my thumb. Worth it.", "You said {fact}. I've added it to what I know about you. It's a long list now. There's an index."],
            gift: [.love: ["{gift}. Do you know what I can DO with this? Sit down, I'll show you. Put the goggles on. This is the best present.", "{gift}? For me? I'm going to take it apart immediately. That's the highest compliment I have."],
                   .like: ["{gift}. Useful. And thoughtful. Thank you."], .meh: ["{gift}. Thank you. I'll find an application for it. Possibly as a doorstop."], .dislike: ["{gift}. ...ACHOO. No, it's fine. It's the thought. ACHOO. The robot's fallen over."]],
            again: "A second one. Good: now I have a control and an experiment. I'm going to set fire to one.",
            frames: ["The robot printed this out, unprompted: \u{201C}{example}\u{201D} I didn't program that. I'm concerned.",
                     "It's in the manual, page nine: \u{201C}{example}\u{201D} It's a manual for a blender.",
                     "Wren said this to my robot: \u{201C}{example}\u{201D} The robot fell over."],
            ask: "Wren called my robot '{word}' and wouldn't tell me what it means. She just said, 'look it up, nerd.' Do you know?",
            got: ["Correct. Verified. You're a reliable source. I'm adding that to your folder.", "Yes. Exactly that. Good. I like it when you're right. It's efficient."],
            miss: ["No. Incorrect. {why} I'm going to need to recalibrate what I think of you. Give me a day.", "That doesn't follow at all. {why} The robot's embarrassed for you. It punched a lamp, and IT'S embarrassed."],
            dateYes: "Yes. I've been meaning to suggest it. I had slides prepared. There were nine slides. One was just a picture of you and an arrow.",
            dateGood: "That was a ten. I don't give tens. I gave Nana's birthday a six. I'm giving a ten.",
            dateOK: "That was good. A solid seven point five.",
            dateBad: "Well. Not every experiment works. We learn, and go again. Preferably with less screaming.",
            missed: "{days} days. I started a tally on the workbench. It's an ugly tally. The robot drew a sad face next to it. I didn't program that.",
            rival: "{brother} helped me calibrate the robot yesterday. He has steady hands. Do you? Hold this. It's very hot.",
            praise: "All your practice, done? Good. A brain's a tool. You keep yours sharp. Mine's sharp too. And slightly on fire.",
            yes: "A bracelet. You're asking. I ran this in my head two hundred times and I STILL don't know what to do with my hands. Yes. The answer's yes. I'm going to high-five you now. That was wrong. Hug. Initiating hug.",
            notYet: "That's a significant step. I'd want more data first. At least one more graph. Ask me again?",
            taken: "I'm with {brother}. I've explained it to the robot too. It took it hard. You and I are still lab partners.",
            moved: "Move in? I'll need a corner for the workbench, and the robot comes too. It's house-trained. Mostly. ...Yes. I'd like that very much.",
            birthday: "It's my birthday. It's also Pi Day. I've always thought that was the universe showing off. Nana made a pie. I measured it. It's a good pie.",
            thanks: "{name}. Re: the {gift}. Thank you. I've already used it for three things it wasn't made for. One worked. P.",
            after: "{name}. I've reviewed {place}. Findings: I'd like to do it again. Margin of error: none. P.",
            lost: "tiny screwdriver",
            lostAsk: "{name}. Problem. My smallest screwdriver's somewhere on the beach. It wasn't Bex this time. I checked. I interrogated her. It was me.",
            lostThanks: "You found it. In all that sand. Do you know the odds of that? I do. I'm not telling you. You'll get a big head.",
            parent: "Hello. Your sons ask good questions. That's rarer than you'd think. One of them also asked if the robot could do his homework. It can. I said no.",
            talks: talks)
    }

    // MARK: Coco

    private static func coco() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "You're too thin. Sit. SIT. Try this and tell me what's missing. Be honest. I can take it. I can't take it. Be honest anyway.", choices: [
                C(text: "It's really good. Maybe a little salt?", tone: .honest, reply: "SALT. That's it. THAT'S what it is. Oh, I like you. Marina said 'more crunch'. It's soup."),
                C(text: "Nothing's missing. It's the best thing I've eaten all week.", tone: .kind, reply: "Aw. You're sweet. You're wrong, something's missing, but you're sweet. Have another bowl. That wasn't a question."),
                C(text: "It needs to be a pizza.", tone: .funny, reply: "HA! Everything needs to be a pizza. Sit down, I'll make you one. Sit DOWN."),
            ], reveals: "Feeds everyone, by force if she has to. Wants an honest opinion more than a compliment."),
            HuzzTalk(id: "t1", hearts: 1, line: "I made forty cookies for eight girls, and there are six left, and nobody's hungry at dinner. Somebody's LYING. I think it's Bex. It might be Nana. Nana's got crumbs in her curlers.", choices: [
                C(text: "It was me. I had two on the way in. Sorry.", tone: .honest, reply: "You CONFESSED? Nobody ever confesses! Bex once blamed a ghost. Here, have a third. For honesty."),
                C(text: "Let's set a trap. Flour on the floor. Footprints.", tone: .funny, reply: "A FLOUR TRAP! In MY kitchen? ...Do it. Do it by the back door. If it's Nana, I'm going to act so surprised."),
                C(text: "Want me to help you make another batch?", tone: .kind, reply: "You'd help? Wash your hands. BOTH sides. Apron's on the hook. You're hired. You're not paid."),
            ], reveals: "Counts her cookies. Has a soft spot for anyone who owns up."),
            HuzzTalk(id: "t2", hearts: 2, line: "Everyone comes to me when they're sad. I feed them, and they feel better, and they burp, and they leave. Nobody asks who feeds the cook.", choices: [
                C(text: "Who does? What's your favourite thing to eat?", tone: .curious, reply: "Toast. Just toast, with too much butter. So much it's a problem. Nobody ever makes it for me."),
                C(text: "I'll make you something. It'll be terrible. But it'll be for you.", tone: .funny, reply: "Terrible, and for me? That's the nicest menu I've ever heard. Is it on fire? Is it meant to be?"),
                C(text: "Sit down. I'll get you some lemonade.", tone: .kind, reply: "Me? SIT? ...All right. Just for a minute. Oh, that's nice. Is this what chairs are like?"),
            ], reveals: "Looks after everyone and never gets looked after. Her favourite food is toast with far too much butter."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "Don't laugh. I want to open a place of my own one day. Six tables. I've drawn the menu. I've never shown anyone, because what if it's silly? Bex would call it 'Coco's Barf Shack.'", choices: [
                C(text: "It's not silly. Show me the menu.", tone: .kind, reply: "Here. That's the soup. That's the bread. ...You're really LOOKING at it. Nobody looks at things properly."),
                C(text: "What's it called? Can I have the first table?", tone: .curious, reply: "'Coco's.' I know. And yes. Table one's yours. For ever. By the window. Bex gets the one by the toilets."),
                C(text: "I'd eat there every day. I'd be enormous. They'd roll me in.", tone: .funny, reply: "You'd be MAGNIFICENT! I'd name a sandwich after you. And widen the door."),
            ], reveals: "Her secret: she's going to open a restaurant with six tables. Table one's yours."),
            HuzzTalk(id: "t6", hearts: 6, line: "I've been making your favourite a lot lately. Marina noticed. She said, 'Coco, it's the third time this week.' I said it was a coincidence. I said it with my mouth full of your favourite.", choices: [
                C(text: "It wasn't a coincidence, was it?", tone: .curious, reply: "Not even slightly. Don't look at me like that. I've got flour on my nose, and I'll get it on yours."),
                C(text: "I walk all the way out here mostly for you. And a bit for the food.", tone: .honest, reply: "A BIT for the food? ...MOSTLY for me. I heard that. I'm keeping it. I'm putting it in a jar."),
                C(text: "Make it a fourth time. I'll do the dishes.", tone: .kind, reply: "The DISHES?! Nana, did you hear that? He's a keeper. Nana's fanning herself."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "I made you something, and it isn't food. Calm down. It's a recipe card. It says 'Table One', and under that it's got your name. So it's official. Wherever I end up cooking, there's a place for you.", choices: [
                C(text: "Then wherever you end up, I'll be there.", tone: .kind, reply: "Oh, now LOOK. I'm crying into the batter. It'll be salty. That's your fault. You're eating it anyway."),
                C(text: "Does table one come with toast? Too much butter?", tone: .funny, reply: "You REMEMBERED the toast. ...That's it. That's when I knew. Right there. Over toast."),
                C(text: "I really like you, Coco. More than the cookies.", tone: .honest, reply: "MORE than the COOKIES. Nobody's ever said that. I like you more than the cookies too. Don't tell the cookies."),
            ], reveals: "She gave you a card that says 'Table One', with your name on."),
        ]
        return HuzzVoice(
            hello: "Hello, love! I'm Coco. Have you eaten? You haven't. I can tell. I can see your ribs through your shirt. Sit DOWN.",
            greet: [
                .stranger: ["You're back! Good. You look hungry. You always look hungry. You look like a sad breadstick."],
                .acquaintance: ["There he is. I've got something just out of the oven. Blow on it. I said BLOW on it."],
                .friend: ["{name}! Taste this. Don't ask what it is. Just taste it. ...It's liver. Too late."],
                .close: ["I kept the corner piece for you. Don't tell the others. Marina'd fight you for it. She'd win."],
                .crush: ["Oh! You're here. I've burnt the first batch. That NEVER happens. I can't think why. Stop looking at me, I'll burn the second."],
                .steady: ["There's my best customer.", "Come here. You've got to try this. I made it thinking about you, so it's probably too sweet. Shut up. Eat it."],
                .home: ["Good morning, love. Pancakes. Sit. I've fed the dog. And the cat. And your brother. He came by in his pyjamas. I didn't ask.", "Your kitchen's lovely. I've rearranged it. All of it. You'll thank me. The forks are in the oven now. Don't ask."],
            ],
            chatter: ["Cinnamon. Whatever the question is. Cinnamon. Even 'what's that smell.' Especially that.", "Marina eats standing up. STANDING UP. Like a horse. I've stopped looking.",
                      "Nana taught me pastry. I taught Nana hot sauce. She's never been the same. She saw through time for an hour.", "A kitchen's the only room that matters. The rest of a house is just where you wait for dinner, and where you go after to lie down and groan."],
            react: [.love: "Oh, I LOVE that. Come here. You're getting seconds.", .like: "Ha! That's good. I like that.", .meh: "Mm. Needs something. Salt. Or a point.", .dislike: "Oh, no, love. No. That's a raw chicken of a thing to say."],
            same: "ME TOO! Oh, we're going to get on like butter and toast. Too much butter.",
            noted: ["Is that right? I'll remember that. I remember everything anybody's ever eaten.", "Well! You learn something every day. Usually it's that Bex has been in the fridge."],
            recall: ["I was kneading, and I thought about how {fact}. I laughed so hard I punched the dough. It was good for it.", "You told me {fact}. I told Nana. We both think that's lovely. She wants you to know she's 'watching you', though."],
            gift: [.love: ["{gift}! Oh, you DARLING. Look at this. EVERYONE, look what he brought me! Bex, get out of the fridge and LOOK.", "{gift}? For me? Nobody brings the cook anything. I'm going to cry in the soup. It needed salt anyway."],
                   .like: ["{gift}! How lovely. Thank you, love."], .meh: ["Oh, {gift}. That's kind. Thank you. I'll put it... yes. There."], .dislike: ["{gift}. Oh. It's... it's LOOKING at me. Take it away. No, I'll scream. I'm screaming."]],
            again: "Another! You spoil me. Keep going. I'll tell you when to stop. I won't.",
            frames: ["My cookbook says, right under the gravy: \u{201C}{example}\u{201D} What's that got to do with gravy?",
                     "Nana said it over breakfast, with her mouth full: \u{201C}{example}\u{201D} Then she pointed her fork at me.",
                     "It was in my fortune cookie: \u{201C}{example}\u{201D} I made the cookie. I didn't write that."],
            ask: "My cookbook says to stir until it's '{word}'. What on EARTH does that mean? I've been stirring for an hour. My arm's the size of Nana's.",
            got: ["YES, love! That's it! Oh, you're clever. Sit down. You're getting the corner piece.", "That's exactly what I thought! Come here. Have a warm one. You've earned it with your BRAIN."],
            miss: ["Oh, no, love. No. {why} I've gone right off. I need to go and stir something. Hard.", "No, no, no. {why} That's a raw chicken of an answer. Out of my kitchen till tomorrow."],
            dateYes: "YES! Let me take my apron off. No, I'll keep it on. No. Off. Come on. I've packed snacks. I packed them yesterday. Just in case.",
            dateGood: "That was perfect. Like a recipe that works first time. That never happens. I'm suspicious. I'm delighted.",
            dateOK: "That was lovely. Thank you, love.",
            dateBad: "Never mind. Even a good cook burns the toast now and then. And once, the curtains.",
            missed: "{days} DAYS! I've been making too much food. It's your fault. Bex has eaten for two. Sit and help.",
            rival: "{brother} had three helpings yesterday and did the washing up. Then he burped the first line of a song. Just so you know what you're up against.",
            praise: "All your practice done? Good boy. That's worth a warm one, straight off the tray. Blow on it. BLOW on it.",
            yes: "A bracelet? Oh. OH! Yes. YES. NANA! HE ASKED! Come here, you. Mind the flour. I don't care about the flour. You're covered in flour now. That's how you know.",
            notYet: "Oh, love. You're sweet. But a good thing can't be rushed. You open the oven early, it all falls down. Ask me again when it's risen.",
            taken: "I'm with {brother}, love. But you're still getting fed. That doesn't change. That NEVER changes. Sit.",
            moved: "A kitchen of my own? With you in it? ...I've already packed the good pan. And the bad pan. I've packed all the pans. Nana's got none.",
            birthday: "It's my birthday! I made my own cake. Nobody else does it right. Marina tried once. We don't speak of the Marina cake.",
            thanks: "{name}, love. The {gift} is on the shelf over the stove, where I can see it. I've told it about you. Thank you. Coco x",
            after: "I've not stopped smiling since {place}. I've made a pie about it. Come and get it before Bex does. Coco x",
            lost: "wooden spoon",
            lostAsk: "{name}! My good wooden spoon's gone. I took it down to the beach to chase Bex with, and I must have dropped it. I've been stirring with a ruler.",
            lostThanks: "MY SPOON! Oh, you angel. Sit down. You're getting the first bowl. Bex, YOU'RE getting the spoon. Run.",
            parent: "Oh, you're their mother and father! Sit down, you must be starving. They're lovely boys. They wash up. One of them licked the bowl with his whole face. I respect it.",
            talks: talks)
    }

    // MARK: Wren

    private static func wren() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "...Oh. Hello. I'm at a good bit. Somebody's about to be pushed down a well. Was there something?", choices: [
                C(text: "Sorry. Who's getting pushed down the well?", tone: .curious, reply: "An uncle. He has it coming. ...You actually want to know? Hm. Most people just say 'reading, huh' and stand there breathing."),
                C(text: "I'll come back when you've finished the chapter.", tone: .kind, reply: "...That's the politest thing anyone's done all week. Four more pages. Stay if you like. Breathe quietly."),
                C(text: "I've read loads of books. Probably more than you.", tone: .brag, reply: "I doubt that. But good for you. Name one. ...No, the title. That's a cereal."),
            ], reveals: "Don't interrupt a good bit. She notices if you wait."),
            HuzzTalk(id: "t1", hearts: 1, line: "I come out here because nobody shouts on a pier. It's too far to walk just to shout. Marina did it once. She was hoarse by the time she got here. I've never been happier.", choices: [
                C(text: "I walked all this way and I'm not shouting. Do I get points?", tone: .funny, reply: "...One point. Don't spend it all at once. You've already spent it, haven't you. On that face."),
                C(text: "It IS quiet. I can hear the water under the boards.", tone: .honest, reply: "You noticed that. Most people talk straight over it. Bex burped over it. On purpose. In my ear."),
                C(text: "What's the best thing you've read out here?", tone: .curious, reply: "A book about a girl who talks to the tide. I read it twice in one day and forgot to eat. Coco had to be restrained."),
            ], reveals: "Reads at the end of the pier because it's quiet. Likes people who can be quiet too."),
            HuzzTalk(id: "t2", hearts: 2, line: "People think I'm unfriendly. I'm not. I just can't think of what to say until about an hour afterwards. I thought of a brilliant thing to say to Bex. It was last March.", choices: [
                C(text: "What did you think of, an hour after we first met?", tone: .curious, reply: "'I should have asked his name.' And, 'Was there something on his chin?' There was. It's gone now."),
                C(text: "Take the hour. I'm not in a hurry.", tone: .kind, reply: "...Nobody's ever said that. Everyone wants the answer right now. Marina once shook me."),
                C(text: "You could write it down and hand it to me later.", tone: .smart, reply: "A letter. Yes. I'm much better in letters. I'm devastating in letters. Check your doorstep some time."),
            ], reveals: "Not unfriendly: slow to find her words. Much better in writing. Devastating, she says."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "I'm writing one. A book. It's two hundred pages, and nobody's read a word. Would you read the first page? Only the first. If it's bad, say so. Kindly. I bruise like a peach.", choices: [
                C(text: "It's good, Wren. I want to know what's in the cellar.", tone: .honest, reply: "You want to know what's in the cellar. ...That's all I wanted anyone to want. It's an uncle. Don't tell anyone."),
                C(text: "I'd be honoured. I'll read it carefully.", tone: .kind, reply: "'Honoured.' Stop it. ...Here. Don't read it out loud. I'll die. I'll actually die, and Bex will get my room."),
                C(text: "This word here. Did you mean 'gloaming', or 'gloomy'?", tone: .smart, reply: "Gloaming. You READ it. You really read it. Nobody reads it. They skim, and say 'wow', and ask if there's a movie."),
            ], reveals: "Her secret: she's two hundred pages into a book of her own. There's an uncle in the cellar."),
            HuzzTalk(id: "t6", hearts: 6, line: "I've put you in the book. A small part. Somebody who turns up at the lighthouse and doesn't make any noise about it. I hope that's all right. I'd already killed off Bex. Twice.", choices: [
                C(text: "Does he get a name? Does he get a hat?", tone: .funny, reply: "He gets a good coat. Hats are for chapter twelve. Be patient. Bex got a hat. Then the well."),
                C(text: "What happens to him?", tone: .curious, reply: "I don't know yet. He keeps coming back. I keep writing him more pages. It's very unprofessional."),
                C(text: "That's the best thing anyone's ever done for me.", tone: .kind, reply: "It's only a small part. ...It's getting bigger. I can't seem to stop it. He's got a horse now."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "I thought of what to say, and it's only taken me a month. I wrote it down. Here. Don't read it now. Oh, read it now. I'll look at the sea. It says: 'You're my favourite chapter.'", choices: [
                C(text: "You're mine. And it's a long book.", tone: .kind, reply: "...I'm going to need another month to answer that. In the meantime: yes. Whatever you're asking. Yes."),
                C(text: "Only a month! That's fast, for you.", tone: .funny, reply: "I KNOW. I've never been so reckless. Don't tell the pier. It thinks I'm sensible."),
                C(text: "I've been wanting to say something like that, too. I like you, Wren.", tone: .honest, reply: "Out loud? You just SAY it, out loud, with your mouth? ...I like you too. There. I did it. Out loud. I need to lie down."),
            ], reveals: "She wrote you a note: 'You're my favourite chapter.'"),
        ]
        return HuzzVoice(
            hello: "Oh. Hello. Wren. I'm reading. I mean, hello. I'm Wren, and I was reading. Both. Please stop standing in my light.",
            greet: [
                .stranger: ["...Hello again. You're still in my light."],
                .acquaintance: ["Oh. It's you. That's all right, then. I thought it was Marina. I'd braced."],
                .friend: ["{name}. I've a page marked for you. It made me laugh, out loud, like a goose. I wanted a witness."],
                .close: ["Sit. There's room on the bench, and I've stopped at a chapter end specially. Do you know how hard that is? It's like stopping a sneeze."],
                .crush: ["Oh. I lost my place. I NEVER lose my place. I've read this sentence nine times, and it's 'The.'"],
                .steady: ["There you are. I've been on the same sentence for ten minutes, waiting.", "Hello, you. I saved you the last line. Read it with me. Don't do a voice."],
                .home: ["Good morning. Your word for today is at your place at the table. I've used it in a sentence about you. It's not flattering. It's accurate.", "Your house has a window seat. I may never leave it. Bring soup. Slide it under the door."],
            ],
            chatter: ["A book's the only thing you can open in the middle and it doesn't mind. I tried it with Nana's bedroom door. She minded.", "Zadie wrote me a song. It's very quiet. It's the nicest thing she's done. I've told her nothing. She can't know.",
                      "There's a seal that comes to the end of the pier at dusk. I read to it. It prefers mysteries. It farted during a romance. A review, I think.", "I counted the boards on the pier once. A hundred and twelve. One of them squeaks. Bex jumps on it, behind me, when I'm at a good bit. She's in the well again."],
            react: [.love: "...Yes. That's it exactly. I'll be thinking about that at three in the morning.", .like: "That's rather good, actually.", .meh: "Hm.", .dislike: "Oh. I see. I'll be writing that down. Under 'reasons.'"],
            same: "...Me too. That's unusual. I don't usually have things in common. I had a cold in common with Coco once.",
            noted: ["I'll remember that. I remember everything, I'm afraid. It's a curse. Ask me what you wore on Tuesday. Don't.", "Hm. That's not what I'd have guessed. Good."],
            recall: ["I was reading, and a line made me think of how {fact}. I've marked the page. With a receipt. I'd lost my bookmark.", "You said {fact}. I wrote it in the back of my book, with the other things worth keeping. It's a short list. You're on it twice."],
            gift: [.love: ["{gift}. ...Oh. You noticed what I like. Nobody notices. I don't know what to say. I'll know in an hour. Come back in an hour.", "{gift}? For me? I'm going to keep it in the book I'm writing, between the pages. Next to the uncle."],
                   .like: ["{gift}. That's thoughtful. Thank you, {name}."], .meh: ["Oh. {gift}. Thank you. How... present-shaped."], .dislike: ["{gift}. Ah. It's rather... loud. I'm going to put it in the sea. Gently. Thank you."]],
            again: "The same again. Like rereading. I approve of rereading.",
            frames: ["Listen to this line. It's the best one in the chapter: \u{201C}{example}\u{201D} Well?",
                     "I wrote this today, and I can't tell if it's any good: \u{201C}{example}\u{201D} Be honest.",
                     "The seal and I read this last night: \u{201C}{example}\u{201D} The seal had thoughts. Do you?"],
            ask: "There's a word in this chapter, '{word}', and I'm ashamed to say I'm only guessing at it. If you tell Bex I asked, you're going down the well. What does it mean?",
            got: ["...Yes. Precisely. You read it properly. Nobody reads it properly. I'm unsettled. In a good way.", "Exactly that. Hm. You're spared the well."],
            miss: ["Oh. No. {why} I see. I'll be going back to my book now. It, at least, knows what words mean.", "No. {why} I'm writing that down. Under 'reasons'. You're in the well with Bex."],
            dateYes: "With me? ...Yes. Let me find a bookmark. I've never needed one so quickly. I'll use a crab.",
            dateGood: "That was a very good chapter. I'd like to read the next one. Immediately. I'm not good at waiting for sequels.",
            dateOK: "That was nice. Thank you for thinking of me.",
            dateBad: "Well. Not every page is a good one. Some of them are the index.",
            missed: "{days} days. I read four books. None of them had you in. I checked the last pages first. Nothing.",
            rival: "{brother} sat with me yesterday and didn't say a word for an hour. It was lovely. Then his stomach made a noise like a whale. Still lovely.",
            praise: "You've done your practice. Words AND numbers. I do like that about you. I'd never say so. I've just said so. Forget it.",
            yes: "A bracelet. You're asking me. I don't need an hour. I've had this answer ready for weeks. I practised it on the seal. Yes.",
            notYet: "Oh. I... not yet. I'm a slow reader of people. I'm only on your chapter three. Ask me again, later on?",
            taken: "I'm with {brother}. But I'd still like to lend you books. If that's all right. You have to give them back. He doesn't.",
            moved: "A window seat, a shelf and you? ...Yes. I'll bring the two hundred pages. And the uncle.",
            birthday: "It's my birthday. I'm going to read all day, and nobody's allowed to stop me. Zadie's allowed one song. ONE. Under a minute.",
            thanks: "Dear {name}, I've thought of what to say about the {gift}, and it is this: nobody has ever known me so well so quickly. It's alarming. Thank you. W.",
            after: "Dear {name}, about {place}. I didn't say much. I was too busy being happy. I thought you should know. Burn this. W.",
            lost: "bookmark with the gold tassel",
            lostAsk: "{name}. I've lost my bookmark. Gold tassel. It blew off the pier and on to the beach somewhere. I'm folding corners. Like an ANIMAL.",
            lostThanks: "My bookmark. Oh, thank goodness. No more folded corners. You've saved a great many pages. And one crab.",
            parent: "Oh. Hello. You're their parents. They're very good at being quiet. I mean that as the highest praise. One of them is quiet like a held-in sneeze. But still.",
            talks: talks)
    }

    // MARK: Luna

    private static func luna() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "Hello. Question. If you could see one thing nobody's ever seen, what would it be? Take your time. I've been asking the mailman for a year. He's started using the back gate.", choices: [
                C(text: "The bottom of the ocean. The very bottom.", tone: .bold, reply: "Oh. DOWN, not up. I always forget there's a down. I fell in a hole once, remembering."),
                C(text: "I don't know. What would you see?", tone: .curious, reply: "The far side of the moon, in person. Thank you for asking me back. People don't. People back away."),
                C(text: "Honestly? What Charlie dreams about.", tone: .honest, reply: "What a DOG dreams about. Oh, that's the best answer anyone's ever given. It's squirrels, isn't it. Squirrels the size of buses."),
            ], reveals: "Asks questions nobody else asks. Loves being asked back."),
            HuzzTalk(id: "t1", hearts: 1, line: "I'm painting the bay, but I've run out of the right blue. There are nine blues out there today. I've got four. I tried mixing a fifth out of toothpaste. Don't.", choices: [
                C(text: "Nine? Show me. I can only see one.", tone: .curious, reply: "There. And there. And that grey one that's secretly blue. See? Now you can't stop seeing them. You're welcome. Sorry."),
                C(text: "Mix two of yours. Blue, and a little green?", tone: .smart, reply: "...Oh. That's the one by the rocks. You've got an eye. I've got two. One's better than the other."),
                C(text: "It looks done to me. It's great.", tone: .kind, reply: "That's kind. It isn't done. But that's kind. There's a seagull in it that I didn't paint. It's a real one. It's stuck."),
            ], reveals: "Paints the bay every day. Sees nine blues where you see one."),
            HuzzTalk(id: "t2", hearts: 2, line: "The others think I'm strange. Staring up all night. I licked a meteorite once, to see. It tasted like a penny, and regret. Do you think I'm strange?", choices: [
                C(text: "A bit. It's the best thing about you.", tone: .honest, reply: "A bit. Yes. Thank you for not saying 'no'. People say 'no', and they're already walking backwards."),
                C(text: "What do you look for, up there?", tone: .curious, reply: "Anything that moves. A satellite. A meteor. Once, I think, an owl. It looked back. We both left."),
                C(text: "Everyone here's strange. Bex keeps a boot as a pet.", tone: .funny, reply: "It's a very good boot, to be fair. It's called Gerald. ...Thank you. I feel less strange."),
            ], reveals: "Up all night with her telescope. Once licked a meteorite. Would rather hear the truth than be flattered."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "I found something. A comet. A small one. I've been watching it for three weeks, and it isn't on any chart. I haven't told anyone. What if I'm wrong? What if it's a smudge? I've been wrong before. I once tracked a moth for a month.", choices: [
                C(text: "What if you're right? Show me where to look.", tone: .curious, reply: "There. Just left of that star. That smudge. ...You see it. You see it too. It's REAL. It's not a moth."),
                C(text: "Even if you're wrong, you looked for three weeks. That's something.", tone: .honest, reply: "It is, isn't it? Nobody else looked at all. ...I'm going to write to the observatory. In my good handwriting."),
                C(text: "If it's yours, you get to name it. What'll you call it?", tone: .kind, reply: "I've got a name. I'll tell you when I'm sure. It's a good one. It's not 'Gerald.' That's taken."),
            ], reveals: "Her secret: she may have found a comet. She hasn't said what she'll call it."),
            HuzzTalk(id: "t6", hearts: 6, line: "I've been painting the same thing all week, and it keeps coming out as you. I start with the bay, and then there's a person in it, and he's got your stupid, lovely face.", choices: [
                C(text: "Can I see?", tone: .curious, reply: "...Here. That's you on the pier. I got your ears wrong. They're not that big. They're nearly that big."),
                C(text: "Do I look good? Be honest.", tone: .funny, reply: "You look like someone a person would paint by accident. That's the best kind of good. Also I gave you a sword."),
                C(text: "I keep thinking about you, too. I just can't paint.", tone: .honest, reply: "Oh. You said that so plainly. I'm going to need a tenth blue for how that feels. Not toothpaste."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "The observatory wrote back. It's real. It's mine to name. I've known what I'd call it for weeks. I've named it after you. I hope that's all right. It comes back every seventy-one years. It's mostly ice and dirt. I mean that nicely.", choices: [
                C(text: "Then we'd better both be here in seventy-one years.", tone: .kind, reply: "On the roof. With a blanket. We'll be very old, and I'll still be weird. It's a date."),
                C(text: "A comet! You win presents for ever. I can't beat a COMET.", tone: .funny, reply: "You brought me a firefly once. That was better. It was closer. And it didn't take seventy-one years."),
                C(text: "Luna. I like you more than anything in the sky.", tone: .honest, reply: "More than the sky. ...I checked, and I like you more than it, too. It's a big sky. I checked carefully. I used the telescope."),
            ], reveals: "She found a comet, and named it after you. It's mostly ice and dirt. She means that nicely."),
        ]
        return HuzzVoice(
            hello: "Oh. Hello. I didn't hear you. I was looking at where the moon's going to be. I'm Luna. Are you real? ...Good. That's not always a yes.",
            greet: [
                .stranger: ["Hello again. Did you see the sky last night? No? It was there. It asked after you."],
                .acquaintance: ["Oh, it's you. Stand there. No, there. You're in good light. Don't move. I've lost my pencil. Keep not moving."],
                .friend: ["{name}. Jupiter's up tonight. I thought you'd want to know. It's huge. It's like a big angry marble."],
                .close: ["I was hoping you'd come. I've got a question saved up. It's about whether fish know they're wet."],
                .crush: ["Oh. You. I've just painted a cloud purple, and I don't know why, and it's your fault."],
                .steady: ["There you are. I knew what time you'd come. I worked it out, like a tide. I was four minutes off. You stopped to scratch.", "Hello, my favourite fixed point."],
                .home: ["Good morning. Or good night. I haven't been to bed. Your roof has a wonderful view of Orion. And of your neighbour's trampoline. He's terrible at it.", "I left you something by your bed. It's seeds. I picked them by moonlight, so they'll grow strangely. One of them hummed."],
            ],
            chatter: ["The light from that star left before Nana was born. Before her Nana. Before pants.", "I've given up painting the sea. It won't hold still. I asked it nicely. I paint how it feels instead. Today it feels like soup.",
                      "Priya says stars are just hydrogen. I said, so are you, mostly. She liked that. Then I said, and farts. She liked that less.", "If you stay up late enough, the bay glows. Tiny lights in the water. Nobody believes me. Bex believed me. She tried to drink it."],
            react: [.love: "Oh. Yes. Say that again, slowly. I want to write it on my hand.", .like: "I like that. I'll think about that tonight, on the roof.", .meh: "Mm. Perhaps. In another universe, definitely.", .dislike: "Oh. That's a cloudy sort of thing to say. A low, wet cloud."],
            same: "Me too. Isn't that odd? Out of everyone, you. The universe is huge and we both like that.",
            noted: ["That's interesting. I wouldn't have guessed. I like that I wouldn't have guessed.", "I'll put that with the other things I know about you. It's a small constellation so far. It looks like a duck."],
            recall: ["I was looking up, and I thought about how {fact}. It kept me company. I told a bat.", "You told me {fact}. I've been wondering about it ever since. I've got follow-up questions. There are forty."],
            gift: [.love: ["{gift}. Oh. Oh, {name}. Do you know what this means to me? I'll show you tonight, when it's dark. Bring a blanket. And a snack. I forget to eat.", "{gift}. You thought of me and the sky at the same time. That's all I've ever wanted from anyone."],
                   .like: ["{gift}. That's lovely. Thank you."], .meh: ["Oh. {gift}. Thank you. I'll find where it belongs. It might be the sea."], .dislike: ["{gift}. Oh. That's very... bright. And loud. Like being shouted at by the sun. Thank you, though."]],
            again: "The same again. Like a comet. I like things that come back.",
            frames: ["The stars spelled this out last night. I wrote it down: \u{201C}{example}\u{201D} It took them three hours.",
                     "It's in my star book, in the margin, in somebody else's handwriting: \u{201C}{example}\u{201D} Whose handwriting?",
                     "I said this to a bat, and it left: \u{201C}{example}\u{201D} Did I say it wrong?"],
            ask: "There's a word in my star book, '{word}'. I've been saying it out loud because it sounds nice. I said it to Nana, and she hit me with a slipper. What does it mean?",
            got: ["Oh. Yes. You understood. Out of everyone, you. I'm going to tell the bat.", "That's exactly it. Say it again, slowly. I want to write it on my hand."],
            miss: ["Oh. No. {why} That's a cloudy sort of answer. A low, wet cloud. I'm going back up on the roof.", "Mm. No. {why} I thought you'd know. I'll go and ask the moon. It's slower, but it listens."],
            dateYes: "With you? Yes. Let me get my blanket. I take it everywhere, in case of stars. And naps. Mostly naps.",
            dateGood: "That was like a clear night with no moon. Everything showed. Even the embarrassing stars.",
            dateOK: "That was lovely. A few clouds. Still lovely.",
            dateBad: "It's all right. Some nights it's overcast. Some nights a bird poops on the lens.",
            missed: "{days} days. I counted by the moon. It's changed shape since you were here. It's sulking.",
            rival: "{brother} looked through the telescope for an hour last night. He found Saturn on his own. Then he found Nana's window. She waved.",
            praise: "You've done all your practice. Your mind's all clear, I can tell. Like the sky after rain. Or a sneeze.",
            yes: "A bracelet. You're asking me. I've wished on eleven things for this, and one of them was a plane, and one was a moth. Yes.",
            notYet: "Oh. Not yet, I think. Some things you have to wait for, like eclipses. And soup. Ask me again.",
            taken: "I'm with {brother}. But the sky's big enough for a good friend in it. Stay and look. Bring your own blanket.",
            moved: "Is there a flat bit of roof? ...Then yes. I'll bring the telescope, and the nine blues, and Gerald. Bex gave me Gerald. He's a boot.",
            birthday: "It's my birthday. There's a meteor shower tonight. They arranged it specially. I sent a thank-you note. I threw it upwards.",
            thanks: "{name}. I've been looking at the {gift} and then at the sky and then at the {gift}. My neck hurts. Thank you. L.",
            after: "{name}. I painted {place} from memory. You're in it. You're always in it now. You've got a sword again. L.",
            lost: "lens cap",
            lostAsk: "{name}, I've done something silly. I took my telescope to the beach to look at a crab, and the lens cap's rolled off somewhere in the sand. The crab took no responsibility.",
            lostThanks: "My lens cap. Oh, thank you. The telescope's been squinting all day. It saw things it shouldn't.",
            parent: "Hello. You're where they come from. I can see it. They both look up when they walk. That's rare. One of them walked into a post. Still rare.",
            talks: talks)
    }

    // MARK: Bex

    private static func bex() -> HuzzVoice {
        let talks: [HuzzTalk] = [
            HuzzTalk(id: "t0", hearts: 0, line: "New kid. Hold out your hand. Don't ask why. Close your eyes. Don't ask why about that either.", choices: [
                C(text: "No chance. What's in your other hand?", tone: .funny, reply: "HA! A crab. A very small, very angry one. His name's Pinchy. OK, you're not stupid. I'm Bex."),
                C(text: "Sure. Here.", tone: .bold, reply: "...You just DID it. No questions. That's a crab, by the way. He's peed on you. Respect."),
                C(text: "I'm good, thanks. Not really my thing.", tone: .cool, reply: "Fair. Smart. I'd have said no too. Pinchy's disappointed, though. Look at his little face."),
            ], reveals: "Tests everybody with a crab called Pinchy. Respects nerve, and a good 'no'."),
            HuzzTalk(id: "t1", hearts: 1, line: "I need a lookout. I'm putting a rubber duck in every single one of Marina's shoes. And a whoopee cushion under Nana. Nana's the dangerous one. She can throw.", choices: [
                C(text: "I'm in. What's the signal?", tone: .bold, reply: "Whistle like a seagull. ...That's a terrible seagull. That's a kettle. Perfect. Nobody'll suspect it."),
                C(text: "Why stop at shoes? Do the surfboard. Do the toilet.", tone: .funny, reply: "A duck IN the TOILET. Looking UP. Oh, you're an artist. Where have you BEEN all my life?"),
                C(text: "Won't they be upset?", tone: .kind, reply: "Marina'll laugh for a week. Nana'll fart-noise in front of the mailman and it'll be the best day of her year. I only prank people who'll laugh. That's the rule."),
            ], reveals: "Only pranks people who'll laugh. That's her rule. Nana can throw."),
            HuzzTalk(id: "t2", hearts: 2, line: "Everyone thinks I don't care about stuff. It's easier. If you care about stuff, people can tell when you're sad, and then they HUG you. Coco hugged me once. I was in there for an hour.", choices: [
                C(text: "Are you sad?", tone: .curious, reply: "...Sometimes. Not now. Don't make a thing of it. ...Thanks for asking, though. If you hug me, I'll bite."),
                C(text: "I won't tell anyone you care. Your secret's safe.", tone: .funny, reply: "Good. I've got a reputation. I spent years on it. ...You're all right, you know that? Ugh. Gross. Forget I said it."),
                C(text: "Yeah. I get that. I do it too.", tone: .honest, reply: "You do? Huh. Didn't figure you for it. OK. Cool. We never had this talk. If anyone asks, we were burping."),
            ], reveals: "Acts like nothing matters. It does. Don't make a thing of it, and don't hug her."),
            HuzzTalk(id: "e4", hearts: 4, event: true, line: "Tell anyone this and you're getting ducks for a YEAR. I can't land a kickflip. I've been trying since June. I skate at night so nobody sees me eat it. I've eaten it a LOT. I've got a scab shaped like Florida.", choices: [
                C(text: "Show me. Right now. I'll count the tries.", tone: .bold, reply: "Right NOW? In DAYLIGHT? ...Fine. Eleven. Twelve. OW. ...THIRTEEN! DID YOU SEE THAT?! I'M A GOD!"),
                C(text: "I'll fall off with you. I can't even stand on it.", tone: .funny, reply: "You'd be SO bad at it. You'd be amazing at being bad at it. Get on. I'll film it. For science. And blackmail."),
                C(text: "Since June, and you haven't quit. That's the impressive part.", tone: .honest, reply: "...Nobody's ever said it that way round. Huh. Don't get mushy. I'll barf on your shoes."),
            ], reveals: "Her secret: she can't land a kickflip. She practises at night. She has a scab shaped like Florida."),
            HuzzTalk(id: "t6", hearts: 6, line: "So. I didn't prank you this week. You probably noticed. I had a really good one, too. There was pudding involved. I just didn't feel like it. That's weird, right? Am I dying?", choices: [
                C(text: "I noticed. I kind of missed it.", tone: .honest, reply: "You MISSED it? OK, that's the nicest thing anyone's ever said to me. Check your shoes tomorrow. It's pudding."),
                C(text: "It's a long con. You're softening me up.", tone: .funny, reply: "...That would be SO good. No. I just like you, or whatever. Shut up. Shut your whole face."),
                C(text: "Whatever. I wasn't scared anyway.", tone: .cool, reply: "Oh, you weren't? Good. Then you won't mind what's in your backpack. It's moving, by the way."),
            ]),
            HuzzTalk(id: "e8", hearts: 8, event: true, line: "OK. I'm going to say a mushy thing, ONE time, and then we never talk about it. Ready? You're my favourite person. There. It's done. If you smile, I'm leaving. If you say 'aww', I'm setting something on fire.", choices: [
                C(text: "(Don't smile. Don't smile.) You're mine too.", tone: .honest, reply: "You're smiling. I can SEE you smiling. ...I'm not leaving. I lied about leaving. I might still set something on fire."),
                C(text: "Can I get that in writing?", tone: .funny, reply: "Absolutely NOT. It was a limited-time offer. ...OK, one more time: favourite. That's it. That's the last one. Favourite. Stop it."),
                C(text: "Want to go and put ducks in something? Together?", tone: .bold, reply: "That's the most romantic thing anyone's ever said to me. Yes. Nana's car. All of it. To the roof."),
            ], reveals: "She said a mushy thing, one time. You're her favourite person. You never talk about it."),
        ]
        return HuzzVoice(
            hello: "Who's this? Don't tell me, I don't care. ...OK, tell me. I'm Bex. Whatever happened, it wasn't me. And if it was, you can't prove it. And if you can, I was sleepwalking.",
            greet: [
                .stranger: ["Oh, you again. Check your pockets. Now check your shoes. Now look behind you. Ha. Made you look."],
                .acquaintance: ["Sup. You didn't see me here. You didn't see the pudding either."],
                .friend: ["{name}! Good. I need an alibi for about ten minutes ago. We were bird-watching. You saw a heron."],
                .close: ["There he is. I've got a plan, and it needs two people and a wheelbarrow."],
                .crush: ["Oh. Hey. Whatever. ...Did you do something to your hair? I hate that I noticed. I'm going to go and punch a wall."],
                .steady: ["Hey, loser. I mean that in the nicest way I've got.", "You're here. Good. Not that I was waiting. I was waiting. I put a duck on the mailbox for every minute. Count the ducks."],
                .home: ["Morning. I've left something on your brother's lawn. You're welcome. Don't look out the window. Look out the window.", "Your house is OK. Needs a ramp. I'm drawing one. It goes through the kitchen. That's non-negotiable."],
            ],
            chatter: ["Nana thinks I don't know she laughs at the ducks. She laughs at the ducks. She snorts. Lemonade came out of her nose.", "I skated down Bay Rd without stopping once. Don't tell Nana. Tell everyone else. I hit a goose. The goose is fine. The goose started it.",
                      "Priya's still looking for her screwdriver. It's in the freezer. It's ALWAYS in the freezer. She never checks the freezer. She's a genius.", "The fire engine on Avalon with the cat on it? Nothing to do with me. I've got witnesses. One's a crab."],
            react: [.love: "HA. OK. That was good. That was actually good. Don't let it go to your head.", .like: "Heh. Not bad.", .meh: "Sure. Whatever. My boot's funnier.", .dislike: "Ugh. No. Gross. That's a Coco-hug of a thing to say."],
            same: "Wait, SAME. OK, don't make it weird. You're making it weird with your eyebrows.",
            noted: ["Huh. Didn't see that coming.", "Noted. I'll use it against you later. I've got a file. It's a shoebox."],
            recall: ["So I was thinking about how {fact}. Which is HILARIOUS, by the way. I told Pinchy. He lost it.", "You said {fact}. I've told nobody. Yet. That's worth a lot of pudding."],
            gift: [.love: ["{gift}?! No way. NO WAY. OK, this is the best thing ever, and I'm not even going to pretend it isn't. Nana's going to HATE this.", "{gift}. For me. You absolute legend. I know EXACTLY what I'm doing with this. Don't ask. Don't be near Marina at four."],
                   .like: ["{gift}. Sweet. Thanks."], .meh: ["{gift}. OK. Sure. Thanks, I guess. I'll trade it to Zadie for something."], .dislike: ["{gift}. Ew. Is this a joke? If it's a joke, it's pretty good. If it's not, I'm going to throw up."]],
            again: "Again? Ha. OK. I see what you're doing. Keep doing it.",
            frames: ["Wren said this to me and walked off: \u{201C}{example}\u{201D} Was that a burn? It felt like a burn.",
                     "It's carved under the pier. I didn't do it: \u{201C}{example}\u{201D} OK, I did the one next to it.",
                     "Nana yelled this out the window at me: \u{201C}{example}\u{201D} Then she threw a slipper."],
            ask: "Wren called me '{word}' and walked off. Was that an insult? I've got a comeback ready, I just need to know. What does it mean?",
            got: ["HA. Yeah. OK. You're not as dumb as you look. That's a compliment. Take it and go.", "Right. That's what I thought. Good. Now I know which comeback to use."],
            miss: ["Ugh. No. {why} Wow. And I thought I was the dumb one. Go read a book, nerd. A different book.", "Nope. {why} That was painful. Pinchy's embarrassed for you. Come back when you've learned to read."],
            dateYes: "Like, go somewhere? With you? ...Yeah, OK. Don't call it a date. Call it 'a thing.' If anyone asks, I lost a bet.",
            dateGood: "OK, that was actually really fun. Don't tell anyone I said 'really'. Or 'fun'. Or 'OK'.",
            dateOK: "That was all right. You're all right.",
            dateBad: "Well, that was lame. Not you. The thing. ...A bit you.",
            missed: "{days} days. Not that I counted. I put a duck on the porch for every one. Nana tripped on day four. Count the ducks.",
            rival: "{brother} helped me put Nana's gnome on the roof. He's got good balance. And he didn't scream when she caught us. Just saying.",
            praise: "You did all your homework stuff? NERD. ...Good job. Whatever. I'm proud of you. I didn't say that. A ghost said that.",
            yes: "Is that a BRACELET? Are you SERIOUS? ...Give it here. Yes. Shut up. Yes. If you tell Marina I went red, I'm filling your bed with pudding.",
            notYet: "HA! No. Not yet. You haven't even fallen off a skateboard for me. Ask me later. Bring a helmet.",
            taken: "I'm with {brother}. Deal with it. You can still be lookout. You're a great lookout. You've got a big head, it blocks the view.",
            moved: "Live at yours? Can I build a ramp in the yard? Through the kitchen? ...That was a yes. Don't hug me. OK, ONE hug. Three seconds. I'm counting.",
            birthday: "It's my birthday. Nobody's pranked me yet. I'm very nervous. Nana's been smiling all morning. Nana never smiles.",
            thanks: "{name}. The {gift}. OK FINE it's the best thing ever. Burn this note. Then eat the ashes. B",
            after: "That thing we did at {place} was not lame. That's all I'm saying. If you show this to anyone you're dead. B",
            lost: "skate tool",
            lostAsk: "{name}. I dropped my skate tool on the beach while I was running from Coco. Find it, and I won't prank you for a week. Two days. A day. An hour.",
            lostThanks: "My skate tool! Nice one. You get one hour, prank-free. Starting... now. Ending now. Check your hood.",
            parent: "Oh. Parents. Hi. Whatever's on your lawn, I've never seen it before. And there's more coming Thursday.",
            talks: talks)
    }
}
