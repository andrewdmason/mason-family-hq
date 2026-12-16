-- "Started earlier?" in the Practice iPhone app.
--
-- The timer is often switched to the next piece some minutes after the playing
-- moved on. The app can then be told roughly when, and the end of the last
-- piece's recording becomes the new piece's. The audio isn't cut: one file gets
-- two rows, each a stretch of it. So `path` can repeat, and a row's sound is
-- duration_seconds of its file from offset_seconds on.

ALTER TABLE practice_recordings
  ADD COLUMN IF NOT EXISTS offset_seconds double precision NOT NULL DEFAULT 0 CHECK (offset_seconds >= 0),
  ADD COLUMN IF NOT EXISTS edited boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN practice_recordings.offset_seconds IS
  'Where in the file this row''s stretch begins.';
COMMENT ON COLUMN practice_recordings.edited IS
  'The piece was corrected by hand, after the fact. Where the stretch meets the other piece is a rough guess, off by minutes perhaps: near it the sound may be the other piece.';
COMMENT ON COLUMN practice_recordings.started_at IS
  'When this stretch began: its file''s first sample, plus offset_seconds.';
