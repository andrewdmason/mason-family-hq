/**
 * Calendar: inviting people from outside the family (src/lib/calendar/guest-list.ts).
 *
 * When this breaks, a guest's answer is wiped when someone else is invited, a
 * person is invited twice, or the family can invite people to a meeting whose
 * organizer doesn't let guests invite anyone. The Mac's side of the same rules is in
 * ios/Calendar/Tests/CalendarRulesTests.swift.
 *
 *   npx tsx --tsconfig scripts/tsconfig.json scripts/verify-calendar-guests.mts
 */

import assert from "node:assert/strict";
import { canInviteTo, familyOrganized, isCalendarAddress, isEmail, isOutsideInvite, mergeGuests, nameFromEmail } from "@/lib/calendar/guest-list";

// Addresses.
assert.equal(isEmail("grandma@example.com"), true);
assert.equal(isEmail("  coach.b@club.org "), true);
for (const no of ["grandma", "grandma@", "@example.com", "Jo <jo@example.com>", "a@b", "a b@c.com", ""]) {
  assert.equal(isEmail(no), false, no);
}
assert.equal(isCalendarAddress("c_123@resource.calendar.google.com"), true);
assert.equal(isCalendarAddress("family123@group.calendar.google.com"), true);
assert.equal(isCalendarAddress("grandma@example.com"), false);

// Whose event it is to invite to.
const family = new Set(["andrew@mason.io", "jenny@mason.io"]);
assert.equal(familyOrganized({ source_type: "google", organizer_email: null }, family), true);
assert.equal(familyOrganized({ source_type: "google", organizer_email: "Jenny@mason.io" }, family), true);
assert.equal(familyOrganized({ source_type: "google", organizer_email: "x@group.calendar.google.com" }, family), true);
assert.equal(familyOrganized({ source_type: "google", organizer_email: "boss@work.com" }, family), false);
assert.equal(familyOrganized({ source_type: "teamsnap", organizer_email: null }, family), true);
assert.equal(familyOrganized({ source_type: "ics", organizer_email: null }, family), true);
assert.equal(familyOrganized({ source_type: "manual", organizer_email: null }, family), false);

// Someone else's invite: guests can add people unless the organizer said no,
// as in Google Calendar. Only the family's own events take people off
// (familyOrganized, checked in guests.ts).
const work = { source_type: "google", organizer_email: "vera@tabletoplibrary.com" };
assert.equal(canInviteTo(work, family), true);
assert.equal(canInviteTo({ ...work, guests_can_invite: true }, family), true);
assert.equal(canInviteTo({ ...work, guests_can_invite: false }, family), false);
assert.equal(canInviteTo({ source_type: "google", organizer_email: "jenny@mason.io", guests_can_invite: false }, family), true);
assert.equal(canInviteTo({ source_type: "manual", organizer_email: null }, family), false);

// Someone else's invite can't move to another family calendar: moving makes a
// copy and deletes the original, which declines it.
assert.equal(isOutsideInvite(work, 4, family), true);
assert.equal(isOutsideInvite(work, 0, family), false); // added from a link: nobody's invite
assert.equal(isOutsideInvite({ ...work, organizer_email: "Jenny@mason.io" }, 4, family), false);
assert.equal(isOutsideInvite({ ...work, organizer_email: null }, 4, family), false);
assert.equal(isOutsideInvite({ ...work, organizer_email: "x@group.calendar.google.com" }, 4, family), false);
assert.equal(isOutsideInvite({ ...work, source_type: "manual" }, 4, family), false);
assert.equal(nameFromEmail("vera@tabletoplibrary.com"), "Vera");
assert.equal(nameFromEmail("jo_lee@y.com"), "Jo");

// Inviting keeps everyone else as Google has them.
const current = [
  { email: "jenny@mason.io", responseStatus: "accepted", self: true },
  { email: "Coach@club.org", responseStatus: "tentative", displayName: "Coach B" },
];
const added = mergeGuests(current, [{ email: " Grandma@Example.com ", name: "Grandma" }], []);
assert.deepEqual(added, [
  ...current,
  { email: "grandma@example.com", responseStatus: "needsAction", displayName: "Grandma" },
]);

// Someone already invited isn't invited twice, and keeps their answer.
assert.deepEqual(mergeGuests(current, [{ email: "coach@club.org", name: "New name" }], []), current);

// Taking someone off, whatever the case.
assert.deepEqual(mergeGuests(current, [], ["COACH@club.org"]), [current[0]]);

// Taken off and added in one go: off wins.
assert.deepEqual(mergeGuests(current, [{ email: "grandma@example.com" }], ["grandma@example.com"]), current);

// No name, no displayName.
assert.deepEqual(mergeGuests([], [{ email: "a@b.co", name: "  " }], []), [
  { email: "a@b.co", responseStatus: "needsAction" },
]);

// Entries without an email (rooms with no address) are left alone.
assert.deepEqual(mergeGuests([{ responseStatus: "accepted" }], [], ["a@b.co"]), [{ responseStatus: "accepted" }]);

console.log("calendar guests: ok");
