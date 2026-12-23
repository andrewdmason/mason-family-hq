-- How many right answers of Times Tables a day asked for, kept from the first
-- time that day is heard of: what's asked shrinks as the facts are learned
-- (timesGoal in src/lib/tuttles/times.ts), and a day that's been done mustn't
-- come undone because a fact slipped later on. Null for a day from before it
-- was asked for; 0 for one that asked nothing.
ALTER TABLE tuttles_times_days ADD COLUMN IF NOT EXISTS goal integer CHECK (goal >= 0);
