#if os(macOS)
import AppKit
import Foundation
import Observation
import Security

/// Keeps a family Mac app current. `scripts/release-mac.sh <App>` publishes
/// each build (signed with the family Developer ID and notarized) to the
/// public app-builds bucket under `<slug>-mac/`; this notices a newer one, and
/// on a click downloads it, checks it's really ours, swaps it in for the
/// running copy and reopens. The Mac's counterpart of AppUpdate, which iOS
/// needs a different way for. Each app draws its own button for it.
@MainActor
@Observable
public final class MacUpdate {
    public enum Phase: Equatable {
        case none
        /// A newer build is published.
        case available(build: Int, download: URL)
        case installing
        case failed(String)

        public var isAvailable: Bool { if case .available = self { true } else { false } }
        var isFailed: Bool { if case .failed = self { true } else { false } }
    }

    public private(set) var phase: Phase = .none
    /// How the app goes once the new copy is in place, for it to reopen as
    /// that. An app that only hides on Quit (Calendar keeps its menubar item)
    /// gives its quit-for-real here.
    @ObservationIgnored public var quit: @MainActor () -> Void = { NSApp.terminate(nil) }

    /// The app's name as people see it, for the messages.
    private let name: String
    private let latest: URL
    private let installPage: URL
    /// The family developer account, which every published build is signed by.
    private static let team = "S4AV4J8F99"

    /// `slug`: the app's install page, family.mason.io/install/<slug>; its Mac
    /// builds are published under `<slug>-mac`.
    public init(name: String, slug: String) {
        self.name = name
        latest = URL(string: "\(Config.supabaseURL.absoluteString)/storage/v1/object/public/app-builds/\(slug)-mac/latest.json")!
        installPage = Config.website.appending(path: "install/\(slug)")
    }

    private static var ownBuild: Int? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap(Int.init)
    }

    public func check() async {
        // Built here in Xcode it's whatever was just built.
        #if !DEBUG
        guard phase == .none || phase.isFailed, let mine = Self.ownBuild else { return }
        struct Latest: Decodable { let build: String; let download: String }
        var request = URLRequest(url: latest)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let latest = try? JSONDecoder().decode(Latest.self, from: data),
              let theirs = Int(latest.build), theirs > mine,
              let download = URL(string: latest.download), download.scheme == "https"
        else { return }
        phase = .available(build: theirs, download: download)
        #endif
    }

    /// Downloads the new build and swaps it in. The app reopens as the new one.
    public func install() async {
        guard case .available(_, let download) = phase else { return }
        phase = .installing
        do {
            let (zip, response) = try await URLSession.shared.download(from: download)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.download }
            try await install(zip: zip)
        } catch {
            phase = .failed((error as? Problem).map(message) ?? "The update didn't work. Try again later.")
        }
    }

    enum Problem: Error {
        case download, unpack, notOurs, older, cantReplace
    }

    private func message(_ problem: Problem) -> String {
        switch problem {
        case .download: "The update couldn't be downloaded. Try again later."
        case .unpack, .notOurs, .older: "That update didn't look right, so it wasn't installed."
        case .cantReplace:
            "\(name) couldn't update itself here. Get the new one from \(installPage.host() ?? "")\(installPage.path())."
        }
    }

    /// Unpacks a downloaded build, checks it, and puts it where this copy is.
    public func install(zip: URL, checkingSignature: Bool = true) async throws {
        let work = URL.temporaryDirectory.appending(path: "mac-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        guard await Self.run("/usr/bin/ditto", "-x", "-k", zip.path, work.path) else { throw Problem.unpack }
        guard let fresh = try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == "app" }),
            let info = NSDictionary(contentsOf: fresh.appending(path: "Contents/Info.plist"))
        else { throw Problem.unpack }

        if checkingSignature {
            // Ours, untampered, and not a step back to an older build.
            guard info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier, Self.isOurs(fresh) else { throw Problem.notOurs }
            guard let theirs = (info["CFBundleVersion"] as? String).flatMap(Int.init), let mine = Self.ownBuild, theirs > mine
            else { throw Problem.older }
        }

        let current = Bundle.main.bundleURL
        let folder = current.deletingLastPathComponent()
        // Run from the Downloads folder the Mac keeps the app somewhere it can't
        // be replaced; the install page says to move it to Applications.
        guard !current.path.contains("/AppTranslocation/"), FileManager.default.isWritableFile(atPath: folder.path) else {
            NSWorkspace.shared.open(installPage)
            throw Problem.cantReplace
        }
        // Everyone with a login here is an admin: make the new copy one any of
        // them can replace next time, whoever ran this update.
        _ = await Self.run("/bin/chmod", "-R", "g+w", fresh.path)
        // The old copy steps aside under another name first, so there's never
        // a moment with no app there; it can only be renamed in place when
        // someone else installed it, and is cleared away when it can be.
        let aside = folder.appending(path: ".\(current.deletingPathExtension().lastPathComponent)-old-\(UUID().uuidString.prefix(8)).app")
        do {
            try FileManager.default.moveItem(at: current, to: aside)
        } catch {
            throw Problem.cantReplace
        }
        do {
            try FileManager.default.moveItem(at: fresh, to: current)
        } catch {
            try? FileManager.default.moveItem(at: aside, to: current)
            throw Problem.cantReplace
        }
        try? FileManager.default.removeItem(at: aside)

        // Open the new copy once this one has gone.
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        reopen.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", current.path]
        try? reopen.run()
        quit()
    }

    /// Old copies an earlier update had to leave behind (they belonged to
    /// another login): cleared by whoever can, at launch.
    public static func clearOldCopies() {
        let current = Bundle.main.bundleURL
        let prefix = ".\(current.deletingPathExtension().lastPathComponent)-old-"
        let folder = current.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(prefix) && name.hasSuffix(".app") {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    /// Signed by the family Developer ID, with nothing changed since.
    private static func isOurs(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        // Apple's own wording for "a Developer ID app from this team".
        let wanted = """
            anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists \
            and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "\(team)"
            """
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(wanted as CFString, [], &requirement) == errSecSuccess else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private static func run(_ tool: String, _ arguments: String...) async -> Bool {
        await withCheckedContinuation { done in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.terminationHandler = { done.resume(returning: $0.terminationStatus == 0) }
            do { try process.run() } catch { done.resume(returning: false) }
        }
    }
}
#endif
