import SceneKit
import SwiftUI

// What Math and the house need drawn the same on the iPhone and the Mac: the
// pictures they paint in code, the colours they mix, and the paths they cut
// shapes from. They were written with UIKit's names; on the Mac the same
// calls go to AppKit here, so the games read the same on both.

#if canImport(UIKit)
import UIKit
typealias PlatformBezierPath = UIBezierPath
#else
import AppKit
typealias PlatformBezierPath = NSBezierPath

extension NSBezierPath {
    func addLine(to point: CGPoint) { line(to: point) }
    func addCurve(to point: CGPoint, controlPoint1: CGPoint, controlPoint2: CGPoint) {
        curve(to: point, controlPoint1: controlPoint1, controlPoint2: controlPoint2)
    }
}

extension NSImage {
    /// A picture from Core Graphics, a pixel to a point (as `UIImage(cgImage:)` is at scale 1).
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: CGSize(width: cgImage.width, height: cgImage.height))
    }

    /// The picture's pixels, as UIImage hands them over.
    var cgImage: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }
}
#endif

extension PlatformImage {
    /// A picture painted in code into a canvas `size` points across, `scale`
    /// pixels to the point, with the origin at the top left as on the phone.
    /// What's drawn with UIKit-style calls (`setFill`, an `NSString`'s
    /// `draw(at:withAttributes:)`) lands the right way up on both.
    static func painted(_ size: CGSize, scale: CGFloat = 1, opaque: Bool = false,
                        draw: (CGContext) -> Void) -> PlatformImage {
        #if canImport(UIKit)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
        #else
        let width = max(1, Int((size.width * scale).rounded())), height = max(1, Int((size.height * scale).rounded()))
        guard let cg = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)
        else { return NSImage(size: size) }
        // Top-left origin, a point to `scale` pixels: UIKit's canvas.
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: scale, y: -scale)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        draw(cg)
        NSGraphicsContext.current = previous
        guard let made = cg.makeImage() else { return NSImage(size: size) }
        return NSImage(cgImage: made, size: size)
        #endif
    }

    /// Draw the picture filling `rect` of the current canvas, the right way up
    /// (an NSImage drawn plainly into a top-left canvas comes out upside down).
    func drawUpright(in rect: CGRect) {
        #if canImport(UIKit)
        draw(in: rect)
        #else
        draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        #endif
    }
}

extension PlatformColor {
    /// The colour's red, green, blue and alpha, from 0 to 1. On the Mac a grey
    /// (`.white`, `.gray`) has no red to ask for until it's put in sRGB.
    var rgba: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #if canImport(UIKit)
        if !getRed(&r, green: &g, blue: &b, alpha: &a) {
            var w: CGFloat = 0
            getWhite(&w, alpha: &a)
            (r, g, b) = (w, w, w)
        }
        #else
        (usingColorSpace(.sRGB) ?? self).getRed(&r, green: &g, blue: &b, alpha: &a)
        #endif
        return (r, g, b, a)
    }

    /// Hue, saturation, brightness and alpha; nil for a colour that has none.
    var hsba: (h: CGFloat, s: CGFloat, b: CGFloat, a: CGFloat)? {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #if canImport(UIKit)
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return nil }
        #else
        guard let rgb = usingColorSpace(.sRGB) else { return nil }
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        #endif
        return (h, s, b, a)
    }
}

#if os(macOS)
extension NSBezierPath {
    /// UIKit's rounded rectangle, the same corner both ways.
    convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    }
}
#endif

// A view from UIKit or AppKit in SwiftUI (the games' SceneKit views), written
// once: `makeView` and `updateView` stand for `makeUIView`/`makeNSView` and
// `updateUIView`/`updateNSView`.
#if canImport(UIKit)
typealias PlatformView = UIView
protocol PlatformViewRepresentable: UIViewRepresentable {
    associatedtype Made: UIView
    func makeView(context: Context) -> Made
    func updateView(_ view: Made, context: Context)
}

extension PlatformViewRepresentable {
    func makeUIView(context: Context) -> Made { makeView(context: context) }
    func updateUIView(_ view: Made, context: Context) { updateView(view, context: context) }
}
#else
typealias PlatformView = NSView
protocol PlatformViewRepresentable: NSViewRepresentable {
    associatedtype Made: NSView
    func makeView(context: Context) -> Made
    func updateView(_ view: Made, context: Context)
}

extension PlatformViewRepresentable {
    func makeNSView(context: Context) -> Made { makeView(context: context) }
    func updateNSView(_ view: Made, context: Context) { updateView(view, context: context) }
}
#endif

extension Color {
    /// Body text's own colour, never the app's tint.
    #if canImport(UIKit)
    static let tuttlesLabel = Color(.label)
    #else
    static let tuttlesLabel = Color(nsColor: .labelColor)
    #endif
}

extension PlatformImage {
    /// A system symbol `pointSize` tall, drawn in one colour.
    static func symbol(_ name: String, pointSize: CGFloat, weight: Font.Weight = .bold, color: PlatformColor) -> PlatformImage? {
        #if canImport(UIKit)
        let config = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight == .bold ? .bold : .regular)
        return UIImage(systemName: name, withConfiguration: config)?.withTintColor(color, renderingMode: .alwaysOriginal)
        #else
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight == .bold ? .bold : .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
        #endif
    }
}

extension View {
    /// The bar at the top of a game: shown or not, and with nothing behind it.
    @ViewBuilder func gameBar(_ shown: Bool) -> some View {
        #if os(iOS)
        toolbar(shown ? .visible : .hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
        #else
        toolbar(shown ? .visible : .hidden, for: .windowToolbar)
        #endif
    }

    /// The phone's status bar out of the way (a Mac has none).
    @ViewBuilder func gameHidesStatusBar(_ hidden: Bool) -> some View {
        #if os(iOS)
        statusBarHidden(hidden)
        #else
        self
        #endif
    }
}

extension View {
    /// Nothing behind the bar at the top, so the scene shows through it.
    @ViewBuilder func gameBarClear() -> some View {
        #if os(iOS)
        toolbarBackground(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// A name typed in starts each word with a capital (the Mac's keyboard does as it's told).
    @ViewBuilder func capitalizesWords() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.words)
        #else
        self
        #endif
    }

    /// Something that takes over the screen on the phone, and on the Mac a
    /// sheet as big as most of the window.
    func cover<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                              @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #else
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().frame(minWidth: 900, idealWidth: 1100, minHeight: 640, idealHeight: 760)
        }
        #endif
    }
}

/// A key pressed during a game, on the Mac.
enum GameKey: Equatable {
    case left, right, up, down, space, enter, escape
    case char(Character)

    #if os(macOS)
    init?(_ event: NSEvent) {
        switch event.keyCode {
        case 123: self = .left
        case 124: self = .right
        case 126: self = .up
        case 125: self = .down
        case 49: self = .space
        case 36, 76: self = .enter
        case 53: self = .escape
        default:
            guard let c = event.charactersIgnoringModifiers?.lowercased().first else { return nil }
            self = .char(c)
        }
    }
    #endif
}

extension View {
    /// Keys pressed while this is on screen, on the Mac: `handle` says whether
    /// it took the key. A key typed into a text field, or with ⌘ held, is left
    /// alone. (The phone has no keys; there it does nothing.)
    func gameKeys(_ handle: @escaping (GameKey) -> Bool) -> some View {
        #if os(macOS)
        modifier(GameKeyMonitor(handle: handle))
        #else
        self
        #endif
    }

    /// What's laid over a game, on the Mac: a column as wide as a phone's
    /// screen or so, in the middle of a window that's wider than it's tall,
    /// with the scene filling the rest. On the phone it's the screen.
    @ViewBuilder func gameColumn(_ width: CGFloat = 560) -> some View {
        #if os(macOS)
        frame(maxWidth: width).frame(maxWidth: .infinity)
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct GameKeyMonitor: ViewModifier {
    let handle: (GameKey) -> Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                let handle = handle
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard !event.modifierFlags.contains(.command),
                          !(event.window?.firstResponder is NSText),
                          event.window?.attachedSheet == nil,
                          let key = GameKey(event) else { return event }
                    return MainActor.assumeIsolated { handle(key) } ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}
#endif

extension View {
    /// The card for doing up a spot, with the scene still to be seen and
    /// tapped behind it: on the phone a sheet part way up the screen; on the
    /// Mac a panel down the window's right-hand side.
    func decorCard<Card: View>(isPresented: Binding<Bool>, onDismiss: @escaping () -> Void,
                               @ViewBuilder card: @escaping () -> Card) -> some View {
        #if os(iOS)
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            card()
                .presentationDetents([.fraction(0.46)])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.46)))
                .presentationDragIndicator(.visible)
        }
        #else
        inspector(isPresented: isPresented) {
            card().inspectorColumnWidth(min: 320, ideal: 360, max: 440)
        }
        .onChange(of: isPresented.wrappedValue) { _, shown in if !shown { onDismiss() } }
        #endif
    }

    /// A sheet over a game, on the Mac: as big as it needs (a Mac sheet is
    /// otherwise only as big as what's in it), with a way to put it away
    /// (Esc, or the button), since there's no swiping it down.
    /// `closes: false` for one with a Done button of its own.
    @ViewBuilder func gameSheet(closes: Bool = true) -> some View {
        #if os(macOS)
        modifier(GameSheet(closes: closes))
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct GameSheet: ViewModifier {
    let closes: Bool
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .frame(minWidth: 460, idealWidth: 540, minHeight: 480, idealHeight: 680)
            .overlay(alignment: .topTrailing) {
                if closes {
                    Button("Close", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .keyboardShortcut(.cancelAction)
                    .padding(12)
                }
            }
    }
}
#endif

/// Math's models, sounds and questions, copied into the app as a folder:
/// at the top of the app on the phone, in Contents/Resources on the Mac.
enum MathAssets {
    static let folder = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appending(path: "MathAssets")
}
