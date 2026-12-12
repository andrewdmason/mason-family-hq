import Foundation
import Testing
@testable import Practice

// The website's checks for the same rules (scripts/verify-practice-quick-log.mts
// and verify-practice-maintenance.mts), case for case, so the phone and the
// website agree on what a tap does.

private func id(_ name: String) -> UUID {
    // Stable ids from names, so failures read clearly.
    let hex = name.utf8.reduce(into: UInt64(1469598103934665603)) { $0 = ($0 ^ UInt64($1)) &* 1099511628211 }
    return UUID(uuidString: String(format: "00000000-0000-0000-%04X-%012llX", UInt16(truncatingIfNeeded: hex >> 48), hex & 0xFFFF_FFFF_FFFF))!
}

private func piece(_ key: String, _ name: String, work: String? = nil, kind: String = "piece", maintenance: Bool = false) -> Piece {
    Piece(id: id(key), workID: work.map(id), name: name, composer: nil, kind: kind, maintenance: maintenance)
}

private let iso = ISO8601DateFormatter()

private func task(_ key: String, completed: Bool, started: String? = nil, ended: String? = nil, created: String = "2026-10-09T08:00:00Z") -> PracticeTask {
    PracticeTask(
        id: id(key), pieceID: nil, timerSeconds: 0, timerRemainingSeconds: 0, completed: completed,
        startedAt: started.flatMap(iso.date(from:)), endedAt: ended.flatMap(iso.date(from:)),
        createdAt: iso.date(from: created)!, sessionNumber: 1
    )
}

@Suite struct Cards {
    let pieces = [
        piece("allegro", "I. Allegro", work: "trio"),
        piece("andante", "III. Andantino grazioso", work: "trio"),
        piece("ballade", "Ballade 4", maintenance: true),
        piece("rev", "Revolutionary Etude"),
        piece("sight", "Sight Reading", kind: "sight_reading"),
        piece("tech", "Technique", kind: "technique"),
        piece("lonely", "Lonely movement", work: "solo-work"),
        piece("scherzo", "Scherzo No. 1", maintenance: true),
    ]
    var cards: (current: [QuickCard], maintenance: [QuickCard]) {
        QuickLog.cards(activePieces: pieces, worksByID: [id("trio"): "Clarinet Trio", id("solo-work"): "Some Sonata"])
    }

    @Test func techniqueAndSightReadingLeadThenPiecesByName() {
        #expect(cards.current.map(\.title) == ["Technique", "Sight Reading", "Clarinet Trio", "Lonely movement", "Revolutionary Etude"])
    }

    @Test func techniqueAndSightReadingShareTheFirstRow() {
        #expect(QuickLog.pairedCards(cards.current).map(\.title) == ["Technique", "Sight Reading"])
    }

    @Test func techniqueAloneKeepsItsFullRow() {
        let alone = QuickLog.cards(activePieces: pieces.filter { $0.kind != "sight_reading" }, worksByID: [:])
        #expect(QuickLog.pairedCards(alone.current).isEmpty)
        #expect(QuickLog.pairedCards([]).isEmpty)
    }

    @Test func aWorkWithSeveralActivePiecesIsOneSegmentedCard() {
        let trio = cards.current.first { $0.title == "Clarinet Trio" }
        #expect(trio?.pieces.map(\.id) == [id("allegro"), id("andante")])
    }

    @Test func aWorkWithOneActivePieceIsAPlainCard() {
        #expect(cards.current.contains { $0.title == "Lonely movement" && $0.pieces.count == 1 })
    }

    @Test func maintenancePiecesGetTheirOwnGroup() {
        #expect(cards.maintenance.map(\.title) == ["Ballade 4", "Scherzo No. 1"])
    }

    @Test func namesSortNumerically() {
        let (current, _) = QuickLog.cards(activePieces: [piece("b", "Etude No. 10"), piece("a", "Etude No. 2")], worksByID: [:])
        #expect(current.map(\.title) == ["Etude No. 2", "Etude No. 10"])
    }
}

@Suite struct WhichTaskATapTimes {
    @Test func nothingTodayMeansCreateOne() {
        #expect(QuickLog.taskToTime([]) == nil)
    }

    @Test func theFirstOpenTaskWins() {
        #expect(QuickLog.taskToTime([task("a", completed: true), task("b", completed: false), task("c", completed: false)])?.id == id("b"))
    }

    @Test func allFinishedMeansTheMostRecentlyWorkedOn() {
        let picked = QuickLog.taskToTime([
            task("a", completed: true, ended: "2026-10-09T18:00:00Z"),
            task("b", completed: true, ended: "2026-10-09T09:00:00Z"),
        ])
        #expect(picked?.id == id("a"))
    }

    @Test func allFinishedNeverTimedMeansTheNewest() {
        let picked = QuickLog.taskToTime([
            task("a", completed: true, created: "2026-10-09T07:00:00Z"),
            task("b", completed: true, created: "2026-10-09T09:00:00Z"),
        ])
        #expect(picked?.id == id("b"))
    }
}

@Suite struct StatusLine {
    @Test func reads() {
        #expect(QuickLog.daysSince(nil, today: "2026-10-09") == "Never played")
        #expect(QuickLog.daysSince("2026-10-08", today: "2026-10-09") == "Yesterday")
        #expect(QuickLog.daysSince("2026-09-27", today: "2026-10-09") == "12 days ago")
        #expect(QuickLog.total(45 * 60 + 30) == "45m")
        #expect(QuickLog.total(76 * 60) == "1h 16m")
        #expect(QuickLog.total(120 * 60) == "2h")
        #expect(QuickLog.clock(247) == "4:07")
        #expect(QuickLog.clock(4565) == "1:16:05")
    }

    @Test func daysAcrossDaylightSaving() {
        #expect(PracticeDay.daysBetween("2026-10-31", "2026-11-02") == 2)
        #expect(PracticeDay.daysBetween("2026-03-07", "2026-03-09") == 2)
    }

    @Test func todayAndTheRolloverCutoff() {
        let pacific = TimeZone(identifier: "America/Los_Angeles")!
        // 1:30am Pacific on the 10th: today is the 10th, but the 9th isn't over.
        let late = iso.date(from: "2026-10-10T08:30:00Z")!
        #expect(PracticeDay.today(late, timeZone: pacific) == "2026-10-10")
        #expect(PracticeDay.rolloverCutoff(late, timeZone: pacific) == "2026-10-09")
    }
}

@Suite struct MaintenanceRotation {
    let asOf = "2026-09-20"
    let nocturne = piece("p-nocturne", "Nocturne", maintenance: true)
    let ballade = piece("p-ballade", "Ballade", maintenance: true)
    let etude = piece("p-etude", "Etude", maintenance: true)
    let daily = piece("p-daily", "Daily piece")

    @Test func theLongestUntouchedWins() {
        let pick = QuickLog.dueMaintenance(pieces: [nocturne, ballade], lastPracticed: [nocturne.id: "2026-09-18", ballade.id: "2026-09-01"], excluded: [], asOf: asOf)
        #expect(pick?.id == ballade.id)
    }

    @Test func neverPracticedBeatsNinetyDaysOld() {
        let pick = QuickLog.dueMaintenance(pieces: [nocturne, ballade], lastPracticed: [ballade.id: "2026-06-22"], excluded: [], asOf: asOf)
        #expect(pick?.id == nocturne.id)
    }

    @Test func equalAgesBreakOnName() {
        let pick = QuickLog.dueMaintenance(pieces: [nocturne, ballade], lastPracticed: [nocturne.id: "2026-09-10", ballade.id: "2026-09-10"], excluded: [], asOf: asOf)
        #expect(pick?.id == ballade.id)
    }

    @Test func aPieceOutOfTheRotationIsNeverOffered() {
        #expect(QuickLog.dueMaintenance(pieces: [daily], lastPracticed: [:], excluded: [], asOf: asOf) == nil)
    }

    @Test func excludedPiecesArePassedOver() {
        let last = [nocturne.id: "2026-09-19", ballade.id: "2026-09-01", etude.id: "2026-09-10"]
        let all = [nocturne, ballade, etude]
        #expect(QuickLog.dueMaintenance(pieces: all, lastPracticed: last, excluded: [ballade.id], asOf: asOf)?.id == etude.id)
        #expect(QuickLog.dueMaintenance(pieces: all, lastPracticed: last, excluded: [ballade.id, etude.id], asOf: asOf)?.id == nocturne.id)
        #expect(QuickLog.dueMaintenance(pieces: all, lastPracticed: last, excluded: [], asOf: asOf)?.id == ballade.id)
        #expect(QuickLog.dueMaintenance(pieces: all, lastPracticed: last, excluded: Set(all.map(\.id)), asOf: asOf) == nil)
    }
}

/// Setting today's time by hand.
@Suite struct SettingTime {
    private func entry(_ key: String, goal: Int, practiced: Int, completed: Bool = false, created: String = "2026-10-09T08:00:00Z") -> PracticeTask {
        var t = task(key, completed: completed, created: created)
        t.timerSeconds = goal
        t.timerRemainingSeconds = goal - practiced
        return t
    }

    @Test func addedTimeGoesOnTheEntryATapWouldTime() {
        let done = entry("done", goal: 600, practiced: 600, completed: true)
        let open = entry("open", goal: 1200, practiced: 300)
        #expect(QuickLog.settingElapsed([done, open], to: 1800) == [id("open"): 1200 - 1200])
    }

    @Test func addingPastTheGoalRunsIntoOvertime() {
        let open = entry("open", goal: 600, practiced: 0)
        #expect(QuickLog.settingElapsed([open], to: 900) == [id("open"): -300])
    }

    @Test func anEntryWithNoGoalHoldsTimeAsNegativeRemaining() {
        let open = entry("open", goal: 0, practiced: 0)
        #expect(QuickLog.settingElapsed([open], to: 1500) == [id("open"): -1500])
    }

    @Test func cutsComeOffThatEntryFirstThenTheLatest() {
        let first = entry("first", goal: 600, practiced: 600, completed: true)
        let second = entry("second", goal: 600, practiced: 600, completed: true, created: "2026-10-09T09:00:00Z")
        let open = entry("open", goal: 600, practiced: 120, created: "2026-10-09T10:00:00Z")
        // 22m down to 5m: the open entry's 2m, then the latest's 10m, then 5m of the first.
        #expect(QuickLog.settingElapsed([first, second, open], to: 300) == [
            id("open"): 600, id("second"): 600, id("first"): 300,
        ])
    }

    @Test func settingTheSameTimeChangesNothing() {
        let open = entry("open", goal: 600, practiced: 240)
        #expect(QuickLog.settingElapsed([open], to: 240).isEmpty)
    }

    @Test func zeroClearsItAll() {
        let a = entry("a", goal: 600, practiced: 600, completed: true)
        let b = entry("b", goal: 0, practiced: 300, completed: true)
        #expect(QuickLog.settingElapsed([a, b], to: 0) == [id("a"): 600, id("b"): 0])
    }

    @Test func stepsSnapToFiveMinutes() {
        #expect(QuickLog.stepFive(8 * 60 + 30, up: true) == 600)
        #expect(QuickLog.stepFive(8 * 60 + 30, up: false) == 300)
        #expect(QuickLog.stepFive(600, up: true) == 900)
        #expect(QuickLog.stepFive(600, up: false) == 300)
        #expect(QuickLog.stepFive(120, up: false) == 0)
        #expect(QuickLog.stepFive(0, up: false) == 0)
    }
}

/// The long-press sheet's note and duration are an active piece's standing
/// plan: the entry holding them repeats every day, the website's repeat.
@Suite struct Cadence {
    private func cadence(_ current: Int?, text: String = "", seconds: Int = 0, from: PieceListing = .active, to: PieceListing = .active) -> Int? {
        QuickLog.cadence(current: current, text: text, seconds: seconds, from: from, to: to)
    }

    @Test func aNoteOrADurationComesBackEveryDay() {
        #expect(cadence(nil, text: "Left hand only") == 1)
        #expect(cadence(nil, seconds: 1800) == 1)
    }

    @Test func aCadenceSetOnTheWebsiteIsKept() {
        #expect(cadence(3, text: "Left hand only", seconds: 1800) == 3)
    }

    @Test func withNeitherThereIsNothingToBringBack() {
        #expect(cadence(nil) == nil)
        #expect(cadence(1) == nil)
    }

    @Test func aRotationPiecesPlanIsTheDays() {
        #expect(cadence(nil, text: "Coda", seconds: 900, from: .maintenance, to: .maintenance) == nil)
        // One repeating on the website is left as it is.
        #expect(cadence(3, text: "Coda", from: .maintenance, to: .maintenance) == 3)
        // Moved into the rotation, it stops coming back daily.
        #expect(cadence(1, text: "Coda", seconds: 900, from: .active, to: .maintenance) == nil)
        // Moved out, its plan becomes a standing one.
        #expect(cadence(nil, text: "Coda", from: .maintenance, to: .active) == 1)
    }

    @Test func nothingComesBackForAnArchivedPiece() {
        #expect(cadence(1, text: "Coda", seconds: 900, to: .archived) == nil)
        #expect(cadence(3, text: "Coda", from: .maintenance, to: .archived) == nil)
    }

    @Test func anEntryReadsItsRepeatFromTheLogAndFromBeforeItWasKept() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let row = #"{"id":"00000000-0000-0000-0000-0000000000AA","piece_id":null,"text":"","timer_seconds":0,"timer_remaining_seconds":0,"completed":false,"started_at":null,"ended_at":null,"created_at":"2026-12-12T08:00:00Z","session_number":1"#
        #expect(try decoder.decode(PracticeTask.self, from: Data((row + #","repeat_interval_days":1}"#).utf8)).repeatIntervalDays == 1)
        #expect(try decoder.decode(PracticeTask.self, from: Data((row + #","repeat_interval_days":null}"#).utf8)).repeatIntervalDays == nil)
        // The phone's last-seen day, saved by a build that didn't keep it.
        #expect(try decoder.decode(PracticeTask.self, from: Data((row + "}").utf8)).repeatIntervalDays == nil)
    }

    @Test @MainActor func aQueuedCadenceShowsBeforeItIsSent() throws {
        let suite = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let id = UUID()
        // A write an earlier build left queued is still read, the new one behind it.
        let queue: [PracticeWrite] = [.remaining(taskID: id, remainingSeconds: 60), .cadence(taskID: id, days: 1)]
        defaults.set(try JSONEncoder().encode(queue), forKey: "practice.pendingWrites")
        let writes = PracticeWrites(defaults: defaults)
        #expect(writes.pending == queue)

        let task = PracticeTask(
            id: id, pieceID: nil, timerSeconds: 600, timerRemainingSeconds: 600, completed: false,
            startedAt: nil, endedAt: nil, createdAt: .now, sessionNumber: 1
        )
        let applied = writes.apply(to: [task], date: "2026-12-12")
        #expect(applied.map(\.repeatIntervalDays) == [1])
        #expect(applied.map(\.timerRemainingSeconds) == [60])

        // Stopping the repeat survives the queue's trip to disk as a nil.
        let stop = try JSONDecoder().decode([PracticeWrite].self, from: JSONEncoder().encode([PracticeWrite.cadence(taskID: id, days: nil)]))
        #expect(stop == [.cadence(taskID: id, days: nil)])
    }
}
