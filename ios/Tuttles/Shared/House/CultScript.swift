import Foundation

// What the Order says (HouseCult.swift). They're sinister to look at and
// ridiculous to talk to: a doorbell salesman, a jobsworth, a woman who
// takes omens from gravel, a man who hasn't sat down in nine years, a
// headmistress and a butler. What they're after is a taste of a child's
// blood, and the joke's that not one of them can keep it in: every line
// starts as something a reading group might say and ends up at a pulse, a
// pint or a thumb, and is hurriedly taken back (Andrew, 2026-12-03: "they
// can barely mask it... in a dark / humorous way"). Nothing here is
// frightening that isn't also silly, and nothing's worse than a pin: what
// they finally get is a drop each out of an egg cup, and it's horrible.
//
// After that it's all pickleball, and they're just as bad at keeping that in.
//
// Each of them has: what they say to a stranger, to one of their own, and
// about themselves and the Order; how they put a word, and what they say
// for it right, wrong, or asked for twice in a day; what they say to a
// grown-up; and then the same again for the club they've become: hello,
// the game itself, how they serve a word, win a point, lose one, and take
// the result. Then the story's own scenes, a line at a time.

enum CultScript {
    struct Voice {
        /// To somebody who isn't one of them yet.
        let stranger: [String]
        /// To one of their own.
        let robed: [String]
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
        /// Once it's pickleball: hello, and themselves and the game.
        let club: [String]
        let dinks: [String]
        /// A point's served: {word}. It's theirs ({Word}, {meaning}), or it's the kid's.
        let serve: [String]
        let fault: [String]
        let winner: [String]
        /// The game's the kid's, or it's theirs; and asked for twice in a day.
        let beaten: String
        let beat: String
        let played: String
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
        case "higgins": HouseVoice(pitch: 125, range: 2, pace: 1.2, size: 0.92)
        default: HouseVoice(pitch: 70, range: 2, pace: 1.5, size: 0.7, growl: 0.5, breath: 0.3, volume: 0.55)   // the High Hood
        }
    }

    static func voice(_ id: String) -> Voice { voices[id] ?? voices["wick"]! }

    private static let voices: [String: Voice] = [
        "wick": Voice(
            stranger: ["Friend! Have you a moment to talk about the Hum? And are you, at all, a child? No reason.",
                        "You look like somebody who's noticed the pipes. You look very\u{2026} healthy. Rosy. That's a compliment. It's only a compliment.",
                        "Don't be alarmed by the hood. It's mostly for warmth. Children are warm, I'm told. I wouldn't know. I'm asking."],
            robed: ["There you are! The Hum was asking after you. We ALL were. Have you been eating well? Iron? Lots of iron?",
                        "Nine hundred pamphlets, and you're the only child who came up the hill. We had a little party. You weren't invited. You were the theme.",
                        "He hums, friend. Mind that gravel. Don't graze a knee. Not out here. What a waste. Of a knee."],
            about: ["I was an ordinary man once. I sold doorbells. Then I joined the Order, for the Hum. Only the Hum. I didn't even read the back of the form.",
                        "We are the Order of the Hum. We meet in the south wing. There are biscuits. The biscuits are for you. To keep your strength up. You'll want your strength up.",
                        "I've given out nine hundred pamphlets. Eight hundred and ninety went to Dumpling. He's a dog. We've no interest in dogs. We checked.",
                        "Sir Reginald believes we're a reading group. We do read. Mostly the one chapter. The one about the Tasting. Have I said too much? I've said the right amount."],
            ask: ["A word, friend. The Hum likes a word. What does \u{201C}{word}\u{201D} mean? Take your time. Keep your pulse nice and steady.",
                        "Quick one, for the pamphlet: \u{201C}{word}.\u{201D} What's it mean?"],
            right: ["Truly spoken! Clever AND rosy. I'm writing \u{201C}clever\u{201D} on the pamphlet. Just \u{201C}clever\u{201D}.",
                        "Yes! That's one for the Hum. A brain like that takes a lot of blood to run, you know. It's just a fact I know."],
            wrong: ["Ooh. No. \u{201C}{Word}\u{201D} means {meaning}. Don't fret. Fretting's bad for the circulation. We care about your circulation.",
                        "Not quite: it's {meaning}. Don't worry. I got doorbells wrong for years."],
            again: "One word a day, friend. We mustn't tire you. Tired children go pale.",
            grown: ["A grown-up! The Hum isn't for the grown, I'm afraid. You're past your best. Spiritually. Pamphlet?",
                        "We're a reading group. Ask anybody. Your children are perfectly safe. I don't know why I said \u{201C}perfectly\u{201D}."],
            club: ["Friend! Have you a moment to talk about pickleball?",
                        "I've new pamphlets. HAVE YOU HEARD THE DINK? There's a paddle on the front. I drew it myself. It looks like a spade. It's a paddle.",
                        "Sorry again about the thumb. Is it better? Good. Game?"],
            dinks: ["A dink is a soft little shot that drops just over the net. It's the gentlest thing I've ever done on purpose.",
                        "I sold doorbells, then I was in a cult, and now I've a backhand. Life's long.",
                        "The bit by the net is called the Kitchen. You mustn't volley in it. Nobody knows why. At LAST: a mystery worth a hood."],
            serve: ["Zero, zero, start! I serve. What does \u{201C}{word}\u{201D} mean?",
                        "Here it comes, friend. Nice and soft. \u{201C}{word}\u{201D}: what's it mean?"],
            fault: ["Ooh. In the net. \u{201C}{Word}\u{201D} means {meaning}. My point. I'm sorry. I'm not sorry. I'm a bit sorry.",
                        "Out! It's {meaning}. Point to Wick!"],
            winner: ["Oh, lovely shot! Right past me. Your point.",
                        "Yes! I never saw it. I was looking at the pamphlet. Your point."],
            beaten: "Game to you! Beaten by a child. I've never been happier. I've been a lot thirstier.",
            beat: "Game to Wick! First thing I've won since the doorbell awards. Again tomorrow?",
            played: "One game a day, friend. My knees are forty-six."),
        "latch": Voice(
            stranger: ["Hall's for the robed.",
                        "No robe, no hall. I don't make the rules. I just stand in front of them. How much do you weigh? Roughly. In pints.",
                        "You can look at the door. Looking's free. I'm looking at you. That's free too."],
            robed: ["Robe. Good. In you go. Wipe your feet. Mind the step. Don't bleed on anything. Not yet. Not\u{2026} at all. Don't bleed at all.",
                        "Evening. It's always evening in there.",
                        "In or out. The draught gets at the candles. And you'll catch cold. Cold children are no good to anybody. Are sad. Cold children are sad."],
            about: ["I was a door once. Not really. But I've stood here so long it's hard to say.",
                        "Sir Reginald thinks we're a reading group. We do read. Mostly aloud. Mostly at night. Mostly the bit about the thumb.",
                        "Inside? Candles. Benches. A very clean table. I shouldn't have said about the table.",
                        "I do have a life outside the Order. Tuesdays. I don't talk about Tuesdays."],
            ask: ["Password. It changes daily. Today it's what \u{201C}{word}\u{201D} means.",
                        "Halt. \u{201C}{word}.\u{201D} Meaning. Then we'll see."],
            right: ["Correct. I've a little book of who's right. It's all you. Height, weight, how rosy. And the tallies.",
                        "That's it. Carry on. I'll carry on standing."],
            wrong: ["No. It's {meaning}. I don't make the words. I just stand in front of them.",
                        "Wrong. \u{201C}{Word}\u{201D}: {meaning}. Try me tomorrow. Get some sleep. Sleep's good for the blood. I read that. In a normal book."],
            again: "You've had today's. I only know the one.",
            grown: ["Parents' evening, is it. In you go. Touch nothing. Particularly the egg cup.",
                        "They're no trouble, your lot. One of them wiped their feet. I nearly wept. Lovely colour in their cheeks, too. I'm only saying what I saw."],
            club: ["Court's for the paddled. \u{2026}You've a paddle. In you go.",
                        "Eleven years I kept Tuesdays quiet. Now look. There's a ladder. Mother Cinder's ABOVE me on the ladder.",
                        "No robe, no\u{2026} no, robe's optional now. Trainers aren't."],
            dinks: ["Rules. Serve underarm. It bounces once each side before anybody volleys. Stay out of the Kitchen. I don't make the rules. I LOVE the rules.",
                        "It's called pickleball. There's no pickle. I checked. I stood in front of it.",
                        "I guard the net now. It's a lot like a door. Things try to get past you. Mostly they do."],
            serve: ["Password's a serve now. \u{201C}{word}.\u{201D} Meaning.",
                        "Halt. Zero, zero, start. \u{201C}{word}.\u{201D} What's it mean."],
            fault: ["Fault. It's {meaning}. My point. I don't make the points. I just stand behind them.",
                        "No. \u{201C}{Word}\u{201D}: {meaning}. Out."],
            winner: ["In. Your point. I've written it down.",
                        "Clean winner. Didn't move. I rarely do."],
            beaten: "Game. Yours. I'm not cross. I'm thinking about being cross.",
            beat: "Game. Mine. First time anything's got as far as me and stopped.",
            played: "You've had today's game. I've only the one in me."),
        "ember": Voice(
            stranger: ["A pigeon looked at me this morning. It KNEW. It said a child would come. It said \u{201C}plump.\u{201D} I'm almost sure it said \u{201C}plump.\u{201D}",
                        "Everything is a sign. That hedge. Your shoes. That little vein in your neck. Particularly that.",
                        "Don't step there. Or there. You'll trip. You'll graze something. And then where would we be. THRILLED. I mean: sorry for you."],
            robed: ["I counted the gravel. The number was good. It was your pulse. I counted that first. From over here. It's a gift.",
                        "The omens said somebody would come. They didn't say you'd be so small. Small is fine. Small is a starter. A START. Small is a start.",
                        "He hums! Did you see that cloud? It looked like an egg cup. Never mind. It's gone."],
            about: ["I see what's coming. Mostly it's weather. Sometimes it's a Tasting. Of\u{2026} tea. We have tea.",
                        "I counted the gravel once and got a different number. I didn't sleep for a week.",
                        "Before the Order I read tea leaves. They never said anything about children. This is much better.",
                        "The pigeon says the Tasting will be DELICIOUS. The pigeon's never been wrong. The pigeon's never been asked anything else."],
            ask: ["The gravel spelled a word this morning. \u{201C}{word}.\u{201D} What does it MEAN?",
                        "A crow said \u{201C}{word}\u{201D} at me. Tell me what it means. Quickly. Don't get out of breath. Actually, do. It brings the colour up."],
            right: ["YES. I knew it. I knew the crow knew.",
                        "Truly spoken. The omens are good. You've gone a lovely pink. That's a good omen too."],
            wrong: ["No! It means {meaning}! Oh, that's a bad sign. You've gone pale. Don't go pale! Think of something embarrassing!",
                        "It's {meaning}. The pigeon will hear of this."],
            again: "One omen a day. More, and the hedge gets ideas.",
            grown: ["A parent. The gravel said you'd come. It didn't say whether you'd bring any more children. Did you? No reason.",
                        "Your shoes are a good sign. Sensible. Your children have sensible shoes too. And such good colour."],
            club: ["A pigeon looked at me this morning. It said \u{201C}third shot drop.\u{201D} I've no idea what it meant. I did one anyway.",
                        "The omens were WRONG about the blood. I've had words with the pigeon. It's very sorry. It suggested doubles.",
                        "Everything is a sign. That net. Your grip. Particularly your grip. It's wrong. It's a good omen, though."],
            dinks: ["I read the bounce now. Every bounce means something. Mostly it means the ball's coming back.",
                        "The ball's full of holes. I counted them. Then I counted them again and got a different number. I didn't sleep for a week. It was wonderful.",
                        "I asked the gravel who'd top the club ladder. It said \u{201C}gravel.\u{201D} It isn't even on the ladder."],
            serve: ["The omens say you'll miss this. \u{201C}{word}.\u{201D} What does it MEAN?",
                        "A crow said \u{201C}{word}\u{201D} at me, mid-serve. Tell me what it means. Quickly, it's bouncing."],
            fault: ["OUT! It means {meaning}! I knew it. I knew the crow knew. My point.",
                        "Into the net! It's {meaning}. The pigeon saw that."],
            winner: ["YES. No. That's YOUR point. The omens didn't mention that.",
                        "Past me! I foresaw it. I just didn't foresee it in time."],
            beaten: "You've won. The gravel said you would. I didn't believe it. I've apologised to the gravel.",
            beat: "I WON. Not one omen said so. I'm going to stop asking them. No, I'm not.",
            played: "One game a day. More, and the net gets ideas."),
        "tallow": Voice(
            stranger: ["Mm? Oh. Hello. Don't blow. You've strong lungs. Strong heart too, I'd think. Thumping away in there. Lovely.",
                        "This candle's been lit for nine years. I haven't sat down in nine years. They said there'd be a drink at the end of it. A small one. I think about it a lot.",
                        "Hum with me. No. Quieter. No. That's breathing. Keep doing that. That one's important."],
            robed: ["Oh. It's you. Good. You're still\u{2026} full. Good. Stay full.",
                        "He hums. I'd bow, but, candle.",
                        "I dreamed I sat down. There was a chair. And a little cup. I don't know what was in the cup. I do know. Never mind."],
            about: ["If it goes out, something happens. Nobody remembers what. That's the frightening part. Well. One of them.",
                        "I sneezed in the nave once. Seven candles. Mother Cinder still brings it up. At meals. We don't have many meals. We're saving ourselves.",
                        "I'm so tired the tiredness has gone round and become a sort of calm.",
                        "I'm not thirsty. Who said thirsty. I said tired. They sound alike when you're this thirsty."],
            ask: ["Mm? Oh. A word. \u{201C}{word}.\u{201D} What's it mean? Slowly. I'm very tired.",
                        "The candle wants to know what \u{201C}{word}\u{201D} means. I just hold it."],
            right: ["Yes. Good. The flame went up a bit. So did your colour. I notice colour now. It's a hobby.",
                        "That's right. I'd clap, but, candle."],
            wrong: ["No\u{2026} it's {meaning}. The flame dipped. Don't do that again. I can't relight it.",
                        "Mm. \u{201C}{Word}\u{201D} means {meaning}. Never mind. Very little matters when you're this tired."],
            again: "One a day. I can only stay awake for the one.",
            grown: ["A grown-up. You look tired. No. I look tired. You look\u{2026} finished. No offence. We like them younger. As members.",
                        "Is it bedtime? For anybody? I'd take anybody's."],
            club: ["I play with the candle in my other hand. It's still lit. Nine years, and now a pickleball career.",
                        "They let me sit down between games. On a BENCH. I cried a bit. Then I served.",
                        "Oh. It's you. Good. Hold this. No. Don't. Hold a paddle. That one's yours."],
            dinks: ["They call a soft shot a dink. Everything I do is a dink. I haven't the strength for anything else. I'm told I'm a natural.",
                        "Nine years waiting for one sip, and it tasted like a spoon. Then somebody handed me a paddle. I've not been tired since. That's a lie. But I've not minded.",
                        "If the candle goes out mid-rally, we play the point again. It's in the club rules now. Rule one."],
            serve: ["Mm? Oh. My serve. \u{201C}{word}.\u{201D} What's it mean? Slowly. It's a slow serve.",
                        "The candle wants to know what \u{201C}{word}\u{201D} means. I'm only serving."],
            fault: ["No\u{2026} it's {meaning}. That was out. My point. I'd cheer, but, candle.",
                        "Mm. \u{201C}{Word}\u{201D} means {meaning}. In the net. Never mind. My point, though."],
            winner: ["Oh. That went past. Your point. The flame went up a bit.",
                        "Good shot. I'd have run for it. In another life."],
            beaten: "You've won. Good. I can sit down now. That's what losing's for.",
            beat: "I won. I've never won anything. I'm going to have a sit and think about it.",
            played: "One game a day. I can only stay awake for the one."),
        "moth": Voice(
            stranger: ["(whispering) You can see me? Most can't. I can see you. I can see your pulse, from here. It's very good.",
                        "(whispering) Shh. The lawn's listening. It says you're the first child up the drive in eleven years. It says \u{201C}finally.\u{201D} That's the lawn talking.",
                        "(whispering) I walk the edge, so the hill knows where it stops. And so nobody small wanders off. Before."],
            robed: ["(whispering) He hums.",
                        "(whispering) I saw you come up the drive. I see everybody come up the drive. You're the only one I've followed.",
                        "(whispering) The lawn likes you. It asked what type you were. I said \u{201C}a child.\u{201D} It said \u{201C}no: what TYPE.\u{201D} I changed the subject."],
            about: ["(whispering) I used to be afraid of the dark. Now the dark and I have an arrangement. It gets first sip. First LOOK. First look.",
                        "(whispering) There's something under this hill. It isn't moles. I asked the moles.",
                        "(whispering) I talk like this because I once said what we're really for out loud, and a window cracked. It might have been a pigeon.",
                        "(whispering) We don't bite. I want that understood. There's a pin. It's very small. I've said nothing."],
            ask: ["(whispering) The lawn wants a word. \u{201C}{word}.\u{201D} What does it mean? Quietly.",
                        "(whispering) \u{201C}{word}.\u{201D} Tell me what it means. Don't let the hedge hear."],
            right: ["(whispering) Yes. Truly. The grass leaned in. So did I. Sorry.",
                        "(whispering) That's right. I'll tell the dark. It'll be pleased. It's been so patient."],
            wrong: ["(whispering) No. It means {meaning}. Shh. We'll say no more about it.",
                        "(whispering) It's {meaning}. The lawn heard. The lawn forgives. Mostly."],
            again: "(whispering) One a day. Any more and I'd have to talk louder.",
            grown: ["(whispering) A parent. Walk on the path, please. The lawn's had a day.",
                        "(whispering) Your children tread very quietly. I approve of them. I'd know them anywhere. By the pulse."],
            club: ["(whispering) Zero, zero, two.",
                        "(whispering) I call the score like this and nobody ever hears it. I've won four games nobody knows about.",
                        "(whispering) The lawn's upset about the court. I've told it: it's a hard surface or nothing. It's stopped talking to me. It's lovely."],
            dinks: ["(whispering) The Kitchen is the bit by the net. You don't volley in the Kitchen. I stand in it when nobody's looking. Nobody's ever looking.",
                        "(whispering) My serve is so quiet it's been called a rumour.",
                        "(whispering) The dark wanted the blood. I told it how it tasted. It's taken up badminton."],
            serve: ["(whispering) My serve. \u{201C}{word}.\u{201D} What does it mean? Quietly.",
                        "(whispering) \u{201C}{word}.\u{201D} Tell me what it means. Don't let the net hear."],
            fault: ["(whispering) Out. It means {meaning}. My point. Shh.",
                        "(whispering) No. It's {meaning}. The ball's in the hedge. The hedge is keeping it."],
            winner: ["(whispering) Oh. Yours. I didn't hear it go past. Nobody does that to ME.",
                        "(whispering) Your point. The grass would've leaned in. If there were grass."],
            beaten: "(whispering) You've won. I'll tell the dark. It had money on you.",
            beat: "(whispering) I won. Don't tell anybody. They won't believe you. They don't know I play.",
            played: "(whispering) One game a day. Any more and I'd be seen."),
        "quill": Voice(
            stranger: ["Shh. I'm writing down everything the hydrant says. And everybody who walks past it. And how old they look. And how pink.",
                        "Don't mind me. I'm only birdwatching. That's a child. You're a child. I'm putting \u{201C}robin.\u{201D}",
                        "Stand there a moment. In the light. Lovely. \u{201C}Colour: excellent.\u{201D} That's a note about the weather."],
            robed: ["He hums! And I've got it all down. Look. No, don't look, it's forty notebooks. Thirty-nine are about you.",
                        "You're in the notebook, you know. \u{201C}A short figure approached. Well fed.\u{201D} That's you.",
                        "Yesterday you had an apple. I wrote it down. Apples are good. We're all very pleased about the apple."],
            about: ["I've filled forty notebooks. One is the hydrant. He screams a lot. He's a good cover. He's a good STORY. I write stories.",
                        "We chose this spot because every child in town walks past it. And for the hydrant. Mostly the hydrant. Write that down. I'll write that down.",
                        "He thinks I'm a traffic cone. Mother Cinder thinks I'm behind on my figures. Thirty children a day pass here. Nought come up the hill. Till you.",
                        "I've a column for \u{201C}would follow a biscuit.\u{201D} You've a tick in it."],
            ask: ["Quick, while he's between screams: what does \u{201C}{word}\u{201D} mean? I need it for your file. THE file. A file.",
                        "He said \u{201C}{word}\u{201D} yesterday. Or \u{201C}glub.\u{201D} What would \u{201C}{word}\u{201D} mean?"],
            right: ["Truly spoken. Into the notebook you go. \u{201C}Sharp. Good circulation to the brain.\u{201D}",
                        "Yes! That's what I thought he meant. Probably. He was gargling."],
            wrong: ["No, it's {meaning}. I'll put you down as a footnote.",
                        "It means {meaning}, I'm afraid. I've written \u{201C}the visitor was wrong, but stayed a healthy colour.\u{201D} In ink."],
            again: "I've only room for one of your words a day. The rest of the page is your measurements.",
            grown: ["A parent. He's fine. He's screaming, but that's his fine.",
                        "I'm birdwatching. Your two are in here as \u{201C}a pair of robins.\u{201D} Lovely plump robins."],
            club: ["I keep score now. Forty notebooks of it. Brother Latch has lost three hundred and six games. I've written each one out in full.",
                        "I didn't burn the notebook about your thumb. I filed it, under \u{201C}regrets.\u{201D} It's a thin file. It's just that.",
                        "He screamed \u{201C}out!\u{201D} this morning. He was having a crisis. I gave the point anyway."],
            dinks: ["I've still a column for \u{201C}would follow a biscuit.\u{201D} It's all hoods now. Every one of them. Straight to the clubhouse.",
                        "The score has three numbers. Yours, mine, and one nobody can explain. I love it. I've given it its own notebook.",
                        "I umpire from here. I can't see the court from here. Nobody's complained. I wrote that down."],
            serve: ["Quick, while he's between screams: I'm serving. What does \u{201C}{word}\u{201D} mean?",
                        "For the scorebook: \u{201C}{word}.\u{201D} What's it mean?"],
            fault: ["Out. It's {meaning}. I've written \u{201C}the visitor was wrong.\u{201D} Point to me. In ink.",
                        "No: \u{201C}{Word}\u{201D} means {meaning}. Fault. I'll put it down as a footnote."],
            winner: ["Your point. Into the notebook. Page nine thousand and four.",
                        "In! I've written \u{201C}unreturnable.\u{201D} I had to look up how to spell it."],
            beaten: "Game to you. I've written it down. I've underlined it. I've never underlined anything about Brother Latch.",
            beat: "Game to me! I'm writing that on the cover.",
            played: "I've only room for one of your games a day. The rest of the page is Brother Latch losing."),
        "cinder": Voice(
            stranger: ["You shouldn't be in here."],
            robed: ["Stand up straight. It helps the blood get round. The HUM. It helps the Hum get round.",
                        "This is the Long Hall. Those are the benches. That is the smell. That, at the far end, is none of your business until it's entirely your business.",
                        "He hums. Say it back. \u{201C}He hums indeed.\u{201D} Good. Have you had breakfast? Eat breakfast. I won't have you thin."],
            about: ["I keep the Hall. Somebody has to. Brother Tallow can't be trusted near a draught.",
                        "I was a headmistress. Four hundred children, every day, for thirty years. I never once\u{2026} I was a professional. I retired, and THEN I joined. In that order.",
                        "The screen at the far end is the Sanctum's. Keepers only. Don't look at it like that. It's a table and a cup. I've said too much. Ten laps of the nave.",
                        "We are not monsters. There's a rota, a clean cloth, and a biscuit after. Monsters don't do a biscuit after."],
            ask: ["Stand straight. \u{201C}{word}.\u{201D} What does it mean? Don't mumble.",
                        "A Novice knows their words. \u{201C}{word}\u{201D}: what does it mean?"],
            right: ["Correct. Don't look pleased. Pleased is for Acolytes. You may look healthy. Keep that up.",
                        "Truly spoken. I shall consider smiling."],
            wrong: ["No. It means {meaning}. Write it on your hood. On the inside.",
                        "Wrong. \u{201C}{Word}\u{201D} means {meaning}. Again tomorrow, and stand up straighter. And drink some water. You look a pint short. Of water."],
            again: "One word a day. Discipline.",
            grown: ["A parent. Good. Sit. Not there. There. Your child's posture is improving. And they're eating well, I see. Good. GOOD.",
                        "We set no homework. We ask only that they arrive rested, fed, and with everything they came with."],
            club: ["Stand up straight. Knees bent. Paddle up. No: that's a wave. I said PADDLE UP.",
                        "Eleven years of vigils for an egg cup of disappointment. I don't dwell on it. I've a ladder to run. I'm top of it. That's a coincidence.",
                        "This is the court. Those are the lines. That is the Kitchen. You'll stay out of one of them."],
            dinks: ["I was a headmistress. I thought nothing would ever need me to blow a whistle again. I was wrong. I have two whistles now.",
                        "The Kitchen is seven feet either side of the net. Nobody volleys in my Kitchen. I had a sign made. I had four made.",
                        "There's a rota. Courts, balls, oranges at half time. There's no half time. There are still oranges. Discipline."],
            serve: ["Stand straight. Zero, zero, start. \u{201C}{word}.\u{201D} What does it mean? Don't mumble.",
                        "A Life Member knows their words. \u{201C}{word}\u{201D}: what does it mean?"],
            fault: ["Out. It means {meaning}. My point. Write it on your paddle. On the back.",
                        "Fault. \u{201C}{Word}\u{201D} means {meaning}. Feet! It's always feet."],
            winner: ["In. Your point. Don't look pleased. Pleased is for after.",
                        "Good. Again. I mean: your point. Then again."],
            beaten: "Game to you. I shall move you up the ladder. One rung. I'll be watching the rung.",
            beat: "Game to me. As expected. Shake hands. Firmer. THAT'S a handshake.",
            played: "One game a day. Discipline. And I've the oranges to cut."),
        "vellum": Voice(
            stranger: ["Don't touch the Book."],
            robed: ["Don't breathe on it. Don't bleed on it. Nobody's asked you to bleed. Yet. Ever. Nobody's asked.",
                        "The Book of Drips. Four thousand pages. I've read it twice. It gets very specific round chapter nine.",
                        "He hums. Softly, softly. The pages are asleep. Are you sleeping well? You should. Page eleven: \u{201C}the Keeper shall be well rested.\u{201D}"],
            about: ["It's called the Book of Drips. After the Hum. The pipes. They drip. That's the whole reason. Don't read chapter nine.",
                        "Chapter nine is mostly recipes. NOT recipes. Ceremonies. With quantities.",
                        "I haven't slept since the pages blew away. They were the last three. The ones that say how it's done. Without them we'd just be nine people standing round a child. Which would be odd.",
                        "The Book says it will be \u{201C}sweet as summer.\u{201D} I've underlined it. Everybody's underlined it. The page is mostly underline."],
            ask: ["It's in the Book, page two thousand and six: \u{201C}{word}.\u{201D} What does it mean? Don't breathe on the page.",
                        "A word from the Book. \u{201C}{word}.\u{201D} Its meaning, please. Softly."],
            right: ["Truly spoken. The Book turned a page on its own. It does that when it's happy. Or hungry.",
                        "Yes. Precisely. I may sleep tonight."],
            wrong: ["No, no. It means {meaning}. The Book felt that. I felt the Book feel it.",
                        "\u{201C}{Word}\u{201D} means {meaning}. I'll have to air the pages now."],
            again: "One word from the Book a day. It tires easily. So do I.",
            grown: ["A parent. You may look at the Book. From there. Further. Lovely. Not chapter nine.",
                        "Your child returned a page with jam on it. It WAS jam. We tested it. We were so disappointed. PLEASED. It was jam."],
            club: ["I've had to add a chapter. It's called \u{201C}The Kitchen.\u{201D} It's the best one. Nobody's opened in it.",
                        "The Book said \u{201C}sweet as summer.\u{201D} The Book has never been so wrong. I've written SEE ERRATA across chapter nine. The errata is the rules of pickleball.",
                        "Softly, softly. The net's asleep. No. It's a net. I keep forgetting. I slept, you know. Eight hours."],
            dinks: ["I'm writing the Book of Dinks. Forty pages so far. Thirty-nine are the scoring.",
                        "Scholars disagree on why it's called pickleball. I'm the scholars. One of me says there was a dog.",
                        "The rules fit on one page. ONE. I've read it four thousand times. It's the same every time. I can't tell you the peace."],
            serve: ["It's in the rules, page one: I serve. \u{201C}{word}.\u{201D} What does it mean? Don't breathe on the ball.",
                        "A word from the Book of Dinks. \u{201C}{word}.\u{201D} Its meaning, please. Softly."],
            fault: ["No, no. It means {meaning}. Out. The Book felt that. My point.",
                        "\u{201C}{Word}\u{201D} means {meaning}. Into the net. I'll have to air the ball now."],
            winner: ["Oh! Past me. Your point. I'll write it in. In gold. It'll run.",
                        "Yes. Precisely on the line. I may sleep tonight. I will anyway. I sleep now."],
            beaten: "Game to you. You're in the Book of Dinks. Page forty-one. I did you in gold. It ran.",
            beat: "Game to me. I shall write it up. With flourishes.",
            played: "One game a day. The ball tires easily. So do I."),
        // The High Hood: capitals under the hood, and a butler again once it's down, which it is from the Tasting on.
        "hood": Voice(
            stranger: ["YOU ARE NOT A KEEPER. YOU ARE, HOWEVER, A CHILD. ONE NOTES IT. ONE NOTES IT WITH INTEREST."],
            robed: ["KEEPER. CLOSER. NO. TOO CLOSE. ONE CAN HEAR YOUR HEART. IT IS DISTRACTING. THERE.",
                        "THE HUM HAS SPOKEN OF YOU. IT SAID \u{201C}MMMMM.\u{201D} ONE AGREED.",
                        "HE HUMS."],
            about: ["THE ELDER VALVE GOES DOWN A VERY LONG WAY. IT IS WHAT WE WORSHIP. OFFICIALLY.",
                        "THE CHALICE ON THE PLINTH IS AN EGG CUP. ONE DOES NOT WISH TO DISCUSS WHY IT IS SO SMALL. WE ARE NOT GREEDY.",
                        "THE MILK IS FOR AFTER. DO NOT ASK AFTER WHAT."],
            ask: ["A WORD. \u{201C}{word}.\u{201D} WHAT DOES IT MEAN.",
                        "THE HUM ASKS: \u{201C}{word}.\u{201D} ITS MEANING."],
            right: ["TRULY SPOKEN. (He nods. The hood takes a moment to follow.)",
                        "CORRECT. THE HUM IS PLEASED. ONE IS ALSO PLEASED. ONE IS ALSO PECKISH. IGNORE THAT."],
            wrong: ["NO. IT MEANS {meaning}. THE HUM FORGIVES. ONE IS LESS SURE.",
                        "INCORRECT. IT MEANS {meaning}. DO BETTER. PLEASE."],
            again: "ONE WORD A DAY. EVEN THE HUM RESTS.",
            grown: ["A PARENT. WELCOME TO THE READING GROUP. (A pause.) WE ARE CURRENTLY READING.",
                        "YOUR CHILDREN ARE A CREDIT TO YOU. THE HUM SAYS SO. IT SAID \u{201C}MMMMM.\u{201D} IT ALWAYS SAYS THAT. ABOUT CHILDREN."],
            club: ["One has had the pool drained. Sir Reginald asked where it had gone. One said \u{201C}evaporation.\u{201D} He said \u{201C}quite right.\u{201D}",
                        "One finds the dink restful. One has waited thirty years for a pursuit with less admin than a cult.",
                        "Ah. The Life Member. One trusts the thumb has mended. One has not forgiven oneself. One has, however, booked a court."],
            dinks: ["Thirty years one has polished Sir Reginald's silver. One's backhand is, consequently, formidable.",
                        "Sir Reginald believes we are still a reading group. We have read the rules. One feels that covers it.",
                        "One apologises again for the egg cup. It was Sir Reginald's. It has been washed. Twice. He has since had an egg in it."],
            serve: ["One's serve, if you'd be so kind. \u{201C}{word}.\u{201D} Its meaning?",
                        "Zero, zero, start. One would like to know what \u{201C}{word}\u{201D} means. So, frankly, would the ball."],
            fault: ["Not quite. It means {meaning}. One's point, one is afraid.",
                        "\u{201C}{Word}\u{201D} means {meaning}. Out, by a whisker. One must tell Sister Quill. It's the rules."],
            winner: ["Well played. Your point. One is quietly delighted.",
                        "Quite unreturnable. One shall mention it to the ladder."],
            beaten: "Game to you. One has not been so soundly beaten since Sir Reginald's mother took up croquet.",
            beat: "Game to one. One takes no pleasure in it. One takes a little.",
            played: "One game a day. One must also do the silver."),
    ]

    // MARK: The story

    /// The pamphlet, as it reads.
    static let pamphlet = "HAVE YOU HEARD THE HUM?\nIt is under your street. It is under your bed. It has always been there.\nCome up the hill and hum with us. CHILDREN ESPECIALLY WELCOME. (Children only, really.)\nSoon: THE TASTING. Refreshments will be (crossed out: you) provided.\n\u{2014} The Order of the Hum. The big place, the south wing. Thursdays, and all other days."

    static let takePamphlet = [
        Line(who: "wick", text: "Take a pamphlet. It's free. Everything's free. We want nothing from you. Nothing you'd miss."),
        Line(who: nil, text: pamphlet, reply: "Take it"),
    ]

    static let pamphletTaken = "Show it to somebody. Anybody. Not Dumpling. And do come back. Bring yourself. All of yourself."

    /// Tuttles is shown the pamphlet.
    static let shown = [
        Line(who: "tuttles", text: "What's that. Paper. I can't hold paper. I've no hands. I've an outlet. Hold it up.", reply: "Hold it up"),
        Line(who: "tuttles", text: "\u{201C}HAVE YOU HEARD THE HUM.\u{201D} Heard it? I AM the hum. It's my pipes. They've made a religion out of my plumbing and nobody ASKED me."),
        Line(who: "tuttles", text: "\u{201C}Children especially welcome. Children only, really.\u{201D} Why only. What's wrong with a hydrant. I'm not offended. I'm asking."),
        Line(who: "tuttles", text: "\u{201C}Soon: the Tasting. Refreshments will be\u{2026}\u{201D} Something's crossed out. It says YOU. It says the refreshments will be YOU.", reply: "I'll find out what it means"),
        Line(who: "tuttles", text: "Yes. No. YES. Get up that hill. Put on a hood. Find out what the Tasting is. And if they give you a biscuit, ask what it's FOR. I'd go myself. I'm bolted."),
    ]

    static let sentUp = "GO. And keep your sleeves down. I don't know why. It feels right."
    static let tuttlesSees = "You've got something. In your pocket. It's got a child on. It's got an ARROW pointing at the child. Why's it got an arrow."

    static let noRobeYet = "The robe's for those who've spoken truly. Three words. Any hood will hear one from you: one each, a day. Then come back to me. Do come back. Nobody's ever come back."

    static let robe = [
        Line(who: "wick", text: "Three words, truly spoken. And you came BACK. Nobody comes back. I've told the others. Sister Ember had to sit down."),
        Line(who: "wick", text: "Here: a robe. One size. Oh, you're so SMALL in it. Small is good. The hood goes up. No. Other way. There. Oh, that's sinister. That's lovely.", reply: "Put it on"),
        Line(who: "wick", text: "You're a Novice of the Order of the Hum. Brother Latch will let you into the Long Hall now. Tell him Wick sent you. He'll weigh you. He'll say he's not weighing you."),
    ]

    static let candlesTask = [
        Line(who: "cinder", text: "A Novice. A real one. Turn round. Let me look at you. Good colour. Good\u{2026} attendance. I've work for you."),
        Line(who: "cinder", text: "The seven candles of the nave have gone out. Brother Tallow sneezed. Light them. All seven. It wants to be warm in here. Things run better warm. Halls. Halls run better warm."),
    ]

    static let candlesNudge = "Well? They won't light themselves. I've asked them."

    static func candle(_ lit: Int) -> String {
        switch lit {
        case 1: "It lights. The hall's a little less dark, and a little more red."
        case 2: "Two. Somewhere behind you, Mother Cinder says \u{201C}hm.\u{201D} She's looking at your wrists. She stops when you turn."
        case 3: "Three. The shadows on the wall are all wearing hoods. They're all leaning your way."
        case 4: "Four. Under the floor, very low, something hums. Nobody's listening to it. They're all listening to you."
        case 5: "Five. It's getting warm. Somebody says \u{201C}lovely and warm,\u{201D} and somebody else says \u{201C}shh.\u{201D}"
        case 6: "Six. The last one's looking at you. So's everybody else."
        default: "Seven. The nave can see itself again. At the far end, behind the screen, there's a table with a very clean cloth on it."
        }
    }

    static let vigilNotYet = "The Vigil's kept by a Novice who's lit the seven candles and said eight words truly. You've not done both. I've counted. Twice. I count everything about you."
    static let vigil = Line(who: "cinder", text: "Kneel. No. The other knee. Gently: don't graze it. The Vigil is three words. Say two of them truly and you'll be an Acolyte by supper. YOUR supper. We've none planned.", reply: "Begin the Vigil")
    static let vigilPassed = [
        Line(who: "cinder", text: "Truly kept. Rise, Acolyte. Slower. It's a ceremony, not a bus. And you'll go dizzy. We need you not dizzy."),
        Line(who: "cinder", text: "Brother Vellum has need of you, at the lectern. He's lost something. He'll tell you he hasn't slept. He'll tell you several times."),
    ]

    static let pagesTask = [
        Line(who: "vellum", text: "The Book of Drips. Four thousand pages. Three are missing. They blew out of the window in the night. I have not slept."),
        Line(who: "vellum", text: "One went toward the park. One toward the museum. And one, I'm told, has gone to the seaside, which is typical."),
        Line(who: "vellum", text: "They're the last three pages. The ones about the Tasting. Bring them back. Don't read them. They're about you. NOT about you. About a Keeper. Any Keeper."),
    ]

    static let pagesNudge = "The park. The museum. The seaside. I'd go myself, but the Book frets when I'm out."

    /// What each lost page says.
    static func page(_ id: String) -> String {
        switch id {
        case "park": "\u{2026}and on the Night of the Tasting a KEEPER shall be brought behind the screen. And the Keeper must be a CHILD, for the grown have gone off, as milk does\u{2026}"
        case "museum": "\u{2026}and the hoods shall gather round, all nine, and the gate shall be SHUT, lest the Keeper wander off, as Keepers surely would, if there had ever been one\u{2026}"
        default: "\u{2026}and from the Keeper's thumb, a THIMBLE. No more: we are not animals. And it shall be sweet as summer, and all shall say \u{201C}mmm.\u{201D} (Here there's a smudge. Somebody's written IT IS JAM beside it. Twice.)"
        }
    }

    static let pagesAll = "That's all three. Brother Vellum will want them. You've read them. You know you have."
    static let readingNotYet = "The Reading wants all three pages back in the Book, and fifteen words said truly. Not before. The Book can tell. It goes clammy."
    static let reading = Line(who: "vellum", text: "All three. Oh. Oh, that's better. You didn't read them. You did. You've gone a colour. It suits you. Read with me: three words from the Book. Two said truly, and the screen's open to you.", reply: "Begin the Reading")
    static let readingPassed = [
        Line(who: "vellum", text: "Truly read. You're a Keeper. There's never been one. We've never kept one. HAD one. I've written you in. In red. Ink. Red ink."),
        Line(who: "vellum", text: "The gate in the screen will open for you now. The High Hood's behind it. So's the table. Don't look at the table. Or do. It's very clean."),
    ]

    static let lastNotYet = "THE HUM WANTS TWENTY-FOUR WORDS SAID TRULY BEFORE THE TASTING. YOU HAVE {n}. ONE IS COUNTING. WE ARE ALL COUNTING. THERE IS A CHART."
    static let last = Line(who: "hood", text: "KEEPER. TWENTY-FOUR WORDS, TRULY SAID. THEN THE LAST QUESTION. IT IS THREE QUESTIONS. AND AFTER THAT, ONE PROMISES, NOTHING WHATEVER WILL HAPPEN.", reply: "Hear the Last Question")
    /// The Last Question's answered.
    static let lastPassed = [
        Line(who: "hood", text: "YOU HAVE SPOKEN TRULY. YOU ARE READY. ONE MEANS: WELL DONE."),
        Line(who: "hood", text: "ON THE PLINTH THERE IS A CHALICE. FETCH IT. THAT IS ALL. FETCH THE SMALL CUP, AND THEN YOU MAY GO HOME. PROBABLY."),
    ]

    /// The Tasting. The Chalice is lifted, and the gate shuts: caught.
    static let captured = [
        Line(who: nil, text: "You lift the Chalice. It's an egg cup. Behind you, the gate in the screen shuts with a clang. You didn't touch it.", reply: "Turn round"),
        Line(who: nil, text: "The candles go out. All of them, at once. It's dark, and the dark is breathing."),
        Line(who: nil, text: "One candle comes back. There are nine hoods round you now. You didn't hear a single one of them come in.", reply: "\u{2026}Hello?"),
        Line(who: "hood", text: "KEEPER. THE HUM WAS NEVER THE POINT. YOU KNEW THAT. YOU HAVE A FACE THAT KNEW THAT."),
        Line(who: nil, text: "They're humming. It isn't a tune. It's one word, over and over, and it's getting faster. The word is \u{201C}finally.\u{201D}"),
    ]

    static let thumb = "Hold out your thumb. Stand up straight. It's a clean pin. I boiled it myself."
    static let noWayOut = "Gate's shut. I'm in front of it. It's what I do. \u{2026}Sorry. I am sorry. Thumb, please."

    /// The thumb, the egg cup, and what they make of it.
    static let tasting = [
        Line(who: nil, text: "A pin. One prick. You've had worse off a rosebush. One drop goes into the egg cup, and then eight more, because there are nine of them and Mother Cinder is strict about turns."),
        Line(who: nil, text: "The egg cup goes round the ring. Each hood lifts it into the dark where a face should be. There's a very small sound. Nine times."),
        Line(who: nil, text: "Then nothing. For quite a long while."),
        Line(who: "wick", text: "\u{2026}Hm."),
        Line(who: "ember", text: "Is it\u{2026} meant to taste of coins?"),
        Line(who: "tallow", text: "It's warm. Nobody said it would be warm."),
        Line(who: "latch", text: "I've had better gravy."),
        Line(who: "cinder", text: "Eleven years. ELEVEN YEARS I have kept that hall. For that. It's like licking a railing."),
        Line(who: "moth", text: "(whispering) I'd like some milk now, please."),
        Line(who: "vellum", text: "The Book said \u{201C}sweet as summer.\u{201D} The Book has a great deal to answer for."),
        Line(who: nil, text: "The High Hood takes his hood down, to wipe his tongue on it. It's Higgins. Sir Reginald's butler.", reply: "Higgins?!"),
        Line(who: "higgins", text: "One has rather built this up. Eleven years. One apologises to everybody. Chiefly to the thumb."),
        Line(who: "higgins", text: "One would be obliged if you didn't mention this to Sir Reginald. He believes we're a reading group. One would hate him to learn we're not even a good cult."),
        Line(who: nil, text: "Nobody knows what to do next. Nine hoods stand round an egg cup. Somebody coughs."),
        Line(who: "latch", text: "\u{2026}I play a bit of pickleball. Tuesdays. Down the leisure centre. I've never said."),
        Line(who: "ember", text: "What's pickleball?"),
        Line(who: "latch", text: "It's like tennis, only smaller, and slower, and everybody's kind, and there's a part of the court called the Kitchen that you mustn't go in."),
        Line(who: nil, text: "Every hood in the room turns to look at him. It's the look they used to give you."),
        Line(who: "cinder", text: "\u{2026}Is there a rota?"),
        Line(who: "latch", text: "There's SO much rota."),
        Line(who: "higgins", text: "Sir Reginald has a swimming pool he has never once swum in. One could have it drained by Thursday."),
    ]

    static let letGo = "The gate opens. You're given a plaster with dinosaurs on, a glass of milk, a biscuit, and a card that says SORRY, signed by all nine of them. Brother Tallow has drawn a candle on his."
    static let notBuiltYet = "The court's not ready. Thursday. And somebody's waiting to hear about your thumb. He's bolted. He can't come to you."

    /// At the hydrant, with a plaster on.
    static let tuttlesAsks = "You're back. You've a plaster. It's got DINOSAURS on. What did they DO to you."
    static let told = [
        Line(who: "tuttles", text: "They DRANK it? Out of an EGG CUP? Your actual blood? \u{2026}And?", reply: "They didn't like it"),
        Line(who: "tuttles", text: "They didn't LIKE it? I'm offended. On your behalf. You've lovely blood. I assume. I've only got water. Nobody's ever wanted mine."),
        Line(who: "tuttles", text: "So there's no Hum. It was pipes. MY pipes. I've been worshipped by accident and you've been drunk on purpose. I don't know which of us should be more upset. Me. It's me."),
        Line(who: nil, text: "Up on the hill there's a noise like the biggest bath in the world being let out.", reply: "That'll be the pool"),
        Line(who: "tuttles", text: "They're draining it? For WHAT. Pickle. Ball. Is it a pickle or is it a ball. And where do you think a pool GOES when it's drained. Downhill. I'm the bottom of the hill. I'm ALWAYS the bottom of the hill."),
    ]

    static let drained = "Water comes down the gutter, round your shoes and away past Tuttles, who screams at it. Up at the big place, somebody's painting white lines."

    // MARK: Pickleball

    /// The club's board, by the court: its ladder, and how they've done on it.
    static func board(wins: Int) -> String {
        "THE ORDER OF THE DINK (formerly of the Hum). Club ladder: 1. Mother Cinder. 2. Higgins. 3. Sister Moth (unconfirmed). 4. Sister Ember. 5. Brother Vellum. 6. Sister Quill. 7. Brother Wick. 8. Brother Tallow (seated). 9. Brother Latch. 10. The Elder Valve."
            + (wins > 0 ? "\nAnd chalked across the top, with a ruler: LIFE MEMBER, \(wins) WIN\(wins == 1 ? "" : "S")." : "\nAnd chalked across the top, with a ruler: LIFE MEMBER, NO WINS YET. COME AND GET ONE.")
    }

    static let noWords = "Learn a few words in Vocab first. I can't serve at nothing."
    static let draw = "That's the last ball. It's gone in the hedge. We'll call it a draw. The hedge is keeping it."
    static let grownClub = ["We've given up the other thing. It's pickleball now. Do you play? You're not too old for THAT.",
                            "Your child has a lovely forehand. And lovely manners. And was, we're sorry to say, not at all delicious."]

    /// What the Book of Drips says today, at the lectern: Sister Quill's page from the turning circle (the day's
    /// crisis, which is her cover), and a verse from chapter nine. Once it's pickleball, it's shut.
    static func reading(crisis: String, day: Int, ended: Bool = false) -> String {
        if ended { return "The Book of Drips is shut. On top of it is one laminated page: the rules of pickleball. Brother Vellum's underlined \u{201C}the Kitchen\u{201D} four times." }
        let verses = [
            "\u{201C}And the child was RUDDY, and they did not stare. They looked at the floor. The floor was also nice.\u{201D}",
            "\u{201C}Blessed are the small, for they shall come up the drive, one day, surely.\u{201D}",
            "\u{201C}In the beginning was the Hum. It was only pipes. But it kept the neighbours from asking.\u{201D}",
            "\u{201C}Thou shalt not say the word. Thou shalt say \u{2018}refreshments.\u{2019}\u{201D}",
            "\u{201C}And they waited eleven years, and were not thirsty, and said so, often, to one another.\u{201D}",
            "\u{201C}A thimble. No more. We are not animals. (See appendix: animals.)\u{201D}",
        ]
        return "Today's page is Sister Quill's, from the turning circle: \u{201C}\(crisis)\u{201D}\nAnd from chapter nine: \(verses[abs(day) % verses.count])"
    }

    static func notice(ended: Bool) -> String {
        ended ? "READING GROUP. (Crossed out.) PICKLEBALL. Thursdays. And all other days. Bring trainers. You will be given a paddle.\n(Underneath, in pencil: \u{201C}sorry about before\u{201D}.)"
            : "READING GROUP. Thursdays. And all other days. Bring nothing. You will be given a candle. CHILDREN WELCOME. CHILDREN VERY WELCOME.\n(Underneath, in pencil: \u{201C}tone it down. M.C.\u{201D})"
    }

    static let knock = [
        "A hatch opens in the door. Two eyes. \u{201C}Hall's for the robed.\u{201D} The eyes look you up and down. Mostly up and down your arms. The hatch shuts.",
        "The hatch opens. \u{201C}Still no. \u{2026}How old are you? Never mind.\u{201D} The hatch shuts.",
        "The hatch opens. Nothing's said. Somebody swallows. The hatch shuts.",
    ]
    static let gateShut = "The gate in the screen is locked. Behind it there's a table with a very clean cloth. From down the hall, Mother Cinder: \u{201C}Keepers only. Soon.\u{201D}"
    static let pegsLook = "Spare robes, on pegs. One size. One's much smaller than the rest. It's new. It's been ready a long time."
    static func milk(ended: Bool) -> String {
        ended ? "Thirty-one bottles of milk. Nine went on getting the taste out. The biscuit tin's empty. That was Brother Tallow."
            : "Forty bottles of milk and a tin of biscuits. A label: \u{201C}FOR AFTER. Do not touch. Brother Tallow, this means you.\u{201D}"
    }
    static func valve(ended: Bool) -> String {
        ended ? "The Elder Valve. Still humming. Somebody's hung a paddle on the wheel and chalked the club ladder up the pipe. The valve is tenth."
            : "The Elder Valve. It goes down a very long way. Put your ear to it and it hums. This is what they say they worship. Nobody's facing it. Every bench faces the table."
    }
    static func table(ended: Bool) -> String {
        ended ? "The table. Somebody's put a tin of pickleballs on it, and a plate of orange quarters. The pin's gone. There was a small service. It was thrown in the bay."
            : "A table, with a very clean cloth. A cushion, thumb-sized. A pin, in a saucer, on a doily. A card: \u{201C}ONE SIP EACH. NO SECONDS. M.C.\u{201D}"
    }
    static let chaliceLook = "The Sacred Chalice, on its plinth. It's an egg cup. It has a chicken on it. A small card: \u{201C}Please do not fill. Yet.\u{201D}"
    static let chaliceAfter = "The plinth. The egg cup's gone back to Sir Reginald's kitchen. In its place: a pickleball, on a little cushion. A card: \u{201C}First ball. Do not serve.\u{201D}"

    /// What Higgins says, out on the drive, to somebody who's seen under the hood.
    static func higginsKnows(ended: Bool) -> String {
        ended ? "Good day. One walks the drive. One also has a court booked at four. One trusts the thumb has mended."
            : "Good day. (He looks at you. You look at him. Nothing whatever is said about hoods. Or egg cups.) One walks the drive."
    }

    /// How one of the kids is getting on, for a parent who asks.
    static func report(name: String, state: CultState) -> String {
        switch state.rank {
        case .stranger: "\(name) hasn't joined our reading group. No pressure. We'd love to have \(name). ROUND. We'd love to have \(name) round."
        case .seeker, .postulant: "\(name) has shown an interest in the reading group. \(state.truths) word\(state.truths == 1 ? "" : "s") said truly so far. And such healthy colour. We count both."
        case .novice: "\(name)'s a Novice. \(state.candles) of the seven candles lit, and \(state.truths) words said truly. Posture: improving. Appetite: good, we hope. We ask because we care."
        case .acolyte: "\(name)'s an Acolyte. \(state.pages) of three pages found, \(state.truths) words said truly. Wipes both feet. A model child. A MODEL."
        case .keeper: "\(name) is our Keeper. The first we've ever had. \(state.truths) words said truly. We're all very excited. For \(name)."
        case .tasted, .ended: "\(name) was not, in the end, what we'd hoped. No offence to you. \(name) has a lovely forehand, though, and has beaten us at pickleball \(state.wins) time\(state.wins == 1 ? "" : "s")."
        }
    }
}
