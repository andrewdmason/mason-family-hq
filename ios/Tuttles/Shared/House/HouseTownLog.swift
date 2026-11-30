import Foundation
import simd

// The town everyone shares. A house and its purse are one person's (HouseStore.swift);
// what's done to somebody else's, or to the town, is kept on the website
// as a list of small things that happened (src/lib/tuttles/town.ts): a
// present or a note left at a door, somebody's plants watered, a surprise on
// a lawn, a treat for one of the pets, coins put towards something for the
// town. Each is made here with an id of its own and waits in a box until the
// website has it, so it works with no connection and is never kept twice.
// Back with the street comes the town as it stands: what's happened in the
// last three weeks, what each of the town's projects has had put to it,
// where each pet lives, and Mom and Dad.

/// Something that happened in the town.
struct HouseTownEvent: Codable, Equatable, Identifiable {
    /// What it carries: only what its kind has.
    struct Data: Codable, Equatable {
        /// A present: a thing from the catalogue ("bedroom.rug.space"), a keepsake ("keep:bouquet") or a find ("find:acorn").
        var item: String? = nil
        /// A few words with a present.
        var note: String? = nil
        /// A note's words.
        var text: String? = nil
        /// The plot watered ("bed.0").
        var plot: String? = nil
        /// A surprise: "flock", "gnomes", "ducks".
        var what: String? = nil
        /// "charlie" or "pippy".
        var pet: String? = nil
        var project: String? = nil
        var coins: Int? = nil
    }

    let id: String
    /// Who did it: their own id, whichever house they live in.
    let from: String
    /// The house it was done to: a kid's id, or "parents". Nil for a treat or a share of a project.
    var to: String? = nil
    /// "gift", "note", "water", "surprise", "treat" or "chip".
    let kind: String
    var data = Data()
    /// The day it was done, as the one who did it had it.
    let day: String
    /// When the website kept it. Nil while it's still waiting here.
    var at: String? = nil
}

/// The town as the website last had it.
struct HouseTownState: Codable, Equatable {
    struct Pet: Codable, Equatable {
        /// The house it lives at: whoever last gave it a treat.
        let home: String
        let from: String
    }

    /// Mom or Dad: who they are, how they look, and their own purse and pockets.
    struct Parent: Codable, Equatable {
        let kid: String
        let name: String
        /// "owner" (Dad) or "parent" (Mom).
        let role: String
        var look: MathLook?
        var state: HouseState?

        /// What the kids call them.
        var title: String { role == "owner" ? "Dad" : "Mom" }

        enum CodingKeys: String, CodingKey { case kid, name, role, look, state }

        init(kid: String, name: String, role: String, look: MathLook? = nil, state: HouseState? = nil) {
            (self.kid, self.name, self.role, self.look, self.state) = (kid, name, role, look, state)
        }

        // (A look or a house this build can't read is left out, rather than losing them.)
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kid = try c.decode(String.self, forKey: .kid)
            name = (try? c.decode(String.self, forKey: .name)) ?? ""
            role = (try? c.decode(String.self, forKey: .role)) ?? "parent"
            look = try? c.decode(MathLook.self, forKey: .look)
            state = try? c.decode(HouseState.self, forKey: .state)
        }
    }

    var events: [HouseTownEvent] = []
    /// Coins put towards each project, ever.
    var projects: [String: Int] = [:]
    var pets: [String: Pet] = [:]
    var parents: [Parent] = []

    init() {}

    enum CodingKeys: String, CodingKey { case events, projects, pets, parents }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        struct Loose<T: Decodable>: Decodable {
            let value: T?
            init(from decoder: Decoder) throws { value = try? T(from: decoder) }
        }
        events = ((try? c.decode([Loose<HouseTownEvent>].self, forKey: .events)) ?? []).compactMap(\.value)
        projects = (try? c.decode([String: Int].self, forKey: .projects)) ?? [:]
        pets = (try? c.decode([String: Pet].self, forKey: .pets)) ?? [:]
        parents = ((try? c.decode([Loose<Parent>].self, forKey: .parents)) ?? []).compactMap(\.value)
    }

    /// The town with what's still waiting to go up counted in: it's happened, as far as this phone's concerned.
    func with(_ waiting: [HouseTownEvent]) -> HouseTownState {
        var out = self
        let have = Set(events.map(\.id))
        for event in waiting where !have.contains(event.id) {
            out.events.append(event)
            switch event.kind {
            case "chip":
                if let project = event.data.project, let coins = event.data.coins { out.projects[project, default: 0] += coins }
            case "treat":
                // (Whoever gave it lives where they live: the one who made it knows, and says so in `to`.)
                if let pet = event.data.pet, let home = event.to { out.pets[pet] = Pet(home: home, from: event.from) }
            default: break
            }
        }
        return out
    }

    /// What's been done to a house that's still to be seen there, oldest first.
    func events(to house: String, kind: String) -> [HouseTownEvent] { events.filter { $0.to == house && $0.kind == kind } }
}

extension HouseTownEvent {
    /// How many days ago it was done, by the calendar: 0 today.
    func age(on today: String) -> Int {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        guard let a = f.date(from: day), let b = f.date(from: today) else { return 0 }
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }
}
