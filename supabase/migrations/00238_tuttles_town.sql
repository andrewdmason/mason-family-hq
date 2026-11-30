-- The town in the Tuttles app: what one player does that the others see
-- (ios/Tuttles/Shared/House, src/lib/tuttles/town.ts). A gift, a note, a
-- garden watered or a surprise is for a house; a treat for a pet and coins
-- chipped in to a project are the town's own. Each is one small row, kept
-- for good and never changed: what each project has come to and where each
-- pet is are added up from them.
--
-- to_house is a house key: a kid's user id, or 'parents' for Mom & Dad's,
-- which both parents share (so it's text, not a reference). The id is the
-- phone's own, so one sent twice is kept once.
--
-- Written by the website with the service role (/tuttles/api/house/sync),
-- which is also what leaves a note's words out for anyone but its two ends.
-- Anyone in the family can read the rows.

CREATE TABLE IF NOT EXISTS tuttles_town_events (
  id uuid PRIMARY KEY,
  -- Whoever did it: a parent's own id when it was a parent as themselves.
  from_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  -- Null for the town's own (a treat, a chip).
  to_house text,
  kind text NOT NULL CHECK (kind IN ('gift', 'note', 'water', 'surprise', 'treat', 'chip')),
  -- Only what its kind has: {"item", "note"}, {"text"}, {"plot"}, {"what"},
  -- {"pet"}, {"project", "coins"}.
  data jsonb NOT NULL DEFAULT '{}'::jsonb,
  -- The day it was done, as the phone had it.
  day date NOT NULL,
  -- When it was kept, which is the order they're shown in.
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS tuttles_town_events_created_idx ON tuttles_town_events (created_at);
CREATE INDEX IF NOT EXISTS tuttles_town_events_kind_idx ON tuttles_town_events (kind, created_at);

ALTER TABLE tuttles_town_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles town events: family" ON tuttles_town_events;
CREATE POLICY "Tuttles town events: family" ON tuttles_town_events FOR SELECT USING (
  EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid())
);
