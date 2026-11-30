-- Travel time: how long it takes to get to and from every event away from
-- home, drawn by the apps as a striped band before and after the event. Never
-- written to Google: drop-off and pick-up drive blocks stay the only travel
-- that's a real event. The apps work the bands out from what's cached on
-- calendar_events (drive_minutes, home to the event) and the three tables
-- here.

-- Each member's own choice of whether the bands show. No row is "on".
CREATE TABLE calendar_member_settings (
  user_id     uuid PRIMARY KEY DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE CASCADE,
  show_travel boolean NOT NULL DEFAULT true,
  updated_at  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE calendar_member_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Own settings" ON calendar_member_settings FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Travel time set by hand on an event, the family's (getting to a place takes
-- as long whoever's going): "None" (0) for the neighbours' house, 45 minutes
-- for a day the traffic will be bad. Nothing stored means the worked-out time.
--
-- scope 'event': target names one event as calendar_event_hides.target does,
-- its Google id when it has one, else its calendar_events row id.
-- scope 'series': target is the Google id of a repeating event's series, and
-- the time is every occurrence's. An occurrence's own row beats its series'.
-- No foreign key: the names outlive a re-sync, and a row whose event has gone
-- is harmless.
CREATE TABLE calendar_event_travel (
  scope            text NOT NULL CHECK (scope IN ('event', 'series')),
  target           text NOT NULL,
  minutes          integer NOT NULL CHECK (minutes BETWEEN 0 AND 600),
  updated_by_email text,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (scope, target)
);

ALTER TABLE calendar_event_travel ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Family" ON calendar_event_travel FOR ALL
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));

-- The drive straight from one place to another, for one person's two events
-- too close together to go home in between (lunch downtown, then a meeting
-- nearby). Worked out by the sync tick (drive-time.ts refreshDriveLegs) for
-- the pairs coming up, by the events' locations as written (trimmed), and
-- read by the apps. minutes is null when no route was found. Only the
-- server writes.
CREATE TABLE calendar_drive_legs (
  from_location text NOT NULL,
  to_location   text NOT NULL,
  minutes       integer,
  calculated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (from_location, to_location)
);

ALTER TABLE calendar_drive_legs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Family reads" ON calendar_drive_legs FOR SELECT
  USING (EXISTS (SELECT 1 FROM family_members m WHERE m.user_id = auth.uid()));
