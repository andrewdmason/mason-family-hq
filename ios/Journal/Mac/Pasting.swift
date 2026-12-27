import AppKit
import SwiftUI

extension Pasted {
    /// What's on the clipboard; nil when it's nothing the journal keeps.
    init?(_ board: NSPasteboard) {
        let files = Self.pictures(on: board)
        if !files.isEmpty {
            self = .media(files)
        } else if !board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]),
                  let words = board.string(forType: .string) {
            self.init(words: words)
        } else {
            return nil
        }
    }

    /// The photos and videos on it: files, or a picture copied from somewhere
    /// that isn't one, like a screenshot.
    static func pictures(on board: NSPasteboard) -> [URL] {
        let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
            .filter(MediaFile.canTake)
        if !files.isEmpty { return files }
        guard let kind = pictureKind(on: board), var data = board.data(forType: kind.type) else { return [] }
        if kind.type == .tiff {
            guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else { return [] }
            data = png
        }
        let file = FileManager.default.temporaryDirectory.appending(path: "pasted-\(UUID().uuidString).\(kind.fileExtension)")
        return (try? data.write(to: file)) != nil ? [file] : []
    }

    /// Whether there's something to paste, without reading it.
    static func isOn(_ board: NSPasteboard) -> Bool {
        board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            || pictureKind(on: board) != nil || board.availableType(from: [.string]) != nil
    }

    /// Copied words can come with a picture of themselves, and a copied
    /// picture with its address: words win over a picture, unless they're a link.
    private static func pictureKind(on board: NSPasteboard) -> (type: NSPasteboard.PasteboardType, fileExtension: String)? {
        if let words = board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !words.isEmpty, !isLink(words) { return nil }
        let kinds: [(NSPasteboard.PasteboardType, String)] = [
            (.init("public.heic"), "heic"), (.init("public.jpeg"), "jpg"), (.init("com.compuserve.gif"), "gif"),
            (.png, "png"), (.tiff, "png"),
        ]
        return kinds.first { board.availableType(from: [$0.0]) != nil }
    }
}

/// Takes Edit > Paste (⌘V) for the whole window when nothing being typed in
/// wants it. It sits after the window in the responder chain, so it works
/// wherever the last click was; SwiftUI's own paste needs something focused.
struct WindowPaste: NSViewRepresentable {
    let canPaste: () -> Bool
    let paste: () -> Void

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ view: Anchor, context: Context) {
        view.catcher.canPaste = canPaste
        view.catcher.onPaste = paste
    }

    final class Anchor: NSView {
        let catcher = Catcher()

        override func viewWillMove(toWindow new: NSWindow?) {
            super.viewWillMove(toWindow: new)
            if let window, window.nextResponder === catcher { window.nextResponder = catcher.nextResponder }
            catcher.nextResponder = nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.nextResponder !== catcher else { return }
            catcher.nextResponder = window.nextResponder
            window.nextResponder = catcher
        }
    }

    final class Catcher: NSResponder, NSUserInterfaceValidations {
        var canPaste: () -> Bool = { false }
        var onPaste: () -> Void = {}

        @objc func paste(_ sender: Any?) {
            if canPaste() { onPaste() }
        }

        func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
            item.action != #selector(paste(_:)) || canPaste()
        }
    }
}
