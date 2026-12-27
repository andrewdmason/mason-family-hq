import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { loadHouses } from "@/lib/tuttles/house-db";
import { readiness, READINESS_DAYS, type Range, type SectionReadiness } from "@/lib/tuttles/readiness";
import { loadEvidence, sectionsTaken } from "@/lib/tuttles/readiness-evidence";
import type { SectionLevel } from "@/lib/tuttles/sections";
import { loadSectionResults } from "@/lib/tuttles/sections-db";
import { bestShown, climb, estimateOf, firstStep, nextStep, shareOf, shownDays, workDone, type Stanines, type Step } from "@/lib/tuttles/stanine-steps";
import { addDays } from "@/lib/words/schedule";

type Admin = ReturnType<typeof createAdminClient>;

/** A section as it's sent: `now` and `days` are what's shown (stanine-steps.ts), and `real` the estimate behind them. */
export type ShownReadiness = SectionReadiness & { real: Range | null };

/**
 * How ready a kid is for each section, as it's shown. `theirs`: it's the kid
 * asking, which is when a step up is taken, so each is one they see; the
 * parents' look at it takes none.
 */
export async function loadShownReadiness(admin: Admin, userId: string, level: SectionLevel, today: string, theirs: boolean): Promise<ShownReadiness[]> {
  const [evidence, kept, houses] = await Promise.all([
    loadSectionResults(admin, userId, level).then((r) => loadEvidence(admin, userId, level, sectionsTaken(r))),
    admin.from("tuttles_stanine_steps").select("kind, day, low, high, share, work").eq("user_id", userId).eq("level", level).order("id"),
    loadHouses(admin, [userId]),
  ]);
  // (Without the steps there's still the estimate to show. Nothing's started over them, though.)
  if (kept.error) console.error("tuttles stanine steps:", kept.error.message);
  const days = Array.from({ length: READINESS_DAYS }, (_, i) => addDays(today, i - (READINESS_DAYS - 1)));

  return Promise.all(
    readiness(level, today, evidence).map(async ({ kind, now, days: each }) => {
      const steps = climb(((kept.data ?? []) as (Step & { kind: string })[]).filter((s) => s.kind === kind));
      const real = now && estimateOf(level, kind, now);
      const work = workDone(kind, evidence);
      const last = steps.at(-1);
      const step = last
        ? theirs ? nextStep(last, real, today, work) : null
        : firstStep(real, bestShown(houses.get(userId)?.json.feats, level, kind), today, work);
      if (step) {
        const saved = kept.error
          ? null
          : await admin.from("tuttles_stanine_steps").upsert(
              { user_id: userId, level, kind, ...step, real_low: now?.low ?? null, real_high: now?.high ?? null },
              { onConflict: "user_id,level,kind,low,high", ignoreDuplicates: true },
            );
        if (saved?.error) console.error("tuttles stanine steps:", saved.error.message);
        // One that couldn't be kept isn't shown, or it would be gone again the next time. (A start is all there is.)
        if (!last || (saved && !saved.error)) steps.push(step);
      }
      const shares = (s: Stanines): Range => ({ low: shareOf(level, kind, s.low), high: shareOf(level, kind, s.high) });
      const shown = steps.at(-1);
      return {
        kind,
        now: shown ? shares(shown) : null,
        days: shownDays(steps, each.map((d) => ({ day: d.day, ...estimateOf(level, kind, d) })), days).map((d) => ({ day: d.day, ...shares(d) })),
        real: now,
      };
    }),
  );
}
