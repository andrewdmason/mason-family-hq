// The rules for inviting people from outside the family to an event, apart
// from Google and the database so they can be checked on their own
// (scripts/verify-calendar-guests.mts). The Mac app has the same rules in
// ios/Calendar/Shared/CalendarRules.swift (outsideGuests, invitesOutsiders).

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
 * Whether the family can invite people to an event: it's one of the family's
 * own. An event someone else organized is theirs to invite to (and Google
 * usually won't let a guest add more). A TeamSnap or school event the app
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
