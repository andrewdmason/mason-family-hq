import AppKit
import SwiftUI

/// Where the writing happens: plain words on the page, as tall as they need.
/// `# ` makes a heading and `- ` a list, shown as they'll read once it's
/// posted, with the marks left faint.
struct WritingText: View {
    @Binding var text: String
    var prompt: String = ""
    var size: CGFloat = 18
    /// Take the keyboard when it appears.
    var takesFocus = false
    /// Pictures pasted into it.
    var onPictures: (([URL]) -> Void)?
    @Environment(\.isPicture) private var isPicture

    var body: some View {
        if isPicture {
            if text.isEmpty {
                Text(prompt).font(Style.serif(size)).foregroundStyle(Style.faint.opacity(0.6))
            } else {
                PostText(text, size: size)
            }
        } else {
            Editor(text: $text, size: size, takesFocus: takesFocus, onPictures: onPictures)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(prompt)
                            .font(Style.serif(size))
                            .foregroundStyle(Style.faint.opacity(0.6))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
        }
    }
}

private struct Editor: NSViewRepresentable {
    @Binding var text: String
    let size: CGFloat
    let takesFocus: Bool
    let onPictures: (([URL]) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> PageTextView {
        let view = PageTextView.make()
        view.delegate = context.coordinator
        view.wordSize = size
        view.takesFocus = takesFocus
        view.onPictures = onPictures
        view.string = text
        view.restyle()
        return view
    }

    func updateNSView(_ view: PageTextView, context: Context) {
        context.coordinator.editor = self
        view.onPictures = onPictures
        // Changed from outside (sent, or loaded), not by typing.
        if view.string != text {
            view.string = text
            view.restyle()
            view.undoManager?.removeAllActions(withTarget: view)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PageTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: nsView.height(for: width))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var editor: Editor
        init(_ editor: Editor) { self.editor = editor }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? PageTextView else { return }
            view.restyle()
            editor.text = view.string
        }
    }
}

final class PageTextView: NSTextView {
    var wordSize: CGFloat = 18
    var takesFocus = false
    var onPictures: (([URL]) -> Void)?

    static func make() -> PageTextView {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        let view = PageTextView(frame: .zero, textContainer: container)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.isContinuousSpellCheckingEnabled = true
        view.insertionPointColor = NSColor(Style.accent)
        return view
    }

    /// Dropped photos are for the page behind, not a path typed into the words.
    override func updateDragTypeRegistration() { unregisterDraggedTypes() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard takesFocus, let window else { return }
        takesFocus = false
        DispatchQueue.main.async {
            window.makeFirstResponder(self)
            self.setSelectedRange(NSRange(location: (self.string as NSString).length, length: 0))
        }
    }

    func height(for width: CGFloat) -> CGFloat {
        guard let container = textContainer, let layout = layoutManager else { return 0 }
        if container.size.width != width { container.size.width = width }
        layout.ensureLayout(for: container)
        let words = layout.usedRect(for: container).height
        return ceil(max(words, wordSize * 1.6))
    }

    // MARK: Its look

    private static func serif(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return font.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? font
    }

    func restyle() {
        guard let storage = textStorage, !hasMarkedText() else { return }
        let body = NSMutableParagraphStyle()
        body.lineSpacing = wordSize * 0.32
        body.paragraphSpacing = wordSize * 0.6
        let base: [NSAttributedString.Key: Any] = [
            .font: Self.serif(wordSize), .foregroundColor: NSColor(Style.ink), .paragraphStyle: body,
        ]
        typingAttributes = base
        let words = storage.string as NSString
        storage.beginEditing()
        storage.setAttributes(base, range: NSRange(location: 0, length: words.length))
        words.enumerateSubstrings(in: NSRange(location: 0, length: words.length), options: .byLines) { line, range, _, _ in
            guard let line else { return }
            let faint: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor(Style.faint).withAlphaComponent(0.6)]
            if let heading = line.firstMatch(of: /^\s*(#{1,3})\s+/) {
                let font = Self.serif(PostText.headingSize(heading.1.count, self.wordSize), .semibold)
                storage.addAttribute(.font, value: font, range: range)
                storage.addAttributes(faint, range: NSRange(location: range.location, length: heading.0.utf16.count))
            } else if let bullet = line.firstMatch(of: /^\s*[-*+•·]\s+/) {
                let list = body.mutableCopy() as! NSMutableParagraphStyle
                let mark = String(bullet.0) as NSString
                list.headIndent = mark.size(withAttributes: [.font: Self.serif(self.wordSize)]).width
                list.paragraphSpacing = self.wordSize * 0.25
                storage.addAttribute(.paragraphStyle, value: list, range: range)
                storage.addAttributes(faint, range: NSRange(location: range.location, length: mark.length))
            }
        }
        storage.endEditing()
    }

    // MARK: Typing

    /// Return in a list starts the next item, and on an empty item ends the list.
    override func insertNewline(_ sender: Any?) {
        let words = string as NSString
        let caret = selectedRange()
        let line = words.lineRange(for: NSRange(location: caret.location, length: 0))
        let before = words.substring(with: NSRange(location: line.location, length: caret.location - line.location))
        guard caret.length == 0, let bullet = before.firstMatch(of: /^(\s*[-*+•·]\s+)(.*)$/) else {
            super.insertNewline(sender)
            return
        }
        if bullet.2.isEmpty {
            insertText("", replacementRange: NSRange(location: line.location, length: before.utf16.count))
        } else {
            insertText("\n\(bullet.1)", replacementRange: caret)
        }
    }

    override func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        if let onPictures {
            let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
                .filter(MediaFile.canTake)
            if !files.isEmpty { return onPictures(files) }
            if board.string(forType: .string) == nil, let file = Self.pastedPicture(board) { return onPictures([file]) }
        }
        pasteAsPlainText(sender)
    }

    /// A picture copied from somewhere that isn't a file, like a screenshot.
    private static func pastedPicture(_ board: NSPasteboard) -> URL? {
        guard let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { return nil }
        let file = FileManager.default.temporaryDirectory.appending(path: "pasted-\(UUID().uuidString).png")
        return (try? png.write(to: file)) != nil ? file : nil
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), onPictures != nil, NSPasteboard.general.canReadObject(forClasses: [NSImage.self]) {
            return isEditable
        }
        return super.validateUserInterfaceItem(item)
    }
}

/// A post's words, laid out to read.
struct PostText: View {
    let content: String
    var size: CGFloat

    init(_ content: String, size: CGFloat = 18) {
        self.content = content
        self.size = size
    }

    static func headingSize(_ level: Int, _ size: CGFloat) -> CGFloat {
        size * (level == 1 ? 1.5 : level == 2 ? 1.28 : 1.12)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.85) {
            ForEach(Array(JournalText.blocks(content).enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let text):
                    Text(Self.inline(text)).font(Style.serif(Self.headingSize(level, size), .semibold)).padding(.top, size * 0.3)
                case .paragraph(let text):
                    Text(Self.inline(text)).font(Style.serif(size)).lineSpacing(size * 0.32)
                case .list(let items):
                    VStack(alignment: .leading, spacing: size * 0.4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: size * 0.6) {
                                Circle().fill(Style.accent.opacity(0.7)).frame(width: 5, height: 5).offset(y: -size * 0.2)
                                Text(Self.inline(item)).font(Style.serif(size)).lineSpacing(size * 0.32)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    /// Bold, italics and links within a line.
    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
