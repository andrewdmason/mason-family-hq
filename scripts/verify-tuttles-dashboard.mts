/**
 * The Parent Dashboard's sums (src/lib/tuttles/dashboard.ts): each day's
 * Vocab and Math, the weeks they add up to, and the words to practice.
 *
 *   npm run verify:tuttles-dashboard
 */

import assert from "node:assert/strict";
import { dashboardDays, dashboardHouse, dashboardMath, dashboardWeeks, practiceWords, vocabStreak } from "../src/lib/tuttles/dashboard";
import { summarize, type Answered } from "../src/lib/tuttles/math";
import { DAY_QUESTIONS_FROM, addDays } from "../src/lib/words/schedule";
import type { Item, Progress } from "../src/lib/words/types";

const tz = "America/Los_Angeles";
const today = "2026-11-26";

// Days: Vocab sessions add up by day, Math answers by the day they were given on here, mastered words count from their day.
const days = dashboardDays({
  level: "lower",
  today,
  tz,
  n: 10,
  sessions: [
    { day: "2026-11-26", answered: 25, correct: 20, elapsed_ms: 400_000, finished_at: "2026-11-26T18:00:00Z" },
    { day: "2026-11-26", answered: 10, correct: 9, elapsed_ms: 250_000, finished_at: null },
    { day: "2026-11-21", answered: 25, correct: 15, elapsed_ms: 120_000, finished_at: null },
  ],
  answers: [
    // 2am UTC on the 26th is still the 25th in California.
    { at: "2026-11-26T02:00:00Z", correct: true },
    { at: "2026-11-26T20:00:00Z", correct: false },
    { at: "2026-11-26T21:00:00Z", correct: true },
  ],
  progress: [
    { mastered_at: "2026-11-18T20:00:00Z", stage: 3, removed_at: null },
    { mastered_at: "2026-11-24T20:00:00Z", stage: 3, removed_at: null },
    // Mastered once, slipped back: not counted.
    { mastered_at: "2026-11-24T20:00:00Z", stage: 1, removed_at: null },
    { mastered_at: null, stage: 0, removed_at: null },
  ],
  readings: [
    { done_at: "2026-11-26T17:00:00Z", correct: 6, total: 6, ms: 300_000 },
    // Left open for three hours: counts for twenty minutes.
    { done_at: "2026-11-26T18:00:00Z", correct: 4, total: 6, ms: 10_800_000 },
    // 3am UTC on the 26th is still the 25th in California.
    { done_at: "2026-11-26T03:00:00Z", correct: 3, total: 5, ms: 240_000 },
  ],
  formulas: [
    // The phone and the Mac on one day add up.
    { day: "2026-11-26", ms: 200_000, answered: 10, correct: 8 },
    { day: "2026-11-26", ms: 130_000, answered: 5, correct: 5 },
    { day: "2026-11-24", ms: 60_000, answered: 2, correct: 1 },
  ],
  times: [
    { day: "2026-11-26", ms: 250_000, answered: 40, correct: 31 },
    { day: "2026-11-26", ms: 60_000, answered: 10, correct: 9 },
  ],
});
assert.equal(days.length, 10);
assert.equal(days[0].day, "2026-11-17");
assert.equal(days[9].day, today);
const t = days[9];
assert.deepEqual(
  { ms: t.vocabMs, answered: t.vocabAnswered, correct: t.vocabCorrect, done: t.vocabDone, math: t.mathAnswered, mathRight: t.mathCorrect, mastered: t.mastered },
  { ms: 650_000, answered: 35, correct: 29, done: true, math: 2, mathRight: 1, mastered: 2 },
);
assert.equal(days[8].mathAnswered, 1);
assert.deepEqual([t.readingDone, t.readingAnswered, t.readingCorrect], [2, 12, 10]);
assert.deepEqual([days[8].readingDone, days[8].readingCorrect], [1, 3]);
assert.deepEqual([t.readingMs, days[8].readingMs, days[0].readingMs], [1_500_000, 240_000, 0]);
assert.deepEqual([t.formulasMs, t.formulasAnswered, t.formulasCorrect], [330_000, 15, 13]);
assert.deepEqual([days[7].formulasMs, days[8].formulasMs], [60_000, 0]);
assert.deepEqual([t.timesMs, t.timesAnswered, t.timesCorrect, days[8].timesMs], [310_000, 50, 40, 0]);
assert.equal(days[0].mastered, 0);
assert.equal(days[1].mastered, 1);
assert.equal(days[7].mastered, 2);
assert.equal(days.find((d) => d.day === "2026-11-21")!.vocabDone, false, "two minutes, unfinished, isn't the day done");

// Weeks: whole weeks counted back from today, a short one first for what's left.
const weeks = dashboardWeeks(days, 0);
assert.deepEqual(weeks.map((w) => w.start), ["2026-11-17", "2026-11-20"]);
assert.equal(weeks[1].vocabAnswered, 60);
assert.deepEqual([weeks[1].readingDone, weeks[1].readingAnswered, weeks[1].readingCorrect], [3, 17, 13]);
assert.equal(weeks[0].masteredGained, 1);
assert.equal(weeks[1].masteredGained, 1);
assert.equal(dashboardWeeks(days.slice(3), 1)[0].masteredGained, 1);

// Words to practice: the most missed first, then the ones due and not yet sure; never mastered, skipped or unmet.
const item = (id: string, rank: number): Item => ({
  id, type: "word", word: id.slice(2), pos: "adj", meaning: `means ${id}`, example: `an ${id} example`, hook: "", tone: "neutral",
  parts: [], tier: "core", rank, forms: {},
});
const prog = (item: string, p: Partial<Progress>): Progress => ({
  item, stage: 0, due_on: today, fast: false, first_seen_on: "2026-11-01", last_seen_on: "2026-11-25", last_correct_on: null,
  correct_days: 0, forms_right: [], last_form: null, seen: 3, right_count: 1, wrong_count: 0, dontknow_count: 0, mastered_at: null, ...p,
});
const items = ["w:a", "w:b", "w:c", "w:d", "w:e", "w:f", "w:g"].map(item);
const progress = new Map<string, Progress>([
  ["w:a", prog("w:a", { wrong_count: 2 })],
  ["w:b", prog("w:b", { wrong_count: 3, dontknow_count: 2 })],
  ["w:c", prog("w:c", { stage: 3, wrong_count: 5 })],
  ["w:d", prog("w:d", { removed_at: "2026-11-02", wrong_count: 5 })],
  ["w:e", prog("w:e", { due_on: "2026-11-20", stage: 1 })],
  ["w:f", prog("w:f", { due_on: "2026-12-01" })],
]);
const words = practiceWords(items, progress, today);
assert.deepEqual(words.map((w) => [w.id, w.reason, w.misses]), [["w:b", "trouble", 5], ["w:a", "trouble", 2], ["w:e", "due", 0]]);
assert.equal(words[0].meaning, "means w:b");
assert.equal(practiceWords(items, progress, today, 1).length, 1);

// Vocab's streak: days done in a row back from today, a day's sessions added up, and today not yet done doesn't break it.
const ten = 600_000;
const done = (day: string) => ({ day, answered: 30, elapsed_ms: ten, finished_at: `${day}T18:00:00Z` });
assert.equal(vocabStreak("lower", [done("2026-11-26"), done("2026-11-25"), done("2026-11-24"), done("2026-11-22")], today), 3);
assert.equal(vocabStreak("lower", [done("2026-11-25"), done("2026-11-24")], today), 2, "today still to do");
assert.equal(vocabStreak("lower", [{ day: today, answered: 10, elapsed_ms: 200_000, finished_at: null }, done("2026-11-25")], today), 1, "four minutes isn't the day done");
assert.equal(
  vocabStreak("lower", [{ day: today, answered: 10, elapsed_ms: 350_000, finished_at: null }, { day: today, answered: 10, elapsed_ms: 300_000, finished_at: null }], today),
  1,
  "two sessions make the ten minutes",
);
assert.equal(vocabStreak("lower", [done("2026-11-20")], today), 0);
// From DAY_QUESTIONS_FROM a day is fifty questions: time doesn't do it, and nor do taps. The day before, either does.
const asked = (day: string, answered: number, counted: number | null, ms = 100_000) => ({ day, answered, counted, elapsed_ms: ms, finished_at: null });
const before = addDays(DAY_QUESTIONS_FROM, -1);
for (const [rows, streak, why] of [
  [[asked(DAY_QUESTIONS_FROM, 49, 49, 900_000)], 0, "forty-nine, however long they took"],
  [[asked(DAY_QUESTIONS_FROM, 30, 30), asked(DAY_QUESTIONS_FROM, 20, 20)], 1, "fifty over two sessions"],
  [[asked(DAY_QUESTIONS_FROM, 55, 49)], 0, "the quick taps don't count"],
  [[asked(DAY_QUESTIONS_FROM, 50, null)], 1, "answers from before they were told apart all count"],
  [[asked(before, 50, 50)], 1, "fifty the day before"],
  [[asked(before, 26, 26, ten)], 1, "ten minutes the day before"],
] as const) {
  assert.equal(vocabStreak("middle", [...rows], rows[0].day), streak, why);
}

// Math: the topics going worst that have enough answers behind them, and the latest misses.
const answer = (n: number, topic: string, correct: boolean): Answered => ({
  question: `M-${String(n).padStart(4, "0")}`, topic, section: "ma", chosen: correct ? 1 : n % 2 === 0 ? null : 2, correct, ms: 30_000,
  at: new Date(Date.parse("2026-11-26T18:00:00Z") + n * 60_000).toISOString(),
});
const answers: Answered[] = [
  // Fractions: 1 of 4. Geometry: 3 of 4. Ratios: 0 of 2, too few to say.
  answer(1, "fractions", false), answer(2, "fractions", false), answer(3, "fractions", true), answer(4, "fractions", false),
  answer(5, "geometry", true), answer(6, "geometry", true), answer(7, "geometry", false), answer(8, "geometry", true),
  answer(9, "ratios", false), answer(10, "ratios", false),
];
const math = dashboardMath(
  summarize({ kid: "k", name: "Sebastian Mason", level: "middle", today, tz, answers, runs: [{ stars: 900, economy: 2, waves: 4, depth: 3, bestStreak: 5 }] }),
);
assert.deepEqual(math.topics.map((t) => [t.topic, t.correct, t.answered]), [["fractions", 1, 4], ["geometry", 3, 4]]);
assert.deepEqual(math.misses.map((m) => m.question).slice(0, 3), ["M-0010", "M-0009", "M-0007"]);
assert.equal(math.misses.length, 6);
assert.equal(math.misses[0].timedOut, true, "no choice made is running out of time");
assert.deepEqual([math.runs, math.answeredTotal, math.correctTotal, math.best.streak], [1, 10, 4, 5]);
assert.equal(math.streak, 0, "ten answers isn't the day's twenty");
const many = Array.from({ length: 40 }, (_, i) => answer(100 + i, `topic${i % 8}`, false));
const lots = dashboardMath(summarize({ kid: "k", name: "K", level: "lower", today, tz, answers: many, runs: [] }));
assert.equal(lots.topics.length, 5);
assert.equal(lots.misses.length, 12);
assert.equal(lots.streak, 1);

// The purse: what the phone's house says it holds, and nothing made of a house that isn't there.
assert.deepEqual(dashboardHouse({ coins: 1240, gems: 3, rooms: ["bedroom", "kitchen"], placed: {} }), { coins: 1240, gems: 3, rooms: 2 });
assert.deepEqual(dashboardHouse({ coins: "lots", gems: -2 }), { coins: 0, gems: 0, rooms: 0 });
assert.equal(dashboardHouse(null), null);
assert.equal(dashboardHouse(undefined), null);

console.log("tuttles dashboard: ok");

// Reading results as a device sends them: a bad one is dropped, the rest kept, one row a passage.
{
  const { parseReadingResults } = await import("../src/lib/tuttles/reading");
  const parsed = parseReadingResults({
    results: [
      { passage: "lb-1", level: "lower", correct: 4, total: 5, ms: 240_000, at: "2026-11-26T18:00:00Z" },
      { passage: "lb-1", level: "lower", correct: 5, total: 5, ms: 200_000, at: "2026-11-26T19:00:00Z" },
      { passage: "lb-2", level: "lower", correct: 6, total: 5, ms: 1, at: "2026-11-26T18:00:00Z" },
      { passage: "lb-3", level: "upper", correct: 1, total: 5, ms: 1, at: "2026-11-26T18:00:00Z" },
    ],
  });
  assert.ok(!("error" in parsed));
  if (!("error" in parsed)) {
    assert.deepEqual(parsed.results.map((r) => [r.passage, r.correct]), [["lb-1", 5]]);
    assert.equal(parsed.dropped, 2);
  }
  assert.ok("error" in parseReadingResults({ results: "no" }));
  assert.ok("error" in parseReadingResults([]));
}

// Times tables: what a device sends, two devices put together, and what the parents see.
{
  const { dashboardTimes, isFact, mergeFacts, parseTimes } = await import("../src/lib/tuttles/times");
  const device = "0b9f8c1e-1111-4222-8333-444455556666";
  const fact = (stage: number, missed: number, at: number, ms = 2000) => ({ stage, seen: 9, missed, due: "2026-12-24", moved: "2026-12-23", ms, at });
  assert.deepEqual(["7x8", "2x2", "12x12", "8x7", "1x5", "2x13", "07x8", "7×8"].map(isFact), [true, true, true, false, false, false, false, false]);
  const parsed = parseTimes({
    device,
    days: [{ day: "2026-12-23", ms: 5, answered: 2, correct: 1 }],
    facts: { "7x8": fact(1, 4, 20), "8x7": fact(1, 1, 1), "3x4": fact(9, 0, 1), "2x2": { stage: 1 } },
    best: 4200,
    top: 6,
  });
  assert.ok(!("error" in parsed));
  if (!("error" in parsed)) {
    assert.deepEqual(Object.keys(parsed.facts), ["7x8"]);
    assert.deepEqual([parsed.best, parsed.top], [4200, 6]);
    assert.equal(parsed.days.length, 1);
    const merged = mergeFacts({ "7x8": fact(3, 2, 10), "2x5": fact(3, 0, 5) }, parsed.facts);
    assert.deepEqual([merged["7x8"].stage, merged["2x5"].stage], [1, 3], "the one answered last wins");
    assert.equal(mergeFacts(merged, { "7x8": fact(5, 0, 19) })["7x8"].stage, 1);
    const seen = dashboardTimes({ facts: { ...merged, "6x7": fact(2, 6, 1, 5200), "9x9": fact(3, 8, 1, 3100), "2x2": fact(3, 0, 1, 0) }, best: 4200, top: 6 })!;
    assert.deepEqual([seen.known, seen.total, seen.best, seen.top], [3, 66, 4200, 6]);
    assert.deepEqual(seen.stuck, [{ fact: "6x7", missed: 6 }, { fact: "7x8", missed: 4 }]);
    assert.equal(seen.usualMs, 3100);
    assert.deepEqual(seen.speeds, { "7x8": 2000, "2x5": 2000, "6x7": 5200, "9x9": 3100, "2x2": 0 });
    assert.deepEqual(seen.slow, [{ fact: "6x7", ms: 5200 }, { fact: "9x9", ms: 3100 }]);
  }
  assert.ok("error" in parseTimes({ device: "phone", days: [] }));
  assert.ok("error" in parseTimes({ device }));
  assert.equal(dashboardTimes(null), null);
}

// Formulas' days as a device sends them, and the time its others have.
{
  const { parseFormulaDays, timeElsewhere } = await import("../src/lib/tuttles/formulas");
  const device = "0b9f8c1e-1111-4222-8333-444455556666";
  const parsed = parseFormulaDays({
    device: device.toUpperCase(),
    level: "lower",
    days: [
      { day: "2026-12-23", ms: 310_000, answered: 20, correct: 17 },
      { day: "2026-02-30", ms: 1, answered: 0, correct: 0 },
      { day: "2026-12-22", ms: 1, answered: 1, correct: 2 },
      { day: "2026-12-21", ms: 90_000_000, answered: 1, correct: 1 },
    ],
  });
  assert.ok(!("error" in parsed));
  if (!("error" in parsed)) {
    assert.equal(parsed.device, device);
    assert.deepEqual(parsed.days, [{ day: "2026-12-23", ms: 310_000, answered: 20, correct: 17, done: false }]);
    assert.deepEqual(parsed.known, {}, "an app from before mastery");
    assert.equal(parsed.dropped, 3);
  }
  assert.ok(!("error" in parseFormulaDays({ device, level: "middle", days: [] })));
  assert.ok("error" in parseFormulaDays({ device: "phone", level: "lower", days: [] }));
  assert.ok("error" in parseFormulaDays({ device, level: "upper", days: [] }));
  assert.deepEqual(
    timeElsewhere([{ day: "2026-12-23", device, ms: 5 }, { day: "2026-12-23", device: "mac", ms: 7 }, { day: "2026-12-23", device: "pad", ms: 3 }], device),
    { "2026-12-23": 10 },
  );
}

// How well the formulas are known: the same rules as the app's (FormulaMastery.swift).
{
  const { readFileSync } = await import("node:fs");
  const { FORMULA_IDS, FORMULA_MASTERED, FORMULA_WAIT, FORMULAS_MOST, dashboardFormulas, formulaToday, mergeKnown, parseFormulaDays, parseKnown } = await import(
    "../src/lib/tuttles/formulas"
  );
  const swift = (name: string) => readFileSync(new URL(`../ios/Tuttles/Shared/Formulas/${name}.swift`, import.meta.url), "utf8");

  // The same formulas at each level, and the same numbers.
  const sheet = [...(swift("FormulaSheet") + swift("FormulaSheetMore")).matchAll(/id: "([a-z-]+)", levels: (both|\[\.lower\]|\[\.middle\])/g)];
  for (const level of ["lower", "middle"] as const) {
    const ids = sheet.filter((m) => m[2] === "both" || m[2] === `[.${level}]`).map((m) => m[1]);
    assert.deepEqual([...FORMULA_IDS[level]].sort(), ids.sort(), `${level}: FORMULA_IDS isn't what FormulaSheet has`);
  }
  const rules = swift("FormulaMastery");
  for (const [name, n] of [["masteredDays", FORMULA_MASTERED], ["mostADay", FORMULAS_MOST]] as const) {
    assert.ok(rules.includes(`static let ${name} = ${n}\n`), `${name} isn't ${n} in the app`);
  }

  assert.ok(rules.includes(`static let wait = [${FORMULA_WAIT.join(", ")}]\n`), "the waits aren't the app's");

  const day = "2026-12-28";
  const k = (right: number, on: string, due: string, more = {}) => ({ right, seen: Math.max(1, right), missed: 0, day: on, due, owed: false, at: 1, ...more });
  assert.deepEqual(formulaToday("middle", {}, day), { done: 0, total: 15 });
  const ids = FORMULA_IDS.lower;
  const settled = Object.fromEntries(ids.map((id) => [id, k(3, "2026-12-27", "2027-01-02")]));
  assert.deepEqual(formulaToday("lower", settled, day), { done: 0, total: 0 });
  // Mastered is never asked for, even once it's been a while, and extra practice isn't the day's.
  const extra = { ...settled, [ids[0]]: k(3, "2026-12-20", "2026-12-25"), [ids[1]]: k(4, day, "2027-01-04"), [ids[2]]: k(3, day, "2027-01-01"), [ids[3]]: k(2, day, "2026-12-29") };
  assert.deepEqual(formulaToday("lower", extra, day), { done: 0, total: 0 });
  // The one mastered today was the day's.
  assert.deepEqual(formulaToday("lower", { ...settled, [ids[0]]: k(3, day, "2027-01-02") }, day), { done: 1, total: 1 });
  // Two asked today, one of them missed and still to do again.
  const started = { ...settled, [ids[0]]: k(1, day, "2026-12-29"), [ids[1]]: k(0, day, "2026-12-29", { missed: 1, owed: true }) };
  assert.deepEqual(formulaToday("lower", started, day), { done: 1, total: 2 });
  // Four more up today.
  const due = { ...started, ...Object.fromEntries(ids.slice(2, 6).map((id) => [id, k(1, "2026-12-27", day)])) };
  assert.deepEqual(formulaToday("lower", due, day), { done: 1, total: 6 });

  const seen = dashboardFormulas("lower", { known: { ...due, slope: k(3, day, day), nonsense: k(3, day, day), mode: { right: 9, seen: 1 } } }, day);
  // (Mode didn't make sense, so it's one not met: up today too.)
  assert.deepEqual([seen.today, seen.total, "slope" in seen.known, "nonsense" in seen.known, "mode" in seen.known], [{ done: 1, total: 7 }, ids.length, false, false, false]);
  assert.equal(dashboardFormulas("middle", null, day).mastered, 0);

  const merged = mergeKnown({ slope: k(1, day, day, { at: 5 }) }, { slope: k(2, day, day, { at: 4 }), mean: k(1, day, day) });
  assert.deepEqual([merged.slope.right, merged.mean.right], [1, 1]);
  assert.deepEqual(parseKnown({ slope: k(1, "soon", day) }), {});
  const sent = parseFormulaDays({
    device: "0b9f8c1e-1111-4222-8333-444455556666",
    level: "middle",
    days: [{ day, ms: 1, answered: 1, correct: 1, done: true }],
    known: { slope: k(1, day, day) },
  });
  assert.ok(!("error" in sent) && sent.days[0].done && sent.known.slope.right === 1);

  // A day counts once it's done on any device; before mastery it was five minutes.
  const row = (on: string, ms: number, done: boolean) => ({ day: on, ms, answered: 1, correct: 1, done });
  const met = dashboardDays({ level: "lower", today: day, tz, sessions: [], answers: [], progress: [], n: 7,
    formulas: [row("2026-12-22", 300_000, false), row("2026-12-23", 200_000, false), row("2026-12-26", 400_000, false), row(day, 60_000, false), row(day, 50_000, true)] });
  assert.deepEqual(met.map((d) => d.formulasMet), [true, false, false, false, false, false, true]);
}
