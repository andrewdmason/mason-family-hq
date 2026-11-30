import SwiftUI

// Travel time's look, the same on the Mac, the iPhone and the widget (rules
// in Shared/Travel.swift): being there is solid, getting there dotted. A
// pale band of the event's colour with a dotted bar down its left where a
// card has a solid one (`TravelStrip`), for travel bands, drop-offs and
// pick-ups, and the drives fused onto an event someone's going to; a dotted
// tail on a thin line or pin (`LineTravel`); and the menu that sets an
// event's travel time by hand (`TravelChoices`).

/// Travel, drawn one way wherever it is: a band of the event's colour, a
/// little paler than a card, with a dotted bar down its left where a card
/// has a solid one (being there is solid, getting there dotted), and a car
/// with what it is when there's room. The member's travel bands, their drop-
/// offs and pick-ups, and the drives fused onto an event they're going to.
struct TravelStrip: View {
    let color: String
    /// "18 min", "7 min from Lunch with Sam", "Bentley drop-off"; nil for a
    /// strip too narrow for words.
    let label: String?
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
            if height >= 12, let label {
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
    /// How tall an hour is on this grid.
    let hourHeight: CGFloat

    var body: some View {
        if let travel {
            if let leg = travel.before { tail(from: max(from - leg.minutes, 0), to: from) }
            if let leg = travel.after { tail(from: to, to: min(to + leg.minutes, 24 * 60)) }
        }
    }

    @ViewBuilder
    private func tail(from: Int, to: Int) -> some View {
        let top = CGFloat(from) / 60 * hourHeight
        let height = CGFloat(to - from) / 60 * hourHeight
        if height >= 2 {
            DottedTail(color: CalendarStyle.muted(color).opacity(0.7))
                .frame(width: 1.5, height: height)
                .opacity(hidden ? 0.5 : 1)
                .offset(x: x - 0.75, y: top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A thin dotted line down whatever it's given: travel on a line or pin.
struct DottedTail: View {
    let color: Color
    var width: CGFloat = 1.5

    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: geo.size.width / 2, y: 0))
                p.addLine(to: CGPoint(x: geo.size.width / 2, y: geo.size.height))
            }
            .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [width, width + 1]))
        }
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
