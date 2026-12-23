// How many of a level's most important words (its "core" two hundred) a kid
// really knows, for the Progress screen: an estimate from every answer
// they've given, not a count. A right answer can be a guess and a word learned
// can be forgotten, so "met" and "mastered" both say more than is known.
// Pure functions over plain data (scripts/verify-words-known.mts).

import type { Result, WordItem } from "@/lib/words/types";

/** Four words in five of the core known is comfortable for the test. Claude's yardstick, not the ISEE's. */
export const READY_SHARE = 0.8;

/** One question in four is right by guessing. */
const GUESS = 0.25;
/** An answer to a word not asked for this many days says whether it lasted. */
const LASTED_DAYS = 7;
/** What a learned word is taken to be worth before there's much to go on, and how many answers that counts as. */
const LASTED_PRIOR = 0.5;
const LASTED_PRIOR_WEIGHT = 30;
/** That, by how many different days running it's been right on: nothing for one missed last time, all of it once it has held twice. */
const HELD = [0, 0.7, 1];
/** Too few words met to say anything. */
const FEWEST_MET = 30;

export type KnownAnswer = { item: string; day: string; result: Result };

export type Known = {
  /** Of the core words: how many now, when they began, and to be ready. To the nearest five: it's no closer than that. */
  known: number;
  started: number;
  ready: number;
  total: number;
};

/** `answers` in the order they were given; `removed` are the words they've skipped as known already. */
export function estimateKnown(words: WordItem[], answers: KnownAnswer[], removed: Set<string>): Known | null {
  const mine = new Set(words.map((w) => w.id));
  const first = new Map<string, Result>();
  const last = new Map<string, string>();
  /** Different days it's been right on since it was last missed. */
  const run = new Map<string, number>();
  let lasted = 0;
  let asked = 0;
  for (const a of answers) {
    if (!mine.has(a.item)) continue;
    const before = last.get(a.item);
    if (!before) first.set(a.item, a.result);
    // Words that had to be learned and had held twice, asked again after a while: how many still did.
    else if (first.get(a.item) !== "correct" && (run.get(a.item) ?? 0) >= 2 && daysApart(before, a.day) >= LASTED_DAYS) {
      asked++;
      lasted += a.result === "correct" ? 1 : 0;
    }
    if (a.result !== "correct") run.set(a.item, 0);
    else if (before !== a.day || !run.get(a.item)) run.set(a.item, (run.get(a.item) ?? 0) + 1);
    last.set(a.item, a.day);
  }
  if (first.size < FEWEST_MET) return null;

  // Known at first sight, less the lucky guesses: a guesser is wrong three times for each time they're right.
  const firsts = [...first.values()];
  const right = firsts.filter((r) => r === "correct").length;
  const sure = Math.max(0, right - firsts.filter((r) => r === "wrong").length / 3);
  const knewIt = right > 0 ? sure / right : 0;
  // A word never met is as likely known as the ones met so far were.
  const unmet = sure / first.size;
  const rate = (lasted + LASTED_PRIOR_WEIGHT * (GUESS + (1 - GUESS) * LASTED_PRIOR)) / (asked + LASTED_PRIOR_WEIGHT);
  const learned = Math.max(0, (rate - GUESS) / (1 - GUESS));

  const core = words.filter((w) => w.tier === "core");
  let known = 0;
  let started = 0;
  for (const w of core) {
    const seen = first.get(w.id);
    const before = removed.has(w.id) ? 1 : seen ? (seen === "correct" ? knewIt : 0) : unmet;
    started += before;
    known += seen && seen !== "correct" && !removed.has(w.id) ? Math.min(1, learned * HELD[Math.min(run.get(w.id) ?? 0, 2)]) : before;
  }
  return { known: five(known), started: five(started), ready: five(core.length * READY_SHARE), total: core.length };
}

const five = (n: number) => Math.round(n / 5) * 5;
const daysApart = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000);
