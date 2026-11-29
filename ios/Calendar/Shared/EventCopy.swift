import Foundation

/// An event copied from a right-click: in words for the clipboard, and as a
/// new event to paste on another day or time, or to duplicate where it is.
enum EventCopy {
    /// The event in words, a line each: what, when, where, and the link to
    /// join. "Piano\nTue, Nov 17 · 4:00 PM – 4:45 PM\nMusic Center".
    static func text(_ event: CalEvent, in calendar: Calendar = .current) -> String {
        var lines = [event.title]
        lines.append(when(event, in: calendar))
        if let place = CalendarRules.placeText(event.location) { lines.append(place) }
        if let join = event.joinURL { lines.append(join) }
        return lines.joined(separator: "\n")
    }

    /// "Tue, Nov 17 · 4:00 PM – 4:45 PM"; "Sat, Dec 12 · All day"; "Sat,
    /// Dec 12 – Mon, Dec 14 · All day" for one that runs on.
    static func when(_ event: CalEvent, in calendar: Calendar = .current) -> String {
        if event.allDay {
            let first = CalendarRules.day(of: event)
            let last = CalendarRules.lastAllDay(of: event)
            let days = first == last ? date(first, in: calendar) : "\(date(first, in: calendar)) – \(date(last, in: calendar))"
            return "\(days) · All day"
        }
        return "\(date(Day(event.start, in: calendar), in: calendar)) · \(CalendarRules.timeRange(event, in: calendar))"
    }

    /// A new event from a copied one: the same words and length, starting on
    /// `day` at `minutes` after its midnight (nil keeps its own time of day).
    /// An all-day event stays all day, on `day` and as many after as it ran.
    /// The copy doesn't repeat, answers no RSVP and has no drives: those
    /// belong to the event it came from.
    static func pasted(_ copied: CardDraft, on day: Day, at minutes: Int?, in calendar: Calendar = .current) -> CardDraft {
        var draft = CardDraft(event: copied.event, going: copied.going)
        if copied.event.allDay {
            // The draft's dates are its first and last days, at hidden times.
            let span = Day(copied.event.start, in: calendar).days(to: Day(copied.event.end, in: calendar), in: calendar)
            draft.event.start = day.at(minutes: 9 * 60, in: calendar)
            draft.event.end = day.adding(days: max(span, 0), in: calendar).at(minutes: 10 * 60, in: calendar)
        } else {
            let length = max(copied.event.end.timeIntervalSince(copied.event.start), 0)
            let start = minutes ?? CalendarRules.minutes(copied.event.start, in: calendar)
            draft.event.start = day.at(minutes: start, in: calendar)
            draft.event.end = draft.event.start.addingTimeInterval(length)
        }
        return draft
    }

    private static func date(_ day: Day, in calendar: Calendar) -> String {
        var style = Date.FormatStyle(locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: calendar.timeZone)
        style = style.weekday(.abbreviated).month(.abbreviated).day()
        return day.at(minutes: 12 * 60, in: calendar).formatted(style)
    }
}
