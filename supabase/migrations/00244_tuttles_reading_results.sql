-- Reading Comprehension in the Tuttles app: each passage a kid has done and
-- how it went, sent up from the device it was done on
-- (/tuttles/api/reading/results) so the Parent Dashboard can count them.
-- The device keeps its own copy (ReadingStore in
-- ios/Tuttles/Shared/Reading/Reading.swift) and sends all of them each time,
-- so the same passage sent twice makes one row: the newest copy.
--
-- Only the score is kept here, not the choices: the passages' text stays out
-- of anything but tuttles_reading_passages (00243).

CREATE TABLE IF NOT EXISTS tuttles_reading_results (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  -- The passage's id in the app: 'lb-063-1'.
  passage text NOT NULL,
  level text NOT NULL CHECK (level IN ('lower', 'middle')),
  correct integer NOT NULL CHECK (correct >= 0),
  total integer NOT NULL CHECK (total > 0 AND correct <= total),
  -- How long the passage and its questions took.
  ms integer NOT NULL DEFAULT 0 CHECK (ms >= 0),
  done_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, passage)
);
CREATE INDEX IF NOT EXISTS tuttles_reading_results_user_time_idx ON tuttles_reading_results (user_id, done_at);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's, as with Math.
ALTER TABLE tuttles_reading_results ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles reading results: own or parent" ON tuttles_reading_results;
CREATE POLICY "Tuttles reading results: own or parent" ON tuttles_reading_results FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
