/**
 * The likely stanines as they're shown (src/lib/tuttles/stanine-steps.ts):
 * never down, never up more than one at a time, and the same stanines the app
 * makes of what it's sent.
 *
 *   npm run verify:tuttles-stanine-steps
 */

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import type { SectionKind, SectionLevel } from "../src/lib/tuttles/sections";
import { bestShown, climb, firstStep, nextStep, sectionLevels, shareOf, shownDays, stanineOf, type Estimate, type Step } from "../src/lib/tuttles/stanine-steps";

const LEVELS: SectionLevel[] = ["lower", "middle"];
const KINDS: SectionKind[] = ["verbal", "quantitative", "reading", "math"];

// The norms are the app's. Read from its source, so one can't be changed without the other.
const swift = readFileSync(new URL("../ios/Tuttles/Shared/Sections/Stanine.swift", import.meta.url), "utf8");
for (const level of LEVELS) for (const kind of KINDS) {
  const m = swift.match(new RegExp(`\\(\\.${level}, \\.${kind}\\): \\.init\\(none: (\\d+), all: (\\d+), quarter: (\\d+), half: (\\d+), threeQuarters: (\\d+)\\)`));
  assert.ok(m, `${level} ${kind} in Stanine.swift`);
  const [none, all, quarter, half, threeQuarters] = m.slice(1).map(Number);
  // The app's own sum (Stanine.Norm.exact, StanineRange).
  const app = (share: number) => {
    const scaled = none + (all - none) * share;
    const side = scaled >= half ? threeQuarters - half : half - quarter;
    return Math.round(Math.min(9, Math.max(1, 5 + (2 * 0.6745 * (scaled - half)) / side)));
  };
  for (let i = 0; i <= 1000; i++) assert.equal(stanineOf(level, kind, i / 1000), app(i / 1000));
  // What's sent comes out as the stanine it was. (Not every section goes up to a 9: all right is an 8 in some.)
  for (let n = 1; n <= app(1); n++) assert.equal(app(shareOf(level, kind, n)), n, `${level} ${kind} ${n}`);
}

const real = (low: number, high: number, share: number): Estimate => ({ low, high, share });
const step = (low: number, high: number, share: number, work = 100, day = "2026-12-23"): Step => ({ low, high, share, work, day });
const day = "2026-12-24";

// It starts at the real one, or at what they'd been shown if that was better.
assert.deepEqual(firstStep(real(4, 6, 650), null, day, 9), step(4, 6, 650, 9, day));
assert.deepEqual(firstStep(real(3, 6, 640), real(4, 6, 650), day, 9), step(4, 6, 650, 9, day));
assert.equal(firstStep(null, null, day, 9), null);

// Down is nothing; nor is a range that only widens or closes in, or one that's up with nothing more done.
const at = step(4, 6, 650);
assert.equal(nextStep(at, real(3, 5, 600), day, 200), null);
assert.equal(nextStep(at, real(5, 6, 645), day, 200), null);
assert.equal(nextStep(at, real(4, 7, 700), day, 102), null);
assert.equal(nextStep(at, null, day, 200), null);
// A way ahead is one step, then another after more work, though the real one hasn't moved.
const one = nextStep(at, real(6, 8, 760), day, 140)!;
assert.deepEqual([one.low, one.high], [5, 7]);
assert.equal(nextStep(one, real(6, 8, 760), day, 140), null);
const two = nextStep(one, real(6, 8, 760), day, 152)!;
assert.deepEqual([two.low, two.high, two.share], [6, 8, 760]);
assert.equal(nextStep(two, real(6, 8, 760), day, 400), null);
// One end can catch up while the other is already past the real one.
assert.deepEqual([nextStep(step(4, 7, 650), real(5, 6, 660), day, 200)!].map((s) => [s.low, s.high]), [[5, 7]]);

// Whatever the real one does, the shown one only climbs, by one at most.
let seed = 11;
const random = () => ((seed = (seed * 48271) % 2147483647) / 2147483647);
for (let run = 0; run < 300; run++) {
  let last = step(4, 6, 650);
  for (let i = 0; i < 60; i++) {
    const low = 1 + Math.floor(random() * 8), high = low + Math.floor(random() * (10 - low));
    const next = nextStep(last, real(low, high, Math.floor(random() * 1000)), day, last.work + Math.floor(random() * 20));
    if (!next) continue;
    for (const end of ["low", "high"] as const) assert.ok(next[end] - last[end] === 0 || next[end] - last[end] === 1);
    assert.ok(next.low <= next.high && next.low + next.high > last.low + last.high);
    assert.ok(next.low <= Math.max(last.low, low) && next.high <= Math.max(last.high, high));
    last = next;
  }
}
// Two starts from two devices at once: the higher of each.
assert.deepEqual(climb([step(4, 7, 650), step(5, 6, 640)]).map((s) => [s.low, s.high]), [[4, 7], [5, 7]]);

// The chart: led up to where it started, then the steps.
const ds = ["2026-12-18", "2026-12-19", "2026-12-20", "2026-12-21", "2026-12-22", "2026-12-23", "2026-12-24"];
const before = [[2, 7], [4, 6], [3, 5], [5, 8], [2, 4]].map(([low, high], i) => ({ day: ds[i], low, high }));
const drawn = shownDays([step(4, 6, 650), step(5, 6, 660, 200, day)], before, ds);
assert.deepEqual(drawn.map((d) => d.day), ds);
for (let i = 1; i < drawn.length; i++) for (const end of ["low", "high"] as const) assert.ok([0, 1].includes(drawn[i][end] - drawn[i - 1][end]), JSON.stringify(drawn));
assert.deepEqual(drawn.slice(-2).map((d) => [d.low, d.high]), [[4, 6], [5, 6]]);
assert.ok(drawn.every((d) => d.low <= d.high));
assert.deepEqual(shownDays([], before, ds), []);

// What the app kept, only if it makes sense.
const feats = { "stanine.lower.verbal.low": 4, "stanine.lower.verbal.high": 7, "stanine.lower.verbal.share": 690, words: 9 };
assert.deepEqual(bestShown(feats, "lower", "verbal"), real(4, 7, 690));
assert.equal(bestShown(feats, "middle", "verbal"), null);
assert.equal(bestShown({ ...feats, "stanine.lower.verbal.high": 3 }, "lower", "verbal"), null);
assert.equal(bestShown(undefined, "lower", "verbal"), null);

// Where they stand in each, to choose the next practice section by: the usual applicant's until there's something to go by.
const nothing = { sections: [], readings: [], math: [], words: [], bank: 300 };
assert.deepEqual(sectionLevels("lower", "2026-12-27", nothing), { verbal: 5, quantitative: 5, reading: 5, math: 5 });
const some = sectionLevels("lower", "2026-12-27", { ...nothing, sections: [{ kind: "math", day: "2026-12-27", right: 15, of: 30 }, { kind: "reading", day: "2026-12-28", right: 25, of: 25 }] });
assert.ok(some.math < 5 && some.reading === 5);
console.log("ok");
