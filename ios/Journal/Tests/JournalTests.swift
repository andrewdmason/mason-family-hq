import AppKit
import XCTest

final class JournalTextTests: XCTestCase {
    func testBlocks() {
        XCTAssertEqual(
            JournalText.blocks("# One\nWords\n\n- a\n• b\n1. not a bullet\n#nor a heading"),
            [.heading(level: 1, "One"), .paragraph("Words"), .list(["a", "b"]), .paragraph("1. not a bullet"), .paragraph("#nor a heading")])
    }

    func testLinks() {
        XCTAssertEqual(JournalText.link(" example.com/a ")?.absoluteString, "https://example.com/a")
        for not in ["", "two words", "localhost", "javascript:alert(1)", "ftp://example.com", "https://me:pw@example.com"] {
            XCTAssertNil(JournalText.link(not), not)
        }
    }

    func testDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 23))!
        XCTAssertEqual(JournalText.isoDay(today, calendar: calendar), "2026-12-26")
        XCTAssertTrue(JournalText.day("2025-12-26", today: today, calendar: calendar).contains("2025"))
        XCTAssertFalse(JournalText.day("2026-01-02", today: today, calendar: calendar).contains("2026"))
        XCTAssertEqual(MediaFile.day(fromExif: "2026:12:20 09:14:02"), "2026-12-20")
        XCTAssertNil(MediaFile.day(fromExif: "0000:00:00 00:00:00"))
    }
}

/// The website's own answers, kept by `npm run verify:journal-app -- … --fixtures`.
final class AnswerTests: XCTestCase {
    private func read<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"))
        return try JSONDecoder.journal.decode(type, from: Data(contentsOf: file))
    }

    func testEntries() throws {
        let draft = try read(Entry.self, "draft")
        XCTAssertEqual(draft.draft, "half a sent")
        XCTAssertTrue(draft.post.isOpen)
        XCTAssertNotNil(draft.timerStartedAt)
        let shared = try read(Entry.self, "shared")
        XCTAssertEqual(shared.comments.first?.content, "Lovely")
        XCTAssertNotNil(shared.post.closedAt)
        XCTAssertFalse(shared.canManagePhotos)
        XCTAssertEqual(try read(Entry.self, "link").post.link?.note, "A note")
        XCTAssertEqual(try read(Entry.self, "photo").post.photos.count, 1)
        struct Kinds: Decodable { var kinds: [QuestionKind] }
        XCTAssertFalse(try read(Kinds.self, "templates").kinds.isEmpty)
    }

    func testSavedJournalComesBackTheSame() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let post = try read(Entry.self, "shared").post
        SavedJournal(folder: folder).keep([post], .family)
        XCTAssertEqual(SavedJournal(folder: folder).posts(.family), [post])
    }
}

@MainActor
final class WritingTests: XCTestCase {
    private let demo = DemoJournal(pause: .zero, entries: [])

    private func blank() -> Writing { Writing(backend: demo, audience: .personal, pause: .zero) }

    private func media() throws -> Media {
        let file = FileManager.default.temporaryDirectory.appending(path: "a.jpg")
        try Data([1]).write(to: file)
        return Media(file: file, fileExtension: "jpg", contentType: "image/jpeg", isVideo: false, display: Data([1]))
    }

    func testLookingAtABlankPageMakesNoPost() async {
        await blank().leave()
        XCTAssertTrue(demo.entries.isEmpty)
    }

    func testWordsSaveThemselves() async {
        let writing = blank()
        writing.title = "A title"
        writing.draft = "Some words"
        await writing.leave()
        XCTAssertEqual(demo.entries.count, 1)
        XCTAssertEqual(demo.entries.first?.draft, "Some words")
        XCTAssertEqual(demo.entries.first?.post.title, "A title")
    }

    func testAPostEmptiedAgainGoes() async {
        let writing = blank()
        writing.draft = "Never mind"
        await writing.leave()
        writing.draft = ""
        await writing.leave()
        XCTAssertTrue(demo.entries.isEmpty)
    }

    func testFinishing() async {
        let writing = blank()
        XCTAssertFalse(writing.canFinish)
        writing.draft = "One.\n\nTwo."
        let id = await writing.finish()
        XCTAssertEqual(demo.entries.first?.post.id, id)
        XCTAssertEqual(demo.entries.first?.post.isOpen, false)
        XCTAssertEqual(demo.entries.first?.blocks.map(\.content), ["One.", "Two."])
        XCTAssertEqual(demo.entries.first?.draft, "")
    }

    func testInterviewing() async {
        let writing = blank()
        writing.setInterviewing(true)
        writing.draft = "It was a quiet day."
        await writing.send()
        XCTAssertEqual(writing.passages.map(\.isQuestion), [false, true])
        XCTAssertEqual(writing.draft, "")
        let first = writing.passages.last?.text
        await writing.askAgain()
        XCTAssertNotEqual(writing.passages.last?.text, first)
        await writing.dropQuestion()
        XCTAssertEqual(writing.passages.map(\.isQuestion), [false])
        XCTAssertEqual(demo.entries.first?.messages.count, 1)
    }

    func testAPhotoOffersItsDay() async throws {
        let writing = blank()
        await writing.add(try media(), takenOn: "2020-02-03")
        XCTAssertEqual(writing.photos.compactMap(\.remote).count, 1)
        XCTAssertEqual(writing.offeredDay, "2020-02-03")
        writing.answerDay(true)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(demo.entries.first?.post.date, "2020-02-03")
        XCTAssertTrue(writing.canFinish, "A photo is a post without words")
    }
}

@MainActor
final class PageTextViewTests: XCTestCase {
    /// The clipboard, holding these and nothing else.
    private func clipboard(_ fill: (NSPasteboard) -> Void) -> NSPasteboard {
        let board = NSPasteboard.withUniqueName()
        board.clearContents()
        fill(board)
        return board
    }

    private var tiff: Data {
        NSImage(size: .init(width: 4, height: 4), flipped: false) { $0.fill(); return true }.tiffRepresentation!
    }

    func testPastedWords() {
        XCTAssertEqual(Pasted(words: " https://example.com/a?b=c\n"), .link("https://example.com/a?b=c"))
        XCTAssertEqual(Pasted(words: "www.example.com"), .link("www.example.com"))
        XCTAssertEqual(Pasted(words: "Done."), .text("Done."))
        XCTAssertEqual(Pasted(words: "See https://example.com"), .text("See https://example.com"))
        XCTAssertEqual(Pasted(words: "“Stay a while.”"), .quote("Stay a while.", attribution: ""))
        XCTAssertEqual(Pasted(words: "\"Stay a while.\"\n— Rosa, at the door"), .quote("Stay a while.", attribution: "Rosa, at the door"))
        XCTAssertEqual(Pasted(words: "“Stay,” she said. “Please.”"), .text("“Stay,” she said. “Please.”"))
        XCTAssertNil(Pasted(words: " \n"))
    }

    func testPastedPictures() throws {
        func isPicture(_ board: NSPasteboard) -> Bool {
            guard case .media(let files) = Pasted(board) else { return false }
            return files.count == 1 && files.allSatisfy { MediaFile.canTake($0) && NSImage(contentsOf: $0) != nil }
        }
        let screenshot = clipboard { $0.setData(tiff, forType: .tiff) }
        XCTAssertTrue(Pasted.isOn(screenshot))
        XCTAssertTrue(isPicture(screenshot))
        // A browser's copied picture brings its address along.
        XCTAssertTrue(isPicture(clipboard { $0.setData(tiff, forType: .tiff); $0.setString("https://example.com/a.png", forType: .string) }))
        // A word processor's words bring a picture of themselves.
        XCTAssertEqual(Pasted(clipboard { $0.setData(tiff, forType: .tiff); $0.setString("Hello", forType: .string) }), .text("Hello"))

        let photo = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).tiff.png")
        try XCTUnwrap(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])).write(to: photo)
        XCTAssertTrue(isPicture(clipboard { $0.writeObjects([photo as NSURL]) }))
        XCTAssertNil(Pasted(clipboard { $0.writeObjects([URL(filePath: "/tmp/taxes.pdf") as NSURL]) }))
        XCTAssertFalse(Pasted.isOn(clipboard { _ in }))
    }

    func testPasteReachesTheWindow() {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 100, height: 100), styleMask: .titled, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        var pastes = 0
        let anchor = WindowPaste.Anchor()
        anchor.catcher.canPaste = { true }
        anchor.catcher.onPaste = { pastes += 1 }
        window.contentView?.addSubview(anchor)
        XCTAssertTrue(window.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        XCTAssertEqual(pastes, 1)
        anchor.removeFromSuperview()
        XCTAssertFalse(window.tryToPerform(#selector(NSText.paste(_:)), with: nil))
    }

    private func type(_ text: String) -> PageTextView {
        let view = PageTextView.make()
        view.frame.size.width = 400
        view.string = text
        view.restyle()
        view.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
        view.insertNewline(nil)
        return view
    }

    func testReturnKeepsAListGoing() {
        XCTAssertEqual(type("- one").string, "- one\n- ")
        XCTAssertEqual(type("- one\n- ").string, "- one\n")
        XCTAssertEqual(type("plain").string, "plain\n")
    }

    func testItGrowsWithItsWords() {
        let view = PageTextView.make()
        let empty = view.height(for: 400)
        view.string = String(repeating: "words and more ", count: 60)
        view.restyle()
        XCTAssertGreaterThan(view.height(for: 400), empty * 4)
        XCTAssertGreaterThan(view.height(for: 200), view.height(for: 400))
    }
}
