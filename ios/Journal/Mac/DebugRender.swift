#if DEBUG
import AppKit
import SwiftUI

/// Pictures of the app's pages with the made-up journal, for looking at a
/// build without opening it over whatever's on screen (debug builds only):
/// `--render=<folder>` writes one PNG a page and quits, before there's any
/// window. The toolbar isn't in them, and plain text stands in for the fields.
@MainActor
enum DebugRender {
    static func start() {
        guard let folder = Launch.value("render").map({ URL(filePath: $0) }) else { return }
        NSApp.setActivationPolicy(.prohibited)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let demo = DemoJournal(pause: .zero)
        let model = AppModel()
        model.showDemo(demo)
        func entry(_ match: (Entry) -> Bool) -> Entry { demo.entries.first(where: match) ?? demo.entries[0] }
        let tide = entry { $0.post.title?.hasPrefix("Low tide") == true }
        let interview = entry { $0.messages.contains { $0.role == .assistant } }
        let lantern = entry { !$0.comments.isEmpty }
        let quote = entry { $0.post.kind == .quote }
        let link = entry { $0.post.kind == .link }
        let recap = entry { $0.post.kind == .recap }

        for scheme in [ColorScheme.light, .dark] {
            func draw(_ name: String, width: CGFloat = 900, height: CGFloat? = nil, _ view: some View) {
                let file = folder.appending(path: scheme == .dark ? "\(name)-dark.png" : "\(name).png")
                picture(view.environment(model), scheme, width: width, height: height, to: file)
            }
            model.feed = .journal
            draw("home", FeedPicture())
            model.feed = .family
            draw("family", FeedPicture())
            model.feed = .journal
            draw("post", PostPage(id: tide.post.id, entry: tide))
            draw("interview", PostPage(id: interview.post.id, entry: interview))
            draw("comments", PostPage(id: lantern.post.id, entry: lantern))
            draw("quote", PostPage(id: quote.post.id, entry: quote))
            draw("link", PostPage(id: link.post.id, entry: link))
            draw("recap", PostPage(id: recap.post.id, entry: recap))
            draw("write", height: 700, WritingPage(writing: Writing(backend: demo, resuming: demo.entries[0])))
            var answering = interview
            answering.post.isOpen = true
            answering.questionMode = true
            answering.messages.removeLast()
            answering.draft = "That I rush whenever it gets beautiful."
            draw("answer", WritingPage(writing: Writing(backend: demo, resuming: answering)))
            draw("new-quote", width: 560, SlipSheet(slip: .quote(quote.post)))
            draw("new-link", width: 560, SlipSheet(slip: .link(nil, pasted: "https://example.com/tide-tables")))
            draw("new-recap", width: 420, SlipSheet(slip: .newRecap))
            draw("new-chatbot-recap", width: 560, RecapSlip(entry: nil).background(Style.paper))
            draw("new-question", width: 600, QuestionSlip(
                kind: nil, offer: .init(entryID: UUID(), questions: DemoJournal.questions[0])).background(Style.paper))
        }
        exit(0)
    }

    /// The home page with every card drawn, where a lazy stack would stop at none.
    private struct FeedPicture: View {
        @Environment(AppModel.self) private var model

        var body: some View {
            VStack(spacing: 26) {
                TemplateBar()
                VStack(spacing: 22) {
                    ForEach(model.store.feeds[model.feed] ?? []) { PostCard(post: $0) }
                }
            }
            .frame(width: Style.feedWidth)
            .padding(32)
            .frame(maxWidth: .infinity)
            .background(Style.paper)
        }
    }

    private static func picture(_ view: some View, _ scheme: ColorScheme, width: CGFloat, height: CGFloat?, to file: URL) {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!
        NSApp.appearance = appearance
        appearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(
                content: view.environment(\.isPicture, true).environment(\.colorScheme, scheme)
                    .frame(width: width).frame(height: height, alignment: .top).fixedSize(horizontal: false, vertical: height == nil)
                    .background(Style.paper))
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { return print("Couldn't draw \(file.lastPathComponent)") }
            try? png.write(to: file)
        }
    }
}

extension AppModel {
    func showDemo(_ demo: DemoJournal) {
        store.fill(DemoJournal.cards(demo.entries, .journal), DemoJournal.cards(demo.entries, .family), DemoJournal.kinds)
    }
}
#endif
