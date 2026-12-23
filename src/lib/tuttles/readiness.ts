// How ready a kid is for each of the ISEE's four sections: the share of a real
// section they'd likely get right, low end and high end, now and on each of the
// last four weeks' days (Andrew, 2026-12-23). The app turns the shares into
// stanines with the same conversion as a section taken
// (ios/Tuttles/Shared/Sections/Stanine.swift), so there's one of those only.
//
// Pure functions over plain data, checked by scripts/verify-tuttles-readiness.mts;
// the reading is in readiness-db.ts.
//
// How it's worked out:
//   • Each kind of practice gives its own guess at the share right, and how
//     far off that guess could be: from how few questions it rests on, and from
//     how unlike the test it is (OFF, below). The surer a guess, the more it counts.
//   • Practice sections say the most: the test's own questions, count and clock.
//     Reading's daily passages are the test's questions with no clock. Math's
//     game is the test's questions in a chase. Vocab is half of Verbal, the synonyms.
//   • Formulas and Times Tables say nothing here: knowing a formula isn't
//     getting a question right, and neither is like anything on the test.
//   • All of it starts from the usual applicant's score, so a few lucky or
//     unlucky questions don't make a 9 or a 1.
//   • The range is where two scores in three would land on the day, a real
//     section being only some forty questions and so partly luck itself. That
//     keeps it from ever closing up, however much is practiced.

import { SECTION_FORMAT, type SectionKind, type SectionLevel } from "@/lib/tuttles/sections";
import { addDays, daysBetween } from "@/lib/words/schedule";

export const READINESS_ORDER: SectionKind[] = ["verbal", "quantitative", "reading", "math"];

/** How far back it's worked out for: what the app draws as it changes. */
export const READINESS_DAYS = 28;

/** Questions this old count half as much as today's. */
const HALF_LIFE_DAYS = 14;

/**
 * How far off each kind of practice could be from the real section, as a share
 * of its questions, however many are answered. Judgment, not measured: a
 * practice section's questions can be easier or harder than the test's, and
 * the rest are further from it.
 */
const OFF = { section: 0.06, reading: 0.08, math: 0.1, vocab: 0.1 };

/** The applicant in the middle gets about this share right in every section (ERB's norms, as in Stanine.swift), and how widely applicants spread. */
const USUAL = { share: 0.67, spread: 0.17 };

/** What's been practiced has to pin the share down to this before there's a range at all: about one whole section. */
const SURE_ENOUGH = 0.125;

/** Words met for the first time, before Vocab says anything; and how many of the latest are looked at. */
const FIRSTS_LEAST = 30;
const FIRSTS_MOST = 60;

/** Questions of one kind done on a day. */
export type Scored = { day: string; right: number; of: number };
/** One time a word was asked, the oldest first. */
export type WordAsked = { item: string; day: string; right: boolean; dontKnow: boolean };

export type Evidence = {
  /** Practice sections, by kind: what was right when time ran out. */
  sections: ({ kind: SectionKind } & Scored)[];
  /** Reading's daily passages. */
  readings: Scored[];
  /** Math's questions, each the first time it was met. */
  math: ({ kind: "quantitative" | "math" } & Scored)[];
  /** Every word asked in Vocab, and how many there are at the level. */
  words: WordAsked[];
  bank: number;
};

/** The share of a real section they'd likely get right, 0 to 1. */
export type Range = { low: number; high: number };
export type SectionReadiness = {
  kind: SectionKind;
  /** Null while there's too little to say. */
  now: Range | null;
  /** Each day there was a range, the oldest first; the last is today's. */
  days: ({ day: string } & Range)[];
};

/** A guess at the share right, and how far off it could be. */
type Guess = { share: number; off: number };

/** How far luck alone moves the share right in `of` questions. */
const luck = (share: number, of: number) => {
  // (As if two more had gone right and two wrong: five of five isn't certain.)
  const p = (share * of + 2) / (of + 4);
  return Math.sqrt((p * (1 - p)) / of);
};

/** One kind of practice's guess, the latest questions counting most. `forms`: how many separate sets the being unlike the test is spread over. */
function guess(done: Scored[], day: string, off: number, forms = 1): Guess | null {
  let right = 0, of = 0, squares = 0;
  for (const d of done) {
    const w = 0.5 ** (daysBetween(d.day, day) / HALF_LIFE_DAYS);
    right += w * d.right;
    of += w * d.of;
    squares += w * w * d.of;
  }
  if (of === 0) return null;
  const share = right / of;
  return { share, off: Math.hypot(luck(share, (of * of) / squares), off / Math.sqrt(forms)) };
}

/** How likely a word asked before is to be right on the test, by the different days it's been right since it was last missed. */
const REMEMBERED = [0.4, 0.6, 0.75, 0.9];
/** One right the first time it was ever asked: known all along, or a lucky guess. */
const KNEW = 0.95;

/**
 * Vocab's guess at the synonyms: the chance they know a word the test might
 * ask. Half of those are taken to be in the bank, known as well as practice
 * has left them; the other half new to them, known as often as new words here are.
 */
function vocabGuess(words: WordAsked[], bank: number): Guess | null {
  const firsts: number[] = [];
  const met = new Map<string, { knew: boolean; days: number; last: string }>();
  for (const w of words) {
    const before = met.get(w.item);
    if (!before) {
      // ("Don't know" would be a guess on the test, one in four.)
      firsts.push(w.right ? 1 : w.dontKnow ? 0.25 : 0);
      met.set(w.item, { knew: w.right, days: w.right ? 1 : 0, last: w.day });
    } else if (!w.right) {
      met.set(w.item, { knew: false, days: 0, last: w.day });
    } else if (w.day !== before.last) {
      met.set(w.item, { ...before, days: before.days + 1, last: w.day });
    }
  }
  if (firsts.length < FIRSTS_LEAST) return null;
  const latest = firsts.slice(-FIRSTS_MOST);
  const unseen = latest.reduce((n, r) => n + r, 0) / latest.length;
  let known = 0;
  for (const w of met.values()) known += w.knew ? KNEW : REMEMBERED[Math.min(w.days, REMEMBERED.length - 1)];
  const inBank = (known + Math.max(0, bank - met.size) * unseen) / Math.max(bank, met.size);
  const share = (inBank + unseen) / 2;
  return { share, off: Math.hypot(luck(share, latest.length), OFF.vocab) };
}

/** The range for a section as it stood at the end of `day`; null while there's too little to say. */
export function rangeOn(level: SectionLevel, kind: SectionKind, day: string, evidence: Evidence): Range | null {
  const by = <T extends { day: string }>(list: T[]) => list.filter((e) => e.day <= day);
  const taken = by(evidence.sections).filter((s) => s.kind === kind);
  const guesses = [
    guess(taken, day, OFF.section, taken.length),
    kind === "reading" ? guess(by(evidence.readings), day, OFF.reading) : null,
    kind === "quantitative" || kind === "math" ? guess(by(evidence.math).filter((m) => m.kind === kind), day, OFF.math) : null,
    kind === "verbal" ? vocabGuess(by(evidence.words), evidence.bank) : null,
  ].filter((g): g is Guess => g !== null);

  const weigh = (all: Guess[]) => all.reduce((n, g) => n + 1 / g.off ** 2, 0);
  if (guesses.length === 0 || 1 / Math.sqrt(weigh(guesses)) > SURE_ENOUGH) return null;
  const all = [...guesses, { share: USUAL.share, off: USUAL.spread }];
  const share = all.reduce((n, g) => n + g.share / g.off ** 2, 0) / weigh(all);
  // How unsure we are of them, and the luck of the day.
  const off = Math.hypot(1 / Math.sqrt(weigh(all)), luck(share, SECTION_FORMAT[level][kind].questions));
  const tidy = (n: number) => Math.round(Math.min(1, Math.max(0, n)) * 1000) / 1000;
  return { low: tidy(share - off), high: tidy(share + off) };
}

/** All four sections, in the test's order, today and over the last four weeks. */
export function readiness(level: SectionLevel, today: string, evidence: Evidence): SectionReadiness[] {
  return READINESS_ORDER.map((kind) => {
    const days = Array.from({ length: READINESS_DAYS }, (_, i) => addDays(today, i - (READINESS_DAYS - 1))).flatMap((day) => {
      const range = rangeOn(level, kind, day, evidence);
      return range ? [{ day, ...range }] : [];
    });
    const last = days.at(-1);
    return { kind, now: last?.day === today ? { low: last.low, high: last.high } : null, days };
  });
}

/** Each question the first time it was met: after that they've seen the answer. */
export function firstMet<T extends { question: string }>(answers: T[]): T[] {
  const seen = new Set<string>();
  return answers.filter((a) => !seen.has(a.question) && seen.add(a.question));
}
