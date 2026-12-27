/**
 * The kids' daily study plan (src/lib/tuttles/study-plan.ts): what each day
 * asks, the order of the practice sections, days off, and checking things off.
 *
 *   npm run verify:tuttles-study-plan
 */

import assert from "node:assert/strict";
import { DAYS_AHEAD, DAYS_BACK, PLAN_END, PLAN_START, checkKey, parseCheck, sectionFor, studyDay, studyDays, type SectionsDone, type StudyDone } from "../src/lib/tuttles/study-plan";
import { FORMULA_IDS } from "../src/lib/tuttles/formulas";
import { parseGames, topGames, type TimesFacts } from "../src/lib/tuttles/times";
import { addDays } from "../src/lib/words/schedule";

const none: StudyDone = { vocab: new Map(), formulas: { today: addDays(PLAN_START, 1), known: {}, days: [] }, times: { facts: {}, days: [] }, sections: { today: addDays(PLAN_START, 1), taken: new Map(), next: null }, checks: new Set() };
const noDaysOff = { both: [], lower: [], middle: [] };
const day = (n: number) => addDays(PLAN_START, n);

assert.equal(PLAN_END, "2027-01-10");

// A day asks for vocab, formulas and a section, and each is met on its own.
const did: StudyDone = {
  vocab: new Map([[day(1), { answered: 64, done: true }], [day(2), { answered: 49, done: false }], [day(0), { answered: 26, done: true }]]),
  formulas: {
    today: day(1),
    // Asked today: one right, and one missed that's still to do again.
    known: {
      slope: { right: 1, seen: 1, missed: 0, day: day(1), due: day(2), owed: false, at: 1 },
      mean: { right: 0, seen: 1, missed: 1, day: day(1), due: day(2), owed: true, at: 1 },
    },
    days: [{ day: day(1), ms: 299_999, answered: 2, done: false }],
  },
  times: { facts: {}, days: [{ day: day(1), correct: 30, goal: 25 }] },
  sections: none.sections,
  checks: new Set([checkKey(day(1), "section")]),
};
const one = studyDay("middle", day(1), did, noDaysOff);
assert.deepEqual(one.items.map((i) => [i.id, i.goal, i.amount, i.met]), [["vocab", 50, 64, true], ["formulas", 15, 1, false], ["times", 25, 30, true], ["section", 1, 1, true]]);
// One short isn't done; a day done by the ten minutes, as it was asked before, is. More than it asks is only suggested, to one kid.
const vocab = (level: "lower" | "middle", n: number) => studyDay(level, day(n), did, noDaysOff).items[0];
assert.deepEqual([vocab("middle", 2).amount, vocab("middle", 2).met, vocab("middle", 0).amount, vocab("middle", 0).met], [49, false, 50, true]);
assert.deepEqual([vocab("middle", 1).detail, vocab("lower", 1).detail], ["", ""]);
// More than fifty is two halves, the questions going to the first until it's done.
const halves = (goal: number, answered: number) =>
  studyDay("middle", day(5), { ...none, vocab: new Map([[day(5), { answered, goal, done: answered >= goal }]]) }, noDaysOff)
    .items.filter((i) => i.id.startsWith("vocab"))
    .map((i) => [i.title, i.kind, i.goal, i.amount, i.met, i.after]);
const part = (n: 1 | 2, goal: number, amount: number, met: boolean, after: number) => [`Vocab, part ${n}`, n === 1 ? "vocab" : "vocab2", goal, amount, met, after];
assert.deepEqual(halves(90, 30), [part(1, 45, 30, false, 0), part(2, 45, 0, false, 45)]);
assert.deepEqual(halves(90, 48), [part(1, 45, 45, true, 0), part(2, 45, 3, false, 45)]);
assert.deepEqual(halves(55, 55), [part(1, 28, 28, true, 0), part(2, 27, 27, true, 28)]);
assert.deepEqual(halves(50, 30), [["Vocab", "vocab", 50, 30, false, undefined]]);
assert.match(one.items[3].title, /Quantitative Reasoning/);
assert.match(one.items[3].detail, /^35 minutes, on Test/);
assert.match(studyDay("lower", day(1), none, noDaysOff).items[3].detail, /^35 minutes, on Test/);
assert.ok(studyDay("middle", day(3), did, noDaysOff).items.every((i) => !i.met), "yesterday's doesn't count today");

// Once they're all mastered, the day doesn't ask for any.
const mastered = Object.fromEntries(FORMULA_IDS.lower.map((id) => [id, { right: 3, seen: 3, missed: 0, day: day(0), due: day(5), owed: false, at: 1 }]));
const free = (n: number) => studyDay("lower", day(n), { ...none, formulas: { today: day(1), known: mastered, days: [] } }, noDaysOff).items.map((i) => i.id);
assert.deepEqual([free(1), free(7)], [["vocab", "times", "section"], ["vocab", "times", "section"]]);

// Formulas on days gone by: done if a device said so; five minutes' worth before mastery, and not since.
const back = (d: string, ms: number, done: boolean) =>
  studyDay("lower", d, { ...none, formulas: { today: day(5), known: {}, days: [{ day: d, ms, answered: 20, done }] } }, noDaysOff).items[1].met;
assert.deepEqual([back(day(0), 300_000, false), back(day(0), 200_000, false), back(day(2), 400_000, false), back(day(2), 90_000, true)], [true, false, false, true]);

// Times Tables: asked for from the plan's first day, counting what was answered before it was; of Oscar only, less as the facts are known, and gone once they are.
const facts = (known: number): TimesFacts =>
  Object.fromEntries(
    Array.from({ length: 11 }, (_, a) => Array.from({ length: 11 - a }, (_, b) => `${a + 2}x${a + b + 2}`))
      .flat()
      .map((key, i) => [key, { stage: i < known ? 3 : 2, seen: 4, missed: 0, due: "", moved: "", ms: 2000, at: 1 }]),
  );
const tables = (level: "lower" | "middle", n: number, known: number, days: StudyDone["times"]["days"] = []) =>
  studyDay(level, day(n), { ...none, times: { facts: facts(known), days } }, noDaysOff).items.find((i) => i.id === "times");
const first = tables("lower", 0, 0, [{ day: day(0), correct: 30, goal: null }, { day: day(0), correct: 15, goal: null }]);
assert.deepEqual([first?.goal, first?.amount, first?.met], [40, 45, true]);
assert.equal(tables("lower", 0, 0)?.met, false);
assert.deepEqual([0, 20, 33, 50, 62].map((k) => tables("lower", 1, k)?.goal), [40, 30, 20, 10, 10]);
assert.deepEqual([0, 33, 66].map((k) => tables("middle", 1, k)), [undefined, undefined, undefined]);
assert.equal(tables("middle", 1, 0, [{ day: day(1), correct: 25, goal: 25 }])?.met, true, "a day that asked him keeps what he did");
assert.deepEqual([63, 66].map((k) => tables("lower", 1, k)), [undefined, undefined]);
// What the day asked for is settled once it's started: facts slipping since don't undo it. Two devices add up.
const both = tables("lower", 1, 0, [{ day: day(1), correct: 12, goal: 20 }, { day: day(1), correct: 8, goal: 20 }, { day: day(2), correct: 50, goal: 40 }]);
assert.deepEqual([both?.goal, both?.amount, both?.met], [20, 20, true]);
assert.equal(tables("lower", 1, 0, [{ day: day(1), correct: 9, goal: 0 }]), undefined, "a day that asked nothing");

// The section is taken in the app. A day it was done says which and how it went, and the days ahead go down Practice Tests' own order.
const slot = (kind: "verbal" | "quantitative" | "reading" | "math") => ({ kind, questions: 34, minutes: 20 });
const withSections = (sections: Partial<SectionsDone>, off = noDaysOff as Parameters<typeof sectionFor>[2]) =>
  studyDays("lower", day(3), { ...none, sections: { today: day(3), taken: new Map(), next: [slot("reading"), slot("math"), slot("verbal")], ...sections } }, off)
    .map((d) => d.items.find((i) => i.id === "section"));
const title = (i: number, items: ReturnType<typeof withSections>) => items[DAYS_BACK + i]?.title;
let items = withSections({});
assert.deepEqual([items[DAYS_BACK]?.byHand, items[DAYS_BACK]?.met, items[DAYS_BACK]?.detail], [false, false, "20 minutes"]);
assert.deepEqual([0, 1, 2, 3].map((i) => title(i, items)), ["Practice test: Reading Comprehension", "Practice test: Mathematics Achievement", "Practice test: Verbal Reasoning", undefined], "none asked once they run out");
assert.deepEqual([title(-1, items), items[DAYS_BACK - 1]?.met], ["Practice test", false], "a day missed");
items = withSections({ taken: new Map([[day(3), { kind: "quantitative", correct: 30, total: 38, left: 0 }], [day(2), { kind: "verbal", correct: 20, total: 34, left: 0 }]]) });
assert.deepEqual([title(0, items), items[DAYS_BACK]?.detail, items[DAYS_BACK]?.met], ["Practice test: Quantitative Reasoning", "30 of 38 right.", true]);
assert.deepEqual([title(-1, items), title(1, items)], ["Practice test: Verbal Reasoning", "Practice test: Reading Comprehension"], "today's done, so tomorrow is the next one");
// Taken, but it doesn't count until its misses have been gone over. How it went is there either way, and it isn't asked for again.
items = withSections({ taken: new Map([[day(3), { kind: "quantitative", correct: 30, total: 38, left: 1 }]]) });
assert.deepEqual([title(0, items), items[DAYS_BACK]?.detail, items[DAYS_BACK]?.met, items[DAYS_BACK]?.amount], ["Practice test: Quantitative Reasoning", "1 miss to go over", false, 0]);
assert.deepEqual([items[DAYS_BACK]?.score, title(1, items)], [{ correct: 30, total: 38 }, "Practice test: Reading Comprehension"]);
items = withSections({ taken: new Map([[day(3), { kind: "quantitative", correct: 18, total: 38, left: 0, rushed: 13 }]]) });
assert.deepEqual(items[DAYS_BACK]?.score, { correct: 18, total: 38, rushed: 13 });
items = withSections({}, { both: [day(4)], lower: [], middle: [] });
assert.deepEqual([title(1, items), title(2, items)], [undefined, "Practice test: Mathematics Achievement"], "a day off moves the rest along");

// With none in the app, they go round in the test's order and are checked off by hand; a day off pushes the rest along, for that kid only.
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
  { day: day(4), item: "section", done: true },
  { day: day(-1), item: "section", done: true },
  { day: "soon", item: "section", done: true },
]) {
  assert.ok("error" in parseCheck(bad, "lower", today), JSON.stringify(bad));
}

// Times Tables' top 10s: the games it takes in, and who's on them.
const G = (n: number) => `0b1e6c1e-6b0b-4e0c-9c55-0d7c2e5b8a${String(n).padStart(2, "0")}`;
const noon = Date.parse("2026-12-24T20:00:00Z");
assert.deepEqual(
  parseGames([{ id: G(1).toUpperCase(), at: noon + 5000, points: 10, level: 2 }, { id: G(2), at: noon, points: 0, level: 1 }, { id: "x", at: noon, points: 5, level: 1 }, { id: G(3), at: 1.5, points: 5, level: 1 }, null], noon),
  [{ id: G(1), at: noon, points: 10, level: 2 }],
);
assert.deepEqual(parseGames(undefined), []);
const kids = new Map([["o", "Oscar Mason"], ["s", "Sebastian"]]);
const games = [
  { id: G(1), userId: "o", at: noon, points: 300, level: 3 },
  { id: G(2), userId: "s", at: noon - 1000, points: 300, level: 3 },
  { id: G(3), userId: "s", at: noon - 86_400_000, points: 900, level: 5 },
  { id: G(4), userId: "someone", at: noon, points: 5000, level: 9 },
];
const tops = topGames(games, kids, "o", "2026-12-24", "America/Los_Angeles");
assert.deepEqual(tops.all.map((g) => g.id), [G(3), G(2), G(1)]);
assert.deepEqual(tops.today.map((g) => g.id), [G(2), G(1)]);
assert.deepEqual(tops.today[1], { id: G(1), name: "Oscar", me: true, points: 300, at: noon });

console.log("tuttles study plan: ok");
