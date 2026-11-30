import SwiftUI

// Travel time on the Mac's grid (rules in Shared/Travel.swift), one look
// for all of it: being there is solid, getting there dotted. A pale band
// with a dotted bar before and after the signed-in member's own cards (and
// their drives, and the drives fused onto an event they're going to), a
// dotted tail on the family's lines and pins, and the menu that sets an
// event's time by hand.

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

/// Travel, drawn one way wherever it is: a band of the event's colour, a
/// little paler than a card, with a dotted bar down its left where a card
/// has a solid one (being there is solid, getting there dotted), and a car
/// with what it is when there's room. The member's travel bands, their drop-
/// offs and pick-ups, and the drives fused onto an event they're going to.
struct TravelStrip: View {
    let color: String
    /// "18 min", "7 min from Lunch with Sam", "Bentley drop-off".
    let label: String
    let height: CGFloat
    /// Which end the words sit at: the end that meets the event.
    var labelAtBottom = false
    /// A drive someone's doing: a touch stronger than travel alone.
    var drive = false

    var body: some View {
        let ink = CalendarStyle.ink(color)
        ZStack(alignment: labelAtBottom ? .bottomLeading : .topLeading) {
            CalendarStyle.wash(color, drive ? 0.17 : 0.12)
            DottedBar(color: CalendarStyle.muted(color).opacity(drive ? 1 : 0.8))
            if height >= 12 {
                HStack(spacing: 3) {
                    Image(systemName: "car.fill").font(.system(size: 8))
                    Text(label).font(.system(size: 10, weight: .semibold))
                }
                .lineLimit(1)
                .foregroundStyle(ink.opacity(drive ? 0.9 : 0.7))
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(height: min(height, 16))
            }
        }
        .clipShape(.rect(cornerRadius: 5, style: .continuous))
    }
}

/// A card's left bar, dotted: round dots down the left edge.
private struct DottedBar: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            // In from the edge and the ends, clear of the rounded corners,
            // so every dot is whole.
            Path { p in
                p.move(to: CGPoint(x: 3.25, y: 3.5))
                p.addLine(to: CGPoint(x: 3.25, y: max(3.5, geo.size.height - 3)))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [0.01, 4.4]))
        }
        .frame(width: 6)
    }
}

/// Someone else's travel: a dotted tail above and below their thin line (Week)
/// or pin (Day), at `x` (the line's middle).
struct LineTravel: View {
    let travel: EventTravel?
    /// When the event runs, in minutes into the day.
    let from: Int
    let to: Int
    let color: String
    let x: CGFloat
    let hidden: Bool

    var body: some View {
        if let travel {
            if let leg = travel.before { tail(from: max(from - leg.minutes, 0), to: from) }
            if let leg = travel.after { tail(from: to, to: min(to + leg.minutes, 24 * 60)) }
        }
    }

    @ViewBuilder
    private func tail(from: Int, to: Int) -> some View {
        let top = GridMetrics.y(from)
        let height = GridMetrics.y(to) - top
        if height >= 2 {
            Path { p in
                p.move(to: CGPoint(x: 0.75, y: 0))
                p.addLine(to: CGPoint(x: 0.75, y: height))
            }
            .stroke(CalendarStyle.muted(color).opacity(0.7), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1.5, 2.5]))
            .frame(width: 1.5, height: height)
            .opacity(hidden ? 0.5 : 1)
            .offset(x: x - 0.75, y: top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

enum TravelWords {
    /// What a band says: "18 min", "7 min from Lunch with Sam" where there's room.
    static func label(_ leg: TravelLeg, room: CGFloat) -> String {
        let time = Travel.length(leg.minutes)
        guard let from = leg.from, room >= 130 else { return time }
        return "\(time) from \(from)"
    }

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

    /// The Auto choice: "Auto (18 min)", "Auto (at home)", "Auto (not worked out yet)".
    static func auto(_ minutes: Int?, atHome: Bool) -> String {
        if atHome { return "Auto (at home)" }
        return minutes.map { "Auto (\(Travel.length($0)))" } ?? "Auto (not worked out yet)"
    }

    /// What an event's travel is set to, for its card: "18 min each way",
    /// "18 min there", "No travel time", "45 min each way, set by hand".
    static func summary(auto: Int?, set: Int?, atHome: Bool, oneWay: Bool = false) -> String {
        let way = oneWay ? "there" : "each way"
        if let set { return set == 0 ? "No travel time" : "\(Travel.length(set)) \(way), set by hand" }
        if atHome { return "At home, no travel time" }
        return auto.map { "\(Travel.length($0)) \(way)" } ?? "Travel time not worked out yet"
    }
}

/// Auto, None and the usual times, then There and Back or There Only, each
/// a toggle: the event's travel time, set at once. A repeating event's is
/// every occurrence's.
struct TravelChoices: View {
    let item: EventItem
    let report: (String) -> Void
    @Environment(CalendarStore.self) private var store

    var body: some View {
        let time = store.travelTime(item)
        if CalendarRules.repeats(store.board.opened(item).event) {
            Text("Every occurrence")
        }
        choice(TravelWords.auto(time.auto, atHome: time.atHome), on: time.set == nil, nil)
        choice("None", on: time.set == 0, 0)
        Divider()
        ForEach(Travel.choices, id: \.self) { minutes in
            choice(Travel.length(minutes), on: time.set == minutes, minutes)
        }
        if let set = time.set, set != 0, !Travel.choices.contains(set) {
            choice(Travel.length(set), on: true, set)
        }
        // Which way: none to choose with no travel.
        let none = time.set == 0 || (time.set == nil && time.atHome)
        Divider()
        way("There and Back", oneWay: false, on: !time.oneWay).disabled(none)
        way("There Only", oneWay: true, on: time.oneWay).disabled(none)
    }

    private func way(_ label: String, oneWay: Bool, on: Bool) -> some View {
        Toggle(label, isOn: Binding(get: { on }, set: { picked in
            guard picked else { return }
            withAnimation(.snappy) { store.setTravelOneWay(oneWay, for: item, report: report) }
        }))
    }

    private func choice(_ label: String, on: Bool, _ minutes: Int?) -> some View {
        Toggle(label, isOn: Binding(get: { on }, set: { picked in
            guard picked else { return }
            withAnimation(.snappy) { store.setTravel(minutes, for: item, report: report) }
        }))
    }
}
