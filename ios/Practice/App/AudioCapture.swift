import AVFoundation
import Foundation

/// What's being recorded: one run of the timer.
struct Take: Equatable, Sendable {
    var taskID: UUID
    var pieceID: UUID
    /// The practice day it's logged on.
    var date: String
    /// When its timer began. With the task, says which run this is.
    var runStartedAt: Date

    init(_ run: RunningTimer) {
        taskID = run.taskID
        pieceID = run.pieceID
        date = run.date
        runStartedAt = run.beganAt
    }
}

/// One audio file on the phone, described by a JSON file beside it until both
/// are in the cloud and deleted here.
struct Recording: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var taskID: UUID
    var pieceID: UUID
    var date: String
    var startedAt: Date
    /// Nil while it's being recorded, and left that way if the app is killed.
    var durationSeconds: Double?
    /// The file is in storage; its row is still to be written.
    var uploaded = false
    /// Set when the timer was switched late: from here on it's another piece.
    var moved: Moved?

    struct Moved: Codable, Equatable, Sendable {
        /// For the row of the part that moved, when the file is split in two.
        var id = UUID()
        var taskID: UUID
        var pieceID: UUID
        /// Roughly: it's picked by hand, in minutes.
        var from: Date
    }

    /// A stretch of the file that's one piece: a row in practice_recordings.
    struct Span: Equatable {
        var id: UUID
        var taskID: UUID
        var pieceID: UUID
        var startedAt: Date
        var offsetSeconds: Double
        var durationSeconds: Double
        /// The piece was corrected by hand, so where it meets the other piece
        /// is only a guess.
        var edited: Bool
    }

    var endedAt: Date { startedAt.addingTimeInterval(durationSeconds ?? 0) }

    /// What's in the file: one piece, or two either side of a late switch.
    var spans: [Span] {
        let length = durationSeconds ?? 0
        let whole = Span(
            id: id, taskID: taskID, pieceID: pieceID, startedAt: startedAt,
            offsetSeconds: 0, durationSeconds: length, edited: false
        )
        guard let moved, moved.from < endedAt else { return [whole] }
        let cut = moved.from.timeIntervalSince(startedAt)
        var before = whole
        before.edited = true
        var after = before
        after.taskID = moved.taskID
        after.pieceID = moved.pieceID
        // All of it, give or take the moment the microphone takes to start.
        if cut < 1 { return [after] }
        before.durationSeconds = cut
        after.id = moved.id
        after.startedAt = moved.from
        after.offsetSeconds = cut
        after.durationSeconds = length - cut
        return [before, after]
    }

    /// Whether it was made during the run that `run` was switched from.
    func isFromBefore(_ run: RunningTimer) -> Bool {
        guard let previous = run.previous else { return false }
        return taskID == previous.taskID && startedAt >= previous.beganAt && startedAt < run.beganAt
    }
}

/// The microphone and the files it fills, off the main thread (starting the
/// audio session can take a good part of a second).
///
/// The files are AAC in ADTS, a plain run of self-describing frames, not M4A:
/// an M4A is unreadable until it's closed, so an app killed an hour in would
/// lose the hour.
actor AudioCapture {
    enum Failure: Error { case wouldNotStart }

    static let bitRate = 128_000

    nonisolated let folder: URL
    /// A note can be changed from the main thread, by an upload finishing and
    /// by the microphone stopping, each adding its own part.
    private nonisolated let notes = NSLock()
    private var recorder: AVAudioRecorder?
    private var current: (take: Take, recording: Recording)?

    init(folder: URL = .applicationSupportDirectory.appending(path: "Recordings")) {
        self.folder = folder
    }

    nonisolated func audioURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString.lowercased()).aac") }
    private nonisolated func noteURL(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString.lowercased()).json") }

    // MARK: Recording

    /// Records this take, or nothing for nil. Already recording it: no change.
    func record(_ take: Take?) throws {
        if let take, let current, current.take == take, recorder?.isRecording == true { return }
        close()
        guard let take else {
            // Gives the microphone back, and lets the app sleep.
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        try open(take)
    }

    /// Ends the file being recorded, as when a phone call takes the microphone.
    func close() {
        guard let recorder, let id = current?.recording.id else { return }
        // currentTime reads zero on a recorder that something else stopped.
        let seconds = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        current = nil
        let length = seconds > 0 ? seconds : length(of: id)
        update(id) { $0.durationSeconds = length }
    }

    private func open(_ take: Take) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Waiting for the cloud, not worth a place in the phone's backup.
        var folder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)

        let session = AVAudioSession.sharedInstance()
        // A metronome or a backing track plays on, through the speaker or
        // whatever headphones are connected. Bluetooth for listening only
        // (A2DP): without .allowBluetoothHFP a headset's microphone is never
        // an input, and its sound isn't cut to phone-call quality.
        // .measurement leaves the loud and the soft as they were played.
        try session.setCategory(
            .playAndRecord, mode: .measurement,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP, .allowAirPlay]
        )
        // Or starting and stopping a timer would lose its tap.
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)
        usePhoneMicrophone()

        var recording = Recording(taskID: take.taskID, pieceID: take.pieceID, date: take.date, startedAt: .now)
        let recorder = try AVAudioRecorder(url: audioURL(recording.id), settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: Self.bitRate,
        ])
        guard recorder.record() else {
            try? FileManager.default.removeItem(at: audioURL(recording.id))
            throw Failure.wouldNotStart
        }
        recording.startedAt = .now
        save(recording)
        self.recorder = recorder
        current = (take, recording)
    }

    /// The iPhone's own microphone, whatever is plugged in or connected: a
    /// wired or USB headset would otherwise take over. Asked again each time
    /// something is.
    func usePhoneMicrophone() {
        let session = AVAudioSession.sharedInstance()
        guard let phone = session.availableInputs?.first(where: { $0.portType == .builtInMic }),
              session.preferredInput?.uid != phone.uid || session.currentRoute.inputs.first?.portType != .builtInMic
        else { return }
        try? session.setPreferredInput(phone)
    }

    // MARK: Files

    /// Every recording that's over, oldest first. One cut short by the app
    /// being killed is ended where its sound does.
    func finished() -> [Recording] {
        saved()
            .filter { $0.id != current?.recording.id }
            .compactMap { recording in
                var recording = recording
                if recording.durationSeconds == nil {
                    let length = length(of: recording.id)
                    recording = update(recording.id) { $0.durationSeconds = length } ?? recording
                }
                // Nothing was heard, not even silence: nothing to keep.
                if recording.durationSeconds == 0, !recording.uploaded {
                    remove(recording.id)
                    return nil
                }
                return recording
            }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// Every recording on the phone, the one being made included.
    private nonisolated func saved() -> [Recording] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Recording.self, from: Data(contentsOf: $0)) }
    }

    nonisolated func saved(_ id: UUID) -> Recording? {
        (try? Data(contentsOf: noteURL(id))).flatMap { try? JSONDecoder().decode(Recording.self, from: $0) }
    }

    /// Not through the actor, so it's noted before the next look at what's
    /// waiting.
    nonisolated func markUploaded(_ id: UUID) {
        update(id) { $0.uploaded = true }
    }

    /// The run was really begun at its startedAt, before it was tapped: what
    /// the run before it recorded from then on is this one's. Not through the
    /// actor either: it's done before the timer can be stopped and its
    /// recordings let go.
    nonisolated func backdate(_ run: RunningTimer) {
        for recording in saved() where recording.isFromBefore(run) {
            update(recording.id) {
                $0.moved = run.movedSeconds == 0 ? nil : .init(taskID: run.taskID, pieceID: run.pieceID, from: run.startedAt)
            }
        }
    }

    @discardableResult
    private nonisolated func update(_ id: UUID, _ change: (inout Recording) -> Void) -> Recording? {
        notes.withLock {
            guard var recording = saved(id) else { return nil }
            change(&recording)
            save(recording)
            return recording
        }
    }

    func remove(_ id: UUID) {
        // The note last, so a file is never left with nothing pointing at it.
        try? FileManager.default.removeItem(at: audioURL(id))
        try? FileManager.default.removeItem(at: noteURL(id))
    }

    nonisolated func save(_ recording: Recording) {
        guard let data = try? JSONEncoder().encode(recording) else { return }
        try? data.write(to: noteURL(recording.id), options: .atomic)
    }

    /// Seconds of sound in a file. One that can't be read is judged by its
    /// size, so it's still kept.
    private func length(of id: UUID) -> Double {
        let url = audioURL(id)
        if let file = try? AVAudioFile(forReading: url), file.length > 0 {
            return Double(file.length) / file.processingFormat.sampleRate
        }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return Double(bytes * 8) / Double(Self.bitRate)
    }
}
