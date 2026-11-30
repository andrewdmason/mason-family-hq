# Calendar: School

School is set up once, in Settings, and changed a day at a time from an icon
in the day's header. The calendar shows only the drop-off and pick-up blocks,
not the school day itself.

This replaces the two "School" Google series set up with weekly drives
(PR 687) on 2026-11-29. Andrew found those too much clicking (the kids are one
school run), didn't want a School bar every day, and wanted one place to
manage it. The decisions are his, from the same day; see the memory note
`calendar-school-spec`.

## Decided

1. **App-only.** School lives in the app. Nothing goes on the kids' Google
   calendars. The app still knows when they're at school, for conflicts.
2. **One School, both kids** (Oscar and Sebastian for now): one address, hours
   for each weekday, one weekly plan. The data is "a School with kids", so a
   second one can come later.
3. **Days off** are a list in settings: ranges ("Winter break, Dec 21 –
   Jan 1") and single days. "No school" in a day's popover adds to it. A day
   off shows the school icon struck through and "No school", and has no drive
   blocks.
4. **Who drives:** Andrew, Jenny, a caregiver, or not needed, in the weekly
   plan and on any day.
5. **A school drive block, clicked,** opens that day's School popover with
   its row picked out, not the usual event card. No one-click swap.
6. **One kid different:** each row of the popover (drop-off, pick-up) has
   **Split**, for a time and driver per kid, and **Join**. A changed time
   changes when that kid counts as at school. The header icon has a dot when
   a day differs from the plan.
7. **"Every Monday"** (PR 687) stays for other repeating events. School
   doesn't use it.
8. **Settings:** a School tab in the Mac Settings window (⌘,): address, kids,
   hours per weekday, first and last day of school, days off, the weekly
   plan. Each day's popover has **School settings…**.
9. **Mac in this PR.** The iPhone's day card follows.
10. **Seeded from the current setup.** The School tab starts filled in from
    the two School series and their weekly choices. Saving it the first time
    deletes the two series. The drive blocks already on Google move to the new
    school days instead of being deleted and made again.

## How it works

**Model** (`supabase/migrations/00237_calendar_school.sql`):

- `calendar_schools`: `name`, `location`, `member_emails` (the kids),
  `first_day` / `last_day` (the school year, both optional), `hours` (by
  weekday 1–7: start and end, "08:00"), `plan` (by weekday and duty: the same
  state a duty has), `days_off` (`[{first, last, label}]`). RLS as for
  duties: members read, parents change.
- `calendar_events.school_id`, `school_day` (the date), `school_times_own`
  (the day's times were changed by hand). One row per kid per school day,
  `source_type` manual, never written to Google: the server makes them from
  the settings. Unique on (`school_id`, `member_email`, `school_day`).

Because each school day is an ordinary (hidden) kid's event, everything that
already works on events keeps working: drive blocks, the two kids'
blocks combining into one run, drive times from the address, conflicts.

**Server** (`src/lib/calendar/school.ts`):

- **School days.** From today through the last day of school (or 180 days
  when there's none), a row per kid per day the school is open: in the year,
  with hours that weekday, not a day off. A day that stops being one (a new
  day off, a kid taken off) is cancelled, which takes its drive blocks off
  Google. Times follow the hours unless set by hand for that day.
- **The plan fills the next two weeks** as `from_default` duty rows, as the
  weekly drives do; a day's own choice is left alone. A plan change rewrites
  the following days. Runs on save, on a day change, and in each sync before
  the drive sweep.
- **A day's change** (`setSchoolDay`): drivers, times or day off, for one kid
  or all of them. Back to what the plan says means following it again.
- **First save** (`retire`): the old series' days hand their drivers (and so
  their drive blocks) to the new school days, then the series are deleted.
- `setDuty` with null on a school day goes back to the plan, as it does for
  weekly drives.
- API actions `school-save` and `school-day`. The website's grid leaves
  school days out (no School on the web yet).

**Mac:**

- `Shared/School.swift`: the settings model, which days are school days, the
  plan for a day, how a day stands (joined or split, differs or not), and the
  seed from the old series. Tests in `CalendarRulesTests`.
- The board keeps school days for conflicts and drive colors, but no view
  draws them.
- Settings becomes two tabs, General and School.
- The day header's school icon and its popover; a school drive block opens
  the same popover.

## Later

- The iPhone: the header icon and the day's card as a sheet (fast follow).
- The website and the agent's tools learning about School.
- A second school.
