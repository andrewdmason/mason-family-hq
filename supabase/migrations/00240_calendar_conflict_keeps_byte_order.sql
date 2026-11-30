-- A kept conflict's pair is written a-before-b, and the apps decide "before"
-- by comparing the names character by character (Swift's and JavaScript's
-- <). The check compared them under the database's en_US collation, which
-- ignores case and punctuation at first: Google's id for an occurrence of a
-- repeating event ends "…_20261130T193000Z", and against a lowercase id the
-- two orders disagree, so "Keep both" on such a pair was refused. Compare
-- byte by byte, as the apps do. Rows kept the other way round are turned
-- first, so every pair reads the one way the apps look it up.

ALTER TABLE calendar_conflict_keeps DROP CONSTRAINT calendar_conflict_keeps_check;

UPDATE calendar_conflict_keeps
SET event_a = event_b, event_b = event_a, a_start = b_start, b_start = a_start
WHERE event_a COLLATE "C" > event_b COLLATE "C";

ALTER TABLE calendar_conflict_keeps
  ADD CONSTRAINT calendar_conflict_keeps_check CHECK (event_a COLLATE "C" < event_b COLLATE "C");
