import Foundation
import simd
import Supabase

// Who else is about. While the town's on screen, each device says where its
// player is a few times a second, and hears where the others are: so when
// two of the family are in the town at once they see each other walking
// about, in the same place on both screens.
//
// It goes over a Realtime channel of the family's Supabase, straight between
// the devices: nothing's kept, and nothing's said but an id and where its
// figure stands. Who that id is, and how they look, each device already
// knows from the street (HouseWalkabout.people); an id it doesn't know is
// ignored. Somebody not heard from for a few seconds has gone.

/// Where somebody is in the town, as it's sent.
struct HouseWhereabouts: Equatable {
    var id: String
    var at: SIMD3<Float>
    var yaw: Float
    /// The house they're in (a kid's id, or "parents"), if they're indoors or off the ground floor.
    var house: String?
    var floor: Int
    var doing: HouseWalker.Doing
    /// What they're riding, if anything: a scooter or an eBike (HouseRides.swift).
    var riding: HouseRide.Kind?

    var json: JSONObject {
        var out: JSONObject = ["id": .string(id), "x": .double(Double(at.x)), "y": .double(Double(at.y)), "z": .double(Double(at.z)),
                               "yaw": .double(Double(yaw)), "floor": .integer(floor), "doing": .string(Self.word(doing))]
        if let house { out["house"] = .string(house) }
        if let riding { out["ride"] = .string(riding.rawValue) }
        return out
    }

    init(id: String, at: SIMD3<Float>, yaw: Float, house: String?, floor: Int, doing: HouseWalker.Doing, riding: HouseRide.Kind? = nil) {
        (self.id, self.at, self.yaw, self.house, self.floor, self.doing, self.riding) = (id, at, yaw, house, floor, doing, riding)
    }

    /// What was heard, if it makes sense: a message as the channel hands it over, with what was sent inside it or as it is.
    init?(_ message: JSONObject) {
        let body = message["payload"]?.objectValue ?? message
        func number(_ key: String) -> Float? {
            switch body[key] {
            case .double(let d): d.isFinite ? Float(d) : nil
            case .integer(let i): Float(i)
            default: nil
            }
        }
        guard let id = body["id"]?.stringValue, !id.isEmpty, id.count <= 64, let x = number("x"), let y = number("y"), let z = number("z"), let yaw = number("yaw"),
              abs(x) < 2000, abs(z) < 2000, abs(y) < 50 else { return nil }
        let floor = Int(number("floor") ?? 0)
        guard HouseLayout.floors.contains(floor) else { return nil }
        self.init(id: id, at: SIMD3(x, y, z), yaw: yaw, house: body["house"]?.stringValue, floor: floor, doing: Self.doing(body["doing"]?.stringValue ?? ""),
                  riding: body["ride"]?.stringValue.flatMap(HouseRide.Kind.init(rawValue:)))
    }

    static func word(_ doing: HouseWalker.Doing) -> String {
        switch doing {
        case .standing: "stand"
        case .sitting: "sit"
        case .using: "use"
        case .bouncing(let high): high > 1 ? "bounce" : "hop"
        case .swimming: "swim"
        case .sprawled: "flat"
        }
    }

    static func doing(_ word: String) -> HouseWalker.Doing {
        switch word {
        case "sit": .sitting
        case "use": .using
        case "bounce": .bouncing(1.5)
        case "hop": .bouncing(0.5)
        case "swim": .swimming
        case "flat": .sprawled
        default: .standing
        }
    }
}

@MainActor
final class HousePresence {
    /// The channel everyone in the town is on.
    static let topic = "tuttles-town"
    /// How long somebody can go unheard before they're taken to have gone.
    static let patience: TimeInterval = 6

    private var channel: RealtimeChannelV2?
    private var listening: Task<Void, Never>?
    private var telling: Task<Void, Never>?
    /// Who's been heard, when, and what they're called here.
    private var heard: [String: (at: Date, name: String)] = [:]
    private weak var walkabout: HouseWalkabout?

    /// Start saying where they are and hearing where everyone else is.
    func start(_ walkabout: HouseWalkabout, client: SupabaseClient) {
        guard channel == nil, walkabout.playing else { return }
        self.walkabout = walkabout
        let channel = client.channel(Self.topic) { $0.broadcast.receiveOwnBroadcasts = false }
        self.channel = channel
        let stream = channel.broadcastStream(event: "at")
        listening = Task { @MainActor [weak self] in
            for await message in stream {
                guard let self, let where_ = HouseWhereabouts(message) else { continue }
                self.hear(where_)
            }
        }
        telling = Task { @MainActor [weak self] in
            await channel.subscribe()
            var last: HouseWhereabouts?
            var sent = Date.distantPast
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(110))
                guard let self, let walkabout = self.walkabout else { return }
                self.sweep()
                guard let w = walkabout.stage.whereabouts else { continue }
                let now = HouseWhereabouts(id: walkabout.me, at: w.at, yaw: w.yaw, house: w.house, floor: w.floor, doing: w.doing, riding: walkabout.stage.riding)
                // Said when anything's changed; and every couple of seconds anyway, so they're known to be still there.
                let moved = last.map { simd_distance($0.at, now.at) > 0.02 || abs($0.yaw - now.yaw) > 0.05 || $0.doing != now.doing || $0.floor != now.floor || $0.house != now.house || $0.riding != now.riding } ?? true
                guard moved || Date().timeIntervalSince(sent) > 2 else { continue }
                last = now
                sent = Date()
                await channel.broadcast(event: "at", message: now.json)
            }
        }
    }

    /// Word of where somebody is: one of the family, and not whoever's playing here.
    func hear(_ w: HouseWhereabouts) {
        guard let walkabout, w.id != walkabout.me, let who = walkabout.people.first(where: { $0.id == w.id }) else { return }
        heard[w.id] = (Date(), who.name)
        walkabout.stage.hear(w.id, name: who.name, look: who.look ?? .plain, grown: who.grown, at: w.at, yaw: w.yaw, house: w.house, floor: w.floor, doing: w.doing, riding: w.riding)
    }

    /// Anyone not heard from in a while has gone.
    private func sweep(now: Date = Date()) {
        for (id, last) in heard where now.timeIntervalSince(last.at) > Self.patience {
            heard[id] = nil
            walkabout?.stage.gone(id, name: last.name)
        }
    }

    /// The town's gone from the screen: say no more, and everyone heard goes.
    func stop() {
        listening?.cancel()
        telling?.cancel()
        listening = nil
        telling = nil
        for (id, last) in heard { walkabout?.stage.gone(id, name: last.name) }
        heard = [:]
        if let channel {
            Task { await channel.unsubscribe() }
        }
        channel = nil
    }
}
