-- Whether Google lets an event's guests invite more people: its
-- guestsCanInviteOthers, which is on unless the organizer turned it off.
-- The apps offer + Invite on an invite someone outside the family sent when
-- it's on, as Google Calendar does ("Add Invitees"). The Google sync fills it
-- in on every event it reads; rows it hasn't read since are true, Google's
-- default, and the website checks Google itself before inviting anyone.

ALTER TABLE calendar_events
  ADD COLUMN guests_can_invite boolean NOT NULL DEFAULT true;
