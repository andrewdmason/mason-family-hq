/**
 * Practice test sections (src/lib/tuttles/sections.ts): which comes
 * next, how reading ones are made up, and what a device may send.
 *
 *   npm run verify:tuttles-sections
 */

import assert from "node:assert/strict";
import {
  mergeRetried, minutesFor, missesLeft, parseSectionResults, passageIds, readingId, readingSection, readingSections,
  rushed, sectionPlan, sectionProblems, toReview, type SectionContent, type SectionKind, type SectionLevel, type StoredPassage, type StoredSection,
} from "../src/lib/tuttles/sections";
import { addDays } from "../src/lib/words/schedule";

import lower from "../src/lib/tuttles/sections-content/lower.json";
import middle from "../src/lib/tuttles/sections-content/middle.json";

const none: Record<SectionKind, string[]> = { verbal: [], quantitative: [], reading: [], math: [] };

// Which comes next: the one they need the most help with, within limits.
const KINDS = ["verbal", "quantitative", "reading", "math"] as const;
const stock = (n: number) => Object.fromEntries(KINDS.map((k) => [k, Array.from({ length: n }, (_, i) => `${k}${i + 1}`)])) as typeof none;
const span = (from: string, n: number) => Array.from({ length: n }, (_, i) => addDays(from, i));
const took = (kind: SectionKind, day: string) => ({ section: `${kind}1`, kind, day });
const kinds = (p: { kind: SectionKind }[]) => p.map((s) => s.kind);
const level = { verbal: 6, quantitative: 4, reading: 7, math: 3 };
const round = [took("verbal", "2026-03-01"), took("quantitative", "2026-03-02"), took("reading", "2026-03-04"), took("math", "2026-03-05")];
const days = span("2026-03-06", 14);
let plan = sectionPlan(round, stock(9), level, days);
// The lowest again the day after, but not a third day running; and Verbal once it's been a week.
assert.deepEqual(kinds(plan.slice(0, 3)), ["math", "quantitative", "verbal"]);
assert.equal(plan[0].section, "math2");
assert.equal(plan.length, 14);
assert.equal(new Set(plan.map((s) => s.section)).size, 14);
const whole = [...round, ...plan.map((s, i) => ({ kind: s.kind, day: days[i] }))];
for (const day of days) {
  const week = whole.filter((t) => t.day > addDays(day, -7) && t.day <= day).map((t) => t.kind);
  for (const k of KINDS) assert.ok(week.filter((w) => w === k).length <= 3, `${k} in the week to ${day}`);
}
for (let i = 2; i < whole.length; i++) assert.ok(new Set(whole.slice(i - 2, i + 1).map((t) => t.kind)).size > 1);
// As another falls behind it takes over.
assert.equal(sectionPlan(round, stock(9), { ...level, quantitative: 2 }, days)[0].kind, "quantitative");
// One asked for goes first, unless there are none.
assert.equal(sectionPlan(round, stock(9), level, days, { "2026-03-06": "reading" })[0].kind, "reading");
assert.equal(sectionPlan(round, { ...stock(9), reading: [] }, level, days, { "2026-03-06": "reading" })[0].kind, "math");
// With none taken, each has a turn, the lowest first.
assert.deepEqual(kinds(sectionPlan([], stock(9), level, days).slice(0, 4)), ["math", "quantitative", "verbal", "reading"]);
// One that runs out leaves its days to the rest, even past the limits; and none is given twice.
plan = sectionPlan(round, { ...stock(9), math: ["math1", "math2"] }, level, days);
assert.equal(plan.filter((s) => s.kind === "math").length, 1);
assert.ok(plan.every((s) => s.section));
plan = sectionPlan([], { ...none, reading: ["r1", "r2", "r3", "r4"] }, level, span("2027-01-05", 6));
assert.deepEqual(plan.map((s) => s.section), ["r1", "r2", "r3", "r4", null, null]);
assert.deepEqual(sectionPlan(round, stock(9), level, []), []);

// Reading sections: whole tests from the end of the book, leaving out any part read, then the leftovers.
const book = [1, 2, 3].flatMap((t) => [1, 2, 3, 4, 5].map((n) => `lb-0${t}-${n}`)).concat("lb-9-5");
let ids = readingSections("lower", book, new Set(["lb-01-1"]));
assert.deepEqual(ids.map((i) => passageIds(i)[0]), ["lb-03-1", "lb-02-1", "lb-9-5"]);
assert.ok(ids.every((i) => passageIds(i).length === 5));
ids = readingSections("lower", book, new Set(book));
assert.deepEqual(ids, []);
assert.deepEqual(passageIds("lb-v1"), []);

const passage = (id: string): StoredPassage => ({
  id, title: `T ${id}`, source: "made up", paragraphs: ["One two."],
  questions: Array.from({ length: 5 }, (_, i) => ({
    id: `${id}-q${i}`, kind: "main", stem: "?", answer: 0, why: "Because.", evidence: ["One"],
    choices: [{ text: "a" }, ...["b", "c", "d"].map((text) => ({ text, trap: "narrow", why: "No." }))],
  })),
});
const made = readingSection(readingId(["a-1", "a-2", "a-3", "a-4", "a-5"]), "lower", [1, 2, 3, 4, 5].map((n) => passage(`a-${n}`)))!;
assert.equal(made.questions.length, 25);
assert.equal(made.minutes, 25);
assert.deepEqual([made.questions[0].passage, made.questions[24].passage], [0, 4]);
assert.equal(made.questions[0].choices[1].trap, "Too narrow");
assert.equal(readingSection("reading:gone-1", "lower", []), null);
// A short section keeps the test's pace.
assert.equal(minutesFor("lower", "verbal", 34), 20);
assert.equal(minutesFor("middle", "math", 24), 20);

// What a device sends.
const good = { section: "v1", level: "lower", kind: "verbal", picked: [0, -1, 2], retried: [-1, 1, -1], questionMs: [5, 0, 9], late: [2, 2], correct: 2, inTime: 1, total: 3, ms: 14, at: "2026-12-24T20:00:00Z" };
const parsed = parseSectionResults({ results: [good, { ...good, section: "v2", picked: [0] }, { ...good, section: "v3", inTime: 3 }, null] });
assert.ok("results" in parsed);
assert.equal(parsed.results.length, 1);
assert.equal(parsed.dropped, 3);
assert.deepEqual(parsed.results[0].late, [2]);
// What was done, step by step. An older app sends none, and bad ones don't lose the result.
assert.equal(parsed.results[0].steps, null);
const sentSteps = (steps: unknown) => {
  const r = parseSectionResults({ results: [{ ...good, steps }] });
  assert.ok("results" in r && r.results.length === 1);
  return r.results[0].steps;
};
const did = [{ at: 0, do: "open", q: 0 }, { at: 5, do: "pick", q: 0, pick: 1 }, { at: 5, do: "away" }, { at: 5, do: "back", away: 4000 }, { at: 9, do: "finish" }];
assert.deepEqual(sentSteps(did), did);
for (const bad of [{ at: -1, do: "open" }, { at: 0, do: "shout" }, { at: 0, do: "open", q: 3 }, { at: 0, do: "pick", q: 0, pick: 9 }, null]) assert.equal(sentSteps([...did, bad]), null);
assert.ok("error" in parseSectionResults({}));
assert.deepEqual(mergeRetried([-1, 2, -1], [1, 0, -1]), [1, 2, -1]);
// What the kid has left to go over, and what's in the queue to go over with a parent.
assert.equal(missesLeft({ total: 5, correct: 2, retried: [-1, 3, -1, 0, -1], reviewed: [] }), 1);
assert.equal(missesLeft({ total: 5, correct: 5, retried: [-1, -1, -1, -1, -1], reviewed: [] }), 0);
assert.equal(missesLeft({ total: 5, correct: 2, retried: [-1, -1, -1, -1, -1], reviewed: [1, 3, 4] }), 0, "all gone over with a parent");
assert.equal(missesLeft({ total: 5, correct: 2, retried: [-1, 3, -1, -1, -1], reviewed: [1, 4] }), 1, "one done both ways is still one");
// Racing through: 25 questions worked at 48 seconds each, then 13 tapped at two, with most of a quarter of an hour left.
const racedMs = Array.from({ length: 38 }, (_, i): number => (i < 25 ? 48_000 : 2_000));
const allA = (n: number, passage?: (i: number) => number) => Array.from({ length: n }, (_, i) => ({ id: `${i}`, skill: "", stem: "", choices: [], answer: 0, why: "", ...(passage ? { passage: passage(i) } : {}) }));
const quant = { kind: "quantitative" as const, minutes: 35, questions: allA(38) };
const raced = (right: number, ms = racedMs) => rushed({ picked: ms.map((_, i) => (i < 25 + right ? 0 : 1)), questionMs: ms }, quant).length;
assert.equal(raced(3), 13);
assert.equal(raced(10), 0, "quick and mostly right is only quick");
assert.equal(raced(3, racedMs.map((ms, i) => (i < 25 ? ms + 33_500 : ms))), 0, "guessing once the time's nearly gone");
assert.equal(raced(3, racedMs.map((ms, i) => (i === 37 ? 14 * 60_000 : ms))), 12, "sitting out the clock on the last doesn't hide the rest");
assert.equal(rushed({ picked: Array(10).fill(1), questionMs: Array.from({ length: 10 }, (_, i) => (i < 5 ? 40_000 : 9_000)) }, { kind: "reading", minutes: 25, questions: allA(10, (i) => Math.floor(i / 5)) }).length, 5, "a passage not read");
assert.equal(toReview([{ total: 34, correct: 27, reviewed: [] }, { total: 38, correct: 18, reviewed: [1, 4] }]), 25);

// What's refused before it's loaded.
const content = (over: object): SectionContent => ({
  title: "T", source: "S",
  questions: [{ id: "q1", skill: "Fractions", stem: "What is $1 + 1$?", answer: 1, why: "It's 2.", choices: [{ text: "1", why: "No." }, { text: "2" }, { text: "3", why: "No." }, { text: "\\$4", why: "No." }], ...over }],
});
assert.deepEqual(sectionProblems("math", content({})), []);
assert.equal(sectionProblems("math", content({ stem: "It costs $5." })).length, 1);
assert.equal(sectionProblems("verbal", content({ stem: "It costs $5." })).length, 0);
assert.equal(sectionProblems("math", content({ stem: "What [?]" })).length, 1);
assert.equal(sectionProblems("math", content({ answer: 0 })).length, 2);

// The ones written for Tuttles: enough of each kind, every question fit to ask.
for (const [level, sections] of Object.entries({ lower, middle }) as [SectionLevel, StoredSection[]][]) {
  assert.equal(new Set(sections.map((s) => s.id)).size, sections.length);
  for (const s of sections) assert.deepEqual(sectionProblems(s.kind, s.section), [], s.id);
  assert.equal(sections.filter((s) => s.kind === "verbal").length, 5);
  assert.ok(sections.filter((s) => s.kind === "quantitative").length >= 4, level);
  assert.ok(sections.filter((s) => s.kind === "math").length >= 3, level);
  const ids = sections.flatMap((s) => s.section.questions.map((q) => q.id));
  assert.equal(new Set(ids).size, ids.length, `${level}: a question is in two sections`);
}

console.log("sections: all good");
