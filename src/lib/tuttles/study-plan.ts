// What each kid has to do each day to be ready for the ISEE: the Today screen
// Tuttles opens on (/tuttles/api/today), and the same thing for both kids at
// the top of the Parent Dashboard. The app draws whatever is sent, so changing
// what's asked of them, or giving a day off, is a change to this file and a
// deploy: no new app.
//
// Pure functions over plain data, so they run in a script
// (scripts/verify-tuttles-study-plan.mts); the reading is in study-plan-db.ts.

import { FORMULAS_BY_MASTERY, FORMULAS_MOST, FORMULAS_OLD_GOAL_MS, formulaToday, type FormulasKnown } from "@/lib/tuttles/formulas";
import { SECTION_FORMAT, type SectionKind } from "@/lib/tuttles/sections";
import { TIMES_START, timesDay, timesGoal, type TimesDayRow, type TimesFacts } from "@/lib/tuttles/times";
import { DAY_QUESTIONS, REFRESHER_QUESTIONS, TEST_DATE, addDays, daysBetween } from "@/lib/words/schedule";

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

const ROUND: SectionKind[] = ["verbal", "quantitative", "reading", "math"];

const SECTION_NAMES: Record<SectionKind, string> = {
  verbal: "Verbal Reasoning",
  quantitative: "Quantitative Reasoning",
  reading: "Reading Comprehension",
  math: "Mathematics Achievement",
};

/** One thing to do on a day, and how much of it is done. */
export type StudyItem = {
  /** What it's checked off by; the same every day. */
  id: string;
  /** Where the app goes for it: a kind it doesn't know has nowhere to go and is only listed. */
  kind: "vocab" | "vocab2" | "refresher" | "formulas" | "times" | "reading" | "section";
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
  /** For a half of the day's Vocab: how many of its questions come before this one. */
  after?: number;
  /** How the day's practice section went, once it's been taken. */
  score?: { correct: number; total: number; rushed?: number };
};

export type StudyDay = { day: string; off: boolean; items: StudyItem[] };

/** What's been done, as the database has it. */
export type StudyDone = {
  /** Vocab, by day: the questions answered, how many the day asked for (fifty where it doesn't say), and whether that was the day done (dayDone in schedule.ts). */
  vocab: Map<string, { answered: number; goal?: number; done: boolean }>;
  /** Refreshers of mastered words, by day: how many answered. A day that isn't here has none. */
  refreshers?: Map<string, { answered: number; done: boolean }>;
  formulas: FormulasDone;
  /** Times Tables: how well each fact is known now, and the days gone by. */
  times: { facts: TimesFacts; days: TimesDayRow[] };
  sections: SectionsDone;
  /** Things checked off by hand, as "2026-12-23 section". */
  checks: Set<string>;
};

/**
 * Practice test sections: the one taken each day, with how many of its misses
 * the kid still has to go over (`left`, missesLeft in sections.ts) and how many
 * questions they raced through (`rushed`), and those still to come, the next one first (sectionPlan in sections.ts, the same order
 * Practice Tests goes by). `next` is null where the app has none at all: then
 * the day's is done on Test Innovators and checked off by hand.
 */
export type SectionsDone = {
  today: string;
  taken: Map<string, { kind: SectionKind; correct: number; total: number; left: number; rushed?: number }>;
  next: { kind: SectionKind; questions: number; minutes: number }[] | null;
};

/** Formulas: how well each is known now, which is what today's amount comes from, and the days gone by. */
export type FormulasDone = { today: string; known: FormulasKnown; days: { day: string; ms: number; answered: number; done: boolean }[] };

export const checkKey = (day: string, item: string) => `${day} ${item}`;

export function isDayOff(level: StudyLevel, day: string, off = DAYS_OFF): boolean {
  return off.both.includes(day) || off[level].includes(day);
}

export const inPlan = (day: string) => day >= PLAN_START && day <= PLAN_END;

/** The section for a day when the app has none: the test's own order, a day at a time. */
export function sectionFor(level: StudyLevel, day: string, off = DAYS_OFF): SectionKind {
  const before = Array.from({ length: Math.max(0, daysBetween(PLAN_START, day)) }, (_, i) => addDays(PLAN_START, i));
  return ROUND[before.filter((d) => !isDayOff(level, d, off)).length % ROUND.length];
}

/** What a day asks of a kid, and how far they've got. Nothing on a day off, or outside the plan. */
export function studyDay(level: StudyLevel, day: string, done: StudyDone, off = DAYS_OFF): StudyDay {
  if (!inPlan(day)) return { day, off: false, items: [] };
  if (isDayOff(level, day, off)) return { day, off: true, items: [] };
  return {
    day,
    off: false,
    items: [
      ...vocabItems(level, done.vocab.get(day)),
      refresherItem(done.refreshers?.get(day)),
      formulasItem(level, day, done.formulas),
      timesItem(level, day, done.times),
      sectionItem(level, day, done, off),
      // (No sections left, or every times table known: not asked for that day.)
    ].filter((i): i is StudyItem => i !== null && i.goal > 0),
  };
}

/** The day's questions of Vocab: fifty, or more when it takes more to have every word mastered in time (askFor in src/lib/words/goal.ts). */
function vocabItems(level: StudyLevel, did: { answered: number; goal?: number; done: boolean } = { answered: 0, done: false }): StudyItem[] {
  const goal = did.goal ?? DAY_QUESTIONS[level];
  // (A day done by the ten minutes, as it was asked before, is all of it.)
  const answered = did.done ? Math.max(goal, did.answered) : did.answered;
  const item = { detail: "", unit: "count", byHand: false } as const;
  if (goal <= DAY_QUESTIONS[level]) return [{ ...item, id: "vocab", kind: "vocab", title: "Vocab", goal, amount: answered, met: did.done }];
  // More than fifty is two sittings, each checked off by itself (Andrew, 2026-12-27). The app halves it the same way
  // (VocabOverview.Goal.part). The second is a kind of its own so that an app from before this, which would count the
  // first half's questions toward it, only lists it.
  const first = Math.ceil(goal / 2), second = goal - first;
  const later = Math.max(0, answered - first);
  return [
    { ...item, id: "vocab", kind: "vocab", title: "Vocab, part 1", goal: first, amount: Math.min(first, answered), met: answered >= first, after: 0 },
    { ...item, id: "vocab2", kind: "vocab2", title: "Vocab, part 2", goal: second, amount: later, met: did.done, after: first },
  ];
}

/** Every third day, ten mastered words again, to see that they still are. */
function refresherItem(did?: { answered: number; done: boolean }): StudyItem | null {
  if (!did) return null;
  return {
    id: "refresher", kind: "refresher", title: "Vocab refresher", detail: "", unit: "count",
    goal: REFRESHER_QUESTIONS, amount: did.done ? REFRESHER_QUESTIONS : did.answered, met: did.done, byHand: false,
  };
}

/** The day's formulas, in questions. What a day gone by asked isn't kept, only whether it was all done. */
function formulasItem(level: StudyLevel, day: string, { today, known, days }: FormulasDone): StudyItem {
  const rows = days.filter((r) => r.day === day);
  const wasMet = rows.some((r) => r.done) || (day < FORMULAS_BY_MASTERY && rows.reduce((n, r) => n + r.ms, 0) >= FORMULAS_OLD_GOAL_MS);
  const answered = rows.reduce((n, r) => n + r.answered, 0);
  const now = day >= today ? formulaToday(level, known, day) : { done: Math.min(answered, FORMULAS_MOST - 1), total: FORMULAS_MOST };
  const met = wasMet || now.done >= now.total;
  return {
    id: "formulas",
    kind: "formulas",
    title: "Formulas",
    detail: "",
    unit: "count",
    goal: now.total,
    amount: met ? now.total : now.done,
    met,
    byHand: false,
  };
}

/** The day's Times Tables, in right answers: fewer as the facts are learned, and none once they all are (timesGoal). */
function timesItem(level: StudyLevel, day: string, { facts, days }: StudyDone["times"]): StudyItem | null {
  if (day < TIMES_START) return null;
  const { right, goal: kept } = timesDay(days, day);
  const goal = kept ?? timesGoal(level, facts);
  return { id: "times", kind: "times", title: "Times Tables", detail: "", unit: "count", goal, amount: right, met: right >= goal, byHand: false };
}

/** Said to be a test, with how long it takes, so they know to sit down to it without a break (Andrew, 2026-12-23). */
const sectionTitle = (kind: SectionKind) => `Practice test: ${SECTION_NAMES[kind]}`;

/**
 * The day's practice section: taken in the app, which counts it by itself once
 * its misses have been gone over too, whichever day that is. A day it was
 * taken says which and how it went; today and the days ahead go down
 * the order, a day off moving the rest along. Null once every section is done.
 */
function sectionItem(level: StudyLevel, day: string, done: StudyDone, off: typeof DAYS_OFF): StudyItem | null {
  const { today, taken, next } = done.sections;
  const item = (title: string, detail: string, met: boolean, byHand = false): StudyItem => ({
    id: "section", kind: "section", title, detail, unit: "count", goal: 1, amount: met ? 1 : 0, met, byHand,
  });
  const did = taken.get(day);
  if (did) {
    const detail = did.left > 0 ? `${did.left} ${did.left === 1 ? "miss" : "misses"} to go over` : `${did.correct} of ${did.total} right.`;
    return { ...item(sectionTitle(did.kind), detail, did.left === 0), score: { correct: did.correct, total: did.total, ...(did.rushed ? { rushed: did.rushed } : {}) } };
  }
  const checked = done.checks.has(checkKey(day, "section"));
  if (checked || next === null) {
    const which = sectionFor(level, day, off);
    return item(sectionTitle(which), `${SECTION_FORMAT[level][which].minutes} minutes, on Test Innovators`, checked, true);
  }
  // A day gone by with none done.
  if (day < today) return item("Practice test", "", false);
  // How many come before it: one for each day of studying from today, but for today if it's done.
  const ahead = Array.from({ length: daysBetween(today, day) }, (_, i) => addDays(today, i));
  const before = ahead.filter((d) => inPlan(d) && !isDayOff(level, d, off) && !(d === today && (taken.has(d) || done.checks.has(checkKey(d, "section")))));
  const slot = next[before.length];
  return slot ? item(sectionTitle(slot.kind), `${slot.minutes} minutes`, false) : null;
}

/** How many days back and ahead are sent: the week behind to look at, and enough ahead for a device that's offline. */
export const DAYS_BACK = 6;
export const DAYS_AHEAD = 7;

/** The days around today, oldest first; only today's and earlier can have anything done. */
export function studyDays(level: StudyLevel, today: string, done: StudyDone, off = DAYS_OFF): StudyDay[] {
  return Array.from({ length: DAYS_BACK + 1 + DAYS_AHEAD }, (_, i) => studyDay(level, addDays(today, i - DAYS_BACK), done, off));
}

/** `{ day, item, done }`: something checked off, or unchecked. Only what that day asks to be, today or in the week before. */
export function parseCheck(body: unknown, level: StudyLevel, today: string): { day: string; item: string; done: boolean } | { error: string } {
  if (typeof body !== "object" || body === null) return { error: "the body must be a JSON object" };
  const { day, item, done } = body as Record<string, unknown>;
  if (typeof day !== "string" || typeof item !== "string" || typeof done !== "boolean") return { error: "day, item and done are needed" };
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || day > today || day < addDays(today, -DAYS_BACK)) return { error: "that day can't be changed" };
  const nothing: StudyDone = { vocab: new Map(), formulas: { today, known: {}, days: [] }, times: { facts: {}, days: [] }, sections: { today, taken: new Map(), next: null }, checks: new Set() };
  if (!studyDay(level, day, nothing).items.some((i) => i.id === item && i.byHand)) return { error: "that isn't something to check off" };
  return { day, item, done };
}
