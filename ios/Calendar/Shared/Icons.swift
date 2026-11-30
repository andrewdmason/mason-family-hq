import Foundation

// Icons for trips and starred events: what a row of the Starred list and a
// trip's band are drawn with. Picked from this list (SF Symbols, in groups,
// found by plain words), or guessed from the title when nobody has picked
// one. Shared: the icon belongs to the trip or event, the same for the whole
// family. Stored by id (calendar_trips.icon, calendar_event_icons; migration
// 00235), so a symbol can change under an id without touching the rows.

enum IconGroup: String, CaseIterable, Identifiable, Sendable {
    case travel, outdoors, music, school, celebrations, health, home, misc

    var id: String { rawValue }

    var label: String {
        switch self {
        case .travel: "Travel"
        case .outdoors: "Outdoors & Sports"
        case .music: "Music & Stage"
        case .school: "School"
        case .celebrations: "Celebrations"
        case .health: "Health"
        case .home: "Home & Family"
        case .misc: "Misc"
        }
    }

    /// What a trip's guess can come from: a trip is somewhere to go, so a
    /// "Recital weekend in LA" is still travel, not music.
    static let forTrips: Set<IconGroup> = [.travel, .outdoors]
}

/// What an icon is being picked for.
enum IconSubject: Hashable, Identifiable {
    case trip(UUID)
    case event(EventItem)

    var id: String {
        switch self {
        case .trip(let id): "trip.\(id.uuidString)"
        case .event(let item): "event.\(item.id.uuidString)"
        }
    }
}

/// One icon to pick: its id (what's stored), its SF Symbol, its name, its
/// group, and the words that find it and guess it.
struct IconChoice: Identifiable, Hashable, Sendable {
    let id: String
    let symbol: String
    let name: String
    let group: IconGroup
    /// Lowercased; a phrase ("spring break") is matched word for word.
    let keywords: [String]
}

enum Icons {
    /// Drawn when a trip has no icon and nothing in its name is guessed.
    static let tripSymbol = "suitcase.fill"
    /// Drawn when a starred event has no icon and nothing is guessed.
    static let eventSymbol = "star.fill"

    private static func c(_ id: String, _ symbol: String, _ name: String, _ group: IconGroup, _ keywords: String) -> IconChoice {
        IconChoice(id: id, symbol: symbol, name: name, group: group, keywords: keywords.split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
        })
    }

    /// Every icon, in the order the picker shows them.
    static let all: [IconChoice] = [
        // Travel
        c("airplane", "airplane", "Flight", .travel, "flight, fly, flying, plane, airport, airplane, layover"),
        c("suitcase", "suitcase.fill", "Trip", .travel, "trip, travel, vacation, holiday, getaway, weekend away"),
        c("rolling-suitcase", "suitcase.rolling.fill", "Luggage", .travel, "luggage, packing, pack, bags"),
        c("beach", "beach.umbrella.fill", "Beach", .travel, "beach, spring break, maui, kauai, kona, hawaii, cabo, mexico, island, resort, tropical, caribbean, aruba, costa rica, puerto rico, bahamas, turks and caicos, florida, san diego, santa barbara"),
        c("sunset", "sun.horizon.fill", "Sunset", .travel, "sunset, sunrise, honeymoon"),
        c("car", "car.fill", "Road Trip", .travel, "road trip, drive, driving, car"),
        c("camper", "truck.box.fill", "Camper", .travel, "rv, camper, motorhome, van"),
        c("train", "tram.fill", "Train", .travel, "train, amtrak, rail"),
        c("bus", "bus.fill", "Bus", .travel, "bus, shuttle, coach"),
        c("ferry", "ferry.fill", "Ferry", .travel, "ferry, boat"),
        c("cruise", "sailboat.fill", "Sailing", .travel, "sail, sailing, cruise, yacht, regatta"),
        c("city", "building.2.fill", "City", .travel, "city, new york, nyc, chicago, london, paris, tokyo, downtown"),
        c("landmark", "building.columns.fill", "Landmark", .travel, "dc, washington, rome, athens, monument, capitol, museum"),
        c("globe", "globe.americas.fill", "Abroad", .travel, "abroad, international, europe, asia, overseas, world"),
        c("map", "map.fill", "Map", .travel, "tour, sightseeing, explore, map"),
        c("hotel", "bed.double.fill", "Hotel", .travel, "hotel, motel, airbnb, inn, stay, sleepover"),
        c("cabin", "house.lodge.fill", "Cabin", .travel, "cabin, lodge, chalet, lake house"),
        c("theme-park", "sparkles", "Theme Park", .travel, "disney, disneyland, disney world, legoland, universal, six flags, theme park, amusement park"),

        // Outdoors & Sports
        c("skiing", "figure.skiing.downhill", "Skiing", .outdoors, "ski, skiing, ski week, tahoe, big sky, deer valley, vail, aspen, park city, whistler, mammoth, squaw, palisades, kirkwood, northstar, heavenly, jackson hole, sun valley"),
        c("snowboarding", "figure.snowboarding", "Snowboarding", .outdoors, "snowboard, snowboarding"),
        c("snow", "snowflake", "Snow", .outdoors, "snow, winter, sledding, snowshoe"),
        c("hiking", "figure.hiking", "Hiking", .outdoors, "hike, hiking, trail, trek, backpacking, yosemite, national park"),
        c("camping", "tent.fill", "Camping", .outdoors, "camp, camping, campout, glamping, campground"),
        c("mountains", "mountain.2.fill", "Mountains", .outdoors, "mountain, mountains, sierra, rockies, alps"),
        c("tree", "tree.fill", "Forest", .outdoors, "forest, woods, redwoods, park"),
        c("fishing", "fish.fill", "Fishing", .outdoors, "fish, fishing, aquarium"),
        c("waves", "water.waves", "Lake", .outdoors, "lake, river, rafting, kayak, kayaking, paddle, canoe"),
        c("swimming", "figure.pool.swim", "Swimming", .outdoors, "swim, swimming, pool, swim meet, dive, diving"),
        c("surfing", "figure.surfing", "Surfing", .outdoors, "surf, surfing"),
        c("soccer", "soccerball", "Soccer", .outdoors, "soccer, futsal, ayso, mls, world cup"),
        c("baseball", "baseball.fill", "Baseball", .outdoors, "baseball, softball, little league, giants, tball, t ball"),
        c("basketball", "basketball.fill", "Basketball", .outdoors, "basketball, hoops, warriors, nba"),
        c("football", "football.fill", "Football", .outdoors, "football, flag football, 49ers, niners, super bowl, nfl"),
        c("tennis", "tennisball.fill", "Tennis", .outdoors, "tennis, pickleball"),
        c("volleyball", "volleyball.fill", "Volleyball", .outdoors, "volleyball"),
        c("golf", "figure.golf", "Golf", .outdoors, "golf, golfing, tee time"),
        c("hockey", "figure.hockey", "Hockey", .outdoors, "hockey, sharks, nhl"),
        c("skating", "figure.skating", "Skating", .outdoors, "skate, skating, ice skating"),
        c("running", "figure.run", "Running", .outdoors, "run, running, race, marathon, half marathon, 5k, 10k, track, cross country, xc, turkey trot"),
        c("cycling", "bicycle", "Cycling", .outdoors, "bike, biking, cycling, bicycle, bike ride"),
        c("climbing", "figure.climbing", "Climbing", .outdoors, "climb, climbing, bouldering"),
        c("martial-arts", "figure.martial.arts", "Martial Arts", .outdoors, "karate, judo, taekwondo, jiu jitsu, martial arts, belt test"),
        c("gymnastics", "figure.gymnastics", "Gymnastics", .outdoors, "gymnastics, gym meet, tumbling"),
        c("riding", "figure.equestrian.sports", "Riding", .outdoors, "horse, horses, riding, horseback, equestrian"),
        c("trophy", "trophy.fill", "Tournament", .outdoors, "tournament, tourney, championship, championships, playoffs, finals, game, match"),
        c("medal", "medal.fill", "Medal", .outdoors, "competition, olympics, awards, regionals, state meet"),
        c("sun", "sun.max.fill", "Summer", .outdoors, "summer, sunny, outdoor"),

        // Music & Stage
        c("music", "music.note", "Music", .music, "recital, music, concert, lesson, symphony, orchestra, band, music lesson"),
        c("piano", "pianokeys", "Piano", .music, "piano, keyboard"),
        c("guitar", "guitars.fill", "Guitar", .music, "guitar, rock"),
        c("singing", "music.mic", "Singing", .music, "choir, chorus, sing, singing, karaoke, vocal, voice"),
        c("headphones", "headphones", "Listening", .music, "podcast, playlist, dj"),
        c("theater", "theatermasks.fill", "Theater", .music, "theater, theatre, play, musical, broadway, drama, opera"),
        c("dance", "figure.dance", "Dance", .music, "ballet, dance, nutcracker, dancing, prom"),
        c("film", "film.fill", "Movie", .music, "movie, movies, film, cinema"),
        c("ticket", "ticket.fill", "Show", .music, "show, tickets, ticket, performance, premiere, festival"),
        c("popcorn", "popcorn.fill", "Popcorn", .music, "popcorn, movie night"),
        c("art", "paintpalette.fill", "Art", .music, "art, painting, gallery, class, pottery"),
        c("photo", "camera.fill", "Photos", .music, "photo, photos, picture day, headshots, photographer"),
        c("magic", "wand.and.stars", "Magic", .music, "magic, magician, circus"),
        c("games", "gamecontroller.fill", "Games", .music, "game night, video games, gaming, nintendo, esports, lan"),

        // School
        c("graduation", "graduationcap.fill", "Graduation", .school, "graduation, commencement, graduate, grad, college, university"),
        c("test", "pencil.and.list.clipboard", "Test", .school, "isee, ssat, psat, ap exam, test, exam, exams, quiz, finals week, sat test, act test"),
        c("book", "book.fill", "Reading", .school, "book, reading, library, book club"),
        c("homework", "pencil", "Homework", .school, "homework, essay, writing, tutor, tutoring"),
        c("backpack", "backpack.fill", "School", .school, "school, first day, back to school, orientation"),
        c("science", "flask.fill", "Science", .school, "science, science fair, lab, chemistry, stem"),
        c("math", "function", "Math", .school, "math, mathcounts, calculus, algebra"),
        c("robotics", "gearshape.2.fill", "Robotics", .school, "robotics, robot, lego, first lego league, engineering"),
        c("computer", "laptopcomputer", "Coding", .school, "coding, code, computer, hackathon, programming"),
        c("brain", "brain.head.profile", "Study", .school, "study, studying, review, olympiad, bee, spelling bee, debate"),
        c("application", "doc.text.fill", "Applications", .school, "application, applications, deadline, interview, admissions"),
        c("teacher", "person.crop.rectangle.stack.fill", "Conference", .school, "conference, conferences, parent teacher, back to school night, open house"),
        c("campus", "building.columns.circle.fill", "Campus", .school, "campus, campus tour, college visit, tour day"),
        c("bus-school", "bus.doubledecker.fill", "Field Trip", .school, "field trip, outdoor ed, outdoor education"),

        // Celebrations
        c("birthday", "birthday.cake.fill", "Birthday", .celebrations, "birthday, bday, b day, cake"),
        c("party", "party.popper.fill", "Party", .celebrations, "party, celebration, celebrate, new year, new years, nye"),
        c("balloons", "balloon.2.fill", "Balloons", .celebrations, "balloons, shower, baby shower"),
        c("gift", "gift.fill", "Gifts", .celebrations, "gift, gifts, present, presents, christmas, xmas, hanukkah, chanukah, holiday party, white elephant"),
        c("wedding", "heart.circle.fill", "Wedding", .celebrations, "wedding, engagement, rehearsal dinner, vow renewal"),
        c("anniversary", "heart.fill", "Anniversary", .celebrations, "anniversary, valentine, valentines, date night"),
        c("dinner", "fork.knife", "Dinner", .celebrations, "dinner, lunch, brunch, breakfast, restaurant, reservation"),
        c("thanksgiving", "leaf.fill", "Thanksgiving", .celebrations, "thanksgiving, friendsgiving, fall, harvest"),
        c("halloween", "moon.stars.fill", "Halloween", .celebrations, "halloween, trick or treat, costume"),
        c("fireworks", "fireworks", "Fireworks", .celebrations, "fireworks, fourth of july, july 4th, 4th of july, independence day, diwali"),
        c("drinks", "wineglass.fill", "Drinks", .celebrations, "drinks, wine, tasting, happy hour, napa, sonoma, gala"),
        c("coffee", "cup.and.saucer.fill", "Coffee", .celebrations, "coffee, tea, playdate"),
        c("crown", "crown.fill", "Big Day", .celebrations, "bar mitzvah, bat mitzvah, mitzvah, quinceanera, sweet sixteen, homecoming"),
        c("cheers", "hands.clap.fill", "Ceremony", .celebrations, "ceremony, award, awards night, banquet, honors"),
        c("reunion", "person.3.fill", "Reunion", .celebrations, "reunion, get together, family reunion"),

        // Health
        c("doctor", "stethoscope", "Doctor", .health, "doctor, dr, checkup, check up, physical, pediatrician, appointment, appt, well visit"),
        c("medical", "cross.case.fill", "Medical", .health, "medical, clinic, hospital, urgent care, surgery"),
        c("dentist", "mouth.fill", "Dentist", .health, "dentist, dental, orthodontist, ortho, braces, cleaning"),
        c("eyes", "eye.fill", "Eye Doctor", .health, "eye, eyes, optometrist, eye exam, glasses, contacts"),
        c("shot", "syringe.fill", "Shots", .health, "shot, shots, vaccine, flu shot, vaccination, booster"),
        c("pills", "pills.fill", "Pharmacy", .health, "pharmacy, prescription, refill, meds"),
        c("therapy", "brain", "Therapy", .health, "therapy, therapist, counseling, counselor"),
        c("yoga", "figure.mind.and.body", "Yoga", .health, "yoga, meditation, pilates, retreat"),
        c("workout", "dumbbell.fill", "Workout", .health, "workout, gym, training, crossfit, personal trainer, pt"),
        c("injury", "bandage.fill", "Injury", .health, "physical therapy, injury, cast, stitches"),
        c("heart-health", "heart.text.square.fill", "Checkup", .health, "cardiologist, specialist, allergist, dermatologist, derm"),

        // Home & Family
        c("house", "house.fill", "Home", .home, "home, house, open house, housewarming, family"),
        c("pet", "pawprint.fill", "Pets", .home, "pet, pets, vet, veterinarian, grooming, groomer, kennel, boarding"),
        c("dog", "dog.fill", "Dog", .home, "dog, puppy, dog walker, dog sitter"),
        c("cat", "cat.fill", "Cat", .home, "cat, kitten, cat sitter"),
        c("family", "figure.2.and.child.holdinghands", "Family", .home, "grandma, grandpa, grandparents, nana, papa, cousins, aunt, uncle, visit, visiting, in laws"),
        c("baby", "figure.and.child.holdinghands", "Kids", .home, "babysitter, sitter, nanny, kids, daycare, pickup, drop off"),
        c("repair", "wrench.and.screwdriver.fill", "Repair", .home, "repair, plumber, electrician, contractor, handyman, install, installation, inspection"),
        c("cleaning", "bubbles.and.sparkles.fill", "Cleaning", .home, "cleaners, cleaning service, house cleaning, maid"),
        c("moving", "shippingbox.fill", "Moving", .home, "move, moving, movers, delivery, pickup day"),
        c("garden", "carrot.fill", "Garden", .home, "garden, gardener, gardening, landscaping, farmers market, farm"),
        c("groceries", "cart.fill", "Shopping", .home, "groceries, grocery, costco, target, shopping, errands"),
        c("worship", "building.fill", "Church", .home, "church, temple, synagogue, mass, service, sunday school, easter, passover"),
        c("keys", "key.fill", "Keys", .home, "keys, closing, escrow, lease, rental"),
        c("laundry", "washer.fill", "Laundry", .home, "laundry, dry cleaning"),
        c("car-service", "car.badge.gearshape.fill", "Car Service", .home, "oil change, smog, tires, car service, dmv, car wash"),

        // Misc
        c("star", "star.fill", "Star", .misc, "star, important, big day"),
        c("flag", "flag.fill", "Flag", .misc, "deadline, due, milestone, goal"),
        c("bell", "bell.fill", "Reminder", .misc, "reminder, remember, alarm"),
        c("work", "briefcase.fill", "Work", .misc, "work, offsite, off site, board meeting, meeting, conference call, client, onsite"),
        c("phone", "phone.fill", "Call", .misc, "call, phone, zoom, facetime"),
        c("mail", "envelope.fill", "Mail", .misc, "mail, rsvp, invitations, cards"),
        c("money", "dollarsign.circle.fill", "Money", .misc, "taxes, tax, payment, bill, bills, budget, bank, fundraiser, auction"),
        c("haircut", "scissors", "Haircut", .misc, "haircut, hair, salon, barber, mani, pedi, spa"),
        c("clothes", "tshirt.fill", "Clothes", .misc, "uniform, clothes, fitting, tailor, outfit"),
        c("vote", "checkmark.seal.fill", "Vote", .misc, "vote, voting, election, ballot, jury duty, jury"),
        c("volunteer", "hand.raised.fill", "Volunteer", .misc, "volunteer, volunteering, charity, donate, food drive, toy drive, service day"),
        c("idea", "lightbulb.fill", "Idea", .misc, "idea, brainstorm, workshop, seminar, talk"),
        c("flame", "flame.fill", "Campfire", .misc, "bonfire, campfire, bbq, barbecue, cookout, grill"),
        c("bolt", "bolt.fill", "Big Push", .misc, "launch, hackday, sprint"),
    ]

    private static let byID: [String: IconChoice] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    /// The icon stored under `id`, nil for none or one this app doesn't know.
    static func choice(_ id: String?) -> IconChoice? { id.flatMap { byID[$0] } }

    // MARK: Words

    /// A title's words, lowercased: apostrophes dropped ("Andrew's" is
    /// "andrews", "A's" is "as"), everything else not a letter or digit a
    /// break.
    static func words(_ text: String) -> [String] {
        let folded = text.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "’", with: "")
        return folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// A keyword's words, as `words` reads a title.
    private static let phrases: [(choice: IconChoice, words: [String])] = all.flatMap { choice in
        choice.keywords.map { (choice, words($0)) }.filter { !$0.1.isEmpty }
    }

    /// Whether a title's word is the keyword's: itself, its plural, or with
    /// the possessive's s left by dropping the apostrophe ("Andrew's
    /// recital" has "recital"; "recitals" too).
    private static func same(_ word: String, _ keyword: String) -> Bool {
        word == keyword || word == keyword + "s" || word == keyword + "es"
    }

    // MARK: Guessing

    /// Words that say little about what a thing is: any other keyword in the
    /// title wins over them ("Flight to Maui" is the beach, "Warriors game"
    /// basketball, "Family dinner" dinner).
    static let weak: Set<String> = [
        "trip", "travel", "vacation", "holiday", "getaway", "flight", "fly", "flying", "drive", "driving", "car",
        "home", "house", "family", "visit", "visiting", "stay", "tour", "park", "class", "lesson", "show",
        "game", "match", "run", "running", "call", "meeting", "review", "play", "boat", "pickup", "fall", "summer",
        "winter", "outdoor", "bus", "college", "service", "important", "big day", "appointment", "appt",
        // Who it's with says less than what it is: "Grandma's birthday".
        "grandma", "grandpa", "grandparents", "nana", "papa", "cousins", "aunt", "uncle", "in laws", "kids",
    ]

    /// The icon a title suggests, from `groups` only when given: a keyword
    /// that says something over a `weak` one, then the one that comes first,
    /// then the longer of two starting at the same word. "Big Sky Skiing" is
    /// skiing, "Kona Village / Spring Break" a beach, "Andrew's Recital"
    /// music. Nil when nothing matches.
    static func guess(_ title: String, in groups: Set<IconGroup>? = nil) -> IconChoice? {
        let words = words(title)
        guard !words.isEmpty else { return nil }
        // Lower is better: weak, then where it starts, then shorter.
        var best: (rank: (Int, Int, Int), choice: IconChoice)?
        for (choice, phrase) in phrases {
            if let groups, !groups.contains(choice.group) { continue }
            guard phrase.count <= words.count else { continue }
            for at in 0...(words.count - phrase.count) {
                let fits = phrase.indices.allSatisfy { i in
                    // Plurals only on a phrase's last word.
                    i == phrase.count - 1 ? same(words[at + i], phrase[i]) : words[at + i] == phrase[i]
                }
                guard fits else { continue }
                let rank = (weak.contains(phrase.joined(separator: " ")) ? 1 : 0, at, -phrase.count)
                if best.map({ rank < $0.rank }) ?? true { best = (rank, choice) }
                break
            }
        }
        return best?.choice
    }

    /// A trip's icon: the one picked, else a guess from its name among the
    /// travel and outdoors icons.
    static func icon(of trip: Trip) -> IconChoice? {
        choice(trip.icon) ?? guess(trip.name, in: IconGroup.forTrips)
    }

    /// An event's icon: the one picked, else a guess from its title.
    static func icon(stored: String?, title: String) -> IconChoice? {
        choice(stored) ?? guess(title)
    }

    // MARK: Searching

    /// The icons the picker's search finds: every word typed starts a word
    /// of the icon's name or keywords ("ski" finds Skiing, "bday" the cake),
    /// in the list's order. Everything for nothing typed.
    static func search(_ query: String) -> [IconChoice] {
        let typed = words(query)
        guard !typed.isEmpty else { return all }
        return all.filter { choice in
            let own = Set(words(choice.name) + choice.keywords.flatMap(words) + [choice.group.label.lowercased()])
            return typed.allSatisfy { t in own.contains { $0.hasPrefix(t) } }
        }
    }

    // MARK: Events' icons, by name

    /// The icon stored for `event`, under any name it can be under (as a
    /// star is: its Google id, else its row's id).
    static func stored(for event: CalEvent, in icons: [String: String]) -> String? {
        Stars.names(event).lazy.compactMap { icons[$0] }.first
    }

    /// Icons under a row's id whose event now has a Google id, which is the
    /// name that lasts a re-sync: each with the name it should have.
    static func settled(_ icons: [String: String], events: [CalEvent]) -> [(from: String, to: String)] {
        let rows = Dictionary(events.map { ($0.id.uuidString.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        return icons.keys.sorted().compactMap { target in
            guard let event = rows[target] else { return nil }
            let name = CalendarRules.hideTarget(event)
            return name == target ? nil : (target, name)
        }
    }
}
