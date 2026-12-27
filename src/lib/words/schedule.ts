// How Words decides what to ask and what an answer does. Pure functions over
// plain data so the rules can be run through fifty simulated days without a
// database (scripts/verify-words.mts).
//
// The rules, which come from what's known about remembering things:
//   • Being tested on a word teaches it better than rereading it, so a word's
//     first appearance is already a question.
//   • (The parents' words.) A word answered right the first time it's ever
//     asked is one they knew already: it's never asked again, and its place
//     goes to one they don't.
//   • (The kids' words, Andrew, 2026-12-27.) They work through a fixed list
//     (goal.ts), and a word is mastered only when it's been right on three
//     different days, a week or more from the first to the last, one of them
//     a synonym question. Known at first sight is only the first of the three,
//     and a miss at any time starts it again. The rest of what's here about
//     what to ask next (pickNext) is the parents'; the kids' is pickGoal.
//   • After that, a word answered right comes back after a growing gap (1 day, 3 days, a
//     week, two weeks): each recall just before it would have faded is the one
//     that makes it last.
//   • A word is asked once in a session, and no more (Andrew, 2026-12-04). One
//     missed comes back twice all the same: in the next session that day, and
//     every one after it until it's answered right, and again the next day.
//   • Reviews and new words take turns through a session. When more is due
//     than the session has room for, no new words are added, so the pile
//     can't grow past what a day can clear.
//   • A day is several sessions (ten minutes of answering), so the new words
//     are rationed by the session, not the day: each one has both in it.
//   • A word is never asked the same way twice in a row, so what's remembered
//     is the word and not the question.
//
// The Tuttles app plays sessions on the phone, with no connection, by the
// same rules: ios/Tuttles/Shared/VocabEngine.swift is this file in Swift. A
// change here is a change there. `npm run verify:words` fails until
// ios/Tuttles/Tests/vocab-parity.json is written again
// (`npm run words:parity`), and the app's tests then hold the Swift to it.

import type { Decoy, Form, Item, Level, Progress, Result, WrongChoice } from "@/lib/words/types";

/** The day of the test. New words stop a week before it; the last days are all review. */
export const TEST_DATE = "2027-01-11";
export const NEW_WORDS_STOP_DAYS = 7;

/**
 * Questions in a session, reviews and new words mixed, each word asked once.
 * Twelve is a couple of minutes at the kids' pace, so a day is as many
 * sessions as its questions take (DAY_QUESTIONS), not one. (Andrew,
 * 2026-12-04: twelve, down from 25.)
 */
export const SESSION_QUESTIONS = 12;
/**
 * What a session was before, and still is in an app from then: its chests pay
 * for 25 questions, so it goes on being handed 25 (src/lib/tuttles/vocab.ts).
 */
export const SESSION_QUESTIONS_BEFORE = 25;

/** A session's clock: 24 seconds a question, to the minute. Five minutes for twelve; the real section allows 30 seconds each. */
export function sessionLimitMs(questions: number): number {
  return Math.max(1, Math.round((questions * 24) / 60)) * 60 * 1000;
}

/**
 * New words a session that turned out not to be known: a quarter of it. Words
 * already known pass through without counting.
 */
export function newUnknownFor(questions: number): number {
  return Math.round(questions / 4);
}
/** New word parts a day, until they've all been met. */
export const DAILY_NEW_PARTS = 4;
/** One question in this many is a word part, while there are parts to learn or review. */
const PART_EVERY = 4;
/**
 * How many questions later a miss used to come back in the same session. Not
 * used any more, but an app from before 2026-12-04 still plays that way and
 * won't read the rules without it.
 */
const REQUEUE_GAP_BEFORE = 3;

/** Days until an item is due again after a right answer, by the stage it moves to. */
const GAP_BY_STAGE = [1, 3, 7, 21];
const MASTERED_GAP_MAX = 30;
/** Far enough off that a word already known never comes back before the test. */
const RETIRED_GAP = 365;

export function addDays(day: string, n: number): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 864e5);
}

/**
 * The parents' words aren't for a test. Theirs is a date long gone, which
 * every rule here already reads as "nothing to get ready for": new words
 * never stop and "Don't know" is always there.
 */
export const NO_TEST_DATE = "2000-01-01";

/** The day a level's test is: the ISEE for the kids' two, none for the parents'. */
export function testDateFor(level: Level): string {
  return level === "adult" ? NO_TEST_DATE : TEST_DATE;
}

/** New words are held back in the last week before the test (and not after it's passed). */
export function newWordsAllowed(today: string, testDate: string = TEST_DATE): boolean {
  const left = daysBetween(today, testDate);
  return left < 0 || left > NEW_WORDS_STOP_DAYS;
}

/**
 * A test-day session has no "Don't know": the real test doesn't take marks off
 * for a wrong answer, so near the end they practise ruling choices out and
 * guessing. Every other day in the last three weeks, and every day in the last five.
 */
export function isTestDaySession(today: string, testDate: string = TEST_DATE): boolean {
  const left = daysBetween(today, testDate);
  if (left < 0 || left > 21) return false;
  return left <= 5 || left % 2 === 0;
}

/** What it takes to master one of the kids' words: right on `days` different days since it was last missed, `span` days or more from the first to the last. */
export type Mastery = { days: number; span: number };
export const MASTERY: Mastery = { days: 3, span: 7 };
/** The parents' words are mastered the old way: known at first sight, or right on three days. */
export const masteryFor = (level: Level): Mastery | null => (level === "adult" ? null : MASTERY);
/** The fewest days between two of a word's right answers, as they're scheduled. */
const RIGHT_GAP = 2;
/** And until a mastered word would come round by itself. (A refresher, or a day with nothing else to ask, usually has it sooner.) */
const MASTERED_GAP = 14;

/** A right answer to one of the kids' words, on a day it hadn't been answered yet. */
function rightAgain(base: Progress, next: Progress, form: string, today: string, now: string, mastery: Mastery): Progress {
  next.correct_days = base.correct_days + 1;
  next.last_correct_on = today;
  if (base.correct_days === 0) {
    next.right_since = today;
    // (Going over it on the day of the miss isn't one of the ways it's been right.)
    next.forms_right = [form];
  }
  const since = next.right_since ?? today;
  const spread = daysBetween(since, today);
  const synonym = !next.item.startsWith("w:") || next.forms_right.some((f) => f.startsWith("syn"));
  if (base.stage >= 3 || (next.correct_days >= mastery.days && spread >= mastery.span && synonym)) {
    next.stage = 3;
    next.mastered_at = base.mastered_at ?? now;
    next.due_on = addDays(today, MASTERED_GAP);
    return next;
  }
  next.stage = Math.min(2, next.correct_days);
  // The second comes soon after the first; the last, once the week is up.
  next.due_on = addDays(today, next.correct_days < mastery.days - 1 ? RIGHT_GAP : Math.max(RIGHT_GAP, mastery.span - spread));
  return next;
}

/**
 * What an answer does to an item. `progress` is null the first time it's ever
 * asked; `mastery` is what mastering it takes (masteryFor), null for the
 * parents' words.
 */
export function applyAnswer(
  progress: Progress | null,
  item: string,
  form: string,
  result: Result,
  today: string,
  now: string,
  mastery: Mastery | null
): Progress {
  const base: Progress = progress ?? {
    item,
    stage: 0,
    due_on: today,
    fast: false,
    first_seen_on: today,
    last_seen_on: today,
    last_correct_on: null,
    correct_days: 0,
    forms_right: [],
    last_form: null,
    seen: 0,
    right_count: 0,
    wrong_count: 0,
    dontknow_count: 0,
    mastered_at: null,
  };
  const next: Progress = { ...base, seen: base.seen + 1, last_seen_on: today, last_form: form };

  if (result !== "correct") {
    if (result === "wrong") next.wrong_count += 1;
    else next.dontknow_count += 1;
    next.stage = 0;
    next.fast = false;
    next.correct_days = 0;
    next.forms_right = [];
    next.last_correct_on = null;
    next.mastered_at = null;
    if (mastery) next.right_since = null;
    next.due_on = addDays(today, 1);
    return next;
  }

  next.right_count += 1;
  if (!next.forms_right.includes(form)) next.forms_right = [...next.forms_right, form];

  if (mastery && !progress) return rightAgain(base, { ...next, fast: true }, form, today, now, mastery);

  // Right the first time it's ever asked: they knew it already, so it's done
  // with and never asked again.
  if (!progress) {
    next.fast = true;
    next.stage = 3;
    next.correct_days = 1;
    next.last_correct_on = today;
    next.mastered_at = now;
    next.due_on = addDays(today, RETIRED_GAP);
    return next;
  }

  // A second right answer on the same day (the catch-up after a miss, or an
  // early look) is practice: it doesn't move the word on.
  if (base.last_correct_on === today || base.last_seen_on === today) {
    if (base.last_correct_on !== today && base.stage === 0) next.due_on = addDays(today, 1);
    return next;
  }
  if (mastery) return rightAgain(base, next, form, today, now, mastery);

  next.correct_days = base.correct_days + 1;
  next.last_correct_on = today;
  if (base.stage >= 3) {
    const lastGap = Math.max(GAP_BY_STAGE[3], daysBetween(base.last_correct_on ?? base.last_seen_on, today));
    next.due_on = addDays(today, Math.min(MASTERED_GAP_MAX, Math.round(lastGap * 1.5)));
    return next;
  }
  next.stage = base.stage + 1;
  next.due_on = addDays(today, GAP_BY_STAGE[next.stage]);
  if (next.stage >= 3) next.mastered_at = now;
  return next;
}

/** Which way to ask: never the way it was asked last, and ways not yet answered right come first. */
export function pickForm(item: Item, progress: Progress | null | undefined): string {
  const forms = Object.keys(item.forms);
  if (!progress) return forms[0];
  const start = progress.last_form ? forms.indexOf(progress.last_form) + 1 : 0;
  const rotated = forms.map((_, i) => forms[(start + i) % forms.length]);
  const others = rotated.filter((f) => f !== progress.last_form);
  const pool = others.length > 0 ? others : rotated;
  return pool.find((f) => !progress.forms_right.includes(f)) ?? pool[0];
}

/** A question has this many wrong answers. */
export const WRONG_CHOICES = 3;

/**
 * The wrong answers to ask a question with. A sentence completion's own traps
 * are everyday words, which leaves the vocab word as the answer every time,
 * found without reading the sentence. So where it has decoys (other vocab
 * words, clearly wrong in the sentence) it's asked with those, the ones
 * they've already met first, so that every choice is a word they know and
 * only the sentence says which one goes in the blank. Decoys not yet met come
 * next, and the traps fill in when there aren't three decoys.
 *
 * `shuffle` chooses among the met decoys and among the rest; left out, they're
 * taken in order (the parity sessions, ios/Tuttles/Tests/vocab-parity.json).
 */
export function pickWrong(form: Form, progress: Map<string, Progress>, shuffle: <T>(list: T[]) => T[] = (list) => list): WrongChoice[] {
  const decoys = form.decoys ?? [];
  const met = (d: Decoy) => progress.has(d.item);
  const ordered = [...shuffle(decoys.filter(met)), ...shuffle(decoys.filter((d) => !met(d)))];
  const picked: WrongChoice[] = ordered.slice(0, WRONG_CHOICES).map(({ text, trap, why }) => ({ text, trap, why }));
  for (const trap of form.traps) {
    if (picked.length >= WRONG_CHOICES) break;
    if (!picked.some((p) => p.text.toLowerCase() === trap.text.toLowerCase())) picked.push(trap);
  }
  return picked;
}

export type PickContext = {
  /** Every word, then every part, each in the order they're met. */
  words: Item[];
  parts: Item[];
  progress: Map<string, Progress>;
  today: string;
  /** The day of the test these words are for (testDateFor). Left out: the ISEE. */
  testDate?: string;
  /** The question being chosen: 1 for the first. */
  position: number;
  total: number;
  /** Items already asked in this session: none of them is asked in it again. */
  asked: string[];
};

export type Pick = { item: string; why: "due" | "new" | "early" | "extra" | "known" };

/**
 * Missed earlier today and not answered right since: owed another go, in a
 * later session. (Any right answer leaves the way it was asked in
 * `forms_right`, and a miss empties it.)
 */
export function owedToday(p: Progress, today: string): boolean {
  return p.last_seen_on === today && p.stage === 0 && p.forms_right.length === 0 && p.wrong_count + p.dontknow_count > 0;
}

/** How many of them a session opens with: a quarter of it at most. The rest wait for the one after, or tomorrow. */
export function owedFirstFor(questions: number): number {
  return Math.round(questions / 4);
}

/** The next thing to ask. */
export function pickNext(ctx: PickContext): Pick | null {
  const { words, parts, progress, today, position, total } = ctx;
  const asked = new Set(ctx.asked);
  const remaining = total - position + 1;
  const fresh = (it: Item) => !asked.has(it.id);

  const isDue = (it: Item) => {
    const p = progress.get(it.id);
    return !!p && p.due_on <= today;
  };
  const byUrgency = (a: Item, b: Item) => {
    const pa = progress.get(a.id)!;
    const pb = progress.get(b.id)!;
    return pa.stage - pb.stage || pa.due_on.localeCompare(pb.due_on) || a.rank - b.rank;
  };
  // Known at first sight and never missed: out of every pile, however short the session runs.
  const retired = (it: Item) => {
    const p = progress.get(it.id);
    return !!p && p.fast && p.stage >= 3;
  };

  // 1. What was missed in an earlier session today, before anything else: the
  //    session opens with it, a few at most, so a bad run doesn't fill the
  //    next session with itself. (Nothing already asked in this session is
  //    ever in the running, here or below.)
  if (position <= owedFirstFor(total)) {
    const owed = [...words, ...parts].filter((it) => fresh(it) && !!progress.get(it.id) && owedToday(progress.get(it.id)!, today)).sort(byUrgency);
    if (owed[0]) return { item: owed[0].id, why: "due" };
  }

  const dueWords = words.filter((it) => fresh(it) && isDue(it)).sort(byUrgency);
  const dueParts = parts.filter((it) => fresh(it) && isDue(it)).sort(byUrgency);
  const due = [...dueWords, ...dueParts].sort(byUrgency);

  const newPartsToday = parts.filter((it) => progress.get(it.id)?.first_seen_on === today).length;
  const nextNewPart = newPartsToday < DAILY_NEW_PARTS ? parts.find((it) => !progress.has(it.id)) : undefined;

  // Met for the first time in this session, and not known.
  const newUnknownHere = words.filter((it) => {
    const p = progress.get(it.id);
    return asked.has(it.id) && !!p && p.first_seen_on === today && !p.fast;
  }).length;
  const mayAddWords = newWordsAllowed(today, ctx.testDate);
  const nextNewWord = mayAddWords ? words.find((it) => !progress.has(it.id)) : undefined;
  const withinBudget = newUnknownHere < newUnknownFor(total);

  // 2. Every few questions, a word part: one that's due, or a new one.
  if (position % PART_EVERY === 2) {
    if (dueParts[0]) return { item: dueParts[0].id, why: "due" };
    if (nextNewPart) return { item: nextNewPart.id, why: "new" };
  }

  // 3. Reviews and new words, turn about, unless what's due would fill the rest
  //    of the session: then reviews only.
  const newTurn = position % 2 === 1;
  if (due.length > 0 && (due.length >= remaining || !newTurn || !nextNewWord || !withinBudget)) {
    return { item: due[0].id, why: "due" };
  }
  if (nextNewWord && withinBudget) return { item: nextNewWord.id, why: "new" };
  if (due.length > 0) return { item: due[0].id, why: "due" };

  // 4. Nothing due and this session's new words are used up: look ahead at what's due
  //    soonest, the least settled first.
  const early = [...words, ...parts]
    .filter((it) => fresh(it) && progress.has(it.id) && !retired(it) && progress.get(it.id)!.last_seen_on !== today)
    .sort((a, b) => {
      const pa = progress.get(a.id)!;
      const pb = progress.get(b.id)!;
      return pa.due_on.localeCompare(pb.due_on) || pa.stage - pb.stage || a.rank - b.rank;
    });
  if (early[0]) return { item: early[0].id, why: "early" };

  // 5. Still nothing (the first days, before there's anything to review): go
  //    on to more new words, then anything not yet asked this session, the
  //    words known all along last. With none of those either the session ends
  //    short: a word isn't asked twice to fill it.
  if (nextNewWord) return { item: nextNewWord.id, why: "new" };
  if (nextNewPart) return { item: nextNewPart.id, why: "new" };
  const met = [...words, ...parts].filter((it) => fresh(it) && progress.has(it.id));
  const anything = met.filter((it) => !retired(it)).sort(byUrgency)[0];
  if (anything) return { item: anything.id, why: "extra" };
  return met[0] ? { item: met[0].id, why: "known" } : null;
}

export type GoalContext = {
  /** The words to master, in the order they're met. */
  words: Item[];
  progress: Map<string, Progress>;
  today: string;
  /** The last day of it: the day before the test. */
  by: string;
  position: number;
  total: number;
  asked: string[];
};

/**
 * Days a word can wait and still be mastered by the last day; less than none
 * when it can't be any more. One not right yet needs a week from its first
 * right answer; one that's been right only has to come round again.
 */
export function slack(p: Progress | undefined, today: string, by: string, mastery: Mastery = MASTERY): number {
  const left = daysBetween(today, by);
  if (!p || p.correct_days === 0) return left - mastery.span;
  // After today's right answer, how long the rest of them take.
  const rest = RIGHT_GAP * Math.max(0, mastery.days - p.correct_days - 1);
  const weekUp = mastery.span - daysBetween(p.right_since ?? today, today);
  return weekUp > left ? left - weekUp : left - rest;
}

/**
 * The next thing to ask a kid, out of the words they're to master. What
 * matters is that every word gets its first right answer while there's still a
 * week to go, so the words with the least time to spare come first, new ones
 * turn about with the rest.
 */
export function pickGoal(ctx: GoalContext): Pick | null {
  const { words, progress, today, by, position, total } = ctx;
  const asked = new Set(ctx.asked);
  const order = new Map(words.map((w, i) => [w.id, i]));
  const rows = words.filter((w) => !asked.has(w.id)).map((w) => ({ id: w.id, p: progress.get(w.id) }));
  const met = rows.filter((r): r is { id: string; p: Progress } => !!r.p && r.p.seen > 0);
  const place = (a: { id: string }, b: { id: string }) => order.get(a.id)! - order.get(b.id)!;

  // 1. Missed in an earlier session today: the session opens with a few of them.
  if (position <= owedFirstFor(total)) {
    const owed = met.filter((r) => owedToday(r.p, today)).sort(place);
    if (owed[0]) return { item: owed[0].id, why: "due" };
  }

  const open = met.filter((r) => r.p.stage < 3 && r.p.last_seen_on < today);
  // Too late to be mastered comes after everything that isn't.
  const late = (r: { p: Progress }) => (slack(r.p, today, by) < 0 ? 1 : 0);
  const due = open
    .filter((r) => r.p.due_on <= today)
    .sort((a, b) => late(a) - late(b) || slack(a.p, today, by) - slack(b.p, today, by) || a.p.due_on.localeCompare(b.p.due_on) || place(a, b));
  const unmet = daysBetween(today, by) >= MASTERY.span ? rows.find((r) => !r.p || r.p.seen === 0) : undefined;

  // 2. New words and the ones due, turn about.
  if (unmet && (position % 2 === 1 || due.length === 0)) return { item: unmet.id, why: "new" };
  if (due[0]) return { item: due[0].id, why: "due" };

  // 3. All that's due is done. The rest of today's misses, then any others not
  //    right yet, the least asked first: going over those costs nothing.
  const learning = met
    .filter((r) => r.p.stage === 0)
    .sort((a, b) => Number(owedToday(b.p, today)) - Number(owedToday(a.p, today)) || a.p.seen - b.p.seen || place(a, b))[0];
  if (learning) return { item: learning.id, why: "extra" };
  // 4. The ones coming up soonest.
  const early = open.sort((a, b) => a.p.due_on.localeCompare(b.p.due_on) || place(a, b))[0];
  if (early) return { item: early.id, why: "early" };

  // 5. Then the mastered ones, the longest since they were asked first; and then whatever's left.
  return refresh(met, today, place) ?? (met[0] ? { item: met.sort((a, b) => a.p.last_seen_on.localeCompare(b.p.last_seen_on) || place(a, b))[0].id, why: "extra" } : null);
}

function refresh(met: { id: string; p: Progress }[], today: string, place: (a: { id: string }, b: { id: string }) => number): Pick | null {
  const kept = met.filter((r) => r.p.stage >= 3 && r.p.last_seen_on < today).sort((a, b) => a.p.last_seen_on.localeCompare(b.p.last_seen_on) || place(a, b))[0];
  return kept ? { item: kept.id, why: "known" } : null;
}

/** A refresher: a short session of nothing but mastered words, to see that they still are. One missed is off the list again. */
export const REFRESHER_QUESTIONS = 10;
/** Every third day, on top of the day's questions. */
export const REFRESHER_EVERY = 3;

export function pickRefresher(ctx: { words: Item[]; progress: Map<string, Progress>; today: string; asked: string[] }): Pick | null {
  const asked = new Set(ctx.asked);
  const order = new Map(ctx.words.map((w, i) => [w.id, i]));
  const met = ctx.words.flatMap((w) => {
    const p = ctx.progress.get(w.id);
    return p && !asked.has(w.id) ? [{ id: w.id, p }] : [];
  });
  return refresh(met, ctx.today, (a, b) => order.get(a.id)! - order.get(b.id)!);
}

/** Whether today has a refresher in it: "due", "done", or null for not today. `days` are the ones they've finished one on. */
export function refresherOn(today: string, days: string[], mastered: number): "due" | "done" | null {
  if (days.includes(today)) return "done";
  const last = days.filter((d) => d < today).sort().at(-1);
  if (mastered < REFRESHER_QUESTIONS || (last && daysBetween(last, today) < REFRESHER_EVERY)) return null;
  return "due";
}

/**
 * A day's practice: this many questions answered, right or wrong, over as many
 * sessions as that takes. (Andrew, 2026-12-23: fifty for each kid, in place of
 * ten minutes, which a clock left running could fill.)
 */
export const DAY_QUESTIONS: Record<Level, number> = { lower: 50, middle: 50, adult: 50 };
/** More than that, where it would help: suggested, never required. No one's, now a kid's day asks for as many as it takes (askFor in goal.ts); an older app reads it. */
export const DAY_QUESTIONS_BETTER: Record<Level, number | null> = { lower: null, middle: null, adult: null };
/** An answer quicker than this is a tap, not an answer: it doesn't count toward the day. */
export const ANSWER_MIN_MS = 1000;
/**
 * And a miss, or a "Don't know", quicker than this is tapping through: it
 * doesn't count either. A right answer this quick is a word they know.
 */
export const MISS_MIN_MS = 3000;
/** Whether an answer counts toward the day. */
export const answerCounts = (a: { result: Result; ms: number }) => a.ms >= (a.result === "correct" ? ANSWER_MIN_MS : MISS_MIN_MS);
/** The first day that's only done by questions. Days before it are done by the ten minutes too, as they were asked. */
export const DAY_QUESTIONS_FROM = "2026-12-24";
/** What a day was before: ten minutes of answering. */
export const DAY_GOAL_MS = 10 * 60 * 1000;
/** The most one question adds to the time spent, so a phone left open doesn't run it up. */
export const QUESTION_MAX_MS = 30 * 1000;
/** Days before this were done by finishing one session, which is how they still count. */
export const DAY_GOAL_FROM = "2026-11-22";

/** A day's sessions added up: time answering, answers that count, and sessions seen to the end. */
export type DayTotals = { ms: number; counted: number; finished: number };

/** What a session needs for it. `counted` is null on a session from before answers were timed for it: they all count. */
export type SessionTotals = { day: string; answered: number; counted?: number | null; elapsed_ms: number; finished_at: string | null; refresher?: boolean };

export function totalsByDay(sessions: SessionTotals[]): Map<string, DayTotals> {
  const out = new Map<string, DayTotals>();
  for (const s of sessions) {
    const d = out.get(s.day) ?? { ms: 0, counted: 0, finished: 0 };
    d.ms += s.elapsed_ms;
    // A refresher is on top of the day's questions, not some of them.
    d.counted += s.refresher ? 0 : (s.counted ?? s.answered);
    d.finished += s.finished_at && !s.refresher ? 1 : 0;
    out.set(s.day, d);
  }
  return out;
}

/** How many questions each day asked for, where it wasn't the usual (loadGoal in goal-db.ts). */
export type Asks = ReadonlyMap<string, number>;
const asked = (level: Level, day: string, asks?: Asks) => asks?.get(day) ?? DAY_QUESTIONS[level];

/** Whether a day's practice was done. */
export function dayDone(level: Level, day: string, d: DayTotals, asks?: Asks): boolean {
  if (day < DAY_GOAL_FROM) return d.finished > 0;
  return d.counted >= asked(level, day, asks) || (day < DAY_QUESTIONS_FROM && d.ms >= DAY_GOAL_MS);
}

/** A day against its goal, as it's shown. `goalMs` is only for an app from before the day was counted in questions. */
export type DayGoal = { ms: number; goalMs: number; answered: number; goal: number; better: number | null; done: boolean };

export function dayGoal(level: Level, day: string, d: DayTotals = { ms: 0, counted: 0, finished: 0 }, asks?: Asks): DayGoal {
  return { ms: d.ms, goalMs: DAY_GOAL_MS, answered: d.counted, goal: asked(level, day, asks), better: DAY_QUESTIONS_BETTER[level], done: dayDone(level, day, d, asks) };
}

/** Days done in a row, counting back from today (or from yesterday if today's isn't done yet). */
export function streak(doneDays: string[], today: string): number {
  const days = new Set(doneDays);
  let cursor = days.has(today) ? today : addDays(today, -1);
  let n = 0;
  while (days.has(cursor)) {
    n++;
    cursor = addDays(cursor, -1);
  }
  return n;
}

/** Words to worry about: missed at least twice and not yet mastered, the most missed first. */
export function troubleScore(p: Progress): number {
  const misses = p.wrong_count + p.dontknow_count;
  return !p.removed_at && p.stage < 3 && misses >= 2 ? misses : 0;
}

/**
 * The numbers above, sent to the Tuttles app with the words so a session
 * played on the phone follows them (a change to one needs no new app).
 */
export const RULES = {
  testDate: TEST_DATE,
  newWordsStopDays: NEW_WORDS_STOP_DAYS,
  sessionNewUnknown: newUnknownFor(SESSION_QUESTIONS),
  dailyNewParts: DAILY_NEW_PARTS,
  partEvery: PART_EVERY,
  requeueGap: REQUEUE_GAP_BEFORE,
  gapByStage: GAP_BY_STAGE,
  masteredGapMax: MASTERED_GAP_MAX,
  retiredGap: RETIRED_GAP,
  dayGoalMs: DAY_GOAL_MS,
  questionMaxMs: QUESTION_MAX_MS,
  dayGoalFrom: DAY_GOAL_FROM,
  dayQuestions: DAY_QUESTIONS.lower,
  dayQuestionsBetter: DAY_QUESTIONS_BETTER.lower,
  dayQuestionsFrom: DAY_QUESTIONS_FROM,
  answerMinMs: ANSWER_MIN_MS,
  missMinMs: MISS_MIN_MS,
};
export type Rules = typeof RULES;

/**
 * The numbers for a level, and for sessions of `questions`: the same for
 * everyone but the day of the test, how many new words a session takes and
 * the day's questions.
 */
export function rulesFor(level: Level, questions: number): Rules {
  return { ...RULES, testDate: testDateFor(level), sessionNewUnknown: newUnknownFor(questions), dayQuestions: DAY_QUESTIONS[level], dayQuestionsBetter: DAY_QUESTIONS_BETTER[level] };
}
