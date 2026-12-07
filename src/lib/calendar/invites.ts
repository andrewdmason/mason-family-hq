// Answering a Google invite: a family member's yes, maybe or no to an event
// someone else organized, written to their own copy of it on Google (which
// tells the organizer), then to every row of it here so the apps show the
// answer before the next sync reads it back. A repeating invite can be
// answered for the whole series at once, as Google Calendar's "All events".

import { revalidatePath } from "next/cache";
import { createAdminClient } from "@/lib/supabase/admin";
import {
  getGoogleEvent,
  listGoogleEventInstances,
  patchGoogleEvent,
  type GoogleEvent,
} from "@/lib/calendar/google";
import { getMemberPrimary, type ImportDest } from "@/lib/calendar/materialize";
import type { GoogleAttendee } from "@/lib/calendar/types";

export type InviteAnswer = "accepted" | "tentative" | "declined";

export function isInviteAnswer(value: unknown): value is InviteAnswer {
  return value === "accepted" || value === "tentative" || value === "declined";
}

function googleId(row: { google_event_id: string | null; external_id: string | null }): string | null {
  if (row.google_event_id) return row.google_event_id;
  if (row.external_id?.startsWith("google:")) return row.external_id.slice("google:".length);
  return null;
}

/** Google's guest list with `me`'s answer changed, or null if they aren't on it. */
function withAnswer(event: GoogleEvent, me: string, answer: InviteAnswer): GoogleEvent["attendees"] | null {
  const guests = event.attendees ?? [];
  const mine = guests.findIndex((a) => a.self === true || a.email?.toLowerCase() === me);
  if (mine < 0) return null;
  return guests.map((a, i) => (i === mine ? { ...a, responseStatus: answer } : a));
}

/** `me`'s answer on a Google event, if they're a guest on it. */
function answerOf(event: GoogleEvent, me: string): string | undefined {
  return event.attendees?.find((a) => a.self === true || a.email?.toLowerCase() === me)?.responseStatus;
}

/** How far ahead a series' one-off occurrences are looked for. */
const SERIES_AHEAD_DAYS = 730;

/**
 * `memberEmail` answers the invite that event `eventId` (any row of it) is.
 * `scope: "series"` answers every occurrence of a repeating one: the series
 * itself, then each occurrence the organizer changed on its own (Google keeps
 * those apart) that's still waiting. One that's been answered already keeps
 * its answer. An event that doesn't repeat, or a single occurrence you were
 * invited to on its own, is answered alone.
 */
export async function answerInvite(
  eventId: string,
  memberEmail: string,
  answer: InviteAnswer,
  scope: "this" | "series" = "this",
): Promise<{ ok: true; warning?: string } | { error: string }> {
  const admin = createAdminClient();
  const me = memberEmail.toLowerCase();

  const { data: row } = await admin
    .from("calendar_events")
    .select("id, title, google_event_id, external_id, google_attendees, organizer_email, google_recurring_event_id")
    .eq("id", eventId)
    .maybeSingle();
  if (!row) return { error: "Event not found." };
  const gid = googleId(row);
  if (!gid) return { error: "This isn't a Google invite." };
  if (row.organizer_email?.toLowerCase() === me) {
    return { error: "It's your own event, so there's no invite to answer." };
  }

  const dest = await getMemberPrimary(admin, me);
  if (!dest) return { error: "Your Google calendar isn't set up here." };

  // The whole series, when it's asked for and you're invited to the series
  // (not just one occurrence of it).
  const seriesId = scope === "series" ? (row.google_recurring_event_id as string | null) : null;
  if (seriesId) {
    const master = await getGoogleEvent(dest.cred, dest.calendarId, seriesId);
    const attendees = master && master.status !== "cancelled" ? withAnswer(master, me, answer) : null;
    if (attendees) return answerSeries(admin, dest, seriesId, me, answer, attendees);
  }

  // Google takes the guest list whole: read it from your copy, change only
  // your own answer, and send it back.
  const event = await getGoogleEvent(dest.cred, dest.calendarId, gid);
  if (!event || event.status === "cancelled") {
    // Deleted or cancelled in Google, and our copy missed it: take it off the
    // calendar here, as the sync does for an event no longer there.
    await admin
      .from("calendar_events")
      .update({ is_canceled: true })
      .or(`google_event_id.eq.${gid},external_id.eq.google:${gid}`)
      .eq("owner_not_going", false);
    revalidatePath("/calendar");
    return {
      ok: true,
      warning: `“${row.title}” had been cancelled in Google, so it's off the calendar now.`,
    };
  }
  const attendees = withAnswer(event, me, answer);
  if (!attendees) return { error: "You aren't a guest on this event." };
  await patchGoogleEvent(dest.cred, dest.calendarId, gid, { attendees }, { sendUpdates: "all" });

  // Every row of it here: yours, and the organizer's copy if it's family.
  const { data: rows } = await admin
    .from("calendar_events")
    .select("id, google_attendees")
    .or(`google_event_id.eq.${gid},external_id.eq.google:${gid}`);
  for (const r of rows ?? []) {
    const list = (r.google_attendees ?? []) as GoogleAttendee[];
    if (!list.some((a) => a.email.toLowerCase() === me)) continue;
    const next = list.map((a) => (a.email.toLowerCase() === me ? { ...a, responseStatus: answer } : a));
    await admin.from("calendar_events").update({ google_attendees: next }).eq("id", r.id);
  }

  // A no takes you off the family's "going" for it, as the sync would.
  if (answer === "declined") {
    const ids = (rows ?? []).map((r) => r.id as string);
    if (ids.length) {
      await admin
        .from("event_attendees")
        .update({ going: false })
        .in("event_id", ids)
        .eq("member_email", me);
    }
  }

  revalidatePath("/calendar");
  return { ok: true };
}

type Admin = ReturnType<typeof createAdminClient>;

/**
 * Answer series `seriesId` on Google: the series (which tells the organizer
 * once), then the occurrences ahead that were changed on their own and still
 * wait (quietly: the organizer sees the answers without an email each). Then
 * every row of it here that was waiting.
 */
async function answerSeries(
  admin: Admin,
  dest: ImportDest,
  seriesId: string,
  me: string,
  answer: InviteAnswer,
  attendees: NonNullable<GoogleEvent["attendees"]>,
): Promise<{ ok: true; warning?: string }> {
  await patchGoogleEvent(dest.cred, dest.calendarId, seriesId, { attendees }, { sendUpdates: "all" });

  let missed = 0;
  const now = new Date();
  const ahead = new Date(now.getTime() + SERIES_AHEAD_DAYS * 86_400_000);
  try {
    const instances = await listGoogleEventInstances(dest.cred, dest.calendarId, seriesId, {
      timeMin: now.toISOString(),
      timeMax: ahead.toISOString(),
    });
    for (const instance of instances) {
      if (instance.status === "cancelled" || answerOf(instance, me) !== "needsAction") continue;
      const list = withAnswer(instance, me, answer);
      if (!list) continue;
      try {
        await patchGoogleEvent(dest.cred, dest.calendarId, instance.id, { attendees: list }, { sendUpdates: "none" });
      } catch {
        missed++;
      }
    }
  } catch {
    missed++;
  }

  // Every row of the series here that was waiting on you; one you'd already
  // answered keeps its answer, as it does on Google.
  const { data: rows } = await admin
    .from("calendar_events")
    .select("id, google_attendees")
    .eq("google_recurring_event_id", seriesId);
  const changed: string[] = [];
  for (const r of rows ?? []) {
    const list = (r.google_attendees ?? []) as GoogleAttendee[];
    const mine = list.find((a) => a.email.toLowerCase() === me);
    if (!mine || mine.responseStatus !== "needsAction") continue;
    const next = list.map((a) => (a.email.toLowerCase() === me ? { ...a, responseStatus: answer } : a));
    await admin.from("calendar_events").update({ google_attendees: next }).eq("id", r.id);
    changed.push(r.id as string);
  }

  // A no takes you off the family's "going" for each of them, as the sync would.
  if (answer === "declined" && changed.length) {
    await admin.from("event_attendees").update({ going: false }).in("event_id", changed).eq("member_email", me);
  }

  revalidatePath("/calendar");
  return missed
    ? { ok: true, warning: "Answered for the series, but Google didn't take it for every occurrence yet." }
    : { ok: true };
}
