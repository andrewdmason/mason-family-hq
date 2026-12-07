import SwiftUI

public enum Theme {
    /// The family site's brown (its theme color, #7f4327).
    public static let accent = Color(red: 0x7F / 255, green: 0x43 / 255, blue: 0x27 / 255)
    /// Its paper background, #faf7f0.
    public static let paper = Color(red: 0xFA / 255, green: 0xF7 / 255, blue: 0xF0 / 255)
}

public extension View {
    /// Keeps a phone-shaped column of content from stretching across a wide
    /// screen (an iPhone Duo open, Split View on a Mac): at most `width` wide,
    /// centred in whatever room there is. On a phone it changes nothing.
    func readableWidth(_ width: CGFloat = 640) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}

public extension View {
    /// The same for a scroll view or a list: its rows stay at most `width`
    /// wide, centred, while it still scrolls from edge to edge. On a phone it
    /// changes nothing.
    func readableMargins(_ width: CGFloat = 640) -> some View {
        modifier(ReadableMargins(width: width))
    }
}

private struct ReadableMargins: ViewModifier {
    let width: CGFloat
    @State private var available: CGFloat = 0

    func body(content: Content) -> some View {
        Group {
            if available > width + 32 {
                content.contentMargins(.horizontal, (available - width) / 2, for: .scrollContent)
            } else {
                content
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
    }
}
