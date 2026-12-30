// The kids' goal in Vocab: a fixed list of words, every one of them mastered by
// the day before the test (Andrew, 2026-12-27: two hundred each, in place of
// the stages). This is the list, how far along they are against where they
// should be by now, and how many questions a day it takes: fifty, and more
// when there's more left than fifty a day would get through.
//
// What mastered means, and what's asked next, is schedule.ts. No database
// here, so it runs in a script (scripts/verify-words-goal.mts), and the
// Tuttles app works out the same standing on the phone (VocabEngine.goal in
// ios/Tuttles/Shared/VocabEngine.swift).

import lower from "@/lib/words/goal/lower.json";
import middle from "@/lib/words/goal/middle.json";
import { MASTERY, TEST_DATE, addDays, daysBetween, refresherOn, slack } from "@/lib/words/schedule";
import type { Level, Progress } from "@/lib/words/types";

/**
 * The words, in the order they're met. The commonest on the test, and for the
 * Lower Level the ones that had to be learned rather than were known already.
 */
const WORDS: Record<Level, string[] | null> = { lower, middle, adult: null };

/** The words a level has to master; null for the parents', who have no test. */
export const goalWords = (level: Level): string[] | null => WORDS[level];

/** The last day of it: the day before the test. */
export const GOAL_BY = addDays(TEST_DATE, -1);
/** The first day of it, which is the first that can ask for more than fifty. */
export const GOAL_FROM = "2026-12-27";

/** A day's questions, at least and at most (Andrew, 2026-12-30: eighty at most, down from a hundred). */
export const ASK_LEAST = 50;
export const ASK_MOST = 80;
/** Questions a word still takes on average, misses and all, by the days it's been right on. */
const ASKS_LEFT = [5, 3, 1.5];
const ASKS_NEW = 5.5;

/** How many of the words are mastered. */
export function masteredOf(words: string[], progress: Map<string, Progress>): number {
  return words.filter((id) => (progress.get(id)?.stage ?? 0) >= 3).length;
}

/**
 * How many questions a day asks for, settled when the day begins: what the
 * words that can still make it have left to ask, spread over the days before
 * the last week, since that's when each has to have had its first right answer.
 */
export function askFor(words: string[], progress: Map<string, Progress>, today: string): number {
  if (today < GOAL_FROM || today > GOAL_BY) return ASK_LEAST;
  const asks = words.reduce((n, id) => {
    const p = progress.get(id);
    if ((p && p.stage >= 3) || slack(p, today, GOAL_BY) < 0) return n;
    return n + (p && p.seen > 0 ? ASKS_LEFT[Math.min(p.correct_days, 2)] : ASKS_NEW);
  }, 0);
  const days = Math.max(1, daysBetween(today, GOAL_BY) + 1 - MASTERY.span);
  return Math.min(ASK_MOST, Math.max(ASK_LEAST, Math.ceil(asks / days / 5) * 5));
}

/**
 * How far along the words are in all: a step for each day a word's been right
 * on, up to the three it takes. It moves with every day's work, where the
 * count of mastered words sits still for a week and then jumps.
 */
export function stepsOf(words: string[], progress: Map<string, Progress>): number {
  return words.reduce((n, id) => {
    const p = progress.get(id);
    return n + (!p ? 0 : p.stage >= 3 ? MASTERY.days : Math.min(p.correct_days, MASTERY.days - 1));
  }, 0);
}

export type Pace = "ahead" | "on" | "behind";
/** This close to where they should be is on track. */
const ON_TRACK = 3;

/** Where the goal began: the first day of it, and the steps behind them then. */
export type GoalStart = { day: string; steps: number };

/**
 * The steps they should have by the start of `today`, to have every word
 * mastered by the last day. Quicker at first, easing off to the end: a word
 * needs its first right answer a week before, so an even climb would call
 * someone ahead until it was too late.
 */
export function expectedBy(today: string, target: number, start: GoalStart): number {
  const whole = daysBetween(start.day, GOAL_BY) + 1;
  const gone = Math.min(whole, Math.max(0, daysBetween(start.day, today)));
  const left = 1 - gone / whole;
  return start.steps + (target * MASTERY.days - start.steps) * (1 - left * left);
}

/** The goal as it's shown. */
export type GoalStanding = {
  target: number;
  mastered: number;
  /** The last day of it. */
  by: string;
  pace: Pace;
  /** About how many words ahead or behind, whichever `pace` says. */
  off: number;
  /** Today's refresher: to do, done, or none today. */
  refresher: "due" | "done" | null;
};

export function goalStanding(words: string[], progress: Map<string, Progress>, today: string, start: GoalStart, refreshed: string[]): GoalStanding {
  const mastered = masteredOf(words, progress);
  // In words, near enough: three steps to each.
  const off = Math.trunc((stepsOf(words, progress) - expectedBy(today, words.length, start)) / MASTERY.days);
  const pace: Pace = mastered >= words.length || off > ON_TRACK ? "ahead" : off < -ON_TRACK ? "behind" : "on";
  return { target: words.length, mastered, by: GOAL_BY, pace, off: Math.abs(off), refresher: refresherOn(today, refreshed, mastered) };
}
