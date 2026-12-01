import SceneKit

// Tuttles himself: the hydrant off the app's icon, grown to a little over two
// metres, standing on the verge of the turning circle at the top of Avalon
// (Andrew, 2026-11-30: "make a 3d rendering of the Tuttles fire hydrant in
// the main cul de sac. You can talk to him and he says super bizarre surreal
// dark stuff. He's always in the throes of some different metaphysical
// drama", and "when I get really close to Tuttles the music should become
// dark and forboding").
//
// Every day he's in the middle of a different crisis (the moon owes him
// money; he's been demoted from an object to a concept; he went to his own
// funeral). Each one is three beats long: he says something, the kid picks
// one of three replies, and he answers that. When it's played out he's left
// muttering about it till tomorrow. Nothing's scored and nothing's kept: it's
// for the strangeness of it. Dark the way a cartoon is dark (death, the void,
// a thing that knocks from inside), never anything that would worry a parent.
//
// Within a few metres of him, the town's music gives way to his own
// (HouseMusicScore.Band.dread), and comes back when you walk off.

enum HouseTuttles {
    /// Where he stands: on the grass just outside the turning circle's pavement, south-east of its middle, where the
    /// camera (from the south-east) sees him face on and the walkers going round the circle pass in front of him.
    static let spot = SIMD2<Float>(cos(0.95), sin(0.95)) * (HouseTown.bulb + HouseTown.walk + 1.0)
    /// How big he's drawn, over the model's own 1.6 m.
    static let scale: Float = 1.4
    /// How far from him his music comes in, and how far away it goes again.
    static let dreadIn: Float = 9, dreadOut: Float = 13
    /// What's in the way of walking through him.
    static let radius: Float = 0.55

    // MARK: What's on his mind

    /// One of his crises: what it is (for the line under what he says), the three beats of it, and what he's left
    /// muttering once it's played out.
    struct Drama: Equatable {
        let id: String
        let title: String
        let beats: [Beat]
        let after: String
    }

    /// Something he says, and three ways of answering it, each with what he says back.
    struct Beat: Equatable {
        let line: String
        let replies: [Reply]
    }

    struct Reply: Equatable {
        let say: String
        let back: String

        init(_ say: String, _ back: String) {
            self.say = say
            self.back = back
        }
    }

    /// Which crisis he's in on a day: never the same two days running, and round them all before one comes again.
    static func drama(on day: String) -> Drama {
        let n = VocabDay.number(day)
        // (A step that shares nothing with how many there are, so the days walk through every one of them.)
        let count = dramas.count
        var step = 5
        while gcd(step, count) != 1 { step += 1 }
        return dramas[((n * step) % count + count) % count]
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    /// What he mutters once the day's crisis is played out, between the line that closes it.
    static let mutters = [
        "Leave me. I'm having a feeling and it's taking up the whole cul-de-sac.",
        "The pigeons are watching. Act natural. Do something a human would do. Not that. Something else.",
        "Do you ever feel like a hydrant? No? Lucky. Lucky, lucky you.",
        "Come back tomorrow. I'll be in a whole new kind of trouble. I can feel it coming up the pipe.",
        "Shh. I'm listening to the street. It's thinking about you.",
        "I've been standing here so long I've forgotten which way is forward. It's this way. Probably.",
    ]

    /// Where talking to him has got to today, as the walkabout keeps it.
    struct Chat: Equatable {
        var day = ""
        /// The beat he's on: the whole crisis is over once it's past the last.
        var beat = 0
        /// How many times he's muttered since.
        var muttered = 0

        /// Today's, starting over if it's from another day.
        mutating func today(_ day: String) {
            guard self.day != day else { return }
            self = Chat(day: day)
        }
    }

    // MARK: The crises

    static let dramas: [Drama] = [
        Drama(id: "hollow", title: "He's just found out he's hollow.", beats: [
            Beat(line: "Don't come closer. I've just found out I'm hollow. All the way down. There's a pipe where my insides should be, and it goes all the way to the sea.", replies: [
                Reply("Isn't that normal for a hydrant?", "NORMAL. You say normal like it's a comfort. A thousand of us, hollow, nodding at each other across the city like nothing's wrong."),
                Reply("What's at the bottom?", "Water. And under the water, a voice. It says my name, but it says it wrong. It says it like it's reading it off a gravestone."),
                Reply("You seem full of personality to me.", "Personality is what grows in an empty room when nobody's watching it. Like mould. Thank you, though."),
            ]),
            Beat(line: "Last night I tried to fill the hollow. I drank the fog. I swallowed a moth. I ate a whole sound: a car alarm, from over on Garber St.", replies: [
                Reply("Did it help?", "The moth is still in there. Flying in circles. Looking for a lamp. I've told it there's no lamp. It doesn't believe me. Nobody believes the hollow."),
                Reply("You can't eat a sound.", "That's what the car alarm said. Then it went quiet. Forever. You're welcome, Garber St."),
                Reply("Maybe some things are meant to be empty.", "Like a bell. Like a drum. Like the house at the end of a dream, where you know somebody's only just left. ...Yes. Perhaps I'm an instrument."),
            ]),
            Beat(line: "I've decided. If I'm hollow, I'm going to be the best hollow on Avalon. I'll echo. I'll echo so hard. Say something into me.", replies: [
                Reply("Hello?", "hello... hello... hello... Did you hear that? The third one wasn't me."),
                Reply("Tuttles is the best!", "best... best... beast... Hm. Something down there changed the word. I'll be having a word with the pipe."),
                Reply("Goodbye.", "goodbye... goodbye... don't go... ...I didn't say that last one either."),
            ]),
        ], after: "The moth is still in there. If you see a lamp, don't tell it."),

        Drama(id: "concept", title: "He's been demoted from an object to a concept.", beats: [
            Beat(line: "I've had a letter from the Department of Things. I've been demoted. I'm not an object any more. I'm a concept.", replies: [
                Reply("What's the difference?", "An object can be kicked. A concept can only be misunderstood. I've been kicked by every dog in Berkeley. I'll miss it, a bit."),
                Reply("Can you appeal?", "The appeals office is inside a dream Admiral Pim had in 1994. He won't let me in. He says it's private. It's a DREAM, Pim."),
                Reply("You look pretty solid to me.", "That's your brain being polite. Close one eye. Now the other. See? You can't close both and still see me. Checkmate."),
            ]),
            Beat(line: "As a concept I'm allowed to be in more than one place. Right now I'm also on a cereal box in Ohio, and at the back of somebody's nose just before they sneeze.", replies: [
                Reply("That sounds kind of cool.", "It is NOT cool. In Ohio I'm a mascot. They've given me a cartoon face. It's smiling. I did not agree to the smile."),
                Reply("Get out of people's noses!", "I'd love to. Have you ever tried to leave a sneeze? There's no door. Only the moment. Only ever the moment."),
                Reply("Which one's the real you?", "Whichever one you're looking at. Stop looking. Now none of them are. That's the worst part of being a concept."),
            ]),
            Beat(line: "There's an upside. Concepts can't die. They only go out of fashion. Like moustaches. Like the waltz. Like whatever a \u{201C}bustle\u{201D} was.", replies: [
                Reply("So you'll live forever?", "Forever, in a box in somebody's attic, next to the board games with the pieces missing. Eternity smells of cardboard."),
                Reply("I'll keep you in fashion.", "...Would you? Mention me. At dinner. Casually. \u{201C}Hydrants, eh?\u{201D} That's all it takes. Concepts live on that."),
                Reply("Moustaches came back, though.", "Did they. DID THEY. Then there's hope for all of us. Even the bustle. Whatever it was."),
            ]),
        ], after: "Remember: \u{201C}Hydrants, eh?\u{201D} At dinner. Casually. My life depends on it, in a manner of speaking."),

        Drama(id: "funeral", title: "He went to his own funeral last night.", beats: [
            Beat(line: "Shh. I'm in mourning. I went to my own funeral last night. Small turnout. Two pigeons and a man who'd come to the wrong one.", replies: [
                Reply("But you're right here.", "I know. It was very awkward. I had to stand at the back so nobody would notice. A pigeon noticed. We don't talk about it."),
                Reply("Who gave the speech?", "The man who'd come to the wrong one. He did his best. He said I was \u{201C}a wonderful grandmother.\u{201D} I wept. It was beautiful. It was wrong, but beautiful."),
                Reply("Was there cake?", "There was a cake shaped like me. They cut it down the middle and ate my insides with little forks. The icing was very good."),
            ]),
            Beat(line: "Here's what's eating me. If I'm dead, what am I right now? Who've you been talking to? Answer carefully.", replies: [
                Reply("A ghost?", "A ghost hydrant. Haunting a cul-de-sac. Rattling my little chains. ...I don't have chains. I'll need to order chains."),
                Reply("You're just you.", "Just me. Just ME. You've no idea how heavy \u{201C}just\u{201D} is. About the same as a hydrant. Which is to say: a lot."),
                Reply("Maybe it was somebody else's funeral.", "There was a photo of me on an easel. Then again, all hydrants look alike to pigeons. And to men at the wrong funeral. Hm. Hm!"),
            ]),
            Beat(line: "I'm going to handle it with dignity. From today I'm alive and dead at once, like a cat in a box, or a sandwich left in a backpack over the holidays.", replies: [
                Reply("That sandwich is definitely dead.", "That sandwich is MORE alive than it ever was. It has whole cities in it now. It has a mayor. Respect the sandwich."),
                Reply("How does that even work?", "Mornings, alive. Afternoons, dead. Tuesdays, both. You've caught me at a both. That's why I'm sweating. Hydrants don't sweat. Look at me."),
                Reply("Can I come to the next one?", "Bring the pigeons. They'll be offended if you don't. And don't eat the cake. It's me. Again."),
            ]),
        ], after: "If anyone asks, I'm deceased. If anyone else asks, I'm fine. If a pigeon asks, run."),

        Drama(id: "moon", title: "The moon owes him money.", beats: [
            Beat(line: "The moon owes me money. Forty dollars and a bucket of water, from 1971. It's never paid. It just keeps showing up every night like nothing happened.", replies: [
                Reply("What did the moon want water for?", "To put out a fire on its dark side. You've never seen the dark side, have you? Nobody has. That's because of me. Forty dollars."),
                Reply("The moon doesn't have money.", "Then where does it keep getting all that silver? Think about it. Just think about it, for once in your life."),
                Reply("Have you asked nicely?", "Every night for fifty years. It gets thinner and thinner, like it's trying to hide behind itself. Then it comes back FAT. With my money."),
            ]),
            Beat(line: "Tonight I collect. When it comes up, I spray the biggest jet any hydrant has ever sprayed, and knock it out of the sky.", replies: [
                Reply("That would flood the whole street.", "The street knows the risks. The street has always known. Look at it, lying there. It's ready."),
                Reply("Then there'd be no moon.", "No moon. No tides. No werewolves. Admiral Pim gets his sleep back. Honestly, I'm doing everyone a favour."),
                Reply("Maybe just send it a letter?", "I sent it a letter. It came back with no stamp and the word NO written in craters. Very rude. Very lunar."),
            ]),
            Beat(line: "...I can't do it. It's so beautiful at night. It looks at me like I'm the only hydrant in the world. Maybe that's what the forty dollars was for.", replies: [
                Reply("That's kind of sweet.", "Don't. Don't make it sweet. If it's sweet I'll have to forgive it, and then who will I be? A hydrant with no enemies. Unthinkable."),
                Reply("You've been paid in moonlight.", "...Paid in moonlight. Oh no. That's poetry. You've infected me with poetry. Leave before I write something."),
                Reply("I'd still want the money.", "THANK you. Finally, somebody with a head on their shoulders. Next month, then. When it's full. And not expecting it."),
            ]),
        ], after: "Don't look at the moon tonight. It'll know we talked."),

        Drama(id: "dogdream", title: "He's stuck inside a dog's dream.", beats: [
            Beat(line: "Is this real? Pinch me. No, don't. I think I'm stuck in a dog's dream. Everything smells far too much. And all the cats are slightly too fast.", replies: [
                Reply("Which dog?", "A beagle called Duchess. Two streets over. She dreams of me every night. Never kindly."),
                Reply("This is real, I promise.", "That's exactly what a dream would say. And you've got a dog's honest face. Duchess sent you. I know she did."),
                Reply("What happens in the dream?", "She runs at me in slow motion. Forever. She never arrives. The ears flap. The ears flap for a thousand years."),
            ]),
            Beat(line: "The only way out of a dog's dream is to become what the dog wants most. So I've been trying to become a sausage.", replies: [
                Reply("How's that going?", "Badly. I can do the shape, more or less. It's the soul of a sausage I can't get. A sausage is at peace with what's coming. I'm not there yet."),
                Reply("Couldn't you just wake her up?", "Wake a sleeping dog? Have you learned NOTHING from the old sayings? There's a reason it's a saying!"),
                Reply("What if you became a ball?", "A ball. A BALL. Round. Thrown. Brought back. Loved. Thrown again. ...That's just life, isn't it. You've described life."),
            ]),
            Beat(line: "Wait. If this is Duchess's dream, you're in it too. You're a dream. Are you a good dream or a bad one? Squeak if you're good.", replies: [
                Reply("Squeak.", "OH GOOD. A good dream. Lovely. Stay right there. Don't run at me in slow motion. Please."),
                Reply("I'm not a dream!", "That's what the bad ones always say. I'm watching you. Both eyes. Well. Both holes."),
                Reply("Woof.", "Duchess? Duchess, is that you? I'm sorry about the leg thing. It was the nineties. We were all different then."),
            ]),
        ], after: "If you see a beagle asleep, walk softly. I may be inside."),

        Drama(id: "puddle", title: "His reflection is trying to take his place.", beats: [
            Beat(line: "Look in that puddle. No, don't. There's a hydrant in it. He looks like me, but he's upside down, and he's been practising my voice.", replies: [
                Reply("That's just your reflection.", "That's what HE wants you to think. Yesterday he winked. I didn't wink. I've never winked. I don't have the parts."),
                Reply("What does he want?", "My spot. The cul-de-sac. The view of Mom and Dad's. He's sick of being upside down, and who can blame him. But no."),
                Reply("Couldn't you share?", "There's only one up and one down. If he comes up, I go down. Into the puddle. With the leaves and the sky. It's very cold down there. I've seen."),
            ]),
            Beat(line: "I've been keeping him busy. I pull faces at him all day so he has to copy them. He can't plot if he's busy copying. It's exhausting.", replies: [
                Reply("Pull a face at me.", "...Done. Did you see it? You didn't, because my face doesn't move. I've been pulling the same face for forty years. So has he. Neither of us is winning."),
                Reply("What happens when the puddle dries?", "He goes back into the ground, and he waits. They always wait. That's the scariest thing about reflections. The patience."),
                Reply("I could stomp in the puddle.", "You'd do that? For me? Stomp him to bits? ...No. He's me. Stomping him would be stomping me, only wetter. I'll handle it."),
            ]),
            Beat(line: "Here's the thing nobody tells you. Some days I'm not sure which of us is the reflection. Look at me closely. Which side am I on?", replies: [
                Reply("You're the real one.", "Thank you. That's very kind. ...He said the same thing to you a second ago, from the puddle. Didn't you hear?"),
                Reply("I can't tell.", "Neither can I. Neither can he. Three of us who can't tell. That's a club. We should have jackets."),
                Reply("You're both real.", "Then there are two of me. Two hydrants, one water main. Do you know what that does to the water pressure? It's a nightmare."),
            ]),
        ], after: "Don't trust the puddle. It's been giving me looks."),

        Drama(id: "time", title: "He's become aware of time.", beats: [
            Beat(line: "I've become aware of time. It started at 4:13 this morning. Now I can feel every second land on me. Like rain. Slow, invisible rain.", replies: [
                Reply("Can you make it stop?", "I tried holding my breath. I don't breathe. So I've technically been holding it since 1958. Didn't help."),
                Reply("How many seconds so far?", "Forty-one thousand, two hundred and... there's another. And another. Please stop asking. Every question has seconds in it."),
                Reply("Everybody feels time.", "No. Everybody feels Tuesday. Everybody feels \u{201C}late for school.\u{201D} I feel the seconds themselves. They're cold, and they have tiny feet."),
            ]),
            Beat(line: "Worse: I can feel the future. In eleven years a man in a green van paints me yellow. Yellow. I'll look like a duck's lonely cousin.", replies: [
                Reply("Yellow might suit you.", "Nothing suits a hydrant but red and silence. Yellow is a scream you can see. I'll be a scream on a corner. For decades."),
                Reply("Can you see my future?", "You'll eat a sandwich. Not now. Later. It'll be fine. A bit soggy. Do not open it in the car."),
                Reply("The future can change.", "Can it? Then I'll start being nicer to men in green vans now. Smile at them. Leak on their shoes a bit less."),
            ]),
            Beat(line: "Here's my plan. I'm going to stand very, very still. If I don't move at all, maybe time will forget I'm here and go round me.", replies: [
                Reply("You never move anyway.", "...You're right. I've been doing it this whole time. It's NOT working. Time knows exactly where I am. It's got my address."),
                Reply("Can I try too?", "Stand still with me. Not a twitch. ...Feel that? That's time going past. It's enormous. It smells of old pennies."),
                Reply("It's going round you right now.", "IS it? Oh. Oh, I can feel it. Like a river round a rock. I'm a rock! I've always wanted to be a rock. Don't tell the other hydrants."),
            ]),
        ], after: "It's 4:13 somewhere. It's always 4:13 somewhere. That's the problem."),

        Drama(id: "charlie", title: "Charlie knows something.", beats: [
            Beat(line: "Charlie went past me on Tuesday. Didn't sniff. Didn't stop. Just looked at me. Looked at me like Charlie knew how all of this ends.", replies: [
                Reply("Charlie's just a pet.", "That's what Charlie wants you to think. A pet. Ears. Treats. And behind the eyes, a library with no doors."),
                Reply("How does it all end?", "I don't KNOW. That's the point! Charlie knows and I don't! The one time I need a sniff, I get a LOOK."),
                Reply("Maybe Charlie was just tired.", "Tired. Tired of WHAT? Of knowing? Of carrying it around? That's what I'm saying. Thank you. You see it too."),
            ]),
            Beat(line: "I think it's something to do with the middle of the circle. Nobody ever looks at the middle. Why does nobody ever look at the middle?", replies: [
                Reply("Is something in the middle?", "Not yet. That's the thing about middles. They're waiting. Middles are always waiting. Look at a doughnut."),
                Reply("I look at it all the time.", "And what do you see? Tarmac. That's what it WANTS you to see. Tarmac is the curtain. Behind the curtain..."),
                Reply("Let's ask Pippy.", "Pippy? Pippy's worse! Pippy knows and pretends not to! Pippy's been laughing at me since spring!"),
            ]),
            Beat(line: "Do me a favour. Next time you give Charlie a treat, whisper: \u{201C}The hydrant knows that you know.\u{201D} Then walk away. Don't look back.", replies: [
                Reply("Okay. I'll do it.", "Brave. Brave little human. If Charlie's ears go flat, run. If Charlie's tail wags... that's worse. That means it's started."),
                Reply("That's a weird thing to whisper.", "Everything worth whispering is weird. Normal things you can shout. \u{201C}Dinner's ready.\u{201D} See? Shoutable. Useless."),
                Reply("What if Charlie whispers back?", "Then you write it down. Every word. You bring it to me. And you never, ever read it out loud near the middle of the circle."),
            ]),
        ], after: "Has Charlie looked at you yet? Not at you. Into you? You'll know."),

        Drama(id: "door", title: "He's not a hydrant. He's a door.", beats: [
            Beat(line: "Stay calm. I'm not a hydrant. I never was. I'm a door. And I don't know where I lead.", replies: [
                Reply("Doors don't look like this.", "Doors look like whatever they have to, to get past the guards. You think a door could stand on a street looking like a DOOR?"),
                Reply("Can I open you?", "NO. I don't know what's on the other side. It might be a beach. It might be Thursday. It might be your own bedroom, but with everything slightly to the left."),
                Reply("Who are you a door for?", "Something knocks. Every night at three. Not loud. Polite. Three little knocks, from the inside. I never answer."),
            ]),
            Beat(line: "Last night I asked the knocker what it wanted. It slid a note out under me. It said: \u{201C}Do you have any milk?\u{201D}", replies: [
                Reply("That's... kind of normal.", "THAT'S WHAT'S SO TERRIFYING. If it wanted my soul, fine, that's the job. But milk. Milk means it's moved in. Milk means it's staying."),
                Reply("Give it some milk.", "And then what? It wants cereal. Then a spoon. Then the sofa. Then the remote. Give the other side an inch and you've got a roommate."),
                Reply("What did you write back?", "\u{201C}This is a hydrant. Water only.\u{201D} It wrote back: \u{201C}Then why do you have a doorbell?\u{201D} ...I don't have a doorbell. Do I? Check round the back."),
            ]),
            Beat(line: "I've decided to stay shut. Forever. Some doors are for opening, and some are for standing on corners being a hydrant. That's my choice.", replies: [
                Reply("That's really brave.", "It isn't brave. It's paperwork. If I open, I have to fill in a form. Have you seen the forms on the other side? They're in a language made of cold."),
                Reply("Aren't you curious?", "Every night. Every single night. ...If you ever hear three knocks from me, don't answer. Unless it's milk. Then pretend you're out."),
                Reply("What if I knock?", "Then something on the other side knocks back. And then we're all knocking. Forever. A whole town of knocking. Is that what you want? IS IT?"),
            ]),
        ], after: "If you hear knocking tonight, it isn't me. I'm a hydrant. Officially."),

        Drama(id: "shadow", title: "His shadow's left him for the Huzz House.", beats: [
            Beat(line: "My shadow's gone. Left in the night. I hear it's moved into the Huzz House. Sleeping on the sofa. Nana's charging it rent.", replies: [
                Reply("How can a shadow leave?", "Same as anyone. Packed a little bag. Left a note. \u{201C}It's not you, it's the light.\u{201D} Classic shadow."),
                Reply("Do you miss it?", "I miss the way it followed me everywhere without being asked. Now I'm just... lit. Evenly. From all sides. Like a hydrant in a catalogue."),
                Reply("Why the Huzz House?", "The parties. A shadow wants to dance. I can't dance; I'm bolted to the ground. And it's been bolted to me for forty years. It snapped."),
            ]),
            Beat(line: "Without a shadow the sun goes right through me. I can see my own pipes. And they're full of other hydrants' memories.", replies: [
                Reply("Whose memories?", "A hydrant in Detroit who was hit by the same bus twice. A hydrant in Paris who was in love with a mime. The mime never said anything. Obviously."),
                Reply("Can you give them back?", "Back where? They come up the pipes. All the water in the world is joined up. Everything any hydrant ever felt ends up in me eventually. I'm the drain of feelings."),
                Reply("That sounds lonely.", "Lonely is when it's quiet. This is forty thousand hydrants whispering at once. I'd give anything for lonely. I'm a hydrant. I don't have anything. But I'd give it."),
            ]),
            Beat(line: "If you're going to the Huzz House, will you talk to my shadow? Tell it it can come back. Not for good. Just mornings and evenings, when it's long and dramatic.", replies: [
                Reply("I'll tell it.", "Tell it I've changed. Tell it I've been practising dance moves. Don't tell it the dance move is \u{201C}stand there.\u{201D}"),
                Reply("What does it look like?", "Like me, but taller in the evenings. Bit of a show-off. Probably wearing sunglasses now. Probably calls itself Shade."),
                Reply("Maybe it's happier there.", "...Maybe. Maybe that's what love is. Letting your shadow go to a beach party. Oh no, I'm crying. Hydrants cry sideways. Stand back."),
            ]),
        ], after: "If you see a shadow at the Huzz House with nobody on the end of it, say hello from me."),

        Drama(id: "god", title: "He's been made god of the cul-de-sac.", beats: [
            Beat(line: "Kneel. Or don't, your knees are your own business. But I've been made god of this cul-de-sac. It happened at dawn. A crow told me.", replies: [
                Reply("What does a cul-de-sac god do?", "Turns cars round. That's the whole job. Every car that comes in must turn, and go out again. I am the Great Turner-Round."),
                Reply("A crow can't make you a god.", "Shows what you know about crows. Crows make all the gods. Where do you think Thursdays came from? Crow."),
                Reply("Congratulations?", "Thank you. It's a lot of pressure. Somebody's prayed to me already. A worm. It wanted the rain to stop. I'm made of water, worm. Read the room."),
            ]),
            Beat(line: "Every god needs followers. So far I've got the worm, two snails and a crisp packet that blew in. The crisp packet is very devout.", replies: [
                Reply("I'll be a follower.", "WONDERFUL. First commandment: never park in the circle. Second: on the first of every month, turn round three times for no reason."),
                Reply("What do your followers get?", "Water. Endless water. In emergencies only, and only if a firefighter opens me with a special spanner. It's a very particular miracle."),
                Reply("Is the crisp packet okay?", "It's ecstatic. It's been dancing for hours. Though that might be the wind. Faith and wind look the same from outside."),
            ]),
            Beat(line: "The trouble with being a god is the other gods want your patch. They're talking about a fountain. In MY circle. A rival god with a better water feature.", replies: [
                Reply("You could be friends with it.", "Friends? With a show-off that spits in the air all day? ...Maybe. A pantheon. Gods of Water: the Dignified One, and the Spitty One."),
                Reply("I won't let them build it.", "No! Don't. I'm being petty. A god mustn't be petty. ...Build it small, though. Slightly wonky. That's all I ask."),
                Reply("There's room for two gods.", "Is there? In one cul-de-sac? ...You're right. And when the cars come in they'll turn round TWICE. Double the glory. I like how you think."),
            ]),
        ], after: "Turn round three times on the first of the month. The crisp packet's watching."),

        Drama(id: "sock", title: "He's being haunted by a sock.", beats: [
            Beat(line: "Something's haunting me. A sock. One sock. Grey, with a hole in the toe. It appears on top of my head every night, and it's gone by morning.", replies: [
                Reply("Where does it come from?", "From where all the lost socks go. The other side of the dryer. It's a whole country. They've got a king. He's a slipper."),
                Reply("Maybe it's a prank?", "At three in the morning? On a HYDRANT? Who would... Was it you? Look me in the hole and tell me it wasn't you."),
                Reply("Is it scary?", "It's damp. Do you know how frightening a damp sock is, on your head, in the dark, when you've got no hands? It's the most frightening thing that can happen to anything."),
            ]),
            Beat(line: "Last night the sock spoke. One word: \u{201C}Pair.\u{201D} It's looking for its other half. And it thinks I know where it is.", replies: [
                Reply("Do you?", "...I might. There's a sock stuck in my pipe. Has been since 1983. I never told anyone. I've been keeping a sock from its sock. I'm so ashamed."),
                Reply("Socks can't talk.", "Most can't. This one's had decades in the dark, thinking. The dark gives things voices. Look under your bed tonight. Don't. I mean don't."),
                Reply("Tell it to go away.", "I did. It said \u{201C}Pair.\u{201D} I said \u{201C}Go.\u{201D} It said \u{201C}Pair.\u{201D} Until dawn. I lost. You don't win an argument with a sock."),
            ]),
            Beat(line: "I'm giving it back. Tonight I spit the old sock out of my pipe and they're together again. If it goes wrong, two socks haunt me. A matching set.", replies: [
                Reply("That's the right thing to do.", "I know. Doing the right thing feels exactly like doing the wrong thing, except afterwards you're allowed to look the moon in the eye."),
                Reply("What if they don't match?", "Then it's not a reunion, it's a stranger. Two damp strangers on my head. Holding hands. Oh no."),
                Reply("Can I watch?", "Midnight. Bring a towel. And if a slipper comes out of the pipe after them, don't bow. Don't you dare bow."),
            ]),
        ], after: "If you find a grey sock with a hole in the toe, it isn't yours. It's spoken for."),

        Drama(id: "water", title: "He's started remembering being water.", beats: [
            Beat(line: "Do you ever think about where water's been? The water in me has been everywhere. Last night I remembered being a cloud over Peru. Then a tear. Then a cup of tea in 1840.", replies: [
                Reply("Whose tear?", "A king's. A small king, who dropped his crown down a well and cried straight into it. So, in a way, I'm a king's crying. In hydrant form."),
                Reply("What was it like being tea?", "Hot. Brief. Somebody said \u{201C}ahh,\u{201D} and then I was inside a man called Ernest. We don't talk about my time inside Ernest."),
                Reply("That's beautiful.", "It's not beautiful. It means I've been EVERYWHERE and I chose THIS. A corner. In a cul-de-sac. Next to a bin."),
            ]),
            Beat(line: "And now I remember the water that's still to come. Where it goes when I'm opened. Down the drain. Into the bay. And one day, into you. Every glass you drink, a little bit of me.", replies: [
                Reply("Ew.", "EW? I'm the precious memory of a king's sorrow! ...But yes. Ew. It's fine. I'd say ew too. Boil me first."),
                Reply("So we'll be connected?", "Forever. A bit of me in you, a bit of you in the rain. We're all one big puddle, briefly standing up."),
                Reply("I only drink juice.", "Juice is mostly water, child. You've been drinking hydrant memories for years with a little orange on top. Welcome to the family."),
            ]),
            Beat(line: "So I've stopped worrying. If everything is water, and water goes everywhere, nothing's ever really lost. It's just being a cloud somewhere for a while.", replies: [
                Reply("That's actually comforting.", "Don't get used to it. Tomorrow I'll be miserable about something else. It's like weather. I'm a very weathery hydrant."),
                Reply("What will you be next?", "A cloud, I hope. A fat grey one. I'll float over Avalon and rain on Admiral Pim's march. Just once. Just a little."),
                Reply("Remember me when you're a cloud.", "I'll rain on you very gently. The softest drizzle. You'll look up and think, \u{201C}That's Tuttles.\u{201D} And you'll be right. And wet."),
            ]),
        ], after: "If it ever rains gently on only you, wave."),

        Drama(id: "hum", title: "Something under the street is humming.", beats: [
            Beat(line: "Can you hear it? The hum. Under the street. It's been going since Sunday. It's in B flat, and it's getting closer.", replies: [
                Reply("I can't hear anything.", "That's because you're not bolted to the earth. I hear everything the earth hears. Mostly worms having arguments. But this is new."),
                Reply("What's making it?", "The pipes are singing. All of them. Under every street, every hydrant's pipe humming the same note. Nobody taught us. We just know it."),
                Reply("Maybe it's a fridge.", "A fridge the size of a city, humming under Berkeley? ...Honestly, that would explain a lot about Berkeley."),
            ]),
            Beat(line: "The hum has words now. Very quiet ones. I think it's saying \u{201C}reticulate.\u{201D} Do you know what reticulate means? I don't. I'm scared to look it up.", replies: [
                Reply("It means like a net.", "LIKE A NET. A net of pipes, under everything, and we're all caught in it. The hum's been telling us what we are this whole time. I need to sit down. I can't sit down."),
                Reply("Maybe it's singing to you.", "Singing. To me. A lullaby from the deep. ...That's either the nicest thing that's ever happened to me, or the start of something very bad."),
                Reply("Hum back!", "Hmmmmmmmm. ...It stopped. It's listening. Oh no. I've said something in pipe. I don't know what I've said."),
            ]),
            Beat(line: "It's gone quiet. Completely. That's worse. When the pipes go quiet it means they're waiting. For something. Or someone.", replies: [
                Reply("Waiting for what?", "The next note, maybe. Or a hydrant brave enough to hum it. Or lunch. Pipes get hungry. I'd know. I am one."),
                Reply("Maybe it's over.", "Things like this are never over. They go round the back. Like the cars in the circle. Everything in a cul-de-sac comes back."),
                Reply("I'll listen with you.", "...Thank you. Put your ear to the kerb. Hear that? Nothing. Beautiful nothing. Let's enjoy it while it lasts."),
            ]),
        ], after: "If you hear a hum in B flat tonight, it's only the pipes. Probably. Hum back, softly."),
    ]

    // MARK: How he looks

    /// Him, off the icon: a red pipe out of the ground, a double flange with its bolts, a wide head, and two outlets
    /// angled up and out for eyes, each with its grey coupling and the dark of the pipe inside; a nose, and a little
    /// mouth. 1.6 m tall, facing +z. What moves is "body" (he hops when he speaks, and sways the rest of the time).
    static func model() -> SCNNode {
        let holder = SCNNode()
        let body = SCNNode()
        body.name = "body"
        holder.addChildNode(body)
        let red = MathMat.color("d42a1f"), deep = MathMat.color("a51d15"), dark = MathMat.color("7d140f")
        let steel = MathMat.color("cfcac0"), shade = MathMat.color("9e978b"), hole = MathMat.color("16100d")

        // The pipe, out of a plate on the ground.
        body.add(MathShape.cylinder(0.36, 0.06, deep, segments: 24), 0, 0.03, 0)
        body.add(MathShape.cylinder(0.2, 0.56, red, segments: 24), 0, 0.34, 0)
        // The flange: two rings with a gap between, bolted together all round.
        body.add(MathShape.cylinder(0.38, 0.09, red, segments: 28), 0, 0.64, 0)
        body.add(MathShape.cylinder(0.31, 0.05, dark, segments: 24), 0, 0.71, 0)
        body.add(MathShape.cylinder(0.36, 0.09, red, segments: 28), 0, 0.78, 0)
        for i in 0..<8 {
            let a = Float(i) / 8 * 2 * .pi + .pi / 8
            let bolt = MathShape.cylinder(0.04, 0.24, steel, segments: 6)
            body.add(bolt, sin(a) * 0.33, 0.71, cos(a) * 0.33)
            body.add(MathShape.cylinder(0.05, 0.035, shade, segments: 6), sin(a) * 0.33, 0.84, cos(a) * 0.33)
        }
        // The neck, and the head on it: a little wider than it's tall, like the icon's.
        body.add(MathShape.cone(0.3, 0.27, 0.2, red, segments: 24), 0, 0.92, 0)
        let head = MathShape.sphere(0.34, red, segments: 28)
        head.scale = SCNVector3(1.15, 1, 0.95)
        body.add(head, 0, 1.2, 0)
        // A nut on top, where the spanner goes.
        body.add(MathShape.cylinder(0.11, 0.03, deep, segments: 20), 0, 1.53, 0)
        body.add(MathShape.cylinder(0.07, 0.09, shade, segments: 5), 0, 1.58, 0)

        // The nose: a blunt red lump between the eyes.
        let nose = MathShape.sphere(0.11, red, segments: 18)
        nose.scale = SCNVector3(1.45, 0.75, 0.9)
        body.add(nose, 0, 1.11, 0.3)
        // The mouth: a small, tight smile of dark dents under it.
        for i in -3...3 {
            let t = Float(i) / 3
            body.add(MathShape.sphere(0.016, dark, segments: 8), t * 0.085, 0.995 + t * t * 0.022, 0.272 - abs(t) * 0.02)
        }

        // The eyes: an outlet each side of the top of the head, angled out and up, and forward at whoever's looking.
        for side: Float in [-1, 1] {
            let arm = SCNNode()
            arm.simdPosition = SIMD3(side * 0.19, 1.36, 0.08)
            arm.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(SIMD3(side * 0.3, 0.32, 0.9)))
            body.addChildNode(arm)
            // (Along the arm is its +y.) The elbow it comes out of the head by, the pipe, and its red lip.
            arm.add(MathShape.sphere(0.185, red, segments: 18), 0, 0, 0)
            arm.add(MathShape.cylinder(0.175, 0.26, red, segments: 22), 0, 0.13, 0)
            arm.add(MathShape.cylinder(0.205, 0.06, deep, segments: 24), 0, 0.26, 0)
            // The coupling: a steel collar, open at its mouth, three lugs round it, and a thick ring at the end.
            let collar = SCNTube(innerRadius: 0.13, outerRadius: 0.205, height: 0.12)
            collar.radialSegmentCount = 24
            collar.materials = [steel]
            arm.add(SCNNode(geometry: collar), 0, 0.35, 0)
            for k in 0..<3 {
                let a = Float(k) / 3 * 2 * .pi + side * 0.4
                arm.add(MathShape.box(0.07, 0.1, 0.05, shade, round: 0.01), sin(a) * 0.215, 0.36, cos(a) * 0.215).simdOrientation = simd_quatf(angle: a, axis: SIMD3(0, 1, 0))
            }
            let ring = SCNTorus(ringRadius: 0.17, pipeRadius: 0.045)
            ring.ringSegmentCount = 28
            ring.pipeSegmentCount = 10
            ring.materials = [steel]
            arm.add(SCNNode(geometry: ring), 0, 0.42, 0)
            // The dark of the pipe, a little way in, and a glint low in it that isn't quite a reflection.
            arm.add(MathShape.cylinder(0.135, 0.1, hole, segments: 20), 0, 0.34, 0)
            let glint = MathShape.sphere(0.024, MathMat.color("fff4e0", glow: 0.8), segments: 8)
            arm.add(glint, side * -0.035, 0.395, 0.045)
        }

        // He sways, very slowly, the whole time: something's always troubling him.
        let lean = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.035, duration: 2.6, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: -0.035, duration: 2.6, usesShortestUnitArc: true),
        ])
        lean.timingMode = .easeInEaseOut
        body.runAction(.repeatForever(lean), forKey: "sway")
        return holder
    }
}
