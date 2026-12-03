import MasonKit
import Observation
import SceneKit
import SwiftUI

// What there is to do about the town, for whoever's walking round it
// (HouseWalk.swift). This is where the house, the town everyone shares
// (HouseTownLog.swift) and the scene meet: from how things stand it works
// out what's standing about (a present on a step, a plant in its plot, a
// find in the grass, a sign at a building site, the neighbours, what's on
// the museum's plinths) and what can be used from where, and it does
// whatever using one of them means.
//
// Everything's worked out afresh from how things stand (`refresh`), so the
// town's the same on every device and nothing's kept in two places. What
// they do to their own house is kept there at once (HouseStore.perform);
// what they do to somebody else's, or to the town, goes in the box for the
// website (HouseStore.post), and shows here straight away.
//
// The rules of each thing are their own: HouseGarden, HouseFinds,
// HouseProjects, HouseMuseum, HouseNeighbours.

@MainActor
@Observable
final class HouseWalkabout {
    /// A card over the bottom of the screen for something that takes choosing.
    enum Sheet: Identifiable, Equatable {
        /// Leaving something at somebody's door: whose house.
        case visit(String)
        /// Planting one of their plots.
        case plant(String)
        /// Putting coins towards one of the town's projects.
        case project(String)
        /// Their book of finds, their pockets and their tools.
        case book
        /// With one of the girls at the Huzz House, or Nana (HuzzWalk.swift).
        case huzz(String)
        /// Their book of who's who out there, and how things stand with each.
        case hearts
        /// How they stand with the Order of the Hum (CultViews.swift).
        case order

        var id: String {
            switch self {
            case .visit(let key): "visit:\(key)"
            case .plant(let plot): "plant:\(plot)"
            case .project(let id): "project:\(id)"
            case .book: "book"
            case .huzz(let who): "huzz:\(who)"
            case .hearts: "hearts"
            case .order: "order"
            }
        }
    }

    /// Something said: by one of the neighbours, by a note, by a plinth's label.
    struct Said: Identifiable, Equatable {
        let id = UUID()
        var who: String
        var text: String
        var symbol = "bubble.left.fill"
        /// A line under it: the word they used and what it means.
        var footnote: String? = nil
        /// Ways of answering it, when there are any: picked with `answer(_:)` (Tuttles, HouseTuttles.swift).
        var replies: [String] = []
        /// How they sound, for somebody talking: it's typed out and babbled in it (HouseBabble.swift). Without one, it's
        /// all there at once, quietly.
        var voice: HouseVoice? = nil
    }

    /// Somebody of the family: who they are, what they're called, the house they live in, and their own house's purse and pockets.
    struct Person: Equatable {
        let id: String
        let name: String
        let home: String
        var state: HouseState?
        var look: MathLook?
        var grown = false
    }

    @ObservationIgnored let stage: HouseStage
    @ObservationIgnored let house = HouseStore.shared
    @ObservationIgnored private weak var store: ChatStore?

    /// Who's playing: their own id, the house they live in, and whether they're a kid, Dad ("owner") or Mom ("parent").
    private(set) var me = ""
    private(set) var home = ""
    private(set) var role = "kid"
    /// Walking about, not only looking (the parents' own view only looks).
    private(set) var playing = false

    /// What's in reach, for the button that uses it.
    var prompt: HouseTarget?
    var said: Said? {
        // (Whoever was stopped in the street for a chat goes on their way once it's over.)
        didSet {
            guard said == nil else { return }
            if holding != nil { holding = nil; stage.bustle.hold(nil) }
            stage.cult.hold(nil)
            // (And the Order lets go of whoever it had: caught in the Sanctum, or on the court. CultWalk.swift.)
            cult.closed()
        }
    }
    /// One of the people out walking, stood still for a chat (HouseChats.swift).
    @ObservationIgnored var holding: Int?
    /// What's said, being typed out on the card.
    @ObservationIgnored let speech = HouseSpeech()
    var toast: String?
    var sheet: Sheet?

    /// The day's practice, as far as it's got: it's what brings out more finds, and treats for the pets.
    @ObservationIgnored var vocabDone = false
    @ObservationIgnored var mathDone = false
    /// The words they're learning in Vocab just now, for the neighbours to use.
    @ObservationIgnored var words: [HouseNeighbours.Word] = []
    /// And for the girls at the Huzz House to use, with what it takes to tell whether he knows them (HuzzWalk.swift).
    @ObservationIgnored var vocab: [HuzzWord] = []

    /// How many things each neighbour has said today.
    @ObservationIgnored var turns: [String: Int] = [:]
    /// How far talking to Tuttles has got today, and what picking each of the replies he's waiting on does.
    @ObservationIgnored private(set) var tuttlesChat = HouseTuttles.Chat()
    @ObservationIgnored var answering: [() -> Void] = []
    /// Things that are there for a moment: water from a can.
    @ObservationIgnored private var effects: [(prop: HouseProp, until: Date)] = []
    /// Wheels to rent (HouseRides.swift), for as long as the town's on screen: every one there is, by its id; the
    /// one being ridden; where each that's been ridden was left; and when another's put out for each one wrecked.
    @ObservationIgnored private var bays: [String: HouseRide.Bay] = [:]
    @ObservationIgnored private(set) var rented: HouseRide.Bay?
    @ObservationIgnored private var parked: [String: (at: SIMD2<Float>, yaw: Float)] = [:]
    @ObservationIgnored private var wrecked: [String: Date] = [:]
    @ObservationIgnored private var wrecks = 0
    @ObservationIgnored private var telling = 0
    /// The day's finds, worked out once.
    @ObservationIgnored private var spotsFor: (key: String, spots: [HouseFinds.Spot], fish: [HouseFinds.Spot])?
    /// A pet that's just had a treat here, and is about to move house.
    @ObservationIgnored private var moving: Set<String> = []
    /// For the simulator: an odd thing that's going on whatever the clock says (`--house-odd saucer`).
    @ObservationIgnored var forcedScene: HouseBustle.Scene? = {
        let args = CommandLine.arguments
        return args.firstIndex(of: "--house-odd").flatMap { args.count > $0 + 1 ? HouseBustle.Scene(rawValue: args[$0 + 1]) : nil }
    }()

    /// The Huzz House, out on the bay: who's there, how things stand with each of them, and what's said (HuzzWalk.swift).
    @ObservationIgnored private(set) lazy var huzz = HuzzDesk(self)
    /// And everything to do with the Order of the Hum, up at the big place (CultWalk.swift).
    @ObservationIgnored private(set) lazy var cult = CultDesk(self)
    /// Told when a house has to be shown again: somebody's moved in to one, or out.
    @ObservationIgnored var reshow: (() -> Void)?

    init(stage: HouseStage) {
        self.stage = stage
    }

    // MARK: Who's who

    /// Whoever the app's being used as comes out to play.
    func begin(with store: ChatStore) {
        self.store = store
        begin(playing: !store.showingParentView, grown: store.playingAsSelf, mom: Session.shared.role == "parent")
        note(store)
    }

    /// Someone comes out to play: a kid, or (`grown`) Dad, or Mom. Not `playing`, they only look.
    func begin(playing: Bool, grown: Bool, mom: Bool = false) {
        self.playing = playing
        me = house.owner?.uuidString.lowercased() ?? "me"
        role = grown ? (mom ? "parent" : "owner") : "kid"
        home = grown ? HouseTown.parentsID : me
        stage.inReach = { [weak self] target in self?.prompt = target }
        stage.wrecked = { [weak self] kind, cause in self?.wreck(kind, into: cause) }
        stage.lapped = { [weak self] event, kind in self?.lap(event, on: kind) }
        if playing { stage.setPlayer(look: MathStore.shared.look, name: myName, home: home, grown: grown) }
    }

    /// What they're called in the town: their first name, or Dad or Mom.
    var myName: String {
        switch role {
        case "owner": "Dad"
        case "parent": "Mom"
        default: house.name.split(separator: " ").first.map(String.init) ?? house.name
        }
    }

    /// Look again at how the day's practice stands, and at the words being learned.
    func note(_ store: ChatStore) {
        let local = store.vocabOpenLocal()
        vocabDone = local?.home().overview?.isDoneToday ?? false
        mathDone = MathStore.shared.goalReachedToday
        if CommandLine.arguments.contains("--house-practised") { (vocabDone, mathDone) = (true, true) }
        guard let local else { return }
        vocab = HuzzWord.list(local)
        // The words still being learned, the ones seen most lately first.
        let learning = local.progress.values.filter { $0.stage < 3 && $0.item.hasPrefix("w:") }.sorted { ($0.lastSeenOn, $0.item) > ($1.lastSeenOn, $1.item) }
        words = learning.prefix(14).compactMap { p in
            local.content.item(p.item).map { HouseNeighbours.Word(word: $0.title, meaning: $0.meaning, example: $0.example) }
        }
    }

    /// The town and the family as last worked out, and what the store's stamp was then: both are asked for
    /// many times over in one look at the town, and neither changes unless the store does.
    @ObservationIgnored private var known: (stamp: Int, role: String, town: HouseTownState, people: [Person])?

    /// The town everyone shares, with what's waiting here counted in.
    var town: HouseTownState { fresh().town }

    /// Everyone in the family the town knows of: the kids on the street, and Mom and Dad.
    var people: [Person] { fresh().people }

    private func fresh() -> (town: HouseTownState, people: [Person]) {
        if let known, known.stamp == house.stamp, known.role == role + me { return (known.town, known.people) }
        let town = house.town
        let people = family(town)
        known = (house.stamp, role + me, town, people)
        return (town, people)
    }

    private func family(_ town: HouseTownState) -> [Person] {
        var out: [Person] = []
        for kid in house.street {
            let mine = kid.kid == me || kid.me
            out.append(Person(id: kid.kid, name: mine ? myName : kid.name, home: kid.kid, state: mine && playing ? house.state : kid.state, look: mine ? MathStore.shared.look : kid.look))
        }
        let parents = town.parents
        for parent in parents {
            // (A parent the town knows by another id, the demo's, is still them: there's one Dad and one Mom.)
            let mine = parent.kid == me || (role == parent.role && !parents.contains { $0.kid == me })
            out.append(Person(id: mine ? me : parent.kid, name: parent.title, home: HouseTown.parentsID, state: mine && playing ? house.state : parent.state,
                              look: mine ? MathStore.shared.look : parent.look, grown: true))
        }
        // (Whoever's playing, if the street hasn't heard of them yet: the demo, a first day with no connection.)
        if playing, !out.contains(where: { $0.id == me }) {
            out.append(Person(id: me, name: myName, home: home, state: house.state, look: MathStore.shared.look, grown: role != "kid"))
        }
        return out
    }

    func name(of id: String) -> String { id == me ? "you" : people.first { $0.id == id }?.name ?? "somebody" }

    /// "Oscar's", "Mom & Dad's": whose a house is, as it's said.
    func whose(_ key: String) -> String {
        if key == HouseTown.parentsID { return "Mom & Dad's" }
        return (people.first { $0.home == key }?.name ?? "their") + "'s"
    }

    /// "Oscar", "Mom & Dad": who a house is for.
    func dwellers(_ key: String) -> String {
        key == HouseTown.parentsID ? "Mom & Dad" : people.first { $0.home == key }?.name ?? "them"
    }

    /// Mom & Dad's house as it's shown: theirs as it comes, with each of them looking as they do in Math.
    func parentsShown() -> HouseShown {
        var shown = HouseTown.parents
        for parent in people where parent.home == HouseTown.parentsID {
            guard let look = parent.look else { continue }
            let first = parent.name == "Dad" || (town.parents.isEmpty && role == "owner")
            if first { shown.look = look } else { shown.partner = look }
        }
        return shown
    }

    /// Whether what was done to a house has been seen to by someone who lives there: a present opened, a surprise shooed.
    private func seen(_ event: HouseTownEvent, at key: String) -> Bool {
        people.contains { $0.home == key && $0.state?.did("got:\(event.id)") == true }
    }

    // MARK: Everything, as it stands

    /// Work out everything that's standing about the town and everything that can be used, from how things are now.
    func refresh() {
        let today = MathStore.day()
        if playing {
            earn(today)
            fold(today)
        }
        let town = self.town
        var homes: [String: String] = [:]
        for (pet, name) in [("charlie", "Charlie"), ("pippy", "Pippy")] { if let at = town.pets[pet]?.home { homes[name] = at } }
        stage.setPets(homes)
        var props: [HouseProp] = [], targets: [HouseTarget] = []
        museum(&props, &targets)
        projects(town, &props, &targets)
        residents(&props, &targets)
        tuttles(&props, &targets)
        rides(&props, &targets)
        huzz.standing(&props, &targets)
        cult.standing(&props, &targets)
        for key in stage.standingHouses.sorted() {
            doorstep(key, town, today, &props, &targets)
            garden(key, town, today, &props, &targets)
        }
        if playing {
            finds(town, today, &props, &targets)
            pets(&targets)
        }
        // Whatever odd thing is going on just now is there to be seen, and walked up to.
        let odd = HouseBustle.Scene.on(at: Date(), lit: stage.sky.lit)
        stage.bustle.set(scene: forcedScene ?? odd, lit: stage.sky.lit)
        if let scene = forcedScene ?? odd {
            let at = SIMD3(scene.at.x, 0, scene.at.y)
            targets.append(HouseTarget(id: "odd:\(scene.rawValue)", at: at, label: scene.label, reach: 4.5, symbol: "questionmark.bubble.fill"))
        }
        effects.removeAll { $0.until < Date() }
        props += effects.map(\.prop)
        stage.setProps(props)
        stage.setTargets(playing ? targets : [])
        // The people out walking can be stopped for a chat by whoever's playing (they're the stage's to place: HouseScene).
        stage.bustle.chatty = playing
    }

    /// Say something for a moment, over the top of the scene.
    func tell(_ text: String) {
        toast = text
        telling += 1
        let mine = telling
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3.6))
            if self?.telling == mine { self?.toast = nil }
        }
    }

    /// What's been done goes to the website, and the town's looked at again.
    func sent() {
        refresh()
        guard let store else { return }
        Task { @MainActor [weak self] in
            await HouseStore.shared.sync(with: store)
            self?.refresh()
        }
    }

    // MARK: Using what's in reach

    /// Use whatever's in reach (the E key, or the button).
    func use() {
        guard playing, let target = stage.act() else { return }
        // (Somebody stopped for a chat is let go of, unless it's them again.)
        if let n = holding, target.id != "walker:\(n)" { holding = nil; stage.bustle.hold(nil) }
        let parts = target.id.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        switch parts[0] {
        case "plot": usePlot(parts[1])
        case "find": useFind(parts[1])
        case "door": sheet = .visit(parts[1]); MathAudio.shared.play("tap", volume: 0.4)
        case "open": open(parts[1])
        case "shoo": shoo(parts[1])
        case "sign": sheet = .project(parts[1]); MathAudio.shared.play("tap", volume: 0.4)
        case "talk": talk(parts[1])
        case "walker": if let n = Int(parts[1]) { talkToWalker(n) }
        case "tuttles": talkToTuttles()
        case "ride": if parts[1] == "off" { hopOff() } else { rent(parts[1]) }
        case "huzz": huzz.use(parts[1])
        case "cult", "cultin": cult.use(parts[1])
        case "plinth": look(parts[1])
        case "pet": pet(parts[1])
        case "odd":
            if let scene = HouseBustle.Scene(rawValue: parts[1]) { lookAt(scene) }
        default: break
        }
    }

    // MARK: Wheels to rent

    /// The scooters and eBikes about the town, where each now is: the ones along the streets and the two outside
    /// each of the family's houses, less the one being ridden and any that's just been wrecked.
    private func rides(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        // (Home again with the button, or put somewhere else: what they were on stays where it started.)
        if rented != nil, stage.riding == nil { rented = nil }
        var all = HouseRide.town
        for key in stage.standingHouses.sorted() {
            if let door = stage.door(of: key) { all += HouseRide.doorstep(of: key, door: door, open: stage.open) }
        }
        bays = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let now = Date()
        for bay in all where bay.id != rented?.id {
            // One that's wrecked is gone for a while; then the company puts another out where it started.
            if let back = wrecked[bay.id] {
                if back > now { continue }
                wrecked[bay.id] = nil
            }
            let left = parked[bay.id]
            let spot = left?.at ?? bay.at
            let at = SIMD3(spot.x, HouseTown.height(at: spot) ?? 0, spot.y)
            // (Left stood up where it was got off; as it was found, as often as not on its side.)
            let lying = left == nil && bay.lying
            props.append(HouseProp(key: "ride:\(bay.id):\(Int(spot.x * 10)):\(Int(spot.y * 10))", model: "ride:\(bay.kind.rawValue)" + (lying ? ":lying" : ""),
                                   at: at, yaw: left?.yaw ?? bay.yaw))
            if playing {
                targets.append(HouseTarget(id: "ride:\(bay.id)", at: at, label: "Rent the \(bay.kind.name) · \(HouseRide.cost) coins", reach: 1.6, symbol: bay.kind.symbol))
            }
        }
    }

    /// Rent the one in reach: three coins, and they're on it.
    private func rent(_ id: String) {
        guard stage.riding == nil, let bay = bays[id] else { return }
        guard house.perform(.spend(coins: HouseRide.cost)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            tell("It's \(HouseRide.cost) coins to rent the \(bay.kind.name).")
            return
        }
        rented = bay
        stage.ride(bay.kind)
        MathAudio.shared.play("ride-unlock", volume: 0.7)
        #if os(macOS)
        tell("W goes, S brakes, A and D steer. E hops off, 1 \(bay.kind == .scooter ? "sounds the horn" : "rings the bell").")
        #else
        tell(bay.kind == .scooter ? "Off you go. Mind the trees." : "Off you go. It's quicker than it looks.")
        #endif
        sent()
    }

    /// Off it, and it's left where it stopped, for whoever wants it next.
    private func hopOff() {
        // (Got off at any speed, it's stopped with a skid.)
        let fast = stage.pace > 3.5
        guard let spot = stage.hopOff() else { return }
        if fast { MathAudio.shared.play("skid", volume: 0.5) }
        // (Beside them, not under them.)
        let aside = SIMD2(cos(spot.yaw), -sin(spot.yaw)) * Float(0.55)
        if let bay = rented { parked[bay.id] = (spot.at + aside, spot.yaw) }
        rented = nil
        MathAudio.shared.play("ride-lock", volume: 0.6)
        refresh()
    }

    /// They've ridden it into something: it's gone, and another's put out where it started in a little while.
    private func wreck(_ kind: HouseRide.Kind, into cause: HouseRide.Cause) {
        if let bay = rented {
            parked[bay.id] = nil
            wrecked[bay.id] = Date().addingTimeInterval(HouseRide.replaced)
        }
        rented = nil
        tell(HouseRide.line(kind, into: cause, n: wrecks))
        wrecks += 1
        refresh()
    }

    // MARK: Treats and waterings

    /// A treat for the pets for each of the day's goals done.
    private func earn(_ today: String) {
        var won = 0
        if vocabDone, house.perform(.treat(key: "treat:vocab:\(today)")) { won += 1 }
        if mathDone, house.perform(.treat(key: "treat:math:\(today)")) { won += 1 }
        if won > 0 { tell(won == 1 ? "A treat for the pets, for today's practice." : "Two treats for the pets, for today's practice.") }
    }

    /// Which plots of the house they live in are theirs: all four of a kid's; at Mom & Dad's, Dad's are the first two and Mom's the others.
    private func mine(_ n: Int) -> Bool { role == "kid" || (role == "owner") == (n < 2) }

    /// Whose plot it is, in a house.
    private func gardener(_ key: String, _ n: Int) -> Person? {
        let living = people.filter { $0.home == key }
        if key != HouseTown.parentsID { return living.first }
        return living.first { ($0.name == "Dad") == (n < 2) }
    }

    /// Anything somebody else has watered in their plots goes into their own house's account of them, so it's kept.
    private func fold(_ today: String) {
        for event in town.events(to: home, kind: "water") {
            guard let plot = event.data.plot, event.from != me, house.state.garden[plot] != nil else { continue }
            house.perform(.water(plot: plot, day: event.day, by: event.from))
        }
    }

    // MARK: The garden

    /// Where a house's plots are, in the town: two either side of its front path. One with something built on it isn't there.
    private func plots(of key: String) -> [(n: Int, at: SIMD2<Float>)] {
        guard let door = stage.door(of: key) else { return [] }
        var out: [(n: Int, at: SIMD2<Float>)] = []
        for n in 0..<HouseGarden.plots {
            // Two rows out from the door, the first two plots on one side of the path and the others on the other.
            let along: Float = 2.5 + Float(n % 2) * 1.15
            let across: Float = n < 2 ? -1.15 : 1.15
            let p: SIMD2<Float> = door.at + door.out * along + door.side * across
            if stage.open(p) { out.append((n, p)) }
        }
        return out
    }

    /// The days somebody else has watered a plot that its owner's house hasn't heard of yet, and who did.
    private func waterings(_ key: String, _ plot: String, since planted: String, _ town: HouseTownState) -> (days: [String], friends: [String]) {
        let events = town.events(to: key, kind: "water").filter { $0.data.plot == plot && $0.day >= planted }
        return (events.map(\.day), events.map(\.from))
    }

    private func garden(_ key: String, _ town: HouseTownState, _ today: String, _ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        for (n, at) in plots(of: key) {
            let plot = HouseGarden.plot(n)
            let owner = gardener(key, n)
            let plant = owner?.state?.garden[plot]
            let spot = SIMD3(at.x, 0, at.y)
            let id = "plot:\(key):\(n)"
            guard let plant, let kind = HouseGarden.kind(plant.kind) else {
                props.append(HouseProp(key: "\(id):bare", model: "plot", at: spot))
                if playing, key == home, mine(n) {
                    targets.append(HouseTarget(id: id, at: spot, label: "Plant something", reach: 1.25, symbol: "leaf.fill"))
                }
                continue
            }
            let more = waterings(key, plot, since: plant.planted, town)
            let wet = HouseGarden.watered(plant, today: today, also: more.days)
            let model = HouseGarden.model(plant, today: today, also: more.days, friends: more.friends)
            let over = HouseGarden.over(plant, today: today)
            props.append(HouseProp(key: "\(id):\(wet ? "wet" : "dry")", model: wet ? "plot:wet" : "plot", at: spot))
            props.append(HouseProp(key: "\(id):\(model)", model: model, at: spot + SIMD3(0, HouseTownProps.plotSoil, 0), pops: true))
            guard playing else { continue }
            let ready = HouseGarden.stage(plant, today: today, also: more.days) >= 3
            if key == home, mine(n) {
                if over {
                    targets.append(HouseTarget(id: id, at: spot, label: "Clear away the \(kind.name)", reach: 1.25, symbol: "leaf.fill"))
                } else if ready {
                    targets.append(HouseTarget(id: id, at: spot, label: "Pick the \(kind.name)", reach: 1.25, symbol: kind.flower ? "camera.macro" : "carrot.fill"))
                } else if !wet {
                    targets.append(HouseTarget(id: id, at: spot, label: "Water the \(kind.name)", reach: 1.25, symbol: "drop.fill"))
                }
            } else if !ready, !wet {
                targets.append(HouseTarget(id: id, at: spot, label: "Water \(owner?.name ?? "their")'s \(kind.name)", reach: 1.25, symbol: "drop.fill"))
            }
        }
    }

    private func usePlot(_ rest: String) {
        // "<house>:<n>"
        guard let cut = rest.lastIndex(of: ":"), let n = Int(rest[rest.index(after: cut)...]) else { return }
        let key = String(rest[..<cut]), plot = HouseGarden.plot(n), today = MathStore.day()
        let at = plots(of: key).first { $0.n == n }?.at
        func splash() {
            guard let at else { return }
            effects.append((HouseProp(key: "fx:water:\(key):\(n):\(Date().timeIntervalSince1970)", model: "watering", at: SIMD3(at.x, 0.25, at.y), pops: true), Date().addingTimeInterval(1.3)))
            MathAudio.shared.play("pour", volume: 0.5)
        }
        guard key == home, mine(n) else {
            // Somebody else's: a day's water from a friend, and it'll come up gold.
            guard let owner = gardener(key, n), let plant = owner.state?.garden[plot], let kind = HouseGarden.kind(plant.kind) else { return }
            house.post("water", to: key, data: .init(plot: plot))
            splash()
            tell("Watered. \(owner.name)'s \(kind.name) will come up gold.")
            sent()
            return
        }
        guard let plant = house.state.garden[plot], let kind = HouseGarden.kind(plant.kind) else {
            sheet = .plant(plot)
            MathAudio.shared.play("tap", volume: 0.4)
            return
        }
        let more = waterings(key, plot, since: plant.planted, town)
        if HouseGarden.over(plant, today: today) {
            house.perform(.harvest(plot: plot, coins: 0, day: today))
            MathAudio.shared.play("dig", volume: 0.55)
            tell("Cleared. The plot's ready for something new.")
        } else if HouseGarden.stage(plant, today: today, also: more.days) >= 3 {
            let gold = HouseGarden.gold(plant, also: more.friends)
            if kind.flower {
                house.perform(.harvest(plot: plot, coins: 0, day: today))
                house.perform(.pocket(what: "bouquet", by: 1))
                MathAudio.shared.play("grass-2", volume: 0.5)
                MathAudio.shared.play("equip", volume: 0.5, delay: 0.12)
                tell("A bunch of \(gold ? "golden " : "")\(kind.name), to leave at somebody's door.")
            } else {
                let coins = HouseGarden.pays(plant, also: more.friends)
                house.perform(.harvest(plot: plot, coins: coins, day: today))
                MathAudio.shared.play("grass-1", volume: 0.5)
                MathAudio.shared.play("buy", volume: 0.7, delay: 0.12)
                tell(gold ? "A prize \(kind.name == "pumpkin" ? "pumpkin" : "crop of \(kind.name)"): \(coins) coins." : "Picked: \(coins) coins.")
            }
        } else {
            house.perform(.water(plot: plot, day: today, by: nil))
            splash()
        }
        sent()
    }

    /// The seeds there are to plant: what each costs, or nothing for one they're carrying.
    func seeds() -> [(kind: HouseGarden.Kind, carried: Int)] {
        HouseGarden.kinds.map { ($0, house.state.carrying("seed:\($0.id)")) }
    }

    /// Plant one of their plots: with a seed from their pockets if they have one, or one bought now.
    @discardableResult
    func plant(_ kind: HouseGarden.Kind, in plot: String) -> Bool {
        let free = house.state.carrying("seed:\(kind.id)") > 0
        guard house.perform(.plant(kind: kind.id, plot: plot, day: MathStore.day(), coins: free ? 0 : kind.seed)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            return false
        }
        MathAudio.shared.play("dig", volume: 0.55)
        MathAudio.shared.play("equip", volume: 0.5, delay: 0.2)
        tell("Planted. Water it tomorrow, and the day after.")
        sheet = nil
        sent()
        return true
    }

    // MARK: Finds

    private func spots(_ today: String) -> (spots: [HouseFinds.Spot], fish: [HouseFinds.Spot]) {
        let key = "\(me)|\(today)"
        if let hit = spotsFor, hit.key == key { return (hit.spots, hit.fish) }
        let made = (HouseFinds.spots(for: me, day: today), HouseFinds.fish(for: me, day: today))
        spotsFor = (key, made.0, made.1)
        return made
    }

    /// The day's finds that are out and not yet picked up.
    private func out(_ town: HouseTownState, _ today: String) -> [HouseFinds.Spot] {
        let all = spots(today)
        var out = Array(all.spots.filter { $0.n < HouseFinds.count(vocabDone: vocabDone, mathDone: mathDone) })
        // What the tide's left on the beach: a couple whatever happens, and one more for each of the day's goals.
        out += HouseFinds.beach(for: me, day: today).prefix(HouseFinds.beachCount(vocabDone: vocabDone, mathDone: mathDone))
        if (town.projects["pond"] ?? 0) >= (HouseProjects.project("pond")?.cost ?? .max) { out += all.fish }
        return out.filter { !house.state.did($0.key(today)) }
    }

    private func finds(_ town: HouseTownState, _ today: String, _ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        for spot in out(town, today) {
            let at = SIMD3(spot.at.x, 0, spot.at.y)
            let id = "find:\(spot.n)"
            let thing = HouseFinds.kind(spot.kind)?.name.lowercased() ?? "packet of seeds"
            let has = spot.sort.tool.map { house.state.tools.contains($0) } ?? true
            switch spot.sort {
            case .ground, .beach:
                // (A packet of seeds looks like a seed in the ground with its marker.)
                props.append(HouseProp(key: "\(id):\(spot.kind)", model: spot.kind == HouseFinds.seeds ? "plant:sunflower:0" : "find:\(spot.kind)", at: at, glows: true))
                targets.append(HouseTarget(id: id, at: at, label: "Pick up the \(thing)", reach: 1.5, symbol: "hand.point.up.left.fill"))
            case .bug:
                props.append(HouseProp(key: "\(id):\(spot.kind)", model: "find:\(spot.kind)", at: at))
                targets.append(HouseTarget(id: id, at: at, label: has ? "Catch the \(thing)" : "A \(thing): you'd need a net", reach: 1.8, symbol: "ladybug.fill"))
            case .dig:
                props.append(HouseProp(key: "\(id):dig", model: "dig", at: at + SIMD3(0, 0.01, 0), glows: true))
                targets.append(HouseTarget(id: id, at: at, label: has ? "Dig here" : "Something's buried: you'd need a shovel", reach: 1.5, symbol: "arrow.down.to.line"))
            case .fish:
                props.append(HouseProp(key: "\(id):ripple", model: "ripple", at: at + SIMD3(0, 0.03, 0)))
                targets.append(HouseTarget(id: id, at: at, label: has ? "Cast a line" : "Something's rising: you'd need a rod", reach: 2.9, symbol: "fish.fill"))
            }
        }
    }

    private func useFind(_ rest: String) {
        let today = MathStore.day()
        guard let n = Int(rest), let spot = out(town, today).first(where: { $0.n == n }) else { return }
        if let tool = spot.sort.tool, !house.state.tools.contains(tool) {
            MathAudio.shared.play("deny", volume: 0.5)
            let name = HouseFinds.tools.first { $0.id == tool }?.name.lowercased() ?? tool
            tell("That takes a \(name). There's one in your book of finds.")
            return
        }
        if spot.kind == HouseFinds.seeds {
            // A packet of seeds: one of the flowers, or now and then something to eat.
            var rng = MathRNG(seed: HouseFinds.seed(me, today + ":seeds:" + rest))
            let kind = HouseGarden.kinds[rng.int(HouseGarden.kinds.count)]
            guard house.perform(.mark(key: spot.key(today))) else { return }
            house.perform(.pocket(what: "seed:\(kind.id)", by: 1))
            MathAudio.shared.play("paper", volume: 0.55)
            MathAudio.shared.play("equip", volume: 0.5, delay: 0.15)
            tell("A packet of seeds: \(kind.name). Plant them by your front path.")
            sent()
            return
        }
        guard let kind = HouseFinds.kind(spot.kind) else { return }
        let first = (house.state.found[kind.id] ?? 0) == 0
        guard house.perform(.find(kind: kind.id, key: spot.key(today))) else { return }
        // How it was got: dug up, fished out, netted, or picked up off the grass or the sand.
        switch spot.sort {
        case .dig: MathAudio.shared.play("dig", volume: 0.6)
        case .fish: MathAudio.shared.play("plop", volume: 0.6)
        case .bug: MathAudio.shared.play("throw", volume: 0.45)
        case .ground, .beach: MathAudio.shared.play("grass-3", volume: 0.45)
        }
        MathAudio.shared.play(first ? "goal" : "equip", volume: 0.6, delay: 0.22)
        if first {
            said = Said(who: "New find: \(kind.name)", text: kind.blurb, symbol: "sparkles", footnote: "It's in your book, and in your pockets to give somebody.")
            // A prize for every few kinds found.
            let kinds = house.state.found.count
            if kinds % HouseFinds.prizeEvery == 0, HouseStore.shared.pay(key: "finds:\(kinds)", coins: HouseFinds.prize, gems: 0, from: "finds") {
                tell("\(kinds) kinds of find: \(HouseFinds.prize) coins.")
            }
        } else {
            tell("\(kind.name). That's \(house.state.found[kind.id] ?? 1) you've found.")
        }
        sent()
    }

    /// Buy one of the tools.
    @discardableResult
    func buy(tool id: String) -> Bool {
        guard let tool = HouseFinds.tools.first(where: { $0.id == id }), house.perform(.tool(id, coins: tool.coins)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            return false
        }
        MathAudio.shared.play("buy", volume: 0.7)
        sent()
        return true
    }

    // MARK: At a door

    /// What can be left at a door for nothing much: what it's called, what it costs, and what stands on the step.
    static let keepsakes: [(id: String, name: String, coins: Int, model: String, blurb: String)] = [
        ("bouquet", "A bunch of flowers", 30, "bouquet", "Free, if you've picked one from your own garden."),
        ("cookies", "A plate of cookies", 40, "cookies", "Still warm, somehow."),
        ("balloons", "Balloons", 50, "balloons", "For no reason. The best reason."),
    ]

    /// What can be left on a lawn for a laugh.
    static let surprises: [(id: String, name: String, coins: Int, shoo: String, blurb: String)] = [
        ("flock", "A flock of flamingos", 60, "Shoo the flamingos", "Seven of them, plastic, all over the lawn."),
        ("gnomes", "A gathering of gnomes", 60, "Send the gnomes home", "Five, in a huddle, up to something."),
        ("ducks", "A raft of ducks", 60, "Round up the ducks", "Six rubber ducks, wherever they'll fit."),
    ]

    /// How many days something left at a door is there to be seen.
    static let keeps = 3

    private func doorstep(_ key: String, _ town: HouseTownState, _ today: String, _ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        guard let door = stage.door(of: key) else { return }
        func ground(_ p: SIMD2<Float>, _ y: Float = 0) -> SIMD3<Float> { SIMD3(p.x, y, p.y) }
        let facing = atan2(door.out.x, door.out.y)
        let atHome = playing && key == home
        // Presents and notes not yet opened, in a row against the wall beside the door; what's been opened and is
        // a thing to look at, the other side, for a few days.
        var waiting = 0, shown = 0
        for event in town.events.filter({ $0.to == key && ($0.kind == "gift" || $0.kind == "note") }) {
            let opened = seen(event, at: key)
            if !opened {
                guard waiting < 5 else { continue }
                let along: Float = 1.05 + 0.6 * Float(waiting)
                let at: SIMD2<Float> = door.at - door.out * Float(0.95) + door.side * along
                waiting += 1
                let wraps = ["parcel", "parcel:blue", "parcel:green", "parcel:gold"]
                let model = event.kind == "note" ? "letter" : wraps[Int(HouseFinds.seed(event.id, "wrap") % UInt64(wraps.count))]
                props.append(HouseProp(key: "open:\(event.id)", model: model, at: ground(at), yaw: facing, pops: true))
                if atHome {
                    let from = name(of: event.from)
                    targets.append(HouseTarget(id: "open:\(event.id)", at: ground(at), label: event.kind == "note" ? "Read the note from \(from)" : "Open the present from \(from)",
                                               reach: 1.5, symbol: event.kind == "note" ? "envelope.fill" : "gift.fill"))
                }
            } else if let item = event.data.item, item.hasPrefix("keep:"), event.age(on: today) <= Self.keeps, shown < 3,
                      let keepsake = Self.keepsakes.first(where: { "keep:\($0.id)" == item }) {
                let along: Float = 1.05 + 0.65 * Float(shown)
                let at: SIMD2<Float> = door.at - door.out * Float(0.95) - door.side * along
                shown += 1
                props.append(HouseProp(key: "keep:\(event.id)", model: keepsake.model, at: ground(at), yaw: facing))
            }
        }
        // Surprises on the lawn, until whoever lives there has seen to them.
        for event in town.events(to: key, kind: "surprise") where event.age(on: today) <= Self.keeps && !seen(event, at: key) {
            guard let what = event.data.what, let surprise = Self.surprises.first(where: { $0.id == what }) else { continue }
            let sideways: Float = what == "gnomes" ? -3.7 : 3.7
            let out: Float = what == "ducks" ? 4.6 : 2.6
            var at: SIMD2<Float> = door.at + door.out * out + door.side * sideways
            if !stage.open(at) { at += door.out * Float(2.5) }
            props.append(HouseProp(key: "shoo:\(event.id)", model: what, at: ground(at, what == "ducks" ? 0.06 : 0), yaw: facing, pops: true))
            if atHome {
                targets.append(HouseTarget(id: "shoo:\(event.id)", at: ground(at), label: "\(surprise.shoo) (from \(name(of: event.from)))", reach: 2.4, symbol: "hand.wave.fill"))
            }
        }
        // And for a visitor, the step itself: somewhere to leave something.
        if playing, key != home {
            targets.append(HouseTarget(id: "door:\(key)", at: ground(door.at), label: "Leave something for \(dwellers(key))", reach: 1.2, symbol: "gift.fill"))
        }
    }

    /// Open a present or a note left at their door.
    private func open(_ id: String) {
        guard let event = town.events.first(where: { $0.id == id }) else { return }
        let from = name(of: event.from).capitalizedFirst
        let key = "got:\(id)"
        // (Paper, either way: an envelope, or the wrapping coming off.)
        MathAudio.shared.play("paper", volume: 0.6)
        MathAudio.shared.play("goal", volume: 0.55, delay: 0.2)
        if event.kind == "note" {
            house.perform(.receive(item: nil, key: key))
            said = Said(who: "A note from \(from)", text: event.data.text ?? "It's blank. Mysterious.", symbol: "envelope.open.fill")
        } else if let item = event.data.item {
            let note = event.data.note.map { " \u{201C}\($0)\u{201D}" } ?? ""
            if item.hasPrefix("keep:"), let keepsake = Self.keepsakes.first(where: { "keep:\($0.id)" == item }) {
                house.perform(.receive(item: nil, key: key))
                said = Said(who: "From \(from)", text: "\(keepsake.name), left at your door.\(note)", symbol: "gift.fill", footnote: "It'll stay by the door for a few days.")
            } else if item.hasPrefix("find:"), let kind = HouseFinds.kind(String(item.dropFirst(5))) {
                house.perform(.find(kind: kind.id, key: key))
                said = Said(who: "From \(from)", text: "\(kind.name). \(kind.blurb)\(note)", symbol: "gift.fill", footnote: "It's in your book of finds now.")
            } else if let thing = HouseCatalog.item(item) {
                house.perform(.receive(item: item, key: key))
                let room = item.split(separator: ".").first.map(String.init).flatMap(HouseCatalog.room)?.name.lowercased()
                said = Said(who: "From \(from)", text: "\(thing.name). \(thing.blurb)\(note)", symbol: "gift.fill",
                            footnote: "It's yours. Put it out from Decorate\(room.map { ", in the \($0)" } ?? "").")
            } else {
                house.perform(.receive(item: nil, key: key))
                said = Said(who: "From \(from)", text: "Something this version of the app can't unwrap. Update it and look again.", symbol: "gift.fill")
            }
        }
        sent()
    }

    /// See to a surprise on their lawn.
    private func shoo(_ id: String) {
        guard let event = town.events.first(where: { $0.id == id }) else { return }
        house.perform(.receive(item: nil, key: "got:\(id)"))
        MathAudio.shared.play("throw", volume: 0.5)
        MathAudio.shared.play("equip", volume: 0.5, delay: 0.15)
        tell("Off they go. \(name(of: event.from).capitalizedFirst) will be pleased with that.")
        sent()
    }

    /// The things from the catalogue that could be given to a house: for rooms it has, not what they have already, and nothing that's gems.
    func presents(for key: String) -> [(room: HouseRoom, items: [(spot: HouseSpot, item: HouseItem)])] {
        guard key != HouseTown.parentsID, let state = people.first(where: { $0.home == key })?.state else { return [] }
        let given = Set(town.events(to: key, kind: "gift").compactMap(\.data.item))
        var out: [(room: HouseRoom, items: [(spot: HouseSpot, item: HouseItem)])] = []
        for room in HouseCatalog.everything where state.has(room: room.id) {
            var items: [(spot: HouseSpot, item: HouseItem)] = []
            for spot in room.spots {
                for item in spot.items where item.coins > 0 && item.gems == 0 && !state.owns(item) && !given.contains(item.id) {
                    items.append((spot, item))
                }
            }
            if !items.isEmpty { out.append((room, items)) }
        }
        return out
    }

    /// The finds they're carrying, to give away.
    var carriedFinds: [(kind: HouseFinds.Kind, count: Int)] {
        var out: [(kind: HouseFinds.Kind, count: Int)] = []
        for kind in HouseFinds.kinds {
            let n = house.state.carrying("find:\(kind.id)")
            if n > 0 { out.append((kind, n)) }
        }
        return out
    }

    /// Whether they've left a surprise at a house today already: one a day for each.
    func surprised(_ key: String) -> Bool {
        let today = MathStore.day()
        return town.events(to: key, kind: "surprise").contains { $0.from == me && $0.day == today }
    }

    private func left(_ what: String, at key: String) {
        MathAudio.shared.play("buy", volume: 0.7)
        sheet = nil
        tell("\(what) left for \(dwellers(key)).")
        sent()
    }

    /// Leave a note at a door.
    func leave(note text: String, at key: String) {
        let text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(110))
        guard !text.isEmpty else { return }
        house.post("note", to: key, data: .init(text: text))
        MathAudio.shared.play("paper", volume: 0.55)
        left("A note", at: key)
    }

    /// Leave flowers, cookies or balloons: bought, or (flowers) a bunch from their own garden.
    func leave(keepsake id: String, note: String = "", at key: String) {
        guard let keepsake = Self.keepsakes.first(where: { $0.id == id }) else { return }
        if id == "bouquet", house.state.carrying("bouquet") > 0 {
            house.perform(.pocket(what: "bouquet", by: -1))
        } else if !house.perform(.spend(coins: keepsake.coins)) {
            MathAudio.shared.play("deny", volume: 0.6)
            return
        }
        house.post("gift", to: key, data: .init(item: "keep:\(id)", note: Self.short(note)))
        left(keepsake.name, at: key)
    }

    /// Leave something for their house, paid for now.
    func leave(item: HouseItem, note: String = "", at key: String) {
        guard house.perform(.spend(coins: item.coins)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            return
        }
        house.post("gift", to: key, data: .init(item: item.id, note: Self.short(note)))
        left("A present", at: key)
    }

    /// Leave one of the finds they're carrying.
    func leave(find kind: HouseFinds.Kind, at key: String) {
        guard house.state.carrying("find:\(kind.id)") > 0 else { return }
        house.perform(.pocket(what: "find:\(kind.id)", by: -1))
        house.post("gift", to: key, data: .init(item: "find:\(kind.id)"))
        left("The \(kind.name.lowercased())", at: key)
    }

    /// Leave a surprise on their lawn.
    func leave(surprise id: String, at key: String) {
        guard let surprise = Self.surprises.first(where: { $0.id == id }), !surprised(key), house.perform(.spend(coins: surprise.coins)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            return
        }
        house.post("surprise", to: key, data: .init(what: id))
        MathAudio.shared.play("buy", volume: 0.7)
        sheet = nil
        tell("Done. They'll find them next time they're home.")
        sent()
    }

    /// A few words to go with a present: none, if there aren't any.
    private static func short(_ note: String) -> String? {
        let text = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(110))
        return text.isEmpty ? nil : text
    }

    // MARK: The pets

    private func pets(_ targets: inout [HouseTarget]) {
        for name in ["Charlie", "Pippy"] {
            guard let at = stage.pet(name), !moving.contains(name) else { continue }
            let floor = Int(((at.y + 0.25) / HousePlan.storey).rounded(.down))
            let treat = house.state.carrying("treat") > 0
            targets.append(HouseTarget(id: "pet:\(name)", at: at, label: treat ? "Give \(name) a treat" : "Pat \(name)", reach: 1.7,
                                       house: floor == 0 ? nil : stage.openHouse, floor: floor, symbol: "pawprint.fill"))
        }
    }

    private func pet(_ name: String) {
        stage.life.delight(name)
        MathAudio.shared.play("equip", volume: 0.5)
        // What they're thinking, in a voice of their own.
        let turn = turns["pet:\(name)", default: Int(HouseFinds.seed(name, MathStore.day()) % 4)]
        turns["pet:\(name)"] = turn + 1
        answering = []
        said = Said(who: name, text: HouseChats.thought(name, turn: turn), symbol: "pawprint.fill",
                    footnote: house.state.carrying("treat") > 0 ? nil : "A treat would go down better: there's one for each of the day's goals, and Dumpling has one for a word.",
                    voice: HouseChats.petVoice(name))
        guard house.state.carrying("treat") > 0 else { return }
        house.perform(.pocket(what: "treat", by: -1))
        let lives = town.pets[name.lowercased()]?.home ?? HouseTown.parentsID
        house.post("treat", to: home, data: .init(pet: name.lowercased()))
        if lives == home {
            tell("\(name)'s staying right here.")
            sent()
        } else {
            // Off to theirs: a moment to enjoy the treat first.
            tell("\(name)'s coming to live at \(home == HouseTown.parentsID ? "Mom & Dad's" : "yours").")
            moving.insert(name)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2.6))
                self?.moving.remove(name)
                self?.sent()
            }
        }
    }

    // MARK: The town's projects

    private func projects(_ town: HouseTownState, _ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        var built: [String] = []
        let season = HouseSeason.now
        for project in HouseProjects.all {
            let have = town.projects[project.id] ?? 0
            let at = SIMD3(project.place.at.x, 0, project.place.at.y)
            let sign = at + SIMD3(project.place.sign.x, 0, project.place.sign.y)
            if have >= project.cost {
                if HouseProjects.shown(project, season: season) {
                    props.append(HouseProp(key: "built:\(project.id)", model: project.model, at: at, pops: true))
                    built.append(project.id)
                } else {
                    props.append(HouseProp(key: "sign:\(project.id):later", model: "sign|\(project.name)|Back in December", at: sign))
                }
            } else {
                if project.site { props.append(HouseProp(key: "site:\(project.id)", model: "site", at: at)) }
                props.append(HouseProp(key: "sign:\(project.id):\(have)", model: "sign|\(project.name)|\(have.formatted()) of \(project.cost.formatted())", at: sign))
                targets.append(HouseTarget(id: "sign:\(project.id)", at: sign, label: "Chip in to \(project.name.lowercased())", reach: 1.9, symbol: "hammer.fill"))
            }
        }
        // The BMX track: the two bumps it comes with (until there are rollers in their place), and a board by its gate.
        if !built.contains("bmx-rollers") { props.append(HouseProp(key: "bmx:bumps", model: "bmx:bumps", at: .zero)) }
        let bought = HouseBMX.projects.filter { built.contains($0.id) }.count
        let words = built.contains("bmx-clock") && bestLap != nil ? "Best lap: \(HouseBMX.time(Float(bestLap ?? 0)))"
            : bought == HouseBMX.projects.count ? "All built" : bought == 0 ? "More to come" : "\(bought) of \(HouseBMX.projects.count) built"
        let gate = HouseBMX.trail[HouseBMX.trail.count - 1] + SIMD2(-3.1, -1.5)
        props.append(HouseProp(key: "sign:bmx:\(words)", model: "sign|BMX Track|\(words)", at: SIMD3(gate.x, 0, gate.y)))
        let ground = HouseProjects.ground(built: built)
        // (And the Order's door and gate, shut to anybody they're shut to; and its net, once the pool's a court.)
        stage.setBuilt(posts: ground.posts + cult.locks, bridges: ground.bridges, decks: ground.decks, dirt: ground.dirt)
    }

    // MARK: Laps of the BMX track

    /// Whoever's playing's best lap, in seconds, as this phone or Mac remembers it.
    private(set) var bestLap: Double? {
        get { UserDefaults.standard.object(forKey: "tuttles.bmx.best.\(me)") as? Double }
        set { UserDefaults.standard.set(newValue, forKey: "tuttles.bmx.best.\(me)") }
    }

    /// They've crossed the line: the clock's started, or it's a lap. (Nothing, until there's a clock.)
    func lap(_ event: HouseBMX.Lap.Event, on kind: HouseRide.Kind?) {
        guard let clock = HouseProjects.project("bmx-clock"), (town.projects[clock.id] ?? 0) >= clock.cost else { return }
        switch event {
        case .began:
            MathAudio.shared.play("tap", volume: 0.4)
        case .lapped(let seconds):
            let how = "A lap \(kind.map { "on the \($0.name)" } ?? "on foot"): \(HouseBMX.time(seconds))."
            if let best = bestLap, Double(seconds) >= best {
                MathAudio.shared.play("tap", volume: 0.5)
                tell("\(how) Your best is \(HouseBMX.time(Float(best))).")
            } else {
                bestLap = Double(seconds)
                MathAudio.shared.play("goal", volume: 0.7)
                tell("\(how) Your best yet.")
                refresh()
            }
        }
    }

    /// How a project stands: what it's had, and who's put in what lately.
    func standing(of project: HouseProjects.Project) -> (have: Int, givers: [(name: String, coins: Int)]) {
        let town = self.town
        var by: [String: Int] = [:]
        for event in town.events where event.kind == "chip" && event.data.project == project.id { by[event.from, default: 0] += event.data.coins ?? 0 }
        let givers = by.map { (name(of: $0.key).capitalizedFirst, $0.value) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
        return (town.projects[project.id] ?? 0, givers)
    }

    /// Put coins towards a project: no more than it still wants.
    func chip(_ coins: Int, into project: HouseProjects.Project) {
        let have = town.projects[project.id] ?? 0
        let share = min(coins, project.cost - have, house.coins)
        guard share > 0, house.perform(.spend(coins: share)) else {
            MathAudio.shared.play("deny", volume: 0.6)
            return
        }
        house.post("chip", data: .init(project: project.id, coins: share))
        if have + share >= project.cost {
            MathAudio.shared.play("goal", volume: 0.8)
            sheet = nil
            said = Said(who: project.name, text: project.done, symbol: "party.popper.fill", footnote: "Paid for by the whole family.")
        } else {
            MathAudio.shared.play("buy", volume: 0.7)
        }
        sent()
    }

    // MARK: The neighbours

    private func residents(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        // (They're in the way of anybody on wheels: HouseRides.swift.)
        stage.setBystanders(HouseNeighbours.residents.compactMap { HouseNeighbours.spot(of: $0) })
        for resident in HouseNeighbours.residents {
            guard let spot = HouseNeighbours.spot(of: resident) else { continue }
            let at = SIMD3(spot.x, HouseTown.height(at: spot) ?? 0, spot.y)
            props.append(HouseProp(key: "res:\(resident.id)", model: "resident:\(resident.animal)", at: at, yaw: HouseStage.corner, scale: resident.tall / 0.62))
            targets.append(HouseTarget(id: "talk:\(resident.id)", at: at, label: "Talk to \(resident.name)", reach: 1.9, symbol: "bubble.left.fill"))
        }
    }

    /// What's going on in the town, for a neighbour to pass on.
    func news() -> [String] {
        let town = self.town
        var lines: [String] = []
        for project in HouseProjects.all {
            let have = town.projects[project.id] ?? 0
            if have > 0, have < project.cost { lines.append("\(project.name) is at \(have.formatted()) of \(project.cost.formatted()). There's a sign you can chip in at.") }
        }
        for (pet, name) in [("charlie", "Charlie"), ("pippy", "Pippy")] {
            let at = town.pets[pet]?.home ?? HouseTown.parentsID
            lines.append(at == home ? "\(name)'s living at yours, I hear. Mind the treats: somebody'll tempt \(name == "Charlie" ? "him" : "her") away."
                : "\(name)'s staying at \(whose(at)) just now. A treat would change that.")
        }
        let left = out(town, MathStore.day()).count
        if left > 0 { lines.append("There \(left == 1 ? "is one thing" : "are \(left) things") lying about town today that nobody's picked up. Look for the glint.") }
        if !vocabDone || !mathDone { lines.append("More turns up around town once the day's practice is done. Don't ask me how it knows.") }
        return lines
    }

    // MARK: Tuttles

    private func tuttles(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        let spot = HouseTuttles.spot, at = SIMD3(spot.x, 0, spot.y)
        props.append(HouseProp(key: "tuttles", model: "tuttles", at: at, yaw: HouseStage.corner, scale: HouseTuttles.scale))
        targets.append(HouseTarget(id: "tuttles:talk", at: at, label: "Talk to Tuttles", reach: 2.4, symbol: "drop.fill"))
        // Close to him, the town's music gives way to his; it comes back a little further off.
        if let near = stage.whereabouts?.at {
            let far = simd_distance(SIMD2(near.x, near.z), spot)
            // (The Order's hall has the same music, for as long as they're in it.)
            if far < HouseTuttles.dreadIn { HouseMusic.shared.dread(true) } else if far > HouseTuttles.dreadOut, !cult.dark { HouseMusic.shared.dread(false) }
        }
    }

    /// Pick one of the replies to whatever's just been said (the buttons on the card, or 1, 2 and 3 on the Mac). False
    /// if there's nothing waiting on an answer.
    @discardableResult
    func answer(_ n: Int) -> Bool {
        guard let said, !said.replies.isEmpty, answering.indices.contains(n) else { return false }
        // (Still being said: the replies aren't up yet, and the key hurries it along instead.)
        if speech.typing { speech.finish(); return true }
        let pick = answering[n]
        answering = []
        pick()
        return true
    }

    /// Talk to Tuttles: the next beat of today's crisis, or once it's played out, his muttering about it.
    private func talkToTuttles(crisis: Bool = false) {
        // (Unless it's the Order's business he's to hear about: its pamphlet, or what it did to their thumb. CultWalk.swift.)
        if !crisis, cult.tuttles(crisis: { [weak self] in self?.talkToTuttles(crisis: true) }) { return }
        let today = MathStore.day()
        tuttlesChat.today(today)
        let drama = HouseTuttles.drama(on: today)
        tuttlesShudder()
        guard tuttlesChat.beat < drama.beats.count else {
            // The day's line that closes it first, and then his mutterings, in turn.
            let n = tuttlesChat.muttered
            tuttlesChat.muttered += 1
            let text = n % 2 == 0 ? drama.after : HouseTuttles.mutters[(n / 2 + abs(VocabDay.number(today))) % HouseTuttles.mutters.count]
            answering = []
            said = Said(who: "Tuttles", text: text, symbol: "drop.fill", footnote: "That's today's crisis. He'll be in another by tomorrow.", voice: .tuttles)
            MathAudio.shared.play("tap", volume: 0.5)
            return
        }
        let beat = drama.beats[tuttlesChat.beat]
        answering = beat.replies.map { reply in { [weak self] in self?.tuttlesAnswered(reply, of: drama) } }
        said = Said(who: "Tuttles", text: beat.line, symbol: "drop.fill", footnote: "Today: \(drama.title)", replies: beat.replies.map(\.say), voice: .tuttles)
        MathAudio.shared.play("tap", volume: 0.5)
    }

    private func tuttlesAnswered(_ reply: HouseTuttles.Reply, of drama: HouseTuttles.Drama) {
        tuttlesChat.beat += 1
        let over = tuttlesChat.beat >= drama.beats.count
        tuttlesShudder()
        MathAudio.shared.play("tap", volume: 0.45)
        if over {
            said = Said(who: "Tuttles", text: reply.back, symbol: "drop.fill", footnote: "That's today's crisis. He'll be in another by tomorrow.", voice: .tuttles)
        } else {
            // There's more of it: the card waits for "Go on".
            answering = [{ [weak self] in self?.talkToTuttles() }]
            said = Said(who: "Tuttles", text: reply.back, symbol: "drop.fill", footnote: "He isn't finished.", replies: ["Go on\u{2026}"], voice: .tuttles)
        }
    }

    /// He gives a lurch as he speaks: up, and a judder on the way down.
    func shudder() { tuttlesShudder() }

    private func tuttlesShudder() {
        guard let body = stage.prop("tuttles")?.childNode(withName: "body", recursively: false) else { return }
        let lurch = SCNAction.sequence([
            .moveBy(x: 0, y: 0.18, z: 0, duration: 0.1),
            .moveBy(x: 0, y: -0.18, z: 0, duration: 0.16),
            .moveBy(x: 0.03, y: 0, z: 0, duration: 0.04), .moveBy(x: -0.06, y: 0, z: 0, duration: 0.05), .moveBy(x: 0.03, y: 0, z: 0, duration: 0.04),
        ])
        body.runAction(lurch, forKey: "lurch")
    }

    // MARK: The museum

    /// Where the museum's plinths stand in the town, hall by hall, in the order its exhibits go on them.
    private func plinths(_ hall: String) -> [SIMD3<Float>] {
        let origin = HouseTown.Place.museum.at
        return HouseTownProps.museumPlinths.filter { $0.hall == hall }.map { SIMD3(origin.x, 0, origin.y) + $0.at }
    }

    private func museum(_ props: inout [HouseProp], _ targets: inout [HouseTarget]) {
        let origin = HouseTown.Place.museum.at
        props.append(HouseProp(key: "museum", model: "museum", at: SIMD3(origin.x, 0, origin.y)))
        let family = people
        for hall in ["words", "numbers", "finds"] {
            let places = plinths(hall)
            for (i, exhibit) in HouseMuseum.exhibits.filter({ $0.hall == hall }).enumerated() where i < places.count {
                let at = places[i]
                let won = family.contains { $0.state.map { HouseMuseum.has(exhibit, $0) } ?? false }
                props.append(HouseProp(key: "plinth:\(exhibit.id)", model: "plinth", at: at))
                // (A find's under glass, and made a little smaller to fit.)
                let find = won && hall == "finds"
                props.append(HouseProp(key: "plinth:\(exhibit.id):\(won)", model: won ? exhibit.model : "exhibit:none", at: at + SIMD3(0, HouseTownProps.plinthTop, 0),
                                       scale: find ? 0.62 : 1, pops: won))
                if find { props.append(HouseProp(key: "plinth:\(exhibit.id):case", model: "case", at: at + SIMD3(0, HouseTownProps.plinthTop, 0))) }
                targets.append(HouseTarget(id: "plinth:\(exhibit.id)", at: at, label: won ? "Look at \u{201C}\(exhibit.title)\u{201D}" : "Read the card", reach: 1.15, symbol: "building.columns.fill"))
            }
        }
    }

    private func look(_ id: String) {
        guard let exhibit = HouseMuseum.exhibits.first(where: { $0.id == id }) else { return }
        let who = people.filter { $0.state.map { HouseMuseum.has(exhibit, $0) } ?? false }.map { $0.id == me ? "You" : $0.name }
        MathAudio.shared.play("tap", volume: 0.5)
        if who.isEmpty {
            said = Said(who: exhibit.title, text: exhibit.need, symbol: "questionmark.circle.fill", footnote: "The first of the family to do it fills the plinth.")
        } else {
            let blurb = exhibit.feat.hasPrefix("find:") ? HouseFinds.kind(String(exhibit.feat.dropFirst(5)))?.blurb : nil
            said = Said(who: exhibit.title, text: blurb ?? exhibit.need.replacingOccurrences(of: "Nobody's found one yet. ", with: ""), symbol: "building.columns.fill",
                        footnote: exhibit.hall == "finds" ? "Found by \(HouseMuseum.names(who))." : "Done by \(HouseMuseum.names(who)).")
        }
    }

    /// How much of the museum's filled, for the book.
    var museumFilled: (have: Int, of: Int) {
        let family = people
        return (HouseMuseum.exhibits.filter { e in family.contains { $0.state.map { HouseMuseum.has(e, $0) } ?? false } }.count, HouseMuseum.exhibits.count)
    }
}

extension HouseWalkabout {
    /// A town with things going on in it, for the demo and the simulator: a present, a note and a surprise
    /// from a brother, a pond part paid for, Charlie staying at the brother's, and Mom and Dad.
    static func demoTown(me: String, brother: String) -> HouseTownState {
        let day = MathStore.day()
        var town = HouseTownState()
        func event(_ n: Int, _ kind: String, from: String, to: String?, _ data: HouseTownEvent.Data) -> HouseTownEvent {
            HouseTownEvent(id: "demo-\(n)", from: from, to: to, kind: kind, data: data, day: day, at: "\(day)T08:0\(n):00.000Z")
        }
        town.events = [
            event(1, "gift", from: brother, to: me, .init(item: "keep:cookies", note: "Saved you two. OK, one.")),
            event(2, "note", from: "dad", to: me, .init(text: "Proud of you for yesterday's boss. Dinner's at six.")),
            event(3, "gift", from: brother, to: me, .init(item: "bedroom.rug.space")),
            event(4, "surprise", from: brother, to: me, .init(what: "flock")),
            event(5, "chip", from: brother, to: nil, .init(project: "pond", coins: 900)),
            event(6, "chip", from: "dad", to: nil, .init(project: "pond", coins: 500)),
            event(7, "treat", from: brother, to: nil, .init(pet: "charlie")),
        ]
        town.projects = ["pond": 1400]
        town.pets = ["charlie": .init(home: brother, from: brother)]
        var dads = HouseState()
        dads.garden = ["bed.0": HousePlant(kind: "sunflower", planted: day)]
        dads.feats = ["mathDays": 6, "streak": 4]
        dads.found = ["butterfly": 1]
        town.parents = [
            .init(kid: "dad", name: "Dad", role: "owner", look: HouseTown.parents.look, state: dads),
            .init(kid: "mom", name: "Mom", role: "parent", look: HouseTown.parents.partner, state: HouseState()),
        ]
        return town
    }
}

extension String {
    /// With a capital to start with: "you" at the start of a sentence.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
