// Formulas in the Tuttles app, as the website keeps it: each day's time and
// answers from each device, and how well each formula is known, merged so a
// kid's phone and Mac agree (/tuttles/api/formulas/days). The Parent Dashboard
// shows both. The formulas and the quiz are all in the app
// (ios/Tuttles/Shared/Formulas); the tables are supabase/migrations/
// 00250_tuttles_formula_days.sql and 00256_tuttles_formula_mastery.sql.

import { addDays } from "@/lib/words/schedule";

/** One day on one device: its running totals, not what's new since last time. */
export type FormulaDay = { day: string; ms: number; answered: number; correct: number };

export type FormulaDays = { device: string; level: "lower" | "middle"; days: (FormulaDay & { done: boolean })[]; dropped: number; known: FormulasKnown };

/** More than a device will ever have waiting. */
export const MAX_FORMULA_DAYS = 400;

const DAY_MS = 86_400_000;
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const whole = (v: unknown, max: number): v is number => typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= max;
const isDay = (v: unknown): v is string => {
  if (typeof v !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const at = new Date(`${v}T00:00:00Z`);
  return !Number.isNaN(at.getTime()) && at.toISOString().startsWith(v);
};

function formulaDay(v: unknown): FormulaDay | null {
  if (!record(v)) return null;
  const { day, ms, answered, correct } = v;
  if (!isDay(day) || !whole(ms, DAY_MS) || !whole(answered, 100_000) || !whole(correct, answered)) return null;
  return { day, ms, answered, correct };
}

/**
 * What the device sent: `{ device, level, days: [...] }`. A malformed day is
 * dropped rather than holding up the rest, as Reading's results are.
 */
export function parseFormulaDays(body: unknown): FormulaDays | { error: string; status: 400 | 413 } {
  if (!record(body)) return { error: "the body must be a JSON object", status: 400 };
  const { device, level, days } = body;
  if (typeof device !== "string" || !UUID.test(device)) return { error: "device must be a UUID", status: 400 };
  if (level !== "lower" && level !== "middle") return { error: "level must be lower or middle", status: 400 };
  const parsed = parseDays(days);
  if ("error" in parsed) return parsed;
  // An app from before mastery doesn't say whether the day was done.
  const done = new Set((days as unknown[]).filter((d) => record(d) && d.done === true).map((d) => (d as { day: unknown }).day));
  return {
    device: device.toLowerCase(),
    level,
    days: parsed.days.map((d) => ({ ...d, done: done.has(d.day) })),
    dropped: parsed.dropped,
    known: parseKnown(body.known),
  };
}

/** The days themselves, the last of each; Times tables sends the same. */
export function parseDays(days: unknown): { days: FormulaDay[]; dropped: number } | { error: string; status: 400 | 413 } {
  if (!Array.isArray(days)) return { error: "days must be a list", status: 400 };
  if (days.length > MAX_FORMULA_DAYS) return { error: `too many days at once: ${MAX_FORMULA_DAYS} at most`, status: 413 };
  const good = days.map(formulaDay).filter((d) => d !== null);
  return { days: [...new Map(good.map((d) => [d.day, d])).values()], dropped: days.length - good.length };
}

/** Each day's time on the devices other than this one. */
export function timeElsewhere(rows: { day: string; device: string; ms: number }[], device: string): Record<string, number> {
  const out: Record<string, number> = {};
  for (const r of rows) if (r.device !== device) out[r.day] = (out[r.day] ?? 0) + r.ms;
  return out;
}

// MARK: Mastery

/** One formula, as the app has it (FormulaKnown in FormulaMastery.swift). */
export type FormulaKnown = { right: number; seen: number; missed: number; day: string; due: string; owed: boolean; at: number };
export type FormulasKnown = Record<string, FormulaKnown>;

const BOTH = [
  "rectangle-perimeter", "rectangle-area", "triangle-area", "parallelogram-area", "diameter", "box-volume", "box-surface",
  "triangle-angles", "straight-line", "right-angle", "order", "metric", "percent-facts", "percent-of", "rate", "pattern",
  "distribute", "mean", "mean-total", "median", "mode", "range", "probability",
];
const LOWER = [
  "regular-perimeter", "square-area", "cube-volume", "quadrilateral-angles", "clock-angle", "divisibility",
];
const MIDDLE = [
  "trapezoid-area", "circumference", "circle-area", "cube-surface", "cylinder-volume", "polygon-angles", "pythagoras", "similar",
  "squares", "power-times", "power-divide", "power-power", "power-negative", "percent-change", "interest", "average-speed",
  "proportion", "slope", "line", "parallel", "square-of-sum", "quartiles", "not-probability", "both-probability", "counting",
];

/** The formulas at each level, by id (FormulaSheet; the verify script holds the two together). */
export const FORMULA_IDS = { lower: [...BOTH, ...LOWER], middle: [...BOTH, ...MIDDLE] };
const EVERY = new Set([...BOTH, ...LOWER, ...MIDDLE]);

/** Right on the first try this many different days in a row is mastered (FormulaRules). */
export const FORMULA_MASTERED = 3;
/** Before mastery the goal was five minutes a day, so that's what a day back then goes by. */
export const FORMULAS_BY_MASTERY = "2026-12-24";
export const FORMULAS_OLD_GOAL_MS = 5 * 60 * 1000;
/** The most a day asks for. There's no fewest: with none due, nothing's asked. */
export const FORMULAS_MOST = 15;
/** Days until one's asked again, by how many days in a row it's been right (FormulaKnown.wait). */
export const FORMULA_WAIT = [1, 1, 2, 5, 7, 14];

/** The formulas in it that make sense; anything else is dropped. */
export function parseKnown(v: unknown): FormulasKnown {
  const out: FormulasKnown = {};
  if (!record(v)) return out;
  for (const [id, k] of Object.entries(v)) {
    if (!EVERY.has(id) || !record(k)) continue;
    const { right, seen, missed, day, due, owed, at } = k;
    if (!whole(seen, 1_000_000) || !whole(right, seen) || !whole(missed, seen)) continue;
    if (!(day === "" || isDay(day)) || !(due === "" || isDay(due)) || typeof owed !== "boolean" || !whole(at, Number.MAX_SAFE_INTEGER)) continue;
    out[id] = { right, seen, missed, day, due, owed, at };
  }
  return out;
}

/** Two devices' formulas as one: of each, the one answered last. */
export function mergeKnown(a: FormulasKnown, b: FormulasKnown): FormulasKnown {
  const out = { ...a };
  for (const [id, k] of Object.entries(b)) if (!out[id] || k.at > out[id].at) out[id] = k;
  return out;
}

/**
 * The day's formulas, as FormulaRules.today has it in the app: change one,
 * change both. A mastered one is never asked for, so it's none once they all
 * are, and extra practice (one that's mastered, or wasn't due) doesn't count.
 */
export function formulaToday(level: "lower" | "middle", known: FormulasKnown, today: string): { done: number; total: number } {
  const states = FORMULA_IDS[level].map((id) => known[id]);
  const asked = states.filter((k) => k && k.seen > 0 && k.day === today && k.right <= FORMULA_MASTERED && k.due === addDays(today, FORMULA_WAIT[k.right]));
  const due = states.filter((k) => !k || k.seen === 0 || (k.right < FORMULA_MASTERED && k.due <= today)).length;
  const more = Math.max(0, Math.min(FORMULAS_MOST - asked.length, due));
  return { done: asked.filter((k) => !k!.owed).length, total: asked.length + more };
}

/** For the Parent Dashboard: today's formulas, and where each one stands. */
export type DashboardFormulas = { today: { done: number; total: number }; mastered: number; total: number; known: FormulasKnown };

export function dashboardFormulas(level: "lower" | "middle", row: { known: unknown } | null | undefined, today: string): DashboardFormulas {
  const all = parseKnown(row?.known);
  const known = Object.fromEntries(FORMULA_IDS[level].filter((id) => all[id]).map((id) => [id, all[id]]));
  return {
    today: formulaToday(level, known, today),
    mastered: Object.values(known).filter((k) => k.right >= FORMULA_MASTERED).length,
    total: FORMULA_IDS[level].length,
    known,
  };
}
