import SwiftUI

// School on the Mac: the School button in the window's toolbar and its week
// (who drives each school day, at what time, or no school), and the School
// tab in Settings. See Shared/School.swift and
// docs/plans/2026-11-29-002-feat-calendar-school-plan.md.

/// A day off, in the day's header: the one thing about School the grid says.
struct SchoolOffLabel: View {
    let day: Day
    @Environment(CalendarStore.self) private var store

    var body: some View {
        if let school = store.schoolDay(day), school.off {
            let run = school.school.daysOff.first { $0.covers(day) }
            Text(run?.label ?? "No school")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help("No school")
        }
    }
}

/// What the School popover opens on: a week, and the day and drive picked
/// out when it was opened from a drive block.
struct SchoolWeekRequest: Equatable {
    var week: Day
    var day: Day?
    var duty: DutyKind?
}

/// The toolbar's School button, beside the week's title, in weeks that
/// have school (or a day off from it): the cap alone. Opens the week.
struct SchoolButton: View {
    let days: [Day]
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let window = model.window
        if days.contains(where: { store.schoolDay($0) != nil }) {
            Button {
                window.schoolWeek = SchoolWeekRequest(week: days[0].weekStart())
            } label: {
                Label("School", systemImage: "graduationcap")
                    .labelStyle(.iconOnly)
            }
            .help("Who's driving to school this week")
            .popover(isPresented: Binding(
                get: { window.schoolWeek != nil },
                set: { if !$0 { window.schoolWeek = nil } }
            ), arrowEdge: .bottom) {
                if let request = window.schoolWeek {
                    SchoolWeekCard(request: request, report: { window.report($0) })
                        .environment(store)
                        .tint(CalendarStyle.accent)
                }
            }
        }
    }
}

/// A school week: a row for each school day, drop-off and pick-up as
/// dropdowns. A time shows only when it isn't the usual one ("Change Time…"
/// in the dropdown). A row's "…" has no school, split by kid and back to the
/// plan; a split day has a line for each kid.
struct SchoolWeekCard: View {
    let request: SchoolWeekRequest
    var report: (String) -> Void
    @Environment(CalendarStore.self) private var store
    @State private var week: Day?
    @State private var split: Set<Day> = []
    /// "2026-12-02|dropoff|oscar@…" (or "|all"): a time field being shown.
    @State private var timing: Set<String> = []
    @State private var pending: Task<Void, Never>?

    private var start: Day { week ?? request.week }

    var body: some View {
        let days = (0..<7).map { start.adding(days: $0) }
        let schoolDays = days.compactMap { store.schoolDay($0) }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(range(days)).font(.headline)
                Spacer()
                ControlGroup {
                    Button("Earlier", systemImage: "chevron.left") { week = start.adding(days: -7) }
                    Button("Later", systemImage: "chevron.right") { week = start.adding(days: 7) }
                }
                .controlGroupStyle(.navigation)
                .fixedSize()
            }
            if schoolDays.isEmpty {
                Text("No school this week.").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    Color.clear.frame(width: 52, height: 1)
                    Text("Drop-off").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Pick-up").frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(width: 22, height: 1)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(schoolDays, id: \.day) { school in
                        row(school)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 372, alignment: .leading)
        .onAppear {
            let shown = (0..<7).compactMap { store.schoolDay(start.adding(days: $0)) }
            split = Set(shown.filter { school in !school.off && DutyKind.allCases.contains { !school.joined($0) } }.map(\.day))
        }
    }

    private func range(_ days: [Day]) -> String {
        let f = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(days[0].at(minutes: 12 * 60).formatted(f)) – \(days[4].at(minutes: 12 * 60).formatted(f))"
    }

    // MARK: A day

    @ViewBuilder
    private func row(_ school: SchoolDay) -> some View {
        let isSplit = !school.off && school.kids.count > 1
            && (split.contains(school.day) || DutyKind.allCases.contains { !school.joined($0) })
        let picked = request.day == school.day
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                dayLabel(school.day)
                if school.off {
                    let run = school.school.daysOff.first { $0.covers(school.day) }
                    Text(run?.label ?? "No school").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if isSplit {
                    Text("Split by kid").foregroundStyle(.secondary).font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if let kid = school.kids.first {
                    ForEach(DutyKind.allCases, id: \.self) { duty in
                        cell(duty, school, kid: kid, kids: nil, picked: picked && request.duty == duty)
                    }
                }
                dayMenu(school, isSplit: isSplit)
            }
            if isSplit {
                ForEach(school.kids) { kid in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        HStack(spacing: 4) {
                            Avatar(member: store.board.member(kid.email), size: 14)
                            Text(store.board.member(kid.email)?.firstName ?? kid.email).lineLimit(1)
                        }
                        .font(.callout)
                        .frame(width: 52, alignment: .leading)
                        ForEach(DutyKind.allCases, id: \.self) { duty in
                            cell(duty, school, kid: kid, kids: [kid.email], picked: picked && request.duty == duty)
                        }
                        Color.clear.frame(width: 22, height: 1)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(picked ? CalendarStyle.accent.opacity(0.08) : Color.clear, in: .rect(cornerRadius: 7, style: .continuous))
    }

    private func dayLabel(_ day: Day) -> some View {
        let date = day.at(minutes: 12 * 60)
        return HStack(spacing: 4) {
            Text(date.formatted(.dateTime.weekday(.abbreviated))).foregroundStyle(.secondary)
            Text("\(day.day)").fontWeight(.semibold)
        }
        .frame(width: 52, alignment: .leading)
    }

    /// A drive's dropdown, and its time under it when that isn't the usual
    /// one (or is being changed).
    private func cell(_ duty: DutyKind, _ school: SchoolDay, kid: SchoolDay.Kid, kids: [String]?, picked: Bool) -> some View {
        let state = kid.state(duty)
        let planned = school.school.planned(duty, on: school.day)
        let time = kid.time(duty)
        let key = "\(school.day)|\(duty.rawValue)|\(kids?.first ?? "all")"
        let showTime = time != school.plannedTime(duty) || timing.contains(key)
        return VStack(alignment: .leading, spacing: 3) {
            // The face sits beside the dropdown, not in its label: a menu's
            // label draws an image at its own full size, whatever its frame.
            HStack(spacing: 4) {
                if let email = state?.assignee, let member = store.board.member(email) {
                    Avatar(member: member, size: 16)
                }
                Menu {
                    if let planned, planned != state {
                        Button("As Planned: \(name(planned))") { send(SchoolDayChange(kids: kids, drivers: [duty: .plan]), school) }
                        Divider()
                    }
                    ForEach(store.board.parents) { parent in
                        Button(parent.firstName) { pick(.parent(parent.email), duty, school, kids: kids) }
                    }
                    ForEach(CalendarRules.caregivers, id: \.self) { name in
                        Button(name) { pick(.caregiver(name), duty, school, kids: kids) }
                    }
                    Button("Not Needed") { pick(.notNeeded, duty, school, kids: kids) }
                    Divider()
                    Button("Change Time…") { timing.insert(key) }
                    if time != school.plannedTime(duty) {
                        Button("Usual Time (\(clock(school.plannedTime(duty))))") {
                            timing.remove(key)
                            send(SchoolDayChange(kids: kids, times: [duty: .plan]), school)
                        }
                    }
                } label: {
                    Text(state.map(name) ?? "Nobody yet")
                        .foregroundStyle(state == nil ? .secondary : .primary)
                        .lineLimit(1)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .fixedSize()
                if state != planned, planned != nil {
                    Circle().fill(CalendarStyle.accent).frame(width: 5, height: 5)
                        .help("Not as planned")
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 6)
            .background(
                picked ? CalendarStyle.accent.opacity(0.14) : Color.primary.opacity(0.05),
                in: .rect(cornerRadius: 6, style: .continuous)
            )
            if showTime {
                DatePicker("", selection: Binding(
                    get: { school.day.at(minutes: time, in: CalendarRules.familyCalendar) },
                    set: { date in
                        let c = CalendarRules.familyCalendar.dateComponents([.hour, .minute], from: date)
                        setTime(duty, (c.hour ?? 0) * 60 + (c.minute ?? 0), school.day, kids: kids)
                    }
                ), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.field)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A row's "…": no school, split by kid (or join), back to the plan.
    private func dayMenu(_ school: SchoolDay, isSplit: Bool) -> some View {
        Menu {
            if school.off {
                Button("School After All") { send(SchoolDayChange(off: false), school) }
            } else {
                if school.kids.count > 1 {
                    if isSplit {
                        Button("Same for Both Kids") { join(school) }
                    } else {
                        Button("Split by Kid") { split.insert(school.day) }
                    }
                }
                if school.differs {
                    Button("Back to the Plan") {
                        split.remove(school.day)
                        send(SchoolDayChange(
                            drivers: [.dropoff: .plan, .pickup: .plan], times: [.dropoff: .plan, .pickup: .plan]
                        ), school)
                    }
                }
                Divider()
                Button("No School This Day") { send(SchoolDayChange(off: true), school) }
            }
        } label: {
            Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 22, height: 18).contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Day options")
    }

    private func name(_ state: DutyState) -> String {
        if state.isNa { return "Not needed" }
        if let caregiver = state.caregiver { return caregiver }
        if let email = state.assignee { return store.board.member(email)?.firstName ?? email }
        return "Nobody yet"
    }

    private func clock(_ minutes: Int) -> String {
        Day.today().at(minutes: minutes).formatted(date: .omitted, time: .shortened)
    }

    // MARK: Changes

    private func pick(_ state: DutyState, _ duty: DutyKind, _ school: SchoolDay, kids: [String]?) {
        let driver: SchoolDayChange.Driver = state == school.school.planned(duty, on: school.day) ? .plan : .state(state)
        send(SchoolDayChange(kids: kids, drivers: [duty: driver]), school)
    }

    /// A time goes after a pause: the field changes with each digit.
    private func setTime(_ duty: DutyKind, _ minutes: Int, _ day: Day, kids: [String]?) {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled, let now = store.schoolDay(day) else { return }
            let time: SchoolDayChange.Time = minutes == now.plannedTime(duty) ? .plan : .at(minutes)
            send(SchoolDayChange(kids: kids, times: [duty: time]), now)
        }
    }

    /// Both kids take the first kid's times and drivers.
    private func join(_ school: SchoolDay) {
        split.remove(school.day)
        guard let first = school.kids.first else { return }
        var change = SchoolDayChange()
        for duty in DutyKind.allCases where !school.joined(duty) {
            change.times[duty] = first.time(duty) == school.plannedTime(duty) ? .plan : .at(first.time(duty))
            change.drivers[duty] = first.state(duty) == school.school.planned(duty, on: school.day)
                ? .plan : first.state(duty).map { .state($0) } ?? .plan
        }
        if !change.drivers.isEmpty { send(change, school) }
    }

    private func send(_ change: SchoolDayChange, _ school: SchoolDay) {
        store.setSchoolDay(change, on: school, report: report)
    }
}

/// Which Settings tab is showing, kept between openings.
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
