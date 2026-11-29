import SwiftUI

/// When an event is, set: the page the event card's time row turns to, as
/// the phone's card does (iPhone/WhenCard.swift). All of it is here and
/// nowhere else on the card: all-day, the day and time it starts and ends,
/// how it repeats and until when.
///
/// It edits the card's own draft, so there's nothing to confirm: ‹ (or
/// Escape) goes back to the card, whose ✓ saves the lot.
struct WhenPageMac: View {
    @Binding var draft: CardDraft
    /// The calendar the times are read and set in: the trip's on a day away.
    let clock: Calendar
    /// "Costa Rica time · 2h ahead", when that's whose time this is.
    let zoneNote: String?
    /// Whether the event can repeat: one on a Google calendar.
    let canRepeat: Bool
    /// The ways of repeating the picker offers.
    let repeatChoices: [Repeat.Every]
    let back: () -> Void

    var body: some View {
        let event = draft.event
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                GlassCircleButton(symbol: "chevron.left", label: "Back", action: back)
                Text("When").font(.system(size: 19, weight: .semibold, design: .serif))
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 54)

            VStack(alignment: .leading, spacing: 0) {
                line("All day") {
                    Toggle("All day", isOn: Binding(
                        get: { draft.event.allDay },
                        set: { allDay in
                            draft.event.allDay = allDay
                            // Days long, back to an hour on its first day.
                            if !allDay, Day(draft.event.end, in: clock) != Day(draft.event.start, in: clock) {
                                draft.event.end = draft.event.start.addingTimeInterval(3600)
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(CalendarStyle.olive)
                }
                divider
                line(event.allDay ? "First day" : "Starts") {
                    DatePicker("Day", selection: startBinding, displayedComponents: .date)
                    if !event.allDay {
                        DatePicker("Time", selection: startBinding, displayedComponents: .hourAndMinute)
                    }
                }
                line(event.allDay ? "Last day" : "Ends") {
                    if event.allDay {
                        DatePicker("Last day", selection: endBinding, in: event.start..., displayedComponents: .date)
                    } else {
                        DatePicker("Day", selection: endBinding, in: event.start..., displayedComponents: .date)
                        DatePicker("Time", selection: endBinding, displayedComponents: .hourAndMinute)
                    }
                    Text(length).font(.callout).foregroundStyle(.secondary).padding(.leading, 4)
                }
                if !event.allDay, let zoneNote {
                    Text(zoneNote)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(CalendarStyle.accent)
                        .padding(.leading, 86)
                        .padding(.bottom, 8)
                }
                if canRepeat || draft.repeats != nil {
                    divider
                    line("Repeats") {
                        Picker("Repeats", selection: Binding(
                            get: { draft.repeats?.every },
                            set: { every in draft.repeats = every.map { Repeat(every: $0, until: draft.repeats?.until) } }
                        )) {
                            Text("Doesn't repeat").tag(Repeat.Every?.none)
                            ForEach(repeatChoices, id: \.self) { every in
                                Text(CalendarRules.repeatLabel(every)).tag(Repeat.Every?.some(every))
                            }
                        }
                        .fixedSize()
                    }
                    if draft.repeats != nil {
                        line("Until") {
                            Toggle("A last day", isOn: Binding(
                                get: { draft.repeats?.until != nil },
                                set: { draft.repeats?.until = $0 ? Day(event.start, in: clock).adding(months: 3) : nil }
                            ))
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            if let until = draft.repeats?.until {
                                DatePicker("Last day", selection: Binding(
                                    get: { until.at(minutes: 12 * 60) },
                                    set: { draft.repeats?.until = Day($0) }
                                ), in: event.start..., displayedComponents: .date)
                            } else {
                                Text("For good").font(.callout).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .labelsHidden()
            .datePickerStyle(.field)
            .environment(\.timeZone, clock.timeZone)
            .environment(\.calendar, clock)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .animation(.snappy(duration: 0.2), value: draft.event.allDay)
        .animation(.snappy(duration: 0.2), value: draft.repeats)
    }

    private var startBinding: Binding<Date> {
        Binding(get: { draft.event.start }, set: { CalendarRules.moveStart(&draft.event, to: $0) })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { draft.event.end }, set: { CalendarRules.moveEnd(&draft.event, to: $0, in: clock) })
    }

    /// "1h", or "2 days" all day.
    private var length: String {
        let event = draft.event
        guard event.allDay else { return CalendarRules.length(from: event.start, to: event.end) }
        let days = Day(event.start, in: clock).days(to: Day(event.end, in: clock), in: clock) + 1
        return days == 1 ? "1 day" : "\(days) days"
    }

    /// A labelled line: "Starts  [Dec 2, 2026] [9:00 AM]".
    private func line<Content: View>(_ label: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 6) {
            if let label {
                Text(label).font(.callout).foregroundStyle(.secondary).frame(width: 80, alignment: .leading)
            }
            content()
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }

    private var divider: some View {
        Rectangle().fill(CalendarStyle.line).frame(height: 1).padding(.vertical, 4)
    }
}
