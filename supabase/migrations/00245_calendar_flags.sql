-- Flagged events: a member's own ⚠️ on an event they need to deal with and
-- can't yet (something to move, say), whatever the reason. It shows as a
-- clash's ⚠️ does, and the event joins their Conflicts list until they
-- unflag it or it's over. Personal, as stars are: each member's own rows,
-- and nobody else's calendar changes.
--
-- target names the event as calendar_stars.target does: its Google id when
-- it has one (one occurrence of a repeating event has its own), else its
-- calendar_events row id. No foreign key: the name outlives a re-sync, and a
-- flag whose event has gone is harmless. Unflagging deletes the row.

CREATE TABLE calendar_flags (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE CASCADE,
  target      text NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, target)
);

ALTER TABLE calendar_flags ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Own flags" ON calendar_flags FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
