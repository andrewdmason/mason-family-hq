import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { parseKnown } from "@/lib/tuttles/formulas";
import { dayIn } from "@/lib/tuttles/math";
import { DAYS_BACK, checkKey, msByDay, studyDays, type StudyDay, type StudyLevel } from "@/lib/tuttles/study-plan";
import { WORDS_TZ } from "@/lib/words/day";
import { addDays } from "@/lib/words/schedule";

/** A kid's days around today: what's asked (study-plan.ts), and what's done of it on every device. */
export async function loadStudyDays(admin: ReturnType<typeof createAdminClient>, userId: string, level: StudyLevel, today: string): Promise<StudyDay[]> {
  const from = addDays(today, -DAYS_BACK);
  const [vocab, formulas, mastery, readings, checks] = await Promise.all([
    admin.from("words_sessions").select("day, elapsed_ms").eq("user_id", userId).eq("level", level).gte("day", from),
    admin.from("tuttles_formula_days").select("day, ms, answered, done").eq("user_id", userId).gte("day", from),
    admin.from("tuttles_formula_known").select("known").eq("user_id", userId).maybeSingle(),
    // (Kept by the moment: from a day early, and put on the family's day below.)
    admin.from("tuttles_reading_results").select("done_at").eq("user_id", userId).gte("done_at", `${addDays(from, -1)}T00:00:00Z`),
    admin.from("tuttles_study_checks").select("day, item").eq("user_id", userId).gte("day", from),
  ]);
  const failed = vocab.error ?? formulas.error ?? mastery.error ?? readings.error ?? checks.error;
  if (failed) throw new Error(failed.message);
  const dayOf = dayIn(WORDS_TZ);
  const passages = new Map<string, number>();
  for (const r of readings.data ?? []) passages.set(dayOf(r.done_at), (passages.get(dayOf(r.done_at)) ?? 0) + 1);
  return studyDays(level, today, {
    vocabMs: msByDay((vocab.data ?? []).map((s) => ({ day: s.day, ms: s.elapsed_ms }))),
    formulas: { today, known: parseKnown(mastery.data?.known), days: formulas.data ?? [] },
    passages,
    checks: new Set((checks.data ?? []).map((c) => checkKey(c.day, c.item))),
  });
}
