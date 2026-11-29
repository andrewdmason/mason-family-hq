import SwiftUI

extension Text {
    /// A starred event's words, a small star in front (`size`, smaller than
    /// the words): for where a title is one run of text with other runs. On
    /// the Mac's cards and the phone's blocks and rows alike.
    static func starred(_ starred: Bool, _ title: String, size: CGFloat = 8.5) -> Text {
        guard starred else { return Text(title) }
        let star = Text(Image(systemName: "star.fill")).font(.system(size: size, weight: .semibold)).baselineOffset(size * 0.12)
        return Text("\(star) \(title)")
    }
}
