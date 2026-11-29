// Conflict detection. A conflict is two timed events for the SAME member whose
// times overlap, unless the member declined one in Google or the pair was kept
// on purpose (calendar_conflict_keeps). Mirrored by CalendarRules.conflicts in
// the Apple apps. Adapted from KidCalendar: the involvement/declined and
// sibling-attendance concepts are gone, so this is a straight per-member overlap
// scan keyed on member_email.

import type { CalendarEvent } from "./types";

/** A pair of one member's events kept on purpose ("Keep both"): a row of
 * calendar_conflict_keeps. Events are named by conflictName. */
export interface ConflictKeep {
  member_email: string;
  event_a: string;
  event_b: string;
  a_start: string;
  b_start: string;
}

/** What a keep names an event by: its Google id when it has one (so every
 * member's copy of a shared event is the one event), else its row id. */
export function conflictName(event: Pick<CalendarEvent, "id" | "google_event_id" | "external_id">): string {
  if (event.google_event_id) return event.google_event_id;
  if (event.external_id?.startsWith("google:")) return event.external_id.slice("google:".length);
  return event.id;
}

/** Whether the owner said no to it in Google: an invite they declined. */
export function ownerDeclined(event: CalendarEvent): boolean {
  const owner = event.member_email?.toLowerCase();
  return !!owner && (event.google_attendees ?? []).some(
    (a) => a.email.toLowerCase() === owner && a.responseStatus === "declined",
  );
}

function keptPairs(keeps: ConflictKeep[]): Set<string> {
  return new Set(
    keeps.map((k) => [k.member_email, k.event_a, k.event_b, Date.parse(k.a_start), Date.parse(k.b_start)].join("|")),
  );
}

const DEFAULT_DURATION_MS = 2 * 60 * 60 * 1000; // assume 2h when end_time is null

function getEndTime(event: CalendarEvent): number {
  if (event.end_time) return new Date(event.end_time).getTime();
  return new Date(event.start_time).getTime() + DEFAULT_DURATION_MS;
}

interface EventInterval {
  eventId: string;
  name: string;
  start: number;
  end: number;
}

function intervalsByMember(
  events: CalendarEvent[],
): Map<string, EventInterval[]> {
  const byMember = new Map<string, EventInterval[]>();
  for (const event of events) {
    if (event.all_day || event.is_canceled || !event.member_email) continue;
    if (ownerDeclined(event)) continue;
    const list = byMember.get(event.member_email) ?? [];
    list.push({
      eventId: event.id,
      name: conflictName(event),
      start: new Date(event.start_time).getTime(),
      end: getEndTime(event),
    });
    byMember.set(event.member_email, list);
  }
  for (const list of byMember.values()) {
    list.sort((a, b) => a.start - b.start || a.end - b.end);
  }
  return byMember;
}

/** Every overlapping pair, member by member, leaving out pairs kept on purpose. */
function overlappingPairs(
  events: CalendarEvent[],
  keeps: ConflictKeep[],
): Array<[EventInterval, EventInterval]> {
  const kept = keptPairs(keeps);
  const out: Array<[EventInterval, EventInterval]> = [];
  for (const [member, list] of intervalsByMember(events)) {
    for (let i = 0; i < list.length; i++) {
      for (let j = i + 1; j < list.length; j++) {
        if (list[j].start >= list[i].end) break;
        const [a, b] = list[i].name < list[j].name ? [list[i], list[j]] : [list[j], list[i]];
        if (kept.has([member, a.name, b.name, a.start, b.start].join("|"))) continue;
        out.push([list[i], list[j]]);
      }
    }
  }
  return out;
}

/**
 * Returns the set of event ids that overlap another event for the same member.
 * All-day, canceled, and family-level (member_email null) events don't conflict.
 */
export function detectConflicts(
  events: CalendarEvent[],
  keeps: ConflictKeep[] = [],
): Set<string> {
  const conflictIds = new Set<string>();
  for (const [a, b] of overlappingPairs(events, keeps)) {
    conflictIds.add(a.eventId);
    conflictIds.add(b.eventId);
  }
  return conflictIds;
}

/**
 * Like detectConflicts, but says WHAT overlaps: event id -> the ids of the
 * same-member events it overlaps. Used by the agent API, which reports
 * conflicts rather than just badging them.
 */
export function detectConflictMap(
  events: CalendarEvent[],
  keeps: ConflictKeep[] = [],
): Map<string, Set<string>> {
  const map = new Map<string, Set<string>>();
  const link = (a: string, b: string) => {
    let set = map.get(a);
    if (!set) map.set(a, (set = new Set()));
    set.add(b);
  };
  for (const [a, b] of overlappingPairs(events, keeps)) {
    link(a.eventId, b.eventId);
    link(b.eventId, a.eventId);
  }
  return map;
}
