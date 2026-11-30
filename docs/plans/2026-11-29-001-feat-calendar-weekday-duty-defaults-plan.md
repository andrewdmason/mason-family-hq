# Calendar: drop-off and pick-up that repeat every week

On a repeating kid event, a parent can say "Mondays I drop off" once and have
it apply to every Monday. One day can still differ ("I'll get him Thursday"),
and that day wins over the weekly choice.

This came out of the idea of a school feature (2026-11-29). School is the main
use: a repeating "School" event on each kid's calendar, with the weekly plan
for who drives. But it works for any repeating kid event that needs a drive
(piano, tutoring, swim), so there is no separate "school" concept in this
build.

Andrew asked for this plan on 2026-11-29. The choices below are the ones
as built with his go-ahead on 2026-11-29 ("build with defaults"); the ones he may still want to change are under
**Questions for Andrew**.

## Decided

1. **What it attaches to.** A weekly choice belongs to a repeating series
   made in Google or Family HQ (`google_recurring_event_id`), one per weekday
   and duty: "School (Oscar), Mondays, drop-off: Andrew". The choice is any
   state a single day can have today: a parent, a caregiver, or N/A (bus,
   carpool, walks).
2. **Which events can have one.** The same ones that can have a drop-off or
   pick-up today: a kid's timed event, away from home. TeamSnap and school
   feed events don't repeat in the app (each day arrives on its own), so they
   aren't covered. See **Later**.
3. **One day differs.** Picking someone on one day changes only that day, as
   it does now. That day keeps its own choice even when the weekly one
   changes later.
4. **Setting the weekly choice.** After picking someone on a day of a
   repeating event, the drop-off or pick-up row offers **Every Monday**
   (the weekday of that day). Tapping it makes the pick the weekly choice,
   and every Monday with nothing set takes it. Mondays already set by hand
   stay as they are.
5. **What the card shows.**
   - A day following the weekly choice says so under the row: "Every Monday".
   - A day that differs says "Just this Monday · every Monday is Jenny", with
     **Back to every Monday**.
   - The weekly choice can be cleared from any day ("Stop every Monday"),
     which leaves days set by hand alone.
6. **How far ahead it fills in.** Drive blocks land on Google two weeks
   ahead, so parents' calendars don't fill with months of school runs. The
   apps show the weekly choice on every future day straight away; only the
   drive block waits until the day is within two weeks.
7. **Platforms.** Mac first, then iPhone. The web card and the agent's
   `set_duty` tool get it with the server work, since they're small.

## Model

`supabase/migrations/00236_calendar_duty_defaults.sql`:

- **`calendar_duty_defaults`**
  - `series_id` (the Google series id), `member_email` (the kid),
    `weekday` (1 = Monday … 7 = Sunday, in the family's time zone), `duty`
    (`dropoff` or `pickup`).
  - The choice: `assignee_email` (FK to `family_members`, cascades like
    `event_duty_assignments`), `is_na`, `caregiver`, with the same "at most
    one" checks as 00135 and 00142.
  - `created_by_email`, `created_at`, `updated_at`.
  - Unique on (`series_id`, `weekday`, `duty`).
  - RLS: every member reads; parents and owners change, as with duties.
- **`event_duty_assignments.from_default`** (boolean, default false): the row
  was filled in from a weekly choice, not set by hand. Rows set by hand are
  never touched by the weekly choice.

Writes go through the web API, like duties today, because they can create and
move drive blocks on Google.

## Rules

Server, in a new `src/lib/calendar/duty-defaults.ts`:

- **Filling in.** For each weekly choice, every day of its series within the
  next 14 days (`DEFAULT_FILL_DAYS`) whose weekday matches and that has no
  duty row gets one, with `from_default = true`. It runs:
  - right after a weekly choice is set or changed, for that series;
  - in `runCalendarSync` (`src/lib/calendar/sync.ts`) just before
    `reconcileAllDriveEvents`, so new days roll in as the window moves and
    their drive blocks are made in the same pass.
- **Changing the weekly choice** rewrites the `from_default` rows of that
  series and weekday to the new choice, then reconciles their drive blocks.
  Rows set by hand stay.
- **Clearing the weekly choice** deletes its `from_default` rows (their drive
  blocks come off Google through the usual reconcile) and the default itself.
- **Back to every Monday** deletes the day's own row and fills it in from the
  default again.
- **The weekday of a day** is its start in America/Los_Angeles, not the
  series' original day, so a Monday moved to Tuesday follows Tuesday's
  choice.
- **When the series ends.** `stopRepeating` and deleting the whole series
  delete its defaults. The sweep also drops defaults whose series has no
  rows left.
- **Guards** are the same as `setDuty`: a kid's timed event, not at home,
  only a parent can be assigned.

API:

- `src/app/(calendar)/calendar/api/[action]/route.ts` gets a `duty-weekly`
  action: `{ id, duty, state }`, where `id` is any day of the series and
  `state` follows `DutyState` (null stops the weekly choice).
- **Back to every Monday** is the existing `duty` action with null: on a day
  that has a weekly choice, clearing it puts the day back to following. The
  apps also send null when a day is set to exactly what the weekly choice
  says, so it keeps following later changes.
- The agent's `set_duty` tool (`src/app/api/agent/mcp/tools.ts` and
  `src/app/api/agent/calendar/events/[id]/duty/route.ts`) gets
  `every_weekday: boolean`.

Apps, in `ios/Calendar/Shared/CalendarRules.swift`, tested in
`Calendar/Tests/CalendarRulesTests.swift`:

- `CalendarStore` fetches `calendar_duty_defaults` alongside
  `event_duty_assignments` (and reads `from_default`).
- **The day's duty** is its own row if there is one, else the weekly choice
  for its series and weekday, else unset. Everything that reads duties
  (card, grid drive arrows, rundown, applet, conflicts) goes through this, so
  a day three weeks out already shows "Andrew" even though its drive block
  isn't on Google yet.
- **Following or differing** (for the card's caption): own row with
  `from_default`, or no row → following; own row set by hand that matches
  the weekly choice → following; otherwise differing.

Mac card (`ios/Calendar/Mac/EventCardMac.swift`, the duty rows around line
928):

- The caption and buttons from **Decided** 4 and 5, shown only on a
  repeating event's days.
- These save straight away, separate from the card's "All Events / This Event
  Only" question, which stays about the event's own fields.
- Optimistic, like duties today: the store applies the weekly choice to every
  loaded day of the series at once and rolls back if the server says no.

## Build order

1. Migration, `duty-defaults.ts`, the API actions, the sync step, and the
   agent tool.
2. Shared Swift rules and store, with tests.
3. The Mac card.
4. The iPhone card (`ios/Calendar/iPhone/EventCard.swift`, around line 858),
   then the web card (`src/components/calendar/calendar-client.tsx`).

## Later

- **No-school days.** When a school feed has a no-school day (guessed from
  the title, and confirmed: "Looks like no school Friday — skip?"), that
  kid's school day is skipped and no drive blocks are made. Early-release
  days move pick-up.
- **TeamSnap rules.** A weekly choice for a team rather than a series, matched
  by weekday and roughly the time, with "filled in by your Tuesday rule" on
  each day it touches.
- **A week's plan at a glance**: every weekly choice for every kid on one
  screen, to hand days back and forth without opening each event.
- **A school setup** (school, hours per weekday, term dates) that makes the
  school events. Only if a hand-made repeating event turns out to be a pain.

## Questions for Andrew

1. **Two weeks ahead** for drive blocks on Google: right, or longer (the
   current sweep looks 60 days ahead) or shorter?
2. **Every Monday, one weekday at a time.** Setting a Mon–Fri school week to
   the same parent takes five taps. Should there also be **Every school day**
   (every weekday the series runs) next to **Every Monday**?
3. **Days already set by hand.** Making Mondays a weekly choice leaves any
   Monday you'd already set by hand as it was. Should it instead offer to
   bring those into line too ("3 Mondays are set to Jenny — change them?")?
