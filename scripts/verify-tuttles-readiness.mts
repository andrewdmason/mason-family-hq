/**
 * How ready a kid is for each ISEE section (src/lib/tuttles/readiness.ts):
 * when there's a range at all, which way practice moves it, and whether a
 * score lands in it as often as it says.
 *
 *   npm run verify:tuttles-readiness
 */

import assert from "node:assert/strict";
import { firstMet, rangeOn, readiness, READINESS_ORDER, type Evidence, type WordAsked } from "../src/lib/tuttles/readiness";
import { SECTION_FORMAT, type SectionKind } from "../src/lib/tuttles/sections";
import { addDays } from "../src/lib/words/schedule";

const today = "2027-01-05";
const back = (n: number) => addDays(today, -n);
const nothing: Evidence = { sections: [], readings: [], math: [], words: [], bank: 500 };
const taken = (kind: SectionKind, right: number, of: number, ago = 0) => ({ kind, day: back(ago), right, of });
const width = (r: { low: number; high: number } | null) => r!.high - r!.low;
const middle = (r: { low: number; high: number } | null) => (r!.high + r!.low) / 2;

// Nothing done, nothing said, in the test's own order.
assert.deepEqual(readiness("lower", today, nothing), READINESS_ORDER.map((kind) => ({ kind, now: null, days: [] })));

// One whole section is enough for its own range and no other's; a few questions aren't.
const one = { ...nothing, sections: [taken("verbal", 26, 34, 3)] };
assert.ok(rangeOn("lower", "verbal", today, one));
assert.equal(rangeOn("lower", "reading", today, one), null);
assert.equal(rangeOn("lower", "verbal", today, { ...nothing, sections: [taken("verbal", 5, 5)] }), null);
// It starts the day the section was taken.
const days = readiness("lower", today, one)[0].days;
assert.deepEqual([days[0].day, days.length], [back(3), 4]);

// More sections close it up, but never all the way.
const many = { ...nothing, sections: [0, 4, 8, 12, 16].map((ago) => taken("verbal", 26, 34, ago)) };
assert.ok(width(rangeOn("lower", "verbal", today, many)) < width(rangeOn("lower", "verbal", today, one)));
assert.ok(width(rangeOn("lower", "verbal", today, many)) > 0.12);

// Getting better moves it up, and the latest counts most.
const better = { ...nothing, sections: [taken("math", 20, 47, 14), taken("math", 38, 47, 0)] };
const worse = { ...nothing, sections: [taken("math", 38, 47, 14), taken("math", 20, 47, 0)] };
assert.ok(middle(rangeOn("middle", "math", today, better)) > middle(rangeOn("middle", "math", back(7), better)));
assert.ok(middle(rangeOn("middle", "math", today, better)) > middle(rangeOn("middle", "math", today, worse)));

// All right isn't certain, nor is all wrong.
const perfect = rangeOn("lower", "math", today, { ...nothing, sections: [taken("math", 30, 30)] })!;
assert.ok(perfect.low < 0.95 && perfect.high <= 1);
assert.ok(rangeOn("lower", "math", today, { ...nothing, sections: [taken("math", 0, 30)] })!.high > 0.1);

// A section says more than the same score in the game.
const game = { ...nothing, math: Array.from({ length: 60 }, (_, i) => taken("math", i < 24 ? 1 : 0, 1) as Evidence["math"][number]) };
assert.ok(width(rangeOn("middle", "math", today, game)) > width(rangeOn("middle", "math", today, { ...nothing, sections: [taken("math", 24, 60)] })));
assert.equal(firstMet([{ question: "a", n: 1 }, { question: "b", n: 2 }, { question: "a", n: 3 }]).length, 2);

// Vocab: learning the words missed moves Verbal up; missing them again takes it back.
const asked = (item: number, ago: number, right: boolean, dontKnow = false): WordAsked => ({ item: `w:${item}`, day: back(ago), right, dontKnow });
const met = Array.from({ length: 200 }, (_, i) => asked(i, 20, i % 2 === 0));
const again = (ago: number, right: boolean) => Array.from({ length: 100 }, (_, i) => asked(i * 2 + 1, ago, right));
const verbal = (words: WordAsked[], day = today) => rangeOn("middle", "verbal", day, { ...nothing, words });
assert.equal(verbal(met.slice(0, 20)), null);
const learned = [...met, ...again(15, true), ...again(10, true), ...again(3, true)];
assert.ok(middle(verbal(learned)) > middle(verbal(met)) + 0.005);
assert.ok(middle(verbal([...learned, ...again(0, false)])) < middle(verbal(learned)));
// Kept for days beats learned and lost again.
const lost = [...met, ...again(15, true), ...again(10, false), ...again(9, true), ...again(8, true)];
const kept = [...met, ...again(15, true), ...again(10, true), ...again(9, true), ...again(8, true)];
assert.ok(middle(verbal(kept)) > middle(verbal(lost)));
// The same day twice is one day of knowing it.
assert.deepEqual(verbal([...met, ...again(15, true), ...again(15, true)]), verbal([...met, ...again(15, true)]));

// Kids of every strength, their sections a little easier or harder than the
// real one: a real score lands in the range about two times in three.
let seed = 7;
const random = () => ((seed = (seed * 48271) % 2147483647) / 2147483647);
const normal = () => Math.sqrt(-2 * Math.log(random())) * Math.cos(2 * Math.PI * random());
const score = (p: number, of: number) => Array.from({ length: of }, () => random() < p).filter(Boolean).length;
const within = (p: number) => Math.min(0.97, Math.max(0.1, p));
for (const sections of [1, 4]) {
  let landed = 0, tries = 0;
  for (let i = 0; i < 4000; i++) {
    const kind = READINESS_ORDER[i % 4], of = SECTION_FORMAT.middle[kind].questions;
    const p = within(0.67 + 0.17 * normal());
    const range = rangeOn("middle", kind, today, {
      ...nothing,
      sections: Array.from({ length: sections }, (_, n) => taken(kind, score(within(p + 0.06 * normal()), of), of, n * 4)),
    })!;
    const real = score(p, of) / of;
    landed += real >= range.low && real <= range.high ? 1 : 0;
    tries++;
  }
  const share = landed / tries;
  console.log(`after ${sections} section${sections === 1 ? "" : "s"}, a real score is in the range ${Math.round(share * 100)}% of the time`);
  assert.ok(share > 0.6 && share < 0.8);
}
console.log("ok");
