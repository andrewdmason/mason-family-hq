import Foundation
import simd

// Things for the whole town, that everyone puts coins towards: a pond in
// the wood, a fountain in the turning circle, a tree for the park every
// December, a bandstand on the green by the museum. Each has a place (HouseTown.Place) with a
// building site on it and a sign saying how far along it is; anyone can walk
// up and chip in, and once it's had what it costs it's there for everybody.
// What's been put in is kept by the website, a share at a time
// (HouseTownLog.swift), so it adds up across the family.

enum HouseProjects {
    struct Project: Equatable, Identifiable {
        let id: String
        let name: String
        let blurb: String
        let cost: Int
        let place: HouseTown.Place
        /// What stands there once it's built (HouseTownProps).
        let model: String
        /// What's said when it's done.
        let done: String
        /// There's a building site where it's to go, until it's built. (Not on the BMX track, which is ridden meanwhile.)
        var site = true
    }

    static let all: [Project] = [
        Project(id: "pond", name: "The Pond", blurb: "In the wood behind Mom & Dad's. Lilies, a jetty, and something moving under the water: bring a rod.",
                cost: 2000, place: .pond, model: "pond", done: "The pond's dug and filled. There are fish in it already. Nobody put them there."),
        Project(id: "tree", name: "The Town Tree", blurb: "A tree for Monkey Island Park every December, with lights and a star. It comes back each year once it's paid for.",
                cost: 1500, place: .tree, model: "bigtree", done: "The tree's up in the park, lights and all."),
        Project(id: "fountain", name: "The Fountain", blurb: "In the middle of the turning circle, where everyone can see it.",
                cost: 3000, place: .fountain, model: "fountain", done: "The fountain's running. Charlie has already been in it."),
        Project(id: "bandstand", name: "The Bandstand", blurb: "On the green by the museum. Somewhere to stand and be looked at.",
                cost: 6000, place: .bandstand, model: "bandstand", done: "The bandstand's built. It wants a band."),
    ] + HouseBMX.projects

    static func project(_ id: String) -> Project? { all.first { $0.id == id } }

    /// What can be put in at a time.
    static let shares = [50, 200, 500]

    /// Whether what's built is out just now: the tree only in winter.
    static func shown(_ project: Project, season: HouseSeason) -> Bool { project.id != "tree" || season == .winter }

    /// What a built project puts in the way of somebody walking, and what of it can be walked on.
    static func ground(built: [String]) -> (posts: [HouseGround.Post], bridges: [HouseGround.Box], decks: [(at: SIMD2<Float>, radius: Float, high: Float)], dirt: [HouseDirt.Shape]) {
        var posts: [HouseGround.Post] = [], bridges: [HouseGround.Box] = [], decks: [(at: SIMD2<Float>, radius: Float, high: Float)] = []
        for id in built {
            guard let p = project(id) else { continue }
            let at = p.place.at
            switch id {
            case "pond":
                posts.append(.init(at: at, radius: 4.3))
                // The jetty, in from its south edge.
                bridges.append(.init(lo: at + SIMD2(-0.6, 2.25), hi: at + SIMD2(0.6, 5.3)))
            case "fountain": posts.append(.init(at: at, radius: 1.75))
            case "tree": posts.append(.init(at: at, radius: 1.3))
            case "bandstand": decks.append((at, 3.0, 0.5))
            default: break
            }
        }
        // (What there is to ride over: Bex's ramp by the bay, and the BMX track as far as it's been built.)
        return (posts, bridges, decks, [HouseBay.rampShape] + HouseBMX.dirt(built: built))
    }
}
