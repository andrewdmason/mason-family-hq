import Foundation
import MasonKit
import Observation
import Supabase
import WidgetKit

/// The family calendar on this device. It opens on the local copy (a file, so
/// it's there with no signal), reads the rest straight from Supabase under the
/// member's sign-in, and sends every change through the website
/// (`CalendarAPI`), showing it at once and putting it back if the website
/// refuses or can't be reached. Nothing queues across launches.
@MainActor
@Observable
final class CalendarStore {
    private(set) var snapshot = CalendarSnapshot() {
        didSet { if holding == 0 { changed(from: oldValue) } }
    }
    /// Whose phone it is, by email: their own hides apply.
    private var me: String?
    /// The calendar worked out from the copy; what the views read. Working
    /// it all out takes a while with a few months of a family's events, so
    /// it's done off the main thread after a change: the rows changed are
    /// patched in at once, and the whole of it follows (`rebuild`).
    private(set) var board = Board()
    /// Changes being made together, shown as one (`batch`).
    @ObservationIgnored private var holding = 0
    /// Counts changes to the copy; `board` is worked out from `boardVersion`
    /// of them, and `building` while it's catching up.
    @ObservationIgnored private var version = 0
    @ObservationIgnored private var boardVersion = 0
    @ObservationIgnored private var building = false
    /// Members' photos, by email.
    private(set) var photos: [String: Data] = [:]
    /// False until there's something to show (a saved copy, or the first read).
    private(set) var loaded = false
    private(set) var refreshing = false
    /// The last read didn't reach the server.
    private(set) var offline = false
    /// Google just refused a change to an event it made itself: the offer to
    /// swap it for a copy that can be changed.
    var conversion: Conversion?
    /// Canned family with no sign-in or network: `--demo`, for the simulator.
    let isDemo: Bool

    private var owner: UUID?
    /// Reading the saved copy, from `open`.
    @ObservationIgnored private var opening: Task<Void, Never>?
    private var followUp: Task<Void, Never>?
    /// Changes on their way to the website. Reading waits for them, so a
    /// read that left before a change landed can't put the old state back.
    private var sending = 0
    /// New events shown before the website has made them, under an id made
    /// up here; each one's real id once it has one, and the request that's
    /// fetching it.
    private var provisional: [UUID: CalEvent] = [:]
    private var serverIDs: [UUID: UUID] = [:]
    private var creating: [UUID: Task<UUID?, Never>] = [:]
    /// The last change to an event on its way to the website. Each waits for
    /// the one before, so changes made a moment apart (a move, then who's
    /// going) reach it in the order they were made.
    @ObservationIgnored private var lastChange: Task<Void, Never>?
    private var db: SupabaseClient { Session.shared.client }

    static var isDemoLaunch: Bool { CommandLine.arguments.contains("--demo") }

    init() {
        isDemo = false
        watchSteps()
    }

    init(demo: CalendarSnapshot) {
        isDemo = true
        watchSteps()
        me = DemoCalendar.me
        snapshot = demo
        board = Board.build(demo, me: DemoCalendar.me)
        loaded = true
        // The widget shows the made-up family too, under a made-up member.
        let user = UUID(uuidString: "00000000-0000-0000-0000-00000000DE30")!
        if let data = try? JSONEncoder().encode(demo) { try? data.write(to: CalendarShared.copy(user), options: .atomic) }
        CalendarShared.who = .init(user: user, email: DemoCalendar.me)
        reloadWidget()
    }

    var lastUpdated: Date? { snapshot.fetchedAt }

    // MARK: Undo

    // ⌘Z and ⇧⌘Z. Every change made here records the change that takes it
    // back, and taking it back is a change like any other: shown at once,
    // sent to the website, put back if it's refused. Taking it back records
    // the change back again, which is the redo. What was done in one click
    // (a drag of five events, a delete of three) is one step.
    //
    // Not here: an answer to a Google invite (Google has no "not answered"),
    // a TeamSnap RSVP made from no reply, School's settings and its days, and
    // swapping an event Google made for a copy.

    @ObservationIgnored let undo: UndoManager = {
        let undo = UndoManager()
        undo.levelsOfUndo = 100
        return undo
    }()
    /// An event's id when a change to it was recorded → its id now: a new
    /// event's made-up id → the website's, and a deleted event's → the event
    /// an undo made again in its place.
    @ObservationIgnored private var renamed: [UUID: UUID] = [:]
    /// The name of the step being undone or redone, which the step recorded
    /// in its place keeps: "Undo Delete “Dentist”", then "Redo Delete “Dentist”".
    @ObservationIgnored private var replaying: String?
    /// The names of the changes recorded in the step being made now, so
    /// naming the step names each of them (`nameUndo`).
    @ObservationIgnored private var stepNames: [StepName] = []
    @ObservationIgnored private var stepWatch: NSObjectProtocol?

    private final class StepName {
        var name: String
        init(_ name: String) { self.name = name }
    }

    /// A new step (a click, an undo, a redo) starts its names afresh.
    private func watchSteps() {
        stepWatch = NotificationCenter.default.addObserver(
            forName: .NSUndoManagerDidOpenUndoGroup, object: undo, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepNames = [] }
        }
    }

    /// Record how to take back a change just made, under the name the Edit
    /// menu shows ("Move “Dentist”").
    private func record(_ name: String, _ back: @escaping (CalendarStore) -> Void) {
        let step = StepName(replaying ?? name)
        stepNames.append(step)
        undo.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                let outer = store.replaying
                store.replaying = step.name
                back(store)
                store.replaying = outer
            }
        }
        undo.setActionName(step.name)
    }

    /// Name what one click did, when it was many changes: "Delete 3 Events".
    func nameUndo(_ name: String) {
        guard replaying == nil, !undo.isUndoing, !undo.isRedoing, !stepNames.isEmpty else { return }
        for step in stepNames { step.name = name }
        undo.setActionName(name)
    }

    /// The event as it is now, by its id when the change was recorded.
    private func resolve(_ id: UUID) -> CalEvent? {
        // Latest name first: a new event is under its made-up id until the
        // read after the website made it.
        var names = [id]
        while let next = renamed[names[names.count - 1]], !names.contains(next) { names.append(next) }
        for name in names.reversed() {
            if let event = snapshot.events.first(where: { $0.id == name }) { return event }
        }
        return nil
    }

    /// An event the change was to is gone (deleted since, here or by someone else).
    private func cantUndo(_ title: String, _ report: (String) -> Void) {
        report("“\(title)” isn't on the calendar any more, so that can't be undone.")
    }

    /// "“Dentist”", shortened to fit the Edit menu.
    private static func quoted(_ title: String) -> String {
        let words = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = words.count > 32 ? words.prefix(31) + "…" : Substring(words)
        return "“\(short.isEmpty ? "Untitled" : short)”"
    }

    // MARK: The board

    /// The copy changed: the rows that did show at once, and the rest of the
    /// board is worked out again in the background.
    private func changed(from old: CalendarSnapshot) {
        version += 1
        if old.events != snapshot.events {
            board.patch(events: snapshot.events, going: snapshot.going, wasGoing: old.going, me: me)
            board.dropSettledConflicts()
        }
        rebuild()
    }

    /// Several changes as one: the board is patched and rebuilt once, after
    /// the last, not once for each (a series is every occurrence).
    private func batch(_ body: () -> Void) {
        let before = hold()
        body()
        release(before)
    }

    /// The start of changes made together, for when they're more than a
    /// closure can hold; `release` with what this returns at the end.
    private func hold() -> CalendarSnapshot {
        holding += 1
        return snapshot
    }

    private func release(_ before: CalendarSnapshot) {
        holding -= 1
        if holding == 0 { changed(from: before) }
    }

    /// Work the board out again off the main thread, from the copy as it is
    /// then. Changes while it's at it are taken in by going round again; a
    /// board from a copy that's since changed is never shown.
    private func rebuild() {
        guard !building else { return }
        building = true
        Task { [weak self] in
            while let self, self.boardVersion != self.version {
                let (wanted, copy, me) = (self.version, self.snapshot, self.me)
                let built = await Self.build(copy, me: me)
                if self.version == wanted {
                    self.board = built
                    self.boardVersion = wanted
                }
            }
            self?.building = false
        }
    }

    /// A whole new copy with its board already worked out.
    private func publish(_ fresh: CalendarSnapshot, board built: Board) {
        holding += 1
        snapshot = fresh
        holding -= 1
        version += 1
        board = built
        boardVersion = version
    }

    /// Whether the board is worked out from the copy as it is now, not
    /// patched while that catches up.
    var isBoardCurrent: Bool { boardVersion == version && !building }

    private static func build(_ snapshot: CalendarSnapshot, me: String?) async -> Board {
        await Task.detached(priority: .userInitiated) { Board.build(snapshot, me: me) }.value
    }

    // MARK: The local copy

    /// Open on what this member last saw here. Reading the copy, and
    /// working the calendar out from it, happen off the main thread: the
    /// window and the menubar are up straight away, and the copy shows a
    /// moment later. A read waits for it (`refresh`).
    func open(for user: UUID, email: String?) {
        guard !isDemo, owner != user else { return }
        owner = user
        me = email?.lowercased()
        if let email { CalendarShared.who = .init(user: user, email: email.lowercased()) }
        let (me, started) = (me, version)
        opening = Task { [weak self] in
            let found = await Task.detached(priority: .userInitiated) { Self.readCopy(of: user, me: me) }.value
            // Nothing from before a change since, or for someone else.
            guard let self, self.owner == user, self.version == started, let found else { return }
            self.publish(found.snapshot, board: found.board)
            self.loaded = true
            self.photos.merge(found.photos) { have, _ in have }
        }
    }

    /// The copy saved for `user`, worked out, with members' photos.
    private nonisolated static func readCopy(
        of user: UUID, me: String?
    ) -> (snapshot: CalendarSnapshot, board: Board, photos: [String: Data])? {
        guard let data = try? Data(contentsOf: CalendarShared.copy(user)),
              let saved = try? JSONDecoder().decode(CalendarSnapshot.self, from: data)
        else { return nil }
        var photos: [String: Data] = [:]
        for member in saved.members {
            if let data = try? Data(contentsOf: CalendarShared.photo(member.email)) { photos[member.email] = data }
        }
        return (saved, Board.build(saved, me: me), photos)
    }

    private func save() {
        guard !isDemo, let owner, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: CalendarShared.copy(owner), options: .atomic)
        reloadWidget()
    }

    /// The home screen widget reads the copy just saved. (Not from inside the
    /// widget, which is what's reading.)
    private func reloadWidget() {
        #if !WIDGET_EXTENSION
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Another member signing in starts from nothing of the last one's.
    func forget() {
        if let owner { try? FileManager.default.removeItem(at: CalendarShared.copy(owner)) }
        owner = nil
        me = nil
        opening = nil
        CalendarShared.who = nil
        reloadWidget()
        followUp?.cancel()
        provisional = [:]
        serverIDs = [:]
        creating = [:]
        renamed = [:]
        undo.removeAllActions()
        publish(CalendarSnapshot(), board: Board())
        photos = [:]
        loaded = false
    }

    // MARK: Reading

    /// Read the calendar again. Keeps the copy when there's no signal.
    func refresh() async {
        guard !isDemo, Session.shared.isSignedIn, !refreshing, sending == 0 else { return }
        refreshing = true
        defer { refreshing = false }
        // What's read falls back on the saved copy where a part doesn't come.
        await opening?.value
        do {
            async let members = fetchMembers()
            async let sources = fetchSources()
            async let events = fetchEvents()
            async let going = fetchGoing()
            async let duties = fetchDuties()
            async let weekly = fetchWeekly()
            async let schools = fetchSchools()
            async let logistics = fetchLogistics()
            async let hides = fetchHides()
            async let trips = fetchTrips()
            async let dismissals = fetchTripDismissals()
            async let keeps = fetchKeeps()
            async let stars = fetchStars()
            async let flags = fetchFlags()
            async let icons = fetchEventIcons()
            async let showTravel = fetchShowTravel()
            async let travel = fetchTravel()
            async let legs = fetchLegs()
            var fresh = CalendarSnapshot()
            fresh.members = try await members
            fresh.sources = try await sources
            fresh.events = try await events
            fresh.going = try await going
            fresh.duties = try await duties
            fresh.weekly = (try? await weekly) ?? snapshot.weekly
            fresh.schools = (try? await schools) ?? snapshot.schools
            fresh.logistics = (try? await logistics) ?? snapshot.logistics
            fresh.hides = (try? await hides) ?? snapshot.hides
            fresh.trips = (try? await trips) ?? snapshot.trips
            fresh.tripDismissals = (try? await dismissals) ?? snapshot.tripDismissals
            fresh.keeps = (try? await keeps) ?? snapshot.keeps
            fresh.stars = (try? await stars) ?? snapshot.stars
            fresh.flags = (try? await flags) ?? snapshot.flags
            fresh.eventIcons = (try? await icons) ?? snapshot.eventIcons
            fresh.showTravel = (try? await showTravel) ?? snapshot.showTravel
            fresh.travel = (try? await travel) ?? snapshot.travel
            fresh.legs = (try? await legs) ?? snapshot.legs
            fresh.fetchedAt = Date()
            // A change sent while this was reading: what was read may be from
            // before it. Leave the screen as it is; the read that follows the
            // change brings it all in.
            guard sending == 0 else { return }
            // A new event stays on screen under its made-up id until the
            // website's own row for it has been read.
            let read = Set(fresh.events.map(\.id))
            var settled: [UUID] = []
            for (id, event) in provisional {
                if let real = serverIDs[id], read.contains(real) {
                    settled.append(id)
                } else {
                    fresh.events.append(event)
                }
            }
            // Worked out off the main thread: a few months of events takes
            // long enough to stall the window.
            let built = await Self.build(fresh, me: me)
            guard sending == 0 else { return }
            for id in settled {
                provisional[id] = nil
                serverIDs[id] = nil
            }
            publish(fresh, board: built)
            offline = false
            loaded = true
            save()
            settleStars()
            settleIcons()
            await loadPhotos()
        } catch {
            offline = true
            // Nothing saved and nothing read: still show the (empty) calendar
            // rather than a spinner forever.
            loaded = true
        }
    }

    /// Have the website pull from Google, TeamSnap and the ICS feeds (its
    /// light page-load sync), then read again.
    func sync() async {
        guard !isDemo else { return }
        await refresh()
        if (try? await CalendarAPI.post("sync")) != nil { await refresh() }
    }

    /// Read again a few seconds after a change, once the website has finished
    /// what it does afterwards (drive blocks, Google guests).
    private func refreshSoon() {
        guard !isDemo else { return }
        followUp?.cancel()
        followUp = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    private static let pageSize = 1000

    /// A build can reach a phone before the migration that adds a column it
    /// reads (join_url, location_time_zone): Postgres then refuses the whole
    /// read (42703, undefined column). Read without the newest, then without
    /// the one before, so the calendar still loads; what the column is for
    /// shows once it's there.
    private func fetchEvents() async throws -> [CalEvent] {
        var columns = CalEvent.columns
        for newer in [", school_id, school_day, school_times_own", ", join_url", ", location_time_zone"] {
            do {
                return try await fetchEvents(columns: columns)
            } catch let error as PostgrestError where error.code == "42703" {
                columns = columns.replacingOccurrences(of: newer, with: "")
            }
        }
        return try await fetchEvents(columns: columns)
    }

    private func fetchEvents(columns: String) async throws -> [CalEvent] {
        // The website's window: about two months back, six ahead.
        let from = Instant.string(Date().addingTimeInterval(-60 * 86_400))
        let to = Instant.string(Date().addingTimeInterval(180 * 86_400))
        var all: [CalEvent] = []
        while true {
            let page: [CalEvent] = try await db.from("calendar_events")
                .select(columns)
                .eq("is_canceled", value: false)
                .not("member_email", operator: .is, value: "null")
                .gte("start_time", value: from)
                .lte("start_time", value: to)
                .order("start_time")
                .order("id")
                .range(from: all.count, to: all.count + Self.pageSize - 1)
                .execute()
                .value
            all += page
            if page.count < Self.pageSize { return all }
        }
    }

    private func fetchMembers() async throws -> [Member] {
        struct Row: Decodable {
            let email: String
            let name: String?
            let role: String
            let color: String?
            let primary_calendar_id: String?
        }
        struct Photo: Decodable {
            let member_email: String
            let storage_path: String
        }
        async let memberRows: [Row] = db.from("family_members")
            .select("email, name, role, color, primary_calendar_id")
            .order("role")
            .order("name")
            .execute()
            .value
        async let photoRows: [Photo] = db.from("journal_member_photos")
            .select("member_email, storage_path")
            .eq("is_primary", value: true)
            .execute()
            .value
        let rows = try await memberRows
        let paths = Dictionary(
            ((try? await photoRows) ?? []).map { ($0.member_email.lowercased(), $0.storage_path) },
            uniquingKeysWith: { a, _ in a }
        )
        // The website's order: kids come first from the query, and the
        // calendar reads better adults first.
        return rows.reversed().map { row in
            let email = row.email.lowercased()
            return Member(
                email: email, name: row.name, role: MemberRole(rawValue: row.role) ?? .kid,
                color: row.color ?? CalendarRules.hashColor(row.email),
                primaryCalendarID: row.primary_calendar_id, photoPath: paths[email]
            )
        }
    }

    private func fetchSources() async throws -> [CalSource] {
        struct Row: Decodable {
            let id: UUID
            let member_email: String?
            let source_type: SourceType
            let teamsnap_team_name: String?
            let teamsnap_player_member_id: Int?
            let google_calendar_id: String?
            let nickname: String?
            let is_active: Bool
        }
        let rows: [Row] = try await db.from("calendar_sources")
            .select("id, member_email, source_type, teamsnap_team_name, teamsnap_player_member_id, google_calendar_id, nickname, is_active")
            .order("created_at")
            .execute()
            .value
        return rows.map {
            CalSource(
                id: $0.id, memberEmail: $0.member_email?.lowercased(), sourceType: $0.source_type,
                teamName: $0.teamsnap_team_name, teamsnapPlayerID: $0.teamsnap_player_member_id,
                googleCalendarID: $0.google_calendar_id, nickname: $0.nickname, isActive: $0.is_active
            )
        }
    }

    private func fetchGoing() async throws -> [UUID: [String]] {
        struct Row: Decodable {
            let event_id: UUID
            let member_email: String
        }
        var out: [UUID: [String]] = [:]
        var read = 0
        while true {
            let page: [Row] = try await db.from("event_attendees")
                .select("event_id, member_email")
                .eq("going", value: true)
                .order("event_id")
                .order("member_email")
                .range(from: read, to: read + Self.pageSize - 1)
                .execute()
                .value
            for row in page { out[row.event_id, default: []].append(row.member_email.lowercased()) }
            read += page.count
            if page.count < Self.pageSize { return out }
        }
    }

    private func fetchDuties() async throws -> [UUID: [DutyKind: DutyState]] {
        struct Row: Decodable {
            let event_id: UUID
            let duty: DutyKind
            let assignee_email: String?
            let is_na: Bool
            let caregiver: String?
        }
        var out: [UUID: [DutyKind: DutyState]] = [:]
        var read = 0
        while true {
            let page: [Row] = try await db.from("event_duty_assignments")
                .select("event_id, duty, assignee_email, is_na, caregiver")
                .order("event_id")
                .order("duty")
                .range(from: read, to: read + Self.pageSize - 1)
                .execute()
                .value
            for row in page {
                out[row.event_id, default: [:]][row.duty] = DutyState(
                    assignee: row.assignee_email?.lowercased(), isNa: row.is_na, caregiver: row.caregiver
                )
            }
            read += page.count
            if page.count < Self.pageSize { return out }
        }
    }

    private func fetchSchools() async throws -> [School] {
        try await db.from("calendar_schools").select(School.columns).execute().value
    }

    private func fetchWeekly() async throws -> [WeeklyDuty] {
        struct Row: Decodable {
            let series_id: String
            let member_email: String
            let weekday: Int
            let duty: DutyKind
            let assignee_email: String?
            let is_na: Bool
            let caregiver: String?
        }
        let rows: [Row] = try await db.from("calendar_duty_defaults")
            .select("series_id, member_email, weekday, duty, assignee_email, is_na, caregiver")
            .execute()
            .value
        return rows.map {
            WeeklyDuty(
                seriesID: $0.series_id, memberEmail: $0.member_email.lowercased(), weekday: $0.weekday, duty: $0.duty,
                state: DutyState(assignee: $0.assignee_email?.lowercased(), isNa: $0.is_na, caregiver: $0.caregiver)
            )
        }
    }

    private func fetchLogistics() async throws -> Logistics {
        struct Row: Decodable {
            let home_address: String?
            let drive_buffer_minutes: Int?
        }
        let rows: [Row] = try await db.from("calendar_logistics_settings")
            .select("home_address, drive_buffer_minutes")
            .eq("id", value: 1)
            .limit(1)
            .execute()
            .value
        return Logistics(homeAddress: rows.first?.home_address, bufferMinutes: rows.first?.drive_buffer_minutes ?? 5)
    }

    /// What this member has hidden; the table's rules give them only their own.
    private func fetchHides() async throws -> [EventHide] {
        try await db.from("calendar_event_hides")
            .select(EventHide.columns)
            .order("created_at")
            .execute()
            .value
    }

    /// Members' photos, from the private bucket every member can read. Kept
    /// on disk; fetched again only when a member's photo changes.
    private func loadPhotos() async {
        let known = UserDefaults.standard.dictionary(forKey: "calendar.photoPaths") as? [String: String] ?? [:]
        var paths = known
        for member in snapshot.members {
            guard let path = member.photoPath else {
                photos[member.email] = nil
                continue
            }
            if photos[member.email] != nil, known[member.email] == path { continue }
            guard let data = try? await db.storage.from("member-photos").download(path: path) else { continue }
            photos[member.email] = data
            paths[member.email] = path
            try? data.write(to: CalendarShared.photo(member.email), options: .atomic)
        }
        UserDefaults.standard.set(paths, forKey: "calendar.photoPaths")
    }

    /// The event's id as the website knows it. An event made here a moment
    /// ago waits for the website to have made it.
    private func id(_ event: CalEvent) async -> String {
        var id = event.id
        if let making = creating[id] { id = await making.value ?? id }
        return (serverIDs[id] ?? id).uuidString.lowercased()
    }

    private func mutate(_ id: UUID, _ change: (inout CalEvent) -> Void) {
        guard let at = snapshot.events.firstIndex(where: { $0.id == id }) else { return }
        change(&snapshot.events[at])
    }

    // MARK: Creating and editing

    /// The Google calendar a new event for `member` goes on, when they have
    /// one; nil makes it app-only.
    func sourceForNewEvent(_ member: String) -> UUID? {
        snapshot.sources.first { $0.sourceType == .google && $0.isActive && $0.memberEmail == member }?.id
    }

    func draft(for event: CalEvent) -> EventDraft {
        if event.allDay {
            // The dates are the stored UTC dates, first and last; the hidden
            // times are 9 to 10.
            let day = CalendarRules.day(of: event)
            let last = CalendarRules.lastAllDay(of: event)
            return EventDraft(
                title: event.title, memberEmail: event.memberEmail,
                start: day.at(minutes: 9 * 60), end: last.at(minutes: 10 * 60), allDay: true,
                location: event.location ?? "", notes: event.notes ?? ""
            )
        }
        return EventDraft(
            title: event.title, memberEmail: event.memberEmail,
            start: event.start, end: event.end ?? event.start.addingTimeInterval(3600), allDay: false,
            location: event.location ?? "", notes: event.notes ?? ""
        )
    }

    // Creating, editing and deleting show at once and close the card; the
    // website hears in the background. If it refuses, or can't be reached,
    // the change is put back and `report` is told why.

    /// A new event, on screen straight away under an id made up here. One
    /// that repeats shows its first occurrence; the rest come with the read
    /// that follows.
    @discardableResult
    private func create(_ draft: EventDraft, rule: String?, report: @escaping (String) -> Void) -> CalEvent {
        let sourceID = sourceForNewEvent(draft.memberEmail)
        var event = applied(draft, to: CalEvent(memberEmail: draft.memberEmail, title: "", start: draft.start))
        if sourceID != nil {
            event.sourceID = sourceID
            event.sourceType = .google
        }
        // Only a Google calendar can hold a repeating event.
        let rule = sourceID == nil ? nil : rule
        event.rrule = rule
        snapshot.events.append(event)
        guard !isDemo else { return event }
        let local = event.id
        provisional[local] = event
        sending += 1
        let request = Task { [weak self] () -> UUID? in
            let reply = try? await CalendarAPI.post(
                "create", ["event": CalendarAPI.body(draft, sourceID: sourceID, rule: rule.map { .some($0) })]
            )
            guard let self else { return nil }
            self.sending -= 1
            self.creating[local] = nil
            if let id = reply?.id {
                self.serverIDs[local] = id
                self.renamed[local] = id
                self.refreshSoon()
                return id
            }
            self.provisional[local] = nil
            self.snapshot.events.removeAll { $0.id == local }
            report("“\(event.title)” wasn't added. Check your connection and try again.")
            return nil
        }
        creating[local] = request
        return event
    }

    // MARK: The event card

    /// An event as the card opens on it.
    func cardDraft(for item: EventItem) -> CardDraft {
        let event = item.event
        var draft = CardDraft(event: draft(for: event), going: item.attendees, duties: snapshot.shownDuties[event.id] ?? [:])
        draft.guests = board.outsideGuests(event)
        if CalendarRules.repeats(event) {
            draft.repeats = event.rrule.map { CalendarRules.repeats(from: $0) } ?? Repeat(every: .other(""))
        } else if let rule = event.rrule {
            // Made here a moment ago, or the demo's: the rule without a series yet.
            draft.repeats = CalendarRules.repeats(from: rule)
        }
        if board.hasRsvp(event) {
            draft.rsvp = event.teamsnapRsvp ?? .noReply
            draft.holderGoing = !(event.teamsnapRsvp == .notGoing || event.ownerNotGoing)
        } else if board.hasOwnerGoing(event) {
            draft.holderGoing = !event.ownerNotGoing
        } else if board.answersInvite(event) {
            draft.inviteGoing = !CalendarRules.ownerDeclined(event)
        }
        return draft
    }

    /// The card's ✓. Everything it changed shows at once; the website hears
    /// each part in the background, and a part it refuses is put back, with
    /// `report` told why, while the rest stands.
    func save(_ save: CardSave, report: @escaping (String) -> Void) {
        if let event = save.event {
            saveChanges(to: event, save, report: report)
        } else {
            saveNew(save.after, report: report)
        }
    }

    @discardableResult
    private func saveNew(_ draft: CardDraft, report: @escaping (String) -> Void) -> CalEvent {
        let rule = draft.repeats.flatMap { CalendarRules.rrule($0, allDay: draft.event.allDay) }
        let shown = hold()
        let event = create(draft.event, rule: rule, report: report)
        let local = event.id
        if !draft.going.isEmpty { snapshot.going[local] = draft.going }
        if !draft.duties.isEmpty { snapshot.duties[local] = draft.duties }
        if !draft.guests.isEmpty { mutate(local) { $0.guests = draft.guests } }
        if draft.starred { star(event, report: report) }
        release(shown)
        // Taken back by deleting it, the whole series if it repeats.
        let repeats = event.rrule != nil
        record("Add \(Self.quoted(event.title))") { store in
            guard let now = store.resolve(local) else { return store.cantUndo(event.title, report) }
            store.delete(now, series: repeats, report: report)
        }
        guard !isDemo, let making = creating[local], !(draft.going.isEmpty && draft.duties.isEmpty && draft.guests.isEmpty)
        else { return event }
        sending += 1
        Task { [weak self] in
            guard let self else { return }
            defer { self.sending -= 1 }
            // Who's going and who's driving wait for the event to exist.
            guard let real = await making.value else {
                self.batch {
                    self.snapshot.going[local] = nil
                    self.snapshot.duties[local] = nil
                }
                return
            }
            let id = real.uuidString.lowercased()
            let sent = Sent()
            for member in draft.going {
                await self.part(sent, "Couldn't add who's going to “\(event.title)”", report) {
                    self.snapshot.going[local]?.removeAll { $0 == member }
                } _: {
                    try await CalendarAPI.post("going", ["id": id, "memberEmail": member, "going": true])
                }
            }
            for (duty, state) in draft.duties {
                await self.part(sent, "The \(duty.label.lowercased()) for “\(event.title)” wasn't saved", report) {
                    self.snapshot.duties[local]?[duty] = nil
                } _: {
                    try await CalendarAPI.post("duty", ["id": id, "duty": duty.rawValue, "state": CalendarAPI.body(state)])
                }
            }
            if !draft.guests.isEmpty {
                let reply = await self.part(sent, "Nobody was invited to “\(event.title)”", report) {
                    self.mutate(local) { $0.guests = nil }
                } _: {
                    try await CalendarAPI.post("guests", ["id": id, "add": Self.guestsBody(draft.guests)])
                }
                if let warning = reply?.warning { report(warning) }
            }
            self.refreshSoon()
        }
        return event
    }

    private func saveChanges(to event: CalEvent, _ save: CardSave, report: @escaping (String) -> Void) {
        let id = event.id
        let (was, now) = (save.before, save.after)
        if isDemo, Self.isDemoGoogleMade(event) {
            conversion = Conversion(event: event, save: save)
            return
        }
        let row = snapshot.events.first { $0.id == id } ?? event
        let title = now.event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        recordEdit(save, report: report)

        // What changed. Whose calendar it's on is its own part: the fields
        // are compared, and sent, as if it hadn't moved.
        var fields = now.event
        fields.memberEmail = was.event.memberEmail
        let fieldsChanged = fields != was.event
        let ruleChanged = was.repeats != now.repeats
        let moved = was.event.memberEmail != now.event.memberEmail
        let inSeries = CalendarRules.repeats(row)
        let whole = inSeries && (save.series || ruleChanged)
        let rule = now.repeats.flatMap { CalendarRules.rrule($0, allDay: now.event.allDay) }
        let goingAsMoved = moved
            ? CalendarRules.goingAfterMove(was.going, from: was.event.memberEmail, to: now.event.memberEmail)
            : was.going
        let goingChanges = Set(now.going).symmetricDifference(goingAsMoved).sorted()
        let dutyChanges = DutyKind.allCases.filter { was.duties[$0] != now.duties[$0] }
        let answersTeamsnap = now.rsvp != nil
        let rsvpChanged = answersTeamsnap && was.rsvp != now.rsvp
        let holderGoingChanged = !answersTeamsnap && was.holderGoing != now.holderGoing
        // Their own answer to someone else's invite, sent as "going" is.
        let holder = was.event.memberEmail
        let holderAnswer = !moved && was.inviteGoing != now.inviteGoing ? now.inviteGoing : nil
        let (guestsAdded, guestsRemoved) = now.guestChanges(from: was)
        let guestsChanged = !guestsAdded.isEmpty || !guestsRemoved.isEmpty

        // Show all of it now, as one change.
        let shown = hold()
        let siblings = whole ? CalendarRules.series(of: row, in: snapshot.events).filter { $0.id != id } : []
        var removed: [CalEvent] = []
        if fieldsChanged || ruleChanged {
            var after = applied(fields, to: row)
            if ruleChanged {
                after.rrule = rule
                if rule == nil {
                    // Stops repeating: this one stays, the others go.
                    after.recurringEventID = nil
                    let gone = Set(siblings.map(\.id))
                    let isGone: (CalEvent) -> Bool = { gone.contains($0.id) || $0.driveSourceEventID.map(gone.contains) == true }
                    removed = snapshot.events.filter(isGone)
                    snapshot.events.removeAll(where: isGone)
                } else if isDemo, !inSeries {
                    after.recurringEventID = "demo-\(id.uuidString)"
                }
            }
            set(after)
            if rule != nil || !ruleChanged {
                // Every occurrence takes the edit: the words as they are, a
                // new time as the same move on the clock.
                let shift = after.start.timeIntervalSince(row.start)
                let length = after.end.map { $0.timeIntervalSince(after.start) }
                for sibling in siblings {
                    mutate(sibling.id) {
                        $0.title = after.title
                        $0.location = after.location
                        $0.notes = after.notes
                        if ruleChanged { $0.rrule = rule }
                        guard after.allDay == row.allDay, $0.allDay == row.allDay else { return }
                        $0.start = $0.start.addingTimeInterval(shift)
                        $0.end = length.map($0.start.addingTimeInterval)
                    }
                }
            }
        }
        let putFieldsBack = {
            self.batch {
                for before in [row] + siblings {
                    self.mutate(before.id) {
                        $0.title = before.title
                        $0.location = before.location
                        $0.notes = before.notes
                        $0.allDay = before.allDay
                        $0.start = before.start
                        $0.end = before.end
                        $0.rrule = before.rrule
                        $0.recurringEventID = before.recurringEventID
                    }
                }
                self.snapshot.events += removed.filter { gone in !self.snapshot.events.contains { $0.id == gone.id } }
            }
        }
        // The website moves a Google event by making it again on the new
        // owner's calendar, organized by them, and deleting every other
        // member's copy of the old one. Show that now: left in, one of those
        // copies would be taken for the event, and the card's next change
        // would go to a row that's gone.
        let copies = moved
            ? snapshot.events.filter { $0.id != id && CalendarRules.hideTarget($0) == CalendarRules.hideTarget(row) }
            : []
        if moved {
            let gone = Set(copies.map(\.id))
            snapshot.events.removeAll { gone.contains($0.id) }
            mutate(id) {
                $0.memberEmail = now.event.memberEmail
                if $0.organizerEmail != nil { $0.organizerEmail = now.event.memberEmail }
            }
        }
        let putOwnerBack = {
            self.mutate(id) {
                $0.memberEmail = row.memberEmail
                $0.organizerEmail = row.organizerEmail
            }
            self.snapshot.events += copies.filter { copy in !self.snapshot.events.contains { $0.id == copy.id } }
        }
        let goingBefore = snapshot.going[id]
        if moved || !goingChanges.isEmpty { snapshot.going[id] = now.going }
        // On an invite from outside the family, going or not is the member's
        // own answer to it, as the website sends it: shown now on every copy,
        // or their copy would keep them going.
        let answering = moved ? [] : goingChanges.filter { isOutsideInviteGuest($0, of: row) }
        let answersBefore = answering.isEmpty && holderAnswer == nil ? [:] : Dictionary(
            snapshot.events.filter { CalendarRules.hideTarget($0) == CalendarRules.hideTarget(row) }.map { ($0.id, $0.guests) },
            uniquingKeysWith: { a, _ in a }
        )
        for member in answering {
            setGuestAnswer(member, now.going.contains(member) ? .accepted : .declined, on: row)
        }
        if let holderAnswer { setGuestAnswer(holder, holderAnswer ? .accepted : .declined, on: row) }
        let putInviteAnswerBack: (String) -> Void = { member in
            self.batch {
                for (rid, guests) in answersBefore {
                    let was = guests?.first { $0.email.caseInsensitiveCompare(member) == .orderedSame }?.responseStatus
                    self.mutate(rid) { e in
                        guard let at = e.guests?.firstIndex(where: { $0.email.caseInsensitiveCompare(member) == .orderedSame }),
                              let was else { return }
                        e.guests?[at].responseStatus = was
                    }
                }
            }
        }
        let isKids = board.member(now.event.memberEmail)?.role == .kid
        if rsvpChanged {
            // A TeamSnap "no" is the kid not going, as the website has it.
            mutate(id) {
                $0.teamsnapRsvp = now.rsvp
                if isKids { $0.ownerNotGoing = now.rsvp == .notGoing }
            }
        }
        if holderGoingChanged { mutate(id) { $0.ownerNotGoing = !now.holderGoing } }
        let putAnswerBack = {
            self.mutate(id) {
                $0.teamsnapRsvp = row.teamsnapRsvp
                $0.ownerNotGoing = row.ownerNotGoing
            }
        }
        // Who's invited: this occurrence, or the whole series with the rest.
        let guestRows = [row] + siblings
        let guestsBefore = Dictionary(guestRows.map { ($0.id, $0.guests) }, uniquingKeysWith: { a, _ in a })
        if guestsChanged {
            for r in guestRows {
                mutate(r.id) { $0.guests = CalendarRules.mergedGuests($0.guests, adding: guestsAdded, removing: guestsRemoved) }
            }
        }
        let putGuestsBack = {
            self.batch {
                for (rid, guests) in guestsBefore { self.mutate(rid) { $0.guests = guests } }
            }
        }
        // A day set to what its weekly choice says, or cleared while it has
        // one, goes back to following it: no row of its own here, and null
        // to the website, which fills the day back in from the weekly choice.
        let ownBefore = snapshot.duties[id] ?? [:]
        let weekly = WeeklyDuties.choices(for: row, in: snapshot.weekly)
        let follows = Set(dutyChanges.filter { weekly[$0] != nil && (now.duties[$0] == nil || now.duties[$0] == weekly[$0]) })
        for duty in dutyChanges {
            snapshot.duties[id, default: [:]][duty] = follows.contains(duty) ? nil : now.duties[duty]
        }
        release(shown)

        guard !isDemo else { return }
        sending += 1
        let before = lastChange
        lastChange = Task { [weak self] in
            await before?.value
            guard let self else { return }
            defer { self.sending -= 1 }
            let sid = await self.id(event)
            let sent = Sent()

            if fieldsChanged || ruleChanged {
                var body: [String: Any] = [
                    "id": sid,
                    "event": CalendarAPI.body(fields, sourceID: event.sourceID, rule: ruleChanged ? .some(rule) : nil),
                ]
                if whole { body["scope"] = "series" }
                do {
                    // Changing a long series takes Google a while.
                    _ = try await CalendarAPI.post("update", body, timeout: 90)
                } catch CalendarProblem.googleMade {
                    // Nothing saved; offer the swap, which makes this save afterwards.
                    self.batch {
                        putFieldsBack()
                        putOwnerBack()
                        self.snapshot.going[id] = goingBefore
                        putAnswerBack()
                        for duty in dutyChanges { self.snapshot.duties[id, default: [:]][duty] = ownBefore[duty] }
                        putGuestsBack()
                    }
                    self.conversion = Conversion(event: row, save: save)
                    return
                } catch {
                    putFieldsBack()
                    sent.offline = error as? CalendarProblem == .offline
                    report("“\(row.title)” wasn't saved: \(error.localizedDescription)")
                }
            }
            if moved {
                // Whoever had it stays on as going, as the website records.
                let reply = await self.part(sent, "“\(title)” couldn't move calendars", report) {
                    putOwnerBack()
                    self.snapshot.going[id] = goingBefore
                } _: {
                    try await CalendarAPI.post("owner", ["id": sid, "memberEmail": now.event.memberEmail])
                }
                if let warning = reply?.warning { report(warning) }
            }
            for member in goingChanges {
                let going = now.going.contains(member)
                let reply = await self.part(sent, "Couldn't change who's going to “\(title)”", report) {
                    self.snapshot.going[id]?.removeAll { $0 == member }
                    if !going { self.snapshot.going[id, default: []].append(member) }
                    if answering.contains(member) { putInviteAnswerBack(member) }
                } _: {
                    try await CalendarAPI.post("going", ["id": sid, "memberEmail": member, "going": going])
                }
                // Google made this event and won't take guests: it's saved
                // here, and the offer to swap it for a copy says the rest.
                if reply?.convertible == true {
                    self.conversion = Conversion(event: row)
                } else if let warning = reply?.warning {
                    report(warning)
                }
            }
            if let holderAnswer {
                let reply = await self.part(sent, "The answer to “\(title)” wasn't sent", report) {
                    putInviteAnswerBack(holder)
                } _: {
                    try await CalendarAPI.post("going", ["id": sid, "memberEmail": holder, "going": holderAnswer])
                }
                if let warning = reply?.warning { report(warning) }
            }
            if rsvpChanged, let answer = now.rsvp {
                await self.part(sent, "The RSVP for “\(title)” wasn't sent", report, revert: putAnswerBack) {
                    try await CalendarAPI.post("rsvp", ["id": sid, "status": answer.rawValue])
                }
            }
            if holderGoingChanged {
                let reply = await self.part(sent, "“\(title)” wasn't changed", report, revert: putAnswerBack) {
                    try await CalendarAPI.post("owner-going", ["id": sid, "going": now.holderGoing])
                }
                if let warning = reply?.warning { report(warning) }
            }
            for duty in dutyChanges {
                await self.part(sent, "The \(duty.label.lowercased()) for “\(title)” wasn't saved", report) {
                    self.snapshot.duties[id, default: [:]][duty] = ownBefore[duty]
                } _: {
                    let state = follows.contains(duty) ? nil : now.duties[duty]
                    return try await CalendarAPI.post(
                        "duty", ["id": sid, "duty": duty.rawValue, "state": CalendarAPI.body(state)]
                    )
                }
            }
            if guestsChanged {
                var body: [String: Any] = ["id": sid, "add": Self.guestsBody(guestsAdded), "remove": guestsRemoved]
                if whole { body["scope"] = "series" }
                let reply = await self.part(
                    sent, "Couldn't change who's invited to “\(title)”", report, revert: putGuestsBack
                ) {
                    try await CalendarAPI.post("guests", body)
                }
                if let warning = reply?.warning { report(warning) }
            }
            self.save()
            self.refreshSoon()
        }
    }

    /// Whether `member` is a guest on an invite someone outside the family
    /// sent: its guest list is the organizer's, so the family can't change
    /// it, and going or not is the member's own answer to it.
    private func isOutsideInviteGuest(_ member: String, of event: CalEvent) -> Bool {
        guard CalendarRules.outsideOrganizer(event, family: board.family) != nil else { return false }
        let target = CalendarRules.hideTarget(event)
        return snapshot.events.contains { copy in
            CalendarRules.hideTarget(copy) == target
                && (copy.memberEmail == member || CalendarRules.guestAnswer(member, in: copy) != nil)
        }
    }

    /// `member`'s answer to the invite, on every copy of it here.
    private func setGuestAnswer(_ member: String, _ answer: InviteAnswer, on event: CalEvent) {
        let target = CalendarRules.hideTarget(event)
        batch {
            for copy in snapshot.events where CalendarRules.hideTarget(copy) == target {
                mutate(copy.id) { e in
                    guard let at = e.guests?.firstIndex(where: { $0.email.caseInsensitiveCompare(member) == .orderedSame })
                    else { return }
                    e.guests?[at].responseStatus = answer.rawValue
                }
            }
        }
    }

    /// Record the card's ✓ (or a drag) as the save from what it is now
    /// back to what it was: undone, the event is as it was before, and that
    /// save is recorded the other way, as the redo.
    private func recordEdit(_ save: CardSave, report: @escaping (String) -> Void) {
        guard let event = save.event, save.before != save.after else { return }
        let id = event.id
        var back = CardSave(event: nil, before: save.after, after: save.before, series: save.series)
        // TeamSnap takes no "no reply": an RSVP made stays made.
        if back.after.rsvp == .noReply { back.after.rsvp = back.before.rsvp }
        let title = save.after.event.title
        record(Self.editName(save)) { store in
            guard let now = store.resolve(id) else { return store.cantUndo(title, report) }
            back.event = now
            store.save(back, report: report)
        }
    }

    /// "Move “Dentist”" for a drag, "Rename “Dentist”", else "Edit “Dentist”".
    static func editName(_ save: CardSave) -> String {
        let (was, now) = (save.before, save.after)
        let title = quoted(now.event.title.isEmpty ? was.event.title : now.event.title)
        var timed = was
        timed.event.start = now.event.start
        timed.event.end = now.event.end
        if timed == now {
            let length = { (d: CardDraft) in d.event.end.timeIntervalSince(d.event.start) }
            return length(was) == length(now) ? "Move \(title)" : "Change the Time of \(title)"
        }
        var titled = was
        titled.event.title = now.event.title
        if titled == now { return "Rename \(quoted(was.event.title))" }
        if was.event.memberEmail != now.event.memberEmail { return "Move \(title) to Another Calendar" }
        return "Edit \(title)"
    }

    private static func guestsBody(_ guests: [GoogleGuest]) -> [[String: Any]] {
        guests.map { ["email": $0.email, "name": $0.displayName as Any? ?? NSNull()] }
    }

    /// Whether a save's parts are still worth sending: once one finds the
    /// phone offline, the rest are put back without asking.
    private final class Sent {
        var offline = false
    }

    /// Send one part of a save that's already on screen. If it doesn't go
    /// through it's put back and `report` hears why; offline is said once.
    @discardableResult
    private func part(
        _ sent: Sent, _ failed: String, _ report: (String) -> Void,
        revert: () -> Void, _ request: () async throws -> CalendarAPI.Reply
    ) async -> CalendarAPI.Reply? {
        guard !sent.offline else {
            revert()
            return nil
        }
        do {
            return try await request()
        } catch {
            revert()
            sent.offline = error as? CalendarProblem == .offline
            report("\(failed): \(error.localizedDescription)")
            return nil
        }
    }

    /// Swap an event Google made itself for an ordinary copy that can be
    /// changed (the website makes the copy and deletes the original), then
    /// make the edit that was refused, if there was one.
    func convert(_ conversion: Conversion, report: @escaping (String) -> Void) {
        let event = conversion.event
        if isDemo {
            mutate(event.id) { $0.externalID = nil }
            if var save = conversion.save, let now = snapshot.events.first(where: { $0.id == event.id }) {
                save.event = now
                self.save(save, report: report)
            }
            return
        }
        sending += 1
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await CalendarAPI.post("convert", ["id": await self.id(event)])
                self.sending -= 1
                if let save = conversion.save {
                    self.save(save, report: report)
                } else {
                    self.refreshSoon()
                }
            } catch {
                self.sending -= 1
                report("“\(event.title)” couldn't be replaced: \(error.localizedDescription)")
            }
        }
    }

    /// Whether a deleted event can be made again, as the family's own: one
    /// that can be edited here, organized in the family. An invite from
    /// someone else made again would be ours, not theirs.
    private func canRemake(_ event: CalEvent) -> Bool {
        guard board.isEditable(event), !event.isSchool else { return false }
        guard let organizer = event.organizerEmail?.lowercased() else { return true }
        return organizer == event.memberEmail.lowercased() || snapshot.members.contains { $0.email.lowercased() == organizer }
    }

    /// A deleted event as the card would make it: its fields, who's going
    /// and driving, its guests, its star, and how it repeats (`repeating`:
    /// the whole series is going, so it's made again as one).
    private func remakeDraft(_ event: CalEvent, repeating: Bool) -> CardDraft {
        var again = CardDraft(
            event: draft(for: event), going: snapshot.going[event.id] ?? [], duties: snapshot.duties[event.id] ?? [:]
        )
        again.guests = board.outsideGuests(event)
        again.starred = isStarred(event)
        if repeating { again.repeats = event.rrule.map { CalendarRules.repeats(from: $0) } }
        return again
    }

    /// In the demo, the made-up flight stands in for an event Google made.
    private static func isDemoGoogleMade(_ event: CalEvent) -> Bool {
        event.externalID?.hasPrefix("gmail:") == true
    }

    /// Whether deleting `event` asks first, rather than going at once with
    /// Undo to take it back: it repeats (this one or all of them?), Undo
    /// can't make it again (someone else's invite), or people from outside
    /// the family are invited (Google tells them it's off, and making it
    /// again would invite them all over again).
    func deleteAsks(_ event: CalEvent) -> Bool {
        CalendarRules.repeats(event) || !canRemake(event) || !board.outsideGuests(event).isEmpty
    }

    /// Delete an event, or with `series` every occurrence of the repeating
    /// event it's one of, past and to come. Returns the Edit menu's name for
    /// the step that takes it back ("Delete “Dentist”"), or nil when it
    /// can't be.
    @discardableResult
    func delete(_ event: CalEvent, series: Bool = false, report: @escaping (String) -> Void) -> String? {
        let taken = series ? CalendarRules.series(of: event, in: snapshot.events) : [event]
        let gone = Set(taken.map(\.id))
        var step: String?
        if canRemake(event) {
            // Taken back by making it again, from its first occurrence here
            // when it's the whole series.
            let first = taken.min { $0.start < $1.start } ?? event
            let again = remakeDraft(first, repeating: series || !CalendarRules.repeats(event))
            let name = series && taken.count > 1 ? "Delete \(Self.quoted(event.title)) and Its Series" : "Delete \(Self.quoted(event.title))"
            record(name) { store in
                let made = store.saveNew(again, report: report)
                for id in gone { store.renamed[id] = made.id }
            }
            step = replaying ?? name
        }
        let isGone: (CalEvent) -> Bool = { gone.contains($0.id) || $0.driveSourceEventID.map(gone.contains) == true }
        let removed = snapshot.events.filter(isGone)
        snapshot.events.removeAll(where: isGone)
        for id in gone { provisional[id] = nil }
        guard !isDemo else { return step }
        sending += 1
        Task { [weak self] in
            guard let self else { return }
            defer { self.sending -= 1 }
            do {
                _ = try await CalendarAPI.post("delete", ["id": await self.id(event), "series": series])
                self.save()
                self.refreshSoon()
            } catch {
                self.snapshot.events += removed
                report("“\(event.title)” \(series ? "and its series weren't" : "wasn't") deleted: \(error.localizedDescription)")
            }
        }
        return step
    }

    // MARK: Hiding

    // A hide is the member's own and needs none of the website's rules or
    // keys, so it's written straight to Supabase under their sign-in, the one
    // change that doesn't go through the website.

    /// What the member has hidden, for the list in Settings: every hidden
    /// series, then the single events still to come.
    var hides: [EventHide] {
        let recent = Date().addingTimeInterval(-2 * 86_400)
        let series = snapshot.hides.filter { $0.scope == .series }
        let events = snapshot.hides
            .filter { $0.scope == .event && ($0.start ?? .distantFuture) >= recent }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        return series.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending } + events
    }

    /// Hide an event from this member's view, or with `series` every
    /// occurrence of the repeating event it's one of. Returns the hide, for
    /// undoing.
    @discardableResult
    func hide(_ event: CalEvent, series: Bool, report: @escaping (String) -> Void) -> EventHide? {
        let whole = series && CalendarRules.repeats(event)
        guard !event.isDrive, let target = whole ? event.recurringEventID : CalendarRules.hideTarget(event) else { return nil }
        let scope: EventHide.Scope = whole ? .series : .event
        if let already = snapshot.hides.first(where: { $0.scope == scope && $0.target == target }) { return already }
        let hide = EventHide(
            scope: scope, target: target, title: event.title, ownerEmail: event.memberEmail,
            // An all-day event is stored at midnight UTC, the evening before
            // here: the hide keeps noon on its day, so the list reads right.
            start: whole ? nil : event.allDay ? CalendarRules.day(of: event).at(minutes: 12 * 60) : event.start,
            rrule: whole ? event.rrule : nil
        )
        rehide([hide], report: report)
        return hide
    }

    /// Hides put (back) in place: a hide just made, or ones shown again
    /// and hidden once more by an undo.
    private func rehide(_ hides: [EventHide], report: @escaping (String) -> Void) {
        let ids = Set(snapshot.hides.map(\.id))
        let hides = hides.filter { !ids.contains($0.id) }
        guard let first = hides.first else { return }
        snapshot.hides += hides
        let gone = Set(hides.map(\.id))
        record(hides.count == 1 ? "Hide \(Self.quoted(first.title))" : "Hide \(hides.count) Events") { store in
            store.unhide(hides, report: report)
        }
        write(revert: { self.snapshot.hides.removeAll { gone.contains($0.id) } }, failed: {
            report("“\(first.title)” wasn't hidden: \($0)")
        }) {
            try await self.db.from("calendar_event_hides").insert(hides).execute()
        }
    }

    /// Show again what a hide took away.
    func unhide(_ hides: [EventHide], report: @escaping (String) -> Void) {
        let ids = Set(hides.map(\.id))
        let removed = snapshot.hides.filter { ids.contains($0.id) }
        guard !removed.isEmpty else { return }
        snapshot.hides.removeAll { ids.contains($0.id) }
        record(removed.count == 1 ? "Show \(Self.quoted(removed[0].title))" : "Show \(removed.count) Events") { store in
            store.rehide(removed, report: report)
        }
        write(revert: { self.snapshot.hides += removed }, failed: {
            report("“\(removed[0].title)” is still hidden: \($0)")
        }) {
            try await self.db.from("calendar_event_hides")
                .delete()
                .in("id", values: ids.map { $0.uuidString.lowercased() })
                .execute()
        }
    }

    // MARK: Waiting on an answer

    // The sidebar's lists: invites to answer, TeamSnap RSVPs, and clashes.
    // Each answer shows at once and is put back if it doesn't go through.

    /// The member's answer to a Google invite, sent to Google by the website
    /// (which tells the organizer). `series` answers every occurrence of a
    /// repeating one that's still waiting; one already answered keeps its
    /// answer, as on Google.
    func answer(_ item: EventItem, _ answer: InviteAnswer, series: Bool = false, report: @escaping (String) -> Void) {
        guard let me else { return }
        let target = CalendarRules.hideTarget(item.event)
        let seriesID = series && CalendarRules.repeats(item.event) ? item.event.recurringEventID : nil
        let copies = snapshot.events.filter { e in
            if let seriesID, e.recurringEventID == seriesID {
                return CalendarRules.hideTarget(e) == target || CalendarRules.guestAnswer(me, in: e) == "needsAction"
            }
            return CalendarRules.hideTarget(e) == target
        }
        func set(_ status: (CalEvent) -> String?) {
            batch {
                for copy in copies {
                    mutate(copy.id) { e in
                        guard let at = e.guests?.firstIndex(where: { $0.email.caseInsensitiveCompare(me) == .orderedSame }),
                              let now = status(copy) else { return }
                        e.guests?[at].responseStatus = now
                    }
                }
            }
        }
        set { _ in answer.rawValue }
        send(item.event, "Your answer to “\(item.event.title)” wasn't sent", report, revert: {
            set { CalendarRules.guestAnswer(me, in: $0) }
        }) { sid in
            var body: [String: Any] = ["id": sid, "status": answer.rawValue]
            if seriesID != nil { body["scope"] = "series" }
            return try await CalendarAPI.post("respond", body)
        }
    }

    /// A kid's TeamSnap RSVP. A no is the kid not going, as the website has it.
    func rsvp(_ item: EventItem, _ answer: TeamsnapRsvp, report: @escaping (String) -> Void) {
        rsvp(item.event, answer, report: report)
    }

    private func rsvp(_ row: CalEvent, _ answer: TeamsnapRsvp, report: @escaping (String) -> Void) {
        // TeamSnap takes no "no reply": only an answer changed can be taken back.
        if let was = row.teamsnapRsvp, was != .noReply, was != answer {
            record("RSVP to \(Self.quoted(row.title))") { store in
                guard let now = store.resolve(row.id) else { return store.cantUndo(row.title, report) }
                store.rsvp(now, was, report: report)
            }
        }
        let isKids = board.member(row.memberEmail)?.role == .kid
        mutate(row.id) {
            $0.teamsnapRsvp = answer
            if isKids { $0.ownerNotGoing = answer == .notGoing }
        }
        send(row, "The RSVP for “\(row.title)” wasn't sent", report, revert: {
            self.mutate(row.id) {
                $0.teamsnapRsvp = row.teamsnapRsvp
                $0.ownerNotGoing = row.ownerNotGoing
            }
        }) { sid in
            try await CalendarAPI.post("rsvp", ["id": sid, "status": answer.rawValue])
        }
    }

    /// Two events that clash on purpose: the family's, so they stop warning
    /// on every device until one of them moves.
    func keep(_ pair: ConflictPair, report: @escaping (String) -> Void) {
        guard let x = board.rows[pair.a] ?? snapshot.events.first(where: { $0.id == pair.a }),
              let y = board.rows[pair.b] ?? snapshot.events.first(where: { $0.id == pair.b }) else { return }
        let (nx, ny) = (CalendarRules.conflictName(x), CalendarRules.conflictName(y))
        let (a, b) = nx < ny ? (x, y) : (y, x)
        let keep = ConflictKeep(
            memberEmail: pair.member, a: CalendarRules.conflictName(a), b: CalendarRules.conflictName(b),
            aStart: a.start, bStart: b.start, createdBy: me
        )
        board.conflictPairs.removeAll { $0 == pair }
        board.travelPlan.tight.removeAll { $0.pair == pair }
        rekeep(keep, names: "“\(x.title)” and “\(y.title)”", report: report)
    }

    /// A pair kept (again): "Keep Both".
    private func rekeep(_ keep: ConflictKeep, names: String, report: @escaping (String) -> Void) {
        guard !snapshot.keeps.contains(where: { $0.id == keep.id }) else { return }
        snapshot.keeps.append(keep)
        record("Keep Both") { $0.unkeep(keep, names: names, report: report) }
        write(revert: { self.snapshot.keeps.removeAll { $0.id == keep.id } }, failed: {
            report("\(names) will still warn: \($0)")
        }) {
            try await self.db.from("calendar_conflict_keeps").insert(keep).execute()
        }
    }

    /// "Keep Both" taken back: the pair warns again.
    private func unkeep(_ keep: ConflictKeep, names: String, report: @escaping (String) -> Void) {
        guard snapshot.keeps.contains(where: { $0.id == keep.id }) else { return }
        snapshot.keeps.removeAll { $0.id == keep.id }
        record("Keep Both") { $0.rekeep(keep, names: names, report: report) }
        write(revert: { self.snapshot.keeps.append(keep) }, failed: {
            report("\(names) are still kept: \($0)")
        }) {
            try await self.db.from("calendar_conflict_keeps").delete().eq("id", value: keep.id.uuidString.lowercased()).execute()
        }
    }

    private func fetchKeeps() async throws -> [ConflictKeep] {
        try await db.from("calendar_conflict_keeps").select(ConflictKeep.columns).execute().value
    }

    /// Send one change to `event` that's already on screen; put it back and
    /// say why if it doesn't go through. `request` is given the event's id.
    private func send(
        _ event: CalEvent, _ failed: String, _ report: @escaping (String) -> Void, revert: @escaping () -> Void,
        _ request: @escaping (String) async throws -> CalendarAPI.Reply
    ) {
        guard !isDemo else { return }
        sending += 1
        Task { [weak self] in
            guard let self else { return }
            defer { self.sending -= 1 }
            let sid = await self.id(event)
            // A warning is something to know though it went through: an
            // invite cancelled in Google comes off the calendar instead.
            let reply = await self.part(Sent(), failed, report, revert: revert) { try await request(sid) }
            if let warning = reply?.warning { report(warning) }
            self.save()
            self.refreshSoon()
        }
    }

    // MARK: Stars

    // A star, like a hide, is the member's own: written straight to Supabase
    // under their sign-in, shown at once and put back if it fails.

    /// The events the member has starred, by name.
    var starNames: Set<String> { Stars.names(of: snapshot.stars) }

    /// Whether the event (a drive's own event, for a drive) is starred.
    func isStarred(_ item: EventItem) -> Bool { isStarred(board.opened(item).event) }

    func isStarred(_ event: CalEvent) -> Bool {
        let names = starNames
        if Stars.isStarred(event, starred: names) { return true }
        // Made here a moment ago: its star is under the website's id for it.
        return serverIDs[event.id].map { names.contains($0.uuidString.lowercased()) } ?? false
    }

    func isStarred(_ trip: Trip) -> Bool { Stars.isStarred(trip, me: me, stars: snapshot.stars) }

    /// The sidebar's list of what's starred.
    func starredList(now: Date = Date(), today: Day = .today()) -> [StarredEntry] {
        board.starred(names: starNames, isStarred: { self.isStarred($0) }, now: now, today: today)
    }

    /// Star the event, or take its star away.
    func toggleStar(_ item: EventItem, report: @escaping (String) -> Void) {
        let event = board.opened(item).event
        guard !event.isDrive else { return }
        setStarred(event, !isStarred(event), report: report)
    }

    private func setStarred(_ event: CalEvent, _ on: Bool, report: @escaping (String) -> Void) {
        guard isStarred(event) != on else { return }
        if on { star(event, report: report) } else { unstar(event, report: report) }
        record("\(on ? "Star" : "Unstar") \(Self.quoted(event.title))") { store in
            guard let now = store.resolve(event.id) else { return store.cantUndo(event.title, report) }
            store.setStarred(now, !on, report: report)
        }
    }

    /// One occurrence only, of a repeating event: its own Google id. A new
    /// event's star waits for the website's id for it.
    private func star(_ event: CalEvent, report: @escaping (String) -> Void) {
        let star = EventStar(target: CalendarRules.hideTarget(event))
        snapshot.stars.append(star)
        let making = creating[event.id]
        write(revert: { self.snapshot.stars.removeAll { $0.id == star.id } }, failed: {
            report("“\(event.title)” wasn't starred: \($0)")
        }) {
            var row = star
            if let making {
                // Not made after all: the event is gone, and its star with it.
                guard let real = await making.value else {
                    self.snapshot.stars.removeAll { $0.id == star.id }
                    return
                }
                row.target = real.uuidString.lowercased()
                if let at = self.snapshot.stars.firstIndex(where: { $0.id == star.id }) {
                    self.snapshot.stars[at].target = row.target
                }
            }
            try await self.db.from("calendar_stars").insert(row).execute()
        }
    }

    private func unstar(_ event: CalEvent, report: @escaping (String) -> Void) {
        var names = Set(Stars.names(event))
        if let real = serverIDs[event.id] { names.insert(real.uuidString.lowercased()) }
        let removed = snapshot.stars.filter { $0.target.map(names.contains) ?? false }
        guard !removed.isEmpty else { return }
        let ids = Set(removed.map(\.id))
        snapshot.stars.removeAll { ids.contains($0.id) }
        write(revert: { self.snapshot.stars += removed }, failed: {
            report("“\(event.title)” is still starred: \($0)")
        }) {
            try await self.db.from("calendar_stars")
                .delete()
                .in("id", values: ids.map { $0.uuidString.lowercased() })
                .execute()
        }
    }

    /// Star a trip, or unstar it, for this member: it sticks, whoever's going.
    func setStar(_ trip: Trip, _ on: Bool, report: @escaping (String) -> Void) {
        let before = snapshot.stars
        defer {
            if snapshot.stars != before {
                record("\(on ? "Star" : "Unstar") \(Self.quoted(trip.name))") { $0.setStar(trip, !on, report: report) }
            }
        }
        let failed: (String) -> Void = { report("“\(trip.name)” \(on ? "wasn't starred" : "is still starred"): \($0)") }
        if let at = snapshot.stars.firstIndex(where: { $0.tripID == trip.id }) {
            guard snapshot.stars[at].starred != on else { return }
            snapshot.stars[at].starred = on
            let id = snapshot.stars[at].id
            write(revert: { self.snapshot.stars = before }, failed: failed) {
                try await self.db.from("calendar_stars")
                    .update(["starred": on])
                    .eq("id", value: id.uuidString.lowercased())
                    .execute()
            }
        } else {
            guard isStarred(trip) != on else { return }
            let star = EventStar(tripID: trip.id, starred: on)
            snapshot.stars.append(star)
            write(revert: { self.snapshot.stars = before }, failed: failed) {
                try await self.db.from("calendar_stars").insert(star).execute()
            }
        }
    }

    private func fetchStars() async throws -> [EventStar] {
        try await db.from("calendar_stars").select(EventStar.columns).execute().value
    }

    /// A star made with a new event is under its row's id; once the event
    /// has a Google id, that's the name that lasts a re-sync. A second star
    /// on the same event is dropped.
    private func settleStars() {
        let moves = Stars.settled(snapshot.stars, events: snapshot.events)
        guard !isDemo, !moves.isEmpty else { return }
        let before = snapshot.stars
        let held = Set(before.compactMap(\.target))
        batch {
            for (star, name) in moves {
                if held.contains(name) {
                    snapshot.stars.removeAll { $0.id == star.id }
                } else if let at = snapshot.stars.firstIndex(where: { $0.id == star.id }) {
                    snapshot.stars[at].target = name
                }
            }
        }
        write(revert: { self.snapshot.stars = before }, failed: { _ in }) {
            for (star, name) in moves {
                let row = self.db.from("calendar_stars")
                if held.contains(name) {
                    try await row.delete().eq("id", value: star.id.uuidString.lowercased()).execute()
                } else {
                    try await row.update(["target": name]).eq("id", value: star.id.uuidString.lowercased()).execute()
                }
            }
        }
    }

    // MARK: Flags

    // A flag, like a star, is the member's own: written straight to Supabase
    // under their sign-in, shown at once and put back if it fails.

    /// Whether the event (a drive's own event, for a drive) is flagged.
    func isFlagged(_ item: EventItem) -> Bool { isFlagged(board.opened(item).event) }

    func isFlagged(_ event: CalEvent) -> Bool {
        let names = Flags.names(of: snapshot.flags)
        if Flags.isFlagged(event, flagged: names) { return true }
        // Made here a moment ago: its flag is under the website's id for it.
        return serverIDs[event.id].map { names.contains($0.uuidString.lowercased()) } ?? false
    }

    /// The Conflicts list: clashes in the next 30 days, and what's flagged.
    func conflictList(now: Date = Date(), today: Day = .today()) -> [ConflictEntry] {
        guard let me else { return [] }
        return board.conflictList(me: me, now: now, today: today)
    }

    /// Flag the event, or take its flag away.
    func toggleFlag(_ item: EventItem, report: @escaping (String) -> Void) {
        let event = board.opened(item).event
        guard !event.isDrive else { return }
        setFlagged(event, !isFlagged(event), report: report)
    }

    private func setFlagged(_ event: CalEvent, _ on: Bool, report: @escaping (String) -> Void) {
        guard isFlagged(event) != on else { return }
        if on { flag(event, report: report) } else { unflag(event, report: report) }
        record("\(on ? "Flag" : "Unflag") \(Self.quoted(event.title))") { store in
            guard let now = store.resolve(event.id) else { return store.cantUndo(event.title, report) }
            store.setFlagged(now, !on, report: report)
        }
    }

    /// The flags as they are now, on the board at once.
    private func showFlags() { board.markFlags(Flags.names(of: snapshot.flags)) }

    /// One occurrence only, of a repeating event: its own Google id. A new
    /// event's flag waits for the website's id for it.
    private func flag(_ event: CalEvent, report: @escaping (String) -> Void) {
        let flag = EventFlag(target: CalendarRules.hideTarget(event))
        snapshot.flags.append(flag)
        showFlags()
        let making = creating[event.id]
        write(revert: {
            self.snapshot.flags.removeAll { $0.id == flag.id }
            self.showFlags()
        }, failed: {
            report("“\(event.title)” wasn't flagged: \($0)")
        }) {
            var row = flag
            if let making {
                guard let real = await making.value else {
                    self.snapshot.flags.removeAll { $0.id == flag.id }
                    return
                }
                row.target = real.uuidString.lowercased()
                if let at = self.snapshot.flags.firstIndex(where: { $0.id == flag.id }) {
                    self.snapshot.flags[at].target = row.target
                }
            }
            try await self.db.from("calendar_flags").insert(row).execute()
        }
    }

    private func unflag(_ event: CalEvent, report: @escaping (String) -> Void) {
        var names = Set(Stars.names(event))
        if let real = serverIDs[event.id] { names.insert(real.uuidString.lowercased()) }
        let removed = snapshot.flags.filter { names.contains($0.target) }
        guard !removed.isEmpty else { return }
        let ids = Set(removed.map(\.id))
        snapshot.flags.removeAll { ids.contains($0.id) }
        showFlags()
        write(revert: {
            self.snapshot.flags += removed
            self.showFlags()
        }, failed: {
            report("“\(event.title)” is still flagged: \($0)")
        }) {
            try await self.db.from("calendar_flags")
                .delete()
                .in("id", values: ids.map { $0.uuidString.lowercased() })
                .execute()
        }
    }

    private func fetchFlags() async throws -> [EventFlag] {
        try await db.from("calendar_flags").select(EventFlag.columns).execute().value
    }

    // MARK: Icons

    // An icon is the family's, as a trip is: written straight to Supabase,
    // shown at once and put back if it fails. Nothing stored is the guess
    // from the title.

    /// A trip's icon: the one picked, else the guess from its name.
    func icon(of trip: Trip) -> IconChoice? { Icons.icon(of: trip) }

    /// The id picked for an event (a drive's own event, for a drive), nil
    /// for its guess.
    func pickedIcon(_ item: EventItem) -> String? {
        // Made here a moment ago, its icon is under the website's id for it.
        pickedIcon(board.opened(item).event)
    }

    /// An event's icon: the one picked, else the guess from its title.
    func icon(of item: EventItem) -> IconChoice? {
        Icons.icon(stored: pickedIcon(item), title: board.opened(item).event.title)
    }

    /// Pick a trip's icon, or (nil) go back to the guess.
    func setIcon(_ icon: String?, of trip: Trip, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        guard let current = before.first(where: { $0.id == trip.id }), current.icon != icon else { return }
        let was = current.icon
        mutateTrip(trip.id) { $0.icon = icon }
        record("Change the Icon of \(Self.quoted(trip.name))") { $0.setIcon(was, of: trip, report: report) }
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(trip.name)” kept its icon: \($0)") }) {
            if let icon {
                try await self.db.from("calendar_trips")
                    .update(["icon": icon])
                    .eq("id", value: trip.id.uuidString.lowercased())
                    .execute()
            } else {
                try await self.clearTripIcon(trip.id)
            }
        }
    }

    private func clearTripIcon(_ id: UUID) async throws {
        let none: [String: String?] = ["icon": nil]
        try await db.from("calendar_trips").update(none).eq("id", value: id.uuidString.lowercased()).execute()
    }

    // MARK: School

    var schools: [School] { snapshot.schools }

    /// A day as School's popover shows it; nil when it isn't a school day or
    /// a day off from one.
    func schoolDay(_ day: Day) -> SchoolDay? {
        Schools.day(day, schools: snapshot.schools, events: snapshot.events, duties: snapshot.duties)
    }

    /// The school day a drive block is for, and which drive it is: a school
    /// drive opens the day's School popover, not the event card.
    func schoolDrive(_ id: UUID?) -> (day: SchoolDay, duty: DutyKind)? {
        guard let id, let drive = board.rows[id], let source = drive.driveSourceEventID,
              let row = board.rows[source], row.isSchool, let iso = row.schoolDay, let day = Day(iso: iso),
              let school = schoolDay(day) else { return nil }
        return (school, drive.driveDuty ?? .dropoff)
    }

    /// The School tab's first draft: what's there now, else a seed from the
    /// kids' repeating "School" events, with those series to retire.
    func schoolDraft() -> (school: School, retire: [String]) {
        if let school = snapshot.schools.first { return (school, []) }
        return Schools.seed(events: snapshot.events, weekly: snapshot.weekly, members: snapshot.members)
    }

    /// Save School's settings. Not shown until the website has made the days.
    func saveSchool(_ school: School, retire: [String], report: @escaping (String) -> Void, done: @escaping (Bool) -> Void) {
        guard !isDemo else { return done(false) }
        sending += 1
        Task { [weak self] in
            do {
                _ = try await CalendarAPI.post("school-save", ["school": school.body, "retire": retire])
                self?.sending -= 1
                done(true)
                await self?.refresh()
            } catch {
                self?.sending -= 1
                report("School wasn't saved: \(error is URLError ? "you're offline." : error.localizedDescription)")
                done(false)
            }
        }
    }

    /// Change one school day, for some kids or all of them: shown at once,
    /// put back if the website says no.
    func setSchoolDay(_ change: SchoolDayChange, on day: SchoolDay, report: @escaping (String) -> Void) {
        guard let schoolID = day.school.id else { return }
        let (events, duties, schools) = (snapshot.events, snapshot.duties, snapshot.schools)
        let kids = Set(change.kids ?? day.school.kids)
        let rows = day.kids.filter { kids.contains($0.email) }.compactMap(\.eventID)
        let calendar = CalendarRules.familyCalendar
        batch {
            if let off = change.off, let at = snapshot.schools.firstIndex(where: { $0.id == schoolID }) {
                snapshot.schools[at].daysOff = off ? day.school.addingDayOff(day.day) : day.school.removingDayOff(day.day)
                if off { snapshot.events.removeAll { rows.contains($0.id) } }
            }
            for (duty, driver) in change.drivers {
                for id in rows {
                    switch driver {
                    case .plan: snapshot.duties[id]?[duty] = nil
                    case .state(let state):
                        snapshot.duties[id, default: [:]][duty] = state == day.school.planned(duty, on: day.day) ? nil : state
                    }
                }
            }
            for (duty, time) in change.times {
                let minutes: Int
                switch time {
                case .plan: minutes = day.plannedTime(duty)
                case .at(let m): minutes = m
                }
                let at = day.day.at(minutes: minutes, in: calendar)
                for id in rows {
                    mutate(id) { e in
                        if duty == .dropoff { e.start = at } else { e.end = at }
                    }
                }
            }
        }
        write(revert: {
            self.batch {
                self.snapshot.events = events
                self.snapshot.duties = duties
                self.snapshot.schools = schools
            }
        }, failed: { report("\(day.day.at(minutes: 12 * 60).formatted(.dateTime.weekday(.wide))) wasn't changed: \($0)") }) {
            var body: [String: Any] = ["schoolId": schoolID.uuidString.lowercased(), "day": day.day.description]
            body["change"] = change.body
            _ = try await CalendarAPI.post("school-day", body)
            self.refreshSoon()
        }
    }

    // MARK: Weekly drives

    /// The weekly drop-off and pick-up for this day of a repeating event.
    func weeklyDuties(for event: CalEvent) -> [DutyKind: DutyState] {
        WeeklyDuties.choices(for: event, in: snapshot.weekly)
    }

    /// Make `state` the drive on every day of the event's series that falls
    /// on its weekday, or (nil) stop that weekly choice. Days with a choice
    /// of their own keep it. Sent straight away, apart from the card's save.
    func setWeekly(_ duty: DutyKind, to state: DutyState?, on event: CalEvent, report: @escaping (String) -> Void) {
        guard WeeklyDuties.canRepeat(event) else { return }
        let (duties, weekly) = (snapshot.duties, snapshot.weekly)
        let old = weeklyDuties(for: event)[duty]
        guard old != state else { return }
        record("Change the \(duty.label) Every \(WeeklyDuties.name(WeeklyDuties.weekday(of: event.start)))") { store in
            guard let now = store.resolve(event.id) else { return store.cantUndo(event.title, report) }
            store.setWeekly(duty, to: old, on: now, report: report)
        }
        batch {
            snapshot.duties = WeeklyDuties.following(
                duties, events: snapshot.events, from: event, duty: duty, old: old, made: state != nil
            )
            snapshot.weekly = WeeklyDuties.setting(weekly, for: event, duty: duty, to: state)
        }
        let what = "every \(WeeklyDuties.name(WeeklyDuties.weekday(of: event.start)))"
        write(revert: {
            self.batch {
                self.snapshot.duties = duties
                self.snapshot.weekly = weekly
            }
        }, failed: { report("The \(duty.label.lowercased()) \(what) wasn't saved: \($0)") }) {
            let sid = await self.id(event)
            _ = try await CalendarAPI.post("duty-weekly", ["id": sid, "duty": duty.rawValue, "state": CalendarAPI.body(state)])
            self.refreshSoon()
        }
    }

    /// Pick an event's icon, or (nil) go back to the guess. One occurrence
    /// only, of a repeating event, as its star is. A new event's icon waits
    /// for the website's id for it.
    func setIcon(_ icon: String?, of item: EventItem, report: @escaping (String) -> Void) {
        setIcon(icon, of: board.opened(item).event, report: report)
    }

    private func pickedIcon(_ event: CalEvent) -> String? {
        if let stored = Icons.stored(for: event, in: snapshot.eventIcons) { return stored }
        return serverIDs[event.id].flatMap { snapshot.eventIcons[$0.uuidString.lowercased()] }
    }

    private func setIcon(_ icon: String?, of event: CalEvent, report: @escaping (String) -> Void) {
        let was = pickedIcon(event)
        guard !event.isDrive, was != icon else { return }
        record("Change the Icon of \(Self.quoted(event.title))") { store in
            guard let now = store.resolve(event.id) else { return store.cantUndo(event.title, report) }
            store.setIcon(was, of: now, report: report)
        }
        let before = snapshot.eventIcons
        var names = Set(Stars.names(event))
        if let real = serverIDs[event.id] { names.insert(real.uuidString.lowercased()) }
        let old = names.filter { before[$0] != nil }
        let name = CalendarRules.hideTarget(event)
        batch {
            for n in old { snapshot.eventIcons[n] = nil }
            if let icon { snapshot.eventIcons[name] = icon }
        }
        let making = creating[event.id]
        let by = me
        write(revert: { self.snapshot.eventIcons = before }, failed: { report("“\(event.title)” kept its icon: \($0)") }) {
            let table = self.db.from("calendar_event_icons")
            var target = name
            if let making, let icon {
                // Not made after all: the event is gone, and its icon with it.
                guard let real = await making.value else {
                    self.snapshot.eventIcons[name] = nil
                    return
                }
                target = real.uuidString.lowercased()
                var icons = self.snapshot.eventIcons
                icons[name] = nil
                icons[target] = icon
                self.snapshot.eventIcons = icons
            }
            let stale = old.subtracting([target])
            if !stale.isEmpty { try await table.delete().in("target", values: Array(stale)).execute() }
            if let icon {
                try await table.upsert(EventIconRow(target: target, icon: icon, updated_by_email: by)).execute()
            } else if old.contains(target) {
                try await table.delete().eq("target", value: target).execute()
            }
        }
    }

    private struct EventIconRow: Codable {
        var target: String
        var icon: String
        var updated_by_email: String?
    }

    /// Nothing comes before migration 00235 makes the table: every event
    /// has its guess.
    private func fetchEventIcons() async throws -> [String: String] {
        let rows: [EventIconRow] = try await db.from("calendar_event_icons").select("target, icon").execute().value
        return Dictionary(rows.map { ($0.target, $0.icon) }, uniquingKeysWith: { a, _ in a })
    }

    /// An icon picked for a new event is under its row's id; once the event
    /// has a Google id, that's the name that lasts a re-sync. One already
    /// under that name stays.
    private func settleIcons() {
        let moves = Icons.settled(snapshot.eventIcons, events: snapshot.events)
        guard !isDemo, !moves.isEmpty else { return }
        let before = snapshot.eventIcons
        let by = me
        var rows: [EventIconRow] = []
        var icons = snapshot.eventIcons
        for (from, to) in moves {
            guard let icon = icons[from] else { continue }
            icons[from] = nil
            if icons[to] == nil {
                icons[to] = icon
                rows.append(EventIconRow(target: to, icon: icon, updated_by_email: by))
            }
        }
        snapshot.eventIcons = icons
        write(revert: { self.snapshot.eventIcons = before }, failed: { _ in }) {
            let table = self.db.from("calendar_event_icons")
            if !rows.isEmpty { try await table.upsert(rows).execute() }
            try await table.delete().in("target", values: moves.map(\.from)).execute()
        }
    }

    // MARK: Travel time

    // The member's own switch, and the family's times set by hand: written
    // straight to Supabase as stars and icons are, shown at once and put
    // back if it fails (migration 00241).

    var showTravel: Bool { snapshot.showTravel }

    func setShowTravel(_ on: Bool, report: @escaping (String) -> Void) {
        guard snapshot.showTravel != on else { return }
        snapshot.showTravel = on
        record("Turn Travel Time \(on ? "On" : "Off")") { $0.setShowTravel(!on, report: report) }
        write(revert: { self.snapshot.showTravel = !on }, failed: { report("Travel time is still \(on ? "off" : "on"): \($0)") }) {
            try await self.db.from("calendar_member_settings")
                .upsert(MemberSettingsRow(show_travel: on, updated_at: Instant.string(Date())), onConflict: "user_id")
                .execute()
        }
    }

    /// When to leave for an event, by the signed-in member's travel time
    /// to it; nil with none.
    func leaveBy(_ item: EventItem) -> Date? {
        guard let leg = board.travel(me, item.id)?.before else { return nil }
        return CalendarRules.blockStart(item.event).addingTimeInterval(-Double(leg.minutes) * 60)
    }

    /// "28 min drive": how long that drive is.
    func leaveDrive(_ item: EventItem) -> String? {
        board.travel(me, item.id)?.before.map { "\(Travel.length($0.minutes)) drive" }
    }

    /// An event's travel time: what's worked out, what's set by hand (0 is
    /// None), and whether it's only the drive there, for its menu and card.
    func travelTime(_ item: EventItem) -> (auto: Int?, set: Int?, atHome: Bool, oneWay: Bool) {
        let event = board.opened(item).event
        let home = snapshot.logistics.homeAddress
        let set = Travel.override(for: event, in: snapshot.travel)
        return (
            Travel.auto(event, homeAddress: home), set?.minutes,
            CalendarRules.isHome(event.location, homeAddress: home), set?.oneWay ?? false
        )
    }

    /// Set an event's travel time by hand (0 for None), or (nil) go back to
    /// what's worked out; which way it goes stays. A repeating event's is
    /// every occurrence's.
    func setTravel(_ minutes: Int?, for item: EventItem, report: @escaping (String) -> Void) {
        setTravel(minutes: minutes, oneWay: travelTime(item).oneWay, for: board.opened(item).event, report: report)
    }

    /// Make an event's travel only the drive there (or there and back again),
    /// whatever its time.
    func setTravelOneWay(_ oneWay: Bool, for item: EventItem, report: @escaping (String) -> Void) {
        setTravel(minutes: travelTime(item).set, oneWay: oneWay, for: board.opened(item).event, report: report)
    }

    private func setTravel(minutes: Int?, oneWay: Bool, for event: CalEvent, report: @escaping (String) -> Void) {
        guard Travel.applies(event) else { return }
        let was = Travel.override(for: event, in: snapshot.travel)
        let (scope, target) = Travel.scope(for: event)
        let before = snapshot.travel
        var after = before.filter { !($0.scope == scope && $0.target == target) }
        // An occurrence's own time would beat the series' just set.
        if scope == .series { after.removeAll { $0.scope == .event && $0.target == CalendarRules.hideTarget(event) } }
        // Nothing to keep: the worked-out time, there and back.
        let keeps = minutes != nil || oneWay
        if keeps { after.append(TravelOverride(scope: scope, target: target, minutes: minutes, oneWay: oneWay)) }
        guard after != before else { return }
        snapshot.travel = after
        record("Change the Travel Time of \(Self.quoted(event.title))") { store in
            guard let now = store.resolve(event.id) else { return store.cantUndo(event.title, report) }
            store.setTravel(minutes: was?.minutes, oneWay: was?.oneWay ?? false, for: now, report: report)
        }
        let own = CalendarRules.hideTarget(event)
        let by = me
        write(revert: { self.snapshot.travel = before }, failed: { report("“\(event.title)” kept its travel time: \($0)") }) {
            let table = self.db.from("calendar_event_travel")
            if scope == .series, before.contains(where: { $0.scope == .event && $0.target == own }) {
                try await table.delete().eq("scope", value: "event").eq("target", value: own).execute()
            }
            if keeps {
                let row = TravelRow(scope: scope.rawValue, target: target, minutes: minutes, one_way: oneWay, updated_by_email: by)
                try await table.upsert(row).execute()
            } else {
                try await table.delete().eq("scope", value: scope.rawValue).eq("target", value: target).execute()
            }
        }
    }

    private struct MemberSettingsRow: Codable {
        var show_travel: Bool
        var updated_at: String
    }

    private struct TravelRow: Encodable {
        var scope: String
        var target: String
        var minutes: Int?
        var one_way: Bool
        var updated_by_email: String?

        /// Every column, a nil minutes as null: an upsert leaves out a column
        /// that isn't there, which would keep the minutes set before.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(scope, forKey: .scope)
            try c.encode(target, forKey: .target)
            if let minutes { try c.encode(minutes, forKey: .minutes) } else { try c.encodeNil(forKey: .minutes) }
            try c.encode(one_way, forKey: .one_way)
            try c.encode(updated_by_email, forKey: .updated_by_email)
        }

        enum Keys: String, CodingKey {
            case scope, target, minutes, one_way, updated_by_email
        }
    }

    /// The member's own row; none is on.
    private func fetchShowTravel() async throws -> Bool {
        let rows: [MemberSettingsRow] = try await db.from("calendar_member_settings")
            .select("show_travel, updated_at").limit(1).execute().value
        return rows.first?.show_travel ?? true
    }

    /// Before migration 00242 there's no one_way: read without it, and
    /// every time is there and back.
    private func fetchTravel() async throws -> [TravelOverride] {
        do {
            return try await db.from("calendar_event_travel").select(TravelOverride.columns).execute().value
        } catch let error as PostgrestError where error.code == "42703" {
            return try await db.from("calendar_event_travel").select(TravelOverride.olderColumns).execute().value
        }
    }

    private func fetchLegs() async throws -> [DriveLeg] {
        try await db.from("calendar_drive_legs").select(DriveLeg.columns).execute().value
    }

    // MARK: Trips

    // A trip, like a hide, touches none of Google, TeamSnap or the drive
    // blocks, so it's written straight to Supabase under the member's
    // sign-in. Every change shows at once and is put back if it fails.

    /// Before migration 00235 there's no icon column: read without it
    /// (as `fetchEvents` does join_url), and every trip has its guess.
    private func fetchTrips() async throws -> [Trip] {
        do {
            return try await fetchTrips(columns: TripRows.TripRow.columns)
        } catch let error as PostgrestError where error.code == "42703" {
            return try await fetchTrips(columns: TripRows.TripRow.columns.replacingOccurrences(of: ", icon", with: ""))
        }
    }

    private func fetchTrips(columns: String) async throws -> [Trip] {
        let since = Day(Date().addingTimeInterval(-60 * 86_400), in: CalendarRules.utc).description
        let rows: [TripRows.TripRow] = try await db.from("calendar_trips")
            .select(columns)
            .gte("end_date", value: since)
            .order("start_date")
            .execute()
            .value
        var trips = rows.compactMap(\.trip)
        guard !trips.isEmpty else { return [] }
        let ids = trips.map { $0.id.uuidString.lowercased() }
        async let pieceRows: [TripRows.PieceRow] = db.from("calendar_trip_pieces")
            .select(TripRows.PieceRow.columns).in("trip_id", values: ids).execute().value
        async let itemRows: [TripRows.ItemRow] = db.from("calendar_trip_items")
            .select(TripRows.ItemRow.columns).in("trip_id", values: ids).order("position").execute().value
        let pieces = Dictionary(grouping: try await pieceRows.map(\.piece), by: \.tripID)
        let items = Dictionary(grouping: try await itemRows.map(\.item), by: \.tripID)
        for i in trips.indices {
            trips[i].pieces = (pieces[trips[i].id] ?? []).sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
            trips[i].items = items[trips[i].id] ?? []
        }
        return trips
    }

    private func fetchTripDismissals() async throws -> [String] {
        let rows: [TripRows.DismissalRow] = try await db.from("calendar_trip_dismissals").select("key").execute().value
        return rows.map(\.key)
    }

    private func mutateTrip(_ id: UUID, _ change: (inout Trip) -> Void) {
        guard let at = snapshot.trips.firstIndex(where: { $0.id == id }) else { return }
        change(&snapshot.trips[at])
    }

    /// Make a trip, with any pieces it starts with (a suggestion's flights and stays).
    func createTrip(_ trip: Trip, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        var trip = trip
        trip.createdBy = trip.createdBy ?? me
        guard !before.contains(where: { $0.id == trip.id }) else { return }
        snapshot.trips.append(trip)
        record("Add \(Self.quoted(trip.name))") { $0.deleteTrip(trip.id, report: report) }
        let row = TripRows.TripRow(trip)
        let pieces = trip.pieces.map(TripRows.PieceRow.init)
        let items = trip.items.map(TripRows.ItemRow.init)
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(trip.name)” wasn't saved: \($0)") }) {
            try await self.db.from("calendar_trips").insert(row).execute()
            if !pieces.isEmpty { try await self.db.from("calendar_trip_pieces").insert(pieces).execute() }
            if !items.isEmpty { try await self.db.from("calendar_trip_items").insert(items).execute() }
        }
    }

    /// The trip's own fields: name, dates, travelers, notes.
    func updateTrip(_ trip: Trip, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        if let was = before.first(where: { $0.id == trip.id }) {
            record("Edit \(Self.quoted(was.name))") { $0.updateTrip(was, report: report) }
        }
        mutateTrip(trip.id) { t in
            t.name = trip.name
            t.start = trip.start
            t.end = trip.end
            t.travelers = trip.travelers
            t.notes = trip.notes
            t.icon = trip.icon
        }
        let row = TripRows.TripRow(trip)
        // The row leaves out an icon that's nil, so going back to the guess
        // is said on its own.
        let clearIcon = trip.icon == nil && before.first { $0.id == trip.id }?.icon != nil
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(trip.name)” wasn't changed: \($0)") }) {
            try await self.db.from("calendar_trips").upsert(row).execute()
            if clearIcon { try await self.clearTripIcon(trip.id) }
        }
    }

    func deleteTrip(_ id: UUID, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        guard let trip = before.first(where: { $0.id == id }) else { return }
        snapshot.trips.removeAll { $0.id == id }
        // Made again whole, under its own id, with its pieces and its list.
        record("Delete \(Self.quoted(trip.name))") { $0.createTrip(trip, report: report) }
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(trip.name)” wasn't deleted: \($0)") }) {
            try await self.db.from("calendar_trips").delete().eq("id", value: id.uuidString.lowercased()).execute()
        }
    }

    /// Add a piece, or change one already there.
    func savePiece(_ piece: TripPiece, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        let was = before.first { $0.id == piece.tripID }?.pieces.first { $0.id == piece.id }
        guard was != piece else { return }
        record(was == nil ? "Add \(Self.quoted(piece.displayTitle))" : "Edit \(Self.quoted(piece.displayTitle))") { store in
            if let was { store.savePiece(was, report: report) } else { store.deletePiece(piece, report: report) }
        }
        mutateTrip(piece.tripID) { t in
            if let at = t.pieces.firstIndex(where: { $0.id == piece.id }) { t.pieces[at] = piece } else { t.pieces.append(piece) }
            t.pieces.sort { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        }
        let row = TripRows.PieceRow(piece)
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(piece.displayTitle)” wasn't saved: \($0)") }) {
            try await self.db.from("calendar_trip_pieces").upsert(row).execute()
        }
    }

    func savePieces(_ pieces: [TripPiece], report: @escaping (String) -> Void) {
        for piece in pieces { savePiece(piece, report: report) }
    }

    func deletePiece(_ piece: TripPiece, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        guard let was = before.first(where: { $0.id == piece.tripID })?.pieces.first(where: { $0.id == piece.id }) else { return }
        record("Remove \(Self.quoted(was.displayTitle))") { $0.savePiece(was, report: report) }
        mutateTrip(piece.tripID) { $0.pieces.removeAll { $0.id == piece.id } }
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(piece.displayTitle)” wasn't removed: \($0)") }) {
            try await self.db.from("calendar_trip_pieces").delete().eq("id", value: piece.id.uuidString.lowercased()).execute()
        }
    }

    func saveItem(_ item: TripItem, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        let was = before.first { $0.id == item.tripID }?.items.first { $0.id == item.id }
        guard was != item else { return }
        record(was == nil ? "Add \(Self.quoted(item.title))" : "Edit \(Self.quoted(item.title))") { store in
            if let was { store.saveItem(was, report: report) } else { store.deleteItem(item, report: report) }
        }
        mutateTrip(item.tripID) { t in
            if let at = t.items.firstIndex(where: { $0.id == item.id }) { t.items[at] = item } else { t.items.append(item) }
        }
        let row = TripRows.ItemRow(item)
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(item.title)” wasn't saved: \($0)") }) {
            try await self.db.from("calendar_trip_items").upsert(row).execute()
        }
    }

    func deleteItem(_ item: TripItem, report: @escaping (String) -> Void) {
        let before = snapshot.trips
        guard let was = before.first(where: { $0.id == item.tripID })?.items.first(where: { $0.id == item.id }) else { return }
        record("Remove \(Self.quoted(was.title))") { $0.saveItem(was, report: report) }
        mutateTrip(item.tripID) { $0.items.removeAll { $0.id == item.id } }
        write(revert: { self.snapshot.trips = before }, failed: { report("“\(item.title)” wasn't removed: \($0)") }) {
            try await self.db.from("calendar_trip_items").delete().eq("id", value: item.id.uuidString.lowercased()).execute()
        }
    }

    /// Say no to a suggested trip, for this member.
    /// A no to a suggestion: to everything it was suggested from, so none
    /// of it comes back as a suggestion of its own.
    func dismiss(_ suggestion: TripSuggestion, report: @escaping (String) -> Void) {
        dismiss(suggestion.keys.isEmpty ? [suggestion.key] : suggestion.keys, name: suggestion.name, report: report)
    }

    private func dismiss(_ keys: [String], name: String, report: @escaping (String) -> Void) {
        let keys = keys.filter { !snapshot.tripDismissals.contains($0) }
        guard !keys.isEmpty else { return }
        snapshot.tripDismissals.append(contentsOf: keys)
        record("Not a Trip") { $0.undismiss(keys, name: name, report: report) }
        let rows = keys.map { TripRows.DismissalRow(key: $0) }
        write(revert: { self.snapshot.tripDismissals.removeAll { keys.contains($0) } }, failed: {
            report("“\(name)” will be suggested again: \($0)")
        }) {
            try await self.db.from("calendar_trip_dismissals").insert(rows).execute()
        }
    }

    /// A "Not a Trip" taken back: it's suggested again.
    private func undismiss(_ keys: [String], name: String, report: @escaping (String) -> Void) {
        let keys = keys.filter { snapshot.tripDismissals.contains($0) }
        guard !keys.isEmpty else { return }
        snapshot.tripDismissals.removeAll { keys.contains($0) }
        record("Not a Trip") { $0.dismiss(keys, name: name, report: report) }
        write(revert: { self.snapshot.tripDismissals.append(contentsOf: keys) }, failed: {
            report("“\(name)” is still not a trip: \($0)")
        }) {
            try await self.db.from("calendar_trip_dismissals").delete().in("key", values: keys).execute()
        }
    }

    /// Make a suggested trip, its flights and stays attached and read, with
    /// the icon picked in its form (nil: the guess).
    @discardableResult
    func accept(_ suggestion: TripSuggestion, icon: String? = nil, report: @escaping (String) -> Void) -> Trip {
        var trip = suggestion.trip
        trip.createdBy = me
        trip.icon = icon
        let home = CalendarRules.familyZone
        trip.pieces = suggestion.eventIDs.compactMap { board.rows[$0] }.map { event in
            var piece = TripPrefill.piece(from: event, tripID: trip.id)
            piece.leg = TripPrefill.role(of: piece, in: trip, home: home)
            return piece
        }
        createTrip(trip, report: report)
        return trip
    }

    /// Send a hide, or the end of one, already shown; put it back if it
    /// didn't go through.
    private func write(
        revert: @escaping () -> Void, failed: @escaping (String) -> Void, _ request: @escaping () async throws -> Void
    ) {
        guard !isDemo else { return }
        sending += 1
        Task { [weak self] in
            do {
                try await request()
                self?.save()
            } catch {
                revert()
                failed(error is URLError ? "you're offline." : error.localizedDescription)
            }
            self?.sending -= 1
        }
    }

    /// Put an event in place of the one with its id.
    private func set(_ event: CalEvent) {
        if provisional[event.id] != nil { provisional[event.id] = event }
        mutate(event.id) { $0 = event }
    }

    private func applied(_ draft: EventDraft, to event: CalEvent) -> CalEvent {
        var e = event
        e.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let location = draft.location.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        e.location = location.isEmpty ? nil : location
        e.notes = notes.isEmpty ? nil : notes
        e.allDay = draft.allDay
        e.start = draft.allDay ? CalendarRules.allDayInstant(Day(draft.start)) : draft.start
        e.end = draft.allDay ? CalendarRules.allDayEnd(Day(draft.start), Day(draft.end)) : draft.end
        return e
    }

    /// Places for the location card, near home first. `session` is the
    /// card's own, the same from its first letter to its pick.
    func places(_ query: String, session: UUID) async -> [PlaceSuggestion] {
        guard !isDemo else { return DemoCalendar.places(query) }
        let body = ["query": query, "session": session.uuidString]
        return (try? await CalendarAPI.post("places", body, timeout: 15))?.suggestions ?? []
    }

    /// A picked place with its street number and zip, which the suggestion
    /// leaves out. Nil when it couldn't be looked up: what was picked stands.
    func fullAddress(of place: PlaceSuggestion, session: UUID) async -> String? {
        guard !isDemo else { return DemoCalendar.fullAddress(of: place) }
        let body = ["placeId": place.placeId, "label": place.label, "session": session.uuidString]
        return (try? await CalendarAPI.post("place", body, timeout: 10))?.location
    }
}
