-- Practice test sections in the Tuttles app: one ISEE section a day, taken
-- against the clock, up to the test on 2027-01-11 (src/lib/tuttles/sections.ts).
--
-- The questions come from bought prep books and this repository is public, so
-- as with the reading passages (00243) their text must never be committed:
-- they're loaded by hand from files kept outside the repo
-- (scripts/sections/upload-sections.mts). Reading sections aren't in here:
-- they're put together from tuttles_reading_passages.

CREATE TABLE IF NOT EXISTS tuttles_sections (
  id text PRIMARY KEY,
  level text NOT NULL CHECK (level IN ('lower', 'middle')),
  kind text NOT NULL CHECK (kind IN ('verbal', 'quantitative', 'math')),
  -- The order they're given out in, within the level and kind.
  position integer NOT NULL CHECK (position >= 0),
  -- { title, source, questions } (SectionContent in src/lib/tuttles/sections.ts).
  section jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tuttles_sections_level_idx ON tuttles_sections (level, kind, position);

ALTER TABLE tuttles_sections ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Tuttles sections: family" ON tuttles_sections;
CREATE POLICY "Tuttles sections: family" ON tuttles_sections FOR SELECT USING (
  EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid())
);

-- A section taken. Which choice was picked for each question is kept, but none
-- of the words, so a parent can go over the misses with the kid.
CREATE TABLE IF NOT EXISTS tuttles_section_results (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  -- tuttles_sections.id, or 'reading:' and its passages' ids joined with '+'.
  section text NOT NULL,
  level text NOT NULL CHECK (level IN ('lower', 'middle')),
  kind text NOT NULL CHECK (kind IN ('verbal', 'quantitative', 'reading', 'math')),
  -- A list each, one entry a question: the choice picked (-1 for none), the
  -- one picked on trying a miss again afterwards (-1 until then), and the time on it.
  picked jsonb NOT NULL,
  retried jsonb NOT NULL,
  question_ms jsonb NOT NULL,
  -- The questions answered after time was up, by place.
  late jsonb NOT NULL DEFAULT '[]'::jsonb,
  correct integer NOT NULL CHECK (correct >= 0),
  -- How many of those were answered before time was up.
  in_time integer NOT NULL CHECK (in_time >= 0 AND in_time <= correct),
  total integer NOT NULL CHECK (total > 0 AND correct <= total),
  ms integer NOT NULL DEFAULT 0 CHECK (ms >= 0),
  done_at timestamptz NOT NULL,
  -- The questions a parent has gone over with them, by place. Written only from the parents' side.
  reviewed jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, section)
);
CREATE INDEX IF NOT EXISTS tuttles_section_results_user_time_idx ON tuttles_section_results (user_id, done_at);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's, as with Reading.
ALTER TABLE tuttles_section_results ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Tuttles section results: own or parent" ON tuttles_section_results;
CREATE POLICY "Tuttles section results: own or parent" ON tuttles_section_results FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
