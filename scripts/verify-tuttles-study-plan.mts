/**
 * The kids' daily study plan (src/lib/tuttles/study-plan.ts): what each day
 * asks, the order of the practice sections, days off, and checking things off.
 *
 *   npm run verify:tuttles-study-plan
 */

import assert from "node:assert/strict";
import { DAYS_AHEAD, DAYS_BACK, PLAN_END, PLAN_START, checkKey, msByDay, parseCheck, sectionFor, studyDay, studyDays, type StudyDone } from "../src/lib/tuttles/study-plan";
import { addDays } from "../src/lib/words/schedule";

const none: StudyDone = { vocabMs: new Map(), formulas: { today: addDays(PLAN_START, 1), known: {}, days: [] }, passages: new Map(), checks: new Set() };
const noDaysOff = { both: [], lower: [], middle: [] };
const day = (n: number) => addDays(PLAN_START, n);

assert.equal(PLAN_END, "2027-01-10");

// A day asks for vocab, formulas and a section, and each is met on its own.
const did: StudyDone = {
  vocabMs: msByDay([{ day: day(1), ms: 400_000 }, { day: day(1), ms: 200_000 }]),
  formulas: {
    today: day(1),
    // Asked today: one right, and one missed that's still to do again.
    known: {
      slope: { right: 1, seen: 1, missed: 0, day: day(1), due: day(2), owed: false, at: 1 },
      mean: { right: 0, seen: 1, missed: 1, day: day(1), due: day(2), owed: true, at: 1 },
    },
    days: [{ day: day(1), ms: 299_999, answered: 2, done: false }],
  },
  passages: new Map([[day(2), 5]]),
  checks: new Set([checkKey(day(1), "section")]),
};
const one = studyDay("middle", day(1), did, noDaysOff);
assert.deepEqual(one.items.map((i) => [i.id, i.goal, i.amount, i.met]), [["vocab", 600_000, 600_000, true], ["formulas", 15, 1, false], ["section", 1, 1, true]]);
assert.match(one.items[2].title, /Quantitative Reasoning/);
assert.match(one.items[2].detail, /37 questions in 35 minutes/);
assert.match(studyDay("lower", day(1), none, noDaysOff).items[2].detail, /38 questions in 35 minutes/);
assert.ok(studyDay("middle", day(3), did, noDaysOff).items.every((i) => !i.met), "yesterday's doesn't count today");

// Formulas on days gone by: done if a device said so; five minutes' worth before mastery, and not since.
const back = (d: string, ms: number, done: boolean) =>
  studyDay("lower", d, { ...none, formulas: { today: day(5), known: {}, days: [{ day: d, ms, answered: 20, done }] } }, noDaysOff).items[1].met;
assert.deepEqual([back(day(0), 300_000, false), back(day(0), 200_000, false), back(day(2), 400_000, false), back(day(2), 90_000, true)], [true, false, false, true]);

// Reading is done in the app, so it counts its passages rather than being checked off: five are a section at Lower, six at Middle.
const reading = (level: "lower" | "middle") => studyDay(level, day(2), did, noDaysOff).items[2];
assert.deepEqual([reading("lower").kind, reading("lower").byHand, reading("lower").amount, reading("lower").met], ["reading", false, 5, true]);
assert.deepEqual([reading("middle").goal, reading("middle").met], [6, false]);

// The sections go round in order; a day off pushes the rest along, for that kid only.
const order = (level: "lower" | "middle", off = noDaysOff as Parameters<typeof sectionFor>[2]) => [0, 1, 2, 3, 4].map((n) => sectionFor(level, day(n), off));
assert.deepEqual(order("lower"), ["verbal", "quantitative", "reading", "math", "verbal"]);
const travel = { both: [], lower: [day(1)], middle: [] };
assert.deepEqual(order("lower", travel).slice(2), ["quantitative", "reading", "math"]);
assert.deepEqual(order("middle", travel), order("middle"));
assert.deepEqual(studyDay("lower", day(1), none, travel), { day: day(1), off: true, items: [] });

// Nothing is asked before the plan, on the day of the test, or after it.
for (const d of [day(-1), addDays(PLAN_END, 1), addDays(PLAN_END, 9)]) assert.deepEqual(studyDay("lower", d, none), { day: d, off: false, items: [] });

// The week behind and the week ahead, with today between.
const days = studyDays("lower", day(3), none);
assert.equal(days.length, DAYS_BACK + 1 + DAYS_AHEAD);
assert.equal(days[DAYS_BACK].day, day(3));

// Checking off: only what's done by hand, on today or a day just gone.
const today = day(3);
assert.deepEqual(parseCheck({ day: today, item: "section", done: true }, "lower", today), { day: today, item: "section", done: true });
for (const bad of [
  null,
  { day: today, item: "section" },
  { day: today, item: "vocab", done: true },
  { day: day(2), item: "section", done: true },
  { day: day(4), item: "section", done: true },
  { day: day(-1), item: "section", done: true },
  { day: "soon", item: "section", done: true },
]) {
  assert.ok("error" in parseCheck(bad, "lower", today), JSON.stringify(bad));
}

console.log("tuttles study plan: ok");
