-- Reading Comprehension passages for the Tuttles app, kept here rather than
-- in the app because the real ones come from bought ISEE prep books and this
-- repository is public: their text must never be committed. They're loaded by
-- hand (scripts/reading/upload-passages.mts, reading a file kept outside the
-- repo) and the app downloads them (/tuttles/api/reading/passages), falling
-- back to the placeholders it ships with when there are none for a level.
--
-- Each row is one passage with its questions, in the app's own shape
-- (ReadingPassage in ios/Tuttles/Shared/Reading/Reading.swift).

CREATE TABLE IF NOT EXISTS tuttles_reading_passages (
  -- The passage's id in the app, which its results are kept under: 'lb-063-1'.
  id text PRIMARY KEY,
  level text NOT NULL CHECK (level IN ('lower', 'middle')),
  -- The order they're given out in, within the level.
  position integer NOT NULL CHECK (position >= 0),
  passage jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS tuttles_reading_passages_level_idx ON tuttles_reading_passages (level, position);

-- The website reads and writes them with the service role. Family members may
-- read them too; nobody else.
ALTER TABLE tuttles_reading_passages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles reading passages: family" ON tuttles_reading_passages;
CREATE POLICY "Tuttles reading passages: family" ON tuttles_reading_passages FOR SELECT USING (
  EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid())
);
