-- Icons on trips and starred events: what a row in the Mac Calendar's
-- Starred list (and a trip's band) is drawn with, picked from the apps'
-- own list of symbols ("skiing", "music", "beach"). Shared, unlike stars:
-- an icon says what the thing is, so the whole family sees the same one.
--
-- Nothing stored means the apps guess one from the title, so an icon is
-- only here once somebody picked it. Ids the apps don't know (a newer
-- app's) fall back to the guess.

-- A trip's icon.
ALTER TABLE calendar_trips ADD COLUMN icon text;

-- An event's icon. target names the event as calendar_stars.target does:
-- its Google id when it has one (one occurrence of a repeating event has
-- its own), else its calendar_events row id. No foreign key: the name
-- outlives a re-sync, and an icon whose event has gone is harmless.
CREATE TABLE calendar_event_icons (
  target           text PRIMARY KEY,
  icon             text NOT NULL,
  updated_by_email text,
  updated_at       timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE calendar_event_icons ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Family" ON calendar_event_icons FOR ALL
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));
