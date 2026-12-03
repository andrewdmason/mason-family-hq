import Foundation

// What the Order says (HouseCult.swift). They're sinister to look at and
// ridiculous to talk to: the dark's all in the hoods, the candles and the
// hum, and the people under them are a doorbell salesman, a jobsworth, a
// woman who takes omens from gravel, a man who hasn't sat down in nine
// years, and a butler. Nothing here is frightening that isn't also silly,
// in the way Tuttles' own crises are (HouseTuttles.swift).
//
// Each of them has: what they say to a stranger, what they say to one of
// their own, what they say once it's all over (either way), a few things
// about themselves and the Order, how they put a word, and what they say
// for it right, wrong, or asked for twice in a day. Then the story's own
// scenes, a line at a time.

enum CultScript {
    struct Voice {
        /// To somebody who isn't one of them yet.
        let stranger: [String]
        /// To one of their own.
        let robed: [String]
        /// Once the Spanner's been turned: he was opened, or tightened.
        let opened: [String]
        let tightened: [String]
        /// Themselves, and the Order.
        let about: [String]
        /// How a word's put: {word}.
        let ask: [String]
        let right: [String]
        /// {Word}, {meaning}.
        let wrong: [String]
        let again: String
        /// To a grown-up.
        let grown: [String]
    }

    /// One line of a scene: who says it (nil, and nobody does: something happens), and what.
    struct Line: Equatable {
        let who: String?
        let text: String
        /// What to say back to move on, when it isn't just "Go on…".
        var reply: String? = nil
    }

    static func sound(_ id: String) -> HouseVoice {
        switch id {
        case "wick": HouseVoice(pitch: 190, range: 6, pace: 0.85, size: 1.0, breath: 0.2)
        case "latch": HouseVoice(pitch: 95, range: 2, pace: 1.3, size: 0.85, growl: 0.3, breath: 0.2)
        case "ember": HouseVoice(pitch: 250, range: 8, pace: 0.8, size: 1.1, wobble: 0.3, breath: 0.25)
        case "tallow": HouseVoice(pitch: 120, range: 2, pace: 1.6, size: 0.9, breath: 0.4)
        case "moth": HouseVoice(pitch: 230, range: 2, pace: 1.25, size: 1.15, breath: 0.6, volume: 0.3)
        case "quill": HouseVoice(pitch: 275, range: 5, pace: 0.8, size: 1.15, breath: 0.2)
        case "cinder": HouseVoice(pitch: 165, range: 3, pace: 1.05, size: 0.92, growl: 0.2)
        case "vellum": HouseVoice(pitch: 150, range: 3, pace: 1.3, size: 1.0, wobble: 0.5, breath: 0.35)
        case "below": HouseVoice(pitch: 52, range: 3, pace: 1.7, size: 0.6, wobble: 0.4, growl: 0.6, breath: 0.3, volume: 0.6)
        case "higgins": HouseVoice(pitch: 125, range: 2, pace: 1.2, size: 0.92)
        default: HouseVoice(pitch: 70, range: 2, pace: 1.5, size: 0.7, growl: 0.5, breath: 0.3, volume: 0.55)   // the High Hood
        }
    }

    static func voice(_ id: String) -> Voice { voices[id] ?? voices["wick"]! }

    private static let voices: [String: Voice] = [
        "wick": Voice(
            stranger: ["Friend! Have you a moment to talk about the Hum?",
                       "You look like somebody who's noticed the pipes.",
                       "Don't be alarmed by the hood. It's mostly for warmth. Partly for mystery."],
            robed: ["He drips, friend.", "There you are. The Hum was asking after you. Not in words. In hum.",
                    "Nine hundred pamphlets, and you're the only one who came up the hill."],
            opened: ["It asked for milk! All these years, and it only wanted milk. I've changed the pamphlet. There's a cow on it now.",
                     "He drips. He purrs. Have a pamphlet. They're about saucers now."],
            tightened: ["The Tightener! I've new pamphlets. They're about you. I've made your nose bigger; it reads better.",
                        "It's so quiet under the road. I can hear my own doorbells again."],
            about: ["I was an ordinary man once. I sold doorbells. Then one night I heard it, under the road. B flat. It has never stopped.",
                    "We are the Order of the Hum. We meet in the south wing. There are biscuits. The biscuits are not the main thing.",
                    "I've given out nine hundred pamphlets. Eight hundred and ninety went to Dumpling. He thinks they're napkins.",
                    "Sir Reginald believes we're a reading group. We let him. He likes to feel cultured."],
            ask: ["A word, friend. The Hum likes a word. What does \u{201C}{word}\u{201D} mean?",
                  "Quick one, for the pamphlet: \u{201C}{word}.\u{201D} What's it mean?"],
            right: ["Truly spoken! I felt the pavement approve.", "Yes! That's one for the Hum. I'm writing it on a pamphlet."],
            wrong: ["Ooh. No. \u{201C}{Word}\u{201D} means {meaning}. The Hum heard that. It's fine. It's patient.",
                    "Not quite: it's {meaning}. Don't worry. I got doorbells wrong for years."],
            again: "One word a day, friend. The Hum mustn't be overfed.",
            grown: ["A grown-up! The Hum isn't for the grown, I'm afraid. It's past your bedtime, spiritually. Pamphlet?",
                    "We're a reading group. Ask anybody. Ask Sir Reginald. Don't ask the hydrant."]),
        "latch": Voice(
            stranger: ["Hall's for the robed.", "No robe, no hall. I don't make the rules. I just stand in front of them.",
                       "You can look at the door. Looking's free."],
            robed: ["Robe. Good. In you go. Wipe your feet. The Hum doesn't mind. Mother Cinder does.",
                    "Evening. It's always evening in there.", "In or out. The draught gets at the candles."],
            opened: ["They say it only wanted milk. I've stood at this door eleven years for milk. I'm not cross. I'm thinking about being cross.",
                     "Mind the step. There's a saucer rota now. I'm Tuesdays."],
            tightened: ["Tightener. Door's open. Door's always open, to you. I've been told to say that.",
                        "It's quiet now. I can hear the door. It's not saying much."],
            about: ["I was a door once. Not really. But I've stood here so long it's hard to say.",
                    "Sir Reginald thinks we're a reading group. We do read. Mostly the one book. Mostly aloud. Mostly at night.",
                    "Inside? Candles. Benches. A smell. I shouldn't have said about the smell."],
            ask: ["Password. It changes daily. Today it's what \u{201C}{word}\u{201D} means.", "Halt. \u{201C}{word}.\u{201D} Meaning. Then we'll see."],
            right: ["Correct. I've a little book of who's right. It's mostly tallies.", "That's it. Carry on. I'll carry on standing."],
            wrong: ["No. It's {meaning}. I don't make the words. I just stand in front of them.",
                    "Wrong. \u{201C}{Word}\u{201D}: {meaning}. Try me tomorrow. I'll be here. I'm always here."],
            again: "You've had today's. I only know the one.",
            grown: ["Parents' evening, is it. In you go. Touch nothing. Particularly the milk.",
                    "They're no trouble, your lot. One of them wiped his feet. I nearly wept."]),
        "ember": Voice(
            stranger: ["A pigeon looked at me this morning. It KNEW.", "Everything is a sign. That hedge. Your shoes. Particularly your shoes.",
                       "Don't step there. Or there. Actually, stand still. Actually, that's worse."],
            robed: ["I counted the gravel. The number was good. You're in it.", "The omens said somebody would come. They didn't say you'd be so short. No offence. The omens meant none.",
                    "He drips! Did you see that cloud? Never mind. It's gone. It KNEW."],
            opened: ["Milk. MILK. Not one omen said milk. I've had words with the pigeon.",
                     "I read the saucer every morning now. Today it said \u{201C}empty\u{201D}. Powerful stuff."],
            tightened: ["The gravel's gone quiet. It used to hum back. I didn't mention that to anybody. Should I have?",
                        "Tightener. The crow nodded at you. I've never seen it nod. It bit Brother Wick."],
            about: ["I see what's coming. Mostly it's weather. Sometimes it's Brother Tallow, very slowly.",
                    "I counted the gravel once and got a different number. I didn't sleep for a week.",
                    "Before the Order I read tea leaves. They never hummed. This is much better."],
            ask: ["The gravel spelled a word this morning. \u{201C}{word}.\u{201D} What does it MEAN?",
                  "A crow said \u{201C}{word}\u{201D} at me. Tell me what it means. Quickly."],
            right: ["YES. I knew it. I knew the crow knew.", "Truly spoken. The omens are good. That hedge agrees."],
            wrong: ["No! It means {meaning}! Oh, that's a bad sign. I'll count the gravel again.", "It's {meaning}. The pigeon will hear of this."],
            again: "One omen a day. More, and the hedge gets ideas.",
            grown: ["A parent. The gravel said you'd come. It says a lot of things. It's gravel.", "Your shoes are a good sign. Sensible. The Hum respects a sensible shoe."]),
        "tallow": Voice(
            stranger: ["Mm? Oh. Hello. Don't blow.", "This candle's been lit for nine years. I haven't sat down in nine years. These facts are connected.",
                       "Hum with me. No. Quieter. No. That's breathing."],
            robed: ["Oh. It's you. Good. Hold this. No. Don't. Nobody holds it but me.", "He drips. I'd bow, but, candle.",
                    "I dreamed I sat down. It was beautiful. There was a chair."],
            opened: ["It wanted milk. I wanted a chair. One of us got what he wanted. Good for it.",
                     "They let me sit now. On Thursdays. I sat for an hour. I cried a bit."],
            tightened: ["It's stopped. The candle hasn't. Nobody's told me what happens now. I'll keep holding it. Just in case.",
                        "Tightener. If you could tighten my back, as well. Lower down. No. Never mind."],
            about: ["If it goes out, something happens. Nobody remembers what. That's the frightening part.",
                    "I sneezed in the nave once. Seven candles. Mother Cinder still brings it up. At meals.",
                    "I'm so tired the tiredness has gone round and become a sort of calm."],
            ask: ["Mm? Oh. A word. \u{201C}{word}.\u{201D} What's it mean? Slowly. I'm very tired.",
                  "The candle wants to know what \u{201C}{word}\u{201D} means. I just hold it."],
            right: ["Yes. Good. The flame went up a bit. Did you see? I nearly did.", "That's right. I'd clap, but, candle."],
            wrong: ["No\u{2026} it's {meaning}. The flame dipped. Don't do that again. I can't relight it.",
                    "Mm. \u{201C}{Word}\u{201D} means {meaning}. Never mind. Very little matters when you're this tired."],
            again: "One a day. I can only stay awake for the one.",
            grown: ["A grown-up. You look tired. No. I look tired. You look fine.", "Is it bedtime? For anybody? I'd take anybody's."]),
        "moth": Voice(
            stranger: ["(whispering) You can see me? Most can't. I'm very good.", "(whispering) Shh. The lawn's listening.",
                       "(whispering) I walk the edge, so the hill knows where it stops."],
            robed: ["(whispering) He drips.", "(whispering) I saw you come up the drive. I see everybody come up the drive. Nobody sees me. It's lovely.",
                    "(whispering) The lawn likes you. It told the hedge."],
            opened: ["(whispering) Milk. The dark and I had a bet. I owe the dark a favour now. I don't like that.",
                     "(whispering) It purrs at night. The lawn purrs back. I've stopped asking."],
            tightened: ["(whispering) It's so quiet I can hear the worms. They're not saying anything interesting.",
                        "(whispering) Tightener. The lawn wants to know if you do hedges."],
            about: ["(whispering) I used to be afraid of the dark. Now the dark and I have an arrangement.",
                    "(whispering) There's something under this hill. It isn't moles. I asked the moles.",
                    "(whispering) I talk like this because I once said \u{201C}the Hum\u{201D} out loud and a window cracked. It might have been a pigeon."],
            ask: ["(whispering) The lawn wants a word. \u{201C}{word}.\u{201D} What does it mean? Quietly.",
                  "(whispering) \u{201C}{word}.\u{201D} Tell me what it means. Don't let the hedge hear."],
            right: ["(whispering) Yes. Truly. The grass leaned in.", "(whispering) That's right. I'll tell the dark. It'll be pleased."],
            wrong: ["(whispering) No. It means {meaning}. Shh. We'll say no more about it.",
                    "(whispering) It's {meaning}. The lawn heard. The lawn forgives. Mostly."],
            again: "(whispering) One a day. Any more and I'd have to talk louder.",
            grown: ["(whispering) A parent. Walk on the path, please. The lawn's had a day.", "(whispering) Your children tread very quietly. I approve of them."]),
        "quill": Voice(
            stranger: ["Shh. He's about to say something. He's always about to say something.",
                       "Don't mind me. I'm only writing down everything he says. For ever.",
                       "Stand back a bit. He sprays when he's upset. He's upset."],
            robed: ["He drips! And I've got it all down. Look. No, don't look, it's forty notebooks.",
                    "Yesterday he said \u{201C}sock\u{201D} eleven times. Eleven! That's a holy number now.",
                    "You're in the notebook, you know. \u{201C}A short figure approached.\u{201D} That's you."],
            opened: ["I was RIGHT THERE. I got the whole Question down. Four words. Best page I've ever written.",
                     "He purrs now, between crises. I write \u{201C}prrr\u{201D}. I've used a lot of R's."],
            tightened: ["The hum's stopped, but he hasn't. He's had three crises since breakfast. I'm busier than ever.",
                        "Tightener. Would you sign the notebook? Here. And here. And initial the puddle."],
            about: ["I've filled forty notebooks. Thirty-nine are about puddles.",
                    "He has a new crisis every day. We call them verses. Brother Vellum copies them into the Book, with flourishes.",
                    "People think the Bolted One is a hydrant. He IS a hydrant. That's what's so remarkable."],
            ask: ["Quick, while he's between screams: what does \u{201C}{word}\u{201D} mean? I need it for the margin.",
                  "He said \u{201C}{word}\u{201D} yesterday. Or \u{201C}glub\u{201D}. What would \u{201C}{word}\u{201D} mean?"],
            right: ["Truly spoken. Into the notebook you go. Page nine thousand and four.", "Yes! That's what I thought he meant. Probably. He was gargling."],
            wrong: ["No, it's {meaning}. I'll put you down as a footnote.", "It means {meaning}, I'm afraid. I've written \u{201C}the visitor was wrong\u{201D}. In ink."],
            again: "I've only room for one of your words a day. The rest of the page is his.",
            grown: ["A parent. He's fine. He's screaming, but that's his fine.", "I'm his secretary, really. He doesn't know. Don't tell him. He'd have a crisis."]),
        "cinder": Voice(
            stranger: ["You shouldn't be in here."],
            robed: ["Stand up straight. The Hum can see your posture.", "This is the Long Hall. Those are the benches. That is the smell. You'll stop noticing two of them.",
                    "He drips. Say it back. \u{201C}He drips indeed.\u{201D} Good. Louder next time."],
            opened: ["Milk. Eleven years of vigils, and I could have popped to the shop. I'm not angry. I'm writing a new rota.",
                     "The benches are for sitting again. I've allowed it. Don't make me regret it."],
            tightened: ["You tightened Him. Nobody told you to. Nobody told you not to. I've checked. I'm furious, in principle.",
                        "Tightener. Stand up straight. It still applies. It applies more."],
            about: ["I keep the Hall. Somebody has to. Brother Tallow can't be trusted near a draught.",
                    "I was a headmistress. Then I heard the Hum, and I thought: at last, something that doesn't answer back.",
                    "The screen at the far end is the Sanctum's. Keepers only. Don't look at it like that."],
            ask: ["Stand straight. \u{201C}{word}.\u{201D} What does it mean? Don't mumble. The Hum does enough of that.",
                  "A Novice knows their words. \u{201C}{word}\u{201D}: what does it mean?"],
            right: ["Correct. Don't look pleased. Pleased is for Acolytes.", "Truly spoken. I shall consider smiling."],
            wrong: ["No. It means {meaning}. Write it on your hood. On the inside.", "Wrong. \u{201C}{Word}\u{201D} means {meaning}. Again tomorrow, and stand up straighter."],
            again: "One word a day. Discipline.",
            grown: ["A parent. Good. Sit. Not there. There. Your child's posture is improving. You're welcome.",
                    "We set no homework. The Hum doesn't believe in it. I do. I've been overruled by a noise."]),
        "vellum": Voice(
            stranger: ["Don't touch the Book."],
            robed: ["Don't breathe on it. Don't look at it too hard. Don't think about it near water.",
                    "The Book of Drips. Four thousand pages. I've read it twice. The second time it was different.",
                    "He drips. Softly, softly. The pages are asleep."],
            opened: ["I've had to add a chapter. It's one sentence long. It's the best one.",
                     "The Book's gone a bit soggy at the back. I think it's pleased."],
            tightened: ["The Book doesn't say what happens now. I've looked. I've started writing it myself. Is that allowed? Don't answer.",
                        "Tightener. You're in the Book. Page four thousand and one. I did you in gold. It ran."],
            about: ["Sister Quill writes down what He says. I copy it out properly, with the long S's. It takes all night.",
                    "Chapter nine is entirely \u{201C}glub\u{201D}. Scholars disagree on it. I'm the scholars.",
                    "I haven't slept since the pages blew away. I hadn't slept much before. But now I've a reason."],
            ask: ["It's in the Book, page two thousand and six: \u{201C}{word}.\u{201D} What does it mean? Don't breathe on the page.",
                  "A word from the Book. \u{201C}{word}.\u{201D} Its meaning, please. Softly."],
            right: ["Truly spoken. The Book turned a page on its own. It does that when it's happy. Or damp.", "Yes. Precisely. I may sleep tonight."],
            wrong: ["No, no. It means {meaning}. The Book felt that. I felt the Book feel it.", "\u{201C}{Word}\u{201D} means {meaning}. I'll have to air the pages now."],
            again: "One word from the Book a day. It tires easily. So do I.",
            grown: ["A parent. You may look at the Book. From there. Further. Lovely.", "Your child returned a page with jam on it. It was already there. I've checked. I'm almost sure."]),
        "hood": Voice(
            stranger: ["YOU ARE NOT A KEEPER."],
            robed: ["KEEPER. CLOSER. NO. TOO CLOSE. THERE.", "THE HUM HAS SPOKEN OF YOU. IT SAID \u{201C}MMMMM\u{201D}. BUT IT MEANT YOU.",
                    "HE DRIPS."],
            opened: ["One has put in a standing order with the dairy. It seemed the least one could do.",
                     "It is content, down there. One hears it, some nights. Lapping. One finds it restful."],
            tightened: ["Thirty years of hum, and now one can hear the clocks. Sir Reginald has rather a lot of clocks. One had forgotten.",
                        "Tightener. One has had your robe let down at the hem. You've grown. It's been four days."],
            about: ["THE ELDER VALVE GOES DOWN A VERY LONG WAY. ONE DOES NOT PUT ONE'S EAR TO IT. ONE DID, ONCE.",
                    "THE BOLTED ONE IS ITS MOUTH. THE VALVE IS ITS\u{2026} ONE HAS NEVER LIKED TO ASK.",
                    "THE MILK IS NOT TO BE DISCUSSED."],
            ask: ["A WORD. \u{201C}{word}.\u{201D} WHAT DOES IT MEAN.", "THE HUM ASKS: \u{201C}{word}.\u{201D} ITS MEANING."],
            right: ["TRULY SPOKEN. (He nods. The hood takes a moment to follow.)", "CORRECT. THE HUM IS PLEASED. ONE IS ALSO PLEASED."],
            wrong: ["NO. IT MEANS {meaning}. THE HUM FORGIVES. ONE IS LESS SURE.", "INCORRECT. IT MEANS {meaning}. DO BETTER. PLEASE."],
            again: "ONE WORD A DAY. EVEN THE HUM RESTS.",
            grown: ["A PARENT. WELCOME TO THE READING GROUP. (A pause.) WE ARE CURRENTLY READING.",
                    "YOUR CHILDREN ARE A CREDIT TO YOU. THE HUM SAYS SO. IT SAID \u{201C}MMMMM\u{201D}."]),
        // The High Hood once his hood's been down: a butler again, but only to them.
        "higgins": Voice(
            stranger: [], robed: ["Keeper. One trusts the Spanner is not too heavy. It was made for a larger era.",
                                  "One would be obliged if you'd see to it before supper. Sir Reginald dines at seven, and one is needed in both places."],
            opened: [], tightened: [],
            about: ["Thirty years one has polished Sir Reginald's pipes. One night the pipes hummed back. One has been High Hood ever since. It's mostly admin.",
                    "Sir Reginald believes one walks the drive. One does. One also does this. A good butler is where he's needed.",
                    "One bought the milk on a feeling. Forty bottles. One has very strong feelings about very few things."],
            ask: ["One word, if you'd be so kind. \u{201C}{word}.\u{201D} Its meaning?", "The Hum would like to know what \u{201C}{word}\u{201D} means. So, frankly, would one."],
            right: ["Truly spoken. One is quietly delighted.", "Quite correct. One shall mention it to the Hum."],
            wrong: ["Not quite. It means {meaning}. One won't tell the others.", "\u{201C}{Word}\u{201D} means {meaning}. No matter. One got \u{201C}widdershins\u{201D} wrong for years."],
            again: "One word a day. One must also do the silver.",
            grown: []),
    ]

    // MARK: The story

    /// The pamphlet, as it reads.
    static let pamphlet = "HAVE YOU HEARD THE HUM?\nIt is under your street. It is under your bed. It has always been there.\nTHE BOLTED ONE stands in the turning circle and SPEAKS. We write it down.\nSoon: THE OPENING. Bring a towel.\n\u{2014} The Order of the Hum. The big place, the south wing. Thursdays, and all other days."

    static let takePamphlet = [
        Line(who: "wick", text: "Take a pamphlet. It's free. Everything else costs everything. That's a joke. It's mostly free."),
        Line(who: nil, text: pamphlet, reply: "Take it"),
    ]

    /// Tuttles is shown the pamphlet.
    static let shown = [
        Line(who: "tuttles", text: "What's that. Paper. I can't hold paper. I've no hands. I've an outlet. Hold it up.", reply: "Hold it up"),
        Line(who: "tuttles", text: "\u{201C}THE BOLTED ONE.\u{201D} That's me. I'm bolted. I'm in a PAMPHLET. Nobody asked me."),
        Line(who: "tuttles", text: "\u{201C}We write it down.\u{201D} They write it DOWN? All of it? The thing about the sock? That was PRIVATE."),
        Line(who: "tuttles", text: "\u{201C}Soon: the Opening.\u{201D} Opening of WHAT. I've only one thing that opens. I don't want it opened. It's load-bearing.", reply: "I'll find out what it is"),
        Line(who: "tuttles", text: "Yes. YOU. Get up that hill. Put on a hood. Find out what the Opening is before they do it to me. I'd go myself. I'm bolted."),
    ]

    static let noRobeYet = "The robe's for those who've spoken truly. Three words. Any hood will hear one from you: one each, a day. Then come back to me."

    static let robe = [
        Line(who: "wick", text: "Three words, truly spoken. The Hum has noticed you. I've noticed you. Nobody's ever come back before."),
        Line(who: "wick", text: "Here: a robe. One size. It fits everybody eventually. The hood goes up. No. Other way. There. Oh, that's sinister. That's lovely.", reply: "Put it on"),
        Line(who: "wick", text: "You're a Novice of the Order of the Hum. Brother Latch will let you into the Long Hall now. Tell him Wick sent you. He won't care."),
    ]

    static let candlesTask = [
        Line(who: "cinder", text: "A Novice. Good. I've work for you. The seven candles of the nave have gone out. Brother Tallow sneezed."),
        Line(who: "cinder", text: "Light them. All seven. Then we'll see about a Vigil. Use the flame off your own good intentions. It's what we all do."),
    ]

    static func candle(_ lit: Int) -> String {
        switch lit {
        case 1: "It lights. The hall's a little less dark, and a little more purple."
        case 2: "Two. Somewhere behind you, Mother Cinder says \u{201C}hm\u{201D}. It might be approval."
        case 3: "Three. The shadows on the wall are all wearing hoods. One of them's yours."
        case 4: "Four. Under the floor, very low, something hums along."
        case 5: "Five. The candle says nothing. It's a candle. But it's a near thing."
        case 6: "Six. The last one's looking at you."
        default: "Seven. The nave can see itself again. It doesn't look sure it wanted to."
        }
    }

    static let vigilNotYet = "The Vigil's kept by a Novice who's lit the seven candles and said eight words truly. You've not done both. I've counted. Twice."
    static let vigil = Line(who: "cinder", text: "Kneel. No. The other knee. The Vigil is three words. Say two of them truly and you'll be an Acolyte by supper.", reply: "Begin the Vigil")
    static let vigilPassed = [
        Line(who: "cinder", text: "Truly kept. Rise, Acolyte. Slower. It's a ceremony, not a bus."),
        Line(who: "cinder", text: "Brother Vellum has need of you, at the lectern. He's lost something. He'll tell you he hasn't slept. He'll tell you several times."),
    ]

    static let pagesTask = [
        Line(who: "vellum", text: "The Book of Drips. Four thousand pages. Three are missing. They blew out of the window in the night. I have not slept."),
        Line(who: "vellum", text: "One went toward the park. One toward the museum. And one, I'm told, has gone to the seaside, which is typical."),
        Line(who: "vellum", text: "They're the last three pages. The ones about the Opening. Bring them back. Don't read them. You'll read them. Everybody reads them."),
    ]

    /// What each lost page says.
    static func page(_ id: String) -> String {
        switch id {
        case "park": "\u{2026}and on the Day of the Opening a KEEPER shall carry the SACRED SPANNER down the hill, and the hoods shall follow, at a respectful distance, in case\u{2026}"
        case "museum": "\u{2026}and the Keeper shall set the Spanner to the Bolted One's bolt, and turn it thrice, WIDDERSHINS, and He shall be OPENED, and shall not like it\u{2026}"
        default: "\u{2026}and the ONE BELOW shall rise up through Him and ask its QUESTION. And nobody shall have the answer on them. (Here there's a smudge. It might be jam.)"
        }
    }

    static let readingNotYet = "The Reading wants all three pages back in the Book, and fifteen words said truly. Not before. The Book can tell. It goes clammy."
    static let reading = Line(who: "vellum", text: "All three. Oh. Oh, that's better. I may blink now. Read with me: three words from the Book. Two said truly, and the screen's open to you.", reply: "Begin the Reading")
    static let readingPassed = [
        Line(who: "vellum", text: "Truly read. You're a Keeper. There's only ever been the one. It's you. I've written it in. In gold. It ran a bit."),
        Line(who: "vellum", text: "The gate in the screen will open for you now. The High Hood's behind it. Don't look straight at the hood. Or do. Nobody's told me."),
    ]

    static let lastNotYet = "THE HUM WANTS TWENTY-FOUR WORDS SAID TRULY BEFORE IT WILL TRUST YOU WITH WHAT IS ON THE PLINTH. YOU HAVE {n}. THE HUM CAN COUNT. IT IS ALL IT DOES, SOME DAYS."
    static let last = Line(who: "hood", text: "KEEPER. TWENTY-FOUR WORDS, TRULY SAID. THEN THE LAST QUESTION. IT IS THREE QUESTIONS. THE NAME IS OLDER THAN THE COUNTING.", reply: "Hear the Last Question")
    static let unhooding = [
        Line(who: "hood", text: "YOU HAVE SPOKEN TRULY. THEN YOU MAY SEE THE FACE OF THE HIGH HOOD."),
        Line(who: nil, text: "The hood comes down. It's Higgins. Sir Reginald's butler. He's had the hood on so long his hair's gone the shape of it."),
        Line(who: "higgins", text: "Good evening. One would be obliged if you didn't mention this to Sir Reginald. He believes we're a reading group. One has let him.", reply: "Aren't you out walking the drive?"),
        Line(who: "higgins", text: "One is. A good butler is where he's needed. One is needed in two places. One manages."),
        Line(who: "higgins", text: "Now. The Opening. It has always been tonight. We have simply never had a Keeper. The Keeper carries the Sacred Spanner to the Bolted One and turns his bolt.", reply: "And then?"),
        Line(who: "higgins", text: "Then the One Below comes up through him, and asks its Question. That's as far as the Book goes. One has laid in forty bottles of milk. One had a feeling."),
        Line(who: "higgins", text: "The Spanner's on the plinth. Take it. Do what a Keeper does. Or doesn't. One has found it best not to tell Keepers what to do. There's only been you."),
    ]

    static let spannerTaken = "The Sacred Spanner. It's enormous. It's warm. It hums a little, in B flat. Down the hill, a hydrant has just started screaming, and he doesn't know why yet."

    /// At the hydrant, Spanner in hand.
    static let arrival = [
        Line(who: "tuttles", text: "You're back. You've a hood. You've a\u{2026} is that a spanner. Why is it that BIG. Why are you looking at my bolt.", reply: "Tell him everything"),
        Line(who: "tuttles", text: "So THAT'S the Opening. They open ME. And something comes up out of me and asks a question. I KNEW there was somebody in there. It keeps on about milk."),
    ]
    static let choose = "There are hoods all round the circle. Nobody's breathing. The Spanner fits the nut on top of him exactly. It would."
    static let wants = "What I want? Nobody's ever\u{2026} I want to know what it wants. And I want it to stop knocking. I can't have both. I'm a hydrant. YOU pick. I'll scream either way. I'm good at it."

    static let opening = [
        Line(who: nil, text: "You turn the bolt. Three times, widdershins. Tuttles makes a noise like a kettle falling down stairs."),
        Line(who: "below", text: "\u{2026}HELLO.", reply: "Hello?"),
        Line(who: "below", text: "DO YOU HAVE ANY MILK.", reply: "Is that the Question?"),
        Line(who: "below", text: "THAT IS THE QUESTION. I HAVE BEEN ASKING SINCE 1911. NOBODY EVER OPENED THE DOOR."),
        Line(who: nil, text: "Higgins steps out from behind the hedge with a saucer. He's been standing there with it for some time."),
        Line(who: "below", text: "OH. THAT'S LOVELY. THANK YOU. I'LL BE QUIET NOW."),
        Line(who: "tuttles", text: "It's stopped knocking. It's\u{2026} purring. I'm a hydrant with something purring in. I can live with that. I think. Ask me tomorrow."),
        Line(who: "higgins", text: "The Order thanks you, High Keeper. There'll be a saucer here every morning. One has drawn up a rota. Sir Reginald need never know."),
    ]

    static let tightening = [
        Line(who: nil, text: "You turn the bolt the other way. Hard. Something far below says \u{201C}oh\u{201D}, quite politely, and stops."),
        Line(who: "tuttles", text: "It's gone quiet. The knocking. The hum. I can hear myself think. I don't like it. No. I do. No. Give me a minute."),
        Line(who: nil, text: "All round the circle, the hoods have gone still. Then, slowly, every one of them turns to look at you."),
        Line(who: "higgins", text: "The Hum has stopped. The Book says nothing about this. One supposes that makes you the Tightener.", reply: "Is that bad?"),
        Line(who: "higgins", text: "One doesn't know. Nobody's ever been one. One will have new pamphlets printed. Brother Wick will be thrilled. He'd run out of things to say."),
        Line(who: "tuttles", text: "I've never been so bolted. Nothing's getting in. Nothing's getting out. I'm SEALED. Thank you. I think. I'll have a crisis about it tomorrow."),
    ]

    /// What the Book of Drips says today, at the lectern: the day's crisis, as scripture, and a verse from further back.
    static func reading(crisis: String, day: Int) -> String {
        let verses = [
            "\u{201C}And lo, He said glub. And they wrote it down. And it was glub.\u{201D}",
            "\u{201C}Blessed are the bolted, for they shall not fall over.\u{201D}",
            "\u{201C}In the beginning was the Hum. It was in B flat. It is in B flat yet. Nobody has asked it to change.\u{201D}",
            "\u{201C}And the Dog came unto Him, and lifted its leg, and He was sore afraid.\u{201D}",
            "\u{201C}Ask not what is under the street. It can hear you asking.\u{201D}",
            "\u{201C}And He cried out: is anybody ELSE hollow? And none answered, for they were not sure.\u{201D}",
        ]
        return "Today's verse, fresh from Sister Quill: \u{201C}\(crisis)\u{201D}\nAnd from chapter nine: \(verses[abs(day) % verses.count])"
    }

    static let notice = "READING GROUP. Thursdays. And all other days. Bring nothing. You will be given a candle.\n(Underneath, in pencil: \u{201C}he drips\u{201D}.)"
    static let knock = [
        "A hatch opens in the door. Two eyes. \u{201C}Hall's for the robed.\u{201D} The hatch shuts.",
        "The hatch opens. \u{201C}Still no.\u{201D} The hatch shuts.",
        "The hatch opens. Nothing's said. It's somehow worse. The hatch shuts.",
    ]
    static let gateShut = "The gate in the screen is locked. Behind it something large is humming. From down the hall, Mother Cinder: \u{201C}Keepers only.\u{201D}"
    static let pegsLook = "Spare robes, on pegs. One size. Yours is the one that smells least."
    static let milk = "Forty bottles of milk. All full. All room temperature. A label: \u{201C}FOR THE QUESTION. Do not drink. Brother Tallow, this means you.\u{201D}"
    static func valve(_ ending: String?) -> String {
        switch ending {
        case "opened": "The Elder Valve. Put your ear to it and it's purring. Somebody's tied a ribbon round the wheel."
        case "tightened": "The Elder Valve. Silent. Somebody's hung a sign on the wheel: OUT OF ORDER (HOLY)."
        default: "The Elder Valve. It goes down a very long way. Put your ear to it and it hums. Keep your ear to it and something hums back. Take your ear off it."
        }
    }
    static let spannerLook = "The Sacred Spanner, on its plinth. It's taller than you are. A small card: \u{201C}Please do not turn anything with this. Yet.\u{201D}"

    /// What Higgins says, out on the drive, to somebody who's seen under the hood.
    static let higginsKnows = "Good day. (He looks at you. You look at him. Nothing whatever is said about hoods.) One walks the drive."

    /// How one of the kids is getting on, for a parent who asks.
    static func report(name: String, state: CultState) -> String {
        switch state.rank {
        case .stranger: "\(name) hasn't joined our reading group. No pressure. There's a pamphlet. There's always a pamphlet."
        case .seeker, .postulant: "\(name) has shown an interest in the reading group. \(state.truths) word\(state.truths == 1 ? "" : "s") said truly so far. We count."
        case .novice: "\(name)'s a Novice. \(state.candles) of the seven candles lit, and \(state.truths) words said truly. Posture: improving."
        case .acolyte: "\(name)'s an Acolyte. \(state.pages) of three pages found, \(state.truths) words said truly. Wipes his feet. A model child."
        case .keeper, .bearer: "\(name) is our Keeper. The only one we've ever had. \(state.truths) words said truly. We're all a bit nervous."
        case .ended: state.ending == "opened" ? "\(name) opened Him. It wanted milk. We don't talk about how long it took us to check."
            : "\(name) tightened Him. We call \(name) the Tightener now. There are pamphlets."
        }
    }
}
