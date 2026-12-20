// The rules for inviting people from outside the family to an event, apart
// from Google and the database so they can be checked on their own
// (scripts/verify-calendar-guests.mts). The apps have the same rules in
// ios/Calendar/Shared/CalendarRules.swift (familyOrganized, invitesOutsiders,
// outsideGuests).

/** Someone being invited: an email, and the name to show when there is one. */
export interface GuestToAdd {
  email: string;
  name?: string | null;
}

/** A Google guest-list entry, as Google gives it back and takes it. */
export interface GuestEntry {
  email?: string;
  responseStatus?: string;
  displayName?: string;
  [key: string]: unknown;
}

const EMAIL = /^[^\s@,;<>()"']+@[^\s@,;<>()"']+\.[^\s@,;<>()"']{2,}$/;

/** A plain address that Google would take: "jo@example.com", not "Jo <jo@…>". */
export function isEmail(value: string): boolean {
  return EMAIL.test(value.trim());
}

/** A calendar that only stands for a room or a shared calendar, never a person. */
export function isCalendarAddress(email: string): boolean {
  const e = email.toLowerCase();
  return e.endsWith("resource.calendar.google.com") || e.endsWith("group.calendar.google.com");
}

/**
 * Whether an event is one of the family's own: people can be invited to it
 * and taken off it. A TeamSnap or school event the app
 * puts on a family calendar is the family's; one read from a Google calendar
 * is the family's when nobody else organized it (no organizer, a family
 * member, or a shared Google calendar the family reads).
 */
export function familyOrganized(
  event: { source_type: string; organizer_email: string | null },
  familyEmails: Set<string>,
): boolean {
  if (event.source_type === "teamsnap" || event.source_type === "ics") return true;
  if (event.source_type !== "google") return false;
  const organizer = event.organizer_email?.toLowerCase();
  return !organizer || familyEmails.has(organizer) || organizer.endsWith("group.calendar.google.com");
}

/**
 * Whether people can be invited to an event from here: any of the family's
 * own (familyOrganized), and an invite someone else sent whose organizer lets
 * guests invite more people, as Google Calendar offers "Add Invitees" then.
 * Only the organizer can take people off, so on someone else's event this
 * only adds.
 */
export function canInviteTo(
  event: { source_type: string; organizer_email: string | null; guests_can_invite?: boolean | null },
  familyEmails: Set<string>,
): boolean {
  if (familyOrganized(event, familyEmails)) return true;
  return event.source_type === "google" && event.guests_can_invite !== false;
}

/**
 * Whether an event is an invite someone outside the family sent. It's theirs:
 * it can't move to another family calendar, because a move makes a copy and
 * deletes the original, which Google takes as declining it and which leaves
 * their other guests with two. One with no guests (added from a file or a
 * link) isn't an invite. `guests` is how many are on its guest list.
 */
export function isOutsideInvite(
  event: { source_type: string; organizer_email: string | null },
  guests: number,
  familyEmails: Set<string>,
): boolean {
  if (event.source_type !== "google" || guests === 0) return false;
  const organizer = event.organizer_email?.toLowerCase();
  return !!organizer && !isCalendarAddress(organizer) && !familyOrganized(event, familyEmails);
}

/** "Vera" from "vera@tabletoplibrary.com": an organizer named in a message. */
export function nameFromEmail(email: string): string {
  const local = email.split("@")[0] ?? email;
  const first = local.split(/[.\-_+]/).find(Boolean) ?? local;
  return first.charAt(0).toUpperCase() + first.slice(1);
}

/**
 * The guest list after inviting `add` and taking off `remove`. Everyone else
 * stays exactly as Google has them, answers and all; someone already on it
 * isn't invited twice. Emails are compared without case.
 */
export function mergeGuests(current: GuestEntry[], add: GuestToAdd[], remove: string[]): GuestEntry[] {
  const gone = new Set(remove.map((e) => e.toLowerCase()));
  const out = current.filter((g) => !g.email || !gone.has(g.email.toLowerCase()));
  for (const guest of add) {
    const email = guest.email.trim().toLowerCase();
    if (gone.has(email) || out.some((g) => g.email?.toLowerCase() === email)) continue;
    const name = guest.name?.trim();
    out.push({ email, responseStatus: "needsAction", ...(name ? { displayName: name } : {}) });
  }
  return out;
}
