import Foundation
import MasonKit
import Observation
import Supabase

/// What one piece's card shows.
struct PieceState: Equatable {
    var running: Bool
    /// Practice today, including the live seconds of a running timer.
    var elapsedSeconds: Int
    var goalSeconds: Int
    var playedToday: Bool
    var lastPracticed: String?
}

/// Today's quick log: the active pieces, what's already in today's log, and
/// what a tap does to it.
@MainActor
@Observable
final class PracticeStore {
    /// The active pieces on show, after each work's "Track by movement" switch.
    private(set) var pieces: [Piece] = []
    /// Every active piece, the hidden side of a switched work included.
    private(set) var allPieces: [Piece] = []
    private(set) var works: [UUID: Work] = [:]
    var worksByID: [UUID: String] { works.mapValues(\.name) }
    private(set) var tasks: [PracticeTask] = []
    /// Last day real practice went into each piece, as of today.
    private(set) var lastPracticed: [UUID: String] = [:]
    private(set) var today = PracticeDay.today()
    private(set) var loaded = false
    private(set) var loadError: String?
    /// Canned pieces with no sign-in or network: `--demo`, for the simulator.
    private(set) var isDemo = false

    let timer: PracticeTimer
    private let writes: PracticeWrites
    private let defaults: UserDefaults
    private var db: SupabaseClient { Session.shared.client }

    init(timer: PracticeTimer = .shared, writes: PracticeWrites = .shared, defaults: UserDefaults = .standard) {
        self.timer = timer
        self.writes = writes
        self.defaults = defaults
        restore()
        NotificationCenter.default.addObserver(forName: .practiceRunStopped, object: nil, queue: .main) { [weak self] note in
            guard let run = note.userInfo?["run"] as? StoppedRun else { return }
            MainActor.assumeIsolated { self?.record(run) }
        }
    }

    var cards: (current: [QuickCard], maintenance: [QuickCard]) {
        QuickLog.cards(activePieces: pieces, worksByID: worksByID)
    }

    /// The rotation's next piece gets a quiet highlight, as on the website.
    var dueMaintenanceID: UUID? {
        QuickLog.dueMaintenance(
            pieces: pieces, lastPracticed: lastPracticed,
            excluded: Set(tasks.compactMap(\.pieceID)), asOf: today
        )?.id
    }

    // MARK: Loading

    func load() async {
        today = PracticeDay.today()
        if isDemo {
            loadDemo()
            return
        }
        await writes.flush()
        // Archive days that have ended first, as the website does on load.
        let db = self.db
        let today = self.today
        _ = try? await db.rpc("practice_rollover", params: ["cutoff": PracticeDay.rolloverCutoff()]).execute()
        do {
            struct LastPracticed: Decodable { let piece_id: UUID; let last_practiced: String }
            async let piecesQuery: [Piece] = db.from("pieces")
                // Everything, so the build reads either side of migration 00206.
                .select("*")
                .eq("status", value: "active")
                .order("name")
                .execute().value
            async let worksQuery: [Work] = db.from("works").select("*").execute().value
            async let tasksQuery: [PracticeTask] = db.from("practice_tasks")
                .select("id, piece_id, text, timer_seconds, timer_remaining_seconds, completed, started_at, ended_at, created_at, session_number, repeat_interval_days")
                .eq("date", value: today)
                .order("session_number")
                .order("sort_order")
                .execute().value
            async let lastQuery: [LastPracticed] = db.rpc("piece_last_practiced", params: ["as_of_dates": [today]])
                .execute().value
            let (p, w, t, l) = try await (piecesQuery, worksQuery, tasksQuery, lastQuery)
            allPieces = p
            works = Dictionary(w.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let whole = Set(w.filter { !$0.trackByMovement }.map(\.id))
            pieces = QuickLog.visiblePieces(p, wholeWorkIDs: whole)
            tasks = writes.apply(to: t, date: today)
            lastPracticed = Dictionary(l.map { ($0.piece_id, $0.last_practiced) }, uniquingKeysWith: { a, _ in a })
            loadError = nil
            publishToday()
            save()
        } catch {
            loadError = "Couldn't load today's practice. Pull to try again."
        }
        loaded = true
    }

    // MARK: Last seen

    /// What the screen showed last, kept on the phone so the app opens on it
    /// while the log loads behind.
    private struct Snapshot: Codable {
        var day: String
        var pieces: [Piece]
        var allPieces: [Piece]
        var works: [UUID: Work]
        var tasks: [PracticeTask]
        var lastPracticed: [UUID: String]
    }

    private static let snapshotKey = "practice.lastSeen"

    private func restore() {
        guard let data = defaults.data(forKey: Self.snapshotKey),
              let saved = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return }
        pieces = saved.pieces
        allPieces = saved.allPieces
        works = saved.works
        lastPracticed = saved.lastPracticed
        // Yesterday's entries aren't today's.
        tasks = writes.apply(to: saved.day == today ? saved.tasks : [], date: today)
        loaded = true
    }

    private func save() {
        let snapshot = Snapshot(day: today, pieces: pieces, allPieces: allPieces, works: works, tasks: tasks, lastPracticed: lastPracticed)
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Self.snapshotKey)
        }
    }

    /// A new day while the app was open: start the cards over.
    func checkDayChange() async {
        if PracticeDay.today() != today { await load() }
    }

    // MARK: Settings

    /// The entry a long press edits: the one a tap would time.
    func firstTask(for piece: Piece) -> PracticeTask? {
        QuickLog.taskToTime(tasks.filter { $0.pieceID == piece.id })
    }

    /// Whether the long-press sheet offers "Track by movement": the card is a
    /// work's whole-work piece, or one of a work's several movements.
    func hasMovements(_ piece: Piece) -> Bool {
        guard let work = piece.workID else { return false }
        return piece.wholeWork || allPieces.filter { $0.workID == work && !$0.wholeWork }.count > 1
    }

    /// Flip a work between a segment per movement and one card for the whole.
    func setTrackByMovement(_ piece: Piece, _ track: Bool) async throws {
        guard !isDemo else { return }
        guard let work = piece.workID else { return }
        _ = try await db.rpc("set_work_track_by_movement", params: TrackParams(target_work_id: work.uuidString.lowercased(), track: track)).execute()
        await load()
    }

    /// The demo's pieces, on a timer and queue of their own that never reach
    /// the log (nobody's signed in) and start over each launch.
    static let isDemoLaunch = CommandLine.arguments.contains("--demo")

    static func demo() -> PracticeStore {
        let suite = "io.mason.practice.demo"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let writes = PracticeWrites(defaults: defaults)
        let store = PracticeStore(timer: PracticeTimer(writes: writes, defaults: defaults), writes: writes, defaults: defaults)
        store.isDemo = true
        return store
    }

    private func loadDemo() {
        guard !loaded else { return }
        let demo = DemoPractice.make(today: today)
        allPieces = demo.pieces
        pieces = demo.pieces
        works = Dictionary(uniqueKeysWithValues: demo.works.map { ($0.id, $0) })
        tasks = demo.tasks
        lastPracticed = demo.lastPracticed
        loaded = true
        // `--demo-running`: open with the Bach timing, to see the running look.
        if CommandLine.arguments.contains("--demo-running"), let piece = pieces.first(where: { $0.composer == "J. S. Bach" }) {
            tap(piece)
        }
    }

    private struct TrackParams: Encodable { let target_work_id: String; let track: Bool }

    /// The long-press sheet's save: where the piece sits, and today's first
    /// entry for it (made if there's none yet). `seconds` of 0 is no duration.
    /// A whole-work card's status goes to the movements too, so they're where
    /// it left them if tracking goes back on.
    ///
    /// The note and duration are the piece's standing plan, not the day's:
    /// the entry is left repeating every day so the rollover brings both back
    /// tomorrow (QuickLog.cadence has the rule). `standing` is false when the
    /// card is about to give way to the other side of "Track by movement",
    /// which leaves its entry as it was.
    func save(_ piece: Piece, status: PieceListing, text: String, seconds: Int, standing: Bool = true) async throws {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var task = firstTask(for: piece)
        if task == nil, !text.isEmpty || seconds > 0 {
            task = newTask(for: piece, at: .now)
        }
        if let task, let i = tasks.firstIndex(where: { $0.id == task.id }),
           text != task.text || seconds != task.timerSeconds {
            let delta = seconds - task.timerSeconds
            let remaining = task.timerRemainingSeconds + delta
            tasks[i].text = text
            tasks[i].timerSeconds = seconds
            tasks[i].timerRemainingSeconds = remaining
            timer.changeGoal(taskID: task.id, by: delta)
            writes.enqueue(.edit(taskID: task.id, text: text, timerSeconds: seconds, remainingSeconds: remaining))
            publishToday()
        }
        if standing {
            for i in tasks.indices where tasks[i].pieceID == piece.id {
                let current = tasks[i].repeatIntervalDays
                // The entry the sheet edits takes the piece's cadence; any
                // other of today's only stops coming back for an archived piece.
                let next = tasks[i].id == task?.id
                    ? QuickLog.cadence(current: current, text: text, seconds: seconds, from: PieceListing(piece), to: status)
                    : status == .archived ? nil : current
                guard next != current else { continue }
                tasks[i].repeatIntervalDays = next
                writes.enqueue(.cadence(taskID: tasks[i].id, days: next))
            }
            save()
        }

        guard status != PieceListing(piece), !isDemo else { return }
        struct Update: Encodable { let status: String; let maintenance: Bool }
        let update = switch status {
        case .active: Update(status: "active", maintenance: false)
        case .maintenance: Update(status: "active", maintenance: true)
        // Archiving leaves the rotation flag alone, as the website does.
        case .archived: Update(status: "archived", maintenance: piece.maintenance)
        }
        if piece.wholeWork, let work = piece.workID {
            try await db.from("pieces").update(update).eq("work_id", value: work.uuidString.lowercased()).execute()
        } else {
            try await db.from("pieces").update(update).eq("id", value: piece.id.uuidString.lowercased()).execute()
        }
        await load()
    }

    // MARK: Progress

    /// How practice on a piece has added up, for its chart: the piece's own
    /// time, or with `wholeWork` every piece of its work, archived ones too.
    func progress(for piece: Piece, wholeWork: Bool) async throws -> [PracticeWeek] {
        if isDemo { return PracticeProgress.weeks(DemoPractice.history(wholeWork: wholeWork), today: today) }
        // What's queued from earlier days first, so the log has it.
        await writes.flush()
        struct Row: Decodable { let date: String; let timer_seconds: Int; let timer_remaining_seconds: Int }
        struct ID: Decodable { let id: UUID }

        let db = self.db
        let today = self.today
        var ids = [piece.id]
        if wholeWork, let work = piece.workID {
            let pieces: [ID] = try await db.from("pieces").select("id")
                .eq("work_id", value: work.uuidString.lowercased())
                .execute().value
            ids = pieces.map(\.id)
        }

        // The log answers at most a thousand rows at a time, which a work
        // practiced daily passes within a year or two.
        let page = 1000
        var days: [PracticedDay] = []
        while true {
            let offset = days.count
            let rows: [Row] = try await db.from("practice_tasks")
                .select("date, timer_seconds, timer_remaining_seconds")
                .in("piece_id", values: ids.map { $0.uuidString.lowercased() })
                .neq("date", value: today)
                .order("date")
                .order("id")
                .range(from: offset, to: offset + page - 1)
                .execute().value
            days += rows.map { PracticedDay(date: $0.date, seconds: max(0, $0.timer_seconds - $0.timer_remaining_seconds)) }
            if rows.count < page { break }
        }

        // Today as the phone has it: a running timer and anything not sent yet.
        let mine = Set(ids)
        let run = timer.running.flatMap { $0.date == today ? $0 : nil }
        days += tasks.filter { $0.pieceID.map(mine.contains) ?? false }.map {
            PracticedDay(date: today, seconds: $0.id == run?.taskID ? run!.taskElapsed(at: .now) : $0.elapsedSeconds)
        }
        return PracticeProgress.weeks(days, today: today)
    }

    // MARK: Cards

    func state(for piece: Piece, at now: Date) -> PieceState {
        let mine = tasks.filter { $0.pieceID == piece.id }
        let run = timer.running.flatMap { $0.pieceID == piece.id && $0.date == today ? $0 : nil }
        var elapsed = 0
        var goal = 0
        for task in mine {
            goal += max(0, task.timerSeconds)
            if task.id == run?.taskID { continue }
            elapsed += task.elapsedSeconds
        }
        if let run { elapsed += run.taskElapsed(at: now) }
        return PieceState(
            running: run != nil, elapsedSeconds: elapsed, goalSeconds: goal,
            playedToday: run != nil || elapsed > 0, lastPracticed: lastPracticed[piece.id]
        )
    }

    // MARK: Tapping

    /// The quick log's one gesture, the same as on the website: tap the running
    /// piece to stop it; tap anything else to time it (today's entry for it, or
    /// a new one), stopping whatever was running.
    func tap(_ piece: Piece) {
        if let run = timer.running, run.pieceID == piece.id {
            if let stopped = timer.stop(reason: .tap) { record(stopped) }
            return
        }

        let now = Date.now
        let target: PracticeTask
        if let existing = QuickLog.taskToTime(tasks.filter { $0.pieceID == piece.id }) {
            target = existing
        } else {
            // Nothing for this piece today: put an entry on the day and time it
            // in the same moment.
            target = newTask(for: piece, at: now)
        }

        // Stop the old run first so its time is in the day's total.
        let stopped = timer.stop(reason: .switched)
        if let stopped { record(stopped) }
        let before = tasks.reduce(0) { $0 + $1.elapsedSeconds }
        timer.start(task: target, piece: piece, date: today, todayBeforeSeconds: before, after: stopped)
        if let i = tasks.firstIndex(where: { $0.id == target.id }) { tasks[i].startedAt = now }
        save()
    }

    /// A new entry for the piece at the end of today. The row follows when
    /// there's signal.
    private func newTask(for piece: Piece, at now: Date) -> PracticeTask {
        let session = tasks.map(\.sessionNumber).max() ?? 1
        let created = PracticeTask(
            id: UUID(), pieceID: piece.id, timerSeconds: 0, timerRemainingSeconds: 0,
            completed: false, startedAt: nil, endedAt: nil, createdAt: now, sessionNumber: session
        )
        tasks.append(created)
        writes.enqueue(.create(id: created.id, pieceID: piece.id, date: today, sessionNumber: session, createdAt: now))
        return created
    }

    /// "Started earlier?": the running piece was really begun `seconds` before
    /// its tap, so that much of the last piece's time, and of its recording,
    /// is this one's. 0 puts it back.
    func backdate(by seconds: Int) {
        guard let previous = timer.running?.previous,
              let last = tasks.firstIndex(where: { $0.id == previous.taskID }) else { return }
        let moved = timer.backdate(by: seconds)
        guard moved != 0, let run = timer.running else { return }
        tasks[last].timerRemainingSeconds += moved
        tasks[last].endedAt = run.startedAt
        writes.enqueue(.stop(taskID: previous.taskID, remainingSeconds: tasks[last].timerRemainingSeconds, endedAt: run.startedAt))
        if let i = tasks.firstIndex(where: { $0.id == run.taskID }) { tasks[i].startedAt = run.startedAt }
        save()
    }

    /// The piece being timed, if any.
    var runningPiece: Piece? {
        guard let run = timer.running, run.date == today else { return nil }
        return allPieces.first { $0.id == run.pieceID }
    }

    /// Stop whatever's running: the floating bar's Stop button.
    func stopRunning() {
        if let stopped = timer.stop(reason: .tap) { record(stopped) }
    }

    /// Set today's practice on a piece by hand, for a session that wasn't
    /// timed or was timed wrong. A timer running on it stops first, so the
    /// time set is the time that stands.
    func setPracticed(_ piece: Piece, seconds: Int) {
        if timer.running?.pieceID == piece.id { stopRunning() }
        var mine = tasks.filter { $0.pieceID == piece.id }
        if mine.isEmpty {
            guard seconds > 0 else { return }
            mine = [newTask(for: piece, at: .now)]
        }
        for (id, remaining) in QuickLog.settingElapsed(mine, to: seconds) {
            guard let i = tasks.firstIndex(where: { $0.id == id }) else { continue }
            tasks[i].timerRemainingSeconds = remaining
            timer.keepPrevious(taskID: id)
            writes.enqueue(.remaining(taskID: id, remainingSeconds: remaining))
        }
        publishToday()
        save()
    }

    /// The day as the home screen widget shows it.
    private func publishToday() {
        PracticeToday(
            date: today,
            loggedSeconds: tasks.reduce(0) { $0 + $1.elapsedSeconds },
            run: timer.running.flatMap { $0.date == today ? $0.widgetRun : nil },
            goalSeconds: todayGoal
        ).publish()
    }

    /// Today's planned practice: the durations set on the day's entries,
    /// less those on movements of a work tracked whole (or the reverse).
    var todayGoal: Int {
        QuickLog.goal(tasks, hiddenPieceIDs: Set(allPieces.map(\.id)).subtracting(pieces.map(\.id)))
    }

    /// Today's total, a running timer included.
    func todayTotal(at now: Date) -> Int {
        let run = timer.running.flatMap { $0.date == today ? $0 : nil }
        return tasks.reduce(0) { sum, task in
            sum + (task.id == run?.taskID ? run!.taskElapsed(at: now) : task.elapsedSeconds)
        }
    }

    private func record(_ run: StoppedRun) {
        guard let i = tasks.firstIndex(where: { $0.id == run.taskID }) else { return }
        tasks[i].timerRemainingSeconds = run.remainingSeconds
        tasks[i].endedAt = run.endedAt
        save()
    }
}
