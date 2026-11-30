-- Travel time one way: an event whose travel is only the drive there (a
-- lesson someone else brings them home from, a party they're staying the
-- night at). The band before it shows and the one after doesn't.
--
-- one_way can be set with the worked-out time (minutes null, "Auto") or with
-- a time set by hand, so minutes is no longer required; a row says one or
-- the other.

ALTER TABLE calendar_event_travel
  ADD COLUMN one_way boolean NOT NULL DEFAULT false;

ALTER TABLE calendar_event_travel ALTER COLUMN minutes DROP NOT NULL;

ALTER TABLE calendar_event_travel DROP CONSTRAINT IF EXISTS calendar_event_travel_minutes_check;

ALTER TABLE calendar_event_travel
  ADD CONSTRAINT calendar_event_travel_minutes_check
  CHECK ((minutes IS NULL OR minutes BETWEEN 0 AND 600) AND (minutes IS NOT NULL OR one_way));
