import SwiftUI

// Travel time on the Mac's grid: the bands either side of the signed-in
// member's own cards. The look itself (`TravelStrip`, `LineTravel`) and the
// menu (`TravelChoices`) are shared with the iPhone, in
// iPhone/TravelStyle.swift; the rules are in Shared/Travel.swift.

/// The member's own travel, either side of one of their cards, in the card's
/// lane (`TravelStrip`). Under the cards, so a band that runs into the event before it sits
/// behind that card (the sidebar lists it as Tight). A click opens the event.
struct CardTravel: View {
    let block: DayBlock
    let day: Day
    let member: String?
    let metrics: GridMetrics
    @Environment(AppModel.self) private var model
    @Environment(CalendarStore.self) private var store

    var body: some View {
        if block.kind != .drive, let travel = store.board.travel(member, block.item.id) {
            let lane = (metrics.cardsWidth - 2) / CGFloat(block.lanes)
            let x = 1 + lane * CGFloat(block.lane)
            let width = max(lane - 2, 6)
            if let leg = travel.before {
                band(leg, after: false, from: max(block.start - leg.minutes, 0), to: block.start, x: x, width: width)
            }
            if let leg = travel.after {
                band(leg, after: true, from: block.end, to: min(block.end + leg.minutes, 24 * 60), x: x, width: width)
            }
        }
    }

    @ViewBuilder
    private func band(_ leg: TravelLeg, after: Bool, from: Int, to: Int, x: CGFloat, width: CGFloat) -> some View {
        let item = block.item
        // A card leaves 1.5 points under itself; so does the band, so the
        // two read as one thing with a seam between.
        let top = GridMetrics.y(from)
        let height = GridMetrics.y(to) - top - 1.5
        if height >= 2 {
            let window = model.window
            let anchor = GridAnchor.card(day, item.id)
            TravelStrip(color: item.color, label: TravelWords.label(leg, room: width), height: height, labelAtBottom: !after)
                .frame(width: width, height: height)
                .contentShape(.rect)
                .onTapGesture { window.open(item, anchor: anchor, in: store) }
                .contextMenu { EventMenu(item: item, actions: window.eventMenu(anchor: anchor, model: model)) }
                .help(TravelWords.help(leg, after: after, event: item))
                .opacity(item.hidden ? 0.5 : 1)
                .offset(x: x, y: top)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(TravelWords.help(leg, after: after, event: item))
        }
    }
}

extension TravelWords {
    /// "Drive there · 18 min · leave 3:42pm", "From “Lunch with Sam” · 7 min",
    /// "Drive home · 18 min".
    static func help(_ leg: TravelLeg, after: Bool, event item: EventItem) -> String {
        let time = Travel.length(leg.minutes)
        if after { return "Drive home · \(time)" }
        let leave = CalendarRules.blockStart(item.event).addingTimeInterval(-Double(leg.minutes) * 60)
        let clock = MacStyle.compactClock(leave, in: item.calendar())
        if let from = leg.from { return "From “\(from)” · \(time) · leave \(clock)" }
        return "Drive there · \(time) · leave \(clock)"
    }
}
