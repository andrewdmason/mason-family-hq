import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { dayIn } from "@/lib/tuttles/math";
import { loadAnswers } from "@/lib/tuttles/math-db";
import { loadHouses } from "@/lib/tuttles/house-db";
import { firstMet, readiness, READINESS_DAYS, type Evidence, type Range, type SectionReadiness, type WordAsked } from "@/lib/tuttles/readiness";
import type { SectionLevel } from "@/lib/tuttles/sections";
import { loadSectionResults } from "@/lib/tuttles/sections-db";
import { bestShown, climb, estimateOf, firstStep, nextStep, shareOf, shownDays, workDone, type Stanines, type Step } from "@/lib/tuttles/stanine-steps";
import { wordsFor } from "@/lib/words/content";
import { WORDS_TZ } from "@/lib/words/day";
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
    loadEvidence(admin, userId, level),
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

/** Everything a kid has practiced on every device, for readiness.ts. */
async function loadEvidence(admin: Admin, userId: string, level: SectionLevel): Promise<Evidence> {
  const [sections, readings, math, words] = await Promise.all([
    loadSectionResults(admin, userId, level),
    admin.from("tuttles_reading_results").select("done_at, correct, total").eq("user_id", userId).eq("level", level),
    loadAnswers(admin, userId),
    loadWordsAsked(admin, userId, level),
  ]);
  if (readings.error) throw new Error(readings.error.message);
  const dayOf = dayIn(WORDS_TZ);
  // The game's questions are one level's or the other's by their id: "L-0001".
  const own = level === "lower" ? "L-" : "M-";
  return {
    sections: sections.map((s) => ({ kind: s.kind, day: dayOf(s.at), right: s.inTime, of: s.total })),
    readings: (readings.data ?? []).map((r) => ({ day: dayOf(r.done_at), right: r.correct, of: r.total })),
    math: firstMet(math.filter((a) => a.question.startsWith(own))).map((a) => ({
      kind: a.section === "qr" ? "quantitative" : "math",
      day: dayOf(a.at),
      right: a.correct ? 1 : 0,
      of: 1,
    })),
    words,
    bank: wordsFor(level).length,
  };
}

/** Every time a word was asked, the oldest first; not the word parts, which the test doesn't ask. */
async function loadWordsAsked(admin: Admin, userId: string, level: SectionLevel): Promise<WordAsked[]> {
  const out: WordAsked[] = [];
  const dayOf = dayIn(WORDS_TZ);
  for (let from = 0; ; from += 1000) {
    const { data, error } = await admin
      .from("words_answers")
      .select("item, result, created_at")
      .eq("user_id", userId)
      .eq("level", level)
      .like("item", "w:%")
      .order("created_at")
      .order("id")
      .range(from, from + 999);
    if (error) throw new Error(error.message);
    for (const a of data ?? []) out.push({ item: a.item, day: dayOf(a.created_at), right: a.result === "correct", dontKnow: a.result === "dontknow" });
    if (!data || data.length < 1000) break;
  }
  return out;
}
