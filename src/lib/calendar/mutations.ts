// Core calendar mutations, shared by the signed-in server actions
// (src/app/(calendar)/calendar/actions.ts, which wrap these with requireParent)
// and the token-authenticated agent API (src/app/api/agent/calendar/*). No auth
// here — callers are responsible for it. All writes go through the service-role
// client; Google/TeamSnap side effects match what the UI does.

import { revalidatePath } from "next/cache";
import { after } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import {
  insertGoogleEvent,
  patchGoogleEvent,
  deleteGoogleEvent,
  getGoogleEvent,
  listGoogleEventInstances,
  googleTimesToEvent,
  isGoogleMadeRefusal,
  eventToGoogleBody,
  DEFAULT_REMINDERS,
  type GoogleCredential,
} from "@/lib/calendar/google";
import {
  syncWindow,
  attendeesJson,
  rruleFromRecurrence,
} from "@/lib/calendar/google-sync";
import { FAMILY_TZ } from "@/lib/calendar/drive-time";
import {
  credForMember,
  syncEventGuests,
  syncOwnerGoing,
  importerEnabled,
  getMemberPrimary,
} from "@/lib/calendar/materialize";
import {
  reconcileEventDrive,
  reconcileDriveAround,
  deleteDriveEvent,
  queueDriveWork,
  ASSIGNMENT_COLUMNS,
  type DutyAssignmentRow,
  type Duty,
} from "@/lib/calendar/drive-events";
import { allDayInstant, isHomeLocation } from "@/lib/calendar/calendar-utils";
import { normalizeCaregiver } from "@/lib/calendar/caregivers";
import { answerInvite } from "@/lib/calendar/invites";
import { isOutsideInvite, nameFromEmail } from "@/lib/calendar/guest-list";
import type { GoogleAttendee } from "@/lib/calendar/types";
import {
  fillDutyDefaults,
  inFillWindow,
  seriesDayIds,
  weeklyDutyForEvent,
} from "@/lib/calendar/duty-defaults";
import { familyWeekday } from "@/lib/calendar/duty-weekly";
import { schoolPlanForEvent } from "@/lib/calendar/school-days";

export type ManualEventInput = {
  // The Google source to write into, or null for an app-only ("manual") event.
  calendarSourceId: string | null;
  // Only used for manual events — Google events belong to the source's member.
  memberEmail: string | null;
  title: string;
  location: string | null;
  description: string | null;
  startTime: string; // ISO
  endTime: string | null; // ISO
  allDay: boolean;
  // The repeat rule (an RRULE body, "FREQ=WEEKLY;..."), for Google events
  // only. Left out, the event keeps whatever it has; null stops it repeating.
  rrule?: string | null;
};

// Fields shared by manual and Google event rows (source_type / external_id are
// set per source by the callers).
function baseEventColumns(input: ManualEventInput) {
  return {
    title: input.title.trim(),
    location: input.location?.trim() || null,
    description: input.description?.trim() || null,
    // All-day events are pinned to midnight UTC of their wall-clock date — the
    // single anchor every sync path and the Calendar views agree on, so the day
    // reads back correctly in every timezone (see calendar-utils' eventDayKey).
    start_time: input.allDay ? allDayInstant(input.startTime) : input.startTime,
    end_time:
      input.allDay && input.endTime
        ? allDayInstant(input.endTime)
        : input.endTime,
    all_day: input.allDay,
  };
}

type GoogleWriteTarget = {
  sourceId: string;
  memberEmail: string | null;
  googleCalendarId: string;
  cred: GoogleCredential;
};

/** Resolve a calendar source to a Google write target, or null if it isn't a
 * (writable) Google source. Managed members (kids, who never sign in) write via
 * domain-wide delegation; connected members via their own OAuth token. */
async function googleTarget(
  admin: ReturnType<typeof createAdminClient>,
  sourceId: string | null,
): Promise<GoogleWriteTarget | null> {
  if (!sourceId) return null;
  const { data: src } = await admin
    .from("calendar_sources")
    .select(
      "id, member_email, source_type, google_calendar_id, google_connection_email",
    )
    .eq("id", sourceId)
    .maybeSingle();
  if (
    !src ||
    src.source_type !== "google" ||
    !src.google_calendar_id
  ) {
    return null;
  }
  const connectionEmail = src.google_connection_email ?? src.member_email;
  if (!connectionEmail) return null;
  return {
    sourceId: src.id,
    memberEmail: src.member_email,
    googleCalendarId: src.google_calendar_id,
    cred: await credForMember(admin, src.member_email, connectionEmail),
  };
}

export async function createCalendarEvent(
  input: ManualEventInput,
): Promise<string> {
  const admin = createAdminClient();

  // Writing into a Google calendar: push to Google first, then mirror locally so
  // the row carries the Google event id for later edits/deletes.
  const target = await googleTarget(admin, input.calendarSourceId);
  if (target && input.rrule) {
    // A repeating event: Google expands the rule, and every occurrence in the
    // sync window is mirrored now, under the ids the next sync will find.
    const created = await insertGoogleEvent(
      target.cred,
      target.googleCalendarId,
      {
        ...recurringGoogleBody(input),
        recurrence: [`RRULE:${input.rrule}`],
        reminders: DEFAULT_REMINDERS,
      },
    );
    const rows = await mirrorSeries(admin, target, created.id);
    if (!rows.length) throw new Error("Couldn't create the event.");
    revalidatePath("/calendar");
    return rows[0].id;
  }
  if (target) {
    const created = await insertGoogleEvent(
      target.cred,
      target.googleCalendarId,
      { ...eventToGoogleBody(input), reminders: DEFAULT_REMINDERS },
    );
    const { data, error } = await admin
      .from("calendar_events")
      .insert({
        ...baseEventColumns(input),
        member_email: target.memberEmail,
        calendar_source_id: target.sourceId,
        source_type: "google" as const,
        external_id: `google:${created.id}`,
      })
      .select("id")
      .single();
    if (error || !data)
      throw new Error(error?.message ?? "Couldn't create the event.");
    revalidatePath("/calendar");
    return data.id as string;
  }

  // App-only manual event.
  const { data, error } = await admin
    .from("calendar_events")
    .insert({
      ...baseEventColumns(input),
      member_email: input.memberEmail,
      source_type: "manual" as const,
    })
    .select("id")
    .single();
  if (error || !data)
    throw new Error(error?.message ?? "Couldn't create the event.");
  revalidatePath("/calendar");
  return data.id as string;
}

/** Save an edit. For one of a repeating Google series, `scope: "series"`
 * makes the edit to every occurrence (Google Calendar's "All events");
 * otherwise it's to this one alone. A change to the repeat rule itself
 * (`input.rrule`) is always to the whole series. */
export async function updateCalendarEvent(
  id: string,
  input: ManualEventInput,
  scope: "this" | "series" = "this",
): Promise<void> {
  const admin = createAdminClient();

  const { data: ev } = await admin
    .from("calendar_events")
    .select(
      "id, member_email, source_type, calendar_source_id, external_id, start_time, end_time, all_day, rrule, google_recurring_event_id",
    )
    .eq("id", id)
    .single();

  // Editing a Google event writes back to Google (it stays on its calendar — we
  // don't move events between calendars from here).
  if (
    ev?.source_type === "google" &&
    ev.external_id?.startsWith("google:") &&
    ev.calendar_source_id
  ) {
    const target = await googleTarget(admin, ev.calendar_source_id);
    if (!target) throw new Error("This calendar is no longer connected.");
    const googleEventId = ev.external_id.slice("google:".length);
    const seriesId = ev.google_recurring_event_id as string | null;
    const ruleChanged =
      input.rrule !== undefined && (input.rrule ?? null) !== (ev.rrule ?? null);

    if (ruleChanged && !input.rrule && seriesId) {
      await stopRepeating(admin, target, id, googleEventId, seriesId, input);
    } else if (ruleChanged && input.rrule && !seriesId) {
      // A one-off event starts repeating: it becomes the series, and its row
      // the first occurrence.
      await patchGoogleEvent(target.cred, target.googleCalendarId, googleEventId, {
        ...recurringGoogleBody(input),
        recurrence: [`RRULE:${input.rrule}`],
      });
      await mirrorSeries(admin, target, googleEventId, dayShift(ev, input));
    } else if (seriesId && (scope === "series" || ruleChanged)) {
      await updateSeries(admin, target, seriesId, ev, input, ruleChanged);
    } else {
      await patchGoogleEvent(
        target.cred,
        target.googleCalendarId,
        googleEventId,
        eventToGoogleBody(input),
      );
      const { error } = await admin
        .from("calendar_events")
        .update(baseEventColumns(input))
        .eq("id", id);
      if (error) throw new Error(error.message);
    }
    await settleDutiesAfterTimeChange(admin, id, ev, input);
    revalidatePath("/calendar");
    return;
  }

  // Manual event.
  const { error } = await admin
    .from("calendar_events")
    .update({ ...baseEventColumns(input), member_email: input.memberEmail })
    .eq("id", id);
  if (error) throw new Error(error.message);
  if (ev?.member_email && input.memberEmail && ev.member_email !== input.memberEmail) {
    await keepPreviousOwnerGoing(admin, id, ev.member_email as string, input.memberEmail);
  }
  if (ev) await settleDutiesAfterTimeChange(admin, id, ev, input);
  revalidatePath("/calendar");
}

// ---------------------------------------------------------------------------
// Repeating events. Google owns the rule and its expansion; the app mirrors
// one row per occurrence (as sync does), and going and drives hang off those
// rows. So whatever changes a series keeps each occurrence's row where it can.
// ---------------------------------------------------------------------------

/** A repeating event's body. Google needs a named zone on a repeating timed
 * event, so the rule follows the family's clock across daylight saving. */
function recurringGoogleBody(input: ManualEventInput): Record<string, unknown> {
  const body = eventToGoogleBody(input);
  if (!input.allDay) {
    body.start = { ...(body.start as object), timeZone: FAMILY_TZ };
    body.end = { ...(body.end as object), timeZone: FAMILY_TZ };
  }
  return body;
}

/** The wall-clock date an event is on: an all-day one's stored UTC date, a
 * timed one's date on the family's clock. */
function localDay(iso: string, allDay: boolean): string {
  return allDay
    ? new Date(iso).toISOString().slice(0, 10)
    : new Date(iso).toLocaleDateString("en-CA", { timeZone: FAMILY_TZ });
}

function addDaysTo(ymd: string, days: number): string {
  const d = new Date(`${ymd}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

function daysBetween(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86_400_000);
}

/** "19:05" on the family's clock. */
function localClock(iso: string): string {
  return new Date(iso).toLocaleTimeString("en-GB", {
    timeZone: FAMILY_TZ,
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  });
}

/** How many days an edit moves an event by. */
function dayShift(
  before: { start_time: string; all_day: boolean },
  input: ManualEventInput,
): number {
  const after_ = baseEventColumns(input);
  return daysBetween(
    localDay(before.start_time, before.all_day),
    localDay(after_.start_time, input.allDay),
  );
}

/** Bring the app's rows for a Google series in line with Google: one row per
 * occurrence in the sync window. An occurrence keeps the row it had (by its
 * Google id, else by its date, `shiftDays` later when the series just moved)
 * so going and drives survive; new occurrences get rows, and rows whose
 * occurrence is gone are cancelled, as sync would. Returns the rows by start. */
async function mirrorSeries(
  admin: ReturnType<typeof createAdminClient>,
  target: GoogleWriteTarget,
  seriesId: string,
  shiftDays = 0,
): Promise<{ id: string; start_time: string }[]> {
  const master = await getGoogleEvent(target.cred, target.googleCalendarId, seriesId);
  const rrule = rruleFromRecurrence(master?.recurrence);
  const window = syncWindow();
  const instances = (
    await listGoogleEventInstances(target.cred, target.googleCalendarId, seriesId, window)
  ).filter((i) => i.status !== "cancelled");

  type Row = {
    id: string;
    external_id: string | null;
    start_time: string;
    all_day: boolean;
    is_canceled: boolean;
    owner_not_going: boolean;
  };
  const columns = "id, external_id, start_time, all_day, is_canceled, owner_not_going";
  const [{ data: bySeries }, { data: byId }] = await Promise.all([
    admin
      .from("calendar_events")
      .select(columns)
      .eq("calendar_source_id", target.sourceId)
      .eq("google_recurring_event_id", seriesId),
    admin
      .from("calendar_events")
      .select(columns)
      .eq("calendar_source_id", target.sourceId)
      .eq("external_id", `google:${seriesId}`),
  ]);
  const rows = [...(bySeries ?? []), ...(byId ?? [])] as Row[];
  const byExternal = new Map(rows.map((r) => [r.external_id, r]));
  const byDay = new Map<string, Row>();
  for (const r of rows) {
    const day = addDaysTo(localDay(r.start_time, r.all_day), shiftDays);
    if (!byDay.has(day)) byDay.set(day, r);
  }

  const claimed = new Set<string>();
  const kept: { row: Row; columns: Record<string, unknown> }[] = [];
  const fresh: Record<string, unknown>[] = [];
  for (const inst of instances) {
    const times = googleTimesToEvent(inst);
    if (!times.start_time) continue;
    const externalId = `google:${inst.id}`;
    const cols = {
      title: inst.summary ?? "Event",
      description: inst.description ?? null,
      location: inst.location ?? null,
      ...times,
      external_id: externalId,
      google_recurring_event_id: seriesId,
      rrule,
      is_canceled: false,
    };
    let row = byExternal.get(externalId);
    if (!row || claimed.has(row.id)) {
      row = byDay.get(localDay(times.start_time, times.all_day));
    }
    if (row && !claimed.has(row.id)) {
      claimed.add(row.id);
      kept.push({ row, columns: cols });
    } else {
      fresh.push({
        ...cols,
        member_email: target.memberEmail,
        calendar_source_id: target.sourceId,
        source_type: "google" as const,
        organizer_email: inst.organizer?.email?.toLowerCase() ?? null,
        google_attendees: attendeesJson(inst),
        guests_can_invite: inst.guestsCanInviteOthers !== false,
      });
    }
  }

  const inChunks = async <T,>(items: T[], run: (item: T) => PromiseLike<unknown>) => {
    for (let i = 0; i < items.length; i += 25) {
      await Promise.all(items.slice(i, i + 25).map(run));
    }
  };
  // Rows whose occurrence is gone: out of the way first, so their Google ids
  // are free for the rows taking them over.
  const gone = rows.filter(
    (r) =>
      !claimed.has(r.id) &&
      !r.owner_not_going &&
      +new Date(r.start_time) >= +new Date(window.timeMin) &&
      +new Date(r.start_time) <= +new Date(window.timeMax),
  );
  await inChunks(gone, (r) =>
    admin
      .from("calendar_events")
      .update({ is_canceled: true, external_id: `google:gone:${r.id}` })
      .eq("id", r.id),
  );
  // When a series moves by one of its own steps, an occurrence's new Google
  // id is its neighbour's old one: park the ids that change before setting
  // them, so no two rows hold the same one on the way.
  const moving = kept.filter((k) => k.row.external_id !== k.columns.external_id);
  await inChunks(moving, (k) =>
    admin
      .from("calendar_events")
      .update({ external_id: `google:moving:${k.row.id}` })
      .eq("id", k.row.id),
  );
  await inChunks(kept, async (k) => {
    const { error } = await admin
      .from("calendar_events")
      .update(k.columns)
      .eq("id", k.row.id);
    if (error) throw new Error(error.message);
  });

  const out = kept.map((k) => ({
    id: k.row.id,
    start_time: k.columns.start_time as string,
  }));
  if (fresh.length) {
    const { data, error } = await admin
      .from("calendar_events")
      .upsert(fresh, { onConflict: "calendar_source_id,external_id" })
      .select("id, start_time");
    if (error) throw new Error(error.message);
    out.push(...((data ?? []) as { id: string; start_time: string }[]));
  }
  return out.sort((a, b) => +new Date(a.start_time) - +new Date(b.start_time));
}

/** An edit to every occurrence of a series: made to the series itself on
 * Google, then mirrored. A new time is carried over as the same move on the
 * clock (so "an hour later" is an hour later on every occurrence). */
async function updateSeries(
  admin: ReturnType<typeof createAdminClient>,
  target: GoogleWriteTarget,
  seriesId: string,
  before: { start_time: string; end_time: string | null; all_day: boolean },
  input: ManualEventInput,
  ruleChanged: boolean,
): Promise<void> {
  const master = await getGoogleEvent(target.cred, target.googleCalendarId, seriesId);
  if (!master || master.status === "cancelled") {
    throw new Error("This repeating event is no longer on Google Calendar.");
  }
  const body = eventToGoogleBody(input);
  const after_ = baseEventColumns(input);
  const sameInstant = (a: string | null, b: string | null) =>
    (a == null) === (b == null) && (a == null || +new Date(a) === +new Date(b!));
  const timeChanged =
    before.all_day !== input.allDay ||
    !sameInstant(before.start_time, after_.start_time) ||
    !sameInstant(before.end_time, after_.end_time);
  const shift = timeChanged ? dayShift(before, input) : 0;

  if (!timeChanged) {
    delete body.start;
    delete body.end;
  } else {
    const masterDay = master.start?.date
      ?? (master.start?.dateTime ? localDay(master.start.dateTime, false) : null);
    if (!masterDay) throw new Error("This repeating event has no start on Google Calendar.");
    const startDay = addDaysTo(masterDay, shift);
    if (input.allDay) {
      const span = after_.end_time
        ? Math.max(1, daysBetween(localDay(after_.start_time, true), localDay(after_.end_time, true)))
        : 1;
      body.start = { date: startDay, dateTime: null, timeZone: null };
      body.end = { date: addDaysTo(startDay, span), dateTime: null, timeZone: null };
    } else {
      const end = after_.end_time ?? after_.start_time;
      const endDay = addDaysTo(
        startDay,
        daysBetween(localDay(after_.start_time, false), localDay(end, false)),
      );
      body.start = {
        dateTime: `${startDay}T${localClock(after_.start_time)}:00`,
        timeZone: FAMILY_TZ,
        date: null,
      };
      body.end = {
        dateTime: `${endDay}T${localClock(end)}:00`,
        timeZone: FAMILY_TZ,
        date: null,
      };
    }
  }
  if (ruleChanged && input.rrule) {
    body.recurrence = [
      ...(master.recurrence ?? []).filter((line) => !line.startsWith("RRULE:")),
      `RRULE:${input.rrule}`,
    ];
  }

  await patchGoogleEvent(target.cred, target.googleCalendarId, seriesId, body);
  const rows = await mirrorSeries(admin, target, seriesId, shift);

  // Every occurrence that moved takes its drive blocks with it.
  if (timeChanged && rows.length) {
    const { data: duties } = await admin
      .from("event_duty_assignments")
      .select("event_id")
      .in("event_id", rows.map((r) => r.id));
    const withDuties = [...new Set((duties ?? []).map((d) => d.event_id as string))];
    if (withDuties.length) {
      after(() =>
        queueDriveWork(async () => {
          for (const eventId of withDuties) {
            try {
              await reconcileEventDrive(admin, eventId);
            } catch (err) {
              // best-effort: the next sweep reshapes the blocks
              console.error(
                `[drive] reconcile failed after series change (event ${eventId}):`,
                err instanceof Error ? err.message : err,
              );
            }
          }
          revalidatePath("/calendar");
        }),
      );
    }
  }
}

/** A repeating event stops repeating: this occurrence stays, as an ordinary
 * event with its guests, and the rest of the series goes. The copy is made
 * first, so a refusal part-way leaves the series as it was. */
async function stopRepeating(
  admin: ReturnType<typeof createAdminClient>,
  target: GoogleWriteTarget,
  id: string,
  googleEventId: string,
  seriesId: string,
  input: ManualEventInput,
): Promise<void> {
  const { cred, googleCalendarId } = target;
  const occurrence = await getGoogleEvent(cred, googleCalendarId, googleEventId);
  const copy = await insertGoogleEvent(
    cred,
    googleCalendarId,
    {
      ...eventToGoogleBody(input),
      attendees: (occurrence?.attendees ?? [])
        .filter((a) => a.email)
        .map((a) => ({ email: a.email, responseStatus: a.responseStatus })),
      reminders: DEFAULT_REMINDERS,
    },
    { sendUpdates: "none" },
  );
  try {
    await deleteGoogleEvent(cred, googleCalendarId, seriesId, { sendUpdates: "none" });
  } catch (err) {
    await deleteGoogleEvent(cred, googleCalendarId, copy.id, {
      sendUpdates: "none",
    }).catch(() => {});
    throw err;
  }

  const { error } = await admin
    .from("calendar_events")
    .update({
      ...baseEventColumns(input),
      external_id: `google:${copy.id}`,
      google_recurring_event_id: null,
      rrule: null,
    })
    .eq("id", id);
  if (error) throw new Error(error.message);

  // The other occurrences, with the drive blocks their duties put on a
  // parent's calendar (see deleteCalendarEvent).
  const { data: siblings } = await admin
    .from("calendar_events")
    .select("id, start_time")
    .eq("calendar_source_id", target.sourceId)
    .eq("google_recurring_event_id", seriesId)
    .neq("id", id);
  const ids = (siblings ?? []).map((r) => r.id as string);
  if (!ids.length) return;
  const { data: duties } = await admin
    .from("event_duty_assignments")
    .select(ASSIGNMENT_COLUMNS)
    .in("event_id", ids);
  for (const a of duties ?? []) {
    await deleteDriveEvent(admin, a as unknown as DutyAssignmentRow).catch(() => {});
  }
  const { error: deleteError } = await admin
    .from("calendar_events")
    .delete()
    .in("id", ids);
  if (deleteError) throw new Error(deleteError.message);
  const withDuties = new Set(
    (duties ?? []).map((d) => (d as unknown as DutyAssignmentRow).event_id),
  );
  const starts = (siblings ?? [])
    .filter((r) => withDuties.has(r.id as string) && r.start_time)
    .map((r) => r.start_time as string);
  if (starts.length) {
    after(() =>
      queueDriveWork(async () => {
        try {
          for (const startTime of starts) await reconcileDriveAround(admin, startTime);
          revalidatePath("/calendar");
        } catch (err) {
          console.error(
            "[drive] neighborhood reconcile failed after a series stopped repeating:",
            err instanceof Error ? err.message : err,
          );
        }
      }),
    );
  }
}

/** A time change moves an event's drive blocks (and can merge them into — or
 * split them from — a neighbor's multi-stop trip). The sweep would catch it
 * eventually, but an edit/drag should land its blocks promptly: reconcile the
 * OLD neighborhood (re-expand whatever this event was merged with) and the new
 * one after the response, like deleteCalendarEvent does. */
async function settleDutiesAfterTimeChange(
  admin: ReturnType<typeof createAdminClient>,
  eventId: string,
  before: { start_time: string; end_time: string | null },
  input: ManualEventInput,
): Promise<void> {
  const after_ = baseEventColumns(input);
  const sameInstant = (a: string | null, b: string | null) =>
    (a == null) === (b == null) && (a == null || +new Date(a) === +new Date(b!));
  if (
    sameInstant(before.start_time, after_.start_time) &&
    sameInstant(before.end_time, after_.end_time)
  ) {
    return;
  }
  const { data: duties } = await admin
    .from("event_duty_assignments")
    .select("event_id")
    .eq("event_id", eventId)
    .limit(1);
  if (!duties?.length) return;
  const oldStart = before.start_time;
  after(() =>
    queueDriveWork(async () => {
      try {
        if (!sameInstant(oldStart, after_.start_time)) {
          await reconcileDriveAround(admin, oldStart);
        }
        await reconcileEventDrive(admin, eventId);
        revalidatePath("/calendar");
      } catch (err) {
        // best-effort: the next sweep reshapes the blocks
        console.error(
          `[drive] reconcile failed after time change (event ${eventId}):`,
          err instanceof Error ? err.message : err,
        );
      }
    }),
  );
}

/** Delete an event. For one of a repeating Google series, `scope: "series"`
 * deletes the whole series instead: every occurrence, past and to come, the
 * way Google Calendar's "All events" does. An event that isn't part of a
 * series is deleted on its own either way. */
export async function deleteCalendarEvent(
  id: string,
  scope: "this" | "series" = "this",
): Promise<void> {
  const admin = createAdminClient();

  const { data: ev } = await admin
    .from("calendar_events")
    .select(
      "id, source_type, calendar_source_id, external_id, start_time, google_recurring_event_id",
    )
    .eq("id", id)
    .single();

  const isGoogle =
    ev?.source_type === "google" &&
    ev.external_id?.startsWith("google:") &&
    ev.calendar_source_id;
  const seriesId =
    scope === "series" && isGoogle ? ev.google_recurring_event_id : null;

  // The rows going away: this one, or every mirrored occurrence of its series
  // on the same calendar. (Guests' copies on other calendars go on their next
  // sync, as they do for a single delete.)
  let rows: { id: string; start_time: string | null }[] = [
    { id, start_time: (ev?.start_time as string | null) ?? null },
  ];
  if (seriesId) {
    const { data: siblings, error } = await admin
      .from("calendar_events")
      .select("id, start_time")
      .eq("calendar_source_id", ev!.calendar_source_id)
      .eq("google_recurring_event_id", seriesId);
    if (error) throw new Error(error.message);
    if (siblings?.length) rows = siblings;
  }
  const ids = rows.map((r) => r.id);

  if (isGoogle) {
    const target = await googleTarget(admin, ev.calendar_source_id);
    if (target) {
      // Deleting the series master takes every occurrence with it.
      await deleteGoogleEvent(
        target.cred,
        target.googleCalendarId,
        seriesId ?? ev.external_id!.slice("google:".length),
      );
    }
  }

  // Drive blocks these events' duty assignments materialized live on a PARENT's
  // Google calendar — delete them BEFORE the row delete, because the cascade
  // erases the assignment ledger (the only record of where the blocks live).
  const { data: duties } = await admin
    .from("event_duty_assignments")
    .select(ASSIGNMENT_COLUMNS)
    .in("event_id", ids);
  for (const a of duties ?? []) {
    await deleteDriveEvent(admin, a as unknown as DutyAssignmentRow).catch(
      () => {},
    );
  }

  const { error } = await admin.from("calendar_events").delete().in("id", ids);
  if (error) throw new Error(error.message);

  // A deleted event's blocks may have been merged with a neighbor's (one
  // multi-stop trip) — re-expand the survivors after the response.
  const withDuties = new Set(
    (duties ?? []).map((d) => (d as unknown as DutyAssignmentRow).event_id),
  );
  const starts = rows
    .filter((r) => withDuties.has(r.id) && r.start_time)
    .map((r) => r.start_time as string);
  if (starts.length) {
    after(() =>
      queueDriveWork(async () => {
        try {
          for (const startTime of starts) {
            await reconcileDriveAround(admin, startTime);
          }
          revalidatePath("/calendar");
        } catch (err) {
          // best-effort: the next sweep finishes the job
          console.error(
            `[drive] neighborhood reconcile failed after event delete (${id}):`,
            err instanceof Error ? err.message : err,
          );
        }
      }),
    );
  }
  revalidatePath("/calendar");
}

/** After an owner change, bring the event's drive logistics in line with the new
 * owner: a kid's event gets its blocks reconciled (renamed/reshaped) after the
 * response; anyone else's event can't carry duties at all, so existing
 * assignments and their blocks are torn down. */
async function settleDutiesForNewOwner(
  admin: ReturnType<typeof createAdminClient>,
  eventId: string,
  newOwnerRole: string | undefined,
): Promise<void> {
  const { data: duties } = await admin
    .from("event_duty_assignments")
    .select(ASSIGNMENT_COLUMNS)
    .eq("event_id", eventId);
  if (!duties?.length) return;

  if (newOwnerRole === "kid") {
    after(() =>
      queueDriveWork(async () => {
        try {
          await reconcileEventDrive(admin, eventId);
          revalidatePath("/calendar");
        } catch (err) {
          // best-effort: the next sweep reshapes the blocks
          console.error(
            `[drive] reconcile failed after owner change (event ${eventId}):`,
            err instanceof Error ? err.message : err,
          );
        }
      }),
    );
    return;
  }

  for (const a of duties) {
    await deleteDriveEvent(admin, a as unknown as DutyAssignmentRow).catch(() => {});
  }
  await admin.from("event_duty_assignments").delete().eq("event_id", eventId);
}

/** An event that changes hands keeps whoever had it: they're marked going, so
 * moving "my" appointment onto a kid's calendar still shows me taking them.
 * The new owner's own going row goes, since the owner is implicit. */
async function keepPreviousOwnerGoing(
  admin: ReturnType<typeof createAdminClient>,
  eventId: string,
  previousOwnerEmail: string | null,
  newOwnerEmail: string,
): Promise<void> {
  if (previousOwnerEmail && previousOwnerEmail !== newOwnerEmail) {
    const { data: member } = await admin
      .from("family_members")
      .select("email")
      .eq("email", previousOwnerEmail)
      .maybeSingle();
    if (member) {
      await admin
        .from("event_attendees")
        .upsert(
          { event_id: eventId, member_email: previousOwnerEmail, going: true },
          { onConflict: "event_id,member_email" },
        );
    }
  }
  await admin
    .from("event_attendees")
    .delete()
    .eq("event_id", eventId)
    .eq("member_email", newOwnerEmail);
}

/** Move an event to a different family member — "oh, this is actually Oscar's
 * event". For a Google event it's re-created on the new owner's primary calendar
 * with the previous organizer and guests invited (so it still shows on their
 * calendars, now as guests), and the original is deleted — which also clears
 * every guest's old copy. The app row is repointed in place so its id (and the
 * going/duty state hanging off it) survives. App-only manual events just change
 * owner. An invite someone outside the family sent can't move. */
export async function changeCalendarEventOwner(
  eventId: string,
  newOwnerEmail: string,
): Promise<{ ok: true; warning?: string } | { error: string }> {
  const admin = createAdminClient();

  const { data: ev } = await admin
    .from("calendar_events")
    .select(
      "id, member_email, source_type, calendar_source_id, external_id, organizer_email, title, location, description, start_time, end_time, all_day",
    )
    .eq("id", eventId)
    .maybeSingle();
  if (!ev) return { error: "Event not found." };
  if (ev.member_email === newOwnerEmail) return { ok: true };

  const { data: famRows } = await admin
    .from("family_members")
    .select("email, name, role");
  const family = new Map((famRows ?? []).map((m) => [m.email as string, m]));
  const newOwner = family.get(newOwnerEmail);
  if (!newOwner) return { error: "Unknown family member." };
  const ownerName = (newOwner.name as string | null) ?? newOwnerEmail;

  // App-only event: ownership is just the row's member.
  if (ev.source_type === "manual") {
    const { error } = await admin
      .from("calendar_events")
      .update({ member_email: newOwnerEmail })
      .eq("id", eventId);
    if (error) return { error: error.message };
    await keepPreviousOwnerGoing(admin, eventId, ev.member_email as string | null, newOwnerEmail);
    await settleDutiesForNewOwner(admin, eventId, newOwner.role as string);
    revalidatePath("/calendar");
    return { ok: true };
  }

  if (
    ev.source_type !== "google" ||
    !ev.external_id?.startsWith("google:") ||
    !ev.calendar_source_id
  ) {
    return { error: "Only Google and app-only events can be reassigned." };
  }

  // Where the event should live: the new owner's primary calendar.
  const dest = await getMemberPrimary(admin, newOwnerEmail);
  if (!dest) {
    return { error: `${ownerName} doesn't have a Google calendar set up yet.` };
  }

  // Where it lives now: the row's source calendar + a credential that can
  // delete from it (delegation for managed members, OAuth otherwise).
  const src = await googleTarget(admin, ev.calendar_source_id);
  if (!src) return { error: "This calendar is no longer connected." };
  const fromCred = src.cred;
  const oldGoogleId = ev.external_id.slice("google:".length);

  // Already on the right calendar (e.g. a shared calendar synced for several
  // members) — just re-attribute the row, no Google churn.
  if (src.googleCalendarId === dest.calendarId) {
    const { error } = await admin
      .from("calendar_events")
      .update({ member_email: newOwnerEmail })
      .eq("id", eventId);
    if (error) return { error: error.message };
    await keepPreviousOwnerGoing(admin, eventId, ev.member_email as string | null, newOwnerEmail);
    await settleDutiesForNewOwner(admin, eventId, newOwner.role as string);
    revalidatePath("/calendar");
    return { ok: true };
  }

  // The new guest list: everyone already invited, plus the previous organizer
  // (when they're family — Jenny stays on the event she created), the previous
  // owner, and anyone toggled "going", minus the new owner (they're the
  // organizer now).
  const current = await getGoogleEvent(fromCred, src.googleCalendarId, oldGoogleId);

  // Someone else's invite stays where it was sent: the copy would be ours
  // with their guests on it, and deleting the original declines theirs.
  const organizer = current?.organizer?.email ?? (ev.organizer_email as string | null);
  const familyEmails = new Set([...family.keys()].map((e) => e.toLowerCase()));
  if (
    isOutsideInvite(
      { source_type: "google", organizer_email: organizer },
      current?.attendees?.length ?? 0,
      familyEmails,
    )
  ) {
    return {
      error: `It's ${nameFromEmail(organizer!)}'s invite, so it can't move to another calendar. Mark ${ownerName} as going instead.`,
    };
  }

  const byEmail = new Map<string, { email: string; responseStatus?: string }>();
  for (const a of current?.attendees ?? []) {
    if (a.email) {
      byEmail.set(a.email.toLowerCase(), {
        email: a.email,
        responseStatus: a.responseStatus,
      });
    }
  }
  const oldOrganizer = (ev.organizer_email as string | null) ?? src.memberEmail;
  if (oldOrganizer && family.has(oldOrganizer)) {
    byEmail.set(oldOrganizer, { email: oldOrganizer, responseStatus: "accepted" });
  }
  // And whoever's calendar it was on, when someone else organized it: moving
  // an event off your calendar assumes you're still going.
  const previousOwner = (ev.member_email as string | null)?.toLowerCase();
  if (previousOwner && family.has(previousOwner) && !byEmail.has(previousOwner)) {
    byEmail.set(previousOwner, { email: previousOwner, responseStatus: "accepted" });
  }
  const { data: goingRows } = await admin
    .from("event_attendees")
    .select("member_email")
    .eq("event_id", eventId)
    .eq("going", true);
  for (const r of goingRows ?? []) {
    const email = (r.member_email as string).toLowerCase();
    if (!byEmail.has(email)) byEmail.set(email, { email, responseStatus: "accepted" });
  }
  byEmail.delete(newOwnerEmail.toLowerCase());
  byEmail.delete(dest.calendarId.toLowerCase());

  // Create on the new calendar first — if this fails, nothing has changed.
  // Invites land on guests' calendars without email noise (sendUpdates none).
  const created = await insertGoogleEvent(
    dest.cred,
    dest.calendarId,
    {
      ...eventToGoogleBody({
        title: ev.title as string,
        location: ev.location as string | null,
        description: ev.description as string | null,
        startTime: ev.start_time as string,
        endTime: ev.end_time as string | null,
        allDay: ev.all_day as boolean,
      }),
      attendees: [...byEmail.values()],
      reminders: DEFAULT_REMINDERS,
    },
    { sendUpdates: "none" },
  );

  // Repoint the row at the new Google event, keeping its id so event_attendees
  // and duty assignments survive. The new owner's primary calendar is normally a
  // synced source — attach to it so the next sync upserts in place.
  const { data: destSrc } = await admin
    .from("calendar_sources")
    .select("id")
    .eq("source_type", "google")
    .eq("google_calendar_id", dest.calendarId)
    .eq("member_email", newOwnerEmail)
    .limit(1)
    .maybeSingle();
  const { error: updateError } = await admin
    .from("calendar_events")
    .update({
      member_email: newOwnerEmail,
      calendar_source_id: destSrc?.id ?? null,
      external_id: `google:${created.id}`,
      organizer_email:
        created.organizer?.email?.toLowerCase() ?? newOwnerEmail.toLowerCase(),
    })
    .eq("id", eventId);
  if (updateError) {
    // Roll the orphan back so sync doesn't ingest a duplicate.
    await deleteGoogleEvent(dest.cred, dest.calendarId, created.id, {
      sendUpdates: "none",
    }).catch(() => {});
    return { error: updateError.message };
  }

  // Other members' synced copies of the OLD event collapse into this row's
  // logical event today; the delete below cancels them on Google, so drop the
  // rows now rather than leaving cancelled ghosts until the next sync.
  await admin
    .from("calendar_events")
    .delete()
    .eq("external_id", `google:${oldGoogleId}`)
    .neq("id", eventId);

  // Record the invited family members as going so the avatars are right
  // immediately (sync would converge anyway via their guest copies).
  const invitedFamily = [...byEmail.keys()].filter((e) => family.has(e));
  if (invitedFamily.length) {
    await admin.from("event_attendees").upsert(
      invitedFamily.map((email) => ({
        event_id: eventId,
        member_email: email,
        going: true,
      })),
      { onConflict: "event_id,member_email" },
    );
  }
  await admin
    .from("event_attendees")
    .delete()
    .eq("event_id", eventId)
    .eq("member_email", newOwnerEmail);

  await settleDutiesForNewOwner(admin, eventId, newOwner.role as string);

  // Delete the original last — it's the most forgiving step (already-gone is
  // success), and everything above already points at the new event.
  let warning: string | undefined;
  try {
    await deleteGoogleEvent(fromCred, src.googleCalendarId, oldGoogleId, {
      sendUpdates: "none",
    });
  } catch {
    const fromName = src.memberEmail
      ? family.get(src.memberEmail)?.name ?? src.memberEmail
      : "the original";
    warning = `Moved to ${ownerName}'s calendar, but the original couldn't be removed from ${fromName}'s calendar — delete it there manually.`;
  }

  revalidatePath("/calendar");
  return warning ? { ok: true, warning } : { ok: true };
}

/** Swap an event Google made itself (from a Gmail confirmation, mostly) for an
 * ordinary one. Google won't let anyone edit those or add guests, but it does
 * let them be deleted: so an exact copy is made on the same calendar, with the
 * family members marked going as its guests, and the original is deleted. The
 * app row is repointed in place, keeping its id and everything hanging off it
 * (going, duties).
 *
 * The copy is made first and only kept once the original is really gone, so a
 * refusal leaves things as they were rather than doubled. */
export async function convertGoogleMadeEvent(
  eventId: string,
): Promise<{ ok: true } | { error: string }> {
  const admin = createAdminClient();

  const { data: ev } = await admin
    .from("calendar_events")
    .select("id, member_email, source_type, calendar_source_id, external_id")
    .eq("id", eventId)
    .maybeSingle();
  if (!ev) return { error: "Event not found." };
  if (
    ev.source_type !== "google" ||
    !ev.external_id?.startsWith("google:") ||
    !ev.calendar_source_id
  ) {
    return { error: "This event isn't on a Google calendar." };
  }
  const target = await googleTarget(admin, ev.calendar_source_id);
  if (!target) return { error: "This calendar is no longer connected." };
  const { cred, googleCalendarId } = target;
  const oldGoogleId = ev.external_id.slice("google:".length);

  const original = await getGoogleEvent(cred, googleCalendarId, oldGoogleId);
  if (!original || original.status === "cancelled") {
    return { error: "This event is no longer on Google Calendar." };
  }
  if (!original.eventType || original.eventType === "default") {
    return { ok: true }; // already an ordinary event
  }

  // The copy's guests: family marked going, minus the owner (the organizer).
  const { data: goingRows } = await admin
    .from("event_attendees")
    .select("member_email")
    .eq("event_id", eventId)
    .eq("going", true);
  const owner = (ev.member_email as string | null)?.toLowerCase();
  const guests = (goingRows ?? [])
    .map((r) => (r.member_email as string).toLowerCase())
    .filter((email) => email !== owner && email !== googleCalendarId.toLowerCase());

  const copy = await insertGoogleEvent(
    cred,
    googleCalendarId,
    {
      summary: original.summary,
      description: original.description,
      location: original.location,
      start: original.start,
      end: original.end,
      attendees: guests.map((email) => ({ email, responseStatus: "accepted" })),
      reminders: DEFAULT_REMINDERS,
    },
    { sendUpdates: "none" },
  );

  // Delete the original, and look again: deleteGoogleEvent forgives several
  // answers, and a copy beside a surviving original is worse than no change.
  await deleteGoogleEvent(cred, googleCalendarId, oldGoogleId, {
    sendUpdates: "none",
  }).catch(() => {});
  const survivor = await getGoogleEvent(cred, googleCalendarId, oldGoogleId);
  if (survivor && survivor.status !== "cancelled") {
    await deleteGoogleEvent(cred, googleCalendarId, copy.id, {
      sendUpdates: "none",
    }).catch(() => {});
    return { error: "Google wouldn't let this event be replaced." };
  }

  const { error } = await admin
    .from("calendar_events")
    .update({
      external_id: `google:${copy.id}`,
      organizer_email: copy.organizer?.email?.toLowerCase() ?? owner ?? null,
    })
    .eq("id", eventId);
  if (error) return { error: error.message };

  revalidatePath("/calendar");
  return { ok: true };
}

/** Whether `memberEmail` is a guest on an invite someone outside the family
 * sent (event `eventId` is any row of it). Its guest list is the organizer's,
 * so the family can't change it: going or not is the member's own answer. */
async function isOutsideInviteGuest(
  admin: ReturnType<typeof createAdminClient>,
  eventId: string,
  memberEmail: string,
): Promise<boolean> {
  const { data: ev } = await admin
    .from("calendar_events")
    .select("organizer_email, google_event_id, external_id")
    .eq("id", eventId)
    .maybeSingle();
  const organizer = (ev?.organizer_email as string | null)?.toLowerCase();
  const gid =
    (ev?.google_event_id as string | null) ??
    ((ev?.external_id as string | null)?.startsWith("google:")
      ? (ev?.external_id as string).slice("google:".length)
      : null);
  if (!organizer || !gid) return false;
  if (organizer.endsWith("resource.calendar.google.com") || organizer.endsWith("group.calendar.google.com")) {
    return false;
  }
  const { data: family } = await admin
    .from("family_members")
    .select("email")
    .eq("email", organizer)
    .maybeSingle();
  if (family) return false;

  const me = memberEmail.toLowerCase();
  const { data: rows } = await admin
    .from("calendar_events")
    .select("member_email, google_attendees")
    .or(`google_event_id.eq.${gid},external_id.eq.google:${gid}`);
  return (rows ?? []).some(
    (r) =>
      (r.member_email as string | null)?.toLowerCase() === me ||
      ((r.google_attendees ?? []) as GoogleAttendee[]).some((a) => a.email.toLowerCase() === me),
  );
}

/** Toggle whether a family member is "going" to an event. Stored in
 * event_attendees (the durable source of truth, survives re-sync) and reconciled
 * to the event's real Google guest list when it's a materialized event. Binary —
 * distinct from TeamSnap's player RSVP. On an invite someone outside the family
 * sent, where the member is a guest, it's their answer to the invite instead
 * (accepted or declined, on their own calendar): the organizer's guest list
 * can't be changed, and their copy of it would keep them going. */
export async function setGoing(
  eventId: string,
  memberEmail: string,
  going: boolean,
): Promise<{ ok: true; warning?: string; convertible?: true } | { error: string }> {
  const admin = createAdminClient();

  const answersInvite = importerEnabled() && (await isOutsideInviteGuest(admin, eventId, memberEmail));
  let warning: string | undefined;
  if (answersInvite) {
    const answered = await answerInvite(eventId, memberEmail, going ? "accepted" : "declined");
    if ("error" in answered) return answered;
    warning = answered.warning;
  }

  const { error } = await admin
    .from("event_attendees")
    .upsert(
      { event_id: eventId, member_email: memberEmail, going },
      { onConflict: "event_id,member_email" },
    );
  // 23503: the event row is gone (deleted, or replaced elsewhere since the
  // caller last read the calendar).
  if (error?.code === "23503") {
    return { error: "That event isn't on the calendar any more. Refresh to see it as it is now." };
  }
  if (error) return { error: error.message };

  // Google made this event itself and won't take guests: the caller can offer
  // to swap it for an ordinary copy (convertGoogleMadeEvent).
  let convertible = false;
  if (importerEnabled() && !answersInvite) {
    try {
      await syncEventGuests(admin, eventId);
    } catch (e) {
      // Google forbids guests on events it auto-created from Gmail (and some
      // other special types). Save the in-app state but tell the user why no
      // invite went out.
      if (isGoogleMadeRefusal(e)) {
        convertible = true;
        warning =
          "Saved here, but Google won't add guests to this event (it was created from Gmail).";
      }
      // Other failures are best-effort: state is saved and re-asserted on sync.
    }
  }

  // Going reshapes any drive block this member holds on the event (round trip
  // ↔ one-way leg) — reconcile after the response, same as duty taps. Gated on
  // an actual assignment so plain attendance toggles stay free.
  const { data: heldDuty } = await admin
    .from("event_duty_assignments")
    .select("id")
    .eq("event_id", eventId)
    .eq("assignee_email", memberEmail)
    .limit(1)
    .maybeSingle();
  if (heldDuty) {
    after(() =>
      queueDriveWork(async () => {
        try {
          await reconcileEventDrive(admin, eventId);
          revalidatePath("/calendar");
        } catch (err) {
          // best-effort: the next sweep reshapes the block
          console.error(
            `[drive] reconcile failed after going change (event ${eventId}):`,
            err instanceof Error ? err.message : err,
          );
        }
      }),
    );
  }

  revalidatePath("/calendar");
  if (convertible) return { ok: true, warning, convertible: true };
  return warning ? { ok: true, warning } : { ok: true };
}

/** Mark whether a kid is going to their own event. Not going takes it off every
 * calendar: the Google event is cancelled (dropping the copies of anyone going
 * along) and drop-off/pick-up blocks are torn down. Going restores all of it —
 * duty assignments and going-along rows are never touched, so nothing needs
 * reassigning. Local only: nothing is pushed to TeamSnap (that's setEventRsvp,
 * which calls this after a successful write). */
export async function setOwnerGoing(
  eventId: string,
  going: boolean,
): Promise<{ ok: true; warning?: string } | { error: string }> {
  const admin = createAdminClient();

  const { data: ev } = await admin
    .from("calendar_events")
    .select("id, member_email, source_type, drive_source_event_id, owner_not_going")
    .eq("id", eventId)
    .maybeSingle();
  if (!ev) return { error: "Event not found." };
  if (ev.drive_source_event_id) {
    return { error: "This is a drive block, not an event." };
  }
  const { data: owner } = await admin
    .from("family_members")
    .select("role")
    .eq("email", ev.member_email ?? "")
    .maybeSingle();
  if (owner?.role !== "kid") {
    return { error: "Going / not going only applies to kids' events." };
  }
  if (ev.owner_not_going === !going) return { ok: true };

  const { error } = await admin
    .from("calendar_events")
    .update({ owner_not_going: !going })
    .eq("id", eventId);
  if (error) return { error: error.message };

  let warning: string | undefined;
  if (importerEnabled()) {
    try {
      await syncOwnerGoing(admin, eventId);
    } catch {
      // Imported events are re-asserted by the next full sync; a native Google
      // event isn't, so say so.
      if (ev.source_type === "google") {
        warning = "Saved here, but Google Calendar couldn't be updated.";
      }
    }
  }

  const { data: heldDuty } = await admin
    .from("event_duty_assignments")
    .select("id")
    .eq("event_id", eventId)
    .not("assignee_email", "is", null)
    .limit(1)
    .maybeSingle();
  if (heldDuty) {
    after(() =>
      queueDriveWork(async () => {
        try {
          await reconcileEventDrive(admin, eventId);
          revalidatePath("/calendar");
        } catch (err) {
          // best-effort: the next sweep tears down / rebuilds the block
          console.error(
            `[drive] reconcile failed after owner going change (event ${eventId}):`,
            err instanceof Error ? err.message : err,
          );
        }
      }),
    );
  }

  revalidatePath("/calendar");
  return warning ? { ok: true, warning } : { ok: true };
}

/** A duty's saved state: assigned to a parent, explicitly not needed (N/A),
 * done by a caregiver (nanny/babysitter — see caregivers.ts), or unset (null —
 * no row). At most one of assignee/isNa/caregiver carries the state. */
export type DutyState = {
  assignee: string | null;
  isNa: boolean;
  caregiver?: string | null;
} | null;

/** Set (or clear) who's doing drop-off / pick-up for a kid's event. Only the
 * DB write (the source of truth) happens before the response — every Google
 * call (drive-block create/move/delete) runs via after(), so callers never
 * block on the Calendar API. The cron sweep is the safety net if the deferred
 * work dies. */
export async function setDuty(
  eventId: string,
  duty: Duty,
  state: DutyState,
): Promise<{ ok: true } | { error: string }> {
  const admin = createAdminClient();
  const checked = await checkDuty(admin, eventId, state);
  if ("error" in checked) return checked;
  const { ev, caregiver } = checked;

  const { data: existing } = await admin
    .from("event_duty_assignments")
    .select(ASSIGNMENT_COLUMNS)
    .eq("event_id", eventId)
    .eq("duty", duty)
    .maybeSingle();

  // Unset, on a day of a series with a weekly choice: the day goes back to
  // following it. In the fill window that's a from_default row (its block
  // stays put); further out it's no row, which the apps read as the weekly
  // choice.
  // A school day goes back to the school's plan the same way.
  const weekly =
    state === null
      ? ev.school_id
        ? ((await schoolPlanForEvent(admin, ev, duty)) ?? undefined)
        : await weeklyDutyForEvent(admin, ev, duty)
      : undefined;
  if (weekly && inFillWindow(ev.start_time)) {
    const { error } = await admin.from("event_duty_assignments").upsert(
      {
        event_id: eventId,
        duty,
        assignee_email: weekly.assignee,
        is_na: weekly.isNa,
        caregiver: weekly.caregiver,
        from_default: true,
      },
      { onConflict: "event_id,duty" },
    );
    if (error) return { error: error.message };
    reconcileAfter([eventId], "back to the weekly choice");
    revalidatePath("/calendar");
    return { ok: true };
  }

  // Unset: delete the row now; the Google teardown runs after the response,
  // working from the captured ledger (the deleted row's pointers live on in
  // `row`). The follow-up reconcile expands a sibling that had been folded
  // into a combined block back to its own round trip.
  if (state === null) {
    if (existing) {
      const row = existing as unknown as DutyAssignmentRow;
      await admin.from("event_duty_assignments").delete().eq("id", row.id);
      teardownAfter([row], [eventId], "duty clear");
    }
    revalidatePath("/calendar");
    return { ok: true };
  }

  const { data: row, error } = await admin
    .from("event_duty_assignments")
    .upsert(
      {
        event_id: eventId,
        duty,
        assignee_email: state.assignee,
        is_na: state.assignee || caregiver ? false : state.isNa,
        caregiver,
        // Set by hand: the weekly choice no longer rewrites this day.
        from_default: false,
      },
      { onConflict: "event_id,duty" },
    )
    .select("id")
    .single();
  if (error || !row) return { error: error?.message ?? "Couldn't save." };

  // Event-level reconcile (both duties together, so giving one parent the
  // second duty can collapse two round trips into one combined block) runs
  // after the response — the caller shouldn't wait on the Calendar API.
  reconcileAfter([eventId], "duty change");

  revalidatePath("/calendar");
  return { ok: true };
}

/** Make (or, with null, stop) a weekly choice: the day's duty on every day of
 * its series that falls on the same weekday. The day it's made from follows
 * it from now on; days set by hand keep their own choice. */
export async function setWeeklyDuty(
  eventId: string,
  duty: Duty,
  state: DutyState,
): Promise<{ ok: true } | { error: string }> {
  const admin = createAdminClient();
  const checked = await checkDuty(admin, eventId, state);
  if ("error" in checked) return checked;
  const { ev, caregiver } = checked;
  const seriesId = ev.google_recurring_event_id;
  if (!seriesId || !ev.member_email) {
    return { error: "Only a repeating event can have a weekly drive." };
  }
  const weekday = familyWeekday(ev.start_time, FAMILY_TZ);
  const dayIds = new Set(
    await seriesDayIds(admin, seriesId, ev.member_email, weekday),
  );
  dayIds.add(eventId);

  // The rows the weekly choice filled in (and so rewrites) on this weekday.
  const { data: followers } = await admin
    .from("event_duty_assignments")
    .select(ASSIGNMENT_COLUMNS)
    .eq("duty", duty)
    .eq("from_default", true);
  const following = ((followers ?? []) as unknown as DutyAssignmentRow[]).filter(
    (r) => dayIds.has(r.event_id),
  );

  if (state === null) {
    const { error } = await admin
      .from("calendar_duty_defaults")
      .delete()
      .match({ series_id: seriesId, weekday, duty });
    if (error) return { error: error.message };
    if (following.length) {
      await admin
        .from("event_duty_assignments")
        .delete()
        .in(
          "id",
          following.map((r) => r.id),
        );
      teardownAfter(following, following.map((r) => r.event_id), "weekly clear");
    }
    revalidatePath("/calendar");
    return { ok: true };
  }

  const choice = {
    assignee_email: state.assignee,
    is_na: state.assignee || caregiver ? false : state.isNa,
    caregiver,
  };
  const { error } = await admin
    .from("calendar_duty_defaults")
    .upsert(
      { series_id: seriesId, member_email: ev.member_email, weekday, duty, ...choice },
      { onConflict: "series_id,weekday,duty" },
    );
  if (error) return { error: error.message };

  // The day it was made from follows it; so does every day it filled before.
  const { error: dayError } = await admin
    .from("event_duty_assignments")
    .upsert(
      { event_id: eventId, duty, ...choice, from_default: true },
      { onConflict: "event_id,duty" },
    );
  if (dayError) return { error: dayError.message };
  const others = following.filter((r) => r.event_id !== eventId);
  if (others.length) {
    await admin
      .from("event_duty_assignments")
      .update(choice)
      .in(
        "id",
        others.map((r) => r.id),
      );
  }
  const filled = await fillDutyDefaults(admin, { seriesId }).catch((err) => {
    console.error(
      `[drive] weekly fill failed (series ${seriesId}):`,
      err instanceof Error ? err.message : err,
    );
    return [] as string[];
  });

  reconcileAfter(
    [eventId, ...others.map((r) => r.event_id), ...filled],
    "weekly change",
  );
  revalidatePath("/calendar");
  return { ok: true };
}

type CheckedDutyEvent = {
  id: string;
  member_email: string | null;
  all_day: boolean;
  start_time: string;
  google_recurring_event_id: string | null;
  school_id: string | null;
  school_day: string | null;
};

/** Whether a drop-off or pick-up can be set on this event, to this state. */
async function checkDuty(
  admin: ReturnType<typeof createAdminClient>,
  eventId: string,
  state: DutyState,
): Promise<{ ev: CheckedDutyEvent; caregiver: string | null } | { error: string }> {
  const { data: ev } = await admin
    .from("calendar_events")
    .select(
      "id, member_email, all_day, start_time, google_recurring_event_id, drive_source_event_id, location, school_id, school_day",
    )
    .eq("id", eventId)
    .maybeSingle();
  if (!ev) return { error: "Event not found." };
  if (ev.all_day || ev.drive_source_event_id) {
    return { error: "Drop-off/pick-up only applies to timed events." };
  }
  const { data: logistics } = await admin
    .from("calendar_logistics_settings")
    .select("home_address")
    .eq("id", 1)
    .maybeSingle();
  if (isHomeLocation(ev.location as string | null, logistics?.home_address)) {
    return { error: "This event is at home — no drive needed." };
  }
  const { data: owner } = await admin
    .from("family_members")
    .select("role")
    .eq("email", ev.member_email ?? "")
    .maybeSingle();
  if (owner?.role !== "kid") {
    return { error: "Drop-off/pick-up only applies to kids' events." };
  }
  if (state?.assignee) {
    const { data: assignee } = await admin
      .from("family_members")
      .select("role")
      .eq("email", state.assignee)
      .maybeSingle();
    if (!assignee || assignee.role === "kid") {
      return { error: "Only a parent can be assigned." };
    }
  }
  // A caregiver is a free-text label, but must be one we know about.
  const caregiver =
    !state?.assignee && state?.caregiver
      ? normalizeCaregiver(state.caregiver)
      : null;
  if (state?.caregiver && !state.assignee && !caregiver) {
    return { error: "Unknown caregiver." };
  }

  return { ev: ev as unknown as CheckedDutyEvent, caregiver };
}

/** After the response: reconcile these events' drive blocks (each with its
 * neighborhood, so merged and combined blocks follow). Best-effort; the next
 * sweep finishes anything that dies. */
function reconcileAfter(eventIds: string[], why: string): void {
  const ids = [...new Set(eventIds)];
  if (ids.length === 0) return;
  const admin = createAdminClient();
  after(() =>
    queueDriveWork(async () => {
      try {
        for (const id of ids) await reconcileEventDrive(admin, id);
        revalidatePath("/calendar");
      } catch (err) {
        console.error(
          `[drive] reconcile failed after ${why} (events ${ids.join(", ")}):`,
          err instanceof Error ? err.message : err,
        );
      }
    }),
  );
}

/** After the response: take deleted rows' drive blocks off Google, then
 * reconcile what's around them (a sibling folded into a combined block
 * expands back to its own round trip). */
function teardownAfter(
  rows: DutyAssignmentRow[],
  eventIds: string[],
  why: string,
): void {
  const admin = createAdminClient();
  after(() =>
    queueDriveWork(async () => {
      try {
        for (const row of rows) await deleteDriveEvent(admin, row);
        for (const id of new Set(eventIds)) await reconcileEventDrive(admin, id);
        revalidatePath("/calendar");
      } catch (err) {
        // best-effort: the next sweep finishes the job
        console.error(
          `[drive] teardown failed after ${why} (events ${eventIds.join(", ")}):`,
          err instanceof Error ? err.message : err,
        );
      }
    }),
  );
}
