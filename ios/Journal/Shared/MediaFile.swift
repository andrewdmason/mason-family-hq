import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Getting a picked or dropped file ready to upload, the way the website does
/// (src/lib/journal/photo-upload.ts).
enum MediaFile {
    static let types: [UTType] = [.jpeg, .png, .webP, .gif, .heic, .heif, .mpeg4Movie, .quickTimeMovie]
    private static let limit = 200 * 1024 * 1024

    static func canTake(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return types.contains { type.conforms(to: $0) }
    }

    /// The file as it will be uploaded, and the day it was taken when it says.
    static func read(_ url: URL) async throws -> (media: Media, takenOn: String?) {
        guard canTake(url), let type = UTType(filenameExtension: url.pathExtension) else {
            throw JournalProblem.refused("“\(url.lastPathComponent)” isn't a photo or video the journal can keep.")
        }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= limit else {
            throw JournalProblem.refused("“\(url.lastPathComponent)” is too big. The most is 200 MB.")
        }
        let isVideo = type.conforms(to: .movie)
        let picture = isVideo ? await firstFrame(url) : PhotoStore.decode(try? Data(contentsOf: url))
        guard let picture, let display = jpeg(picture) else {
            throw JournalProblem.refused("“\(url.lastPathComponent)” couldn't be opened.")
        }
        let media = Media(
            file: url, fileExtension: url.pathExtension.lowercased(),
            contentType: type.preferredMIMEType ?? (isVideo ? "video/mp4" : "image/jpeg"),
            isVideo: isVideo, display: display)
        return (media, isVideo ? await filmedOn(url) : takenOn(url))
    }

    private static func firstFrame(_ url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 2000, height: 2000)
        return try? await generator.image(at: .zero).image
    }

    private static func filmedOn(_ url: URL) async -> String? {
        guard let item = try? await AVURLAsset(url: url).load(.creationDate),
              let date = try? await item.load(.dateValue)
        else { return nil }
        return JournalText.isoDay(date)
    }

    private static func takenOn(_ url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let taken = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else { return nil }
        return day(fromExif: taken)
    }

    /// "2026:12:20 09:14:02" as "2026-12-20".
    static func day(fromExif taken: String) -> String? {
        guard let match = taken.firstMatch(of: /^(\d{4}):(\d{2}):(\d{2})/), match.1 != "0000" else { return nil }
        return "\(match.1)-\(match.2)-\(match.3)"
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(to) ? data as Data : nil
    }
}
