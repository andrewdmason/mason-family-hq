import Foundation

// A scene for every Vocab word: something one of the girls at the Huzz House
// says to him in ordinary conversation that has the word in it, used the way
// somebody who knows it would; three things he could say back; and what she
// says to each. Only one of the three makes sense if he's understood the
// word. The other two are what he'd say if he took it for something it's
// easily mistaken for (Vocab's own traps for the word), and her answer to
// those puts him right in passing, without a definition.
//
// (Andrew, 2026-11-30, of the first go, which quoted Vocab's sentence and
// asked what the word was "like": "too 'what does this word mean?' I want
// them to be more like a normal conversation, where she uses a word she
// understands, and then the user has several ways to respond, only one of
// which reflects the correct understanding.")
//
// They're written so any of the eight could say them: the one speaking is
// "I", and a scene that names one of the girls isn't said by her. There's
// one for each word of both levels, in MathAssets/bank/huzz-lower.json and
// huzz-middle.json, by the word's id.

struct HuzzScene: Decodable, Equatable {
    struct Reply: Decodable, Equatable {
        let say: String
        let back: String
        /// What he took the word for, for a wrong one: one of Vocab's traps.
        var took: String? = nil
    }

    /// The word's id in Vocab ("w:unanimous").
    let id: String
    let line: String
    /// The girls named in it: none of them is the one who says it.
    let about: [String]
    let right: Reply
    let wrong: [Reply]

    /// Whether one of them can be the one saying it.
    func said(by girl: String) -> Bool { !about.contains(girl) }
}

enum HuzzScenes {
    static let files = ["huzz-lower", "huzz-middle"]

    /// Every scene there is, by its word.
    static let all: [String: HuzzScene] = {
        var out: [String: HuzzScene] = [:]
        for name in files {
            let url = MathAssets.folder.appending(path: "bank").appending(path: name + ".json")
            guard let data = try? Data(contentsOf: url), let scenes = try? JSONDecoder().decode([HuzzScene].self, from: data) else { continue }
            for scene in scenes where scene.wrong.count == 2 { out[scene.id] = scene }
        }
        return out
    }()

    /// The scene for a word, if one of them can say it.
    static func scene(for word: String, said girl: String) -> HuzzScene? {
        guard let scene = all[word], scene.said(by: girl) else { return nil }
        return scene
    }
}
