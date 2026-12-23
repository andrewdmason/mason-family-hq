-- Times Tables' falling game, a row for each game played, for its top 10s:
-- today's and of all time (Andrew, 2026-12-23: "Same thing as like we have in
-- math"). Games from before this were never kept, only each kid's best, and
-- were easier: the boards start empty. The ids are the app's own, so sending a
-- game twice is harmless.
CREATE TABLE IF NOT EXISTS tuttles_times_games (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ended_at timestamptz NOT NULL,
  points integer NOT NULL CHECK (points > 0),
  -- The level it ended at.
  level integer NOT NULL CHECK (level > 0),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tuttles_times_games_points_idx ON tuttles_times_games (points DESC, ended_at);
CREATE INDEX IF NOT EXISTS tuttles_times_games_ended_idx ON tuttles_times_games (ended_at);

-- Written by the website with the service role. A person reads their own and
-- the parents read everyone's.
ALTER TABLE tuttles_times_games ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tuttles times games: own or parent" ON tuttles_times_games;
CREATE POLICY "Tuttles times games: own or parent" ON tuttles_times_games FOR SELECT USING (
  user_id = auth.uid()
  OR EXISTS (SELECT 1 FROM family_members WHERE user_id = auth.uid() AND role IN ('owner', 'parent'))
);
