// Drop-off and pick-up that repeat every week (00236): the pure rules, shared
// by the server (duty-defaults.ts), the web calendar page and the agent API.
// No server dependencies — keep it that way.
//
// A weekly choice belongs to a repeating series, one per weekday and duty. A
// day's own duty row wins; a day with no row shows the weekly choice for its
// weekday. Rows are only filled in a couple of weeks ahead (so drive blocks
// land on Google for the near term), so later days get theirs from here.

import type { EventDuties, EventDuty } from "./types";

export type WeeklyDutyKind = "dropoff" | "pickup";

/** One weekly choice, as the table stores it. */
export interface WeeklyDuty {
  seriesId: string;
  memberEmail: string;
  /** 1 = Monday … 7 = Sunday, in the family's time zone. */
  weekday: number;
  duty: WeeklyDutyKind;
  assignee: string | null;
  isNa: boolean;
  caregiver: string | null;
}

export const DUTY_DEFAULT_COLUMNS =
  "series_id, member_email, weekday, duty, assignee_email, is_na, caregiver";

/** A `calendar_duty_defaults` row as a WeeklyDuty. */
export function weeklyDutyFromRow(r: Record<string, unknown>): WeeklyDuty {
  return {
    seriesId: r.series_id as string,
    memberEmail: r.member_email as string,
    weekday: r.weekday as number,
    duty: r.duty as WeeklyDutyKind,
    assignee: (r.assignee_email as string | null) ?? null,
    isNa: r.is_na === true,
    caregiver: (r.caregiver as string | null) ?? null,
  };
}

const WEEKDAY_NUMBER: Record<string, number> = {
  Mon: 1,
  Tue: 2,
  Wed: 3,
  Thu: 4,
  Fri: 5,
  Sat: 6,
  Sun: 7,
};

/** The weekday (1 = Monday … 7 = Sunday) an instant falls on in `timeZone`. */
export function familyWeekday(iso: string, timeZone: string): number {
  const name = new Intl.DateTimeFormat("en-US", {
    timeZone,
    weekday: "short",
  }).format(new Date(iso));
  return WEEKDAY_NUMBER[name] ?? 1;
}

const WEEKDAY_NAMES = [
  "Monday",
  "Tuesday",
  "Wednesday",
  "Thursday",
  "Friday",
  "Saturday",
  "Sunday",
];

/** "Monday" for 1 … "Sunday" for 7. */
export function weekdayName(weekday: number): string {
  return WEEKDAY_NAMES[weekday - 1] ?? "Monday";
}

/** The event fields the weekly rules read. */
export interface WeeklyEvent {
  id: string;
  member_email: string | null;
  start_time: string;
  all_day: boolean;
  google_recurring_event_id: string | null;
  drive_source_event_id?: string | null;
}

function key(seriesId: string, weekday: number, duty: WeeklyDutyKind): string {
  return `${seriesId}|${weekday}|${duty}`;
}

/** Index weekly choices for quick lookup. */
export function indexWeekly(
  defaults: WeeklyDuty[],
): Map<string, WeeklyDuty> {
  return new Map(defaults.map((d) => [key(d.seriesId, d.weekday, d.duty), d]));
}

/** The weekly choice that applies to a day of a series, if any. */
export function weeklyFor(
  ev: WeeklyEvent,
  duty: WeeklyDutyKind,
  index: Map<string, WeeklyDuty>,
  timeZone: string,
): WeeklyDuty | undefined {
  if (!ev.google_recurring_event_id || ev.all_day || ev.drive_source_event_id) {
    return undefined;
  }
  const d = index.get(
    key(ev.google_recurring_event_id, familyWeekday(ev.start_time, timeZone), duty),
  );
  return d && d.memberEmail === ev.member_email ? d : undefined;
}

export function weeklyState(d: WeeklyDuty): EventDuty {
  return { assignee: d.assignee, isNa: d.isNa, caregiver: d.caregiver };
}

/** Each event's duties with the weekly choice filling any duty that has no
 * row of its own. Events with nothing either way are left out, as before. */
export function withWeeklyDuties(
  events: WeeklyEvent[],
  duties: Record<string, EventDuties>,
  defaults: WeeklyDuty[],
  timeZone: string,
): Record<string, EventDuties> {
  if (defaults.length === 0) return duties;
  const index = indexWeekly(defaults);
  const out: Record<string, EventDuties> = { ...duties };
  for (const ev of events) {
    for (const duty of ["dropoff", "pickup"] as const) {
      if (out[ev.id]?.[duty]) continue;
      const d = weeklyFor(ev, duty, index, timeZone);
      if (d) out[ev.id] = { ...out[ev.id], [duty]: weeklyState(d) };
    }
  }
  return out;
}

/** Each event's weekly choices (only events that have one), for the cards'
 * "Every Monday" captions. */
export function weeklyDutiesByEvent(
  events: WeeklyEvent[],
  defaults: WeeklyDuty[],
  timeZone: string,
): Record<string, EventDuties> {
  if (defaults.length === 0) return {};
  const index = indexWeekly(defaults);
  const out: Record<string, EventDuties> = {};
  for (const ev of events) {
    for (const duty of ["dropoff", "pickup"] as const) {
      const d = weeklyFor(ev, duty, index, timeZone);
      if (d) out[ev.id] = { ...out[ev.id], [duty]: weeklyState(d) };
    }
  }
  return out;
}

export function sameDuty(a: EventDuty | undefined, b: EventDuty | undefined): boolean {
  if (!a || !b) return a === b;
  return (
    (a.assignee ?? null) === (b.assignee ?? null) &&
    a.isNa === b.isNa &&
    (a.caregiver ?? null) === (b.caregiver ?? null)
  );
}
