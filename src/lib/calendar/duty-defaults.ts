// Drop-off and pick-up that repeat every week (00236): filling days in.
//
// A weekly choice lives in calendar_duty_defaults. For drive blocks to land on
// a parent's Google calendar, a day needs a real event_duty_assignments row,
// so the days of a series within the next DEFAULT_FILL_DAYS get one, flagged
// from_default. Later days have no row; the apps show the weekly choice for
// them (duty-weekly.ts) until the window reaches them. Rows set by hand
// (from_default false) are never written here.
//
// Runs after a weekly choice changes (for that series) and in every full sync
// just before the drive-block sweep, so new days roll in as the window moves
// and get their blocks in the same pass.

import { createAdminClient } from "@/lib/supabase/admin";
import { FAMILY_TZ } from "./drive-time";
import { isHomeLocation } from "./calendar-utils";
import {
  DUTY_DEFAULT_COLUMNS,
  familyWeekday,
  indexWeekly,
  weeklyDutyFromRow,
  weeklyFor,
  type WeeklyDuty,
  type WeeklyDutyKind,
} from "./duty-weekly";

type AdminClient = ReturnType<typeof createAdminClient>;

/** How far ahead days are filled in, and so how far ahead the weekly choice's
 * (and School's plan's) drive blocks reach Google: as far as the drive sweep
 * looks (drive-events.ts), so a week two months out already shows who's
 * driving. Andrew's call, 2026-11-29 (it was two weeks). */
export const DEFAULT_FILL_DAYS = 60;
const DAY_MS = 24 * 60 * 60 * 1000;
// A day that started a moment ago still gets its row (and block).
const FILL_PAST_MS = 2 * 60 * 60 * 1000;

/** Whether a day falls inside the fill window. */
export function inFillWindow(startIso: string, now = Date.now()): boolean {
  const t = new Date(startIso).getTime();
  return t >= now - FILL_PAST_MS && t <= now + DEFAULT_FILL_DAYS * DAY_MS;
}

export async function getWeeklyDuties(
  admin: AdminClient,
  seriesId?: string,
): Promise<WeeklyDuty[]> {
  let q = admin.from("calendar_duty_defaults").select(DUTY_DEFAULT_COLUMNS);
  if (seriesId) q = q.eq("series_id", seriesId);
  const { data } = await q;
  return (data ?? []).map((r) => weeklyDutyFromRow(r as Record<string, unknown>));
}

/** The weekly choice for one day of a series, if there is one. */
export async function weeklyDutyForEvent(
  admin: AdminClient,
  ev: {
    id: string;
    member_email: string | null;
    start_time: string;
    all_day: boolean;
    google_recurring_event_id: string | null;
  },
  duty: WeeklyDutyKind,
): Promise<WeeklyDuty | undefined> {
  if (!ev.google_recurring_event_id || !ev.member_email) return undefined;
  const { data } = await admin
    .from("calendar_duty_defaults")
    .select(DUTY_DEFAULT_COLUMNS)
    .eq("series_id", ev.google_recurring_event_id)
    .eq("weekday", familyWeekday(ev.start_time, FAMILY_TZ))
    .eq("duty", duty)
    .maybeSingle();
  if (!data) return undefined;
  const d = weeklyDutyFromRow(data as Record<string, unknown>);
  return d.memberEmail === ev.member_email ? d : undefined;
}

/** The days of a series (one kid's rows) that fall on `weekday`. */
export async function seriesDayIds(
  admin: AdminClient,
  seriesId: string,
  memberEmail: string,
  weekday: number,
): Promise<string[]> {
  const { data } = await admin
    .from("calendar_events")
    .select("id, start_time")
    .eq("google_recurring_event_id", seriesId)
    .eq("member_email", memberEmail);
  return (data ?? [])
    .filter((e) => familyWeekday(e.start_time as string, FAMILY_TZ) === weekday)
    .map((e) => e.id as string);
}

/** Give every day in the fill window that has a weekly choice and no row of
 * its own a from_default row. Returns the ids of the events that got one, for
 * the caller to reconcile (the sync's sweep does that by itself). With
 * `prune`, weekly choices whose series has no days left at all (it stopped
 * repeating, or was deleted) are dropped. */
export async function fillDutyDefaults(
  admin: AdminClient,
  opts: { seriesId?: string; prune?: boolean } = {},
): Promise<string[]> {
  const defaults = await getWeeklyDuties(admin, opts.seriesId);
  if (defaults.length === 0) return [];
  const seriesIds = [...new Set(defaults.map((d) => d.seriesId))];

  if (opts.prune) {
    const gone: string[] = [];
    for (const id of seriesIds) {
      const { data } = await admin
        .from("calendar_events")
        .select("id")
        .eq("google_recurring_event_id", id)
        .limit(1);
      if (!data?.length) gone.push(id);
    }
    if (gone.length) {
      await admin.from("calendar_duty_defaults").delete().in("series_id", gone);
    }
  }

  const now = Date.now();
  const { data: events } = await admin
    .from("calendar_events")
    .select(
      "id, member_email, start_time, all_day, location, is_canceled, google_recurring_event_id, drive_source_event_id",
    )
    .in("google_recurring_event_id", seriesIds)
    .gte("start_time", new Date(now - FILL_PAST_MS).toISOString())
    .lte("start_time", new Date(now + DEFAULT_FILL_DAYS * DAY_MS).toISOString());
  if (!events?.length) return [];

  const { data: rows } = await admin
    .from("event_duty_assignments")
    .select("event_id, duty")
    .in(
      "event_id",
      events.map((e) => e.id as string),
    );
  const have = new Set((rows ?? []).map((r) => `${r.event_id}|${r.duty}`));

  const { data: logistics } = await admin
    .from("calendar_logistics_settings")
    .select("home_address")
    .eq("id", 1)
    .maybeSingle();

  const index = indexWeekly(defaults);
  const inserts: Record<string, unknown>[] = [];
  for (const raw of events) {
    const ev = raw as {
      id: string;
      member_email: string | null;
      start_time: string;
      all_day: boolean;
      location: string | null;
      is_canceled: boolean;
      google_recurring_event_id: string | null;
      drive_source_event_id: string | null;
    };
    if (ev.is_canceled) continue;
    if (isHomeLocation(ev.location, logistics?.home_address)) continue;
    for (const duty of ["dropoff", "pickup"] as const) {
      if (have.has(`${ev.id}|${duty}`)) continue;
      const d = weeklyFor(ev, duty, index, FAMILY_TZ);
      if (!d) continue;
      inserts.push({
        event_id: ev.id,
        duty,
        assignee_email: d.assignee,
        is_na: d.isNa,
        caregiver: d.caregiver,
        from_default: true,
      });
    }
  }
  if (inserts.length === 0) return [];

  // ignoreDuplicates: a row set by hand a moment ago (a race with a tap) wins.
  const { error } = await admin
    .from("event_duty_assignments")
    .upsert(inserts, { onConflict: "event_id,duty", ignoreDuplicates: true });
  if (error) throw new Error(error.message);
  return [...new Set(inserts.map((r) => r.event_id as string))];
}
