// Answering a Google invite: a family member's yes, maybe or no to an event
// someone else organized, written to their own copy of it on Google (which
// tells the organizer), then to every row of it here so the apps show the
// answer before the next sync reads it back.

import { revalidatePath } from "next/cache";
import { createAdminClient } from "@/lib/supabase/admin";
import { getGoogleEvent, patchGoogleEvent } from "@/lib/calendar/google";
import { getMemberPrimary } from "@/lib/calendar/materialize";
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

/** `memberEmail` answers the invite that event `eventId` (any row of it) is. */
export async function answerInvite(
  eventId: string,
  memberEmail: string,
  answer: InviteAnswer,
): Promise<{ ok: true; warning?: string } | { error: string }> {
  const admin = createAdminClient();
  const me = memberEmail.toLowerCase();

  const { data: row } = await admin
    .from("calendar_events")
    .select("id, title, google_event_id, external_id, google_attendees, organizer_email")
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
  const guests = event.attendees ?? [];
  const mine = guests.findIndex(
    (a) => a.self === true || a.email?.toLowerCase() === me,
  );
  if (mine < 0) return { error: "You aren't a guest on this event." };
  const attendees = guests.map((a, i) => (i === mine ? { ...a, responseStatus: answer } : a));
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
