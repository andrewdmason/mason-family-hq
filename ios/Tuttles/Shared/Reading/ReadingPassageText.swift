import SwiftUI

// The passage itself, to read and to mark. On the Mac it's a text view, so the
// highlighter works the way a pen does: drag across the words and they're
// marked; click a mark to take it away. On the iPhone a finger has to scroll as
// well, so it's the way it sets off that says which: across the words marks
// them, up or down scrolls, and held still a moment it marks whichever way it
// then goes. A tap on a mark takes it away. Pictures of the screen made
// without a window have the same words and marks as plain text.

/// How the passage is set, and the colours of what's marked on it.
enum ReadingInk {
    #if os(macOS)
    static let size: CGFloat = 18
    #else
    /// As big as the phone's own text size asks for.
    static var size: CGFloat { UIFontMetrics(forTextStyle: .body).scaledValue(for: 18) }
    #endif

    /// The highlighter's yellow.
    static let mark = PlatformColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 0.50)
    /// The words that settle a question, shown once it's been marked.
    static let proof = PlatformColor(red: 0.20, green: 0.66, blue: 0.42, alpha: 0.30)
    static let proofLine = PlatformColor(red: 0.13, green: 0.52, blue: 0.32, alpha: 1)
    /// A word-in-context question's word.
    static let focusLine = PlatformColor(red: 0.84, green: 0.15, blue: 0.12, alpha: 1)

    static var font: PlatformFont {
        let plain = PlatformFont.systemFont(ofSize: size)
        return plain.fontDescriptor.withDesign(.serif).flatMap { PlatformFont(descriptor: $0, size: size) } ?? plain
    }

    private static var ink: PlatformColor {
        #if os(macOS)
        .labelColor
        #else
        .label
        #endif
    }

    private static var base: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 7
        paragraph.paragraphSpacing = 16
        return [.font: font, .foregroundColor: ink, .paragraphStyle: paragraph]
    }

    /// Everything drawn on the passage, laid over its plain setting. Proof
    /// goes on last: where it's also highlighted, it's the green that shows.
    static func paint(_ text: NSMutableAttributedString, marks: [Range<Int>], proof: [Range<Int>], focus: Range<Int>?) {
        let whole = NSRange(location: 0, length: text.length)
        text.setAttributes(base, range: whole)
        func clipped(_ range: Range<Int>) -> NSRange? {
            let from = max(0, range.lowerBound), to = min(text.length, range.upperBound)
            return from < to ? NSRange(location: from, length: to - from) : nil
        }
        for range in marks.compactMap(clipped) {
            text.addAttribute(.backgroundColor, value: mark, range: range)
        }
        for range in proof.compactMap(clipped) {
            text.addAttributes([.backgroundColor: Self.proof, .underlineStyle: NSUnderlineStyle.single.rawValue,
                                .underlineColor: proofLine], range: range)
        }
        if let range = focus.flatMap(clipped) {
            text.addAttributes([.backgroundColor: focusLine.withAlphaComponent(0.13), .underlineStyle: NSUnderlineStyle.single.rawValue,
                                .underlineColor: focusLine], range: range)
        }
    }

    static func attributed(_ passage: String, marks: [Range<Int>], proof: [Range<Int>], focus: Range<Int>?) -> NSAttributedString {
        let text = NSMutableAttributedString(string: passage)
        paint(text, marks: marks, proof: proof, focus: focus)
        return text
    }
}

extension Color {
    init(platform colour: PlatformColor) {
        #if canImport(UIKit)
        self.init(uiColor: colour)
        #else
        self.init(nsColor: colour)
        #endif
    }
}

struct ReadingPassageText: View {
    let passage: String
    var marks: [Range<Int>] = []
    /// The words that settle the open question, once it's been marked.
    var proof: [Range<Int>] = []
    var focus: Range<Int>?
    /// The highlighter is in hand.
    var highlighting = false
    /// How much of the bottom has something over it (the phone's questions): the last lines scroll clear of it.
    var covered: CGFloat = 0
    /// As plain text, with no highlighter.
    var plain = false
    var onHighlight: (Range<Int>) -> Void = { _ in }
    /// Says whether there was a mark there to take away.
    var onErase: (Int) -> Bool = { _ in false }

    var body: some View {
        #if os(macOS)
        if plain {
            // (No scrolling: a picture drawn without a window can't draw a scroll view.)
            still.frame(maxHeight: .infinity, alignment: .top)
        } else {
            ReadingTextView(passage: passage, marks: marks, proof: proof, focus: focus, highlighting: highlighting,
                            onHighlight: onHighlight, onErase: onErase)
        }
        #else
        ReadingTextView(passage: passage, marks: marks, proof: proof, focus: focus, highlighting: highlighting,
                        covered: covered, onHighlight: onHighlight, onErase: onErase)
        #endif
    }

    #if os(macOS)
    private var still: some View {
        Text(words)
            .lineSpacing(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 30)
            .padding(.vertical, 24)
    }

    private var words: AttributedString {
        let text = ReadingInk.attributed(passage.replacingOccurrences(of: "\n", with: "\n\n"), marks: shifted(marks),
                                         proof: shifted(proof), focus: focus.map { shifted([$0])[0] })
        return (try? AttributedString(text, including: \.appKit)) ?? AttributedString(passage)
    }

    /// Plain text has no space between paragraphs but an empty line, which moves everything after it along by one.
    private func shifted(_ ranges: [Range<Int>]) -> [Range<Int>] {
        let units = Array(passage.utf16)
        func moved(_ at: Int) -> Int { at + units.prefix(at).count { $0 == 10 } }
        return ranges.map { moved($0.lowerBound)..<moved($0.upperBound) }
    }
    #endif
}

#if os(macOS)
/// The Mac's text view under the passage.
private struct ReadingTextView: NSViewRepresentable {
    let passage: String
    let marks: [Range<Int>]
    let proof: [Range<Int>]
    let focus: Range<Int>?
    let highlighting: Bool
    let onHighlight: (Range<Int>) -> Void
    let onErase: (Int) -> Bool

    final class Coordinator {
        var drawn: Drawn?
        var shown: [Range<Int>] = []
    }

    /// What's on the page, to know when it needs drawing again.
    struct Drawn: Equatable {
        let passage: String
        let marks: [Range<Int>]
        let proof: [Range<Int>]
        let focus: Range<Int>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let view = PassageTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 600))
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isRichText = true
        view.textContainerInset = NSSize(width: 26, height: 22)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.lineFragmentPadding = 4
        view.setAccessibilityLabel("Passage")
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? PassageTextView, let storage = view.textStorage else { return }
        view.highlighting = highlighting
        view.onHighlight = { onHighlight($0.location..<($0.location + $0.length)) }
        view.onErase = onErase
        // While the highlighter's in hand, what's being dragged over already looks marked.
        view.selectedTextAttributes = highlighting
            ? [.backgroundColor: ReadingInk.mark]
            : [.backgroundColor: NSColor.selectedTextBackgroundColor]

        let drawn = Drawn(passage: passage, marks: marks, proof: proof, focus: focus)
        if context.coordinator.drawn != drawn {
            storage.beginEditing()
            if storage.string != passage {
                storage.setAttributedString(NSAttributedString(string: passage))
            }
            ReadingInk.paint(storage, marks: marks, proof: proof, focus: focus)
            storage.endEditing()
            context.coordinator.drawn = drawn
        }
        // The proof for a question just opened comes into view.
        if context.coordinator.shown != proof {
            context.coordinator.shown = proof
            if let first = proof.min(by: { $0.lowerBound < $1.lowerBound }) {
                let range = NSRange(location: first.lowerBound, length: first.count)
                DispatchQueue.main.async { view.scrollRangeToVisible(range) }
            }
        }
    }
}

/// A text view that highlights what's dragged over, when the highlighter's in hand.
private final class PassageTextView: NSTextView {
    var highlighting = false
    var onHighlight: ((NSRange) -> Void)?
    var onErase: ((Int) -> Bool)?

    override func mouseDown(with event: NSEvent) {
        // (This follows the drag, and comes back when the button's let go.)
        super.mouseDown(with: event)
        guard highlighting else { return }
        let dragged = selectedRange()
        if dragged.length > 0 {
            setSelectedRange(NSRange(location: dragged.location, length: 0))
            onHighlight?(dragged)
        } else if let window {
            // A click with no drag: on a mark, it takes the mark away.
            let index = characterIndex(for: window.convertPoint(toScreen: event.locationInWindow))
            if index != NSNotFound { _ = onErase?(index) }
        }
    }

    /// The keys are the screen's (1 to 4 pick a choice, the arrows change question), not the passage's.
    override func keyDown(with event: NSEvent) {
        nextResponder?.keyDown(with: event)
    }
}
#endif

#if os(iOS)
/// The iPhone's text view under the passage.
private struct ReadingTextView: UIViewRepresentable {
    let passage: String
    let marks: [Range<Int>]
    let proof: [Range<Int>]
    let focus: Range<Int>?
    let highlighting: Bool
    let covered: CGFloat
    let onHighlight: (Range<Int>) -> Void
    let onErase: (Int) -> Bool

    /// What's on the page, to know when it needs drawing again.
    struct Drawn: Equatable {
        let passage: String
        let marks: [Range<Int>]
        let proof: [Range<Int>]
        let focus: Range<Int>?
        /// It's set again if the phone's text size is changed.
        let size: CGFloat
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        // (The older text layout: it says exactly which letter is under a finger.)
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        // Its own selection would fight the highlighter for a held finger.
        view.isSelectable = false
        view.backgroundColor = .clear
        view.alwaysBounceVertical = true
        view.textContainerInset = UIEdgeInsets(top: 18, left: 16, bottom: 24, right: 16)
        view.accessibilityLabel = "Passage"
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.page = self
        if view.contentInset.bottom != covered {
            view.contentInset.bottom = covered
            view.verticalScrollIndicatorInsets.bottom = covered
        }
        coordinator.draw(view)
        // The proof for a question just opened comes into view, above the questions.
        if coordinator.shown != proof {
            coordinator.shown = proof
            if let first = proof.min(by: { $0.lowerBound < $1.lowerBound }) {
                DispatchQueue.main.async { coordinator.show(first, in: view) }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var page: ReadingTextView
        var shown: [Range<Int>] = []
        private var drawn: Drawn?
        /// Where the finger went down, and what it's gone over since, not yet let go of.
        private var from: Int?
        private var live: Range<Int>?
        private let across = UIPanGestureRecognizer()
        private let hold = UILongPressGestureRecognizer()
        private let tap = UITapGestureRecognizer()
        private let feel = UIImpactFeedbackGenerator(style: .light)

        init(_ page: ReadingTextView) { self.page = page }

        func attach(to view: UITextView) {
            across.addTarget(self, action: #selector(dragged))
            across.maximumNumberOfTouches = 1
            across.delegate = self
            hold.addTarget(self, action: #selector(held))
            hold.minimumPressDuration = 0.25
            hold.delegate = self
            tap.addTarget(self, action: #selector(tapped))
            for gesture in [across, hold, tap] { view.addGestureRecognizer(gesture) }
            // Scrolling waits to hear which way the finger set off.
            view.panGestureRecognizer.require(toFail: across)
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard page.highlighting else { return false }
            guard gesture === across, let view = gesture.view else { return true }
            let speed = across.velocity(in: view)
            return abs(speed.x) > abs(speed.y)
        }

        /// The passage with its marks, and what's under the finger as if it were one already.
        func draw(_ view: UITextView) {
            let marks = live.map { ReadingMarks.adding($0, to: page.marks) } ?? page.marks
            let now = Drawn(passage: page.passage, marks: marks, proof: page.proof, focus: page.focus, size: ReadingInk.size)
            guard now != drawn else { return }
            drawn = now
            let storage = view.textStorage
            storage.beginEditing()
            if storage.string != page.passage { storage.setAttributedString(NSAttributedString(string: page.passage)) }
            ReadingInk.paint(storage, marks: marks, proof: page.proof, focus: page.focus)
            storage.endEditing()
        }

        func show(_ range: Range<Int>, in view: UITextView) {
            let glyphs = view.layoutManager.glyphRange(forCharacterRange: NSRange(location: range.lowerBound, length: range.count), actualCharacterRange: nil)
            let words = view.layoutManager.boundingRect(forGlyphRange: glyphs, in: view.textContainer)
            let room = view.bounds.height - view.adjustedContentInset.top - view.adjustedContentInset.bottom
            // A line or two above it for the sense of it.
            let above = max(12, min(64, (room - words.height) / 2))
            let top = -view.adjustedContentInset.top
            let most = max(top, view.contentSize.height + view.adjustedContentInset.bottom - view.bounds.height)
            let y = words.minY + view.textContainerInset.top - above + top
            view.setContentOffset(CGPoint(x: 0, y: min(most, max(top, y))), animated: true)
        }

        private func letter(at point: CGPoint, in view: UITextView) -> Int {
            let inside = CGPoint(x: point.x - view.textContainerInset.left, y: point.y - view.textContainerInset.top)
            return view.layoutManager.characterIndex(for: inside, in: view.textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
        }

        @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            let at = gesture.location(in: view), moved = gesture.translation(in: view)
            // It's only noticed once the finger's moved a little: it starts from where it went down.
            follow(gesture, from: CGPoint(x: at.x - moved.x, y: at.y - moved.y), to: at, in: view)
        }

        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            let at = gesture.location(in: view)
            follow(gesture, from: at, to: at, in: view)
        }

        private func follow(_ gesture: UIGestureRecognizer, from start: CGPoint, to point: CGPoint, in view: UITextView) {
            switch gesture.state {
            case .began, .changed:
                if gesture.state == .began {
                    from = letter(at: start, in: view)
                    feel.impactOccurred()
                }
                guard let from else { return }
                let to = letter(at: point, in: view)
                live = ReadingMarks.snapped(min(from, to)..<(max(from, to) + 1), in: page.passage)
                draw(view)
            case .ended:
                let done = live
                live = nil
                from = nil
                if let done { page.onHighlight(done) }
                draw(view)
            default:
                live = nil
                from = nil
                draw(view)
            }
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            if page.onErase(letter(at: gesture.location(in: view), in: view)) { feel.impactOccurred() }
        }
    }
}
#endif
