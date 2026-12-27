import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { dayIn } from "@/lib/tuttles/math";
import { loadAnswers } from "@/lib/tuttles/math-db";
import { firstMet, type Evidence, type WordAsked } from "@/lib/tuttles/readiness";
import type { SectionLevel, SectionResult } from "@/lib/tuttles/sections";
import { wordsFor } from "@/lib/words/content";
import { WORDS_TZ } from "@/lib/words/day";

// What readiness.ts goes by, read from the database: for the likely stanines
// (readiness-db.ts) and for which section comes next (sections-db.ts).

type Admin = ReturnType<typeof createAdminClient>;

/** Practice sections taken, as evidence. */
export function sectionsTaken(results: SectionResult[]): Evidence["sections"] {
  const dayOf = dayIn(WORDS_TZ);
  return results.map((s) => ({ kind: s.kind, day: dayOf(s.at), right: s.inTime, of: s.total }));
}

/** Everything a kid has practiced on every device, for readiness.ts, with the sections they've taken. */
export async function loadEvidence(admin: Admin, userId: string, level: SectionLevel, sections: Evidence["sections"]): Promise<Evidence> {
  const [readings, math, words] = await Promise.all([
    admin.from("tuttles_reading_results").select("done_at, correct, total").eq("user_id", userId).eq("level", level),
    loadAnswers(admin, userId),
    loadWordsAsked(admin, userId, level),
  ]);
  if (readings.error) throw new Error(readings.error.message);
  const dayOf = dayIn(WORDS_TZ);
  // The game's questions are one level's or the other's by their id: "L-0001".
  const own = level === "lower" ? "L-" : "M-";
  return {
    sections,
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
