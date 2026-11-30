import SwiftUI

// Travel time on the Mac's grid (rules in Shared/Travel.swift): a striped
// band before and after the signed-in member's own cards, a dotted tail on
// the family's lines and pins, and the menu that sets an event's time by
// hand.

/// The member's own travel, either side of one of their cards, in the card's
/// lane. Under the cards, so a band that runs into the event before it sits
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
        let top = GridMetrics.y(from)
        let height = GridMetrics.y(to) - top
        if height >= 2 {
            let window = model.window
            let anchor = GridAnchor.card(day, item.id)
            TravelBand(leg: leg, after: after, color: item.color, width: width, height: height)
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

/// Diagonal stripes in the event's colour, dashed round the edge, with the
/// time (and where it's from) when there's room.
struct TravelBand: View {
    let leg: TravelLeg
    let after: Bool
    let color: String
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack(alignment: after ? .topLeading : .bottomLeading) {
            Stripes(color: CalendarStyle.muted(color).opacity(0.22))
                .clipShape(shape)
            shape.strokeBorder(CalendarStyle.muted(color).opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
            if height >= 12 {
                HStack(spacing: 3) {
                    Image(systemName: "car.fill").font(.system(size: 8))
                    Text(TravelWords.label(leg, room: width)).font(.system(size: 9.5, weight: .semibold))
                }
                .lineLimit(1)
                .foregroundStyle(CalendarStyle.ink(color).opacity(0.8))
                .padding(.horizontal, 5)
                .frame(height: min(height, 15))
            }
        }
    }
}

/// Stripes at 45°, filling whatever they're given.
private struct Stripes: View {
    let color: Color
    var gap: CGFloat = 5

    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += gap
            }
            context.stroke(path, with: .color(color), lineWidth: 1.6)
        }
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
    /// "None", "45 min each way (set by hand)".
    static func summary(auto: Int?, set: Int?, atHome: Bool) -> String {
        if let set { return set == 0 ? "No travel time" : "\(Travel.length(set)) each way, set by hand" }
        if atHome { return "At home, no travel time" }
        return auto.map { "\(Travel.length($0)) each way" } ?? "Travel time not worked out yet"
    }
}

/// Auto, None and the usual times, each a toggle: the event's travel time,
/// set at once. A repeating event's is every occurrence's.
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
    }

    private func choice(_ label: String, on: Bool, _ minutes: Int?) -> some View {
        Toggle(label, isOn: Binding(get: { on }, set: { picked in
            guard picked else { return }
            withAnimation(.snappy) { store.setTravel(minutes, for: item, report: report) }
        }))
    }
}
