// The likely stanines as they're shown (Andrew, 2026-12-23): "they can only go
// up", and "never go up more than one at a time. So still try to make them
// accurate, just fudge it a bit like that." The real estimate is readiness.ts,
// and nothing here changes it: this is what's made of it for the screen.
//
// Each step is kept (supabase/migrations/00266_tuttles_stanine_steps.sql), so
// it's the same on every device and in the parents' view, and nothing later can
// take one back. When the real one's further ahead, the shown one catches up a
// step at a time, each after more work in that section.
//
// Pure functions, checked by scripts/verify-tuttles-stanine-steps.mts; the
// reading and writing is in readiness-db.ts.

import { rangeOn, type Evidence, type Range } from "@/lib/tuttles/readiness";
import type { SectionKind, SectionLevel } from "@/lib/tuttles/sections";

/**
 * Scaled scores for none right, all right, and the applicants' quartiles: the
 * app's own (ios/Tuttles/Shared/Sections/Stanine.swift, which says where they're
 * from), needed here because the steps are whole stanines. The script checks
 * they're the same.
 */
const NORMS: Record<SectionLevel, Record<SectionKind, [none: number, all: number, quarter: number, half: number, threeQuarters: number]>> = {
  lower: {
    verbal: [769, 896, 836, 854, 867],
    quantitative: [782, 897, 842, 859, 874],
    reading: [776, 899, 827, 845, 868],
    math: [797, 892, 848, 863, 875],
  },
  middle: {
    verbal: [791, 906, 850, 870, 883],
    quantitative: [809, 917, 859, 875, 892],
    reading: [779, 907, 851, 872, 886],
    math: [820, 922, 864, 879, 895],
  },
};
/** Stanines to a quartile's distance from the middle. */
const PER_QUARTILE = 2 * 0.6745;

/** The stanine a share of a section right comes to, before it's rounded. */
function stanineAt(level: SectionLevel, kind: SectionKind, share: number): number {
  const [none, all, quarter, half, threeQuarters] = NORMS[level][kind];
  const scaled = none + (all - none) * share;
  const side = scaled >= half ? threeQuarters - half : half - quarter;
  return Math.min(9, Math.max(1, 5 + (PER_QUARTILE * (scaled - half)) / side));
}

/** The same, as the app rounds it. */
export const stanineOf = (level: SectionLevel, kind: SectionKind, share: number) => Math.round(stanineAt(level, kind, share));

/**
 * Where a kid stands in each section at the end of `day`, in stanines so the
 * four can be compared: the middle of the real estimate, not the one that's
 * shown. The usual applicant's, 5, where there's too little to say.
 */
export function sectionLevels(level: SectionLevel, day: string, evidence: Evidence): Record<SectionKind, number> {
  const at = (kind: SectionKind) => {
    const range = rangeOn(level, kind, day, evidence);
    return range ? stanineAt(level, kind, (range.low + range.high) / 2) : 5;
  };
  return { verbal: at("verbal"), quantitative: at("quantitative"), reading: at("reading"), math: at("math") };
}

/** The share of a section right in the middle of a stanine: how a shown one is sent, since the app makes its own stanine of a share. */
export function shareOf(level: SectionLevel, kind: SectionKind, stanine: number): number {
  const [none, all, quarter, half, threeQuarters] = NORMS[level][kind];
  const side = stanine >= 5 ? threeQuarters - half : half - quarter;
  const share = (half + ((stanine - 5) * side) / PER_QUARTILE - none) / (all - none);
  return Math.round(Math.min(1, Math.max(0, share)) * 10_000) / 10_000;
}

/** A range in whole stanines. */
export type Stanines = { low: number; high: number };
/** The real estimate, as a step is measured against it. `share`: its middle, in thousandths. */
export type Estimate = Stanines & { share: number };
/** What's shown from `day` on. `work`: questions of the section done by then. */
export type Step = Estimate & { day: string; work: number };

export function estimateOf(level: SectionLevel, kind: SectionKind, range: Range): Estimate {
  return {
    low: stanineOf(level, kind, range.low),
    high: stanineOf(level, kind, range.high),
    share: Math.round((range.low + range.high) * 500),
  };
}

/** Questions done that a section's estimate rests on. */
export function workDone(kind: SectionKind, evidence: Evidence): number {
  const sum = (list: { of: number }[]) => list.reduce((n, d) => n + d.of, 0);
  return (
    sum(evidence.sections.filter((s) => s.kind === kind)) +
    (kind === "reading" ? sum(evidence.readings) : 0) +
    (kind === "verbal" ? evidence.words.length : 0) +
    (kind === "quantitative" || kind === "math" ? sum(evidence.math.filter((m) => m.kind === kind)) : 0)
  );
}

/** Questions between one step and the next: a Reading passage, the shortest thing there is to do. */
const WORK_LEAST = 5;

/** Where a section starts from: the real estimate, or the best this kid has been shown already (`best`, kept with their house). */
export function firstStep(real: Estimate | null, best: Estimate | null, day: string, work: number): Step | null {
  const from = real ?? best;
  if (!from) return null;
  return {
    day,
    work,
    low: Math.max(from.low, best?.low ?? 0),
    high: Math.max(from.high, best?.high ?? 0),
    share: Math.max(from.share, best?.share ?? 0),
  };
}

/** The step up from `last`, if there's one to take: each end one nearer the real one, if that's above it. */
export function nextStep(last: Step, real: Estimate | null, day: string, work: number): Step | null {
  // (The middle has to be up as well: a range also widens and closes in with nothing having got better.)
  if (!real || work - last.work < WORK_LEAST || real.share <= last.share) return null;
  const low = Math.max(last.low, Math.min(real.low, last.low + 1));
  const high = Math.max(last.high, Math.min(real.high, last.high + 1));
  if (low === last.low && high === last.high) return null;
  // Still behind: the next is measured from where this one was, so more work is all it waits for.
  const behind = real.low > low || real.high > high;
  return { day, work, low, high, share: behind ? last.share : real.share };
}

/** Steps as read, oldest first, into what was shown after each: never lower than the one before, whatever order they landed in. */
export function climb(steps: Step[]): Step[] {
  const out: Step[] = [];
  for (const s of steps) {
    const last = out.at(-1);
    out.push(last ? { ...s, low: Math.max(s.low, last.low), high: Math.max(s.high, last.high), share: Math.max(s.share, last.share), work: Math.max(s.work, last.work) } : s);
  }
  return out;
}

/**
 * Each day as the chart shows it. Since the first step, what was shown; before
 * it, the real estimates led up to it by the same rule: never down, and never
 * up by more than one from a day to the next.
 */
export function shownDays(steps: Step[], real: ({ day: string } & Stanines)[], days: string[]): ({ day: string } & Stanines)[] {
  const first = steps[0];
  if (!first) return [];
  const out: ({ day: string } & Stanines)[] = [];
  let next: Stanines = first;
  for (const r of real.filter((r) => r.day < first.day).reverse()) {
    const end = (mine: number, after: number) => Math.max(after - 1, Math.min(mine, after));
    next = { low: end(r.low, next.low), high: end(r.high, next.high) };
    out.unshift({ day: r.day, ...next });
  }
  for (const day of days.filter((d) => d >= first.day)) {
    const { low, high } = steps.findLast((s) => s.day <= day)!;
    out.push({ day, low, high });
  }
  return out;
}

/** What the app kept as the best it had shown, among the house's feats (ios/Tuttles/Shared/Sections/Raise.swift). */
export function bestShown(feats: unknown, level: SectionLevel, kind: SectionKind): Estimate | null {
  if (typeof feats !== "object" || feats === null) return null;
  const at = (name: string) => (feats as Record<string, unknown>)[`stanine.${level}.${kind}.${name}`];
  const [low, high, share] = [at("low"), at("high"), at("share")];
  const whole = (v: unknown, from: number, to: number): v is number => typeof v === "number" && Number.isInteger(v) && v >= from && v <= to;
  return whole(low, 1, 9) && whole(high, low, 9) && whole(share, 0, 1000) ? { low, high, share } : null;
}
