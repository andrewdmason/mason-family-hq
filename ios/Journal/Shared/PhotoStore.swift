import CryptoKit
import Foundation
import ImageIO

/// The pictures in posts, kept on this Mac: the website's links to them last an
/// hour, but the picture behind a photo's id never changes.
actor PhotoStore {
    static let shared = PhotoStore()

    private let folder = URL.cachesDirectory
        .appending(path: Bundle.main.bundleIdentifier ?? "io.mason.journal")
        .appending(path: "photos")
    private var memory = NSCache<NSString, Box>()
    private var loading: [String: Task<CGImage?, Never>] = [:]

    private final class Box { let image: CGImage; init(_ image: CGImage) { self.image = image } }

    /// `key` is what it's kept under. A photo's id, or a link's own address.
    func image(_ key: String, at address: String) async -> CGImage? {
        if let held = memory.object(forKey: key as NSString) { return held.image }
        if let task = loading[key] { return await task.value }
        let file = folder.appending(path: SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined())
        let task = Task.detached(priority: .userInitiated) { () -> CGImage? in
            if let kept = Self.decode(try? Data(contentsOf: file)) { return kept }
            guard let url = URL(string: address) else { return nil }
            if url.isFileURL { return Launch.isDemo ? Self.decode(try? Data(contentsOf: url)) : nil }
            guard ["http", "https"].contains(url.scheme),
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = Self.decode(data)
            else { return nil }
            try? FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try? data.write(to: file, options: .atomic)
            return image
        }
        loading[key] = task
        let image = await task.value
        loading[key] = nil
        if let image { memory.setObject(Box(image), forKey: key as NSString) }
        return image
    }

    /// Signing out takes the pictures along.
    func forget() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }

    /// Decoded here, off the main thread, and no bigger than a big window needs.
    static func decode(_ data: Data?, longSide: Int = 2000) -> CGImage? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longSide,
        ] as CFDictionary)
    }
}
