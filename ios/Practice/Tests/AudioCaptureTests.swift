import AVFoundation
import Foundation
import Testing
@testable import Practice

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func recording(at date: Date = start, seconds: Double?) -> Recording {
    Recording(taskID: UUID(), pieceID: UUID(), date: "2026-12-16", startedAt: date, durationSeconds: seconds)
}

private func freshCapture() throws -> AudioCapture {
    let folder = URL.temporaryDirectory.appending(path: "recordings-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return AudioCapture(folder: folder)
}

/// A tone in the format the recorder writes.
private func writeTone(to url: URL, seconds: Double) throws {
    let file = try AVAudioFile(forWriting: url, settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: AudioCapture.bitRate,
    ])
    let frames = AVAudioFrameCount(seconds * 48_000)
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames)!
    buffer.frameLength = frames
    for i in 0..<Int(frames) { buffer.floatChannelData![0][i] = 0.3 * sin(Float(i) * 2 * .pi * 440 / 48_000) }
    try file.write(from: buffer)
}

@Suite struct AudioCaptureTests {
    @Test func aRecordingCutOffByTheAppBeingKilledIsKept() async throws {
        let capture = try freshCapture()
        let cut = recording(seconds: nil)
        let url = capture.audioURL(cut.id)
        try writeTone(to: url, seconds: 10)
        // Killed mid-write: the file just ends, partway through a frame.
        let whole = try Data(contentsOf: url)
        try whole.prefix(whole.count * 3 / 5 + 7).write(to: url)
        capture.save(cut)

        let found = await capture.finished()
        #expect(found.map(\.id) == [cut.id])
        let seconds = try #require(found.first?.durationSeconds)
        #expect(abs(seconds - 6) < 0.5)
    }

    @Test func aRecordingWithNoSoundInItIsDropped() async throws {
        let capture = try freshCapture()
        let empty = recording(seconds: nil)
        try Data().write(to: capture.audioURL(empty.id))
        capture.save(empty)
        #expect(await capture.finished().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: capture.audioURL(empty.id).path))
    }

    @Test func recordingsWaitOldestFirstUntilTheyAreRemoved() async throws {
        let capture = try freshCapture()
        let later = recording(at: start.addingTimeInterval(600), seconds: 60)
        let first = recording(seconds: 60)
        capture.save(later)
        capture.save(first)
        #expect(await capture.finished().map(\.id) == [first.id, later.id])
        capture.markUploaded(first.id)
        #expect(await capture.finished().map(\.uploaded) == [true, false])
        await capture.remove(first.id)
        #expect(await capture.finished().map(\.id) == [later.id])
    }

    @Test func uploadsAreStuckAfterADay() {
        let waiting = [recording(seconds: 600)]
        let ended = start.addingTimeInterval(600)
        #expect(!RecordingUploads.isStuck(waiting, at: ended.addingTimeInterval(23 * 3600)))
        #expect(RecordingUploads.isStuck(waiting, at: ended.addingTimeInterval(25 * 3600)))
        #expect(!RecordingUploads.isStuck([], at: ended))
    }

    // MARK: Switched late

    /// Twenty minutes of one piece, then a run switched to at the end of it
    /// and begun `movedSeconds` earlier.
    private func lateSwitch(_ recording: Recording, movedSeconds: Double) -> RunningTimer {
        let tapped = start.addingTimeInterval(1200)
        return RunningTimer(
            taskID: UUID(), pieceID: UUID(), pieceName: "Ballade", date: "2026-12-16",
            startedAt: tapped.addingTimeInterval(-movedSeconds), lastInteraction: tapped,
            remainingAtStart: 0, goalSeconds: 0, todayBeforeSeconds: 0, tappedAt: tapped,
            previous: PreviousRun(taskID: recording.taskID, pieceName: "Nocturne", beganAt: start, seconds: 1200)
        )
    }

    @Test func aLateSwitchSplitsTheRecordingInTwo() async throws {
        let capture = try freshCapture()
        // The microphone starts a moment after the timer.
        let late = recording(at: start.addingTimeInterval(0.25), seconds: 1199.75)
        capture.save(late)
        let run = lateSwitch(late, movedSeconds: 600)
        capture.backdate(run)
        capture.markUploaded(late.id)

        let saved = try #require(capture.saved(late.id))
        #expect(saved.uploaded)
        let spans = saved.spans
        #expect(spans.map(\.pieceID) == [late.pieceID, run.pieceID])
        #expect(spans.map(\.taskID) == [late.taskID, run.taskID])
        #expect(spans.map(\.edited) == [true, true])
        #expect(spans.map(\.offsetSeconds) == [0, 599.75])
        #expect(spans.map(\.durationSeconds) == [599.75, 600])
        #expect(spans[1].startedAt == run.startedAt)
        #expect(spans[0].id == late.id && spans[1].id != late.id)
        // The same rows if they're sent again.
        #expect(capture.saved(late.id)?.spans == spans)
    }

    @Test func allOfARunTakenIsOneRowForTheNewPiece() throws {
        let capture = try freshCapture()
        let late = recording(at: start.addingTimeInterval(0.25), seconds: 1199.75)
        capture.save(late)
        let run = lateSwitch(late, movedSeconds: 1200)
        capture.backdate(run)
        let spans = try #require(capture.saved(late.id)).spans
        #expect(spans.map(\.pieceID) == [run.pieceID])
        #expect(spans.first?.id == late.id)
        #expect(spans.first?.edited == true)
        #expect(spans.first?.durationSeconds == 1199.75)
    }

    @Test func puttingItBackLeavesTheRecordingAsItWas() throws {
        let capture = try freshCapture()
        let late = recording(seconds: 1200)
        capture.save(late)
        capture.backdate(lateSwitch(late, movedSeconds: 600))
        capture.backdate(lateSwitch(late, movedSeconds: 0))
        #expect(capture.saved(late.id) == late)
        #expect(late.spans.map(\.edited) == [false])
    }

    @Test func onlyTheLastRunsRecordingsAreTouched() throws {
        let capture = try freshCapture()
        // Split by a phone call: one part before the change, one after.
        let first = recording(seconds: 300)
        var second = recording(at: start.addingTimeInterval(700), seconds: 500)
        second.taskID = first.taskID
        var morning = recording(at: start.addingTimeInterval(-7200), seconds: 600)
        morning.taskID = first.taskID
        let other = recording(at: start.addingTimeInterval(100), seconds: 100)
        for r in [first, second, morning, other] { capture.save(r) }
        let run = lateSwitch(first, movedSeconds: 600)
        capture.backdate(run)
        #expect(capture.saved(first.id)?.spans.map(\.edited) == [false])
        #expect(capture.saved(second.id)?.spans.map(\.pieceID) == [run.pieceID])
        #expect(capture.saved(morning.id) == morning)
        #expect(capture.saved(other.id) == other)
    }

    /// The phone has recordings waiting from before there was anything to move.
    @Test func aRecordingSavedByTheLastVersionStillReads() throws {
        let saved = """
        {"id":"\(UUID())","taskID":"\(UUID())","pieceID":"\(UUID())","date":"2026-12-16","startedAt":800000000,\
        "durationSeconds":60,"uploaded":false}
        """
        let found = try JSONDecoder().decode(Recording.self, from: Data(saved.utf8))
        #expect(found.spans.map(\.durationSeconds) == [60])
    }
}
