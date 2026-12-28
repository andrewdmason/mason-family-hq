import SwiftUI
#if os(iOS)
import UserNotifications
#endif

// A day of Vocab begun and not finished: an hour after they stop, and every
// hour after that until it's done, their iPhone says two minutes would do.
// Tapped, it opens on just that: two minutes of questions, some coins, and
// then another two or done (Andrew, 2026-12-27: "it's the length of a short").
//
// The phone works these out and sends them to itself, so they need no
// connection, but it knows only what it's heard: a day finished on the Mac
// goes on being asked for until Tuttles is next opened on the phone. Who gets
// them, how often and until when is the website's (VOCAB_NUDGES in
// src/lib/tuttles/study-plan.ts).

/// `every` is in minutes; none come after the hour `until`.
struct VocabNudgeRule: Codable, Hashable {
    let every: Int
    let until: Int

    /// When to send them, for someone who stopped at `stopped`: the rest of that day's.
    func times(stopped: Date, now: Date, calendar: Calendar = .current) -> [Date] {
        guard every > 0, let last = calendar.date(bySettingHour: until, minute: 0, second: 0, of: stopped) else { return [] }
        return stride(from: 1, through: 24 * 60 / every, by: 1)
            .map { stopped.addingTimeInterval(Double($0 * every * 60)) }
            .filter { $0 > now && $0 <= last }
    }
}

@MainActor
@Observable
final class VocabNudges: NSObject {
    static let shared = VocabNudges()

    /// One was tapped, and hasn't opened yet. (`--vocab-stretch` is one, for the simulator.)
    var tapped = CommandLine.arguments.contains("--vocab-stretch")

    /// How far they'd got when they were last seen to have got further, and when that was.
    struct Stopped: Codable, Equatable {
        let owner: UUID
        let day: String
        let answered: Int
        let at: Date

        /// The same stop, unless they've done more since.
        static func now(_ last: Stopped?, owner: UUID, day: String, answered: Int, at now: Date) -> Stopped {
            if let last, last.owner == owner, last.day == day, last.answered == answered { return last }
            return Stopped(owner: owner, day: day, answered: answered, at: now)
        }
    }

    static func words(_ n: Int, left: Int) -> (title: String, body: String) {
        let all: [(String, String)] = [
            ("Got 2 minutes?", "That's one Short. Do what you can of Vocab and be done. \(left) to go today."),
            ("2 minutes of Vocab", "\(left) to go today. See how many you can knock out before the clock does."),
            ("Quick one", "2 minutes of Vocab, some coins, done. \(left) to go today."),
            ("Another 2 minutes?", "It all counts. \(left) to go today."),
        ]
        return all[n % all.count]
    }

    #if os(iOS)
    private static let kept = "tuttles.vocab.stopped"
    /// Counts the times they've been set, so an answer that comes late doesn't bring back old ones.
    @ObservationIgnored private var latest = 0

    func listen() { UNUserNotificationCenter.current().delegate = self }

    /// Sets the day's reminders afresh, or takes them away. `rule` and `day` are nil for someone who gets none.
    func set(_ rule: VocabNudgeRule?, owner: UUID?, today: String, day: VocabOverview.Goal?) {
        let center = UNUserNotificationCenter.current()
        latest += 1
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        guard let rule, let owner, let day, day.answered > 0, !day.done else { return }
        let defaults = UserDefaults.standard, now = Date()
        let last = defaults.data(forKey: Self.kept).flatMap { try? JSONDecoder().decode(Stopped.self, from: $0) }
        let stopped = Stopped.now(last, owner: owner, day: today, answered: day.answered, at: now)
        if stopped != last { defaults.set(try? JSONEncoder().encode(stopped), forKey: Self.kept) }
        // (An iPhone holds only 64; an hourly day is never more than 23.)
        let requests = rule.times(stopped: stopped.at, now: now).prefix(24).enumerated().map { n, time in
            let content = UNMutableNotificationContent()
            (content.title, content.body) = Self.words(n, left: day.left)
            content.sound = .default
            content.threadIdentifier = "vocab"
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: time)
            return UNNotificationRequest(identifier: "vocab-\(n)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
        guard !requests.isEmpty else { return }
        guard UIApplication.shared.applicationState == .active else { return requests.forEach { center.add($0) } }
        // The iPhone asks them the once, the first time there's a reason to; none can be set before they've said yes.
        let mine = latest
        Task {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true, latest == mine else { return }
            for request in requests { try? await center.add(request) }
        }
    }
    #endif
}

#if os(iOS)
extension VocabNudges: UNUserNotificationCenterDelegate {
    // (Not the async one: that answers iOS off the main thread, which crashes the app.)
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let opened = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        MainActor.assumeIsolated { if opened { tapped = true } }
        done()
    }
}
#endif

extension ChatStore {
    /// Where the day's questions stand, as this device has them.
    var vocabDayNow: VocabOverview.Goal? { vocabOpenLocal()?.home().overview?.day ?? vocab?.overview?.day }

    /// Sets the reminders by where the day stands now. Only on a kid's own iPhone: not a parent's being used as them.
    func remindOfVocab() {
        #if os(iOS)
        if isDemo {
            // `--vocab-nudge`: every minute, for the simulator.
            guard CommandLine.arguments.contains("--vocab-nudge"), let local = vocabOpenLocal() else { return }
            return VocabNudges.shared.set(.init(every: 1, until: 23), owner: DemoFamily.using(self).id, today: local.today(), day: local.home().overview?.day)
        }
        let local = isParent ? nil : vocabOpenLocal()
        VocabNudges.shared.set(isParent ? nil : plan?.nudges, owner: ownerID, today: local?.today() ?? "", day: local?.home().overview?.day)
        #endif
    }
}

// MARK: - The two minutes

struct VocabStretch: Equatable {
    static let seconds: TimeInterval = 120
    /// Fewer than this and it isn't over yet, however long it's been: a phone put down isn't two minutes of Vocab.
    static let fewest = 3

    struct Done: Equatable {
        let answered: Int
        let coins: Int
        let day: VocabOverview.Goal?
    }

    let id = UUID()
    /// Where the day stood when it began.
    let before: VocabOverview.Goal?
    var answered = 0
    /// Time gone, and since when it's been running; nil while the app's away.
    private var spent: TimeInterval = 0
    private var since: Date?

    init(before: VocabOverview.Goal?, now: Date = .now) {
        self.before = before
        since = now
    }

    func elapsed(_ now: Date = .now) -> TimeInterval { spent + (since.map { max(0, now.timeIntervalSince($0)) } ?? 0) }

    mutating func pause(_ now: Date = .now) {
        spent = elapsed(now)
        since = nil
    }

    mutating func resume(_ now: Date = .now) { if since == nil { since = now } }

    /// Time's up, or that was the last of the day's questions. (Taps too quick to count toward the day don't here either.)
    func isOver(day: VocabOverview.Goal?, now: Date = .now) -> Bool {
        if day?.done == true, before?.done == false { return true }
        let counted = day.flatMap { day in before.map { day.answered - $0.answered } } ?? answered
        return elapsed(now) >= Self.seconds && counted >= Self.fewest
    }
}

/// Across the top of a stretch: the two minutes running down, and nothing else.
struct VocabStretchBar: View {
    let stretch: VocabStretch

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let gone = min(VocabStretch.seconds, stretch.elapsed(timeline.date))
            HStack(spacing: 12) {
                ProgressView(value: gone, total: VocabStretch.seconds).tint(TuttlesLook.accent)
                Text(VocabRules.clock(Int((VocabStretch.seconds - gone) * 1000)))
                    .font(.headline)
                    .monospacedDigit()
                    .frame(minWidth: 52)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .glassEffect(.regular, in: .capsule)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(VocabRules.clock(Int((VocabStretch.seconds - gone) * 1000))) left")
        }
    }
}

/// The two minutes are up: the coins, and another two or done.
struct VocabStretchEnd: View {
    let done: VocabStretch.Done
    let again: () -> Void
    let close: () -> Void

    private var finished: Bool { done.day?.done == true }

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("Yay!").font(.system(size: 64, weight: .semibold, design: .serif))
            Text("\(done.answered) \(done.answered == 1 ? "question" : "questions") done.").font(.title2)
            if done.coins > 0 {
                Label("+\(done.coins) coins", systemImage: "circle.fill")
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .foregroundStyle(VocabLook.amberText)
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .vocabGlass(tint: VocabLook.gold.opacity(0.14))
            }
            if let day = done.day {
                VocabDayRing(goal: day, size: 104).padding(.top, 12)
                Text(finished ? "Done for today" : "\(day.left) to go today")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(finished ? AnyShapeStyle(VocabLook.rightText) : AnyShapeStyle(.primary))
            }
            Spacer()
            if finished {
                main("Done", close)
            } else {
                main("Keep going", again)
                Button(action: close) { Text("Done for now").font(.headline).frame(maxWidth: .infinity).frame(height: 34) }.buttonStyle(.glass)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .vocabColumn()
        .overlay { VocabConfetti() }
        .sensoryFeedback(.success, trigger: done, condition: { _, _ in true })
    }

    private func main(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 40) }
            .buttonStyle(.glassProminent)
            .tint(TuttlesLook.accent)
    }
}
