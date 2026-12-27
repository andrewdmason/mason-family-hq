-- Vocab is a fixed list of words to master by the day before the test
-- (src/lib/words/goal.ts), and mastering one takes more than it did: right on
-- three different days since it was last missed, a week or more from the first
-- to the last, one of them a synonym question (MASTERY in
-- src/lib/words/schedule.ts). A word right at first sight used to be mastered
-- there and then.

-- The first of the days it's been right on since its last miss.
ALTER TABLE words_progress ADD COLUMN IF NOT EXISTS right_since date;

-- A refresher: a short session of nothing but mastered words, on top of the
-- day's questions, to see that they still are.
ALTER TABLE words_sessions ADD COLUMN IF NOT EXISTS refresher boolean NOT NULL DEFAULT false;

-- What each day asked for, settled when the day began, and where they stood
-- then: `steps` is a day right for each word, up to three.
CREATE TABLE IF NOT EXISTS words_goal_days (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  level text NOT NULL,
  day date NOT NULL,
  goal smallint NOT NULL,
  steps smallint NOT NULL,
  mastered smallint NOT NULL,
  PRIMARY KEY (user_id, level, day)
);
-- No policies: read and written by the website with the service role.
ALTER TABLE words_goal_days ENABLE ROW LEVEL SECURITY;

-- The kids' words, held to the new rule by going back over every answer
-- they've given. (Word parts aren't asked any more, and stay as they were.)
WITH answers AS (
  SELECT a.user_id, a.level, a.item, a.form, a.result, s.day, a.created_at, a.position
  FROM words_answers a
  JOIN words_sessions s ON s.id = a.session_id
  WHERE a.level IN ('lower', 'middle') AND a.item LIKE 'w:%'
),
placed AS (
  SELECT *, row_number() OVER (PARTITION BY user_id, level, item ORDER BY created_at, position) AS n
  FROM answers
),
missed AS (
  SELECT DISTINCT ON (user_id, level, item) user_id, level, item, n, day
  FROM placed
  WHERE result <> 'correct'
  ORDER BY user_id, level, item, n DESC
),
-- Right since the last miss. (Later the same day as the miss is practice.)
rights AS (
  SELECT p.*
  FROM placed p
  LEFT JOIN missed m USING (user_id, level, item)
  WHERE p.result = 'correct' AND (m.n IS NULL OR (p.n > m.n AND p.day > m.day))
),
running AS (
  SELECT r.*,
    min(day) OVER w AS since,
    dense_rank() OVER (PARTITION BY user_id, level, item ORDER BY day) AS days,
    bool_or(form LIKE 'syn%') OVER w AS synonym
  FROM rights r
  WINDOW w AS (PARTITION BY user_id, level, item ORDER BY n)
),
standing AS (
  SELECT user_id, level, item,
    min(day) AS since,
    max(day) AS last_day,
    max(days) AS days,
    array_agg(DISTINCT form) AS forms,
    min(created_at) FILTER (WHERE days >= 3 AND day - since >= 7 AND synonym) AS mastered_at
  FROM running
  GROUP BY user_id, level, item
)
UPDATE words_progress p
SET stage = CASE WHEN s.mastered_at IS NOT NULL THEN 3 ELSE LEAST(2, COALESCE(s.days, 0)) END,
    correct_days = COALESCE(s.days, 0),
    right_since = s.since,
    last_correct_on = s.last_day,
    forms_right = CASE WHEN s.item IS NOT NULL THEN s.forms ELSE p.forms_right END,
    mastered_at = s.mastered_at,
    due_on = CASE
      WHEN s.item IS NULL THEN p.last_seen_on + 1
      WHEN s.mastered_at IS NOT NULL THEN s.last_day + 14
      WHEN s.days < 2 THEN s.last_day + 2
      ELSE s.last_day + GREATEST(2, 7 - (s.last_day - s.since))
    END,
    updated_at = now()
FROM words_progress q
LEFT JOIN standing s ON s.user_id = q.user_id AND s.level = q.level AND s.item = q.item
WHERE p.user_id = q.user_id AND p.level = q.level AND p.item = q.item
  AND p.level IN ('lower', 'middle') AND p.item LIKE 'w:%' AND p.seen > 0;
