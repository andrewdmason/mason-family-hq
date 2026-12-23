-- Vocab's day is done by questions answered now, not minutes (DAY_QUESTIONS in
-- src/lib/words/schedule.ts), and an answer given in under a second doesn't
-- count. `counted` is how many of a session's answers do. Null on a session
-- from before this: all of its answers count.
ALTER TABLE words_sessions ADD COLUMN IF NOT EXISTS counted smallint;
