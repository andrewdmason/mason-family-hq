-- The sound of practice.
--
-- The Practice iPhone app records the room while its timer runs and uploads
-- the audio in the background. Nothing reads it yet: it's kept for analysis to
-- come. Not the website's two older kinds of audio, which stay as they are: a
-- take attached to a task (practice_tasks.audio_path, 00027) and the listening
-- sessions whose audio is deleted once it's processed (00144).
--
-- One row per file. A timer run is usually one file; a phone call, or the app
-- being closed and reopened, splits it into several, each with its own start.
-- The row is written once its file is in storage, so it never points at
-- nothing. Deleting a task or a piece leaves its recordings.

CREATE TABLE IF NOT EXISTS practice_recordings (
  -- Made on the phone, so sending a row twice is harmless.
  id uuid PRIMARY KEY,
  owner_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  task_id uuid REFERENCES practice_tasks(id) ON DELETE SET NULL,
  piece_id uuid REFERENCES pieces(id) ON DELETE SET NULL,
  -- The practice day it was logged on.
  date date NOT NULL,
  -- When the first sample was recorded.
  started_at timestamptz NOT NULL,
  duration_seconds double precision NOT NULL CHECK (duration_seconds >= 0),
  -- In the practice-recordings bucket: {owner_id}/{id}.aac
  path text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS practice_recordings_owner_started_idx ON practice_recordings (owner_id, started_at);
CREATE INDEX IF NOT EXISTS practice_recordings_task_idx ON practice_recordings (task_id);
CREATE INDEX IF NOT EXISTS practice_recordings_piece_idx ON practice_recordings (piece_id);

ALTER TABLE practice_recordings ENABLE ROW LEVEL SECURITY;

-- A microphone in the living room hears more than the piano: these are the
-- recorder's own, not the family's.
DROP POLICY IF EXISTS "Own practice recordings" ON practice_recordings;
CREATE POLICY "Own practice recordings" ON practice_recordings FOR ALL
  USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid());

-- Mono AAC at 128 kbps, about 58 MB an hour; the cap is over eight hours.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('practice-recordings', 'practice-recordings', false, 524288000, ARRAY['audio/aac'])
ON CONFLICT (id) DO UPDATE
  SET file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "practice-recordings own select" ON storage.objects;
DROP POLICY IF EXISTS "practice-recordings own insert" ON storage.objects;
DROP POLICY IF EXISTS "practice-recordings own update" ON storage.objects;
DROP POLICY IF EXISTS "practice-recordings own delete" ON storage.objects;
CREATE POLICY "practice-recordings own select" ON storage.objects FOR SELECT
  USING (bucket_id = 'practice-recordings' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "practice-recordings own insert" ON storage.objects FOR INSERT
  WITH CHECK (bucket_id = 'practice-recordings' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "practice-recordings own update" ON storage.objects FOR UPDATE
  USING (bucket_id = 'practice-recordings' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "practice-recordings own delete" ON storage.objects FOR DELETE
  USING (bucket_id = 'practice-recordings' AND (storage.foldername(name))[1] = auth.uid()::text);
