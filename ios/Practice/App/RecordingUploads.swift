import Foundation
import MasonKit
import Observation
import Supabase

/// Sends finished recordings to the cloud: the file to storage, then its row to
/// practice_recordings, then the phone's copy is deleted. iOS does the sending
/// itself, so it carries on with the app closed. Whatever doesn't make it stays
/// on the phone and goes the next time the app opens or a run ends.
@MainActor
@Observable
final class RecordingUploads: NSObject {
    static let sessionID = "io.mason.practice.recordings"
    private static let bucket = "practice-recordings"
    /// How long a recording can wait before something must be wrong.
    nonisolated static let patience: TimeInterval = 24 * 60 * 60

    /// A recording has been waiting more than a day.
    private(set) var stuck = false

    private let capture: AudioCapture
    @ObservationIgnored private var sending = false
    @ObservationIgnored private var sendAgain = false
    @ObservationIgnored private var stuckCheck: Task<Void, Never>?
    /// Says when iOS has no more to tell about uploads that ended without the app.
    @ObservationIgnored private let backgroundEvents = AsyncStream<Void>.makeStream()

    @ObservationIgnored private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        configuration.sessionSendsLaunchEvents = true
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    init(capture: AudioCapture) {
        self.capture = capture
    }

    func send() async {
        guard !sending else {
            sendAgain = true
            return
        }
        sending = true
        defer { sending = false }
        // Launched in the background, the stored sign-in may not be read yet.
        for _ in 0..<50 where !Session.shared.checked {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let owner = Session.shared.userID else { return }
        repeat {
            sendAgain = false
            let underway = Set(await session.allTasks.compactMap(\.taskDescription))
            for recording in await capture.finished() {
                do {
                    if recording.uploaded {
                        try await register(recording.id, owner: owner)
                    } else if !underway.contains(recording.id.uuidString) {
                        try await upload(recording, owner: owner)
                    }
                } catch {
                    print("practice recording \(recording.id): \(error)")
                }
            }
        } while sendAgain
        checkStuck()
    }

    func finishInBackground() async {
        _ = session
        for await _ in backgroundEvents.stream { break }
        await send()
    }

    private static func path(_ id: UUID, owner: UUID) -> String {
        "\(owner.uuidString.lowercased())/\(id.uuidString.lowercased()).aac"
    }

    /// Hands the file to iOS. The address is signed, so it needs no sign-in
    /// later; one that waits past its two hours is refused, and signed again
    /// next time.
    private func upload(_ recording: Recording, owner: UUID) async throws {
        let signed = try await Session.shared.client.storage.from(Self.bucket)
            .createSignedUploadURL(path: Self.path(recording.id, owner: owner), options: .init(upsert: true))
        var request = URLRequest(url: signed.signedURL)
        request.httpMethod = "PUT"
        request.setValue("audio/aac", forHTTPHeaderField: "Content-Type")
        let task = session.uploadTask(with: request, fromFile: capture.audioURL(recording.id))
        task.taskDescription = recording.id.uuidString
        task.resume()
    }

    /// Writes the row for a file that's in storage, or its two rows if the
    /// timer was switched late, then lets go of the phone's copy.
    private func register(_ id: UUID, owner: UUID) async throws {
        // Its entry in the log goes first; the row points at it.
        await PracticeWrites.shared.flush()
        // As it is now: "Started earlier?" may have changed it meanwhile. And
        // while it still can, the recording waits.
        guard let recording = capture.saved(id),
              PracticeTimer.shared.running.map(recording.isFromBefore) != true else { return }
        let spans = recording.spans
        let waiting = PracticeWrites.shared.pending.contains {
            if case let .create(id, _, _, _, _) = $0 { spans.contains { $0.taskID == id } } else { false }
        }
        guard !waiting else { return }
        for span in spans {
            try await insert(span, date: recording.date, path: Self.path(id, owner: owner))
        }
        await capture.remove(id)
        if stuck { checkStuck() }
    }

    private func insert(_ span: Recording.Span, date: String, path: String) async throws {
        struct Row: Encodable {
            let id: UUID
            var task_id: UUID?
            var piece_id: UUID?
            let date: String
            let started_at: Date
            let offset_seconds: Double
            let duration_seconds: Double
            let edited: Bool
            let path: String
        }
        var row = Row(
            id: span.id, task_id: span.taskID, piece_id: span.pieceID, date: date,
            started_at: span.startedAt, offset_seconds: span.offsetSeconds,
            duration_seconds: span.durationSeconds, edited: span.edited, path: path
        )
        func insert() async throws {
            // Sent again after a lost reply, the row is already there: skip it.
            try await Session.shared.client.from("practice_recordings")
                .upsert(row, onConflict: "id", ignoreDuplicates: true).execute()
        }
        do {
            try await insert()
        } catch let error as PostgrestError where error.code == "23503" {
            // The entry, or the piece itself, has been deleted on the website.
            row.task_id = nil
            do {
                try await insert()
            } catch let error as PostgrestError where error.code == "23503" {
                row.piece_id = nil
                try await insert()
            }
        }
    }

    /// Looked at a little after sending, so opening the app for the first time
    /// in days doesn't complain about what's on its way.
    private func checkStuck() {
        stuckCheck?.cancel()
        stuckCheck = Task {
            if !stuck { try? await Task.sleep(for: .seconds(60)) }
            guard !Task.isCancelled else { return }
            stuck = Self.isStuck(await capture.finished(), at: .now)
        }
    }

    nonisolated static func isStuck(_ waiting: [Recording], at now: Date) -> Bool {
        waiting.contains { now.timeIntervalSince($0.endedAt) > patience }
    }
}

extension RecordingUploads: URLSessionDataDelegate {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let id = task.taskDescription.flatMap(UUID.init) else { return }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        guard error == nil, (200..<300).contains(status) else {
            print("practice recording \(id) not uploaded: \(status) \(error.map(String.init(describing:)) ?? "")")
            return
        }
        capture.markUploaded(id)
        Task { await send() }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in backgroundEvents.continuation.yield() }
    }
}
