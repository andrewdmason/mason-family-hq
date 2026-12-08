import SwiftUI

/// Which drawing of an event its card hangs off.
enum GridAnchor {
    static let new = "new"
    static func bar(_ id: UUID) -> String { "bar-\(id)" }
    /// Where an event's card hangs when it's opened from somewhere else (a
    /// trip, a suggestion): its bar, its all-day chip, or its block.
    static func home(_ item: EventItem) -> String {
        if let band = item.foldedInto { return fold(band) }
        return item.isBar ? bar(item.id) : item.event.allDay ? allDay(item.day, item.id) : card(item.day, item.id)
    }
    /// A bar folded into a trip's band (or a suggestion's): its card hangs
    /// off the band.
    static func fold(_ band: String) -> String { "fold-\(band)" }
    static func card(_ day: Day, _ id: UUID) -> String { "card-\(day)-\(id)" }
    static func line(_ day: Day, _ member: String, _ id: UUID) -> String { "line-\(day)-\(member)-\(id)" }
    static func allDay(_ day: Day, _ id: UUID) -> String { "allday-\(day)-\(id)" }
}

/// Where things sit across the window's grid.
struct GridMetrics {
    var width: CGFloat
    var days: Int
    var others: Int
    var style: WindowView

    var dayWidth: CGFloat { max(60, (width - MacStyle.gutter) / CGFloat(max(days, 1))) }
    func x(_ day: Int) -> CGFloat { MacStyle.gutter + dayWidth * CGFloat(day) }

    /// The signed-in member's cards.
    var cardsWidth: CGFloat {
        switch style {
        case .week: max(40, dayWidth - lanesWidth - 5)
        case .day: min(max(dayWidth * 0.44, 300), 520)
        }
    }

    /// Week: the family's thin lines at the right edge of each day.
    var lanesWidth: CGFloat { others == 0 ? 0 : CGFloat(others) * MacStyle.lane + 4 }
    func laneX(_ member: Int) -> CGFloat { cardsWidth + 5 + CGFloat(member) * MacStyle.lane }

    /// Day: a column of pins each, then their labels.
    func pinX(_ member: Int) -> CGFloat { cardsWidth + 12 + CGFloat(member) * MacStyle.pinColumn }
    var labelsX: CGFloat { pinX(others) + 6 }

    func day(at x: CGFloat) -> Int {
        min(max(Int((x - MacStyle.gutter) / dayWidth), 0), days - 1)
    }

    static func y(_ minutes: Int) -> CGFloat { CGFloat(minutes) / 60 * MacStyle.hourHeight }
    /// The quarter hour nearest a height.
    static func minutes(at y: CGFloat) -> Int {
        min(max(Int((y / MacStyle.hourHeight * 4).rounded()) * 15, 0), 24 * 60)
    }
}

/// The window's calendar: a time grid of seven days (Week) or one (Day),
/// read from the signed-in member's side. Only their events are cards. In
/// Week the rest of the family are thin lines down the right of each day, a
/// lane each; in Day they're pins with a face at each start and the event's
/// name beside them where there's room.
///
/// Dragging on empty grid draws a new event; dragging a card moves it, and
/// dragging its lower edge changes when it ends.
struct CalendarGrid: View {
    let days: [Day]
    let style: WindowView
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private var me: String? { model.me }

    /// Everyone drawn: the signed-in member, then who's shown.
    private var members: [Member] {
        var shown = model.prefs.shown(store.board.members)
        if let me, !shown.contains(where: { $0.email == me }), let mine = store.board.member(me) { shown.append(mine) }
        return DayLayout.order(shown, me: me)
    }

    var body: some View {
        let members = members
        let others = Array(members.dropFirst())
        let layouts = days.map {
            DayLayout.build(day: $0, board: store.board, shown: members, me: me, showHidden: model.prefs.showHidden, bars: true)
        }
        GeometryReader { geo in
            let metrics = GridMetrics(width: geo.size.width, days: days.count, others: others.count, style: style)
            VStack(spacing: 0) {
                GridHeader(days: days, layouts: layouts, members: members, others: others, metrics: metrics)
                Rectangle().fill(CalendarStyle.line).frame(height: 1)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        TimelineView(.everyMinute) { time in
                            hours(layouts: layouts, others: others, metrics: metrics, now: Clock.now(time.date))
                        }
                    }
                    .scrollIndicators(.never)
                    .onAppear {
                        // Open a little before now, and no earlier than seven.
                        let hour = max(0, min(CalendarRules.minutes(Clock.now()) / 60 - 2, 7))
                        proxy.scrollTo("hour-\(max(hour, 1))", anchor: .top)
                    }
                    .onChange(of: days) {
                        // What's picked out is what's in view: nothing off it
                        // is deleted or moved by a key. A clash just picked
                        // from the sidebar brought these days in, its events
                        // picked out with them: they stay.
                        let window = model.window
                        if let focus = window.clashFocus, days.contains(focus.day), window.selection == focus.picks { return }
                        window.selection = []
                    }
                    .onChange(of: model.window.reveal) { _, hour in
                        // A new event made from the menu may be out of sight:
                        // scroll to it, so its card has somewhere to hang.
                        guard let hour else { return }
                        proxy.scrollTo("hour-\(max(1, hour - 3))", anchor: .top)
                        model.window.reveal = nil
                    }
                }
            }
        }
    }

    private func hours(layouts: [DayLayout], others: [Member], metrics: GridMetrics, now: Date) -> some View {
        let window = model.window
        let today = Day(now)
        return ZStack(alignment: .topLeading) {
            // The hours: a row each, to scroll to, with its line and label.
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 0) {
                        Text(hour == 0 ? "" : CalendarRules.hourLabel(hour))
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .frame(width: MacStyle.gutter - 8, alignment: .trailing)
                            .offset(y: -7)
                        Rectangle().fill(CalendarStyle.line).frame(height: 1).padding(.leading, 8)
                    }
                    .frame(height: MacStyle.hourHeight, alignment: .top)
                    // What's scrolled to: a little above the next hour's line,
                    // so that hour's label, which sits on the line, isn't cut.
                    .overlay(alignment: .bottom) { Color.clear.frame(height: 12).id("hour-\(hour + 1)") }
                }
            }
            ForEach(Array(layouts.enumerated()), id: \.element.day) { index, layout in
                DayStripe(
                    layout: layout, index: index, days: days, others: others, metrics: metrics,
                    isToday: layout.day == today
                )
                .frame(width: metrics.dayWidth, height: MacStyle.hourHeight * 24, alignment: .topLeading)
                .offset(x: metrics.x(index))
            }
            if let index = days.firstIndex(of: today) {
                NowLine(minutes: CalendarRules.minutes(now, in: store.board.calendar(on: today)))
                    .frame(width: style == .day ? metrics.width - MacStyle.gutter + 6 : metrics.dayWidth + 6)
                    .offset(x: metrics.x(index) - 6)
            }
            // What's being drawn or moved, and a new event while its card is open.
            if let drag = window.drag ?? window.ghost, let index = days.firstIndex(of: drag.day) {
                GhostBlock(drag: drag, title: drag.event.flatMap { store.board.item($0)?.title }, color: ghostColor(drag))
                    .frame(width: metrics.cardsWidth - 2, height: max(GridMetrics.y(drag.end) - GridMetrics.y(drag.start), 14))
                    .popover(item: cardBinding(GridAnchor.new), attachmentAnchor: .rect(.bounds), arrowEdge: .trailing) { card in
                        EventPopover(request: card)
                    }
                    .offset(x: metrics.x(index) + 1, y: GridMetrics.y(drag.start))
                    .allowsHitTesting(false)
            }
            if let peek = window.peek, window.card == nil {
                PeekBubble(item: peek.item)
                    .offset(x: peek.x > 260 + MacStyle.gutter ? peek.x - 252 : peek.x + 14, y: max(peek.y - 6, 4))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(width: metrics.width, height: MacStyle.hourHeight * 24, alignment: .topLeading)
        .coordinateSpace(.named("grid"))
        // Room for the first hour's label, which sits on its line.
        .padding(.top, 10)
        .padding(.bottom, 16)
        .animation(.easeOut(duration: 0.12), value: window.peek)
    }

    private func ghostColor(_ drag: GridDrag) -> String {
        drag.event.flatMap { store.board.item($0)?.color } ?? store.board.member(me)?.color ?? CalendarRules.familyColor
    }

    private func cardBinding(_ anchor: String) -> Binding<CardRequest?> {
        let window = model.window
        return Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        )
    }
}

/// The event card in a popover off whatever was clicked.
struct EventPopover: View {
    let request: CardRequest
    @Environment(AppModel.self) private var model

    var body: some View {
        let window = model.window
        // A school day's drive block: its School week, the day and drive
        // picked out.
        if let school = model.store.schoolDrive(request.itemID) {
            SchoolWeekCard(
                request: SchoolWeekRequest(week: school.day.day.weekStart(), day: school.day.day, duty: school.duty),
                report: { window.report($0) }
            )
                .environment(model.store)
                .tint(CalendarStyle.accent)
        } else {
            card(window)
        }
    }

    private func card(_ window: WindowState) -> some View {
        EventCardMac(
            request: request, me: model.me, maxHeight: 600,
            report: { window.report($0) }, close: { window.closeCard() },
            added: { day in if model.prefs.view == .day { window.day = day } },
            openTrip: { id in model.showTrip(id) },
            offerUndo: { window.offerUndo($0) },
            onPutAway: { window.keepCard = $0 }
        )
        .id(request.id)
        .frame(width: 372)
        .environment(model.store)
        .tint(CalendarStyle.accent)
    }
}

/// One day of the grid: the member's own cards, and the family beside them.
private struct DayStripe: View {
    let layout: DayLayout
    let index: Int
    let days: [Day]
    let others: [Member]
    let metrics: GridMetrics
    let isToday: Bool
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private var window: WindowState { model.window }
    private var day: Day { layout.day }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The day's own ground: today a touch warmer, a rule down its left.
            Rectangle()
                .fill(isToday && metrics.style == .week ? CalendarStyle.accent.opacity(0.05) : .clear)
            Rectangle().fill(CalendarStyle.faintLine).frame(width: 1)

            // Empty grid: drag to draw a new event, double-click for an
            // hour, right-click for the menu of the half hour under it.
            EmptyGrid(day: day, style: metrics.style, compose: compose)
                .frame(width: metrics.style == .week ? metrics.dayWidth : metrics.cardsWidth)

            if let mine = layout.columns.first {
                // Travel time first, so the cards sit over it.
                ForEach(mine.blocks) { block in
                    CardTravel(block: block, day: day, member: mine.member.email, metrics: metrics)
                }
                ForEach(mine.blocks) { block in
                    BlockCard(block: block, day: day, days: days, metrics: metrics)
                }
            }
            switch metrics.style {
            case .week:
                ForEach(layout.weekLines) { line in
                    LineTravel(
                        travel: store.board.travel(line.members[0].email, line.item.id), from: line.from, to: line.to,
                        color: line.members[0].color, x: metrics.laneX(line.lane) + MacStyle.lane / 2, hidden: line.item.hidden,
                        hourHeight: MacStyle.hourHeight
                    )
                }
                ForEach(layout.weekLines) { line in
                    FamilyLine(line: line, day: day, x: metrics.laneX(line.lane), gridX: metrics.x(index) + metrics.laneX(line.lane))
                }
            case .day:
                ForEach(Array(layout.columns.dropFirst().enumerated()), id: \.element.id) { n, column in
                    ForEach(column.blocks.filter { showsPin($0) }) { block in
                        LineTravel(
                            travel: store.board.travel(column.member.email, block.item.id), from: block.start, to: block.end,
                            color: block.item.color, x: metrics.pinX(n) + MacStyle.pinColumn / 2, hidden: block.item.hidden,
                            hourHeight: MacStyle.hourHeight
                        )
                        FamilyPin(block: block, day: day, member: column.member, x: metrics.pinX(n))
                    }
                }
            }
            if metrics.style == .day {
                PinLabels(layout: layout, x: metrics.labelsX, width: max(0, metrics.dayWidth - metrics.labelsX - 8))
            }
        }
    }

    /// As on the phone: a drive on its own gets no pin, nor does going along
    /// to an event that's already a card in the member's own column.
    private func showsPin(_ block: DayBlock) -> Bool {
        switch block.kind {
        case .own: true
        case .drive: false
        case .attending: !layout.inWideColumn.contains(block.item.id)
        }
    }

    private func compose(from start: Int, to end: Int) {
        guard let me = model.me ?? store.board.members.first?.email else { return }
        window.compose(for: me, on: day, from: start, to: min(end, 24 * 60), in: store)
    }
}

/// A day's empty grid: dragging draws a new event, a double-click makes an
/// hour, and a right-click has the day's menu for the half hour under the
/// pointer (a new event there, the copied one pasted there).
private struct EmptyGrid: View {
    let day: Day
    let style: WindowView
    let compose: (Int, Int) -> Void
    @Environment(AppModel.self) private var model
    /// The half hour under the pointer, followed so the menu can name it.
    @State private var hover = 9 * 60

    var body: some View {
        let window = model.window
        Color.clear
            .contentShape(.rect)
            .onContinuousHover(coordinateSpace: .named("grid")) { phase in
                guard case .active(let point) = phase else { return }
                let half = Self.halfHour(at: point.y)
                if half != hover { hover = half }
            }
            .onTapGesture(count: 2, coordinateSpace: .named("grid")) { point in
                let start = Self.halfHour(at: point.y)
                compose(start, start + 60)
            }
            .onTapGesture {
                window.peek = nil
                window.selection = []
            }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("grid"))
                    .onChanged { drag in
                        let a = GridMetrics.minutes(at: drag.startLocation.y)
                        let b = GridMetrics.minutes(at: drag.location.y)
                        let (start, end) = a <= b ? (a, max(b, a + 15)) : (b, max(a, b + 15))
                        window.drag = GridDrag(kind: .create, day: day, start: start, end: min(end, 24 * 60))
                    }
                    .onEnded { _ in
                        guard let drag = window.drag, drag.kind == .create else { return }
                        window.drag = nil
                        compose(drag.start, max(drag.end, drag.start + 30))
                    }
            )
            .contextMenu { DayMenu(day: day, minutes: hover, showDay: style == .week, showWeek: style == .day) }
    }

    /// The half hour a height on the grid is in.
    static func halfHour(at y: CGFloat) -> Int {
        min(max(Int(y / MacStyle.hourHeight * 2), 0) * 30, 23 * 60 + 30)
    }
}

/// One of the member's own blocks: a card that opens the event, moves when
/// dragged, and ends later or sooner when its lower edge is.
private struct BlockCard: View {
    let block: DayBlock
    let day: Day
    let days: [Day]
    let metrics: GridMetrics
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private var window: WindowState { model.window }
    private var item: EventItem { block.item }

    /// Whether it can be dragged: an event that can be edited here.
    private var movable: Bool {
        block.kind != .drive && !item.event.allDay && store.board.isEditable(item.event)
    }

    private var rect: CGRect {
        let lane = (metrics.cardsWidth - 2) / CGFloat(block.lanes)
        let trueHeight = GridMetrics.y(block.end) - GridMetrics.y(block.start)
        let height = max(trueHeight, 18)
        // A short drop-off grows upward, so its end still meets the event.
        let top = block.kind == .drive && item.event.driveDuty != .pickup ? GridMetrics.y(block.end) - height : GridMetrics.y(block.start)
        return CGRect(x: 1 + lane * CGFloat(block.lane), y: top, width: max(lane - 2, 6), height: height - 1.5)
    }

    var body: some View {
        let rect = rect
        let anchor = GridAnchor.card(day, item.id)
        let dragged = window.drag?.event == item.id
        let selected = window.isSelected(item, in: store.board)
        // Picked out with others being dragged: it goes along.
        let along = selected && movable ? window.groupMove : nil
        Group {
            switch block.kind {
            case .own: OwnCard(item: item, height: rect.height, width: rect.width, selected: selected)
            case .drive: DriveCard(item: item, height: rect.height, compact: rect.width < 110)
            case .attending(let eventStart, let eventEnd):
                AttendingCard(
                    item: item, height: rect.height,
                    legTop: GridMetrics.y(eventStart) - GridMetrics.y(block.start),
                    legBottom: max(0, GridMetrics.y(block.end) - GridMetrics.y(eventEnd))
                )
            }
        }
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        .selectionRing(selected && block.kind != .own, color: item.color)
        .clashFlash(window.clashFocus?.flash(item))
        .contentShape(.rect)
        .onTapGesture { window.click(item, anchor: anchor, in: store) }
        .gesture(move, isEnabled: movable)
        .overlay(alignment: .bottom) {
            if movable, rect.height >= 22 {
                Color.clear
                    .frame(height: 6)
                    .contentShape(.rect)
                    .onHover { inside in
                        if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                    }
                    .gesture(resize)
            }
        }
        .popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), attachmentAnchor: .rect(.bounds), arrowEdge: .trailing) { card in
            EventPopover(request: card)
        }
        .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
        .opacity(dragged ? 0.3 : along != nil ? 0.85 : item.hidden ? 0.5 : 1)
        .shadow(color: .black.opacity(along != nil ? 0.18 : 0), radius: 4, y: 2)
        .offset(
            x: rect.minX + CGFloat(along?.days ?? 0) * metrics.dayWidth,
            y: rect.minY + GridMetrics.y(along?.minutes ?? 0)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(CalendarRules.timeRange(item.event, in: item.calendar()))")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    /// The event's own start and end on the grid (a block can be longer: the
    /// drives fused onto an event the member is going to).
    private var span: Span { CalendarRules.span(item.event, in: item.calendar()) }

    private var move: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("grid"))
            .onChanged { drag in
                let span = span
                let shift = Int((drag.translation.height / MacStyle.hourHeight * 60 / 15).rounded()) * 15
                let length = span.end - span.start
                let start = min(max(span.start + shift, 0), 24 * 60 - 15)
                let over = days[metrics.day(at: drag.location.x)]
                window.peek = nil
                if window.inGroup(item, in: store.board) {
                    // Several picked out: they all go, by as much.
                    window.groupMove = GroupMove(days: day.days(to: over), minutes: start - span.start)
                    return
                }
                window.drag = GridDrag(kind: .move(item.id), day: over, start: start, end: start + length)
            }
            .onEnded { _ in
                if let group = window.groupMove {
                    window.groupMove = nil
                    model.moveSelection(group)
                    return
                }
                guard let drag = window.drag, drag.kind == .move(item.id) else { return }
                window.drag = nil
                let span = span
                guard drag.day != day || drag.start != span.start else { return }
                var after = store.cardDraft(for: item)
                let before = after
                CalendarRules.moveStart(&after.event, to: drag.day.at(minutes: drag.start, in: store.board.calendar(on: drag.day)))
                save(before, after)
            }
    }

    private var resize: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("grid"))
            .onChanged { drag in
                let span = span
                let shift = Int((drag.translation.height / MacStyle.hourHeight * 60 / 15).rounded()) * 15
                let end = min(max(span.end + shift, span.start + 15), 24 * 60)
                window.drag = GridDrag(kind: .resize(item.id), day: day, start: span.start, end: end)
            }
            .onEnded { _ in
                guard let drag = window.drag, drag.kind == .resize(item.id) else { return }
                window.drag = nil
                guard drag.end != span.end else { return }
                var after = store.cardDraft(for: item)
                let before = after
                CalendarRules.moveEnd(&after.event, to: day.at(minutes: drag.end, in: store.board.calendar(on: day)))
                save(before, after)
            }
    }

    /// A drag's change, made at once. A repeating event asks first whether
    /// it's this one or all of them.
    private func save(_ before: CardDraft, _ after: CardDraft) {
        let save = CardSave(event: item.event, before: before, after: after)
        if CalendarRules.repeats(item.event) {
            window.pending = PendingSave(save: save)
        } else {
            let window = window
            store.save(save) { window.report($0) }
        }
    }
}

/// The member's own event: a washed card with a bar of its colour, and as
/// much as its size has room for.
private struct OwnCard: View {
    let item: EventItem
    let height: CGFloat
    let width: CGFloat
    /// Picked out: filled with its colour, the words in white.
    var selected = false
    @Environment(CalendarStore.self) private var store

    private var fill: Color { selected ? CalendarStyle.muted(item.color) : CalendarStyle.wash(item.color) }

    var body: some View {
        let ink = selected ? Color.white : CalendarStyle.ink(item.color)
        let guests = GuestMark.of(item, in: store.board)
        HStack(alignment: .top, spacing: 0) {
            Rectangle().fill(selected ? CalendarStyle.ink(item.color) : CalendarStyle.muted(item.color)).frame(width: 3.5)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if store.isStarred(item) { StarMark(size: 8.5).foregroundStyle(ink) }
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(height >= 58 ? 2 : 1)
                    if item.alert { ConflictMark(label: item.alertLabel) }
                    if height < 38, width >= 70, let guests { GuestMark(mark: guests, compact: true).foregroundStyle(ink.opacity(0.75)) }
                    Spacer(minLength: 0)
                    if height < 38 { trailing(onlyUnset: true) }
                }
                if height >= 38 {
                    HStack(spacing: 4) {
                        Text(CalendarRules.timeRange(item.event, in: item.calendar()))
                            .font(.system(size: 10.5))
                            .foregroundStyle(ink.opacity(0.75))
                            .lineLimit(1)
                            .layoutPriority(1)
                        if let guests {
                            GuestMark(mark: guests, compact: width < 110).foregroundStyle(ink.opacity(0.75))
                        }
                        Spacer(minLength: 0)
                        trailing(onlyUnset: false)
                    }
                }
                if height >= 72, let place = CalendarRules.whereLine(item.event) {
                    Label(place.text, systemImage: place.call ? "video" : "mappin")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 10.5))
                        .foregroundStyle(ink.opacity(0.65))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill)
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
        .help(ifAny: guests.map { "Invited: \($0.names)" })
    }

    @ViewBuilder
    private func trailing(onlyUnset: Bool) -> some View {
        if width >= 110 {
            DutyGlyphs(item: item, onlyUnset: onlyUnset)
            Faces(emails: item.attendees, size: 14, limit: width >= 170 ? 3 : 2, ring: fill)
        }
    }
}

/// A drive: travel (`TravelStrip`) in the kid's colour, with its title.
private struct DriveCard: View {
    let item: EventItem
    let height: CGFloat
    let compact: Bool

    var body: some View {
        TravelStrip(
            color: item.color, label: compact ? Self.short(item.event.title) : item.event.title, height: height,
            labelAtBottom: item.event.driveDuty != .pickup, drive: true
        )
    }

    /// "18 min" from "Drop off Sebastian @ 4:30pm (18 min drive)".
    static func short(_ title: String) -> String {
        if let open = title.lastIndex(of: "("), let close = title.lastIndex(of: ")"), open < close {
            let inside = title[title.index(after: open)..<close]
            if inside.hasSuffix(" drive") { return String(inside.dropLast(" drive".count)) }
        }
        return title
    }
}

/// Someone else's event the member is going to, with their drives there and
/// back fused on, drawn as all travel is (`TravelStrip`).
private struct AttendingCard: View {
    let item: EventItem
    let height: CGFloat
    let legTop: CGFloat
    let legBottom: CGFloat
    @Environment(CalendarStore.self) private var store

    /// The seam between a drive and the event, as between any two cards.
    private static let seam: CGFloat = 1.5

    var body: some View {
        VStack(spacing: Self.seam) {
            if legTop > Self.seam + 2 { leg(legTop - Self.seam, atBottom: true) }
            core
            if legBottom > Self.seam + 2 { leg(legBottom - Self.seam, atBottom: false) }
        }
        .help(ifAny: GuestMark.of(item, in: store.board).map { "Invited: \($0.names)" })
    }

    private func leg(_ height: CGFloat, atBottom: Bool) -> some View {
        let minutes = Int((height + Self.seam) / MacStyle.hourHeight * 60 + 0.5)
        return TravelStrip(color: item.color, label: Travel.length(minutes), height: height, labelAtBottom: atBottom, drive: true)
            .frame(height: height)
    }

    private var core: some View {
        let room = height - legTop - legBottom
        return HStack(alignment: .top, spacing: 5) {
            Avatar(member: store.board.member(item.event.memberEmail), size: 15)
                .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
                Text.starred(store.isStarred(item), item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(room >= 58 ? 2 : 1)
                if room >= 38 {
                    HStack(spacing: 4) {
                        Text(CalendarRules.timeRange(item.event, in: item.calendar()))
                            .font(.system(size: 10.5))
                            .lineLimit(1)
                            .layoutPriority(1)
                        if let guests = GuestMark.of(item, in: store.board) {
                            GuestMark(mark: guests, compact: false)
                        }
                    }
                    .opacity(0.85)
                }
            }
            .foregroundStyle(.white.opacity(0.96))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CalendarStyle.muted(item.color))
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
    }
}

#if DEBUG
/// For `--render-week`: the grid's days from `fromHour` to `toHour`, with no
/// scroll view, header or now line, so it can be drawn into a picture.
struct GridPreview: View {
    let days: [Day]
    let style: WindowView
    let width: CGFloat
    var fromHour = 8
    var toHour = 21
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        var shown = model.prefs.shown(store.board.members)
        if let me = model.me, !shown.contains(where: { $0.email == me }), let mine = store.board.member(me) { shown.append(mine) }
        let members = DayLayout.order(shown, me: model.me)
        let others = Array(members.dropFirst())
        let layouts = days.map {
            DayLayout.build(day: $0, board: store.board, shown: members, me: model.me, showHidden: false, bars: true)
        }
        let metrics = GridMetrics(width: width, days: days.count, others: others.count, style: style)
        return ZStack(alignment: .topLeading) {
            ForEach(fromHour..<toHour, id: \.self) { hour in
                Rectangle().fill(CalendarStyle.line).frame(width: width - MacStyle.gutter, height: 1)
                    .offset(x: MacStyle.gutter, y: GridMetrics.y(hour * 60))
                Text(CalendarRules.hourLabel(hour)).font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .offset(x: 6, y: GridMetrics.y(hour * 60) - 7)
            }
            ForEach(Array(layouts.enumerated()), id: \.element.day) { index, layout in
                DayStripe(layout: layout, index: index, days: days, others: others, metrics: metrics, isToday: false)
                    .frame(width: metrics.dayWidth, height: MacStyle.hourHeight * 24, alignment: .topLeading)
                    .offset(x: metrics.x(index))
            }
        }
        .frame(width: width, height: MacStyle.hourHeight * 24, alignment: .topLeading)
        .offset(y: -GridMetrics.y(fromHour * 60) + 10)
        .frame(width: width, height: GridMetrics.y((toHour - fromHour) * 60) + 10, alignment: .topLeading)
        .clipped()
    }
}

/// For `--render-guests`: the member's own card at a size, as the grid draws it.
struct OwnCardPreview: View {
    let item: EventItem
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        OwnCard(item: item, height: height, width: width).frame(width: width, height: height)
    }
}
#endif

/// Week: someone else's event as a thin line in their lane. Solid for their
/// own; hollow when they're going along to someone else's. When several of
/// the family are at it, one line striped like a barber's pole in all their
/// colours (faded when it's none of theirs). The pointer over it says what
/// it is, a click opens it.
private struct FamilyLine: View {
    let line: WeekLine
    let day: Day
    /// Where the lane starts in the day, and in the grid.
    let x: CGFloat
    let gridX: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let window = model.window
        let item = line.item
        let member = line.members[0]
        let anchor = GridAnchor.line(day, member.email, item.id)
        let top = GridMetrics.y(line.from)
        let height = max(GridMetrics.y(line.to) - top, 8) - 1.5
        let colors = line.members.map { CalendarStyle.muted($0.color) }
        let color = colors[0]
        let selected = window.isSelected(item, in: store.board)
        let hot = selected || window.peek?.item.id == item.id || (window.card?.itemID == item.id && window.cardAnchor == anchor)
        Group {
            if colors.count > 1 {
                BarberPole(colors: colors)
                    .clipShape(Capsule())
                    .opacity(line.owned ? 1 : 0.55)
            } else if !line.owned {
                Capsule().strokeBorder(color.opacity(0.85), lineWidth: 1)
            } else {
                Capsule().fill(color)
            }
        }
        .frame(width: hot ? 5 : 3, height: height)
        .clashFlash(window.clashFocus?.flash(item), cornerRadius: 2.5)
        .frame(width: MacStyle.lane, height: height)
        // Starred: a tiny star on top of the line, to spot without hovering.
        .overlay(alignment: .top) {
            if store.isStarred(item) {
                StarMark(size: 7).foregroundStyle(color).offset(y: -8.5).allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .onHover { inside in
            if inside {
                window.peek = Peek(item: item, x: gridX, y: top)
            } else if window.peek?.item.id == item.id {
                window.peek = nil
            }
        }
        .onTapGesture { window.click(item, anchor: anchor, in: store) }
        .popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), attachmentAnchor: .rect(.bounds), arrowEdge: .trailing) { card in
            EventPopover(request: card)
        }
        .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
        .opacity(item.hidden ? 0.5 : 1)
        .offset(x: x, y: top)
        .animation(.snappy(duration: 0.15), value: hot)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ListFormatter.localizedString(byJoining: line.members.map(\.firstName))): \(item.title), \(CalendarRules.timeRange(item.event, in: item.calendar()))")
        .accessibilityAddTraits(.isButton)
    }
}

/// Diagonal bands of each colour in turn, like a barber's pole, filling
/// whatever it's given.
private struct BarberPole: View {
    let colors: [Color]
    /// How tall each band is, measured down the line.
    var band: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            // Bands slope up to the right at 45°, so start one width above
            // the top and run to the bottom. Each reaches a little under the
            // next, so no seam of the ground shows between them.
            var y = -size.width
            var n = 0
            while y < size.height {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y + size.width))
                path.addLine(to: CGPoint(x: size.width, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y + band + 0.5))
                path.addLine(to: CGPoint(x: 0, y: y + size.width + band + 0.5))
                path.closeSubpath()
                context.fill(path, with: .color(colors[n % colors.count]))
                y += band
                n += 1
            }
        }
    }
}

/// Day: someone else's event as a pin in their column, their face at its
/// start; fainter, with a ring for a face, when they're only going along.
private struct FamilyPin: View {
    let block: DayBlock
    let day: Day
    let member: Member
    let x: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let window = model.window
        let item = block.item
        let anchor = GridAnchor.line(day, member.email, item.id)
        let top = GridMetrics.y(block.start)
        let height = max(GridMetrics.y(block.end) - top, 12)
        let attending: Bool = { if case .attending = block.kind { true } else { false } }()
        let (coreTop, coreHeight): (CGFloat, CGFloat) = {
            if case .attending(let eventStart, let eventEnd) = block.kind {
                return (GridMetrics.y(eventStart) - top, max(GridMetrics.y(eventEnd) - GridMetrics.y(eventStart), 2))
            }
            return (0, height)
        }()
        let color = CalendarStyle.muted(item.color)
        let selected = window.isSelected(item, in: store.board)
        ZStack(alignment: .top) {
            if attending {
                Capsule().fill(color.opacity(selected ? 0.4 : 0.18)).frame(width: selected ? 4.5 : 2.5, height: height)
                Capsule().fill(color.opacity(selected ? 0.9 : 0.45)).frame(width: selected ? 4.5 : 2.5, height: coreHeight).offset(y: coreTop)
                Circle()
                    .fill(CalendarStyle.ground)
                    .overlay(Circle().strokeBorder(color.opacity(0.75), lineWidth: 2))
                    .frame(width: 9, height: 9)
                    .offset(y: coreTop - 4.5)
            } else {
                Capsule().fill(color).frame(width: selected ? 4.5 : 2.5, height: height)
                Avatar(member: store.board.member(item.event.memberEmail), size: 22)
                    .overlay(Circle().strokeBorder(CalendarStyle.ground, lineWidth: 1.5))
                    .padding(selected ? 2 : 0)
                    .overlay { if selected { Circle().strokeBorder(CalendarStyle.ink(item.color), lineWidth: 2) } }
                    .overlay(alignment: .topTrailing) {
                        if store.isStarred(item) {
                            StarMark(size: 7.5).foregroundStyle(color).offset(x: 5, y: -3)
                        }
                    }
                    .offset(y: selected ? -13 : -11)
            }
        }
        .frame(width: MacStyle.pinColumn, height: height, alignment: .top)
        .clashFlash(window.clashFocus?.flash(item), cornerRadius: 8, inset: -2)
        .contentShape(.rect)
        .onTapGesture { window.click(item, anchor: anchor, in: store) }
        .popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), attachmentAnchor: .rect(.bounds), arrowEdge: .trailing) { card in
            EventPopover(request: card)
        }
        .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
        .help("\(item.title), \(CalendarRules.timeRange(item.event, in: item.calendar()))")
        .opacity(item.hidden ? 0.5 : 1)
        .offset(x: x, y: top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(member.firstName): \(item.title), \(CalendarRules.timeRange(item.event, in: item.calendar()))")
        .accessibilityAddTraits(.isButton)
    }
}

/// Day: the names of the family's events, beside their pins, where there's
/// room. One label for the same thing at the same time; a label that would
/// sit on another moves down.
private struct PinLabels: View {
    let layout: DayLayout
    let x: CGFloat
    let width: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    private struct Entry: Identifiable {
        var item: EventItem
        var start: Int
        var y: CGFloat
        var id: UUID { item.id }
    }

    private var entries: [Entry] {
        var seen = Set<String>()
        var out: [Entry] = []
        let blocks = layout.columns.dropFirst()
            .flatMap(\.blocks)
            .filter { $0.kind == .own }
            .sorted { ($0.start, $0.item.title) < ($1.start, $1.item.title) }
        var floor: CGFloat = -100
        for block in blocks {
            guard seen.insert("\(block.start)|\(block.item.title.lowercased())").inserted else { continue }
            let y = max(GridMetrics.y(block.start) - 8, floor)
            floor = y + 17
            out.append(Entry(item: block.item, start: block.start, y: y))
        }
        return out
    }

    var body: some View {
        if width >= 120 {
            let window = model.window
            ForEach(entries) { entry in
                let item = entry.item
                let selected = window.isSelected(item, in: store.board)
                Button {
                    window.click(item, anchor: GridAnchor.card(layout.day, item.id), in: store)
                } label: {
                    Text("\(Text(CalendarRules.shortClock(item.event.start, in: item.calendar())).foregroundStyle(CalendarStyle.ink(item.color).opacity(0.6)))  \(Text.starred(store.isStarred(item), item.title).foregroundStyle(CalendarStyle.ink(item.color)))")
                        .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(width: width, alignment: .leading)
                        .clashFlash(window.clashFocus?.flash(item), cornerRadius: 4, inset: -4)
                        .background {
                            if selected {
                                CalendarStyle.wash(item.color, 0.4)
                                    .clipShape(.rect(cornerRadius: 4, style: .continuous))
                                    .padding(.horizontal, -4)
                                    .padding(.vertical, -1)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .popover(item: Binding(
                    get: { window.cardAnchor == GridAnchor.card(layout.day, item.id) ? window.card : nil },
                    set: { if $0 == nil, window.cardAnchor == GridAnchor.card(layout.day, item.id) { window.closeCard() } }
                ), attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) { card in
                    EventPopover(request: card)
                }
                .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: GridAnchor.card(layout.day, item.id), model: model)) }
                .opacity(item.hidden ? 0.5 : 1)
                .offset(x: x, y: entry.y)
            }
        }
    }
}

/// Where a new event is being drawn, or a moved one will land.
private struct GhostBlock: View {
    let drag: GridDrag
    let title: String?
    let color: String

    var body: some View {
        let ink = CalendarStyle.ink(color)
        VStack(alignment: .leading, spacing: 0) {
            Text(title ?? "New event")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Text("\(clock(drag.start)) – \(clock(drag.end))")
                .font(.system(size: 10.5, design: .rounded))
                .opacity(0.8)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CalendarStyle.wash(color, 0.34), in: .rect(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(CalendarStyle.muted(color), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])))
        .clipped()
    }

    private func clock(_ minutes: Int) -> String {
        let h = minutes / 60 % 24
        return String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, minutes % 60, h < 12 ? "AM" : "PM")
    }
}

/// The pointer is over someone else's event: who, what and when.
private struct PeekBubble: View {
    let item: EventItem
    @Environment(CalendarStore.self) private var store

    var body: some View {
        HStack(spacing: 8) {
            Avatar(member: store.board.member(store.board.opened(item).event.memberEmail), size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text.starred(store.isStarred(item), item.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(CalendarRules.timeRange(item.event, in: item.calendar()))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(width: 238, alignment: .leading)
        .paperGlass(14)
    }
}

/// Now, as a line across today.
private struct NowLine: View {
    let minutes: Int

    var body: some View {
        HStack(spacing: 0) {
            Circle().fill(CalendarStyle.now).frame(width: 7, height: 7)
            Rectangle().fill(CalendarStyle.now).frame(height: 1.2)
        }
        .offset(y: GridMetrics.y(minutes) - 3.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The top of the grid: each day's name and date (a click goes to that day),
/// the trip's time on a day away, and the day's all-day events.
private struct GridHeader: View {
    let days: [Day]
    let layouts: [DayLayout]
    /// Everyone shown, for whose bars to draw.
    let members: [Member]
    let others: [Member]
    let metrics: GridMetrics
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let today = Day.today()
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: MacStyle.gutter, height: 1)
                ForEach(layouts, id: \.day) { layout in
                    title(layout.day, today: today)
                        .frame(width: metrics.dayWidth, alignment: .topLeading)
                }
            }
            // A trip's band runs across its days, over the all-day events;
            // stays, cars and long all-day events share its rows.
            TripBands(days: days, members: Set(members.map(\.email)), metrics: metrics)
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: MacStyle.gutter, height: 1)
                ForEach(layouts, id: \.day) { layout in
                    VStack(alignment: .leading, spacing: 4) { allDay(layout) }
                        .frame(width: metrics.dayWidth, alignment: .topLeading)
                }
            }
            .padding(.bottom, 6)
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func title(_ day: Day, today: Day) -> some View {
        let isToday = day == today
        let date = day.at(minutes: 12 * 60)
        HStack(alignment: .center, spacing: 6) {
            Button {
                model.window.day = day
                if metrics.style == .week { model.prefs.view = .day }
            } label: {
                HStack(spacing: 6) {
                    Text(date.formatted(.dateTime.weekday(metrics.style == .day ? .wide : .abbreviated)))
                        .font(.system(size: metrics.style == .day ? 20 : 12, weight: .semibold, design: metrics.style == .day ? .serif : .default))
                        .foregroundStyle(isToday ? CalendarStyle.accent : metrics.style == .day ? .primary : .secondary)
                    Text("\(day.day)")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday ? .white : .primary)
                        .frame(minWidth: 24, minHeight: 24)
                        .background { if isToday { Circle().fill(CalendarStyle.olive) } }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(metrics.style == .week)
            .help(metrics.style == .week ? "Show this day" : "")
            // A day away from home says whose time it's in; a week's column
            // has room for the place alone.
            if let note = store.board.zoneNote(on: day), let place = store.board.zonePlace(on: day) {
                Label(metrics.style == .week ? place : note, systemImage: "globe.americas.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(CalendarStyle.accent)
                    .lineLimit(1)
                    .help("Times shown in \(note)")
            }
            SchoolOffLabel(day: day)
            Spacer(minLength: 0)
            // Day: whose pins are whose.
            if metrics.style == .day {
                Color.clear.frame(width: 0, height: 24)
                    .overlay(alignment: .leading) {
                        HStack(spacing: 0) {
                            ForEach(others) { member in
                                Avatar(member: member, size: 22)
                                    .frame(width: MacStyle.pinColumn)
                                    .help(member.firstName)
                                    .contextMenu {
                                        Button("Hide \(member.firstName)", systemImage: "eye.slash") {
                                            model.prefs.hidden.insert(member.email)
                                        }
                                    }
                            }
                        }
                        .fixedSize()
                        .offset(x: metrics.pinX(0) - metrics.dayWidth + 8)
                    }
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 8)
        .frame(height: 28)
        .contentShape(.rect)
        .contextMenu { DayMenu(day: day, showDay: metrics.style == .week, showWeek: metrics.style == .day) }
    }

    /// The day's all-day events as chips: only the signed-in member's own,
    /// and the ones they're going to. The rest of the family's birthdays and
    /// days off are theirs to see.
    @ViewBuilder
    private func allDay(_ layout: DayLayout) -> some View {
        let window = model.window
        let items = layout.columns.flatMap(\.allDay).filter(\.involved)
        let width = (metrics.style == .week ? metrics.dayWidth : metrics.cardsWidth) - 6
        ForEach(items.prefix(4)) { item in
            let anchor = GridAnchor.allDay(layout.day, item.id)
            let selected = window.isSelected(item, in: store.board)
            Button {
                window.click(item, anchor: anchor, in: store)
            } label: {
                Text.starred(store.isStarred(item), item.title)
                    .font(.system(size: 11, weight: item.involved ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.white : CalendarStyle.ink(item.color))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(width: width, height: 18, alignment: .leading)
                    .background(
                        selected ? CalendarStyle.muted(item.color) : CalendarStyle.wash(item.color, item.involved ? 0.26 : 0.1),
                        in: .rect(cornerRadius: 5, style: .continuous)
                    )
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .popover(item: Binding(
                get: { window.cardAnchor == anchor ? window.card : nil },
                set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
            ), attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) { card in
                EventPopover(request: card)
            }
            .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
            .opacity(item.hidden ? 0.5 : 1)
            .padding(.leading, 3)
        }
        if items.count > 4 {
            Text("+\(items.count - 4) more")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .padding(.leading, 9)
        }
    }
}

/// An event that runs across days in the week's header: a stay from
/// check-in to check-out, a rental car, an all-day event of two days or more.
/// A click opens the event's card.
struct SpanBar: View {
    let item: EventItem
    /// Started before the first day shown, or runs past the last.
    let continued: Bool
    let goesOn: Bool
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let window = model.window
        let anchor = GridAnchor.bar(item.id)
        let symbol: String? = switch item.barKind {
        case .stay: "bed.double.fill"
        case .car: "car.fill"
        default: nil
        }
        let selected = window.isSelected(item, in: store.board)
        Button {
            window.click(item, anchor: anchor, in: store)
        } label: {
            HStack(spacing: 5) {
                if continued { Image(systemName: "chevron.left").font(.system(size: 8, weight: .bold)).opacity(0.6) }
                if let symbol { Image(systemName: symbol).font(.system(size: 9.5)) }
                if store.isStarred(item) { StarMark(size: 8.5) }
                Text(item.title).font(.system(size: 11, weight: item.involved ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                if goesOn { Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).opacity(0.6) }
            }
            .foregroundStyle(selected ? Color.white : CalendarStyle.ink(item.color))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                selected ? CalendarStyle.muted(item.color) : CalendarStyle.wash(item.color, item.involved ? 0.26 : 0.1),
                in: .rect(cornerRadius: 5, style: .continuous)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
        .popover(item: Binding(
            get: { window.cardAnchor == anchor ? window.card : nil },
            set: { if $0 == nil, window.cardAnchor == anchor { window.closeCard() } }
        ), attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) { card in
            EventPopover(request: card)
        }
        .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
        .opacity(item.hidden ? 0.5 : 1)
    }

    /// "Montage Deer Valley stay · Sat 13 3:00 PM – Wed 17 11:00 AM".
    private var help: String {
        let e = item.event
        guard let last = item.through else { return item.title }
        if e.allDay { return "\(item.title) · \(TripFormat.dates(item.day, last))" }
        let zone = item.zone ?? e.locationZone.flatMap(TimeZone.init(identifier:))
        let end = e.end.map { " – \(TripFormat.moment($0, in: zone))" } ?? ""
        return "\(item.title) · \(TripFormat.moment(e.start, in: zone))\(end)"
    }
}

/// The time the views take as now. A debug build can be told another
/// (`--now 14:45`), to look at a day partway through.
enum Clock {
    static func now(_ real: Date = Date()) -> Date {
        #if DEBUG
        let args = CommandLine.arguments
        if let at = args.firstIndex(of: "--now"), args.count > at + 1 {
            let parts = args[at + 1].split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 { return Day(real).at(minutes: parts[0] * 60 + parts[1]) }
        }
        #endif
        return real
    }
}
