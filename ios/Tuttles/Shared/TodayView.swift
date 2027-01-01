import SwiftUI

// Today: what a kid opens Tuttles to. Everything they have to do today for
// the ISEE, how far they've got with each, and the way into it (Andrew,
// 2026-12-23). The parents see which are done for both kids at the top of the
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

/// The top of the Parent Dashboard: which of today's tasks each kid has done, how the day's practice
/// section went, and the way to the questions to review with them (Andrew, 2026-12-23 and 24). Nothing else.
struct DashboardStudy: View {
    let payload: DashboardPayload
    @Environment(\.navigate) private var navigate

    private var kids: [(kid: DashboardPayload.Kid, today: StudyDay)] {
        payload.kids.compactMap { kid in
            kid.study?.first { $0.day == payload.today }.map { (kid, $0) }
        }
    }

    var body: some View {
        // (Nothing from an older website.)
        if !kids.isEmpty {
            Section {
                #if os(macOS)
                HStack(alignment: .top, spacing: 28) { ForEach(kids, id: \.kid.id) { card($0.kid, $0.today) } }
                    .padding(.vertical, 6)
                #else
                ForEach(kids, id: \.kid.id) { card($0.kid, $0.today).padding(.vertical, 6) }
                #endif
            } header: {
                Text("Today's studying")
            }
        }
    }

    private func card(_ kid: DashboardPayload.Kid, _ today: StudyDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(kid.name).font(.headline)
                Spacer(minLength: 8)
                let left = ParentSections.shared.left[kid.id] ?? kid.toReview ?? 0
                if left > 0 {
                    Button { navigate.go(.reviewQueue(kid: kid.id)) } label: {
                        HStack(spacing: 5) {
                            Text("\(left) \(left == 1 ? "question" : "questions") to review")
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TuttlesLook.accent)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            if today.items.isEmpty { Text(today.off ? "Day off" : "Nothing today").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(today.items) { item in
                // A section that's been taken opens to go over.
                if item.kind == "section", item.met || item.score != nil, !item.byHand {
                    Button { navigate.go(.sectionReview) } label: { row(item, VocabLevel(rawValue: kid.level), opens: true).contentShape(.rect) }.buttonStyle(.plain)
                } else {
                    row(item, VocabLevel(rawValue: kid.level))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ item: StudyItem, _ level: VocabLevel?, opens: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.met ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(item.met ? AnyShapeStyle(VocabLook.right) : AnyShapeStyle(.tertiary))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                if let score = item.score {
                    Group {
                        let stanine = level.flatMap(score.stanine)
                        Text("\(score.correct) of \(score.total) right\(score.rushed.map { ", rushed \($0)" } ?? "")\(stanine.map { ", est. stanine \($0.text)" } ?? "")")
                            .accessibilityLabel("\(score.correct) of \(score.total) right\(score.rushed.map { ", rushed \($0)" } ?? "")\(stanine.map { ", estimated stanine \($0.spoken)" } ?? "")")
                        // (Taken but not checked off: why.)
                        if !item.met { Text("Misses not gone over yet") }
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.met ? "Done" : "Not done yet")
    }
}
