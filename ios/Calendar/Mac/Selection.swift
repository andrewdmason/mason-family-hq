import AppKit
import SwiftUI

// Picking out events in the window, as in Calendar and the Finder.
//
// A click picks the event out and opens its card; it stays picked out once
// the card goes. ⌘- or ⇧-click adds an event to what's picked out, or takes
// it away, with no card. A click on empty grid or Escape picks out nothing;
// ⌘A picks out every one of the signed-in member's events in view.
//
// With several picked out, a right-click on one of them is a menu for them
// all (star, copy, duplicate, hide, delete), dragging one moves them all by
// as much, and the keys work on them: ⌫ deletes (asked first), ⌘C copies,
// ⌘D duplicates. A drive is picked out as the event it's for.

/// The events picked out, being dragged: whole days across, and minutes.
struct GroupMove: Equatable {
    var days: Int
    var minutes: Int
}

extension WindowState {
    /// A click on an event drawn in the window. Plain: it alone is picked
    /// out and its card opens. With ⌘ or ⇧: it's added to what's picked out
    /// (the event whose card is open staying in), or taken away.
    func click(_ item: EventItem, anchor: String, in store: CalendarStore) {
        let flags = NSApp.currentEvent?.modifierFlags ?? []
        guard !flags.intersection([.command, .shift]).isEmpty else {
            open(item, anchor: anchor, in: store)
            return
        }
        let id = store.board.opened(item).id
        closeTripCard()
        closeCard()
        peek = nil
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    /// A clash from the sidebar, shown on the grid: its day in view,
    /// scrolled to where it is, both its events picked out and flashing.
    /// Again on the same one flashes them again.
    func show(_ clash: PendingConflict, in store: CalendarStore) {
        closeCard()
        closeTripCard()
        peek = nil
        let focus = ClashFocus(clash, in: store.board)
        withAnimation(.snappy) { day = focus.day }
        selection = focus.picks
        clashFocus = focus
        reveal = CalendarRules.minutes(clash.moment, in: clash.a.calendar()) / 60
    }

    /// Whether the sidebar's row for `clash` is what's shown: it's the last
    /// picked and its events are still what's picked out.
    func isShown(_ clash: PendingConflict, in board: Board) -> Bool {
        guard let focus = clashFocus, !selection.isEmpty else { return false }
        return selection == focus.picks && focus.picks == Set([clash.a, clash.b].map { board.opened($0).id })
    }

    /// Whether the event drawn is picked out.
    func isSelected(_ item: EventItem, in board: Board) -> Bool {
        !selection.isEmpty && selection.contains(board.opened(item).id)
    }

    /// Whether it's one of several picked out, so what's done to it is
    /// done to them all.
    func inGroup(_ item: EventItem, in board: Board) -> Bool {
        selection.count > 1 && isSelected(item, in: board)
    }
}

extension AppModel {
    /// The events picked out that are still there, earliest first.
    var selectedItems: [EventItem] {
        window.selection.compactMap { store.board.item($0) }
            .sorted { ($0.event.start, $0.title) < ($1.event.start, $1.title) }
    }

    /// Every one of the signed-in member's events in view: their own and the
    /// ones they're going to, timed and all-day, not drives.
    func selectAll() {
        guard let me, let mine = store.board.member(me) else { return }
        var ids = Set<UUID>()
        for day in daysInView {
            let layout = DayLayout.build(day: day, board: store.board, shown: [mine], me: me, showHidden: prefs.showHidden, bars: true)
            for column in layout.columns {
                ids.formUnion(column.blocks.filter { $0.kind != .drive }.map(\.id))
                ids.formUnion(column.allDay.filter(\.involved).map(\.id))
            }
        }
        window.closeCard()
        window.selection = ids
    }

    /// Copy what's picked out: their words to the clipboard, a blank line
    /// between, and the events themselves to paste together.
    func copySelection() {
        let items = selectedItems
        guard items.count > 1 else {
            if let item = items.first { copy(item) }
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(items.map { EventCopy.text($0.event, in: $0.calendar()) }.joined(separator: "\n\n"), forType: .string)
        copied = CopiedEvent(drafts: items.map(copyDraft))
    }

    /// The ones picked out that can be changed here, copied where they are.
    func duplicateSelection() {
        let window = window
        let items = selectedItems.filter { store.board.isEditable($0.event) }
        if items.isEmpty, !window.selection.isEmpty {
            window.report(window.selection.count == 1 ? "This event can't be duplicated here." : "None of these can be duplicated here.")
        }
        for item in items {
            let event = item.event
            let day = event.allDay ? CalendarRules.day(of: event) : Day(event.start, in: item.calendar())
            store.addCopy(store.cardDraft(for: item), on: day, at: nil) { window.report($0) }
        }
        if let item = items.first {
            store.nameUndo(items.count == 1 ? "Duplicate “\(item.title)”" : "Duplicate \(items.count) Events")
        }
    }

    /// Star them all, or with every one starred already, unstar them all.
    func starSelection() {
        let items = selectedItems.filter { !$0.event.isDrive }
        let star = !items.allSatisfy { store.isStarred($0) }
        let window = window
        withAnimation(.snappy) {
            for item in items where store.isStarred(item) != star {
                store.toggleStar(item) { window.report($0) }
            }
        }
        if items.count > 1 { store.nameUndo("\(star ? "Star" : "Unstar") \(items.count) Events") }
    }

    /// Hide the ones that can be hidden from the member's own view.
    func hideSelection() {
        let window = window
        let hiding = selectedItems.filter { store.board.canHide($0) }
        for item in hiding {
            store.hide(item.event, series: false) { window.report($0) }
        }
        if hiding.count > 1 { store.nameUndo("Hide \(hiding.count) Events") }
        window.selection = []
    }

    /// The ones picked out that can be deleted here.
    var deletableSelection: [EventItem] {
        selectedItems.filter { store.board.isEditable($0.event) }
    }

    /// Ask before deleting what's picked out; say so when none of it can be.
    func askToDeleteSelection() {
        guard !window.selection.isEmpty else { return }
        if deletableSelection.isEmpty {
            window.report(window.selection.count == 1 ? "This event can't be deleted here." : "None of these can be deleted here.")
        } else {
            window.closeCard()
            window.deletingSelection = true
        }
    }

    /// Delete what's picked out that can be, with `series` every occurrence
    /// of the repeating ones (each series once).
    func deleteSelection(series: Bool) {
        let window = window
        var seriesGone = Set<String>()
        let deleting = deletableSelection
        for item in deleting {
            let event = item.event
            let whole = series && CalendarRules.repeats(event)
            if whole, let id = event.recurringEventID, !seriesGone.insert(id).inserted { continue }
            store.delete(event, series: whole) { window.report($0) }
        }
        if deleting.count > 1 { store.nameUndo("Delete \(deleting.count) Events") }
        window.selection = []
    }

    /// Whether dragging moves it: a timed event that can be changed here.
    func movable(_ item: EventItem) -> Bool {
        !item.event.isDrive && !item.event.allDay && !item.isBar && store.board.isEditable(item.event)
    }

    /// Move what's picked out by `move`, at once; with any of them
    /// repeating, after asking "this one or all of them" once for them all.
    func moveSelection(_ move: GroupMove) {
        guard move != GroupMove(days: 0, minutes: 0) else { return }
        var saves: [CardSave] = []
        for item in selectedItems where movable(item) {
            let span = CalendarRules.span(item.event, in: item.calendar())
            let start = min(max(span.start + move.minutes, 0), 24 * 60 - 15)
            let day = item.day.adding(days: move.days)
            var after = store.cardDraft(for: item)
            let before = after
            CalendarRules.moveStart(&after.event, to: day.at(minutes: start, in: store.board.calendar(on: day)))
            if after != before { saves.append(CardSave(event: item.event, before: before, after: after)) }
        }
        if saves.contains(where: { $0.event.map(CalendarRules.repeats) == true }) {
            window.pending = PendingSave(saves: saves)
        } else {
            let window = window
            for save in saves { store.save(save) { window.report($0) } }
            if saves.count > 1 { store.nameUndo("Move \(saves.count) Events") }
        }
    }
}

/// The menu on one of several events picked out: what can be done to them
/// all at once.
struct SelectionMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let items = model.selectedItems
        let board = store.board
        let starrable = items.filter { !$0.event.isDrive }
        let deletable = model.deletableSelection.count
        Section("\(items.count) Events") {
            if !starrable.isEmpty {
                StarButton(starred: starrable.allSatisfy { store.isStarred($0) }, shortcut: false) { model.starSelection() }
            }
            Button("Copy", systemImage: "doc.on.doc") { model.copySelection() }
                .keyboardShortcut("c")
            if items.contains(where: { board.isEditable($0.event) }) {
                Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicateSelection() }
                    .keyboardShortcut("d")
            }
            if items.contains(where: { board.canHide($0) }) {
                Button("Hide from My Calendar", systemImage: "eye.slash") { model.hideSelection() }
            }
        }
        Divider()
        Button("Select None", systemImage: "circle.dashed") { model.window.selection = [] }
        if deletable > 0 {
            Divider()
            Button(deletable == items.count ? "Delete \(deletable) Events…" : "Delete \(deletable) of Them…", systemImage: "trash", role: .destructive) {
                model.askToDeleteSelection()
            }
            .keyboardShortcut(.delete, modifiers: [])
        }
    }
}

extension View {
    /// The delete of what's picked out, asked first: for the window.
    func confirmsSelectionDelete(_ model: AppModel) -> some View {
        modifier(ConfirmSelectionDelete(model: model))
    }
}

private struct ConfirmSelectionDelete: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        let window = model.window
        let items = window.deletingSelection ? model.deletableSelection : []
        let skipped = window.deletingSelection ? model.selectedItems.count - items.count : 0
        let repeating = items.contains { CalendarRules.repeats($0.event) }
        let one = items.count == 1
        content.confirmationDialog(
            one ? "Delete “\(items.first?.title ?? "")”?" : "Delete \(items.count) Events?",
            isPresented: Binding(get: { window.deletingSelection }, set: { if !$0 { window.deletingSelection = false } }),
            titleVisibility: .visible
        ) {
            if repeating {
                Button(one ? "Delete This Event Only" : "Delete These Events Only", role: .destructive) { model.deleteSelection(series: false) }
                Button(one ? "Delete All Events in the Series" : "Delete Every Event in Their Series", role: .destructive) { model.deleteSelection(series: true) }
            } else {
                Button(one ? "Delete Event" : "Delete \(items.count) Events", role: .destructive) { model.deleteSelection(series: false) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(note(items, skipped: skipped, repeating: repeating))
        }
    }

    private func note(_ items: [EventItem], skipped: Int, repeating: Bool) -> String {
        var lines: [String] = []
        if repeating {
            lines.append("\(items.count == 1 ? "It's" : "Some are") repeating. Deleting every event in a series takes it all off Google Calendar, past ones too.")
        } else if items.contains(where: { $0.event.sourceType == .google }) {
            lines.append(items.count == 1 ? "It comes off Google Calendar too." : "They come off Google Calendar too.")
        } else {
            lines.append("Edit ▸ Undo puts \(items.count == 1 ? "it" : "them") back.")
        }
        let declines = items.compactMap { model.store.board.deletingDeclines($0.event) }
        if items.count == 1, let one = declines.first {
            lines = [one]
        } else if !declines.isEmpty {
            lines.append("\(declines.count == 1 ? "One is someone else's invite" : "\(declines.count) are other people's invites"): deleting declines.")
        }
        if skipped > 0 {
            lines.append("\(skipped) picked out can't be deleted here (TeamSnap's, a school's or a feed's) and stay\(skipped == 1 ? "s" : "").")
        }
        return lines.joined(separator: " ")
    }
}

extension View {
    /// One side of a clash just picked from the sidebar: an amber ring that
    /// pulses three times round the drawing and fades, leaving it picked
    /// out. With Reduce Motion, the ring holds still for a moment instead.
    /// `at`: when the clash was picked, or nil when this isn't one of its.
    func clashFlash(_ at: Date?, cornerRadius: CGFloat = 6, inset: CGFloat = -3) -> some View {
        modifier(ClashFlash(at: at, cornerRadius: cornerRadius, inset: inset))
    }
}

private struct ClashFlash: ViewModifier {
    let at: Date?
    let cornerRadius: CGFloat
    let inset: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow: Double = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if glow > 0 {
                    RoundedRectangle(cornerRadius: cornerRadius - inset, style: .continuous)
                        .strokeBorder(CalendarStyle.amber, lineWidth: 2.5)
                        .padding(inset)
                        .shadow(color: CalendarStyle.amber.opacity(0.7 * glow), radius: 6)
                        .opacity(glow)
                        .allowsHitTesting(false)
                }
            }
            .task(id: at) { await flash() }
    }

    private func flash() async {
        // Only when it was just picked: the same drawing again, later, is still.
        guard let at, ClashFocus.isFresh(at) else {
            glow = 0
            return
        }
        if reduceMotion {
            glow = 1
            try? await Task.sleep(for: .seconds(2.5))
            glow = 0
            return
        }
        // Give a week coming into view a moment to land first.
        try? await Task.sleep(for: .milliseconds(150))
        for _ in 0..<3 {
            guard !Task.isCancelled else { break }
            withAnimation(.easeOut(duration: 0.22)) { glow = 1 }
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.easeIn(duration: 0.3)) { glow = 0.3 }
            try? await Task.sleep(for: .milliseconds(340))
        }
        withAnimation(.easeOut(duration: 0.8)) { glow = 0 }
    }
}

extension View {
    /// An event drawn in the window as picked out: a ring in its own ink
    /// round it, for drawings that don't fill in themselves.
    func selectionRing(_ on: Bool, color: String, cornerRadius: CGFloat = 6) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(CalendarStyle.ink(color), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
    }
}
