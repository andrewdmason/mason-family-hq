import SwiftUI

// A question's picture, and the picture filling the screen once it's tapped.
// It's drawn over the page rather than in a sheet: the section's clock stops
// when its page goes away, and "Time's up" can't be said over a sheet.

/// A figure cut from a printed page, on white in either look.
struct SectionPicture: View {
    let id: String
    let base64: String
    @Environment(\.enlargePicture) private var enlarge

    private static let made = NSCache<NSString, PlatformImage>()

    /// Made once: the page is drawn again every time something's picked.
    private var image: PlatformImage? {
        if let kept = Self.made.object(forKey: id as NSString) { return kept }
        guard let image = Data(base64Encoded: base64).flatMap(PlatformImage.init(data:)) else { return nil }
        Self.made.setObject(image, forKey: id as NSString)
        return image
    }

    var body: some View {
        if let image {
            Button { enlarge?(image) } label: {
                Image(platformImage: image).resizable().scaledToFit().frame(maxHeight: 260)
                    .padding(8)
                    .background(.white, in: .rect(cornerRadius: 12))
                    .overlay(alignment: .topTrailing) {
                        if enlarge != nil {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(.black.opacity(0.55), in: .circle)
                                .offset(x: 8, y: -8)
                        }
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(enlarge == nil)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("The question's picture")
            .accessibilityHint("Makes it bigger")
        }
    }
}

extension EnvironmentValues {
    /// Fills the screen with a question's picture; nil where nothing's there to show it.
    @Entry var enlargePicture: ((PlatformImage) -> Void)?
}

extension View {
    /// Lets the questions in here enlarge their pictures. Another question closes it.
    func enlargesPictures(question: Int?) -> some View { modifier(SectionPictureStage(question: question)) }
}

private struct SectionPictureStage: ViewModifier {
    let question: Int?
    @State private var shown: PlatformImage?

    func body(content: Content) -> some View {
        content
            .environment(\.enlargePicture) { image in withAnimation(.snappy) { shown = image } }
            .accessibilityHidden(shown != nil)
            .overlay {
                if let shown {
                    SectionPictureViewer(image: shown) { withAnimation(.snappy) { self.shown = nil } }
                        .transition(.opacity)
                }
            }
            .onChange(of: question) { shown = nil }
    }
}

struct SectionPictureViewer: View {
    let image: PlatformImage
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.ignoresSafeArea()
            #if os(iOS)
            ZoomingPicture(image: image).ignoresSafeArea(edges: .bottom).padding(.top, 60)
            if ZoomingPicture.isWide(image.size) {
                Text("Drag sideways to see it all. Double-tap to fit it.")
                    .font(.subheadline)
                    .foregroundStyle(.black.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 24)
                    .allowsHitTesting(false)
            }
            #else
            Image(platformImage: image).resizable().scaledToFit().padding(48)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
                .onTapGesture(perform: close)
            #endif
            Button(action: close) {
                Image(systemName: "xmark").font(.headline).foregroundStyle(.black).frame(width: 44, height: 44)
                    .background(.black.opacity(0.08), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close the picture")
            .padding(12)
        }
        .accessibilityAddTraits(.isModal)
    }
}

#if os(iOS)
/// Pinched, dragged about and double-tapped. One much wider than the phone
/// opens already zoomed in, since fitting the width would hardly be bigger.
struct ZoomingPicture: UIViewRepresentable {
    let image: UIImage

    static func isWide(_ size: CGSize) -> Bool { size.width > size.height * 1.8 }

    func makeUIView(context: Context) -> Scroller { Scroller(image) }
    func updateUIView(_ view: Scroller, context: Context) {}

    final class Scroller: UIScrollView, UIScrollViewDelegate {
        private let picture: UIImageView
        private var laid = CGSize.zero

        init(_ image: UIImage) {
            picture = UIImageView(image: image)
            super.init(frame: .zero)
            picture.contentMode = .scaleAspectFit
            addSubview(picture)
            delegate = self
            maximumZoomScale = 6
            contentInsetAdjustmentBehavior = .never
            let twice = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
            twice.numberOfTapsRequired = 2
            addGestureRecognizer(twice)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != laid, bounds.width > 0, bounds.height > 0, let size = picture.image?.size, size.width > 0, size.height > 0 else { return }
            laid = bounds.size
            zoomScale = 1
            let fit = min((bounds.width - 24) / size.width, (bounds.height - 24) / size.height)
            picture.frame = CGRect(x: 0, y: 0, width: size.width * fit, height: size.height * fit)
            contentSize = picture.frame.size
            zoomScale = ZoomingPicture.isWide(size) ? 2 : 1
            center()
            contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
            if zoomScale > 1 { Task { flashScrollIndicators() } }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { center() }

        private func center() {
            contentInset = UIEdgeInsets(top: max(12, (bounds.height - contentSize.height) / 2), left: max(12, (bounds.width - contentSize.width) / 2),
                                        bottom: max(12, (bounds.height - contentSize.height) / 2), right: max(12, (bounds.width - contentSize.width) / 2))
        }

        @objc func doubleTapped(_ tap: UITapGestureRecognizer) {
            guard zoomScale < 1.5 else { return setZoomScale(1, animated: true) }
            let at = tap.location(in: picture), size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
#endif
