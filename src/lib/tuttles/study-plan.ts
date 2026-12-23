// What each kid has to do each day to be ready for the ISEE: the Today screen
// Tuttles opens on (/tuttles/api/today), and the same thing for both kids at
// the top of the Parent Dashboard. The app draws whatever is sent, so changing
// what's asked of them, or giving a day off, is a change to this file and a
// deploy: no new app.
//
// Pure functions over plain data, so they run in a script
// (scripts/verify-tuttles-study-plan.mts); the reading is in study-plan-db.ts.

import { FORMULAS_BY_MASTERY, FORMULAS_MOST, FORMULAS_OLD_GOAL_MS, formulaToday, type FormulasKnown } from "@/lib/tuttles/formulas";
import { TEST_DATE, addDays, daysBetween } from "@/lib/words/schedule";

export type StudyLevel = "lower" | "middle";

/** The first day of it. Days before it were never asked for, so they aren't shown as missed. */
export const PLAN_START = "2026-12-23";
/** The last day to study: the day before the test. */
export const PLAN_END = addDays(TEST_DATE, -1);

/**
 * Days off, for travel and the like. `both`, or one kid by level (Oscar is
 * lower, Sebastian is middle). The practice sections wait: a day off moves
 * the rest of the order along rather than skipping one.
 */
export const DAYS_OFF: { both: string[] } & Record<StudyLevel, string[]> = {
  both: [],
  lower: [],
  middle: [],
};

/** Minutes a day, by level. (Formulas ask for a number of questions instead, fewer as they're mastered: formulaToday in formulas.ts.) A change goes on as a new line with the day it starts, so the days before stay as they were asked. */
const MINUTES: { from: string; lower: Minutes; middle: Minutes }[] = [
  { from: PLAN_START, lower: { vocab: 10 }, middle: { vocab: 10 } },
];
type Minutes = { vocab: number };

export type Section = "verbal" | "quantitative" | "reading" | "math";

/** The order the sections are taken in, one a day, over and over: the test's own. */
export const SECTION_ORDER: Section[] = ["verbal", "quantitative", "reading", "math"];

/** Each section as the real test has it: questions, and minutes to do them in. */
const SECTIONS: Record<Section, { name: string } & Record<StudyLevel, { questions: number; minutes: number }>> = {
  verbal: { name: "Verbal Reasoning", lower: { questions: 34, minutes: 20 }, middle: { questions: 40, minutes: 20 } },
  quantitative: { name: "Quantitative Reasoning", lower: { questions: 38, minutes: 35 }, middle: { questions: 37, minutes: 35 } },
  reading: { name: "Reading Comprehension", lower: { questions: 25, minutes: 25 }, middle: { questions: 36, minutes: 35 } },
  math: { name: "Mathematics Achievement", lower: { questions: 30, minutes: 30 }, middle: { questions: 47, minutes: 40 } },
};

/** Reading passages in a whole section: the ones in the app are taken one at a time, so a section is this many of them. */
export const READING_PASSAGES: Record<StudyLevel, number> = { lower: 5, middle: 6 };

/** One thing to do on a day, and how much of it is done. */
export type StudyItem = {
  /** What it's checked off by; the same every day. */
  id: string;
  /** Where the app goes for it: a kind it doesn't know has nowhere to go and is only listed. */
  kind: "vocab" | "formulas" | "reading" | "section";
  title: string;
  /** A line under the title; empty for none. */
  detail: string;
  /** "ms" is time spent; "count" is a number of them. */
  unit: "ms" | "count";
  goal: number;
  amount: number;
  met: boolean;
  /** Done somewhere the app can't see, so the kid checks it off. */
  byHand: boolean;
};

export type StudyDay = { day: string; off: boolean; items: StudyItem[] };

/** What's been done, as the database has it. */
export type StudyDone = {
  /** Time on Vocab, by day. */
  vocabMs: Map<string, number>;
  formulas: FormulasDone;
  /** Reading passages finished in the app, by day. */
  passages: Map<string, number>;
  /** Things checked off by hand, as "2026-12-23 section". */
  checks: Set<string>;
};

/** Formulas: how well each is known now, which is what today's amount comes from, and the days gone by. */
export type FormulasDone = { today: string; known: FormulasKnown; days: { day: string; ms: number; answered: number; done: boolean }[] };

export const checkKey = (day: string, item: string) => `${day} ${item}`;

export function isDayOff(level: StudyLevel, day: string, off = DAYS_OFF): boolean {
  return off.both.includes(day) || off[level].includes(day);
}

export const inPlan = (day: string) => day >= PLAN_START && day <= PLAN_END;

/** The section for a day: the next in the order for every day studied before it. */
export function sectionFor(level: StudyLevel, day: string, off = DAYS_OFF): Section {
  const before = Array.from({ length: Math.max(0, daysBetween(PLAN_START, day)) }, (_, i) => addDays(PLAN_START, i));
  return SECTION_ORDER[before.filter((d) => !isDayOff(level, d, off)).length % SECTION_ORDER.length];
}

/** What a day asks of a kid, and how far they've got. Nothing on a day off, or outside the plan. */
export function studyDay(level: StudyLevel, day: string, done: StudyDone, off = DAYS_OFF): StudyDay {
  if (!inPlan(day)) return { day, off: false, items: [] };
  if (isDayOff(level, day, off)) return { day, off: true, items: [] };
  const minutes = MINUTES.filter((m) => m.from <= day).at(-1)![level];
  return {
    day,
    off: false,
    items: [
      timed("vocab", "Vocab", minutes.vocab, done.vocabMs.get(day) ?? 0),
      formulasItem(level, day, done.formulas),
      sectionItem(level, day, done, off),
      // (No minutes of something: not asked for that day.)
    ].filter((i) => i.goal > 0),
  };
}

function timed(kind: "vocab", title: string, minutes: number, amount: number): StudyItem {
  const goal = minutes * 60_000;
  return { id: kind, kind, title, detail: "", unit: "ms", goal, amount, met: amount >= goal, byHand: false };
}

/** The day's formulas, in questions. What a day gone by asked isn't kept, only whether it was all done. */
function formulasItem(level: StudyLevel, day: string, { today, known, days }: FormulasDone): StudyItem {
  const rows = days.filter((r) => r.day === day);
  const wasMet = rows.some((r) => r.done) || (day < FORMULAS_BY_MASTERY && rows.reduce((n, r) => n + r.ms, 0) >= FORMULAS_OLD_GOAL_MS);
  const answered = rows.reduce((n, r) => n + r.answered, 0);
  const now = day >= today ? formulaToday(level, known, day) : { done: Math.min(answered, FORMULAS_MOST - 1), total: FORMULAS_MOST };
  const met = wasMet || now.done >= now.total;
  const minutes = Math.ceil((now.total * FORMULA_SECONDS) / 60);
  return {
    id: "formulas",
    kind: "formulas",
    title: "Formulas",
    detail: `About ${minutes} minute${minutes === 1 ? "" : "s"}. It gets shorter as you master them.`,
    unit: "count",
    goal: now.total,
    amount: met ? now.total : now.done,
    met,
    byHand: false,
  };
}

/** About how long a formula question takes (FormulaRules.secondsEach). */
const FORMULA_SECONDS = 20;

/** The day's practice section: Reading is in the app and counts itself; the others are on Test Innovators, checked off by hand. */
function sectionItem(level: StudyLevel, day: string, done: StudyDone, off: typeof DAYS_OFF): StudyItem {
  const which = sectionFor(level, day, off);
  const { name, [level]: { questions, minutes } } = SECTIONS[which];
  const base = { id: "section", title: `${name} section`, unit: "count" as const };
  if (which === "reading") {
    const goal = READING_PASSAGES[level];
    const amount = done.passages.get(day) ?? 0;
    return { ...base, kind: "reading", detail: `${goal} passages, here in Tuttles. The test gives you ${minutes} minutes for them.`, goal, amount, met: amount >= goal, byHand: false };
  }
  const met = done.checks.has(checkKey(day, "section"));
  return { ...base, kind: "section", detail: `On Test Innovators: ${questions} questions in ${minutes} minutes.`, goal: 1, amount: met ? 1 : 0, met, byHand: true };
}

/** How many days back and ahead are sent: the week behind to look at, and enough ahead for a device that's offline. */
export const DAYS_BACK = 6;
export const DAYS_AHEAD = 7;

/** The days around today, oldest first; only today's and earlier can have anything done. */
export function studyDays(level: StudyLevel, today: string, done: StudyDone, off = DAYS_OFF): StudyDay[] {
  return Array.from({ length: DAYS_BACK + 1 + DAYS_AHEAD }, (_, i) => studyDay(level, addDays(today, i - DAYS_BACK), done, off));
}

/** Milliseconds by day, over every session or device. */
export function msByDay(rows: { day: string; ms: number }[]): Map<string, number> {
  const out = new Map<string, number>();
  for (const r of rows) out.set(r.day, (out.get(r.day) ?? 0) + r.ms);
  return out;
}

/** `{ day, item, done }`: something checked off, or unchecked. Only what that day asks to be, today or in the week before. */
export function parseCheck(body: unknown, level: StudyLevel, today: string): { day: string; item: string; done: boolean } | { error: string } {
  if (typeof body !== "object" || body === null) return { error: "the body must be a JSON object" };
  const { day, item, done } = body as Record<string, unknown>;
  if (typeof day !== "string" || typeof item !== "string" || typeof done !== "boolean") return { error: "day, item and done are needed" };
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || day > today || day < addDays(today, -DAYS_BACK)) return { error: "that day can't be changed" };
  const nothing: StudyDone = { vocabMs: new Map(), formulas: { today, known: {}, days: [] }, passages: new Map(), checks: new Set() };
  if (!studyDay(level, day, nothing).items.some((i) => i.id === item && i.byHand)) return { error: "that isn't something to check off" };
  return { day, item, done };
}
