// Times tables in the Tuttles app, as the website keeps it: each day's time
// and answers from each device, and how well each fact is known, merged so a
// kid's phone and Mac agree (/tuttles/api/times). The teaching is all in the
// app (ios/Tuttles/Shared/Times); the tables are
// supabase/migrations/00251_tuttles_times_tables.sql.

import { parseDays, type FormulaDay } from "@/lib/tuttles/formulas";

/** 2 × 2 to 12 × 12, with 7 × 8 and 8 × 7 as one. */
export const TIMES_TOTAL = 66;

/** From this stage a fact counts as known: right and quick on different days. */
export const TIMES_KNOWN_STAGE = 3;

/** One fact, as the app has it (TimesKnown). */
export type TimesFact = { stage: number; seen: number; missed: number; due: string; moved: string; at: number };
export type TimesFacts = Record<string, TimesFact>;

const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const whole = (v: unknown, max: number): v is number => typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= max;
const day = (v: unknown): v is string => typeof v === "string" && (v === "" || /^\d{4}-\d{2}-\d{2}$/.test(v));

/** Is it a fact by its key: "7x8", the smaller number first, each from 2 to 12? */
export function isFact(key: string): boolean {
  const m = /^(\d{1,2})x(\d{1,2})$/.exec(key);
  if (!m) return false;
  const [a, b] = [Number(m[1]), Number(m[2])];
  return key === `${a}x${b}` && a >= 2 && a <= b && b <= 12;
}

/** The facts in it that make sense; anything else is dropped. */
export function parseFacts(v: unknown): TimesFacts {
  const out: TimesFacts = {};
  if (!record(v)) return out;
  for (const [key, f] of Object.entries(v)) {
    if (!isFact(key) || !record(f)) continue;
    const { stage, seen, missed, due, moved, at } = f;
    if (!whole(stage, 5) || !whole(seen, 1_000_000) || !whole(missed, seen) || !day(due) || !day(moved)) continue;
    if (!whole(at, Number.MAX_SAFE_INTEGER)) continue;
    out[key] = { stage, seen, missed, due, moved, at };
  }
  return out;
}

/** Two devices' facts as one: of each, the one answered last. */
export function mergeFacts(a: TimesFacts, b: TimesFacts): TimesFacts {
  const out = { ...a };
  for (const [key, f] of Object.entries(b)) if (!out[key] || f.at > out[key].at) out[key] = f;
  return out;
}

export type TimesInput = { device: string; days: FormulaDay[]; dropped: number; facts: TimesFacts; best: number };

/** What the device sent: `{ device, days, facts, best }`. */
export function parseTimes(body: unknown): TimesInput | { error: string; status: 400 | 413 } {
  if (!record(body)) return { error: "the body must be a JSON object", status: 400 };
  const { device, facts, best } = body;
  if (typeof device !== "string" || !UUID.test(device)) return { error: "device must be a UUID", status: 400 };
  const days = parseDays(body.days);
  if ("error" in days) return days;
  return { device: device.toLowerCase(), ...days, facts: parseFacts(facts), best: whole(best, 1000) ? best : 0 };
}

/** For the Parent Dashboard: where each fact stands, and the ones missed most that still aren't known. */
export type DashboardTimes = { known: number; total: number; best: number; stages: Record<string, number>; stuck: { fact: string; missed: number }[] };

/** How many facts to work on it names. */
export const TIMES_STUCK = 6;

export function dashboardTimes(row: { facts: unknown; best: number } | null | undefined): DashboardTimes | null {
  if (!row) return null;
  const facts = Object.entries(parseFacts(row.facts));
  return {
    known: facts.filter(([, f]) => f.stage >= TIMES_KNOWN_STAGE).length,
    total: TIMES_TOTAL,
    best: row.best,
    stages: Object.fromEntries(facts.map(([key, f]) => [key, f.stage])),
    stuck: facts
      .filter(([, f]) => f.stage > 0 && f.stage < TIMES_KNOWN_STAGE && f.missed > 0)
      .sort(([ka, a], [kb, b]) => b.missed - a.missed || a.stage - b.stage || ka.localeCompare(kb))
      .slice(0, TIMES_STUCK)
      .map(([fact, f]) => ({ fact, missed: f.missed })),
  };
}
