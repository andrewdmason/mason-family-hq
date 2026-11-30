import Foundation

/// A drop-off or pick-up that repeats every week on a kid's repeating event
/// (`calendar_duty_defaults`, migration 00236): "Mondays Andrew drops off".
/// The website's rules are in src/lib/calendar/duty-weekly.ts.
struct WeeklyDuty: Hashable, Codable, Sendable {
    /// The Google series it belongs to (`google_recurring_event_id`).
    var seriesID: String
    /// The kid whose series it is.
    var memberEmail: String
    /// 1 = Monday … 7 = Sunday, in the family's time zone.
    var weekday: Int
    var duty: DutyKind
    var state: DutyState
}

enum WeeklyDuties {
    /// The weekday (1 = Monday … 7 = Sunday) an instant falls on at home.
    static func weekday(of date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = CalendarRules.familyZone
        // Calendar's weekday is 1 = Sunday … 7 = Saturday.
        let sundayFirst = calendar.component(.weekday, from: date)
        return sundayFirst == 1 ? 7 : sundayFirst - 1
    }

    /// "Monday" for 1 … "Sunday" for 7.
    static func name(_ weekday: Int) -> String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][max(0, min(6, weekday - 1))]
    }

    /// Whether an event can have a weekly drive at all: a day of a repeating
    /// series, timed, and not itself a drive block. (Whether it takes drives
    /// at all, a kid's event away from home, the board says.)
    static func canRepeat(_ event: CalEvent) -> Bool {
        event.recurringEventID != nil && !event.allDay && !event.isDrive
    }

    /// The weekly choices for this day of its series, by duty.
    static func choices(for event: CalEvent, in weekly: [WeeklyDuty]) -> [DutyKind: DutyState] {
        guard canRepeat(event), let series = event.recurringEventID, !weekly.isEmpty else { return [:] }
        let day = weekday(of: event.start)
        var out: [DutyKind: DutyState] = [:]
        for w in weekly where w.seriesID == series && w.weekday == day && w.memberEmail == event.memberEmail {
            out[w.duty] = w.state
        }
        return out
    }

    /// Every event's drop-off and pick-up as they show: its own, else the
    /// weekly choice for its weekday. The server only fills rows in a couple of
    /// weeks ahead, so a later day has no row of its own yet.
    static func shown(
        _ duties: [UUID: [DutyKind: DutyState]], events: [CalEvent], weekly: [WeeklyDuty]
    ) -> [UUID: [DutyKind: DutyState]] {
        guard !weekly.isEmpty else { return duties }
        var out = duties
        for e in events {
            let choices = choices(for: e, in: weekly)
            for (duty, state) in choices where out[e.id]?[duty] == nil {
                out[e.id, default: [:]][duty] = state
            }
        }
        return out
    }

    /// How a day's drive stands against the weekly choice, for the card.
    enum Standing: Equatable {
        /// The event doesn't repeat, or can't have a drive that does.
        case none
        /// It repeats, with no weekly choice for this weekday yet.
        case unset
        /// The day follows the weekly choice.
        case following
        /// The day has its own choice; `weekly` is what the other days do.
        case differs(weekly: DutyState)
    }

    static func standing(shown: DutyState?, weekly: DutyState?, repeats: Bool) -> Standing {
        guard repeats else { return .none }
        guard let weekly else { return .unset }
        return shown == weekly ? .following : .differs(weekly: weekly)
    }

    /// The weekly choices after one is made (or, with nil, stopped).
    static func setting(
        _ weekly: [WeeklyDuty], for event: CalEvent, duty: DutyKind, to state: DutyState?
    ) -> [WeeklyDuty] {
        guard let series = event.recurringEventID else { return weekly }
        let day = weekday(of: event.start)
        var out = weekly.filter { !($0.seriesID == series && $0.weekday == day && $0.duty == duty) }
        if let state {
            out.append(WeeklyDuty(seriesID: series, memberEmail: event.memberEmail, weekday: day, duty: duty, state: state))
        }
        return out
    }

    /// The days' own drives after the weekly choice for `event`'s weekday
    /// changes from `old`: every day of that weekday that was following the
    /// old one follows the new one (or, stopped, has nothing). Made, the day
    /// it was made from follows it too. Days with a choice of their own keep
    /// it. (The server knows exactly which rows it filled in; this is the
    /// screen's guess until the next read.)
    static func following(
        _ duties: [UUID: [DutyKind: DutyState]], events: [CalEvent], from event: CalEvent,
        duty: DutyKind, old: DutyState?, made: Bool
    ) -> [UUID: [DutyKind: DutyState]] {
        guard let series = event.recurringEventID else { return duties }
        let day = weekday(of: event.start)
        var out = duties
        if made { out[event.id]?[duty] = nil }
        for e in events where e.recurringEventID == series && e.memberEmail == event.memberEmail
            && weekday(of: e.start) == day {
            if let own = out[e.id]?[duty], own == old { out[e.id]?[duty] = nil }
        }
        return out
    }
}
