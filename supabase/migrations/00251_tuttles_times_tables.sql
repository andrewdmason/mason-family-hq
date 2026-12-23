-- Times tables in the Tuttles app: how long a kid spent on them each day (as
-- with Formulas, 00250), and how well they know each fact, so their phone and
-- Mac agree and the Parent Dashboard can show which ones are left.

-- Each device's running total for the day; a kid's day is the sum of them.
CREATE TABLE IF NOT EXISTS tuttles_times_days (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  day date NOT NULL,
  device uuid NOT NULL,
  ms integer NOT NULL DEFAULT 0 CHECK (ms >= 0),
  answered integer NOT NULL DEFAULT 0 CHECK (answered >= 0),
  correct integer NOT NULL DEFAULT 0 CHECK (correct >= 0 AND correct <= answered),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, day, device)
);

-- One row a kid: { "7x8": { stage, seen, missed, due, moved, ms, at }, … }
-- (src/lib/tuttles/times.ts), and the falling game's
-- most points in one game and highest level.
CREATE TABLE IF NOT EXISTS tuttles_times_facts (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  facts jsonb NOT NULL DEFAULT '{}'::jsonb,
  best integer NOT NULL DEFAULT 0 CHECK (best >= 0),
  top integer NOT NULL DEFAULT 0 CHECK (top >= 0),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's.
ALTER TABLE tuttles_times_days ENABLE ROW LEVEL SECURITY;
ALTER TABLE tuttles_times_facts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles times days: own or parent" ON tuttles_times_days;
CREATE POLICY "Tuttles times days: own or parent" ON tuttles_times_days FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);

DROP POLICY IF EXISTS "Tuttles times facts: own or parent" ON tuttles_times_facts;
CREATE POLICY "Tuttles times facts: own or parent" ON tuttles_times_facts FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
