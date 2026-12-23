import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { dayIn } from "@/lib/tuttles/math";
import { loadAnswers } from "@/lib/tuttles/math-db";
import { firstMet, readiness, type SectionReadiness, type WordAsked } from "@/lib/tuttles/readiness";
import type { SectionLevel } from "@/lib/tuttles/sections";
import { loadSectionResults } from "@/lib/tuttles/sections-db";
import { wordsFor } from "@/lib/words/content";
import { WORDS_TZ } from "@/lib/words/day";

type Admin = ReturnType<typeof createAdminClient>;

/** How ready a kid is for each section (readiness.ts), from everything they've practiced on every device. */
export async function loadReadiness(admin: Admin, userId: string, level: SectionLevel, today: string): Promise<SectionReadiness[]> {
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
  return readiness(level, today, {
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
  });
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
