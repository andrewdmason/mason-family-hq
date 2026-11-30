// School (00237): the settings, and the school days made from them.
//
// A school day is a kid's calendar_events row marked with school_id: an
// ordinary event to the rest of the app (drivers, drive blocks, drive times,
// conflicts), never written to Google and never drawn by the apps. This file
// makes those rows match the settings, and fills the weekly plan into the
// next DEFAULT_FILL_DAYS as from_default duty rows, as the weekly drives do
// (duty-defaults.ts). A day's own choice (from_default false) is left alone.
//
// Pure helpers and the sync only: the actions that change a school (and need
// mutations.ts) are in school.ts.

import { createAdminClient } from "@/lib/supabase/admin";
import { FAMILY_TZ } from "./drive-time";
import { DEFAULT_FILL_DAYS, inFillWindow } from "./duty-defaults";
import { ASSIGNMENT_COLUMNS, type DutyAssignmentRow } from "./drive-events";

type AdminClient = ReturnType<typeof createAdminClient>;

export type SchoolDuty = "dropoff" | "pickup";
export const SCHOOL_DUTIES: SchoolDuty[] = ["dropoff", "pickup"];

/** A duty's state, as the API sends it. */
export interface PlanState {
  assignee: string | null;
  isNa: boolean;
  caregiver: string | null;
}

export interface SchoolHours {
  start: string; // "08:00"
  end: string; // "15:00"
}

export interface DayOff {
  first: string; // "2026-12-21"
  last: string;
  label?: string | null;
}

export interface School {
  id: string;
  name: string;
  location: string | null;
  memberEmails: string[];
  firstDay: string | null;
  lastDay: string | null;
  /** By weekday, "1" = Monday … "7" = Sunday. */
  hours: Record<string, SchoolHours>;
  plan: Record<string, Partial<Record<SchoolDuty, PlanState>>>;
  daysOff: DayOff[];
}

export const SCHOOL_COLUMNS =
  "id, name, location, member_emails, first_day, last_day, hours, plan, days_off";

/** Days are made this far ahead when the school has no last day. */
export const SCHOOL_HORIZON_DAYS = 180;

function planState(raw: unknown): PlanState | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const assignee = typeof r.assignee === "string" && r.assignee ? r.assignee.toLowerCase() : null;
  const caregiver = typeof r.caregiver === "string" && r.caregiver ? r.caregiver : null;
  const isNa = r.isNa === true;
  if (!assignee && !caregiver && !isNa) return null;
  return { assignee, isNa: assignee || caregiver ? false : isNa, caregiver: assignee ? null : caregiver };
}

export function schoolFromRow(r: Record<string, unknown>): School {
  const hours: Record<string, SchoolHours> = {};
  for (const [k, v] of Object.entries((r.hours as Record<string, unknown>) ?? {})) {
    const h = v as Record<string, unknown> | null;
    if (h && typeof h.start === "string" && typeof h.end === "string") {
      hours[k] = { start: h.start.slice(0, 5), end: h.end.slice(0, 5) };
    }
  }
  const plan: School["plan"] = {};
  for (const [k, v] of Object.entries((r.plan as Record<string, unknown>) ?? {})) {
    const day = (v ?? {}) as Record<string, unknown>;
    for (const duty of SCHOOL_DUTIES) {
      const s = planState(day[duty]);
      if (s) (plan[k] ??= {})[duty] = s;
    }
  }
  const daysOff = ((r.days_off as unknown[]) ?? [])
    .map((d) => d as Record<string, unknown>)
    .filter((d) => typeof d.first === "string" && typeof d.last === "string")
    .map((d) => ({
      first: d.first as string,
      last: d.last as string,
      label: typeof d.label === "string" ? d.label : null,
    }));
  return {
    id: r.id as string,
    name: (r.name as string) || "School",
    location: (r.location as string | null) || null,
    memberEmails: ((r.member_emails as string[]) ?? []).map((e) => e.toLowerCase()),
    firstDay: (r.first_day as string | null) ?? null,
    lastDay: (r.last_day as string | null) ?? null,
    hours,
    plan,
    daysOff,
  };
}

export function sameState(a: PlanState | null | undefined, b: PlanState | null | undefined): boolean {
  if (!a || !b) return !a && !b;
  return (
    (a.assignee ?? null) === (b.assignee ?? null) &&
    a.isNa === b.isNa &&
    (a.caregiver ?? null) === (b.caregiver ?? null)
  );
}

// ── Dates, in the family's time zone ───────────────────────────────────────

/** "2026-12-02" for an instant, at home. */
export function familyDate(iso: string | number | Date, tz = FAMILY_TZ): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: tz,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date(iso));
}

/** "08:00" for an instant, at home. */
export function familyClock(iso: string, tz = FAMILY_TZ): string {
  return new Intl.DateTimeFormat("en-GB", {
    timeZone: tz,
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).format(new Date(iso));
}

export function addDays(date: string, n: number): string {
  const d = new Date(`${date}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

/** 1 = Monday … 7 = Sunday. */
export function weekdayOf(date: string): number {
  const d = new Date(`${date}T12:00:00Z`).getUTCDay();
  return d === 0 ? 7 : d;
}

function offsetMs(utcMs: number, tz: string): number {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: tz,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  }).formatToParts(new Date(utcMs));
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value ?? 0);
  const asUtc = Date.UTC(get("year"), get("month") - 1, get("day"), get("hour"), get("minute"), get("second"));
  return asUtc - utcMs;
}

/** The instant a wall-clock time on a date is at home, as ISO. */
export function zonedIso(date: string, time: string, tz = FAMILY_TZ): string {
  const [y, m, d] = date.split("-").map(Number);
  const [h, mi] = time.split(":").map(Number);
  const guess = Date.UTC(y, m - 1, d, h, mi);
  let t = guess - offsetMs(guess, tz);
  t = guess - offsetMs(t, tz);
  return new Date(t).toISOString();
}

// ── Which days are school days ─────────────────────────────────────────────

export function isDayOff(school: School, date: string): boolean {
  return school.daysOff.some((d) => d.first <= date && date <= d.last);
}

/** The hours on a date, when it's a school day: in the year, a weekday with
 * hours, not a day off. */
export function schoolHoursOn(school: School, date: string): SchoolHours | null {
  if (school.firstDay && date < school.firstDay) return null;
  if (school.lastDay && date > school.lastDay) return null;
  if (isDayOff(school, date)) return null;
  return school.hours[String(weekdayOf(date))] ?? null;
}

export function planOn(school: School, date: string, duty: SchoolDuty): PlanState | null {
  return school.plan[String(weekdayOf(date))]?.[duty] ?? null;
}

export async function getSchools(admin: AdminClient, schoolId?: string): Promise<School[]> {
  let q = admin.from("calendar_schools").select(SCHOOL_COLUMNS);
  if (schoolId) q = q.eq("id", schoolId);
  const { data } = await q;
  return (data ?? []).map((r) => schoolFromRow(r as Record<string, unknown>));
}

/** What the plan says for a school day's duty: what setDuty goes back to when
 * a day's choice is cleared. */
export async function schoolPlanForEvent(
  admin: AdminClient,
  ev: { school_id?: string | null; school_day?: string | null },
  duty: SchoolDuty,
): Promise<PlanState | null> {
  if (!ev.school_id || !ev.school_day) return null;
  const [school] = await getSchools(admin, ev.school_id);
  return school ? planOn(school, ev.school_day, duty) : null;
}

// ── Making the days ────────────────────────────────────────────────────────

const SCHOOL_ROW_COLUMNS =
  "id, member_email, school_day, start_time, end_time, location, title, is_canceled, school_times_own";

interface SchoolRow {
  id: string;
  member_email: string;
  school_day: string;
  start_time: string;
  end_time: string | null;
  location: string | null;
  title: string;
  is_canceled: boolean;
  school_times_own: boolean;
}

export interface SchoolSyncResult {
  /** Days whose drive blocks may have to change: reconcile these. */
  changed: string[];
  /** Duty rows deleted (a plan duty taken away): their blocks come off
   * Google through deleteDriveEvent, then the events are reconciled. */
  removed: DutyAssignmentRow[];
}

/** Make a school's days match its settings, from today on, and fill the plan
 * into the fill window. Past days are left as they were. */
export async function syncSchoolDays(
  admin: AdminClient,
  opts: { schoolId?: string; fill?: boolean } = {},
): Promise<SchoolSyncResult> {
  const schools = await getSchools(admin, opts.schoolId);
  const result: SchoolSyncResult = { changed: [], removed: [] };
  for (const school of schools) {
    const one = await syncOne(admin, school, opts.fill !== false);
    result.changed.push(...one.changed);
    result.removed.push(...one.removed);
  }
  result.changed = [...new Set(result.changed)];
  return result;
}

async function syncOne(admin: AdminClient, school: School, fill: boolean): Promise<SchoolSyncResult> {
  const today = familyDate(Date.now());
  const horizon = addDays(today, SCHOOL_HORIZON_DAYS);
  const through = school.lastDay && school.lastDay < horizon ? school.lastDay : horizon;

  const { data: existingData, error } = await admin
    .from("calendar_events")
    .select(SCHOOL_ROW_COLUMNS)
    .eq("school_id", school.id)
    .gte("school_day", today);
  if (error) throw new Error(error.message);
  const existing = new Map<string, SchoolRow>();
  for (const r of (existingData ?? []) as unknown as SchoolRow[]) {
    existing.set(`${r.member_email}|${r.school_day}`, r);
  }

  const changed = new Set<string>();
  const upserts: Record<string, unknown>[] = [];
  const wanted = new Set<string>();
  for (let date = today; date <= through; date = addDays(date, 1)) {
    const hours = schoolHoursOn(school, date);
    if (!hours) continue;
    for (const kid of school.memberEmails) {
      const key = `${kid}|${date}`;
      wanted.add(key);
      const row = existing.get(key);
      const keepTimes = row?.school_times_own && !row.is_canceled;
      const start = keepTimes ? row.start_time : zonedIso(date, hours.start);
      const end = keepTimes ? row.end_time : zonedIso(date, hours.end);
      const same =
        row &&
        !row.is_canceled &&
        row.title === school.name &&
        (row.location ?? null) === school.location &&
        new Date(row.start_time).getTime() === new Date(start).getTime() &&
        new Date(row.end_time ?? 0).getTime() === new Date(end ?? 0).getTime();
      if (same) continue;
      if (row) changed.add(row.id);
      upserts.push({
        school_id: school.id,
        member_email: kid,
        school_day: date,
        title: school.name,
        location: school.location,
        start_time: start,
        end_time: end,
        all_day: false,
        source_type: "manual",
        is_canceled: false,
        // A day off taken back starts again from the hours.
        school_times_own: keepTimes ? true : false,
      });
    }
  }
  for (let i = 0; i < upserts.length; i += 500) {
    const { error: upError } = await admin
      .from("calendar_events")
      .upsert(upserts.slice(i, i + 500), { onConflict: "school_id,member_email,school_day" });
    if (upError) throw new Error(upError.message);
  }

  // Days that stopped being school days (a day off, a kid no longer there):
  // cancelled, which takes their drive blocks off Google. Their drivers stay
  // saved, so taking a day off back brings them back.
  const gone = [...existing.entries()]
    .filter(([key, r]) => !wanted.has(key) && !r.is_canceled)
    .map(([, r]) => r.id);
  if (gone.length) {
    const { error: cancelError } = await admin
      .from("calendar_events")
      .update({ is_canceled: true })
      .in("id", gone);
    if (cancelError) throw new Error(cancelError.message);
    gone.forEach((id) => changed.add(id));
  }

  if (!fill) return { changed: [...changed], removed: [] };
  const filled = await fillSchoolPlan(admin, school, today);
  filled.changed.forEach((id) => changed.add(id));
  return { changed: [...changed], removed: filled.removed };
}

/** The plan, into the fill window (DEFAULT_FILL_DAYS): a day following the plan gets a
 * from_default row with the plan's state (or loses it, when the plan has
 * nobody); a day with its own choice keeps it. */
async function fillSchoolPlan(
  admin: AdminClient,
  school: School,
  today: string,
): Promise<SchoolSyncResult> {
  const { data: days } = await admin
    .from("calendar_events")
    .select("id, school_day, start_time")
    .eq("school_id", school.id)
    .eq("is_canceled", false)
    .gte("school_day", today)
    .lte("school_day", addDays(today, DEFAULT_FILL_DAYS + 1));
  const inWindow = (days ?? []).filter((d) => inFillWindow(d.start_time as string));
  if (!inWindow.length) return { changed: [], removed: [] };

  const { data: dutyRows } = await admin
    .from("event_duty_assignments")
    .select(`${ASSIGNMENT_COLUMNS}, caregiver, from_default`)
    .in(
      "event_id",
      inWindow.map((d) => d.id as string),
    );
  const byKey = new Map<string, DutyAssignmentRow & { caregiver: string | null; from_default: boolean }>();
  for (const r of (dutyRows ?? []) as unknown as (DutyAssignmentRow & {
    caregiver: string | null;
    from_default: boolean;
  })[]) {
    byKey.set(`${r.event_id}|${r.duty}`, r);
  }

  const changed = new Set<string>();
  const inserts: Record<string, unknown>[] = [];
  const removed: DutyAssignmentRow[] = [];
  for (const day of inWindow) {
    const id = day.id as string;
    for (const duty of SCHOOL_DUTIES) {
      const want = planOn(school, day.school_day as string, duty);
      const row = byKey.get(`${id}|${duty}`);
      if (row && !row.from_default) continue; // the day's own choice
      const have: PlanState | null = row
        ? { assignee: row.assignee_email, isNa: row.is_na, caregiver: row.caregiver }
        : null;
      if (sameState(have, want)) continue;
      changed.add(id);
      if (!want) {
        removed.push(row as DutyAssignmentRow);
        continue;
      }
      inserts.push({
        event_id: id,
        duty,
        assignee_email: want.assignee,
        is_na: want.isNa,
        caregiver: want.caregiver,
        from_default: true,
      });
    }
  }
  if (removed.length) {
    const { error } = await admin
      .from("event_duty_assignments")
      .delete()
      .in(
        "id",
        removed.map((r) => r.id),
      );
    if (error) throw new Error(error.message);
  }
  if (inserts.length) {
    const { error } = await admin
      .from("event_duty_assignments")
      .upsert(inserts, { onConflict: "event_id,duty" });
    if (error) throw new Error(error.message);
  }
  return { changed: [...changed], removed };
}
