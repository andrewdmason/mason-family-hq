-- Formulas in the Tuttles app: how long a kid spent on the math formulas each
-- day, and how many of its questions they got right on the first try, sent up
-- from the device it was done on (/tuttles/api/formulas/days) so the Parent
-- Dashboard can show it against the five minutes a day.
--
-- Each device keeps a running total for the day (FormulasStore in
-- ios/Tuttles/Shared/Formulas/FormulasStore.swift) and sends the total, not
-- what's new, so sending twice changes nothing. A kid's day is the sum of
-- its devices.

CREATE TABLE IF NOT EXISTS tuttles_formula_days (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  -- The family's day, as the device had it: '2026-12-23'.
  day date NOT NULL,
  -- The device's own name for itself.
  device uuid NOT NULL,
  level text NOT NULL CHECK (level IN ('lower', 'middle')),
  ms integer NOT NULL DEFAULT 0 CHECK (ms >= 0),
  answered integer NOT NULL DEFAULT 0 CHECK (answered >= 0),
  correct integer NOT NULL DEFAULT 0 CHECK (correct >= 0 AND correct <= answered),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, day, device)
);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's, as with Reading.
ALTER TABLE tuttles_formula_days ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles formula days: own or parent" ON tuttles_formula_days;
CREATE POLICY "Tuttles formula days: own or parent" ON tuttles_formula_days FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
