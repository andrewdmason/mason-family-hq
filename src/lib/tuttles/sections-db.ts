import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { dayIn } from "@/lib/tuttles/math";
import type { Evidence } from "@/lib/tuttles/readiness";
import { loadEvidence } from "@/lib/tuttles/readiness-evidence";
import lower from "@/lib/tuttles/sections-content/lower.json";
import middle from "@/lib/tuttles/sections-content/middle.json";
import {
  ASKED_FOR,
  passageIds,
  readingSection,
  readingSections,
  rushed,
  sectionPlan,
  storedSection,
  type PlanSlot,
  type Section,
  type SectionLevel,
  type SectionResult,
  type StoredPassage,
  type StoredSection,
} from "@/lib/tuttles/sections";
import { sectionLevels } from "@/lib/tuttles/stanine-steps";
import { PLAN_END, inPlan, isDayOff } from "@/lib/tuttles/study-plan";
import { WORDS_TZ, wordsToday } from "@/lib/words/day";
import { addDays, daysBetween } from "@/lib/words/schedule";

// Practice sections' reading of the database: every section there is at a
// level, and one kid's order through them (src/lib/tuttles/sections.ts,
// supabase/migrations/00260_tuttles_sections.sql).

/** The ones written for Tuttles (scripts/sections/build-original.mts), taken after any loaded from a book. */
const ORIGINAL: Record<SectionLevel, StoredSection[]> = { lower: lower as StoredSection[], middle: middle as StoredSection[] };

type Admin = ReturnType<typeof createAdminClient>;

export type SectionBank = { level: SectionLevel; stored: StoredSection[]; passages: StoredPassage[] };

export async function loadBank(admin: Admin, level: SectionLevel): Promise<SectionBank> {
  const [stored, passages] = await Promise.all([
    admin.from("tuttles_sections").select("id, level, kind, section").eq("level", level).order("position"),
    admin.from("tuttles_reading_passages").select("passage").eq("level", level).order("position"),
  ]);
  if (stored.error) throw new Error(stored.error.message);
  if (passages.error) throw new Error(passages.error.message);
  return {
    level,
    stored: [...((stored.data ?? []) as StoredSection[]), ...ORIGINAL[level]],
    passages: (passages.data ?? []).map((r) => r.passage as StoredPassage),
  };
}

/** A section by its id, with its questions. Null when the bank hasn't got it any more. */
export function sectionOf(bank: SectionBank, id: string): Section | null {
  if (passageIds(id).length > 0) return readingSection(id, bank.level, bank.passages);
  const row = bank.stored.find((s) => s.id === id);
  return row ? storedSection(row) : null;
}

type ResultRow = {
  section: string;
  level: SectionLevel;
  kind: SectionResult["kind"];
  picked: number[];
  retried: number[];
  question_ms: number[];
  late: number[];
  correct: number;
  in_time: number;
  total: number;
  ms: number;
  done_at: string;
  reviewed: number[];
};

export async function loadSectionResults(admin: Admin, userId: string, level: SectionLevel): Promise<SectionResult[]> {
  const { data, error } = await admin
    .from("tuttles_section_results")
    .select("section, level, kind, picked, retried, question_ms, late, correct, in_time, total, ms, done_at, reviewed")
    .eq("user_id", userId)
    .eq("level", level)
    .order("done_at");
  if (error) throw new Error(error.message);
  return ((data ?? []) as ResultRow[]).map(({ question_ms, in_time, done_at, ...r }) => ({
    ...r,
    questionMs: question_ms,
    inTime: in_time,
    // Whole seconds: the app's date reader doesn't take fractions.
    at: new Date(done_at).toISOString().replace(/\.\d+Z$/, "Z"),
  }));
}

/**
 * What a kid has done and what's still to come, the next one first: one for
 * each day of studying left. Today's goes by how they stood when the day
 * began, so it stays the same all day whatever else they practice.
 */
export async function loadPlan(admin: Admin, userId: string, bank: SectionBank): Promise<{ results: SectionResult[]; plan: PlanSlot[] }> {
  const results = await loadSectionResults(admin, userId, bank.level);
  const [readings, evidence] = await Promise.all([
    admin.from("tuttles_reading_results").select("passage").eq("user_id", userId).eq("level", bank.level),
    loadEvidence(admin, userId, bank.level, results.flatMap((r) => triedOn(r, bank) ?? [])),
  ]);
  if (readings.error) throw new Error(readings.error.message);
  // Read already: in Reading's own practice, or in a section.
  const read = new Set([...(readings.data ?? []).map((r) => r.passage as string), ...results.flatMap((r) => passageIds(r.section))]);
  const ofKind = (kind: StoredSection["kind"]) => bank.stored.filter((s) => s.kind === kind).map((s) => s.id);
  const today = wordsToday(), dayOf = dayIn(WORDS_TZ);
  const done = results.map((r) => ({ section: r.section, kind: r.kind, day: dayOf(r.at) }));
  const doneToday = done.some((d) => d.day === today);
  const days = Array.from({ length: Math.max(0, daysBetween(today, PLAN_END) + 1) }, (_, i) => addDays(today, i)).filter(
    (d) => inPlan(d) && !isDayOff(bank.level, d) && !(d === today && doneToday),
  );
  const plan = sectionPlan(
    done,
    {
      verbal: ofKind("verbal"),
      quantitative: ofKind("quantitative"),
      math: ofKind("math"),
      reading: readingSections(bank.level, bank.passages.map((p) => p.id), read),
    },
    sectionLevels(bank.level, doneToday ? today : addDays(today, -1), evidence),
    days,
    ASKED_FOR[bank.level],
  );
  return { results, plan };
}

/** A section taken, short of the questions raced through: those say how hard they tried, not what they need help with. */
function triedOn(r: SectionResult, bank: SectionBank): Evidence["sections"][number] | null {
  const section = sectionOf(bank, r.section);
  const quick = section ? rushed(r, section) : [];
  const right = quick.filter((i) => r.picked[i] === section!.questions[i].answer && !r.late.includes(i)).length;
  const of = r.total - quick.length;
  return of > 0 ? { kind: r.kind, day: dayIn(WORDS_TZ)(r.at), right: r.inTime - right, of } : null;
}
