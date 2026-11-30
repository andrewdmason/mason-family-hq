// Drive times straight from one event's place to the next one's, for travel
// time (migration 00241). The apps draw a band before and after every event
// away from home using the home↔event time cached on the row (drive-time.ts).
// When one person has two away events too close together to go home in
// between (lunch downtown, then a meeting nearby), the drive home and the
// drive out become one band: the drive between the two places, cached here in
// calendar_drive_legs by the locations as written.
//
// Runs in the cron sync tick right after refreshDriveTimes, which leaves the
// events' coordinates in place. Generous on purpose: any two of a person's
// away events in a row with up to MAX_GAP_MINUTES between them get a leg, so
// the apps' own (tighter) rule always finds one, whatever they've set an
// event's travel time to.

import { createAdminClient } from "@/lib/supabase/admin";
import { getDriveTime } from "./geocoding";
import { isHomeLocation } from "./calendar-utils";
import { isPlace } from "./place";
import { getLogisticsSettings } from "./drive-time";

type AdminClient = ReturnType<typeof createAdminClient>;

const AHEAD_DAYS = 14;
const MAX_GAP_MINUTES = 180;
const STALE_DAYS = 7;
const MAX_ROUTES_PER_RUN = 25;
// As drive-time.ts: past this it's a mis-geocode, not a drive.
const MAX_DRIVE_MINUTES = 240;

export interface LegEvent {
  id: string;
  start: number; // ms
  end: number; // ms
  location: string | null;
  /** Coordinates, only when they were worked out from the location as it is. */
  lat: number | null;
  lng: number | null;
}

export interface LegPair {
  from: LegEvent;
  to: LegEvent;
}

/** One person's events in order, and the pairs that may want a leg: two in
 * a row both somewhere away (with coordinates), at different places, the
 * second starting no more than MAX_GAP_MINUTES after the first ends. An
 * event at home between them breaks the pair; one with no place (a call)
 * doesn't. */
export function legPairs(
  events: LegEvent[],
  homeAddress: string | null,
): LegPair[] {
  const placed = events
    .filter((e) => e.location != null && isPlace(e.location))
    .sort((a, b) => a.start - b.start || a.end - b.end);
  const pairs: LegPair[] = [];
  for (let i = 1; i < placed.length; i++) {
    const [a, b] = [placed[i - 1], placed[i]];
    const away = (e: LegEvent) =>
      !isHomeLocation(e.location, homeAddress) && e.lat != null && e.lng != null;
    if (!away(a) || !away(b)) continue;
    if (a.location!.trim() === b.location!.trim()) continue;
    const gap = (b.start - a.end) / 60_000;
    if (gap < 0 || gap > MAX_GAP_MINUTES) continue;
    pairs.push({ from: a, to: b });
  }
  return pairs;
}

/** Work out the legs between each person's back-to-back away events in the
 * next two weeks that aren't cached (or were last worked out a week ago). */
export async function refreshDriveLegs(
  supabase: AdminClient,
): Promise<{ calculated: number }> {
  const settings = await getLogisticsSettings(supabase);
  const now = Date.now();
  const { data: rows } = await supabase
    .from("calendar_events")
    .select(
      "id, member_email, start_time, end_time, location, geocoded_location, location_lat, location_lng, dismissed, owner_not_going",
    )
    .gt("start_time", new Date(now).toISOString())
    .lt("start_time", new Date(now + AHEAD_DAYS * 86_400_000).toISOString())
    .eq("is_canceled", false)
    .eq("all_day", false)
    .is("drive_source_event_id", null);
  if (!rows?.length) return { calculated: 0 };

  const { data: going } = await supabase
    .from("event_attendees")
    .select("event_id, member_email")
    .eq("going", true)
    .in(
      "event_id",
      rows.map((r) => r.id as string),
    );

  const byId = new Map<string, LegEvent>();
  const people = new Map<string, LegEvent[]>();
  const add = (person: string, event: LegEvent) => {
    const list = people.get(person) ?? [];
    list.push(event);
    people.set(person, list);
  };
  for (const r of rows) {
    const start = new Date(r.start_time as string).getTime();
    const end = r.end_time
      ? new Date(r.end_time as string).getTime()
      : start + 30 * 60_000;
    const location = (r.location as string | null)?.trim() ?? null;
    const fresh =
      location != null && (r.geocoded_location as string | null) === location;
    const event: LegEvent = {
      id: r.id as string,
      start,
      end,
      location,
      lat: fresh ? (r.location_lat as number | null) : null,
      lng: fresh ? (r.location_lng as number | null) : null,
    };
    byId.set(event.id, event);
    if (!r.dismissed && !r.owner_not_going) add(r.member_email as string, event);
  }
  for (const g of going ?? []) {
    const event = byId.get(g.event_id as string);
    if (event) add(g.member_email as string, event);
  }

  const wanted = new Map<string, LegPair>();
  for (const events of people.values()) {
    for (const pair of legPairs(events, settings?.homeAddress ?? null)) {
      wanted.set(`${pair.from.location}\u0000${pair.to.location}`, pair);
    }
  }
  if (!wanted.size) return { calculated: 0 };

  const { data: cached } = await supabase
    .from("calendar_drive_legs")
    .select("from_location, to_location, calculated_at")
    .in(
      "from_location",
      [...new Set([...wanted.values()].map((p) => p.from.location!))],
    );
  const staleBefore = now - STALE_DAYS * 86_400_000;
  for (const c of cached ?? []) {
    const key = `${c.from_location}\u0000${c.to_location}`;
    if (new Date(c.calculated_at as string).getTime() >= staleBefore) {
      wanted.delete(key);
    }
  }

  let calculated = 0;
  let routes = 0;
  for (const pair of wanted.values()) {
    if (routes >= MAX_ROUTES_PER_RUN) break; // the rest next tick
    routes += 1;
    const result = await getDriveTime(
      pair.from.lat!,
      pair.from.lng!,
      pair.to.lat!,
      pair.to.lng!,
    );
    let minutes = result?.durationMinutes ?? null;
    if (minutes != null && minutes > MAX_DRIVE_MINUTES) minutes = null;
    await supabase.from("calendar_drive_legs").upsert({
      from_location: pair.from.location,
      to_location: pair.to.location,
      minutes,
      calculated_at: new Date().toISOString(),
    });
    if (minutes != null) calculated += 1;
  }
  return { calculated };
}
