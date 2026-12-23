import SwiftUI

// What the short daily habits share, Formulas and Times tables: minutes
// counted while their screens are open, a goal of so many a day, the card that
// shows it, and getting the day's total to the website.

/// Time spent on something, counted while any of its screens is open.
struct PracticeClock {
    /// The longest a stretch without touching anything counts for, so a phone
    /// put down with it open doesn't run up the day's minutes.
    static let idleMs = 90_000

    /// The screens that count, while they're open. More than one for a moment
    /// as one gives way to another.
    fileprivate(set) var holders: Set<UUID> = []
    /// When the time was last counted up to; nil while it isn't running.
    fileprivate(set) var mark: Date?

    /// Time since the last touch, as much of it as counts.
    fileprivate func pending(_ now: Date) -> Int {
        guard let mark else { return 0 }
        return min(max(0, Int(now.timeIntervalSince(mark) * 1000)), Self.idleMs)
    }

    /// A different person's store: nothing counted yet, the same screens open.
    mutating func restart() { mark = holders.isEmpty ? nil : .now }
}

@MainActor
protocol DailyPractice: AnyObject, Observable {
    var clock: PracticeClock { get set }
    /// The day's goal, in minutes.
    var dailyMinutes: Int { get }
    /// What counts, for the card: "Five minutes a day. …"
    var goalNote: String { get }
    var hasUnsent: Bool { get }
    /// A day's time so far on every device, as last kept.
    func kept(_ day: String) -> Int
    func add(_ ms: Int, to day: String)
    func save()
    func open(for owner: UUID)
    func send(_ store: ChatStore) async
}

extension DailyPractice {
    var dailyMs: Int { dailyMinutes * 60_000 }

    /// A screen that counts has come up.
    func begin(_ holder: UUID, at now: Date = .now) {
        count(to: now)
        clock.holders.insert(holder)
        clock.mark = now
    }

    func end(_ holder: UUID, at now: Date = .now) {
        guard clock.holders.contains(holder) else { return }
        count(to: now)
        clock.holders.remove(holder)
        clock.mark = clock.holders.isEmpty ? nil : now
        save()
    }

    /// They did something (an answer, a scroll, a card opened): the time up to now counts.
    func touch(at now: Date = .now) {
        guard clock.mark != nil else { return }
        count(to: now)
        save()
    }

    /// The app went to the background, or came back.
    func pause(at now: Date = .now) {
        guard clock.mark != nil else { return }
        count(to: now)
        clock.mark = nil
        save()
    }

    func resume(at now: Date = .now) {
        if !clock.holders.isEmpty, clock.mark == nil { clock.mark = now }
    }

    private func count(to now: Date) {
        let ms = clock.pending(now)
        if clock.mark != nil { clock.mark = now }
        if ms > 0 { add(ms, to: MathStore.day(now)) }
    }

    /// A day's time on every device, up to this moment if it's today.
    func ms(on day: String, at now: Date = .now) -> Int {
        kept(day) + (day == MathStore.day(now) ? clock.pending(now) : 0)
    }
}

/// Everything that counts minutes this way.
@MainActor
enum DailyPractices {
    static var all: [any DailyPractice] { [FormulasStore.shared, TimesStore.shared] }
}

extension ChatStore {
    /// Back in the app: any minutes that never got to the website go now.
    func practiceSendWaiting() async {
        guard !isDemo, let ownerID else { return }
        for practice in DailyPractices.all {
            practice.open(for: ownerID)
            if practice.hasUnsent { await practice.send(self) }
        }
        // And a practice test section taken with no connection.
        SectionStore.shared.open(for: ownerID)
        if SectionStore.shared.hasUnsent { await SectionStore.shared.sync(self) }
    }

    #if os(iOS)
    /// Leaving the app: the same, with the moment the system allows for it.
    func practiceSendLeaving() {
        for practice in DailyPractices.all { practice.pause() }
        let waiting = DailyPractices.all.filter(\.hasUnsent)
        guard !isDemo, !waiting.isEmpty else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        func finish() {
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask { finish() }
        Task {
            for practice in waiting { await practice.send(self) }
            finish()
        }
    }
    #endif
}

// MARK: - Its views

/// Today's minutes against the goal, and the week's.
struct PracticeTodayCard: View {
    let practice: any DailyPractice

    var body: some View {
        let today = MathStore.day()
        let ms = practice.ms(on: today)
        let done = ms >= practice.dailyMs
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(.title2.weight(.bold))
                Spacer()
                Text("\(VocabRules.clock(ms)) of \(VocabRules.clock(practice.dailyMs))")
                    .font(.title3.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(done ? VocabLook.rightText : .secondary)
            }
            ProgressView(value: min(1, Double(ms) / Double(practice.dailyMs)))
                .tint(done ? VocabLook.right : TuttlesLook.accent)
                .accessibilityHidden(true)
            Text(done ? "Your five minutes are done." : practice.goalNote)
                .font(.subheadline)
                .foregroundStyle(done ? VocabLook.rightText : .secondary)
            HStack(spacing: 0) {
                ForEach((0..<7).map { VocabDay.add(today, $0 - 6) }, id: \.self) { day in
                    let spent = practice.ms(on: day)
                    VStack(spacing: 5) {
                        Image(systemName: spent >= practice.dailyMs ? "checkmark.circle.fill" : spent > 0 ? "circle.bottomhalf.filled" : "circle")
                            .font(.title3)
                            .foregroundStyle(spent >= practice.dailyMs ? VocabLook.right : .secondary)
                        Text(DashboardDates.date(day).formatted(.dateTime.weekday(.narrow)))
                            .font(.caption.weight(day == today ? .bold : .regular))
                            .foregroundStyle(day == today ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(DashboardDates.date(day).formatted(.dateTime.weekday(.wide))), \(DashboardSubject.minutes(spent)) minutes")
                }
            }
            .padding(.top, 4)
        }
        .padding(20)
        .vocabGlass(radius: 24)
    }
}

/// Counts the time a screen is open.
struct PracticeClocked: ViewModifier {
    let practice: any DailyPractice
    @State private var id = UUID()
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onAppear { practice.begin(id) }
            .onDisappear { practice.end(id) }
            .onChange(of: phase) { _, phase in
                if phase == .active { practice.resume() } else { practice.pause() }
            }
    }
}

/// Today's time, running, green once the goal is met.
struct PracticeClockLabel: View {
    let practice: any DailyPractice

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let ms = practice.ms(on: MathStore.day(context.date), at: context.date)
            let done = ms >= practice.dailyMs
            HStack(spacing: 4) {
                Image(systemName: done ? "checkmark.circle.fill" : "clock")
                Text(VocabRules.clock(ms)).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(done ? VocabLook.rightText : .secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today, \(DashboardSubject.minutes(ms)) of \(practice.dailyMinutes) minutes")
        }
        .fixedSize()
    }
}

/// The one big button along the bottom.
struct PracticeButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }

    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 40)
        }
        .buttonStyle(.glassProminent)
        .tint(TuttlesLook.accent)
        .keyboardShortcut(.defaultAction)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .vocabColumn()
    }
}
