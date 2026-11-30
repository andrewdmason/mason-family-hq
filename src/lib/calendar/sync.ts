// One-shot sync of every active source. Runs under the service role (the
// per-source sync helpers create their own admin client). Triggered on calendar
// load by the sync-trigger client component, and reusable by a cron/edge job
// later.

import { createAdminClient } from "@/lib/supabase/admin";
import { syncAllTeamsnapSources } from "./teamsnap-sync";
import { syncAllIcsSources } from "./ics-sync";
import { syncAllGoogleSources } from "./google-sync";
import { refreshDriveTimes } from "./drive-time";
import { refreshDriveLegs } from "./drive-legs";
import { deleteDriveEvent, reconcileAllDriveEvents } from "./drive-events";
import { syncSchoolDays } from "./school-days";
import { fillDutyDefaults } from "./duty-defaults";

export async function runCalendarSync(
  // The page-load trigger passes { teamsnapRsvp: false, materialize: false } to
  // skip the per-event RSVP fetch (a flood of TeamSnap calls that otherwise
  // competes with the first event the user opens) and to avoid writing to Google
  // on the frequent, concurrent page-load path. The cron and manual "Sync" button
  // run the full sync, which materializes events onto the kids' Google calendars.
  opts: { teamsnapRsvp?: boolean; materialize?: boolean } = {},
): Promise<{
  teamsnap: number;
  ics: number;
  google: number;
  driveTimes: number;
  driveBlocks: number;
}> {
  const materialize = opts.materialize !== false;
  const [ts, ics, google] = await Promise.all([
    syncAllTeamsnapSources({ syncRsvp: opts.teamsnapRsvp, materialize }).catch(
      () => ({ results: [] }),
    ),
    syncAllIcsSources({ materialize }).catch(() => ({ results: [] })),
    syncAllGoogleSources().catch(() => ({ results: [] })),
  ]);

  // Drive-time logistics, sequenced AFTER the source syncs so a moved or
  // relocated event gets a refreshed drive time and a re-patched drive block in
  // the same tick. Skipped on the page-load path along with materialization —
  // both write to Google.
  let driveTimes = 0;
  let driveBlocks = 0;
  if (materialize) {
    const admin = createAdminClient();
    const drive = await refreshDriveTimes(admin).catch(() => ({ calculated: 0 }));
    // Travel time's drives straight from one event to the next, from the
    // coordinates the pass above just left.
    await refreshDriveLegs(admin).catch((err) => {
      console.error(
        "[drive] legs failed:",
        err instanceof Error ? err.message : err,
      );
    });
    // School days roll forward, and the plan fills the days now inside its
    // window; a duty the plan took away loses its block here, the rest are
    // the sweep's below.
    await syncSchoolDays(admin)
      .then(async ({ removed }) => {
        for (const row of removed) await deleteDriveEvent(admin, row).catch(() => {});
      })
      .catch((err) => {
        console.error(
          "[drive] school days failed:",
          err instanceof Error ? err.message : err,
        );
      });
    // Weekly drop-off/pick-up choices fill in the days now inside their
    // window, so the sweep below puts those days' blocks on Google.
    await fillDutyDefaults(admin, { prune: true }).catch((err) => {
      console.error(
        "[drive] weekly fill failed:",
        err instanceof Error ? err.message : err,
      );
    });
    const blocks = await reconcileAllDriveEvents(admin).catch(() => ({
      reconciled: 0,
      errors: 0,
    }));
    driveTimes = drive.calculated;
    driveBlocks = blocks.reconciled;
  }

  return {
    teamsnap: ts.results.length,
    ics: ics.results.length,
    google: google.results.length,
    driveTimes,
    driveBlocks,
  };
}
