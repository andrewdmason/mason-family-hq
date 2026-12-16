import AVFoundation
import Foundation

/// What's being recorded: one run of the timer.
struct Take: Equatable, Sendable {
    var taskID: UUID
    var pieceID: UUID
    /// The practice day it's logged on.
    var date: String
    /// When the run started. With the task, says which run this is.
    var runStartedAt: Date

    init(_ run: RunningTimer) {
        taskID = run.taskID
        pieceID = run.pieceID
        date = run.date
        runStartedAt = run.startedAt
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

    var endedAt: Date { startedAt.addingTimeInterval(durationSeconds ?? 0) }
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
        guard let recorder, var recording = current?.recording else { return }
        // currentTime reads zero on a recorder that something else stopped.
        let seconds = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        current = nil
        recording.durationSeconds = seconds > 0 ? seconds : length(of: recording.id)
        save(recording)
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
        let notes = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return notes.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Recording.self, from: Data(contentsOf: $0)) }
            .filter { $0.id != current?.recording.id }
            .compactMap { recording in
                var recording = recording
                if recording.durationSeconds == nil {
                    recording.durationSeconds = length(of: recording.id)
                    save(recording)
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

    /// Not through the actor, so it's noted before the next look at what's
    /// waiting. Nothing else writes to a finished recording's note.
    nonisolated func markUploaded(_ id: UUID) {
        guard let data = try? Data(contentsOf: noteURL(id)),
              var recording = try? JSONDecoder().decode(Recording.self, from: data) else { return }
        recording.uploaded = true
        save(recording)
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
