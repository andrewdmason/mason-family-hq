import SwiftUI

// A word's picture and the sentence that goes with it, for a word they've
// missed: a few words with a rhyme or a beat, and one striking photograph
// (Andrew, 2026-12-29). They're in the app (Shared/WordPictures), so a session
// with no connection has them too. A word without one keeps its written lesson.

struct VocabPicture {
    let word: String
    /// The sentence, with what makes it stick in **bold**.
    let sentence: String

    /// Nil for a word that has none yet, and for a word part.
    init?(_ word: String) {
        let word = word.lowercased()
        guard let sentence = Self.sentences[word], Self.file(word) != nil else { return nil }
        self.word = word
        self.sentence = sentence
    }

    var image: PlatformImage? { Self.file(word).flatMap { PlatformImage(contentsOfFile: $0.path) } }

    /// The sentence in runs, to be typed.
    var runs: [TypedPiece.Run] {
        sentence.components(separatedBy: "**").enumerated().map { .init(text: $1, bold: $0 % 2 == 1) }.filter { !$0.text.isEmpty }
    }

    static let sentences: [String: String] = {
        guard let url = Bundle.main.url(forResource: "sentences", withExtension: "json", subdirectory: "WordPictures"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    private static func file(_ word: String) -> URL? {
        Bundle.main.url(forResource: word, withExtension: "heic", subdirectory: "WordPictures")
    }
}

/// The picture, square and as wide as it's given.
struct VocabPictureView: View {
    let picture: VocabPicture
    @State private var image: PlatformImage?

    init(_ picture: VocabPicture) {
        self.picture = picture
        _image = State(initialValue: picture.image)
    }

    var body: some View {
        Color.primary.opacity(0.06)
            .aspectRatio(1, contentMode: .fit)
            .overlay { if let image { Image(platformImage: image).resizable().scaledToFill() } }
            .clipShape(.rect(cornerRadius: 20, style: .continuous))
            // The sentence under it says it.
            .accessibilityHidden(true)
    }
}
