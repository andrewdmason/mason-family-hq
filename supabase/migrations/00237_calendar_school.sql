-- School: set up once, changed a day at a time. See
-- docs/plans/2026-11-29-002-feat-calendar-school-plan.md.
--
-- A school is its address, its kids, its hours for each weekday, the school
-- year, its days off, and the weekly plan for who drives. It lives only in the
-- app: nothing goes on the kids' Google calendars.
--
-- The server makes one calendar_events row per kid per school day from it
-- (school.ts), marked with school_id. They're ordinary kid's events to the
-- rest of the app (drivers, drive blocks, drive times, conflicts), but no view
-- draws them and they're never written to Google.

CREATE TABLE calendar_schools (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name          text NOT NULL DEFAULT 'School',
  location      text,
  -- The kids who go there.
  member_emails text[] NOT NULL DEFAULT '{}',
  -- The school year, both optional: without a last day, days are made 180
  -- days ahead.
  first_day     date,
  last_day      date,
  -- By weekday, 1 = Monday … 7 = Sunday: {"1": {"start": "08:00", "end": "15:00"}}.
  -- A weekday that isn't there has no school.
  hours         jsonb NOT NULL DEFAULT '{}'::jsonb,
  -- By weekday and duty, a duty's state as the API sends it:
  -- {"2": {"dropoff": {"assignee": "andrew@…", "isNa": false, "caregiver": null}}}.
  -- A duty that isn't there is nobody yet.
  plan          jsonb NOT NULL DEFAULT '{}'::jsonb,
  -- [{"first": "2026-12-21", "last": "2027-01-01", "label": "Winter break"}]
  days_off      jsonb NOT NULL DEFAULT '[]'::jsonb,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER calendar_schools_updated_at
  BEFORE UPDATE ON calendar_schools
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

ALTER TABLE calendar_schools ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read for members" ON calendar_schools FOR SELECT
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));
CREATE POLICY "Manage for parents" ON calendar_schools FOR ALL
  USING (EXISTS (SELECT 1 FROM family_members m
                 WHERE m.user_id = auth.uid() AND m.role IN ('owner', 'parent')))
  WITH CHECK (EXISTS (SELECT 1 FROM family_members m
                      WHERE m.user_id = auth.uid() AND m.role IN ('owner', 'parent')));

-- A kid's school day: which school, which date (in the family's time zone),
-- and whether its times were changed by hand for that day (otherwise they
-- follow the school's hours).
ALTER TABLE calendar_events
  ADD COLUMN school_id uuid REFERENCES calendar_schools(id) ON DELETE CASCADE,
  ADD COLUMN school_day date,
  ADD COLUMN school_times_own boolean NOT NULL DEFAULT false;

-- One row per kid per school day. Every other event's school_id is null, and
-- nulls never clash, so this binds only school days (and, being a constraint
-- rather than a partial index, the server can upsert on it).
ALTER TABLE calendar_events
  ADD CONSTRAINT uq_calendar_events_school_day UNIQUE (school_id, member_email, school_day);
