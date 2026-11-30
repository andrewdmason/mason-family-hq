import SwiftUI

// School on the Mac: the icon in a school day's header, the day's popover
// (who drives, when, or no school), and the School tab in Settings. See
// Shared/School.swift and docs/plans/2026-11-29-002-feat-calendar-school-plan.md.

/// The school mark in a day's header (a light graduation cap): a dot when the day differs from the
/// plan, struck through on a day off. Opens the day's popover.
struct SchoolMark: View {
    let day: Day
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        if let school = store.schoolDay(day) {
            let window = model.window
            Button {
                window.schoolDay = day
            } label: {
                HStack(spacing: 3) {
                    // Light and grey: it marks the day without weighing on it.
                    Image(systemName: "graduationcap")
                        .font(.system(size: 11, weight: .light))
                        .foregroundStyle(school.off ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
                        .overlay {
                            if school.off {
                                Capsule().fill(.tertiary).frame(width: 15, height: 1).rotationEffect(.degrees(-35))
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if school.differs {
                                Circle().fill(CalendarStyle.accent).frame(width: 5, height: 5).offset(x: 3, y: -2)
                            }
                        }
                    if school.off {
                        Text("No school")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(height: 20)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(school.off ? "No school" : school.differs ? "School: not as planned" : "School")
            .popover(isPresented: Binding(
                get: { window.schoolDay == day },
                set: { if !$0, window.schoolDay == day { window.schoolDay = nil } }
            ), arrowEdge: .bottom) {
                SchoolDayCard(day: day, focus: nil, report: { window.report($0) })
                    .environment(store)
                    .environment(model)
                    .tint(CalendarStyle.accent)
            }
        }
    }
}

/// One school day: drop-off and pick-up, each a time and a driver for both
/// kids, or one for each after Split. Changes go at once (a time after a
/// pause). Also: no school this day, and the way to School settings.
struct SchoolDayCard: View {
    let day: Day
    /// The drive picked out, when it was opened from a drive block.
    var focus: DutyKind?
    var report: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var split: Set<DutyKind> = []
    @State private var settled = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let school = store.schoolDay(day) {
                header(school)
                if school.off {
                    offView(school)
                } else {
                    ForEach(DutyKind.allCases, id: \.self) { duty in
                        dutySection(duty, school)
                    }
                    Divider()
                    HStack {
                        Button("No School This Day", systemImage: "graduationcap") {
                            store.setSchoolDay(SchoolDayChange(off: true), on: school, report: report)
                        }
                        Spacer()
                        settingsLink
                    }
                    .buttonStyle(.borderless)
                    .font(.callout)
                }
            } else {
                Text("No school this day.").foregroundStyle(.secondary)
                settingsLink.buttonStyle(.borderless)
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .onAppear {
            guard !settled, let school = store.schoolDay(day) else { return }
            settled = true
            split = Set(DutyKind.allCases.filter { !school.joined($0) })
        }
    }

    private func header(_ school: SchoolDay) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.at(minutes: 12 * 60).formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(.headline)
            Text(subtitle(school)).font(.callout).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    private func subtitle(_ school: SchoolDay) -> String {
        let kids = school.school.kids.compactMap { store.board.member($0)?.firstName }
        let names = ListFormatter.localizedString(byJoining: kids)
        return [school.school.name, names.isEmpty ? nil : names].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private func offView(_ school: SchoolDay) -> some View {
        let run = school.school.daysOff.first { $0.covers(day) }
        VStack(alignment: .leading, spacing: 8) {
            Label(run?.label ?? "No school", systemImage: "graduationcap")
                .foregroundStyle(.secondary)
            if let run, run.first != run.last {
                Text("\(run.first.at(minutes: 12 * 60).formatted(.dateTime.month(.abbreviated).day())) – \(run.last.at(minutes: 12 * 60).formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.callout).foregroundStyle(.tertiary)
            }
            HStack {
                Button("School After All") {
                    store.setSchoolDay(SchoolDayChange(off: false), on: school, report: report)
                }
                Spacer()
                settingsLink.buttonStyle(.borderless)
            }
        }
    }

    private var settingsLink: some View {
        Button("School Settings…") {
            model.window.schoolDay = nil
            UserDefaults.standard.set("school", forKey: SettingsTab.key)
            model.showSettings()
        }
    }

    // MARK: A drive

    @ViewBuilder
    private func dutySection(_ duty: DutyKind, _ school: SchoolDay) -> some View {
        let isSplit = split.contains(duty) && school.kids.count > 1
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(duty.label).font(.subheadline.weight(.semibold))
                    .foregroundStyle(focus == duty ? CalendarStyle.accent : .primary)
                Spacer()
                if school.kids.count > 1 {
                    Button(isSplit ? "Join" : "Split") {
                        if isSplit { join(duty, school) } else { split.insert(duty) }
                    }
                    .buttonStyle(.borderless)
                    .font(.callout)
                    .help(isSplit ? "The same for every kid" : "A time and driver for each kid")
                }
            }
            if isSplit {
                ForEach(school.kids) { kid in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Avatar(member: store.board.member(kid.email), size: 20)
                            Text(store.board.member(kid.email)?.firstName ?? kid.email)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            timeField(duty, school, time: kid.time(duty), kids: [kid.email])
                        }
                        drivers(duty, school, state: kid.state(duty), kids: [kid.email])
                    }
                }
            } else if let kid = school.kids.first {
                timeField(duty, school, time: kid.time(duty), kids: nil)
                drivers(duty, school, state: kid.state(duty), kids: nil)
            }
        }
        .padding(8)
        .background(
            focus == duty ? CalendarStyle.accent.opacity(0.08) : Color.clear,
            in: .rect(cornerRadius: 8, style: .continuous)
        )
    }

    private func timeField(_ duty: DutyKind, _ school: SchoolDay, time: Int, kids: [String]?) -> some View {
        HStack(spacing: 6) {
            DatePicker("", selection: Binding(
                get: { day.at(minutes: time, in: CalendarRules.familyCalendar) },
                set: { date in
                    let c = CalendarRules.familyCalendar.dateComponents([.hour, .minute], from: date)
                    setTime(duty, (c.hour ?? 0) * 60 + (c.minute ?? 0), school, kids: kids)
                }
            ), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.field)
            .fixedSize()
            if time != school.plannedTime(duty) {
                Button("Usual time", systemImage: "arrow.uturn.backward") {
                    send(SchoolDayChange(kids: kids, times: [duty: .plan]), school)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Back to \(SchoolHours.clock(school.plannedTime(duty)))")
            }
        }
    }

    /// Who drives, as the event card picks it: a face for each parent and
    /// caregiver, ringed when chosen, and Not needed. Under it, when the day
    /// isn't as planned, the way back.
    private func drivers(_ duty: DutyKind, _ school: SchoolDay, state: DutyState?, kids: [String]?) -> some View {
        let planned = school.school.planned(duty, on: day)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                ForEach(store.board.parents) { parent in
                    Button { pick(.parent(parent.email), duty, school, kids: kids) } label: {
                        PersonChoice(member: parent, name: parent.firstName, color: parent.color, selected: state?.assignee == parent.email)
                    }
                }
                ForEach(CalendarRules.caregivers, id: \.self) { name in
                    Button { pick(.caregiver(name), duty, school, kids: kids) } label: {
                        PersonChoice(member: nil, name: name, color: CalendarRules.caregiverColor, selected: state?.caregiver == name)
                    }
                }
                Button { pick(.notNeeded, duty, school, kids: kids) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "minus")
                            .font(.caption.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(Color.primary.opacity(state?.isNa == true ? 0.16 : 0.06), in: .circle)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(state?.isNa == true ? 0.7 : 0), lineWidth: 2))
                            .padding(3)
                        Text("Not needed").font(.caption2).foregroundStyle(.secondary)
                    }
                    .opacity(state == nil || state?.isNa == true ? 1 : 0.45)
                }
            }
            .buttonStyle(.plain)
            if let planned, planned != state {
                HStack(spacing: 6) {
                    Text("Usually \(name(planned))").foregroundStyle(.secondary)
                    Button("As planned") { send(SchoolDayChange(kids: kids, drivers: [duty: .plan]), school) }
                        .buttonStyle(.plain)
                        .foregroundStyle(CalendarStyle.accent)
                }
                .font(.caption)
            }
        }
    }

    private func name(_ state: DutyState) -> String {
        if state.isNa { return "Not needed" }
        if let caregiver = state.caregiver { return caregiver }
        if let email = state.assignee { return store.board.member(email)?.firstName ?? email }
        return "Nobody yet"
    }

    // MARK: Changes

    private func pick(_ state: DutyState, _ duty: DutyKind, _ school: SchoolDay, kids: [String]?) {
        // The one already chosen stays chosen: a school day always has someone, or Not needed.
        if let kids, let kid = school.kids.first(where: { kids.contains($0.email) }), kid.state(duty) == state { return }
        if kids == nil, school.joined(duty), school.kids.first?.state(duty) == state { return }
        let driver: SchoolDayChange.Driver = state == school.school.planned(duty, on: day) ? .plan : .state(state)
        send(SchoolDayChange(kids: kids, drivers: [duty: driver]), school)
    }

    /// A time goes after a pause: the field changes with each digit.
    private func setTime(_ duty: DutyKind, _ minutes: Int, _ school: SchoolDay, kids: [String]?) {
        pending?.cancel()
        let time: SchoolDayChange.Time = minutes == school.plannedTime(duty) ? .plan : .at(minutes)
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled, let now = store.schoolDay(day) else { return }
            send(SchoolDayChange(kids: kids, times: [duty: time]), now)
        }
    }

    /// Every kid takes the first kid's time and driver.
    private func join(_ duty: DutyKind, _ school: SchoolDay) {
        split.remove(duty)
        guard let first = school.kids.first, !school.joined(duty) else { return }
        let time: SchoolDayChange.Time = first.time(duty) == school.plannedTime(duty) ? .plan : .at(first.time(duty))
        let driver: SchoolDayChange.Driver =
            first.state(duty) == school.school.planned(duty, on: day) ? .plan : first.state(duty).map { .state($0) } ?? .plan
        send(SchoolDayChange(drivers: [duty: driver], times: [duty: time]), school)
    }

    private func send(_ change: SchoolDayChange, _ school: SchoolDay) {
        store.setSchoolDay(change, on: school, report: report)
    }
}

/// Which Settings tab is showing, kept so "School Settings…" can open it.
enum SettingsTab {
    static let key = "settingsTab"
}

// MARK: Settings → School

/// School's settings: where, who, when, the year and its days off, and who
/// drives each weekday. Saved with Save, since it moves every school day's
/// drive blocks.
struct SchoolSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store
    @State private var draft = School()
    @State private var retire: [String] = []
    @State private var saved = School()
    @State private var loaded = false
    @State private var saving = false
    @State private var newOff = SchoolDayOff(first: .today(), last: .today())
    @State private var addingOff = false

    private var isParent: Bool { store.board.member(model.me)?.role.isParent ?? false }

    var body: some View {
        Form {
            if !retire.isEmpty {
                Section {
                    Label(
                        "Filled in from the kids' repeating “School” events. Saving replaces them: they come off the kids' calendars, and their drop-offs and pick-ups move here.",
                        systemImage: "info.circle"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }
            Section("School") {
                TextField("Name", text: $draft.name)
                TextField("Address", text: Binding(
                    get: { draft.location ?? "" },
                    set: { draft.location = $0.isEmpty ? nil : $0 }
                ), prompt: Text("For drive times"))
                LabeledContent("Kids") {
                    HStack {
                        ForEach(store.board.members.filter { $0.role == .kid }) { kid in
                            Toggle(kid.firstName, isOn: Binding(
                                get: { draft.kids.contains(kid.email) },
                                set: { on in
                                    if on { draft.kids.append(kid.email) } else { draft.kids.removeAll { $0 == kid.email } }
                                }
                            ))
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
            Section("Year") {
                optionalDay("First day", $draft.firstDay)
                optionalDay("Last day", $draft.lastDay)
            }
            Section("Each week") {
                ForEach(1...7, id: \.self) { weekday in weekRow(weekday) }
            }
            Section("Days off") {
                ForEach(draft.daysOff) { off in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(off.label ?? "Day off")
                            Text(range(off)).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") {
                            draft.daysOff.removeAll { $0.id == off.id }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                if addingOff {
                    TextField("Name", text: Binding(
                        get: { newOff.label ?? "" }, set: { newOff.label = $0.isEmpty ? nil : $0 }
                    ), prompt: Text("Winter break"))
                    dayPicker("From", Binding(get: { newOff.first }, set: {
                        newOff.first = $0
                        if newOff.last < $0 { newOff.last = $0 }
                    }))
                    dayPicker("Through", Binding(get: { newOff.last }, set: { newOff.last = max($0, newOff.first) }))
                    HStack {
                        Button("Cancel") { addingOff = false }
                        Button("Add") {
                            draft.daysOff = (draft.daysOff + [newOff]).sorted { $0.first < $1.first }
                            addingOff = false
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                } else {
                    Button("Add Days Off…") {
                        newOff = SchoolDayOff(first: .today(), last: .today())
                        addingOff = true
                    }
                }
            }
            Section {
                HStack {
                    if !isParent {
                        Text("Only a parent can change School.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Revert") { draft = saved }
                        .disabled(draft == saved || saving)
                    Button(saving ? "Saving…" : "Save") { save() }
                        .keyboardShortcut("s")
                        // The first save makes School, even straight from the draft.
                        .disabled(!isParent || saving || draft.kids.isEmpty || (draft == saved && !store.schools.isEmpty))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: load)
        .onChange(of: store.schools) { _, _ in
            // Saved elsewhere, or the first save read back: start from what's there.
            if draft == saved { reload() }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        reload()
    }

    private func reload() {
        let (school, retire) = store.schoolDraft()
        draft = school
        saved = school
        self.retire = retire
    }

    private func save() {
        saving = true
        let draft = self.draft
        store.saveSchool(draft, retire: retire, report: { model.window.report($0) }) { ok in
            saving = false
            if ok {
                retire = []
                saved = draft
            }
        }
    }

    // MARK: Rows

    private static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    @ViewBuilder
    private func weekRow(_ weekday: Int) -> some View {
        let hours = draft.hours[weekday]
        VStack(alignment: .leading, spacing: 6) {
            Toggle(Self.weekdays[weekday - 1], isOn: Binding(
                get: { hours != nil },
                set: { on in
                    if on {
                        draft.hours[weekday] = draft.hours.values.first ?? .usual
                    } else {
                        draft.hours[weekday] = nil
                        draft.plan[weekday] = nil
                    }
                }
            ))
            if let hours {
                HStack(spacing: 10) {
                    timePicker(hours.start) { draft.hours[weekday]?.start = $0 }
                    Text("–").foregroundStyle(.secondary)
                    timePicker(hours.end) { draft.hours[weekday]?.end = $0 }
                    Spacer()
                    planMenu(weekday, .dropoff)
                    planMenu(weekday, .pickup)
                }
                .padding(.leading, 20)
            }
        }
    }

    private func timePicker(_ minutes: Int, _ set: @escaping (Int) -> Void) -> some View {
        DatePicker("", selection: Binding(
            get: { Day.today().at(minutes: minutes, in: CalendarRules.familyCalendar) },
            set: { date in
                let c = CalendarRules.familyCalendar.dateComponents([.hour, .minute], from: date)
                set((c.hour ?? 0) * 60 + (c.minute ?? 0))
            }
        ), displayedComponents: .hourAndMinute)
        .labelsHidden()
        .datePickerStyle(.field)
        .fixedSize()
    }

    private func planMenu(_ weekday: Int, _ duty: DutyKind) -> some View {
        let state = draft.plan[weekday]?[duty]
        return Menu {
            ForEach(store.board.parents) { parent in
                Button(parent.firstName) { draft.plan[weekday, default: [:]][duty] = .parent(parent.email) }
            }
            ForEach(CalendarRules.caregivers, id: \.self) { name in
                Button(name) { draft.plan[weekday, default: [:]][duty] = .caregiver(name) }
            }
            Divider()
            Button("Not Needed") { draft.plan[weekday, default: [:]][duty] = .notNeeded }
            Button("Nobody Yet") { draft.plan[weekday]?[duty] = nil }
        } label: {
            Text("\(duty == .dropoff ? "Drop-off" : "Pick-up"): \(state.map(name) ?? "nobody")")
        }
        .menuStyle(.button)
        .fixedSize()
    }

    private func name(_ state: DutyState) -> String {
        if state.isNa { return "not needed" }
        if let caregiver = state.caregiver { return caregiver }
        if let email = state.assignee { return store.board.member(email)?.firstName ?? email }
        return "nobody"
    }

    private func optionalDay(_ title: String, _ value: Binding<Day?>) -> some View {
        HStack {
            Toggle(title, isOn: Binding(
                get: { value.wrappedValue != nil },
                set: { value.wrappedValue = $0 ? .today() : nil }
            ))
            if let day = value.wrappedValue {
                Spacer()
                dayPicker("", Binding(get: { day }, set: { value.wrappedValue = $0 }))
            }
        }
    }

    private func dayPicker(_ title: String, _ value: Binding<Day>) -> some View {
        DatePicker(title, selection: Binding(
            get: { value.wrappedValue.at(minutes: 12 * 60) },
            set: { value.wrappedValue = Day($0) }
        ), displayedComponents: .date)
        .datePickerStyle(.field)
    }

    private func range(_ off: SchoolDayOff) -> String {
        let f = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        let first = off.first.at(minutes: 12 * 60).formatted(f)
        return off.first == off.last ? first : "\(first) – \(off.last.at(minutes: 12 * 60).formatted(f))"
    }
}
