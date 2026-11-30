// School (00237): saving the settings, and changing one day. The days
// themselves are made in school-days.ts.
//
// Writes the database first; every Google call (drive blocks moving, the old
// School series going) runs after the response, as duty taps do, with the
// cron sweep as the safety net.

import { revalidatePath } from "next/cache";
import { after } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { normalizeCaregiver } from "./caregivers";
import {
  ASSIGNMENT_COLUMNS,
  deleteDriveEvent,
  queueDriveWork,
  reconcileEventDrive,
  type DutyAssignmentRow,
} from "./drive-events";
import { inFillWindow } from "./duty-defaults";
import { deleteCalendarEvent } from "./mutations";
import {
  SCHOOL_COLUMNS,
  SCHOOL_DUTIES,
  addDays,
  familyDate,
  getSchools,
  planOn,
  sameState,
  schoolFromRow,
  schoolHoursOn,
  syncSchoolDays,
  zonedIso,
  type DayOff,
  type PlanState,
  type School,
  type SchoolDuty,
  type SchoolHours,
  type SchoolSyncResult,
} from "./school-days";

type AdminClient = ReturnType<typeof createAdminClient>;
type Result<T = unknown> = ({ ok: true } & T) | { error: string };

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^\d{2}:\d{2}$/;

/** After the response: take removed rows' blocks off Google, then reconcile
 * the days that changed (each with its neighborhood, so the kids' blocks
 * combine). */
function driveAfter(result: SchoolSyncResult, why: string): void {
  if (!result.changed.length && !result.removed.length) return;
  const admin = createAdminClient();
  after(() =>
    queueDriveWork(async () => {
      try {
        for (const row of result.removed) await deleteDriveEvent(admin, row);
        const ids = [...new Set([...result.changed, ...result.removed.map((r) => r.event_id)])];
        // Only days near enough to have drivers have blocks to move.
        // A change of hours touches every school day: ask in batches.
        const withDrivers = new Set<string>();
        for (let i = 0; i < ids.length; i += 100) {
          const { data } = await admin
            .from("event_duty_assignments")
            .select("event_id")
            .in("event_id", ids.slice(i, i + 100));
          (data ?? []).forEach((r) => withDrivers.add(r.event_id as string));
        }
        for (const id of ids) {
          if (withDrivers.has(id) || result.removed.some((r) => r.event_id === id)) {
            await reconcileEventDrive(admin, id);
          }
        }
        revalidatePath("/calendar");
      } catch (err) {
        console.error(`[school] drive work failed after ${why}:`, err instanceof Error ? err.message : err);
      }
    }),
  );
}

/** A state a parent picked: a parent (not a kid), a caregiver we know, or not
 * needed. Null is nobody. */
async function checkState(admin: AdminClient, raw: unknown): Promise<PlanState | null | { error: string }> {
  if (raw === null || raw === undefined) return null;
  if (typeof raw !== "object") return { error: "A driver is a parent, a caregiver or not needed." };
  const r = raw as Record<string, unknown>;
  if (typeof r.assignee === "string" && r.assignee) {
    const email = r.assignee.trim().toLowerCase();
    const { data } = await admin.from("family_members").select("role").eq("email", email).maybeSingle();
    if (!data || data.role === "kid") return { error: "Only a parent can drive." };
    return { assignee: email, isNa: false, caregiver: null };
  }
  if (typeof r.caregiver === "string" && r.caregiver) {
    const caregiver = normalizeCaregiver(r.caregiver);
    if (!caregiver) return { error: "Unknown caregiver." };
    return { assignee: null, isNa: false, caregiver };
  }
  if (r.isNa === true) return { assignee: null, isNa: true, caregiver: null };
  return null;
}

export interface SchoolInput {
  id?: string | null;
  name?: string | null;
  location?: string | null;
  memberEmails?: string[];
  firstDay?: string | null;
  lastDay?: string | null;
  hours?: Record<string, SchoolHours>;
  plan?: Record<string, Partial<Record<SchoolDuty, unknown>>>;
  daysOff?: DayOff[];
}

/** Save a school's settings (making it, the first time), then make its days
 * match. `retire`: the Google series the school replaces (the old School
 * events, on the first save): their days hand their drivers, and so their
 * drive blocks, to the school's days, and then they're deleted. */
export async function saveSchool(
  input: SchoolInput,
  retire: string[] = [],
): Promise<Result<{ id: string }>> {
  const admin = createAdminClient();

  const kids = [...new Set((input.memberEmails ?? []).map((e) => e.trim().toLowerCase()))];
  if (kids.length) {
    const { data } = await admin.from("family_members").select("email, role").in("email", kids);
    if ((data ?? []).filter((m) => m.role === "kid").length !== kids.length) {
      return { error: "Only kids go to school." };
    }
  }
  for (const d of [input.firstDay, input.lastDay]) {
    if (d && !DATE.test(d)) return { error: "A school day is a date." };
  }
  if (input.firstDay && input.lastDay && input.firstDay > input.lastDay) {
    return { error: "The last day of school is before the first." };
  }

  const hours: Record<string, SchoolHours> = {};
  for (const [k, h] of Object.entries(input.hours ?? {})) {
    if (!/^[1-7]$/.test(k) || !h) continue;
    if (!TIME.test(h.start) || !TIME.test(h.end) || h.start >= h.end) {
      return { error: "School has to start before it ends." };
    }
    hours[k] = { start: h.start, end: h.end };
  }
  const plan: Record<string, Partial<Record<SchoolDuty, PlanState>>> = {};
  for (const [k, day] of Object.entries(input.plan ?? {})) {
    if (!/^[1-7]$/.test(k) || !day) continue;
    for (const duty of SCHOOL_DUTIES) {
      const s = await checkState(admin, day[duty]);
      if (s && "error" in s) return s;
      if (s) (plan[k] ??= {})[duty] = s;
    }
  }
  const daysOff: DayOff[] = [];
  for (const d of input.daysOff ?? []) {
    if (!DATE.test(d.first) || !DATE.test(d.last)) return { error: "A day off is a date." };
    daysOff.push({
      first: d.first <= d.last ? d.first : d.last,
      last: d.first <= d.last ? d.last : d.first,
      label: d.label?.trim() || null,
    });
  }
  daysOff.sort((a, b) => a.first.localeCompare(b.first));

  const row = {
    name: input.name?.trim() || "School",
    location: input.location?.trim() || null,
    member_emails: kids,
    first_day: input.firstDay || null,
    last_day: input.lastDay || null,
    hours,
    plan,
    days_off: daysOff,
  };
  const { data: saved, error } = input.id
    ? await admin.from("calendar_schools").update(row).eq("id", input.id).select(SCHOOL_COLUMNS).single()
    : await admin.from("calendar_schools").insert(row).select(SCHOOL_COLUMNS).single();
  if (error || !saved) return { error: error?.message ?? "Couldn't save School." };
  const school = schoolFromRow(saved as Record<string, unknown>);

  try {
    // The days first, without the plan, so the old series' drivers can move
    // onto them before the plan fills in around them.
    const made = await syncSchoolDays(admin, { schoolId: school.id, fill: false });
    const series = retire.length ? await retireSeries(admin, school, retire) : [];
    const filled = await syncSchoolDays(admin, { schoolId: school.id });
    const result = {
      changed: [...new Set([...made.changed, ...filled.changed, ...series.flatMap((s) => s.moved)])],
      removed: filled.removed,
    };
    driveAfter(result, "School saved");
    if (series.length) {
      after(async () => {
        for (const s of series) {
          await deleteCalendarEvent(s.rowId, "series").catch((err) =>
            console.error("[school] old School series not deleted:", err instanceof Error ? err.message : err),
          );
        }
      });
    }
  } catch (err) {
    return { error: err instanceof Error ? err.message : "Couldn't make the school days." };
  }
  revalidatePath("/calendar");
  return { ok: true, id: school.id };
}

/** The old series' upcoming days hand their drivers (and the drive blocks
 * those made) to the school's days for the same kid and date, so nothing on
 * Google is deleted and made again. Returns, per series, one of its rows to
 * delete it by, and the school days that got drivers. */
async function retireSeries(
  admin: AdminClient,
  school: School,
  seriesIds: string[],
): Promise<{ rowId: string; moved: string[] }[]> {
  const today = familyDate(Date.now());
  const out: { rowId: string; moved: string[] }[] = [];
  for (const seriesId of seriesIds) {
    const { data: rows } = await admin
      .from("calendar_events")
      .select("id, member_email, start_time, is_canceled")
      .eq("google_recurring_event_id", seriesId);
    // Only a kid's own series, of a kid at this school.
    const own = (rows ?? []).filter((r) => school.memberEmails.includes(r.member_email as string));
    if (!own.length || own.length !== (rows ?? []).length) continue;

    const upcoming = own.filter((r) => !r.is_canceled && familyDate(r.start_time as string) >= today);
    const { data: days } = await admin
      .from("calendar_events")
      .select("id, member_email, school_day")
      .eq("school_id", school.id)
      .gte("school_day", today);
    const dayFor = new Map((days ?? []).map((d) => [`${d.member_email}|${d.school_day}`, d.id as string]));

    const moved: string[] = [];
    for (const r of upcoming) {
      const target = dayFor.get(`${r.member_email}|${familyDate(r.start_time as string)}`);
      if (!target) continue;
      const { data: duties } = await admin
        .from("event_duty_assignments")
        .select("id")
        .eq("event_id", r.id as string);
      if (!duties?.length) continue;
      await admin.from("event_duty_assignments").update({ event_id: target }).eq("event_id", r.id as string);
      await admin
        .from("calendar_events")
        .update({ drive_source_event_id: target })
        .eq("drive_source_event_id", r.id as string);
      moved.push(target);
    }
    await admin.from("calendar_duty_defaults").delete().eq("series_id", seriesId);
    out.push({ rowId: own[0].id as string, moved });
  }
  return out;
}

export interface SchoolDayChange {
  /** The kids it's for; all of the school's when left out. */
  kids?: string[];
  /** A driver, null for nobody, or "plan" to follow the weekly plan again. */
  dropoff?: unknown;
  pickup?: unknown;
  /** "08:00", or "plan" for the school's hours. */
  dropoffTime?: string;
  pickupTime?: string;
  /** true: no school that day; false: school after all. */
  off?: boolean;
}

/** Change one school day: its drivers, its times, or whether there's school. */
export async function setSchoolDay(
  schoolId: string,
  day: string,
  change: SchoolDayChange,
): Promise<Result> {
  if (!DATE.test(day)) return { error: "Which day?" };
  const admin = createAdminClient();
  const [school] = await getSchools(admin, schoolId);
  if (!school) return { error: "School not found." };

  if (change.off !== undefined) {
    const daysOff = change.off ? withDayOff(school.daysOff, day) : withoutDayOff(school.daysOff, day);
    const { error } = await admin.from("calendar_schools").update({ days_off: daysOff }).eq("id", schoolId);
    if (error) return { error: error.message };
    try {
      driveAfter(await syncSchoolDays(admin, { schoolId }), change.off ? "a day off" : "a day back");
    } catch (err) {
      return { error: err instanceof Error ? err.message : "Couldn't change the day." };
    }
    revalidatePath("/calendar");
    return { ok: true };
  }

  const hours = schoolHoursOn(school, day);
  if (!hours) return { error: "There's no school that day." };
  const kids = (change.kids?.length ? change.kids : school.memberEmails).map((e) => e.toLowerCase());
  const { data: rows } = await admin
    .from("calendar_events")
    .select("id, member_email, start_time, end_time")
    .eq("school_id", schoolId)
    .eq("school_day", day)
    .eq("is_canceled", false)
    .in("member_email", kids);
  if (!rows?.length) return { error: "There's no school that day." };

  const changed = new Set<string>();
  const removed: DutyAssignmentRow[] = [];

  // Times: the day's own, or back to the hours.
  if (change.dropoffTime !== undefined || change.pickupTime !== undefined) {
    for (const t of [change.dropoffTime, change.pickupTime]) {
      if (t !== undefined && t !== "plan" && !TIME.test(t)) return { error: "A time is like 08:00." };
    }
    for (const r of rows) {
      const start =
        change.dropoffTime === undefined
          ? (r.start_time as string)
          : zonedIso(day, change.dropoffTime === "plan" ? hours.start : change.dropoffTime);
      const end =
        change.pickupTime === undefined
          ? (r.end_time as string)
          : zonedIso(day, change.pickupTime === "plan" ? hours.end : change.pickupTime);
      if (new Date(start) >= new Date(end)) return { error: "Drop-off has to be before pick-up." };
      const own =
        new Date(start).getTime() !== new Date(zonedIso(day, hours.start)).getTime() ||
        new Date(end).getTime() !== new Date(zonedIso(day, hours.end)).getTime();
      const { error } = await admin
        .from("calendar_events")
        .update({ start_time: start, end_time: end, school_times_own: own })
        .eq("id", r.id as string);
      if (error) return { error: error.message };
      changed.add(r.id as string);
    }
  }

  // Drivers: the day's own choice, or back to the plan.
  for (const duty of SCHOOL_DUTIES) {
    const raw = change[duty];
    if (raw === undefined) continue;
    const want = raw === "plan" ? "plan" : await checkState(admin, raw);
    if (want && want !== "plan" && "error" in want) return want;
    const planned = planOn(school, day, duty);
    const follows = want === "plan" || sameState(want as PlanState | null, planned);
    // A day's own choice is someone or not needed. "Nobody" is no row, and a
    // day with no row follows the plan, so it can't be a day's own choice.
    if (!follows && !want) return { error: "Pick someone, or Not needed." };
    const state = follows ? planned : (want as PlanState);
    for (const r of rows) {
      const id = r.id as string;
      const { data: existing } = await admin
        .from("event_duty_assignments")
        .select(ASSIGNMENT_COLUMNS)
        .eq("event_id", id)
        .eq("duty", duty)
        .maybeSingle();
      if (!state || (follows && !inFillWindow(r.start_time as string))) {
        // The plan has nobody, or the day follows the plan further out than
        // it's filled in: no row (the apps show the plan).
        if (existing) {
          await admin.from("event_duty_assignments").delete().eq("id", (existing as { id: string }).id);
          removed.push(existing as unknown as DutyAssignmentRow);
        }
        continue;
      }
      const { error } = await admin.from("event_duty_assignments").upsert(
        {
          event_id: id,
          duty,
          assignee_email: state.assignee,
          is_na: state.isNa,
          caregiver: state.caregiver,
          from_default: follows,
        },
        { onConflict: "event_id,duty" },
      );
      if (error) return { error: error.message };
      changed.add(id);
    }
  }

  driveAfter({ changed: [...changed], removed }, "a school day changed");
  revalidatePath("/calendar");
  return { ok: true };
}

/** The days off with `day` added: a range of its own, unless one has it. */
export function withDayOff(daysOff: DayOff[], day: string): DayOff[] {
  if (daysOff.some((d) => d.first <= day && day <= d.last)) return daysOff;
  return [...daysOff, { first: day, last: day, label: null }].sort((a, b) => a.first.localeCompare(b.first));
}

/** The days off with `day` taken out: a range that has it splits around it. */
export function withoutDayOff(daysOff: DayOff[], day: string): DayOff[] {
  const out: DayOff[] = [];
  for (const d of daysOff) {
    if (day < d.first || day > d.last) {
      out.push(d);
      continue;
    }
    if (d.first < day) out.push({ ...d, last: addDays(day, -1) });
    if (day < d.last) out.push({ ...d, first: addDays(day, 1) });
  }
  return out;
}
