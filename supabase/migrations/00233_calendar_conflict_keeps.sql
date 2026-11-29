-- Conflicts a family member has looked at and kept: two of one member's
-- events that overlap on purpose ("Keep both" in the Mac Calendar's sidebar).
-- A kept pair stops warning everywhere: the website, the iPhone and the Mac.
--
-- An event is named as calendar_event_hides.target names it: its Google id
-- when it has one, else its calendar_events row id. event_a < event_b, so a
-- pair is written one way only. a_start and b_start are when each started
-- when the pair was kept: if either moves, the pair warns again.
--
-- There is no foreign key to calendar_events: the names outlive a re-sync, and
-- a keep whose events have gone is harmless. Every family member can read and
-- change every keep, as with trips.

CREATE TABLE calendar_conflict_keeps (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_email     text NOT NULL,
  event_a          text NOT NULL,
  event_b          text NOT NULL,
  a_start          timestamptz NOT NULL,
  b_start          timestamptz NOT NULL,
  created_by_email text,
  created_at       timestamptz NOT NULL DEFAULT now(),
  CHECK (event_a < event_b),
  UNIQUE (member_email, event_a, event_b, a_start, b_start)
);

ALTER TABLE calendar_conflict_keeps ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Family" ON calendar_conflict_keeps FOR ALL
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));
