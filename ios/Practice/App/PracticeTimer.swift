import ActivityKit
import Foundation
import Observation

/// A timer that's running, kept on disk so closing or killing the app doesn't
/// lose it: everything is worked out from when it started.
struct RunningTimer: Codable, Equatable {
    /// A forgotten timer stops itself this long after the last interaction.
    static let autoEndAfter: TimeInterval = 60 * 60

    var taskID: UUID
    var pieceID: UUID
    var pieceName: String
    /// The practice day it's logged on.
    var date: String
    var startedAt: Date
    var lastInteraction: Date
    /// The task's timer_remaining_seconds when this run began. Elapsed time
    /// comes off it, past zero into overtime, as on the website.
    var remainingAtStart: Int
    var goalSeconds: Int
    /// Today's practice before this run, for the Live Activity's total.
    var todayBeforeSeconds: Int
    /// When it was tapped, once startedAt has been moved to before that.
    var tappedAt: Date?
    /// The run this one was switched from, whose last minutes may really have
    /// been this one's.
    var previous: PreviousRun?

    /// When the timer, and so its recording, really began.
    var beganAt: Date { tappedAt ?? startedAt }
    /// Seconds taken over from the previous run.
    var movedSeconds: Int { Int(beganAt.timeIntervalSince(startedAt).rounded()) }

    var endsBy: Date { lastInteraction.addingTimeInterval(Self.autoEndAfter) }

    /// Seconds this run has counted, stopping at the auto-end.
    func elapsed(at now: Date) -> Int {
        max(0, Int(min(now, endsBy).timeIntervalSince(startedAt)))
    }

    func isOver(at now: Date) -> Bool { now >= endsBy }

    /// What timer_remaining_seconds becomes when it stops.
    func remaining(at now: Date) -> Int { remainingAtStart - elapsed(at: now) }

    /// The task's whole practice so far, this run included.
    func taskElapsed(at now: Date) -> Int { max(0, goalSeconds - remaining(at: now)) }

    /// The run, the way the home screen widget counts it.
    var widgetRun: PracticeToday.Run { .init(startedAt: startedAt, endsBy: endsBy) }
}

/// The run before this one, while "Started earlier?" can still take time from it.
struct PreviousRun: Codable, Equatable {
    var taskID: UUID
    var pieceName: String
    /// When its timer began.
    var beganAt: Date
    /// What it counted between then and the switch.
    var seconds: Int
}

/// A run that just ended, for the screen to update its copy of the day.
struct StoppedRun {
    let run: RunningTimer
    var taskID: UUID { run.taskID }
    let remainingSeconds: Int
    let endedAt: Date
}

extension Notification.Name {
    static let practiceRunStopped = Notification.Name("practiceRunStopped")
}

/// The one practice timer: start, stop, the hour-without-touching cutoff, the
/// Live Activity that shows it on the Lock Screen, and the recording that runs
/// along with it.
@MainActor
@Observable
final class PracticeTimer {
    static let shared = PracticeTimer(recorder: .shared)

    enum StopReason { case tap, switched, liveActivity, autoEnded }

    private(set) var running: RunningTimer?
    private static let key = "practice.runningTimer"
    private let writes: PracticeWrites
    /// Nil for the demo and the tests, which never listen.
    private let recorder: PracticeRecorder?
    @ObservationIgnored private var cutoff: Task<Void, Never>?
    private let defaults: UserDefaults
    private let now: () -> Date

    init(
        writes: PracticeWrites = .shared, defaults: UserDefaults = .standard,
        recorder: PracticeRecorder? = nil, now: @escaping () -> Date = { .now }
    ) {
        self.writes = writes
        self.recorder = recorder
        self.defaults = defaults
        self.now = now
        if let data = defaults.data(forKey: Self.key) {
            running = try? JSONDecoder().decode(RunningTimer.self, from: data)
        }
    }

    /// `stopped` is the run this one takes over from, if the caller has already
    /// stopped it.
    func start(task: PracticeTask, piece: Piece, date: String, todayBeforeSeconds: Int, after stopped: StoppedRun? = nil) {
        let stopped = stop(reason: .switched) ?? stopped
        let at = now()
        var previous: PreviousRun?
        // Not a run from another day, or one that had already ended by itself.
        if let stopped, stopped.run.date == date, stopped.taskID != task.id, at.timeIntervalSince(stopped.endedAt) < 5 {
            let last = stopped.run
            previous = PreviousRun(
                taskID: last.taskID, pieceName: last.pieceName, beganAt: last.beganAt,
                seconds: max(0, Int(stopped.endedAt.timeIntervalSince(last.beganAt)))
            )
        }
        let timer = RunningTimer(
            taskID: task.id, pieceID: piece.id, pieceName: piece.name, date: date,
            startedAt: at, lastInteraction: at,
            remainingAtStart: task.timerRemainingSeconds, goalSeconds: task.timerSeconds,
            todayBeforeSeconds: todayBeforeSeconds, previous: previous
        )
        running = timer
        save()
        writes.enqueue(.start(taskID: task.id, at: at))
        recorder?.follow(timer)
        LiveActivity.start(timer)
        publish(timer)
    }

    /// "Started earlier?": the playing moved on to this piece `seconds` before
    /// it was tapped. Its run begins then, and so does its share of the last
    /// run's recording. Counted from the tap each time, so it can be changed,
    /// or put back with 0. Returns the seconds this takes from the last run,
    /// negative for giving some back; taking them off its entry is the caller's.
    @discardableResult
    func backdate(by seconds: Int) -> Int {
        guard var timer = running, let previous = timer.previous, !timer.isOver(at: now()) else { return 0 }
        let moved = min(max(0, seconds), previous.seconds)
        let delta = moved - timer.movedSeconds
        guard delta != 0 else { return 0 }
        let began = timer.beganAt
        timer.tappedAt = began
        timer.startedAt = began.addingTimeInterval(-Double(moved))
        timer.todayBeforeSeconds -= delta
        timer.lastInteraction = now()
        running = timer
        save()
        writes.enqueue(.start(taskID: timer.taskID, at: timer.startedAt))
        recorder?.backdated(timer)
        LiveActivity.update(timer)
        publish(timer)
        return delta
    }

    /// The last run's time has been set by hand: that stands.
    func keepPrevious(taskID: UUID) {
        guard running?.previous?.taskID == taskID else { return }
        running?.previous = nil
        save()
    }

    /// The running entry's duration changed: move its goal and remaining by
    /// the same amount, so the time already counted stays counted.
    func changeGoal(taskID: UUID, by delta: Int) {
        guard var timer = running, timer.taskID == taskID, delta != 0 else { return }
        timer.goalSeconds += delta
        timer.remainingAtStart += delta
        running = timer
        save()
    }

    @discardableResult
    func stop(reason: StopReason) -> StoppedRun? {
        guard let timer = running else { return nil }
        let at = now()
        // A forgotten timer is logged as stopping at its cutoff, not now.
        let run = StoppedRun(run: timer, remainingSeconds: timer.remaining(at: at), endedAt: min(at, timer.endsBy))
        running = nil
        save()
        recorder?.stop()
        writes.enqueue(.stop(taskID: run.taskID, remainingSeconds: run.remainingSeconds, endedAt: run.endedAt))
        LiveActivity.end()
        // Here and not in the store: the Live Activity's Stop button can run
        // this with no screen open.
        PracticeToday(
            date: timer.date, loggedSeconds: timer.todayBeforeSeconds + timer.elapsed(at: at),
            goalSeconds: PracticeToday.savedGoal(for: timer.date)
        ).publish()
        NotificationCenter.default.post(name: .practiceRunStopped, object: nil, userInfo: ["run": run])
        return run
    }

    /// Opening the app or tapping in it counts as being there: the cutoff
    /// moves to an hour from now. A timer already past its cutoff stops.
    func touch() {
        guard var timer = running else { return }
        if timer.isOver(at: now()) {
            stop(reason: .autoEnded)
            return
        }
        timer.lastInteraction = now()
        running = timer
        save()
        // Picks the recording up again if the app was closed under it.
        recorder?.follow(timer)
        LiveActivity.update(timer)
        publish(timer)
    }

    private func publish(_ timer: RunningTimer) {
        PracticeToday(
            date: timer.date, loggedSeconds: timer.todayBeforeSeconds, run: timer.widgetRun,
            goalSeconds: PracticeToday.savedGoal(for: timer.date)
        ).publish()
    }

    /// Stops a timer that has run an hour since anyone touched it. Called on
    /// launch, on return to the app, every second while it's open, and at the
    /// cutoff itself: recording keeps the app running behind the Lock Screen.
    func enforceCutoff() {
        if let timer = running, timer.isOver(at: now()) { stop(reason: .autoEnded) }
    }

    /// Puts the Live Activity back in step with the timer after a relaunch.
    func restoreLiveActivity() {
        if let running { LiveActivity.update(running) } else { LiveActivity.end() }
    }

    private func scheduleCutoff() {
        cutoff?.cancel()
        guard let running else { return }
        let wait = max(0, running.endsBy.timeIntervalSince(now())) + 0.5
        cutoff = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { self?.enforceCutoff() }
        }
    }

    private func save() {
        scheduleCutoff()
        if let running, let data = try? JSONEncoder().encode(running) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }
}

/// The Lock Screen / Dynamic Island side. There's only ever one.
@MainActor
enum LiveActivity {
    private static func content(_ timer: RunningTimer) -> ActivityContent<PracticeActivityAttributes.ContentState> {
        ActivityContent(
            state: .init(pieceName: timer.pieceName, startedAt: timer.startedAt, endsBy: timer.endsBy, todayBeforeSeconds: timer.todayBeforeSeconds),
            // Past the cutoff the Lock Screen says the timer stopped.
            staleDate: timer.endsBy
        )
    }

    static func start(_ timer: RunningTimer) {
        end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: PracticeActivityAttributes(taskID: timer.taskID), content: content(timer))
    }

    static func update(_ timer: RunningTimer) {
        let activities = Activity<PracticeActivityAttributes>.activities
        guard let activity = activities.first(where: { $0.attributes.taskID == timer.taskID }) else {
            start(timer)
            return
        }
        Task { await activity.update(content(timer)) }
    }

    static func end() {
        for activity in Activity<PracticeActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
