-- The daily study plan in the Tuttles app (src/lib/tuttles/study-plan.ts):
-- what a kid checked off by hand, because it's done somewhere the app can't
-- see (a practice test section on Test Innovators). Time on Vocab and
-- Formulas is already kept with each of them. A row is a check; taking it
-- back deletes the row.

CREATE TABLE IF NOT EXISTS tuttles_study_checks (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  -- The family's day it was asked for: '2026-12-23'.
  day date NOT NULL,
  -- Which of the day's things: 'section'.
  item text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, day, item)
);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's, as with Formulas.
ALTER TABLE tuttles_study_checks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles study checks: own or parent" ON tuttles_study_checks;
CREATE POLICY "Tuttles study checks: own or parent" ON tuttles_study_checks FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
