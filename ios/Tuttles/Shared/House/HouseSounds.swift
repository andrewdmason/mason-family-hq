import Foundation
import simd

// What Tuttle Town sounds like, apart from its music (HouseMusic.swift) and
// its talk (HouseBabble.swift): doors, footsteps, water, the scooters. It's
// all played through Math's effects (MathAudio.swift), from the files in
// MathAssets/audio, which the town keeps awake for as long as it's on screen.
//
// (Andrew, 2026-12-03: "Add sound effects to doors, and other interactions
// that feel like they could use sound effects".)

enum HouseSounds {
    /// What's underfoot, as far as the ear can tell.
    enum Footing { case hard, soft, wet }

    /// Whether a point out of doors is paved: a road and its pavements, a footpath, the pier's boards.
    static func paved(_ p: SIMD2<Float>) -> Bool {
        let half = HouseTown.roadWidth / 2 + HouseTown.walk
        if p.x < HouseTown.west - half {
            return HouseBay.onPier(p) || HouseBay.offRoad(p) < HouseBay.roadWidth / 2 || simd_distance(p, HouseBay.turn) < HouseBay.turnRadius
        }
        if simd_length(p) < HouseTown.bulb + HouseTown.walk || HouseTown.platforms.contains(where: { $0.box.holds(p) }) { return true }
        if p.x >= 0, p.x <= HouseTown.east, abs(p.y - HouseTown.avalon(p.x)) < half { return true }
        if abs(p.y - HouseTown.south) < half || abs(p.y - HouseTown.north) < half || abs(p.x - HouseTown.west) < half || abs(p.x - HouseTown.east) < half { return true }
        // Avalon Walk and Palm Ct, and Pine Path down to Russell.
        if abs(p.y - HouseTown.palm) < 1, p.x < -6 { return true }
        if abs(p.x - HouseTown.pine) < 1, p.y > HouseTown.avalon(HouseTown.pine) { return true }
        return false
    }

    /// One footfall. `n` counts them, so no two running are the same.
    static func step(on footing: Footing, running: Bool, n: Int) {
        switch footing {
        case .hard: MathAudio.shared.play("step-\(n % 4 + 1)", volume: running ? 0.09 : 0.06)
        case .soft: MathAudio.shared.play("grass-\(n % 3 + 1)", volume: running ? 0.13 : 0.09)
        case .wet: MathAudio.shared.play("plop", volume: 0.08)
        }
    }
}
