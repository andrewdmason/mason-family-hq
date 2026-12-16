import AVFoundation
import Foundation
import Observation
import UIKit

/// Records the room whenever the timer runs. There's no switch and nothing on
/// screen; the timer never waits for it or stops because of it. What it hears
/// goes to the cloud through RecordingUploads.
@MainActor
@Observable
final class PracticeRecorder {
    static let shared = PracticeRecorder()

    enum Trouble { case microphoneOff, notRecording }

    /// Why there's no recording when there should be.
    private(set) var trouble: Trouble?

    @ObservationIgnored let capture: AudioCapture
    @ObservationIgnored private let uploads: RecordingUploads
    /// The run that should be recording. The microphone is brought into line
    /// with it one step at a time, so quick taps can't cross.
    @ObservationIgnored private var wanted: Take?
    @ObservationIgnored private var settling = false
    @ObservationIgnored private var unsettled = false
    /// Something else (a phone call) has the microphone.
    @ObservationIgnored private var interrupted = false

    init(capture: AudioCapture = AudioCapture()) {
        self.capture = capture
        uploads = RecordingUploads(capture: capture)
        watchAudio()
    }

    var uploadsStuck: Bool { uploads.stuck }

    /// A run started, or the app came back to one: record it if that isn't
    /// happening already.
    func follow(_ run: RunningTimer) {
        wanted = Take(run)
        interrupted = false
        settle()
    }

    /// The run was begun before it was tapped, while the last one recorded.
    func backdated(_ run: RunningTimer) {
        capture.backdate(run)
    }

    func stop() {
        guard wanted != nil else { return }
        wanted = nil
        settle()
    }

    /// Opening the app: send what's waiting, and see whether the microphone is
    /// allowed.
    func appOpened() {
        if AVAudioApplication.shared.recordPermission == .denied {
            trouble = .microphoneOff
        } else if trouble == .microphoneOff {
            trouble = nil
        }
        Task { await uploads.send() }
    }

    /// iOS woke the app to say background uploads have finished.
    func uploadsFinishedInBackground() async {
        await uploads.finishInBackground()
    }

    private func settle() {
        unsettled = true
        guard !settling else { return }
        settling = true
        // Stopped from the Lock Screen, the app would be put to sleep with the
        // file still open.
        var background = UIBackgroundTaskIdentifier.invalid
        let done: @MainActor @Sendable () -> Void = {
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        background = UIApplication.shared.beginBackgroundTask(withName: "Practice recording", expirationHandler: done)
        Task {
            while unsettled {
                unsettled = false
                await apply()
            }
            settling = false
            await uploads.send()
            done()
        }
    }

    private func apply() async {
        guard wanted != nil else {
            try? await capture.record(nil)
            if trouble == .notRecording { trouble = nil }
            return
        }
        if interrupted {
            await capture.close()
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            trouble = .microphoneOff
            return
        }
        // It may have been stopped while iOS was asking.
        guard let take = wanted else {
            unsettled = true
            return
        }
        do {
            try await capture.record(take)
            trouble = nil
        } catch {
            print("practice recording: \(error)")
            trouble = .notRecording
        }
    }

    private func watchAudio() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            MainActor.assumeIsolated {
                guard let self, self.wanted != nil else { return }
                self.interrupted = type == .began
                self.settle()
            }
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.wanted != nil else { return }
                self.settle()
            }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.wanted != nil else { return }
                Task {
                    await self.capture.usePhoneMicrophone()
                    // Carries on in a new file if the change stopped this one.
                    self.settle()
                }
            }
        }
    }
}
