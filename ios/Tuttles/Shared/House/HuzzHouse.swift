import Foundation
import simd

// The Huzz House, out on the bay at the end of Bay Rd (HouseBay.swift), and
// who lives there: Nana Huzz, who owns it and keeps the rules, and eight
// girls who board with her, each with her own thing, her own voice and her
// own idea of a good present. The boys can walk out and get to know them
// (Andrew, 2026-11-30): talk, with replies to choose between that she
// remembers; bring presents; go out somewhere; and in time one of them can
// be his girlfriend, and move in to his house on Avalon.
//
// This file is who they are and what they like. What they say is
// HuzzTalk.swift; how hearts are won is HuzzHearts.swift; what's done about
// it from the town is HuzzWalk.swift; what's on screen is HuzzViews.swift.
//
// It's a comedy, of the loud and stupid kind the boys like (Andrew,
// 2026-11-30: "we can make the content pg13. They love Adam Sandler and
// Will Ferrell movies"): burps, barf, trash talk, somebody yelling for no
// reason. The romance in it is hearts, a note on the doorstep and a punch
// on the arm, and no more. And what works with them is what works with
// anybody: listening, being kind, being funny, telling the truth.

/// What she does for him each day once she's moved in.
enum HuzzPerk: String, Equatable {
    /// Something off the beach, into his pockets.
    case shell
    /// Every plot of his watered.
    case water
    /// A few coins: a song busked, something mended, something baked.
    case coins
    /// A word from his Vocab list, read to him over breakfast.
    case word
    /// A packet of seeds.
    case seeds
    /// Flamingos on his brother's lawn.
    case prank
}

struct HuzzGirl: Identifiable, Equatable {
    let id: String
    let name: String
    let look: MathLook
    var tall: Float = 1.27
    /// A line under her name.
    let tagline: String
    /// A few lines about her, for his book.
    let about: String
    /// A picture for her, and her colour.
    let symbol: String
    let colour: String
    /// Her birthday, as "MM-dd".
    let birthday: String
    let loves: [HuzzTone]
    let likes: [HuzzTone]
    let dislikes: [HuzzTone]
    /// What she's like, for what they turn out to have in common.
    let traits: [String]
    let lovesGifts: [String]
    let hatesGifts: [String]
    let likesTags: [String]
    let dislikesTags: [String]
    let lovesPlaces: [String]
    let dislikesPlaces: [String]
    /// Where she is in the morning, the afternoon and the evening (HuzzHouse.spots).
    let spots: [String]
    /// Still up after everyone else has gone in.
    var owl = false
    let perk: HuzzPerk
    /// What the perk's called in his book.
    let perkLine: String

    func taste(_ tone: HuzzTone) -> HuzzTaste {
        if loves.contains(tone) { return .love }
        if likes.contains(tone) { return .like }
        if dislikes.contains(tone) { return .dislike }
        return .meh
    }

    func taste(place: String) -> HuzzTaste {
        lovesPlaces.contains(place) ? .love : dislikesPlaces.contains(place) ? .dislike : .like
    }

    func taste(gift: HuzzGift) -> HuzzTaste {
        if lovesGifts.contains(gift.id) { return .love }
        if hatesGifts.contains(gift.id) { return .dislike }
        if gift.tags.contains(where: likesTags.contains) { return .like }
        if gift.tags.contains(where: dislikesTags.contains) { return .dislike }
        return .meh
    }

    /// "March 3".
    var birthdayName: String {
        let parts = birthday.split(separator: "-").compactMap { Int($0) }
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        guard parts.count == 2, (1...12).contains(parts[0]) else { return birthday }
        return "\(months[parts[0] - 1]) \(parts[1])"
    }
}

/// Something to give one of them.
struct HuzzGift: Identifiable, Equatable {
    let id: String
    let name: String
    /// What it costs at the time, or nothing for what comes out of his pockets.
    let coins: Int
    let tags: [String]
    let symbol: String
    /// What's taken from his pockets for it ("bouquet", "find:conch"); nil for something bought.
    var pocket: String? = nil
    /// Only for somebody who likes him back.
    var romantic = false
}

/// Somewhere to go together.
struct HuzzPlace: Identifiable, Equatable {
    struct Choice: Equatable {
        let text: String
        let tone: HuzzTone
    }

    let id: String
    let name: String
    let blurb: String
    let coins: Int
    let symbol: String
    /// One of the town's projects that has to be built first.
    var needs: String? = nil
    /// When it's at its best: "evening" (from five), or nil for any time.
    var best: String? = nil
    /// What happens when they get there, and what he can do about it.
    let arrive: String
    let moment: String
    let choices: [Choice]
}

/// Something she asks about him. Whatever he answers, she remembers.
struct HuzzQuestion: Identifiable, Equatable {
    struct Answer: Equatable {
        let id: String
        let text: String
        /// How she puts it afterwards: "summer's your favourite season".
        let fact: String
        /// What it says about him: the same as one of hers, and they've something in common.
        let trait: String
        var tone: HuzzTone? = nil
    }

    let id: String
    let ask: String
    let answers: [Answer]
}

enum HuzzHouse {
    // MARK: Who lives there

    static let nanaLook = MathLook(head: "female-d", body: "female-d", hair: "ece8df", skin: "eac4a6", top: "c9566b", bottom: "5a4a6b", shoes: "8a5a3a")
    static let nanaTall: Float = 1.36

    static let girls: [HuzzGirl] = [
        HuzzGirl(id: "marina", name: "Marina",
                 look: MathLook(head: "female-a", body: "female-b", hair: "e8c46a", skin: "d9a070", top: "2c9aa8", bottom: "f0705a", shoes: "f3e3b3"),
                 tagline: "Surfer. Once bit a shark back.",
                 about: "First in the water and last out of it. Loud, fearless, and laughs hardest at her own wipeouts. She'll race you to anything, and trip you to win.",
                 symbol: "water.waves", colour: "2c9aa8", birthday: "07-04",
                 loves: [.bold, .funny], likes: [.honest, .kind], dislikes: [.cool, .brag],
                 traits: ["sea", "sun", "bold", "active"],
                 lovesGifts: ["surfwax", "find:conch", "find:seaglass", "kite"], hatesGifts: ["candle", "poems"],
                 likesTags: ["sea", "sport", "outdoor", "dare"], dislikesTags: ["fancy", "book"],
                 lovesPlaces: ["volleyball", "rowboat", "bellyflop"], dislikesPlaces: ["study"],
                 spots: ["water", "court", "fire"], perk: .shell, perkLine: "Brings you something off the beach every morning."),
        HuzzGirl(id: "juniper", name: "Juniper",
                 look: MathLook(head: "female-c", body: "female-a", hair: "9a4f2a", skin: "f3c9a8", top: "5f9a4a", bottom: "c9b48a", shoes: "6b4a2f"),
                 tagline: "Has named every plant. And every bug.",
                 about: "Gentle, barefoot, and never in a hurry. She talks to the tomatoes, and to a snail called Gary. Notices everything, including you.",
                 symbol: "leaf.fill", colour: "5f9a4a", birthday: "04-22",
                 loves: [.kind, .curious], likes: [.honest, .smart], dislikes: [.brag, .cool],
                 traits: ["nature", "calm", "kind"],
                 lovesGifts: ["bouquet", "seeds", "find:clover", "find:butterfly"], hatesGifts: ["find:bottlecap", "whoopee"],
                 likesTags: ["garden", "nature", "heartfelt", "cute"], dislikesTags: ["joke", "spicy", "gross", "loud"],
                 lovesPlaces: ["picnic", "pond", "tidepools"], dislikesPlaces: ["bonfire"],
                 spots: ["planters", "pools", "swing"], perk: .water, perkLine: "Waters your garden every day."),
        HuzzGirl(id: "zadie", name: "Zadie",
                 look: MathLook(head: "female-f", body: "female-f", hair: "2a1f3a", skin: "8d5a3a", top: "7a4aa8", bottom: "20242c", shoes: "e0362f"),
                 tagline: "Writes a song about everything. Eleven verses.",
                 about: "Ukulele, drums on anything (once, Nana's head), and a notebook of songs nobody's allowed to see yet. Dramatic, LOUD, and awake long after everyone else.",
                 symbol: "music.note", colour: "7a4aa8", birthday: "10-09",
                 loves: [.funny, .honest], likes: [.bold, .curious], dislikes: [.brag, .cool],
                 traits: ["music", "night", "funny"],
                 lovesGifts: ["record", "picks", "mixtape", "find:feather"], hatesGifts: ["sweatband", "puzzle"],
                 likesTags: ["music", "old", "joke", "heartfelt", "loud"], dislikesTags: ["sport", "brain"],
                 lovesPlaces: ["bandstand", "bonfire", "karaoke"], dislikesPlaces: ["study"],
                 spots: ["hammock", "rail", "fire"], owl: true, perk: .coins, perkLine: "Busks on Avalon and splits the hat with you."),
        HuzzGirl(id: "priya", name: "Priya",
                 look: MathLook(head: "female-d", body: "female-d", hair: "1f1a17", skin: "b97a4e", top: "f5c542", bottom: "2f3b55", shoes: "f2f2f2"),
                 tagline: "Building something. Don't touch it.",
                 about: "There's always a half-made robot on the deck table, and something slightly on fire. She likes a good question more than a good answer.",
                 symbol: "gearshape.2.fill", colour: "d99a1c", birthday: "03-14",
                 loves: [.smart, .curious], likes: [.funny, .honest], dislikes: [.brag, .cool],
                 traits: ["brain", "sky"],
                 lovesGifts: ["find:geode", "toolkit", "puzzle", "find:fossil"], hatesGifts: ["bouquet", "ribbon"],
                 likesTags: ["brain", "old", "sky", "craft"], dislikesTags: ["fancy", "garden"],
                 lovesPlaces: ["museum", "stargaze", "study"], dislikesPlaces: ["rowboat"],
                 spots: ["table", "table", "table"], perk: .coins, perkLine: "Mends things for the neighbours and shares what they pay."),
        HuzzGirl(id: "coco", name: "Coco",
                 look: MathLook(head: "female-b", body: "female-b", hair: "5a3b22", skin: "c68a5e", top: "f08ab0", bottom: "fffaf0", shoes: "c0674a"),
                 tagline: "Have you eaten? Sit down.",
                 about: "She runs the kitchen and everyone in it, with a wooden spoon. Warm, bossy and generous: nobody leaves the Huzz House hungry. Nobody's allowed to.",
                 symbol: "birthday.cake.fill", colour: "e0679a", birthday: "12-12",
                 loves: [.kind, .funny], likes: [.curious, .bold, .honest], dislikes: [.cool, .brag],
                 traits: ["food", "kind", "cozy"],
                 lovesGifts: ["cookbook", "hotsauce", "plush", "find:starfish"], hatesGifts: ["find:boot", "find:trout"],
                 likesTags: ["food", "cute", "heartfelt", "cozy"], dislikesTags: ["brain", "old", "gross"],
                 lovesPlaces: ["picnic", "bonfire"], dislikesPlaces: ["museum"],
                 spots: ["kitchen", "fire", "kitchen"], perk: .coins, perkLine: "Sells what she bakes on Avalon and gives you a share."),
        HuzzGirl(id: "wren", name: "Wren",
                 look: MathLook(head: "female-e", body: "female-a", hair: "6b4a3a", skin: "f6d5bd", top: "8a9bb5", bottom: "5a4635", shoes: "3a2a22"),
                 tagline: "On the pier, with a book.",
                 about: "Quiet until you've earned it, and then the most savage person here. Reads three books at once and is writing a fourth, in which Bex has died twice. Hard to get to know. Worth it.",
                 symbol: "book.fill", colour: "6f83a8", birthday: "01-25",
                 loves: [.smart, .kind], likes: [.curious, .honest], dislikes: [.brag],
                 traits: ["book", "calm", "cozy", "night"],
                 lovesGifts: ["poems", "pen", "find:oldkey", "find:sanddollar"], hatesGifts: ["whoopee", "volleyball", "airhorn"],
                 likesTags: ["book", "old", "cozy", "heartfelt", "mystery"], dislikesTags: ["joke", "sport", "spicy", "loud", "gross"],
                 lovesPlaces: ["pier", "museum", "study"], dislikesPlaces: ["volleyball", "karaoke"],
                 spots: ["pier", "pier", "sofa"], perk: .word, perkLine: "Reads you a word from your list at breakfast."),
        HuzzGirl(id: "luna", name: "Luna",
                 look: MathLook(head: "female-c", body: "female-f", hair: "d9d2e8", skin: "f1d3c0", top: "2f3b6b", bottom: "8f7fe0", shoes: "20242c"),
                 tagline: "Paints the sky. Knows its names.",
                 about: "An easel on the sand by day and a telescope on the roof by night. Dreamy, deeply weird, and she asks questions nobody else thinks of. She once licked a meteorite.",
                 symbol: "moon.stars.fill", colour: "6f63c9", birthday: "08-12",
                 loves: [.curious, .honest], likes: [.kind, .smart], dislikes: [.brag],
                 traits: ["sky", "night", "calm"],
                 lovesGifts: ["lens", "starchart", "find:firefly", "paints", "find:pearl"], hatesGifts: ["hotsauce", "sweatband"],
                 likesTags: ["sky", "art", "nature", "mystery"], dislikesTags: ["joke", "sport", "loud"],
                 lovesPlaces: ["stargaze", "pier", "tidepools"], dislikesPlaces: ["volleyball"],
                 spots: ["easel", "easel", "terrace"], owl: true, perk: .seeds, perkLine: "Leaves a packet of seeds by your bed, picked by moonlight."),
        HuzzGirl(id: "bex", name: "Bex",
                 look: MathLook(head: "female-a", body: "female-d", hair: "e0362f", skin: "f3c6a2", top: "20242c", bottom: "3f8a4a", shoes: "f5c542"),
                 tagline: "It wasn't her. Probably.",
                 about: "Skateboard, a scab shaped like Florida, and a plan. If there are flamingos on somebody's lawn, or pudding in somebody's shoes, ask Bex. Hates anything mushy. Loyal to the end.",
                 symbol: "figure.skateboarding", colour: "d1453b", birthday: "05-31",
                 loves: [.funny, .bold], likes: [.cool, .honest], dislikes: [.brag],
                 traits: ["prank", "funny", "active", "bold"],
                 lovesGifts: ["wheels", "whoopee", "hotsauce", "find:boot", "stinkbomb", "fakebarf"], hatesGifts: ["ribbon", "candle", "bouquet"],
                 likesTags: ["joke", "skate", "dare", "sport", "spicy", "gross", "loud"], dislikesTags: ["fancy", "heartfelt", "garden"],
                 lovesPlaces: ["volleyball", "bonfire", "rowboat", "bellyflop"], dislikesPlaces: ["stargaze"],
                 spots: ["ramp", "ramp", "court"], perk: .prank, perkLine: "Leaves flamingos on your brother's lawn, on the house."),
    ]

    static func girl(_ id: String) -> HuzzGirl? { girls.first { $0.id == id } }

    // MARK: Where they are

    /// Somewhere one of them stands: where, how high the floor is there, and which way she faces (0: south).
    struct Spot: Equatable {
        let at: SIMD2<Float>
        var high: Float = 0
        var yaw: Float = 0.6
        /// What she's doing there, for the button: "at the net".
        let doing: String
    }

    static let spots: [String: Spot] = [
        "water": Spot(at: SIMD2(-150.9, -24), yaw: 1.0, doing: "by the water"),
        "court": Spot(at: SIMD2(-144.6, -15.6), yaw: 0.2, doing: "at the net"),
        "fire": Spot(at: SIMD2(-139.5, -27.2), yaw: 0.9, doing: "by the fire pit"),
        "fire2": Spot(at: SIMD2(-144.5, -25.75), yaw: 0.3, doing: "by the fire pit"),
        "planters": Spot(at: SIMD2(-112.2, -39.6), yaw: 0.5, doing: "in the garden"),
        "pools": Spot(at: SIMD2(-135.6, -68.8), yaw: 0.4, doing: "at the tide pools"),
        "swing": Spot(at: SIMD2(-119.3, -35.7), high: HouseBay.deckHigh, yaw: 0.3, doing: "on the porch"),
        "rail": Spot(at: SIMD2(-124.6, -35.2), high: HouseBay.deckHigh, yaw: 0.2, doing: "on the porch"),
        "hammock": Spot(at: SIMD2(-137.4, -38.2), high: HouseBay.deckHigh, yaw: 0.8, doing: "on the deck"),
        "table": Spot(at: SIMD2(-136.2, -43.4), high: HouseBay.deckHigh, yaw: 0.9, doing: "at the deck table"),
        "terrace": Spot(at: SIMD2(-116.2, -40.6), high: HouseBay.deckHigh + HouseBay.wingHigh + 0.2, yaw: 0.4, doing: "up on the terrace"),
        "pier": Spot(at: SIMD2(-173.4, -40.2), high: HouseBay.pierHigh, yaw: 1.2, doing: "at the end of the pier"),
        "easel": Spot(at: SIMD2(-146.9, -34.4), yaw: -1.3, doing: "at her easel"),
        "porch": Spot(at: SIMD2(-122.2, -36.4), high: HouseBay.deckHigh, yaw: 0.2, doing: "on the porch"),
        "ramp": Spot(at: SIMD2(-114.5, -22.5), yaw: 0.4, doing: "by the ramp"),
        "nana": Spot(at: SIMD2(-130.4, -36.2), high: HouseBay.deckHigh, yaw: 0.2, doing: "on the porch"),
        // Indoors: in the kitchen, by the sofa, and Nana's chair by the door, where she sits up at night.
        "kitchen": Spot(at: SIMD2(-125.6, -45.35), high: HouseBay.deckHigh, yaw: 0.1, doing: "in the kitchen"),
        "sofa": Spot(at: SIMD2(-131.9, -40.2), high: HouseBay.deckHigh, yaw: 0.9, doing: "indoors, by the sofa"),
        "chair": Spot(at: SIMD2(-130.5, -39.6), high: HouseBay.deckHigh, yaw: 0.6, doing: "indoors, by her chair"),
    ]

    /// The part of the day: 0 the morning, 1 the afternoon, 2 the evening, 3 the night (when most of them have gone in).
    static func part(hour: Int) -> Int {
        switch hour {
        case 6..<12: 0
        case 12..<17: 1
        case 17..<22: 2
        default: 3
        }
    }

    /// Where one of them is at an hour of the day: nil if she's gone in for the night.
    static func spot(of girl: HuzzGirl, hour: Int) -> (key: String, spot: Spot)? {
        let part = part(hour: hour)
        // At night only the owls are up: one with the stars, one with a tune on the porch.
        if part == 3 {
            guard girl.owl else { return nil }
            let key = girl.id == "luna" ? "terrace" : "swing"
            return spots[key].map { (key, $0) }
        }
        var key = girl.spots[min(part, girl.spots.count - 1)]
        // (Two by the fire of an evening don't stand in the same place.)
        if key == "fire", girl.id == "coco" || girl.id == "zadie" { key = "fire2" }
        return spots[key].map { (key, $0) }
    }

    // MARK: Presents

    static let shop: [HuzzGift] = [
        HuzzGift(id: "duck", name: "Rubber Duck", coins: 20, tags: ["joke", "cute"], symbol: "bird.fill"),
        HuzzGift(id: "whoopee", name: "Whoopee Cushion", coins: 25, tags: ["joke"], symbol: "wind"),
        HuzzGift(id: "fakebarf", name: "Fake Barf", coins: 25, tags: ["joke", "gross"], symbol: "drop.triangle.fill"),
        HuzzGift(id: "smoothie", name: "Mango Smoothie", coins: 30, tags: ["food"], symbol: "cup.and.saucer.fill"),
        HuzzGift(id: "sweatband", name: "Sweatband", coins: 30, tags: ["sport"], symbol: "figure.run"),
        HuzzGift(id: "surfwax", name: "Surf Wax", coins: 35, tags: ["sea", "sport"], symbol: "water.waves"),
        HuzzGift(id: "picks", name: "Guitar Picks", coins: 35, tags: ["music"], symbol: "guitars.fill"),
        HuzzGift(id: "stinkbomb", name: "Stink Bomb", coins: 35, tags: ["joke", "gross", "dare"], symbol: "smoke.fill"),
        HuzzGift(id: "cookies", name: "Warm Cookies", coins: 40, tags: ["food", "cozy"], symbol: "birthday.cake.fill"),
        HuzzGift(id: "airhorn", name: "Air Horn", coins: 40, tags: ["joke", "loud"], symbol: "speaker.wave.3.fill"),
        HuzzGift(id: "gummy", name: "Three-Foot Gummy Worm", coins: 45, tags: ["food", "joke"], symbol: "scribble"),
        HuzzGift(id: "hotsauce", name: "Ghost Pepper Sauce", coins: 45, tags: ["food", "spicy", "dare"], symbol: "flame.fill"),
        HuzzGift(id: "ribbon", name: "Silk Ribbon", coins: 45, tags: ["fancy"], symbol: "scribble.variable"),
        HuzzGift(id: "seeds", name: "Rare Seeds", coins: 50, tags: ["garden", "nature"], symbol: "leaf.fill"),
        HuzzGift(id: "candle", name: "Scented Candle", coins: 55, tags: ["fancy", "cozy"], symbol: "flame"),
        HuzzGift(id: "trophy", name: "\u{201C}World's Okayest\u{201D} Trophy", coins: 55, tags: ["joke", "heartfelt"], symbol: "trophy.fill"),
        HuzzGift(id: "cologne", name: "Musk Ox Cologne", coins: 60, tags: ["fancy", "joke", "gross"], symbol: "humidifier.and.droplets.fill"),
        HuzzGift(id: "kite", name: "Kite", coins: 70, tags: ["outdoor", "sky"], symbol: "wind"),
        HuzzGift(id: "mixtape", name: "Mixtape", coins: 70, tags: ["music", "heartfelt"], symbol: "recordingtape"),
        HuzzGift(id: "starchart", name: "Star Chart", coins: 75, tags: ["sky", "brain"], symbol: "sparkles"),
        HuzzGift(id: "poems", name: "Book of Poems", coins: 80, tags: ["book", "heartfelt"], symbol: "book.fill"),
        HuzzGift(id: "puzzle", name: "Puzzle Box", coins: 85, tags: ["brain", "mystery"], symbol: "puzzlepiece.fill"),
        HuzzGift(id: "wheels", name: "Skate Wheels", coins: 85, tags: ["skate", "sport"], symbol: "figure.skateboarding"),
        HuzzGift(id: "volleyball", name: "Volleyball", coins: 90, tags: ["sport", "outdoor"], symbol: "volleyball.fill"),
        HuzzGift(id: "paints", name: "Watercolours", coins: 90, tags: ["art"], symbol: "paintpalette.fill"),
        HuzzGift(id: "cookbook", name: "Cookbook", coins: 90, tags: ["food", "book"], symbol: "fork.knife"),
        HuzzGift(id: "pen", name: "Fountain Pen", coins: 95, tags: ["book", "craft"], symbol: "pencil.line"),
        HuzzGift(id: "toolkit", name: "Tiny Tool Kit", coins: 100, tags: ["brain", "craft"], symbol: "wrench.and.screwdriver.fill"),
        HuzzGift(id: "record", name: "Vinyl Record", coins: 110, tags: ["music", "old"], symbol: "opticaldisc.fill"),
        HuzzGift(id: "plush", name: "Stuffed Otter", coins: 120, tags: ["cute", "heartfelt"], symbol: "teddybear.fill"),
        HuzzGift(id: "lens", name: "Telescope Lens", coins: 140, tags: ["sky", "brain"], symbol: "scope"),
        HuzzGift(id: "roses", name: "A Dozen Roses", coins: 150, tags: ["garden", "heartfelt", "fancy"], symbol: "camera.macro", romantic: true),
    ]

    /// What each kind of find says about itself, as a present.
    private static let findTags: [String: [String]] = [
        "acorn": ["nature"], "pinecone": ["nature"], "feather": ["nature"], "clover": ["nature"], "mushroom": ["nature"], "shell": ["sea"],
        "baseball": ["sport"], "marble": ["old"], "bottlecap": ["old"], "oldkey": ["old", "mystery"],
        "butterfly": ["nature"], "ladybird": ["nature", "cute"], "beetle": ["nature"], "dragonfly": ["nature"], "firefly": ["nature", "sky"],
        "bone": ["joke"], "oldcoin": ["old"], "arrowhead": ["old", "brain"], "geode": ["brain", "old"], "fossil": ["brain", "old"],
        "goldfish": ["cute"], "trout": ["food"], "koi": ["cute"], "boot": ["joke"],
        "conch": ["sea"], "starfish": ["sea", "cute"], "seaglass": ["sea", "art"], "sanddollar": ["sea", "mystery"], "driftwood": ["sea", "craft", "art"], "pearl": ["sea", "fancy"],
    ]

    /// A present, by what it's kept as: one from the shop, a bunch from his garden, or one of his finds.
    static func gift(_ id: String) -> HuzzGift? {
        if let bought = shop.first(where: { $0.id == id }) { return bought }
        if id == "bouquet" { return HuzzGift(id: id, name: "Flowers from Your Garden", coins: 0, tags: ["garden", "nature", "heartfelt"], symbol: "camera.macro", pocket: "bouquet") }
        if id.hasPrefix("find:"), let kind = HouseFinds.kind(String(id.dropFirst(5))) {
            return HuzzGift(id: id, name: kind.name, coins: 0, tags: findTags[kind.id] ?? [], symbol: "sparkles", pocket: id)
        }
        return nil
    }

    /// What he's carrying that could be given: a bunch of flowers, and any finds.
    static func carried(_ state: HouseState) -> [(gift: HuzzGift, count: Int)] {
        var out: [(gift: HuzzGift, count: Int)] = []
        if state.carrying("bouquet") > 0, let gift = gift("bouquet") { out.append((gift, state.carrying("bouquet"))) }
        for kind in HouseFinds.kinds {
            let n = state.carrying("find:\(kind.id)")
            if n > 0, let gift = gift("find:\(kind.id)") { out.append((gift, n)) }
        }
        return out
    }

    // MARK: Places

    static let places: [HuzzPlace] = [
        HuzzPlace(id: "pier", name: "The end of the pier", blurb: "Feet over the edge. Best as the sun goes down.", coins: 0, symbol: "sunset.fill", best: "evening",
                  arrive: "You walk out to the end of the pier and sit with your feet over the edge.",
                  moment: "The sun's going down over the bay, and she's gone quiet.",
                  choices: [.init(text: "Ask what she's thinking about.", tone: .curious), .init(text: "Stand up and give the sun a slow clap. Tell it, 'Same time tomorrow.'", tone: .funny),
                            .init(text: "Tell her you could swim to that island, easy. Flex.", tone: .brag)]),
        HuzzPlace(id: "tidepools", name: "The tide pools", blurb: "At the rocks, north up the beach.", coins: 0, symbol: "drop.fill",
                  arrive: "You climb over the rocks at the north end of the beach, to the pool in the middle.",
                  moment: "There's a tiny crab in the pool, waving one claw at you both.",
                  choices: [.init(text: "Leave it be, and just watch.", tone: .kind), .init(text: "Tell her it's a hermit crab, and why it waves.", tone: .smart),
                            .init(text: "Pick it up to show her.", tone: .bold)]),
        HuzzPlace(id: "bonfire", name: "A fire on the beach", blurb: "Marshmallows. Best after dark.", coins: 30, symbol: "flame.fill", best: "evening",
                  arrive: "You get the fire going in the pit, and find two good sticks.",
                  moment: "Her marshmallow catches fire, and falls off.",
                  choices: [.init(text: "Salute it. Hum the funeral music. It died a hero.", tone: .funny), .init(text: "Give her yours. It's perfect.", tone: .kind),
                            .init(text: "Shrug. Marshmallows are for little kids.", tone: .cool)]),
        HuzzPlace(id: "volleyball", name: "A game at the net", blurb: "First to eleven. She keeps score.", coins: 0, symbol: "volleyball.fill",
                  arrive: "You take the far side of the net. She serves.",
                  moment: "She's winning, nine to four.",
                  choices: [.init(text: "Dive for the next one. All of you, face first, in the sand.", tone: .bold), .init(text: "Tell her she's just better at this than you.", tone: .honest),
                            .init(text: "Say you're letting her win.", tone: .brag)]),
        HuzzPlace(id: "rowboat", name: "Out in the rowing boat", blurb: "Round the pier and back, if all goes well.", coins: 40, symbol: "sailboat.fill",
                  arrive: "You push the boat off the sand and both climb in.",
                  moment: "Halfway out, one oar slides off and floats away.",
                  choices: [.init(text: "Row in a circle. With dignity. Wave at people.", tone: .funny), .init(text: "Go in after it. Cannonball.", tone: .bold),
                            .init(text: "Paddle with the other one, like a canoe.", tone: .smart)]),
        HuzzPlace(id: "picnic", name: "A picnic in Monkey Island Park", blurb: "Sandwiches, a blanket, the bench with the view.", coins: 60, symbol: "basket.fill",
                  arrive: "You spread the blanket in Monkey Island Park and unpack the sandwiches.",
                  moment: "A squirrel is making off with one of them.",
                  choices: [.init(text: "Let it. It's got a family.", tone: .kind), .init(text: "Negotiate. Offer it the crusts.", tone: .funny),
                            .init(text: "Chase it. Nobody takes the egg salad.", tone: .bold)]),
        HuzzPlace(id: "museum", name: "Round the museum", blurb: "Everything in it, one of your family did.", coins: 0, symbol: "building.columns.fill",
                  arrive: "You walk her round the museum on Russell St, hall by hall.",
                  moment: "She stops in front of a plinth with nothing on it yet.",
                  choices: [.init(text: "Tell her which one you're working on filling.", tone: .honest), .init(text: "Ask which one she'd want her name on.", tone: .curious),
                            .init(text: "Tell her they'll all have your name on soon.", tone: .brag)]),
        HuzzPlace(id: "pond", name: "The pond in the wood", blurb: "Behind Mom & Dad's. Bring crusts.", coins: 0, symbol: "bird.fill", needs: "pond",
                  arrive: "You take the path through the wood to the pond.",
                  moment: "A duck walks right up and looks at you both.",
                  choices: [.init(text: "Share your crusts with it.", tone: .kind), .init(text: "Introduce yourselves. Formally.", tone: .funny),
                            .init(text: "Ask her if she knows what kind it is.", tone: .curious)]),
        HuzzPlace(id: "bandstand", name: "Dancing at the bandstand", blurb: "There's always music from somewhere.", coins: 0, symbol: "music.note.list", needs: "bandstand", best: "evening",
                  arrive: "You climb the steps of the bandstand. Somewhere, a band is playing.",
                  moment: "She's tapping her foot. She's looking at you.",
                  choices: [.init(text: "Ask her to dance. Properly.", tone: .bold), .init(text: "Do the robot. Commit to it. Make the noises.", tone: .funny),
                            .init(text: "Say you don't dance.", tone: .cool)]),
        HuzzPlace(id: "stargaze", name: "Stars from the terrace", blurb: "Up on the roof with a blanket. Best after dark.", coins: 0, symbol: "moon.stars.fill", best: "evening",
                  arrive: "You lie back on the terrace, on the roof of the sun room, and look up.",
                  moment: "There are more stars out here than there ever are on Avalon.",
                  choices: [.init(text: "Ask her to show you her favourite.", tone: .curious), .init(text: "Find the Big Dipper, and follow it to the North Star.", tone: .smart),
                            .init(text: "Name a constellation \u{201C}Charlie's Butt\u{201D}. It's that one. See the tail?", tone: .funny)]),
        HuzzPlace(id: "study", name: "Homework on the porch", blurb: "Nana's favourite. Better if today's practice is done.", coins: 0, symbol: "pencil.and.ruler.fill",
                  arrive: "You sit at the porch table with your books. Nana brings lemonade, and winks.",
                  moment: "She's stuck on one, chewing her pencil.",
                  choices: [.init(text: "Quiz each other on your Vocab words.", tone: .smart), .init(text: "Help her with the one she's stuck on.", tone: .kind),
                            .init(text: "Admit which ones you got wrong today.", tone: .honest)]),
        HuzzPlace(id: "bellyflop", name: "A belly-flop contest off the pier", blurb: "Nana's judging. She only brought the low score cards.", coins: 0, symbol: "figure.pool.swim",
                  arrive: "You both line up at the end of the pier. Nana's in a deck chair with her score cards. Her highest is a four.",
                  moment: "Your turn. The water looks very flat, and very hard.",
                  choices: [.init(text: "Full send. Arms out. Scream your own name all the way down.", tone: .bold),
                            .init(text: "Announce your own dive, like a sports commentator, then fall in sideways.", tone: .funny),
                            .init(text: "Say belly flops are dumb, and climb down the ladder.", tone: .cool)]),
        HuzzPlace(id: "karaoke", name: "Karaoke on the porch", blurb: "Zadie's rigged a microphone to the porch light. Best after dark.", coins: 0, symbol: "music.mic", best: "evening",
                  arrive: "There's a microphone taped to a broom on the porch. Nana has requested \u{201C}something with a key change.\u{201D}",
                  moment: "It's your turn, and you don't know the words. Any of them.",
                  choices: [.init(text: "Sing it anyway. Louder. Make the words up. Go down on one knee for the big note.", tone: .bold),
                            .init(text: "Sing the whole thing as a walrus.", tone: .funny),
                            .init(text: "Admit you can't sing, and ask her to do it with you.", tone: .honest)]),
        HuzzPlace(id: "yours", name: "Show her your house", blurb: "The tour. Every room.", coins: 0, symbol: "house.fill",
                  arrive: "You walk her down Bay Rd and up Avalon to your own front door.",
                  moment: "She's looking round your house, at everything.",
                  choices: [.init(text: "Show her the room that's still a mess.", tone: .honest), .init(text: "Ask what she'd build next.", tone: .curious),
                            .init(text: "Tell her it's the best house on Avalon.", tone: .brag)]),
    ]

    static func place(_ id: String) -> HuzzPlace? { places.first { $0.id == id } }

    // MARK: What she asks about him

    static let questions: [HuzzQuestion] = [
        HuzzQuestion(id: "season", ask: "What's your favourite time of year?", answers: [
            .init(id: "summer", text: "Summer. It's not close.", fact: "summer's your favourite time of year", trait: "sun"),
            .init(id: "winter", text: "Winter. Hot chocolate season.", fact: "you like winter best", trait: "cozy"),
            .init(id: "fall", text: "Fall. Leaves, and Halloween.", fact: "you like the fall best", trait: "calm"),
            .init(id: "spring", text: "Spring, when everything comes up.", fact: "you like the spring best", trait: "nature"),
        ]),
        HuzzQuestion(id: "pets", ask: "Dogs or cats? Think carefully.", answers: [
            .init(id: "dogs", text: "Dogs. Charlie's the best dog there is.", fact: "you're a dog person, because of Charlie", trait: "active"),
            .init(id: "cats", text: "Cats. Pippy runs our whole house.", fact: "you're a cat person, because of Pippy", trait: "calm"),
            .init(id: "both", text: "Both. I'm not choosing between Charlie and Pippy.", fact: "you wouldn't choose between Charlie and Pippy", trait: "kind"),
        ]),
        HuzzQuestion(id: "subject", ask: "Numbers or words? Which are you?", answers: [
            .init(id: "math", text: "Numbers. They don't have exceptions.", fact: "you're a numbers person", trait: "brain"),
            .init(id: "words", text: "Words. There's always a better one.", fact: "you're a words person", trait: "book"),
            .init(id: "recess", text: "Recess. I'm a recess person.", fact: "your best subject is recess", trait: "funny"),
        ]),
        HuzzQuestion(id: "food", ask: "If you could only eat one thing, for ever?", answers: [
            .init(id: "pizza", text: "Pizza. It's every food group. Even the bad ones.", fact: "you'd eat pizza for ever", trait: "food"),
            .init(id: "tacos", text: "Tacos. Different every time.", fact: "you'd eat tacos for ever", trait: "food"),
            .init(id: "icecream", text: "Ice cream. I'd take the consequences.", fact: "you'd eat ice cream for ever, and take the consequences", trait: "funny"),
            .init(id: "home", text: "Whatever my mom's making.", fact: "you like your mom's cooking best of anything", trait: "kind"),
        ]),
        HuzzQuestion(id: "power", ask: "You get one superpower. Only one.", answers: [
            .init(id: "fly", text: "Flying. Obviously.", fact: "you'd fly, if you could have one superpower", trait: "sky"),
            .init(id: "water", text: "Breathing underwater.", fact: "you'd breathe underwater, if you could have one superpower", trait: "sea"),
            .init(id: "animals", text: "Talking to animals. Charlie has things to say.", fact: "you'd want to talk to animals, to hear what Charlie has to say", trait: "nature"),
            .init(id: "time", text: "Stopping time. Just for tests.", fact: "you'd stop time, just for tests", trait: "brain"),
            .init(id: "unseen", text: "Invisibility. For reasons. Prank reasons.", fact: "you'd be invisible, for prank reasons", trait: "prank"),
        ]),
        HuzzQuestion(id: "clock", ask: "Are you a morning person or a night person?", answers: [
            .init(id: "early", text: "Morning. Best part of the day.", fact: "you're a morning person", trait: "sun"),
            .init(id: "late", text: "Night. That's when the good ideas come.", fact: "you're a night person", trait: "night"),
            .init(id: "neither", text: "Neither. I'm a lunch person.", fact: "you're a lunch person", trait: "food"),
        ]),
        HuzzQuestion(id: "island", ask: "You're stuck on an island. You get one thing.", answers: [
            .init(id: "book", text: "A really long book.", fact: "you'd take a really long book to a desert island", trait: "book"),
            .init(id: "boat", text: "A boat. Is that cheating?", fact: "you'd take a boat to a desert island, and leave", trait: "bold"),
            .init(id: "guitar", text: "A guitar. I'd have time to learn.", fact: "you'd take a guitar to a desert island and finally learn it", trait: "music"),
            .init(id: "brother", text: "My brother. Don't tell him.", fact: "you'd take your brother to a desert island (you said not to tell him)", trait: "kind"),
            .init(id: "snacks", text: "Snacks. All of them.", fact: "you'd take snacks to a desert island. All of them", trait: "food"),
        ]),
        HuzzQuestion(id: "job", ask: "What do you want to be? Not what you're supposed to say.", answers: [
            .init(id: "inventor", text: "An inventor.", fact: "you want to be an inventor", trait: "brain"),
            .init(id: "ballplayer", text: "A ballplayer.", fact: "you want to play ball for a living", trait: "active"),
            .init(id: "chef", text: "A chef. Or someone who eats for a living.", fact: "you want to be a chef, or else eat for a living", trait: "food"),
            .init(id: "astronaut", text: "An astronaut.", fact: "you want to be an astronaut", trait: "sky"),
            .init(id: "writer", text: "A writer.", fact: "you want to be a writer", trait: "book"),
            .init(id: "unsure", text: "I don't know yet. Is that OK?", fact: "you don't know yet what you want to be, and said so", trait: "calm", tone: .honest),
        ]),
        HuzzQuestion(id: "scared", ask: "What are you scared of? Really.", answers: [
            .init(id: "dark", text: "The dark. A bit. Still.", fact: "you're still a bit scared of the dark", trait: "night", tone: .honest),
            .init(id: "spiders", text: "Spiders. Too many legs. Nobody needs that many legs.", fact: "you think spiders have too many legs", trait: "funny", tone: .honest),
            .init(id: "test", text: "The big test in January.", fact: "you're nervous about the big test in January", trait: "brain", tone: .honest),
            .init(id: "nothing", text: "Nothing. I'm not scared of anything.", fact: "you say you're not scared of anything", trait: "bold", tone: .brag),
        ]),
        HuzzQuestion(id: "brother", ask: "What's your brother like? The truth.", answers: [
            .init(id: "annoying", text: "Annoying. Professionally. He should get paid.", fact: "your brother is annoying, professionally", trait: "funny"),
            .init(id: "best", text: "He's my best friend, really.", fact: "your brother's your best friend, really", trait: "kind", tone: .honest),
            .init(id: "better", text: "Better than me at some stuff. Don't tell him.", fact: "your brother's better than you at some things (you said not to tell him)", trait: "calm", tone: .honest),
        ]),
        HuzzQuestion(id: "music", ask: "What do you listen to when nobody's listening?", answers: [
            .init(id: "loud", text: "Loud stuff. Drums.", fact: "you like it loud, with drums", trait: "music"),
            .init(id: "films", text: "Movie music. The big scenes.", fact: "you listen to movie music, the big scenes", trait: "sky"),
            .init(id: "dads", text: "Whatever my dad's playing. It's grown on me.", fact: "your dad's music has grown on you", trait: "kind"),
            .init(id: "quiet", text: "Nothing. I like quiet.", fact: "you like quiet", trait: "calm"),
        ]),
        dumb[0], dumb[1],
        HuzzQuestion(id: "saturday", ask: "A perfect Saturday. Go.", answers: [
            .init(id: "beach", text: "Out here, all day, till the sun's gone.", fact: "your perfect Saturday is out here till the sun's gone", trait: "sea"),
            .init(id: "game", text: "A ball game, and we win.", fact: "your perfect Saturday is a ball game that you win", trait: "active"),
            .init(id: "build", text: "Building something. Anything.", fact: "your perfect Saturday is building something", trait: "brain"),
            .init(id: "sleep", text: "Sleeping in. Pancakes. Nothing.", fact: "your perfect Saturday is pancakes and nothing", trait: "cozy"),
        ]),
    ]

    static func question(_ id: String) -> HuzzQuestion? { questions.first { $0.id == id } }

    /// (And two that are only there because they're funny.)
    private static let dumb: [HuzzQuestion] = [
        HuzzQuestion(id: "talent", ask: "What's your secret talent? Everybody's got a dumb one.", answers: [
            .init(id: "burp", text: "I can burp the alphabet. To Q.", fact: "you can burp the alphabet as far as Q", trait: "funny"),
            .init(id: "armpit", text: "Armpit music. I know three songs.", fact: "you can play three songs on your armpit", trait: "music"),
            .init(id: "ears", text: "I can wiggle my ears. One at a time.", fact: "you can wiggle your ears one at a time", trait: "calm"),
            .init(id: "none", text: "None. I'm only talented at cool stuff.", fact: "you say you've no dumb talents, only cool ones", trait: "bold", tone: .brag),
        ]),
        HuzzQuestion(id: "gross", ask: "Grossest thing you've ever eaten. On purpose.", answers: [
            .init(id: "worm", text: "A worm. For five dollars. Worth it.", fact: "you ate a worm for five dollars, and say it was worth it", trait: "bold"),
            .init(id: "biscuit", text: "One of Charlie's dog biscuits. It was fine.", fact: "you've eaten one of Charlie's dog biscuits, and it was fine", trait: "funny"),
            .init(id: "cooking", text: "Anything my brother's cooked.", fact: "the grossest thing you've eaten is your brother's cooking", trait: "prank"),
            .init(id: "sprouts", text: "Brussels sprouts. I still have nightmares.", fact: "Brussels sprouts give you nightmares", trait: "food", tone: .honest),
        ]),
    ]

    /// The next thing she'll ask about him: the first he hasn't told her, in an order of her own.
    static func nextQuestion(for girl: HuzzGirl, bond: HuzzBond) -> HuzzQuestion? {
        let start = Int(HouseFinds.seed(girl.id, "asks") % UInt64(questions.count))
        for i in 0..<questions.count {
            let q = questions[(start + i * 5) % questions.count]
            if bond.told[q.id] == nil { return q }
        }
        return nil
    }

    // MARK: Her birthday, and what she's lost

    static func birthday(_ girl: HuzzGirl, on day: String) -> Bool { day.hasSuffix("-" + girl.birthday) }

    /// Who's lost something on the beach today, for one of the boys: a different girl most days, and some days nobody.
    static func loser(for who: String, day: String) -> HuzzGirl? {
        let roll = Int(HouseFinds.seed(who, day + ":lost") % UInt64(girls.count + 3))
        return roll < girls.count ? girls[roll] : nil
    }

    /// Where it's lying: somewhere on the sand.
    static func lostSpot(for who: String, day: String) -> SIMD2<Float> {
        var rng = MathRNG(seed: HouseFinds.seed(who, day + ":where"))
        for _ in 0..<40 {
            let p = SIMD2<Float>(-152 + rng.unit() * 12, -62 + rng.unit() * 66)
            if HouseBay.sandy(p), HouseBay.depth(p) < -1.5, !HouseBay.ground.posts.contains(where: { simd_distance($0.at, p) < $0.radius + 1 }),
               !HouseBay.ground.boxes.contains(where: { $0.holds(p, by: 1) }), !HouseBay.deck.holds(p, by: 0.6), !HouseBay.pier.holds(p, by: 0.6) { return p }
        }
        return SIMD2(-146, -20)
    }
}
