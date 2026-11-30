// Inviting people from outside the family to an event, and taking them off:
// a grandparent to Sunday dinner, a coach to a game, another parent to the
// carpool. They're added to the event's real guest list on Google, on the
// calendar of whoever's event it is, and Google emails them the invite (or
// the cancellation) from that calendar. On an invite someone else sent, a
// family member who's a guest can add people from their own copy when the
// organizer allows it, as in Google Calendar, but not take anyone off. Their
// answers come back with the next sync; every row of the event here is
// updated at once so the apps show the change before then.
//
// Family members aren't invited this way: "Who's going" does that, quietly
// (src/lib/calendar/materialize.ts reconcileEventGuests), and keeps the
// people invited here when it writes the guest list.

import { revalidatePath } from "next/cache";
import { createAdminClient } from "@/lib/supabase/admin";
import { getGoogleEvent, patchGoogleEvent } from "@/lib/calendar/google";
import {
  googleTargetFor,
  materializeEventById,
  TARGET_COLUMNS,
} from "@/lib/calendar/materialize";
import {
  canInviteTo,
  familyOrganized,
  isCalendarAddress,
  isEmail,
  mergeGuests,
  nameFromEmail,
  type GuestEntry,
  type GuestToAdd,
} from "@/lib/calendar/guest-list";
import type { GoogleAttendee } from "@/lib/calendar/types";

export type { GuestToAdd } from "@/lib/calendar/guest-list";

type Row = {
  id: string;
  title: string;
  member_email: string | null;
  source_type: string;
  external_id: string | null;
  calendar_source_id: string | null;
  google_event_id: string | null;
  google_calendar_id: string | null;
  organizer_email: string | null;
  owner_not_going: boolean;
  google_recurring_event_id: string | null;
  drive_source_event_id: string | null;
  guests_can_invite: boolean | null;
};

const COLUMNS = `${TARGET_COLUMNS}, title, google_recurring_event_id, drive_source_event_id, guests_can_invite`;

/**
 * Invite `add` to event `eventId` and take `remove` off it. `scope: "series"`
 * does it to every occurrence of a repeating event, "this" to the one.
 */
export async function setOutsideGuests(
  eventId: string,
  add: GuestToAdd[],
  remove: string[],
  scope: "this" | "series",
): Promise<{ ok: true; warning?: string } | { error: string }> {
  const admin = createAdminClient();
  if (!add.length && !remove.length) return { ok: true };

  const bad = add.find((g) => !isEmail(g.email) || isCalendarAddress(g.email));
  if (bad) return { error: `“${bad.email}” isn't an email address.` };

  const { data: family } = await admin.from("family_members").select("email, name");
  const familyEmails = new Set((family ?? []).map((m) => (m.email as string).toLowerCase()));
  const relative = add.find((g) => familyEmails.has(g.email.trim().toLowerCase()));
  if (relative) {
    const name = family?.find((m) => (m.email as string).toLowerCase() === relative.email.trim().toLowerCase())
      ?.name as string | undefined;
    return { error: `${name ?? relative.email} is family: add them under Who's going.` };
  }
  if (remove.some((e) => familyEmails.has(e.toLowerCase()))) {
    return { error: "Family come off an event under Who's going." };
  }

  let { data: row } = await admin.from("calendar_events").select(COLUMNS).eq("id", eventId).maybeSingle<Row>();
  if (!row) return { error: "Event not found." };
  if (row.drive_source_event_id) return { error: "Nobody is invited to a drive." };
  if (row.source_type === "manual") {
    return { error: "It's only in Family HQ, not on a Google calendar, so nobody can be invited to it." };
  }
  // Someone else's invite: a guest can add people when the organizer lets
  // them (as Google Calendar's "Add Invitees"), but only the organizer can
  // take anyone off.
  const ours = familyOrganized(row, familyEmails);
  const organizer = row.organizer_email ? nameFromEmail(row.organizer_email) : "Whoever organized it";
  if (!ours && remove.length) {
    return { error: `Only ${organizer} can take people off “${row.title}”.` };
  }
  if (!canInviteTo(row, familyEmails)) {
    return { error: `${organizer} doesn't let guests invite people to “${row.title}”.` };
  }
  if (row.owner_not_going) {
    return { error: `“${row.title}” is off Google Calendar while its owner isn't going, so nobody can be invited to it.` };
  }

  // A TeamSnap or school event the app hasn't put on Google yet: put it there.
  if ((row.source_type === "teamsnap" || row.source_type === "ics") && !row.google_event_id) {
    await materializeEventById(admin, eventId);
    ({ data: row } = await admin.from("calendar_events").select(COLUMNS).eq("id", eventId).maybeSingle<Row>());
    if (!row) return { error: "Event not found." };
  }
  const target = await googleTargetFor(admin, row);
  if (!target) {
    return { error: "Whoever's event it is has no Google calendar set up here, so nobody can be invited to it." };
  }

  const series = scope === "series" && row.google_recurring_event_id ? row.google_recurring_event_id : null;
  const googleId = series ?? target.googleEventId;
  const event = await getGoogleEvent(target.cred, target.calendarId, googleId);
  if (!event || event.status === "cancelled") {
    return { error: `“${row.title}” is no longer on Google Calendar.` };
  }
  // Google's word, not the last sync's: the organizer may have just changed it.
  if (!ours && event.guestsCanInviteOthers === false) {
    await admin.from("calendar_events").update({ guests_can_invite: false }).eq("id", row.id);
    return { error: `${organizer} doesn't let guests invite people to “${row.title}”.` };
  }

  const attendees = mergeGuests((event.attendees ?? []) as GuestEntry[], add, remove);
  // Notify everyone: the people invited get the invite, the ones taken off a
  // cancellation. Google can't notify just them, so the family's own copies
  // hear of it too.
  await patchGoogleEvent(target.cred, target.calendarId, googleId, { attendees }, { sendUpdates: "all" });

  // Every row of it here (the organizer's, and the family guests' copies),
  // so the apps show it now rather than after the next sync.
  const rowsQuery = admin.from("calendar_events").select("id, google_attendees");
  const { data: rows } = series
    ? await rowsQuery.eq("google_recurring_event_id", series)
    : await rowsQuery.or(`google_event_id.eq.${googleId},external_id.eq.google:${googleId}`);
  for (const r of rows ?? []) {
    const before = (r.google_attendees ?? []) as GoogleAttendee[];
    const after = mergeGuests(before as unknown as GuestEntry[], add, remove).map((g) => ({
      email: (g.email as string).toLowerCase(),
      responseStatus: g.responseStatus ?? "needsAction",
      ...(g.displayName ? { displayName: g.displayName } : {}),
    }));
    if (JSON.stringify(after) === JSON.stringify(before)) continue;
    await admin
      .from("calendar_events")
      .update({ google_attendees: after.length ? after : null })
      .eq("id", r.id);
  }
  revalidatePath("/calendar");
  return { ok: true };
}
