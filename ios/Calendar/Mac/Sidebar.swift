import SwiftUI

// The window's left sidebar: the month to jump by at the top, then what's
// waiting on you (invites and RSVPs to answer, trips the calendar suggests,
// clashes to sort out; each gone when empty), then what you've starred and
// the trips you're going on. Shown or hidden with the toolbar's sidebar
// button or ⌃⌘S, and remembered.

struct CalendarSidebar: View {
    /// False for a picture, which can't be drawn inside a scroll view.
    var scrolls = true

    var body: some View {
        if scrolls {
            ScrollView { content }.scrollIndicators(.never)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            SidebarMonth()
            SidebarAwaiting()
            SidebarConflicts()
            SidebarStarred()
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 16)
    }
}

/// The month, with the days in view marked: a click goes to that day. It
/// follows the window as it moves, and its arrows look ahead or back
/// without moving the window.
struct SidebarMonth: View {
    @Environment(AppModel.self) private var model
    @State private var shown = Day.today()

    var body: some View {
        let window = model.window
        let days = model.prefs.view == .week ? (0..<7).map { window.day.weekStart().adding(days: $0) } : [window.day]
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                Text(MacStyle.monthTitle(shown))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                Spacer()
                Button("Earlier", systemImage: "chevron.left") { shown = shown.monthStart.adding(months: -1) }
                    .help("Previous month")
                Button("Later", systemImage: "chevron.right") { shown = shown.monthStart.adding(months: 1) }
                    .help("Next month")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(.horizontal, 6)
            DayPicker(
                anchor: shown, selected: window.day, wholeMonth: true, cell: 28, inView: days,
                menu: { AnyView(DayMenu(day: $0)) }
            ) { day in
                withAnimation(.snappy) { window.day = day }
            }
        }
        .onAppear { shown = window.day }
        .onChange(of: window.day) { _, day in shown = day }
    }
}
