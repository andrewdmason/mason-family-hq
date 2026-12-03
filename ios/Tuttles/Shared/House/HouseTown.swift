import SceneKit

// The neighbourhood the houses stand in, after the family's own street in
// Berkeley: Avalon Ave winding from the turning circle at its west end out to
// Oak Knoll, inside four straight streets (Kelsey, Garber, Oak Knoll,
// Russell). Oak Knoll Terrace is a street only north of Avalon: south of it,
// down to Russell, it's a footpath (Andrew, 2026-11-30), and Russell is the
// way in and out of the town, off east. Mom & Dad's house is up a drive at the top of the turning circle,
// ready-made and modest, and anyone can look round it. Oscar's
// lot is on the west of the circle and Sebastian's two doors east of Mom &
// Dad's. The rest are neighbours' houses (shut, nobody's to open), the big
// place with the pool behind, Monkey Island Park in the corner, and three
// lots with nothing on them yet, for buying later. Past the four streets
// it's trees and hills.
//
// x is east and z is south, from the middle of the turning circle. The
// camera looks from the south-east and never turns, so a house's front door
// (HouseStage.frontDoor: on the side nearest whoever's looking) is on its
// south side: the houses north of Avalon open onto it, and those south of it
// open onto Russell.
//
// A lot is all the land a house can have: the lot proper, on the street, and
// behind it (north) the back field, which is rough grass until it's bought
// (HouseLayout.swift).

enum HouseTown {
    // MARK: The plan

    static let roadWidth: Float = 5
    /// The pavement along each side of a road.
    static let walk: Float = 0.9
    /// The turning circle at the west end of Avalon.
    static let bulb: Float = 8
    /// The middles of the four streets round the outside.
    static let west: Float = -42, east: Float = 104, north: Float = -68, south: Float = 36
    /// The footpath from the turning circle out to Kelsey (Avalon Walk), as far south as this; the last of
    /// it, from here west, is Palm Ct, a stub of street. And how far east Pine Path is, the footpath from
    /// Avalon down to Russell.
    static let palm: Float = 5
    static let palmEnd: Float = -31
    static let pine: Float = 11.3

    /// How far south Avalon's middle is, this far east of the turning circle.
    static func avalon(_ x: Float) -> Float { 5 * sin(2 * .pi * x / east) }

    static let middle = SIMD3<Float>((west + east) / 2, 0, (north + south) / 2)
    /// How far it is from the middle of it to a corner.
    static var reach: Float { simd_length(SIMD3(east, 0, south) - middle) + 7 }

    /// The middle of all there is to see from furthest off, the bay and the Huzz House with the town, and how far it is from there to the edge of it.
    static let wideMiddle = SIMD3<Float>((HouseBay.pierEnd.lo.x + 14 + east) / 2, 0, (north + south) / 2)
    static var wideReach: Float { simd_length(SIMD3(east, 0, south) - wideMiddle) + 7 }

    /// A point somebody on foot is at, brought back if it's off the edge of everywhere there is to walk: the town, and
    /// west of it the wood Bay Rd runs through, the dunes and the beach (HouseBay.walk).
    static func afoot(_ p: SIMD2<Float>) -> SIMD2<Float> {
        let pad: Float = 9
        var q = SIMD2(min(p.x, east + pad), min(max(p.y, north - pad), south + pad))
        // South of Russell, the trail down to the BMX track and the track itself: off the side of that, it's
        // back onto it or back into the town, whichever's nearer.
        if p.y > south + pad, q.x >= west - pad {
            let track = HouseBMX.walk
            let on = SIMD2(min(max(p.x, track.lo.x), track.hi.x), min(p.y, track.hi.y))
            return simd_distance(on, p) <= simd_distance(q, p) ? on : q
        }
        guard q.x < west - pad else { return q }
        let bay = HouseBay.walk
        if q.y >= bay.lo.y, q.y <= bay.hi.y {
            q.x = max(q.x, bay.lo.x)
        } else {
            // Off the side of the way out to the bay: back onto it, or back into the town, whichever's nearer.
            let across = q.y < bay.lo.y ? bay.lo.y - q.y : q.y - bay.hi.y, back = west - pad - q.x
            if across < back { q = SIMD2(max(q.x, bay.lo.x), min(max(q.y, bay.lo.y), bay.hi.y)) } else { q.x = west - pad }
        }
        return q
    }

    /// The corners of all of it, to frame it by.
    static var corners: [SIMD3<Float>] {
        let pad: Float = 7
        return [SIMD3(west - pad, 0, north - pad), SIMD3(east + pad, 0, north - pad), SIMD3(west - pad, 0, south + pad), SIMD3(east + pad, 6, south + pad)]
    }

    /// A point of the ground, brought back to the town if it's off the edge of it.
    static func kept(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let pad: Float = 12
        // (West of the town, as far as the bay: but only where Bay Rd and the beach are, not the hills either side.)
        // (And south of it, as far as the BMX track goes.)
        let track = HouseBMX.walk
        let z = min(max(p.z, north - pad), p.x > track.lo.x - pad && p.x < track.hi.x + pad ? track.hi.y + pad : south + pad)
        let band = z >= HouseBay.walk.lo.y && z <= HouseBay.walk.hi.y
        return SIMD3(min(max(p.x, band ? HouseBay.walk.lo.x : west - pad), east + pad), p.y, z)
    }

    /// What a lot's front door opens towards.
    enum Front: Equatable { case avalon, bulb, palm, russell }

    /// A piece of ground a house stands on: its north-west corner, and how
    /// big it is. For one of the family's, that's with the back field: the
    /// first `back` metres of it, which are only mown once they're bought.
    struct Lot: Equatable {
        let x: Float, z: Float
        var wide: Float = HouseLand.lotSize, deep: Float = HouseLand.lotDepth
        var back: Float = Float(HouseLayout.back)
        /// There's somewhere for its back field to be: not on the two lots with a street behind them.
        var room = true
        let front: Front

        /// How far south a path from a door at `x` runs before it meets what the lot fronts.
        func frontZ(at x: Float) -> Float {
            switch front {
            case .avalon: HouseTown.avalon(x) - HouseTown.roadWidth / 2
            case .bulb: -HouseTown.bulb + 2
            case .palm: HouseTown.palm - 0.5
            case .russell: HouseTown.south - HouseTown.roadWidth / 2
            }
        }
    }

    static let parentsLot = Lot(x: -10, z: -46, front: .bulb)
    static let sebastian = Lot(x: 32, z: -34, front: .avalon)
    static let oscar = Lot(x: -32, z: -28, front: .palm)
    /// Nothing on them yet: the one north of Avalon first. (Avalon runs behind the other two.)
    static let spare = [Lot(x: 74, z: -39, front: .avalon), Lot(x: 31, z: 0.5, room: false, front: .russell), Lot(x: 73, z: -2, room: false, front: .russell)]

    /// Which lot each house stands on: Mom & Dad's, Sebastian's and Oscar's
    /// on their own, and anyone else (the demo, a parent playing as
    /// themselves) on the first that's free.
    static func lots(for houses: [(kid: String, name: String)]) -> [String: Lot] {
        var out: [String: Lot] = [:], free = [sebastian, oscar] + spare
        for house in houses {
            let name = house.name.lowercased()
            var lot: Lot?
            if house.kid == parentsID { lot = parentsLot }
            else if name.hasPrefix("sebastian"), free.contains(sebastian) { lot = sebastian }
            else if name.hasPrefix("oscar"), free.contains(oscar) { lot = oscar }
            guard let lot else { continue }
            out[house.kid] = lot
            free.removeAll { $0 == lot }
        }
        for house in houses where out[house.kid] == nil {
            let lot = free.first ?? spare[spare.count - 1]
            out[house.kid] = lot
            free.removeAll { $0 == lot }
        }
        return out
    }

    // MARK: Mom & Dad's

    static let parentsID = "parents"

    /// Mom & Dad's house: nice, and modest (Andrew, 2026-11-27: "it shouldn't
    /// have absolutely everything... I want those kids to have to unlock those
    /// things in their own houses to see them in action"). Four rooms, plainly
    /// furnished. Nobody builds it; it's there to look round.
    static let parents: HouseShown = {
        var state = HouseState()
        // A modest house: four rooms on one floor, each where it stands in a house as it comes
        // (HouseLayout.home). No back field and nothing in the yard, no upstairs, none of the rooms that
        // come later. What's best is for the kids to have in their own houses, and to be seen there first.
        state.rooms = ["bedroom", "living", "kitchen", "bathroom"]
        state.settle()
        for id in state.rooms {
            guard let room = HouseCatalog.room(id) else { continue }
            for spot in room.spots where spot.starter == nil {
                // The plainest thing there is for each spot: furnished, and nothing a kid couldn't have in their first week.
                guard var item = spot.items.filter({ $0.gems == 0 && $0.coins > 0 }).min(by: { $0.coins < $1.coins }) else { continue }
                // (But a big bed: there are two of them.)
                if id == "bedroom", spot.id == "bed", let double = spot.items.first(where: { $0.id == "bedroom.bed.double" }) { item = double }
                state.owned.append(item.id)
                state.placed[HouseCatalog.key(id, spot.id)] = item.id
            }
        }
        // The front as it comes, but for a blue door, a mailbox and tulips under the windows.
        for id in ["outside.door.blue", "outside.lawn.mailbox", "outside.beds.tulips"] {
            let parts = id.split(separator: ".").map(String.init)
            state.owned.append(id)
            state.placed[HouseCatalog.key(parts[0], parts[1])] = id
        }
        let dad = MathLook(head: "male-e", body: "male-a", hair: "5a3b22", skin: "f1c6a0", top: "3b5b7a", bottom: "3a3f4a", shoes: "f2f2f2")
        let mom = MathLook(head: "female-b", body: "female-a", hair: "8a5a34", skin: "f3c9a8", top: "c9566b", bottom: "2f3b55", shoes: "f2f2f2")
        return HouseShown(kid: parentsID, name: "Mom & Dad", mine: false, state: state, look: dad, partner: mom, people: ["Dad", "Mom"])
    }()

    // MARK: The land

    /// How high each layer of the ground lies, so none flickers with another.
    static let lawnY: Float = -0.037, walkY: Float = -0.033, kerbY: Float = -0.029, roadY: Float = -0.025, paintY: Float = -0.021

    /// Everything that's always there: the grass, the roads, the neighbours, the trees and the hills.
    static func land() -> SCNNode {
        let land = SCNNode()
        land.name = "land"
        for part in [grass(), roads(), lawns(), neighbours(), estate(), HouseCult.land(), park(), hills(), trees(), HouseBay.land(), HouseBMX.land()] { land.addChildNode(part) }
        return land
    }

    private static var flats: [String: SCNMaterial] = [:]

    /// A flat colour seen from either side, for what lies on the ground.
    static func flat(_ hex: String) -> SCNMaterial {
        if let hit = flats[hex] { return hit }
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = MathLookKit.color(hex)
        m.isDoubleSided = true
        flats[hex] = m
        return m
    }

    private static func grass() -> SCNNode {
        let size: Float = 1800, tile: Float = 24
        let material = MathMat.drawn("house-grass", 512, 512, u: size / tile, v: size / tile) { c, s in
            c.setFillColor(MathLookKit.color("8cc867").cgColor)
            c.fill(CGRect(origin: .zero, size: s))
            var seed: UInt64 = 7
            func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
            for _ in 0..<380 {
                c.setFillColor(MathLookKit.color(next() > 0.5 ? "7dbb5a" : "9ad374").cgColor)
                let x = next() * s.width, y = next() * s.height, r = 2 + next() * 4
                c.fillEllipse(in: CGRect(x: x, y: y, width: r * 2, height: r * 1.4))
            }
        }
        let node = MathShape.floor(size, size, material)
        node.name = "ground"
        node.position = SCNVector3(middle.x, HouseLand.groundY, middle.z)
        node.castsShadow = false
        return node
    }

    /// How far Russell carries on east of Oak Knoll, out of the town and out of sight.
    static let russellOut: Float = 400

    /// The streets round the outside, as one line with its corners rounded: Russell from out east of the town,
    /// in and west; Kelsey north; Garber east; and Oak Knoll Terrace south as far as Avalon, where it stops.
    /// (South of Avalon, Oak Knoll's a footpath: `oakKnollPath`.)
    static let streets: [SIMD2<Float>] = {
        let r: Float = 8
        var out: [SIMD2<Float>] = [SIMD2(east + russellOut, south), SIMD2(east, south)]
        let corners: [(SIMD2<Float>, Float)] = [(SIMD2(west + r, south - r), .pi / 2), (SIMD2(west + r, north + r), .pi), (SIMD2(east - r, north + r), .pi * 1.5)]
        for (middle, from) in corners {
            for i in 0...8 {
                let a = from + Float(i) / 8 * .pi / 2
                out.append(middle + SIMD2(cos(a), sin(a)) * r)
            }
        }
        out.append(SIMD2(east, roadWidth / 2))
        return out
    }()

    /// Oak Knoll Path: the footpath from where the Terrace stops, at Avalon, down to Russell. It wanders a little.
    static let oakKnollPath: [SIMD2<Float>] = {
        let top: Float = roadWidth / 2 + walk / 2, foot: Float = south - roadWidth / 2 - walk / 2
        return (0...16).map { i -> SIMD2<Float> in
            let t = Float(i) / 16
            return SIMD2(east + 1.3 * sin(t * 2 * .pi), top + (foot - top) * t)
        }
    }()
    static let pathWidth: Float = 1.7
    /// Where the post with its name on stands.
    static let pathSign = SIMD2<Float>(east + 2.6, roadWidth / 2 + walk + 1.1)

    /// Avalon's middle, from the turning circle out to Oak Knoll.
    static let avalonLine: [SIMD2<Float>] = stride(from: Float(0), through: east, by: 1).map { SIMD2($0, avalon($0)) }

    /// The streets' names, painted on them: where, and whether the street runs north and south.
    private static let names: [(text: String, at: SIMD2<Float>, turned: Bool)] = [
        ("AVALON AVE", SIMD2(26, avalon(26)), false), ("AVALON AVE", SIMD2(78, avalon(78)), false),
        ("GARBER ST", SIMD2(31, north), false), ("RUSSELL ST", SIMD2(31, south), false),
        ("KELSEY ST", SIMD2(west, -16), true), ("OAK KNOLL TER", SIMD2(east, -36), true),
    ]

    private static func roads() -> SCNNode {
        let holder = SCNNode()
        let pave = flat("e4ddcb"), kerb = flat("c9c2b0"), tar = flat("6d717c"), paint = flat("f6efd9")
        func lay(_ geometry: SCNGeometry, _ material: SCNMaterial, _ y: Float) {
            geometry.materials = [material]
            let node = SCNNode(geometry: geometry)
            node.position.y = SCNFloat(y)
            node.castsShadow = false
            holder.addChildNode(node)
        }
        // No line through the turning circle, where Avalon comes out, or under a name.
        func lined(_ p: SIMD2<Float>) -> Bool {
            if simd_length(p) < bulb + 2 || simd_distance(p, SIMD2(east, 0)) < 6 { return false }
            return !names.contains { abs(p.x - $0.at.x) < ($0.turned ? 2 : 8.5) && abs(p.y - $0.at.y) < ($0.turned ? 8.5 : 2) }
        }
        for (line, closed) in [(avalonLine, false), (streets, false)] {
            lay(ribbon(line, width: roadWidth + walk * 2, closed: closed), pave, walkY)
            lay(ribbon(line, width: roadWidth + 0.24, closed: closed), kerb, kerbY)
            lay(ribbon(line, width: roadWidth, closed: closed), tar, roadY)
            lay(dashes(line, closed: closed, keep: lined), paint, paintY)
        }
        for (radius, material, y) in [(bulb + walk, pave, walkY), (bulb + 0.12, kerb, kerbY), (bulb, tar, roadY)] {
            let disc = MathShape.cylinder(radius, 0.002, material, segments: 48)
            disc.castsShadow = false
            holder.add(disc, 0, y, 0)
        }
        // Avalon Walk: the footpath from the turning circle out to Palm Ct, which is a stub of street off Kelsey.
        lay(ribbon([SIMD2(-6, palm), SIMD2(west + roadWidth / 2, palm)], width: 2, closed: false), pave, walkY)
        let court = [SIMD2(palmEnd, palm), SIMD2(west + roadWidth / 2, palm)]
        lay(ribbon(court, width: roadWidth + walk * 2, closed: false), pave, walkY + 0.001)
        lay(ribbon(court, width: roadWidth + 0.24, closed: false), kerb, kerbY)
        lay(ribbon(court, width: roadWidth, closed: false), tar, roadY)
        // Where Oak Knoll Terrace stops, at Avalon: the pavement and the kerb go across the end of it, and
        // the footpath carries on from there down to Russell.
        let end = roadWidth / 2
        // (From where Avalon's own pavement has come as far south as this, so there's no step in its edge.)
        lay(ribbon([SIMD2(east - 1.0, end + walk / 2), SIMD2(east + end + walk, end + walk / 2)], width: walk, closed: false), pave, walkY)
        lay(ribbon([SIMD2(east - end - 0.12, end + 0.06), SIMD2(east + end + 0.12, end + 0.06)], width: 0.12, closed: false), kerb, kerbY)
        lay(ribbon(oakKnollPath, width: pathWidth, closed: false), pave, walkY)
        // Its name on a post at the top of it, facing whoever's looking.
        let post = SCNNode()
        let green = MathMat.color("3f7a4a")
        let face = MathMat.sign("Oak Knoll Path", ink: "fff7e6", paper: "3f7a4a", width: 512, height: 96)
        post.add(MathShape.faced(2.7, 0.5, 0.08, [face, green, green, green, green, green]), 0, 2.15, 0)
        post.add(MathShape.box(0.13, 2.4, 0.13, MathMat.color("8a5a3a")), 0, 1.2, -0.11)
        holder.add(post, pathSign.x, 0, pathSign.y, ry: .pi / 4)
        // Pine Path: the footpath from Avalon down to Russell, just east of the turning circle.
        lay(ribbon([SIMD2(pine, avalon(pine) + roadWidth / 2 + 0.2), SIMD2(pine, south - roadWidth / 2 - 0.2)], width: 1.3, closed: false), pave, walkY)
        for name in names {
            let painted = self.name(name.text)
            painted.position = SCNVector3(name.at.x, paintY + 0.002, name.at.y)
            if name.turned { painted.eulerAngles.y = .pi / 2 }
            holder.addChildNode(painted)
        }
        return holder
    }

    /// A street's name, lying flat on it, reading from the west (or the south).
    static func name(_ text: String) -> SCNNode {
        let material = MathMat.drawn("house-street-\(text)", 1024, 128, clear: true) { _, size in
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let words = NSAttributedString(string: text, attributes: [
                .font: PlatformFont.systemFont(ofSize: 92, weight: .heavy), .foregroundColor: PlatformColor(white: 1, alpha: 0.8),
                .kern: 8, .paragraphStyle: style,
            ])
            let high = words.size().height
            words.draw(in: CGRect(x: 0, y: (size.height - high) / 2, width: size.width, height: high))
        }
        let card = MathShape.floor(16, 2, material)
        card.castsShadow = false
        let holder = SCNNode()
        holder.addChildNode(card)
        return holder
    }

    /// A strip of ground along a line, `width` across.
    static func ribbon(_ line: [SIMD2<Float>], width: Float, closed: Bool) -> SCNGeometry {
        var vertices: [SCNVector3] = [], indices: [Int32] = []
        let n = line.count
        for i in 0..<n {
            let a = line[closed ? (i + n - 1) % n : max(i - 1, 0)], b = line[closed ? (i + 1) % n : min(i + 1, n - 1)]
            let along = simd_normalize(b - a), side = SIMD2(-along.y, along.x) * (width / 2)
            for p in [line[i] + side, line[i] - side] { vertices.append(SCNVector3(p.x, 0, p.y)) }
        }
        for i in 0..<(closed ? n : n - 1) {
            let a = Int32(i * 2), b = Int32(((i + 1) % n) * 2)
            indices += [a, b, a + 1, b, b + 1, a + 1]
        }
        return flatGeometry(vertices, indices)
    }

    /// The broken line down the middle of a street, wherever `keep` says.
    static func dashes(_ line: [SIMD2<Float>], closed: Bool, keep: (SIMD2<Float>) -> Bool) -> SCNGeometry {
        let points = closed ? line + [line[0]] : line
        var lengths: [Float] = [0]
        for i in 1..<points.count { lengths.append(lengths[i - 1] + simd_distance(points[i], points[i - 1])) }
        func at(_ s: Float) -> (p: SIMD2<Float>, side: SIMD2<Float>) {
            var i = 1
            while i < points.count - 1, lengths[i] < s { i += 1 }
            let a = points[i - 1], b = points[i], span = max(lengths[i] - lengths[i - 1], 0.0001)
            let along = simd_normalize(b - a)
            return (a + (b - a) * ((s - lengths[i - 1]) / span), SIMD2(-along.y, along.x) * 0.08)
        }
        var vertices: [SCNVector3] = [], indices: [Int32] = []
        var s: Float = 0.6
        while s + 1.2 < lengths[lengths.count - 1] {
            let a = at(s), b = at(s + 1.2)
            if keep(at(s + 0.6).p) {
                let first = Int32(vertices.count)
                for p in [a.p + a.side, a.p - a.side, b.p + b.side, b.p - b.side] { vertices.append(SCNVector3(p.x, 0, p.y)) }
                indices += [first, first + 2, first + 1, first + 2, first + 3, first + 1]
            }
            s += 2.4
        }
        return flatGeometry(vertices, indices)
    }

    static func flatGeometry(_ vertices: [SCNVector3], _ indices: [Int32]) -> SCNGeometry {
        SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: Array(repeating: SCNVector3(0, 1, 0), count: vertices.count))],
                    elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    // MARK: The neighbours

    /// A neighbour's house: its lot, its rooms as [across, floor, back] from
    /// the lot's corner, its colours, and which way its roofs run.
    private struct Neighbour {
        let lot: Lot
        let cells: [[Int]]
        let wall: String, roof: String, door: String
        let ridgeAcross: Bool
    }

    private static let neighbourLots: [Neighbour] = [
        Neighbour(lot: Lot(x: 13, z: -18, wide: 16, deep: 16, back: 0, front: .avalon), cells: [[0, 0, 0], [1, 0, 0], [0, 0, 1]],
                  wall: "efe3c8", roof: "c0674a", door: "3f6f9f", ridgeAcross: true),
        Neighbour(lot: Lot(x: 55, z: -26, wide: 16, deep: 16, back: 0, front: .avalon), cells: [[0, 0, 0], [1, 0, 0], [0, 1, 0]],
                  wall: "f0e2a8", roof: "b85c41", door: "5a3b2a", ridgeAcross: false),
        Neighbour(lot: Lot(x: 12, z: 12, wide: 16, deep: 16, back: 0, front: .russell), cells: [[0, 0, 0], [1, 0, 0], [0, 0, 1], [1, 0, 1]],
                  wall: "c9d6de", roof: "5d6470", door: "b5483b", ridgeAcross: true),
        Neighbour(lot: Lot(x: 54, z: 8, wide: 16, deep: 16, back: 0, front: .russell), cells: [[0, 0, 0], [1, 0, 0], [1, 1, 0]],
                  wall: "f2efe6", roof: "6f7480", door: "2f7a5a", ridgeAcross: false),
        Neighbour(lot: Lot(x: -34, z: 12, wide: 16, deep: 16, back: 0, front: .russell), cells: [[0, 0, 0], [0, 0, 1], [1, 0, 1]],
                  wall: "ead9b8", roof: "c2603f", door: "3f6f9f", ridgeAcross: false),
    ]

    /// Every lot there is, whoever's it is, for keeping trees off them.
    private static var everyLot: [Lot] { [parentsLot, sebastian, oscar] + spare + neighbourLots.map(\.lot) }

    /// Mown grass on every lot, so each reads as somebody's. (Not its back field: that's mown once it's bought, HouseBuilt.grounds.)
    private static func lawns() -> SCNNode {
        let holder = SCNNode()
        for lot in everyLot {
            let lawn = MathShape.floor(lot.wide, lot.deep - lot.back, flat("9ad374"))
            lawn.castsShadow = false
            holder.add(lawn, lot.x + lot.wide / 2, lawnY, lot.z + lot.back + (lot.deep - lot.back) / 2)
        }
        return holder
    }

    /// How high a lot's own lawn lies.
    static var lawnHeight: Float { lawnY }

    private static func neighbours() -> SCNNode {
        let holder = SCNNode()
        let S = HouseCatalog.side
        for neighbour in neighbourLots {
            let lot = neighbour.lot
            let house = cottage(neighbour)
            let origin = SIMD3<Float>(lot.x + (lot.wide - 2 * S) / 2, 0, lot.z + (lot.deep - 2 * S) / 2)
            house.simdPosition = origin
            holder.addChildNode(house)
            // A path from its door to the street.
            guard let door = door(of: neighbour.cells) else { continue }
            let x = origin.x + Float(door[0]) * S + S * 0.3, z0 = origin.z + Float(door[2]) * S + S + 0.3, z1 = lot.frontZ(at: x)
            let path = MathShape.floor(1.4, z1 - z0, flat("e4ddcb"))
            path.castsShadow = false
            holder.add(path, x, walkY, (z0 + z1) / 2)
        }
        return holder
    }

    /// The room a house's front door is on: on the ground, nearest whoever's looking.
    private static func door(of cells: [[Int]]) -> [Int]? {
        cells.filter { $0[1] == 0 }.max { ($0[0] + $0[2], $0[2]) < ($1[0] + $1[2], $1[2]) }
    }

    /// A neighbour's house, shut: walls, a window in each that shows, a door, and roofs.
    private static func cottage(_ neighbour: Neighbour) -> SCNNode {
        let S = HouseCatalog.side, H = HouseCatalog.height
        let holder = SCNNode()
        let cells = Set(neighbour.cells)
        let wall = MathMat.color(neighbour.wall), roof = MathMat.color(neighbour.roof), frame = MathMat.color("f6f1e4"), glass = MathMat.color("a9d6ef")
        let front = door(of: neighbour.cells)
        for cell in neighbour.cells {
            let x = Float(cell[0]) * S, y = Float(cell[1]) * H, z = Float(cell[2]) * S
            holder.add(MathShape.box(S, H, S, wall), x + S / 2, y + H / 2, z + S / 2)
            if !cells.contains([cell[0] + 1, cell[1], cell[2]]) {
                holder.add(MathShape.box(0.1, 1.3, 1.5, frame), x + S + 0.03, y + H * 0.55, z + S / 2)
                holder.add(MathShape.box(0.1, 1.1, 1.3, glass), x + S + 0.06, y + H * 0.55, z + S / 2)
            }
            if !cells.contains([cell[0], cell[1], cell[2] + 1]) {
                if cell == front {
                    holder.add(MathShape.box(1.3, 2.3, 0.1, frame), x + S * 0.3, 1.15, z + S + 0.03)
                    holder.add(MathShape.box(1.1, 2.15, 0.1, MathMat.color(neighbour.door)), x + S * 0.3, 1.08, z + S + 0.06)
                    holder.add(MathShape.box(1.5, 0.2, 0.9, MathMat.color("d9d2c0")), x + S * 0.3, 0.1, z + S + 0.45)
                    holder.add(MathShape.box(1.3, 1.1, 0.1, frame), x + S * 0.72, H * 0.55, z + S + 0.03)
                    holder.add(MathShape.box(1.1, 0.9, 0.1, glass), x + S * 0.72, H * 0.55, z + S + 0.06)
                } else {
                    holder.add(MathShape.box(1.5, 1.3, 0.1, frame), x + S / 2, y + H * 0.55, z + S + 0.03)
                    holder.add(MathShape.box(1.3, 1.1, 0.1, glass), x + S / 2, y + H * 0.55, z + S + 0.06)
                }
            }
            guard !cells.contains([cell[0], cell[1] + 1, cell[2]]) else { continue }
            holder.add(MathShape.box(S + 0.6, 0.25, S + 0.6, MathMat.color("8a5a44")), x + S / 2, y + H + 0.12, z + S / 2)
            let path = PlatformBezierPath()
            let half = CGFloat(S / 2 + 0.35)
            path.move(to: CGPoint(x: -half, y: 0))
            path.addLine(to: CGPoint(x: half, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 1.7))
            path.close()
            let shape = SCNShape(path: path, extrusionDepth: CGFloat(S + 0.6))
            shape.materials = [roof]
            holder.add(SCNNode(geometry: shape), x + S / 2, y + H + 0.25, z + S / 2, ry: neighbour.ridgeAcross ? .pi / 2 : 0)
        }
        let flat = holder.flattenedClone()
        flat.castsShadow = true
        return flat
    }

    // MARK: The big place and the park

    // MARK: The big place, on its hill

    /// The hill the big place stands on, as it does behind the real Avalon: the ground it takes up, the flat
    /// top of it, and how high that is. Its sides are too steep to walk up: the way up is the drive.
    static let hill: (lo: SIMD2<Float>, hi: SIMD2<Float>) = (SIMD2(17, -64.3), SIMD2(71, -34.3))
    static let hilltop: (lo: SIMD2<Float>, hi: SIMD2<Float>) = (SIMD2(22.5, -60), SIMD2(65.5, -38.8))
    static let hillHigh: Float = 3.6

    /// The drive up to it: off Avalon between two lots, north along the foot of the hill, then round and
    /// up its east side to the gravel in front of the house. Each point, and how high the drive is there.
    static let drive: [(at: SIMD2<Float>, high: Float)] = {
        let line: [SIMD2<Float>] = [SIMD2(72.6, avalon(72.6) - roadWidth / 2 - walk), SIMD2(72.6, -30), SIMD2(72.3, -34.6), SIMD2(70.8, -38.6),
                                    SIMD2(68.4, -42.4), SIMD2(65.3, -44.8), SIMD2(60.5, -45.2)]
        // It climbs from where it meets the hill (the third point) to the top (the sixth), evenly by how far it's come.
        var far: [Float] = [0]
        for i in 1..<line.count { far.append(far[i - 1] + simd_distance(line[i], line[i - 1])) }
        return line.enumerated().map { i, p in (p, hillHigh * min(max((far[i] - far[2]) / (far[5] - far[2]), 0), 1)) }
    }()
    static let driveWidth: Float = 2.8

    /// How high the ground is at a point of the town, for somebody on foot: nothing, the top of the hill, or
    /// part way up the drive. Nil on the hill's sides, where nobody can stand.
    static func height(at p: SIMD2<Float>) -> Float? {
        // Nowhere near the hill: the flat.
        guard p.x > hill.lo.x - 4, p.x < hill.hi.x + 4, p.y > hill.lo.y - 4, p.y < hill.hi.y + 4 else { return 0 }
        if p.x >= hilltop.lo.x, p.x <= hilltop.hi.x, p.y >= hilltop.lo.y, p.y <= hilltop.hi.y { return hillHigh }
        // On the drive (which starts to climb a little before it reaches the bank): as high as the drive is
        // at the nearest point of it.
        var best: (gap: Float, high: Float)?
        for i in 1..<drive.count {
            let a = drive[i - 1], b = drive[i], ab = b.at - a.at
            let t = min(max(simd_dot(p - a.at, ab) / simd_length_squared(ab), 0), 1)
            let gap = simd_distance(p, a.at + ab * t)
            if gap < driveWidth / 2 + 0.25, best == nil || gap < best!.gap { best = (gap, a.high + (b.high - a.high) * t) }
        }
        if let best { return best.high }
        // Off the drive: the flat outside the hill's foot, and nowhere to stand on its sides.
        let onHill = p.x > hill.lo.x && p.x < hill.hi.x && p.y > hill.lo.y && p.y < hill.hi.y
        return onHill ? nil : 0
    }

    /// The big place's pool, in its courtyard: the ground it takes up, and what it's called in the land, for whoever
    /// wants it out of the way (HouseStage.setCourt).
    static let pool = HouseGround.Box(lo: SIMD2(36, -51), hi: SIMD2(47, -48))
    static let poolName = "estate-pool"
    /// Which of the big place's blocks runs along the back of the pool's courtyard, and what it's called in the scene.
    static let estateBack = 1
    static let backName = "estate-back"

    private static let estateTrees: [(Double, Double, Bool)] = [(24.5, -40.5, true), (31, -39.8, false), (64.4, -54.4, false), (63.5, -58, true), (24.2, -58.6, true), (63, -40.4, false)]
    private static let parkTrees: [(Double, Double, Bool)] = [(81, -55, true), (85, -57, true), (92, -55.5, false), (94, -46, true), (81.5, -46, false), (88, -43, true)]
    /// The big place's blocks: where each starts, how wide and deep it is, and how high. A U open to the east,
    /// as the real one is: a tall spine down its west side and a wing out from each end, with a garage apart.
    /// (Its south wing isn't one of them: that's the Order's hall, which can be walked into. HouseCultLand.swift.)
    private static let estateBlocks: [(x: Float, z: Float, w: Float, d: Float, h: Float)] = [
        (26, -58, 7, 17, 6.4), (33, -58, 16, 6, 4.6), (56.5, -57.5, 6, 5, 3.2),
    ]

    /// The big place behind the north side of Avalon: long, white, flat-roofed, with a pool in its courtyard,
    /// up on its hill.
    private static func estate() -> SCNNode {
        // What lies flat is kept apart from what stands up, which is made one thing and casts a shadow.
        let all = SCNNode(), holder = SCNNode()
        let H = hillHigh
        func lie(_ node: SCNNode, _ x: Float, _ y: Float, _ z: Float) {
            node.castsShadow = false
            all.add(node, x, H + y, z)
        }
        // The hill: its flat top, and a bank down to the ground all round.
        let top = hilltop, foot = hill
        let mound = HouseMesh()
        let t = [SIMD3(top.lo.x, H, top.lo.y), SIMD3(top.hi.x, H, top.lo.y), SIMD3(top.hi.x, H, top.hi.y), SIMD3(top.lo.x, H, top.hi.y)]
        let f = [SIMD3(foot.lo.x, lawnY, foot.lo.y), SIMD3(foot.hi.x, lawnY, foot.lo.y), SIMD3(foot.hi.x, lawnY, foot.hi.y), SIMD3(foot.lo.x, lawnY, foot.hi.y)]
        mound.quad(t[0], t[3], t[2], t[1])
        let bank = HouseMesh()
        for i in 0..<4 {
            let j = (i + 1) % 4
            bank.quad(t[i], t[j], f[j], f[i])
        }
        let grass = SCNMaterial()
        grass.lightingModel = .lambert
        grass.diffuse.contents = MathLookKit.color("9ad374")
        let slope = SCNMaterial()
        slope.lightingModel = .lambert
        slope.diffuse.contents = MathLookKit.color("7fb95c")
        slope.isDoubleSided = true
        let lawn = SCNNode(geometry: mound.geometry(grass))
        lawn.castsShadow = false
        all.addChildNode(lawn)
        all.addChildNode(SCNNode(geometry: bank.geometry(slope)))

        let wall = MathMat.color("f1ede2"), lid = MathMat.color("b9b3a4"), frame = MathMat.color("f6f1e4"), glass = MathMat.color("a9d6ef")
        /// A flat-roofed block, with rows of windows on the two sides that show.
        func block(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ h: Float, into holder: SCNNode) {
            holder.add(MathShape.box(w, h, d, wall), x + w / 2, H + h / 2, z + d / 2)
            holder.add(MathShape.box(w + 0.5, 0.3, d + 0.5, lid), x + w / 2, H + h + 0.15, z + d / 2)
            var y: Float = 1.9
            while y + 1 < h {
                var a: Float = 1.8
                while a + 1 < w {
                    holder.add(MathShape.box(1.5, 1.3, 0.1, frame), x + a, H + y, z + d + 0.03)
                    holder.add(MathShape.box(1.3, 1.1, 0.1, glass), x + a, H + y, z + d + 0.06)
                    a += 3
                }
                a = 1.8
                while a + 1 < d {
                    holder.add(MathShape.box(0.1, 1.3, 1.5, frame), x + w + 0.03, H + y, z + a)
                    holder.add(MathShape.box(0.1, 1.1, 1.3, glass), x + w + 0.06, H + y, z + a)
                    a += 3
                }
                y += 3.1
            }
        }
        // (The wing along the back of the courtyard is kept apart, by name: seen from behind, it's taken away for
        // whoever's on the Order's court, or there'd be no seeing the game. HouseScene.swift.)
        let back = SCNNode()
        for (n, b) in estateBlocks.enumerated() { block(b.x, b.z, b.w, b.d, b.h, into: n == estateBack ? back : holder) }
        let wing = back.flattenedClone()
        wing.name = backName
        wing.castsShadow = true
        all.addChildNode(wing)
        // A front door on the spine, facing into the courtyard.
        holder.add(MathShape.box(0.12, 2.3, 1.4, frame), 33.06, H + 1.15, -49.5)
        holder.add(MathShape.box(0.12, 2.1, 1.1, MathMat.color("3f5f8a")), 33.1, H + 1.05, -49.5)
        // The pool, in the courtyard between the wings. (Kept apart, by name: the Order has plans for it. HouseCult.swift.)
        lie(MathShape.floor(14, 4.4, flat("e4ddcb")), 41.5, 0.012, -49.5)
        let water = SCNNode()
        water.add(MathShape.box(11, 0.12, 3, MathMat.color("d9d2c0")), 41.5, H + 0.02, -49.5)
        water.add(MathShape.box(10.2, 0.12, 2.3, MathMat.color("49b6e6")), 41.5, H + 0.05, -49.5)
        let basin = water.flattenedClone()
        basin.name = poolName
        all.addChildNode(basin)
        // Gravel in front of it, where the drive comes up.
        lie(MathShape.floor(11.5, 9, flat("d9d2c0")), 59.5, 0.014, -45.2)
        for (x, z, large) in estateTrees {
            all.addChildNode(tree(at: SIMD3(Float(x), H, Float(z)), large: large, grown: 1, turned: Float(x)))
        }
        // The drive: flat from Avalon to the foot of the hill, then up its side with a kerb to each edge.
        let gravel = SCNMaterial()
        gravel.lightingModel = .lambert
        gravel.diffuse.contents = MathLookKit.color("d9d2c0")
        gravel.isDoubleSided = true
        let kerb = SCNMaterial()
        kerb.lightingModel = .lambert
        kerb.diffuse.contents = MathLookKit.color("b9b3a4")
        kerb.isDoubleSided = true
        let way = HouseMesh(), edges = HouseMesh()
        func across(_ i: Int) -> SIMD2<Float> {
            let a = drive[max(i - 1, 0)].at, b = drive[min(i + 1, drive.count - 1)].at
            let along = simd_normalize(b - a)
            return SIMD2(-along.y, along.x) * (driveWidth / 2)
        }
        for i in 1..<drive.count {
            let a = drive[i - 1], b = drive[i], sa = across(i - 1), sb = across(i)
            func at(_ p: SIMD2<Float>, _ y: Float) -> SIMD3<Float> { SIMD3(p.x, y + walkY + 0.012, p.y) }
            way.quad(at(a.at - sa, a.high), at(a.at + sa, a.high), at(b.at + sb, b.high), at(b.at - sb, b.high))
            // (Its sides drop to the ground, so it reads as a ramp cut into the bank and not a ribbon in the air.)
            for s: Float in [-1, 1] where b.high > 0 {
                edges.quad(at(a.at + sa * s, a.high), at(b.at + sb * s, b.high), SIMD3(b.at.x + sb.x * s, lawnY, b.at.y + sb.y * s), SIMD3(a.at.x + sa.x * s, lawnY, a.at.y + sa.y * s))
            }
        }
        let road = SCNNode(geometry: way.geometry(gravel))
        road.castsShadow = false
        all.addChildNode(road)
        all.addChildNode(SCNNode(geometry: edges.geometry(kerb)))
        // A pair of gateposts where the drive leaves Avalon, so it's plain it goes somewhere.
        for s: Float in [-1, 1] {
            holder.add(MathShape.box(0.5, 1.5, 0.5, MathMat.color("d9d2c0")), drive[0].at.x + s * (driveWidth / 2 + 0.4), 0.75, drive[0].at.y - 0.6)
            holder.add(MathShape.sphere(0.22, MathMat.color("f6f1e4"), segments: 10), drive[0].at.x + s * (driveWidth / 2 + 0.4), 1.7, drive[0].at.y - 0.6)
        }
        let built = holder.flattenedClone()
        built.castsShadow = true
        all.addChildNode(built)
        return all
    }

    /// Monkey Island Park, in the corner where Garber meets Oak Knoll.
    private static func park() -> SCNNode {
        let holder = SCNNode()
        let at = SIMD2<Float>(87, -50)
        let lawn = MathShape.cylinder(10.5, 0.002, flat("a6dc80"), segments: 40)
        lawn.castsShadow = false
        holder.add(lawn, at.x, lawnY, at.y)
        // A path across it.
        var line: [SIMD2<Float>] = []
        for i in 0...16 {
            let t = Float(i) / 16
            line.append(SIMD2(at.x - 9.5 + t * 19, at.y + 5 - t * 10 + sin(t * .pi) * 3))
        }
        let path = ribbon(line, width: 1.5, closed: false)
        path.materials = [flat("e4ddcb")]
        let pathNode = SCNNode(geometry: path)
        pathNode.position.y = SCNFloat(walkY)
        pathNode.castsShadow = false
        holder.addChildNode(pathNode)
        for (x, z, large) in parkTrees {
            holder.addChildNode(tree(at: SIMD3(Float(x), 0, Float(z)), large: large, grown: 1.1, turned: Float(z)))
        }
        for (x, z) in [(86.0, -47.5), (90.5, -50.5)] as [(Double, Double)] {
            let bench = HouseProps.kit("bench")
            holder.add(bench, Float(x), 0, Float(z), ry: .pi / 4)
        }
        // Its name on a board, facing whoever's looking.
        let board = SCNNode()
        let green = MathMat.color("3f7a4a")
        let face = MathMat.sign("Monkey Island Park", ink: "fff7e6", paper: "3f7a4a", width: 512, height: 128)
        board.add(MathShape.faced(5.2, 1.3, 0.14, [face, green, green, green, green, green]), 0, 1.75, 0)
        for x: Float in [-2.2, 2.2] { board.add(MathShape.box(0.16, 1.2, 0.16, MathMat.color("8a5a3a")), x, 0.6, 0) }
        holder.add(board, 93.5, 0, -40.5, ry: .pi / 4)
        return holder
    }

    // MARK: Trees and hills

    /// The hills past the streets, all the way round as far as can be seen
    /// from furthest off: where, how wide and how high. None is nearer the
    /// streets than the trees go.
    private static let mounds: [(at: SIMD2<Float>, radius: Float, high: Float)] = {
        var out: [(at: SIMD2<Float>, radius: Float, high: Float)] = []
        var seed: UInt64 = 0xA7A1_0B
        func next() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) }
        for i in 0..<70 {
            let turn = Float(i) * 2.399963, far = 130 + next() * 330, radius = 26 + next() * 30, high = radius * (0.2 + next() * 0.12)
            let at = SIMD2(middle.x + cos(turn) * far, middle.z + sin(turn) * far)
            let gap = hypot(max(west - at.x, at.x - east, 0), max(north - at.y, at.y - south, 0))
            // (And none on Russell, where it goes off east.)
            let onRussell = at.x + radius > east && abs(at.y - south) < radius + 8
            // (Nor across the shore of the bay, nor where Bay Rd and the beach are: out in the water, it's an island.)
            if gap > radius + 30, !onRussell, HouseBay.hill(at: at, radius: radius) { out.append((at, radius, high)) }
        }
        return out
    }()

    private static func hills() -> SCNNode {
        let holder = SCNNode()
        for mound in mounds {
            let hill = MathShape.sphere(mound.radius, flat("84c261"), segments: 28)
            hill.scale = SCNVector3(1, mound.high / mound.radius, 1)
            hill.castsShadow = false
            holder.add(hill, mound.at.x, HouseLand.groundY, mound.at.y)
        }
        return holder
    }

    /// How high the ground is here: up a hill, if there's one.
    private static func height(at p: SIMD2<Float>) -> Float {
        var high: Float = 0
        for mound in mounds {
            let d = simd_distance(p, mound.at) / mound.radius
            if d < 1 { high = max(high, mound.high * (1 - d * d).squareRoot() + HouseLand.groundY - 0.2) }
        }
        return high
    }

    static func tree(at: SIMD3<Float>, large: Bool, grown: Float, turned: Float) -> SCNNode {
        let name = large ? "tree-large" : "tree-small"
        let tree = HouseProps.kit(name, folder: "city", scale: 1)
        let s = (large ? 4.2 : 3.0) * grown / max(0.01, HouseProps.size(name, folder: "city", scale: 1).y)
        tree.scale = SCNVector3(s, s, s)
        tree.simdPosition = at
        tree.eulerAngles.y = SCNFloat(turned)
        return tree
    }

    /// Whether a tree can stand here: off the roads, the paths and the lots,
    /// and not in front of a house where it would hide it.
    static func clear(_ x: Float, _ z: Float) -> Bool {
        let verge = roadWidth / 2 + walk + 1.3
        // Bay Rd, the dunes and the beach, out west; and the trail south to the BMX track.
        if !HouseBay.clear(x, z) || !HouseBMX.clear(x, z) { return false }
        if x > -1, x < east, abs(z - avalon(x)) < verge { return false }
        if hypot(x, z) < bulb + walk + 1.5 { return false }
        // The streets round the outside: near any side of them, or in a corner.
        let inside = min(x - west, east - x, z - north, south - z)
        let outside = hypot(max(west - x, x - east, 0), max(north - z, z - south, 0))
        if (inside >= 0 ? inside : outside) < verge { return false }
        if min(abs(x - west), abs(x - east)) < 11, min(abs(z - north), abs(z - south)) < 11 { return false }
        // Russell, where it carries on east out of the town.
        if x > east - 1, abs(z - south) < verge { return false }
        if x > west, x < -5, abs(z - palm) < (x < palmEnd + 1 ? 4.6 : 2.4) { return false }
        if abs(x - pine) < 1.6, z > 2, z < south { return false }
        // The lots, and the ground in front of each (east and south of it).
        for lot in everyLot where x > lot.x - 1 && x < lot.x + lot.wide + 5 && z > lot.z + (lot.room ? 0 : lot.back) - 1.5 && z < lot.z + lot.deep + 7 { return false }
        // The big place's hill and the drive up to it; and the park, which has its own.
        if x > 15, x < 73, z > -66, z < -33 { return false }
        if x > 70.5, x < 74.7, z > -34, z < 0 { return false }
        if hypot(x - 87, z + 50) < 12 { return false }
        // And the ground kept for the museum and its square, and for the pond in the wood (`Place`).
        if x > square.lo.x, x < square.hi.x, z > square.lo.y, z < square.hi.y { return false }
        if hypot(x - Place.pond.at.x, z - Place.pond.at.y) < 7.5 { return false }
        return true
    }

    // MARK: Places

    /// Somewhere in the town that isn't a house: the museum, and where the town's projects go (HouseProjects.swift).
    enum Place: String, CaseIterable {
        case museum, pond, fountain, bandstand, tree
        /// At the BMX track (HouseBMX.swift): where the sign for each thing to be bought stands, clear of the track.
        case bmxRollers, bmxBerms, bmxTable, bmxHill, bmxClock, bmxDouble

        /// Where it is: the middle of it (of its front edge, for the museum).
        var at: SIMD2<Float> {
            switch self {
            // On Russell St, its steps down to the pavement. It's tall, and the town's looked at from the
            // south-east, so it stands at the south edge of things: all it hides is the grass behind it.
            case .museum: SIMD2(0.3, 31.5)
            // In the wood behind Mom & Dad's.
            case .pond: SIMD2(0, -55.5)
            // In the middle of the turning circle.
            case .fountain: SIMD2(0, 0)
            // On the green beside the museum.
            case .bandstand: SIMD2(-13.2, 26)
            // In Monkey Island Park, clear of its path.
            case .tree: SIMD2(88.5, -53)
            case .bmxRollers: SIMD2(3, HouseBMX.back - 3.6)
            case .bmxBerms: SIMD2(HouseBMX.half + 4.5, HouseBMX.middle.y - 3)
            case .bmxTable: SIMD2(3, HouseBMX.home + 3.6)
            case .bmxHill: HouseBMX.slip - HouseBMX.slipWay * 10 + SIMD2(HouseBMX.slipWay.y, -HouseBMX.slipWay.x) * 3.4
            case .bmxClock: SIMD2(HouseBMX.line, HouseBMX.home - 3.6)
            case .bmxDouble: SIMD2(HouseBMX.jumpFrom + 1.5, HouseBMX.jumpLine - 2.6)
            }
        }

        /// Whether it's a place at the BMX track.
        var atTrack: Bool { rawValue.hasPrefix("bmx") }

        /// Where its sign stands while it's being paid for, from the middle of it.
        var sign: SIMD2<Float> { atTrack ? .zero : self == .tree ? SIMD2(-2.7, 2.4) : SIMD2(2.5, 2.5) }
    }

    /// The floors of the town that are raised off the ground, and how high each is: the museum's, and the two steps up to it.
    static let platforms: [(box: HouseGround.Box, high: Float)] = {
        let m = Place.museum.at, half = HouseTownProps.museumSize.x / 2, deep = HouseTownProps.museumSize.y
        return [(.init(lo: m + SIMD2(-half, -deep), hi: m + SIMD2(half, -0.72)), HouseTownProps.museumFloor),
                (.init(lo: m + SIMD2(-half, -0.72), hi: m + SIMD2(half, -0.36)), 0.3),
                (.init(lo: m + SIMD2(-half, -0.36), hi: m + SIMD2(half, 0)), 0.15)] + HouseBay.platforms
    }()

    /// The ground the museum and its square take up, south of the turning circle: no trees on it.
    static let square: (lo: SIMD2<Float>, hi: SIMD2<Float>) = (SIMD2(-17.5, 9.5), SIMD2(10.6, 32.8))

    /// Just outside each neighbour's front door, on their path: where whoever lives there stands (HouseNeighbours.swift).
    static let doorsteps: [SIMD2<Float>] = neighbourLots.compactMap { neighbour in
        let lot = neighbour.lot, S = HouseCatalog.side
        guard let door = door(of: neighbour.cells) else { return nil }
        let origin = SIMD2<Float>(lot.x + (lot.wide - 2 * S) / 2, lot.z + (lot.deep - 2 * S) / 2)
        return SIMD2(origin.x + Float(door[0]) * S + S * 0.3, origin.y + Float(door[2]) * S + S + 1.9)
    }

    /// What's always in the way of somebody walking about the town: the neighbours' houses, the big
    /// place and its hedge, and every tree's trunk.
    static let ground: (posts: [HouseGround.Post], boxes: [HouseGround.Box]) = {
        var posts: [HouseGround.Post] = [], boxes: [HouseGround.Box] = []
        let S = HouseCatalog.side
        for neighbour in neighbourLots {
            let lot = neighbour.lot
            let origin = SIMD2<Float>(lot.x + (lot.wide - 2 * S) / 2, lot.z + (lot.deep - 2 * S) / 2)
            for cell in neighbour.cells where cell[1] == 0 {
                let lo = origin + SIMD2(Float(cell[0]), Float(cell[2])) * S
                boxes.append(.init(lo: lo, hi: lo + SIMD2(S, S)))
            }
        }
        for b in estateBlocks { boxes.append(.init(lo: SIMD2(b.x, b.z), hi: SIMD2(b.x + b.w, b.z + b.d))) }
        // Its pool, in the courtyard, and the gateposts at the foot of the drive.
        boxes.append(pool)
        for s: Float in [-1, 1] { posts.append(.init(at: SIMD2(drive[0].at.x + s * (driveWidth / 2 + 0.4), drive[0].at.y - 0.6), radius: 0.3)) }
        // The museum: its back wall and its two sides, the piers they end in, and the columns across its front.
        let m = Place.museum.at, half = HouseTownProps.museumSize.x / 2, deep = HouseTownProps.museumSize.y
        boxes.append(.init(lo: m + SIMD2(-half, -deep), hi: m + SIMD2(half, -deep + 0.4)))
        for s: Float in [-1, 1] {
            let x = m.x + s * (half - 0.2)
            boxes.append(.init(lo: SIMD2(x - 0.2, m.y - deep), hi: SIMD2(x + 0.2, m.y - 0.85)))
        }
        for i in 0..<6 { posts.append(.init(at: m + SIMD2((Float(i) - 2.5) * 2.5, -1.3), radius: 0.36)) }
        posts.append(.init(at: pathSign, radius: 0.2))
        // Tuttles, on the verge of the turning circle (HouseTuttles.swift).
        posts.append(.init(at: HouseTuttles.spot, radius: HouseTuttles.radius))
        for plinth in HouseTownProps.museumPlinths { posts.append(.init(at: m + SIMD2(plinth.at.x, plinth.at.z), radius: 0.3)) }
        for (x, z, large) in estateTrees + parkTrees { posts.append(.init(at: SIMD2(Float(x), Float(z)), radius: large ? 0.5 : 0.38)) }
        for spot in woods { posts.append(.init(at: SIMD2(spot.at.x, spot.at.z), radius: spot.large ? 0.5 : 0.38)) }
        return (posts + HouseBay.ground.posts + HouseCult.ground.posts + HouseBMX.ground, boxes + HouseBay.ground.boxes + HouseCult.ground.boxes)
    }()

    /// Every tree of the town that isn't the big place's or the park's: where it stands, and how big it's grown.
    private static let woods: [(at: SIMD3<Float>, large: Bool, grown: Float, turned: Float)] = {
        var out: [(at: SIMD3<Float>, large: Bool, grown: Float, turned: Float)] = []
        var seed: UInt64 = 0x5EED_A7A1
        func next() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) }
        let step: Float = 5.5, beyond: Float = 26
        var gx = west - beyond
        while gx < east + beyond {
            var gz = north - beyond
            while gz < south + beyond {
                let x = gx + (next() - 0.5) * step * 0.8, z = gz + (next() - 0.5) * step * 0.8
                let roll = next(), large = next() > 0.45, grown = 0.8 + next() * 0.4, turned = next() * .pi * 2
                gz += step
                let within = x > west && x < east && z > north && z < south
                // Thick past the streets and in the wood behind Mom & Dad's; a few along the verges.
                let wood = within && ((x < -12 && z < -22) || (x < 14 && z < -40))
                guard roll < (within ? (wood ? 0.75 : 0.3) : 0.62), clear(x, z) else { continue }
                out.append((SIMD3(x, height(at: SIMD2(x, z)), z), large, grown, turned))
            }
            gx += step
        }
        // And the wood west of the town, that Bay Rd runs through on its way to the beach: its own trees, so
        // none of the town's has moved. Thick, thinning towards the dunes.
        var bay: UInt64 = 0xBA7_5EED
        func more() -> Float { bay = bay &* 6364136223846793005 &+ 1442695040888963407; return Float(bay >> 40) / Float(1 << 24) }
        gx = HouseBay.walk.lo.x - 30
        while gx < west - beyond {
            var gz = north - beyond - 60
            while gz < south + beyond + 40 {
                let x = gx + (more() - 0.5) * step * 0.8, z = gz + (more() - 0.5) * step * 0.8
                let roll = more(), large = more() > 0.45, grown = 0.8 + more() * 0.4, turned = more() * .pi * 2
                gz += step
                let p = SIMD2(x, z)
                // (None in the water, and fewer where the sand's near.)
                let inland = -HouseBay.depth(p)
                guard inland > 0, roll < (inland < 30 ? 0.3 : 0.62), clear(x, z) else { continue }
                out.append((SIMD3(x, height(at: p), z), large, grown, turned))
            }
            gx += step
        }
        return out
    }()

    private static func trees() -> SCNNode {
        let holder = SCNNode()
        for spot in woods { holder.addChildNode(tree(at: spot.at, large: spot.large, grown: spot.grown, turned: spot.turned)) }
        holder.name = "trees"
        return holder
    }
}
