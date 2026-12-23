-- How well each formula is known in the Tuttles app, so a kid's phone and Mac
-- agree, the day's amount can shrink as they're mastered, and the Parent
-- Dashboard can show which ones are left.

-- One row a kid: { "slope": { right, seen, missed, day, due, owed, at }, … }
-- (src/lib/tuttles/formulas.ts).
CREATE TABLE IF NOT EXISTS tuttles_formula_known (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  known jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- The day's formulas were all done, as the device had it.
ALTER TABLE tuttles_formula_days ADD COLUMN IF NOT EXISTS done boolean NOT NULL DEFAULT false;

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's.
ALTER TABLE tuttles_formula_known ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles formula known: own or parent" ON tuttles_formula_known;
CREATE POLICY "Tuttles formula known: own or parent" ON tuttles_formula_known FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
