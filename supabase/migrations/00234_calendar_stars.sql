-- Starred events: what a family member has flagged as the big ones (a recital,
-- the ISEE test date), listed in the Mac Calendar's sidebar with a countdown.
-- Personal, as hides are: each member's own rows, and nobody else's calendar
-- changes.
--
-- A row stars one event or one trip:
--   target  → the event, named as calendar_event_hides.target names it: its
--             Google id when it has one (one occurrence of a repeating event
--             has its own), else its calendar_events row id. No foreign key:
--             the name outlives a re-sync, and a star whose event has gone is
--             harmless.
--   trip_id → a trip. A trip is starred for its travelers without a row, so
--             one made or joined later is starred for them too; a row says
--             otherwise: starred = false is a traveler who unstarred it,
--             starred = true someone not going who starred it anyway.
-- An event's star is only ever starred = true; unstarring deletes the row.

CREATE TABLE calendar_stars (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE CASCADE,
  target      text,
  trip_id     uuid REFERENCES calendar_trips (id) ON DELETE CASCADE,
  starred     boolean NOT NULL DEFAULT true,
  created_at  timestamptz NOT NULL DEFAULT now(),
  CHECK ((target IS NULL) <> (trip_id IS NULL)),
  CHECK (starred OR trip_id IS NOT NULL),
  UNIQUE (user_id, target),
  UNIQUE (user_id, trip_id)
);

ALTER TABLE calendar_stars ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Own stars" ON calendar_stars FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
