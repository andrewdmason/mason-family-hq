import AVKit
import SwiftUI

/// A picture from a post, filling whatever room it's given.
struct Picture: View {
    let key: String
    let address: String
    @State private var image: CGImage?
    @Environment(\.isPicture) private var isPicture

    init(_ photo: Post.Photo) {
        key = photo.id.wire
        address = photo.url
    }

    init(address: String) {
        key = address
        self.address = address
    }

    private var shown: CGImage? {
        #if DEBUG
        // A picture of the app can't wait for its pictures.
        if isPicture, let url = URL(string: address), url.isFileURL { return PhotoStore.decode(try? Data(contentsOf: url)) }
        #endif
        return image
    }

    var body: some View {
        // The room decides the size, never the picture.
        Color.clear
            .overlay {
                if let shown {
                    Image(decorative: shown, scale: 2).resizable().scaledToFill()
                } else {
                    Style.ink.opacity(0.05)
                }
            }
            .clipped()
            .contentShape(.rect)
            .task(id: key) {
                guard !isPicture, let loaded = await PhotoStore.shared.image(key, at: address) else { return }
                withAnimation(.easeOut(duration: 0.2)) { image = loaded }
            }
    }
}

/// A post's photos together: one across, two side by side, more with the first
/// one big.
struct Mosaic: View {
    let photos: [Post.Photo]
    var height: CGFloat = 400
    var open: ((Int) -> Void)?

    var body: some View {
        HStack(spacing: 3) {
            if let first = photos.first { tile(0, first) }
            if photos.count == 2 {
                tile(1, photos[1])
            } else if photos.count > 2 {
                VStack(spacing: 3) {
                    tile(1, photos[1])
                    tile(2, photos[2]).overlay {
                        if photos.count > 3 {
                            Color.black.opacity(0.4).allowsHitTesting(false)
                            Text("+\(photos.count - 3)").font(Style.serif(26, .semibold)).foregroundStyle(.white)
                        }
                    }
                }
                .frame(width: 200)
            }
        }
        .frame(height: height)
    }

    @ViewBuilder
    private func tile(_ index: Int, _ photo: Post.Photo) -> some View {
        let picture = Picture(photo).overlay { if photo.videoUrl != nil { PlayMark() } }
        if let open {
            Button { open(index) } label: { picture }
                .buttonStyle(.plain)
                .accessibilityLabel(photo.videoUrl == nil ? "Photo \(index + 1)" : "Video \(index + 1)")
        } else {
            picture
        }
    }
}

struct PlayMark: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 20))
            .foregroundStyle(.white)
            .frame(width: 52, height: 52)
            .background(.black.opacity(0.45), in: .circle)
            .allowsHitTesting(false)
    }
}

/// The photos being looked at, over the whole window.
struct PhotoViewer: View {
    let photos: [Post.Photo]
    @State var index: Int
    let close: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.88)).ignoresSafeArea()
                .onTapGesture(perform: close)
            if photos.indices.contains(index) {
                Shown(photo: photos[index]).id(photos[index].id).padding(48)
            }
            HStack {
                arrow("chevron.left", "Previous", by: -1)
                Spacer()
                arrow("chevron.right", "Next", by: 1)
            }
            .padding(16)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: close) { mark("xmark") }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Close (Esc)")
                .padding(16)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
    }

    private func step(_ by: Int) -> KeyPress.Result {
        guard photos.indices.contains(index + by) else { return .ignored }
        index += by
        return .handled
    }

    @ViewBuilder
    private func arrow(_ symbol: String, _ label: String, by: Int) -> some View {
        if photos.indices.contains(index + by) {
            Button { _ = step(by) } label: { mark(symbol) }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
        }
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(.white.opacity(0.16), in: .circle)
            .contentShape(.circle)
    }

    private struct Shown: View {
        let photo: Post.Photo
        @State private var image: CGImage?
        @State private var player: AVPlayer?

        var body: some View {
            Group {
                if let player {
                    VideoPlayer(player: player)
                } else if let image {
                    Image(decorative: image, scale: 2).resizable().scaledToFit()
                        .clipShape(.rect(cornerRadius: 6, style: .continuous))
                        .allowsHitTesting(false)
                } else {
                    ProgressView().controlSize(.large).tint(.white)
                }
            }
            .task {
                if let video = photo.videoUrl.flatMap(URL.init(string:)) {
                    player = AVPlayer(url: video)
                    player?.play()
                } else {
                    image = await PhotoStore.shared.image(photo.id.wire, at: photo.url)
                }
            }
            .onDisappear { player?.pause() }
        }
    }
}
