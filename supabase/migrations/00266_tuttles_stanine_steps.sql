-- The likely stanines as the kids are shown them, a row for where each section
-- started and one for each step up (Andrew, 2026-12-23: they "can only go up",
-- and "never go up more than one at a time"). What each was worked out from is
-- kept beside it, so how far the shown ones are from the real estimate can be
-- told (src/lib/tuttles/stanine-steps.ts).
CREATE TABLE IF NOT EXISTS tuttles_stanine_steps (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  level text NOT NULL,
  kind text NOT NULL,
  -- The family's day it was taken.
  day date NOT NULL,
  -- What's shown.
  low integer NOT NULL CHECK (low BETWEEN 1 AND 9),
  high integer NOT NULL CHECK (high BETWEEN low AND 9),
  -- The middle of the real estimate to be past for the next step, in thousandths of the section right.
  share integer NOT NULL,
  -- Questions of the section they'd done by then.
  work integer NOT NULL,
  -- The real estimate at the time, as shares of the section right.
  real_low numeric,
  real_high numeric,
  created_at timestamptz NOT NULL DEFAULT now(),
  -- Two devices asking at once take the same step, once.
  UNIQUE (user_id, level, kind, low, high)
);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's.
ALTER TABLE tuttles_stanine_steps ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles stanine steps: own or parent" ON tuttles_stanine_steps;
CREATE POLICY "Tuttles stanine steps: own or parent" ON tuttles_stanine_steps FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
