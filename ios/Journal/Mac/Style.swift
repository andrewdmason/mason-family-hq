import AppKit
import SwiftUI

/// The journal's look: warm paper, New York for everything you read or write,
/// and one ink colour for each kind of post.
enum Style {
    static let paper = Color(light: 0xF6F1E7, dark: 0x1C1916)
    static let card = Color(light: 0xFFFDF8, dark: 0x292420)
    static let ink = Color(light: 0x2B2521, dark: 0xF0E9DF)
    static let faint = Color(light: 0x8B7F74, dark: 0xA2968A)
    static let rule = Color(light: 0xE6DDCF, dark: 0x3A332D)
    static let accent = Color(light: 0x7F4327, dark: 0xD79A78)

    /// The feed and a page's column.
    static let feedWidth: CGFloat = 600
    static let pageWidth: CGFloat = 640

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension Template {
    var color: Color {
        switch self {
        case .text: Color(light: 0x4E5A6B, dark: 0x7C8BA0)
        case .photo: Color(light: 0xC4553B, dark: 0xD9735A)
        case .question: Color(light: 0x7D5BA6, dark: 0x9A7BC2)
        case .quote: Color(light: 0xD1922A, dark: 0xDDA648)
        case .link: Color(light: 0x4C8A63, dark: 0x66A67D)
        case .recap: Color(light: 0x3B7EA1, dark: 0x5A9CBF)
        }
    }
}

extension QuestionKind {
    /// A recurring post's own colour, none of the templates'.
    var color: Color {
        symbol == "calendar" ? Color(light: 0xB34D78, dark: 0xCB6E95) : Color(light: 0x2E8C8A, dark: 0x4FA8A5)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension EnvironmentValues {
    /// Being drawn into a picture (DebugRender), where scroll views and text
    /// fields come out blank and plain text stands in for them.
    @Entry var isPicture = false
}

extension View {
    /// A sheet of paper lying on the page.
    func cardSurface(_ radius: CGFloat = 18) -> some View {
        background(Style.card, in: .rect(cornerRadius: radius, style: .continuous))
            .clipShape(.rect(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Style.rule.opacity(0.7), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.07), radius: 12, y: 5)
    }
}

/// A page that scrolls.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.isPicture) private var isPicture

    var body: some View {
        if isPicture {
            content.frame(maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView { content.frame(maxWidth: .infinity) }
        }
    }
}

/// A kind of post's symbol on its colour, as big as asked.
struct TemplateDot: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 54

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .circle)
    }
}

extension TemplateDot {
    init(template: Template, size: CGFloat = 54) {
        self.init(symbol: template.symbol, color: template.color, size: size)
    }
}

/// A filled button in one colour.
struct PillStyle: ButtonStyle {
    var color: Color = Style.accent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(color.gradient, in: .capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(.capsule)
    }
}

/// A quiet one, for beside it.
struct QuietStyle: ButtonStyle {
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Style.ink.opacity(0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Style.ink.opacity(configuration.isPressed ? 0.12 : isOver ? 0.07 : 0), in: .capsule)
            .contentShape(.capsule)
            .onHover { isOver = $0 }
    }
}

/// A family member as their initial.
struct Initial: View {
    let name: String
    var size: CGFloat = 26

    private static let colors: [Color] = Template.allCases.map(\.color)
    private var color: Color {
        Self.colors[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.colors.count]
    }

    var body: some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Personal or Family, one tap each.
struct AudiencePicker: View {
    let audience: Audience
    let pick: (Audience) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Audience.allCases, id: \.self) { choice in
                Button { pick(choice) } label: {
                    Label(choice.label, systemImage: choice.symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(choice == audience ? Style.ink : Style.faint)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(choice == audience ? Style.card : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == audience ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Style.ink.opacity(0.07), in: .capsule)
    }
}

/// A line you type in, sized to what's in it.
struct PaperField: View {
    let prompt: String
    @Binding var text: String
    var font: Font
    var color: Color = Style.ink
    @Environment(\.isPicture) private var isPicture

    var body: some View {
        if isPicture {
            Text(text.isEmpty ? prompt : text)
                .font(font)
                .foregroundStyle(text.isEmpty ? Style.faint.opacity(0.6) : color)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Style.faint.opacity(0.6)), axis: .vertical)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(color)
        }
    }
}
