import SwiftUI

// Today: what a kid opens Tuttles to. Everything they have to do today for
// the ISEE, how far they've got with each, and the way into it (Andrew,
// 2026-12-23). The parents see the same for both kids at the top of the
// Parent Dashboard (DashboardStudy, below).

struct TodayView: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        let today = MathStore.day()
        let day = store.studyToday(today)
        ScrollView {
            Group {
                if let plan = store.plan, let day {
                    VStack(spacing: 16) {
                        TodayPage(plan: plan, day: day)
                        ReadinessCard()
                    }
                } else if store.planLoaded {
                    ContentUnavailableView {
                        Label("Couldn't load today", systemImage: "wifi.slash")
                    } description: {
                        Text("Vocab, Formulas and the rest are still in the menu.")
                    } actions: {
                        Button("Try again") { Task { await store.refreshPlan() } }
                    }
                    .padding(.top, 80)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 120)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .vocabColumn()
        }
        .scrollContentBackground(.hidden)
        .background { VocabBackdrop(mood: day?.isDone == true ? .done : .calm) }
        .navigationTitle("Today")
        .kidUsing(store.actingKid)
        // Every time it's come back to, from a session or from the menu.
        .onAppear { Task { await store.refreshPlan() } }
        .onBackInApp { Task { await store.refreshPlan() } }
        // Handed from one kid to the other while it's open.
        .onChange(of: store.using) { Task { await store.refreshPlan() } }
        .refreshable { await store.refreshPlan() }
    }
}

/// Back in front after being away: the other device may have moved things on.
private struct BackInApp: ViewModifier {
    let action: () -> Void
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, phase in if phase == .active { action() } }
    }
}

private extension View {
    func onBackInApp(_ action: @escaping () -> Void) -> some View { modifier(BackInApp(action: action)) }
}

extension View {
    @ViewBuilder func studyCard(plain: Bool) -> some View {
        if plain { background(Color.tuttlesCard, in: .rect(cornerRadius: 22, style: .continuous)) } else { vocabGlass(radius: 22) }
    }
}

/// The page, given the day.
struct TodayPage: View {
    let plan: StudyPlan
    let day: StudyDay
    /// Plain sheets instead of glass, which a picture drawn without a window can't have (Mac/DebugRender.swift).
    var plain = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).font(.title2.weight(.bold))
                let left = plan.daysLeft(on: day.day)
                if left >= 0 { Text(VocabRules.countdown(daysLeft: left)).foregroundStyle(.secondary) }
            }
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
            ForEach(day.items) { StudyItemCard(item: $0, day: day.day, plain: plain) }
            VStack(alignment: .leading, spacing: 12) {
                Text("Last 7 days").font(.headline)
                StudyWeek(days: plan.days, today: day)
            }
            .padding(18)
            .studyCard(plain: plain)
        }
    }

    private var headline: String {
        if day.off { return "Today's a day off" }
        if day.items.isEmpty { return "Nothing to do today" }
        switch day.left {
        case 0: return "You're done for today"
        case day.items.count: return "\(day.items.count) things to do today"
        case 1: return "1 thing left today"
        default: return "\(day.left) things left today"
        }
    }
}

/// A circle that fills as it's done, and a check once it is.
struct StudyMark: View {
    let item: StudyItem
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            if item.met {
                Image(systemName: "checkmark.circle.fill").resizable().foregroundStyle(VocabLook.right)
            } else {
                Circle().stroke(Color.primary.opacity(0.14), lineWidth: size / 8).padding(size / 16)
                Circle().trim(from: 0, to: item.fraction)
                    .stroke(TuttlesLook.accent, style: StrokeStyle(lineWidth: size / 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(size / 16)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct StudyItemCard: View {
    let item: StudyItem
    let day: String
    let plain: Bool
    @Environment(ChatStore.self) private var store
    @Environment(\.navigate) private var navigate
    @State private var saving = false
    @State private var failed = false

    static let testInnovators = URL(string: "https://testinnovators.com")!

    var body: some View {
        Group {
            if let route = item.route {
                Button { navigate.go(route) } label: {
                    HStack(spacing: 14) {
                        top
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(18)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityValue(item.met ? "Done" : "Not done yet")
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    top
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(item.met ? "Done" : "Not done yet")
                    if item.byHand { byHand }
                }
                .padding(18)
            }
        }
        .studyCard(plain: plain)
        .alert("Couldn't save that", isPresented: $failed) {
            Button("OK") {}
        } message: {
            Text("Check your connection and try again.")
        }
    }

    private var top: some View {
        HStack(spacing: 14) {
            StudyMark(item: item)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.headline)
                if let progress = item.progress {
                    Text(progress).font(.subheadline).monospacedDigit()
                        .foregroundStyle(item.met ? VocabLook.rightText : .secondary)
                }
                if !item.detail.isEmpty {
                    Text(item.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
        }
    }

    /// Done outside the app: the way there, and checking it off after.
    private var byHand: some View {
        HStack(spacing: 10) {
            if item.met {
                Button("Not done after all") { set(false) }.buttonStyle(.bordered)
            } else {
                Link("Open Test Innovators", destination: Self.testInnovators).buttonStyle(.bordered)
                Button("I finished it") { set(true) }.buttonStyle(.borderedProminent)
            }
        }
        .tint(TuttlesLook.accent)
        .font(.subheadline.weight(.semibold))
        .disabled(saving)
    }

    private func set(_ done: Bool) {
        saving = true
        Haptics.tap()
        Task {
            failed = !(await store.check(item, on: day, done: done))
            saving = false
        }
    }
}

/// The seven days up to today: a check for each one with everything done.
struct StudyWeek: View {
    let days: [StudyDay]
    /// Today, as it stands now.
    let today: StudyDay

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days.filter { $0.day <= today.day }.suffix(7).map { $0.day == today.day ? today : $0 }) { day in
                VStack(spacing: 5) {
                    Image(systemName: symbol(day))
                        .font(.title3)
                        .foregroundStyle(day.isDone ? AnyShapeStyle(VocabLook.right) : day.items.isEmpty ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.secondary))
                        .frame(height: 24)
                    Text(DashboardDates.date(day.day).formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.weight(day.day == today.day ? .bold : .regular))
                        .foregroundStyle(day.day == today.day ? .primary : .secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(DashboardDates.date(day.day).formatted(.dateTime.weekday(.wide))), \(spoken(day))")
            }
        }
    }

    private func symbol(_ day: StudyDay) -> String {
        if day.isDone { return "checkmark.circle.fill" }
        if day.items.isEmpty { return "minus" }
        return day.isStarted ? "circle.bottomhalf.filled" : "circle"
    }

    private func spoken(_ day: StudyDay) -> String {
        if day.off { return "day off" }
        if day.items.isEmpty { return "nothing to do" }
        return "\(day.items.count - day.left) of \(day.items.count) done"
    }
}

/// The top of the Parent Dashboard: whether each kid has done today's
/// studying, what's left of it, and the week.
struct DashboardStudy: View {
    let payload: DashboardPayload
    @Environment(\.navigate) private var navigate

    private var kids: [(kid: DashboardPayload.Kid, days: [StudyDay], today: StudyDay)] {
        payload.kids.compactMap { kid in
            guard let days = kid.study, let today = days.first(where: { $0.day == payload.today }) else { return nil }
            return (kid, days, today)
        }
    }

    var body: some View {
        // (Nothing from an older website.)
        if !kids.isEmpty {
            Section {
                #if os(macOS)
                HStack(alignment: .top, spacing: 28) { ForEach(kids, id: \.kid.id) { card($0.kid, $0.days, $0.today) } }
                    .padding(.vertical, 6)
                #else
                ForEach(kids, id: \.kid.id) { card($0.kid, $0.days, $0.today).padding(.vertical, 6) }
                #endif
            } header: {
                Text("Today's studying")
            } footer: {
                Text("What each kid sees when they open Tuttles. Once a section is done, tap it to go over the misses together.")
            }
        }
    }

    private func card(_ kid: DashboardPayload.Kid, _ days: [StudyDay], _ today: StudyDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(kid.name).font(.headline)
                Spacer()
                Text(standing(today)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(today.isDone ? VocabLook.rightText : .secondary)
            }
            ForEach(today.items) { item in
                if item.kind == "section", item.met, !item.byHand {
                    Button { navigate.go(.sectionReview) } label: { row(item).contentShape(.rect) }.buttonStyle(.plain)
                } else {
                    row(item)
                }
            }
            StudyWeek(days: days, today: today)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ item: StudyItem) -> some View {
        let opens = item.kind == "section" && item.met && !item.byHand
        return HStack(spacing: 10) {
            StudyMark(item: item, size: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                if opens { Text(item.detail).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let progress = item.progress {
                Text(progress).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).fixedSize()
            }
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.met ? "Done" : "Not done yet")
    }

    private func standing(_ day: StudyDay) -> String {
        if day.off { return "Day off" }
        if day.items.isEmpty { return "Nothing today" }
        return day.isDone ? "All done" : "\(day.items.count - day.left) of \(day.items.count) done"
    }
}
