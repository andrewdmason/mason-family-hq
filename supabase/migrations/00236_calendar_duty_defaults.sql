-- Drop-off and pick-up that repeat every week: on a kid's repeating event
-- ("School", Mon–Fri), "Mondays Andrew drops off" is said once and every
-- Monday of the series follows it. One day can still differ; that day's own
-- event_duty_assignments row wins. See
-- docs/plans/2026-11-29-001-feat-calendar-weekday-duty-defaults-plan.md.
--
-- A weekly choice belongs to a Google series (calendar_events.
-- google_recurring_event_id), one per weekday and duty. Its state is any a
-- single day can have: a parent, N/A, or a caregiver (00135, 00142).
--
-- The server fills duty rows in from these a couple of weeks ahead
-- (duty-defaults.ts), flagged from_default, so drive blocks land on Google
-- only for the near term. The apps show the weekly choice on later days
-- without a row.

CREATE TABLE calendar_duty_defaults (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  series_id      text NOT NULL,
  -- The kid whose series this is; the fill only touches their rows.
  member_email   text NOT NULL
    REFERENCES family_members(email) ON UPDATE CASCADE ON DELETE CASCADE,
  -- 1 = Monday … 7 = Sunday, in the family's time zone (America/Los_Angeles).
  weekday        smallint NOT NULL CHECK (weekday BETWEEN 1 AND 7),
  duty           text NOT NULL CHECK (duty IN ('dropoff', 'pickup')),
  assignee_email text
    REFERENCES family_members(email) ON UPDATE CASCADE ON DELETE CASCADE,
  is_na          boolean NOT NULL DEFAULT false,
  caregiver      text,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT uq_duty_default UNIQUE (series_id, weekday, duty),
  -- Exactly one of parent / N/A / caregiver: a weekly choice is never unset
  -- (clearing it deletes the row).
  CONSTRAINT chk_duty_default_state CHECK (
    (assignee_email IS NOT NULL)::int + is_na::int + (caregiver IS NOT NULL)::int = 1
  )
);

CREATE INDEX idx_duty_defaults_series ON calendar_duty_defaults (series_id);

CREATE TRIGGER calendar_duty_defaults_updated_at
  BEFORE UPDATE ON calendar_duty_defaults
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

ALTER TABLE calendar_duty_defaults ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read for members" ON calendar_duty_defaults FOR SELECT
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));
CREATE POLICY "Manage for parents" ON calendar_duty_defaults FOR ALL
  USING (EXISTS (SELECT 1 FROM family_members m
                 WHERE m.user_id = auth.uid() AND m.role IN ('owner', 'parent')))
  WITH CHECK (EXISTS (SELECT 1 FROM family_members m
                      WHERE m.user_id = auth.uid() AND m.role IN ('owner', 'parent')));

-- A day's row that was filled in from the weekly choice, not set by hand.
-- Changing or clearing the weekly choice rewrites only these; rows set by
-- hand are never touched by it.
ALTER TABLE event_duty_assignments
  ADD COLUMN from_default boolean NOT NULL DEFAULT false;
