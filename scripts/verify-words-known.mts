/**
 * Checks the estimate of how many of the most important words a kid knows
 * (src/lib/words/known.ts) against made-up students whose words are known
 * exactly: it should land near the truth, for a guesser too.
 *
 *   npm run verify:words-known
 */
import { wordsFor } from "@/lib/words/content";
import { estimateKnown, type KnownAnswer } from "@/lib/words/known";
import { addDays } from "@/lib/words/schedule";

let failures = 0;
function check(ok: boolean, what: string) {
  if (!ok) failures++;
  console.log(`  ${ok ? "ok  " : "FAIL"} ${what}`);
}

function rng(seed: number) {
  let s = seed;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}

const words = wordsFor("middle");
const core = words.filter((w) => w.tier === "core");
const START = "2026-11-20";

/** Knows `share` of the words to begin with, has met `met` of them, and holds what's learned `holds` of the time. */
function student(seed: number, share: number, met: number, holds: number) {
  const rand = rng(seed);
  const answers: KnownAnswer[] = [];
  let truth = 0;
  words.forEach((w, i) => {
    const knew = rand() < share;
    if (w.tier === "core" && knew) truth++;
    if (i >= met) return;
    const ask = (day: number, knows: boolean) =>
      answers.push({ item: w.id, day: addDays(START, day), result: knows || rand() < 0.25 ? "correct" : "wrong" });
    ask(i % 10, knew);
    if (answers[answers.length - 1].result === "correct") return;
    // Only a word that's been missed is taught.
    const learned = rand() < holds;
    if (w.tier === "core" && learned) truth++;
    for (const later of [1, 4, 12, 22]) ask((i % 10) + later, learned);
  });
  answers.sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
  return { answers, truth };
}

for (const [share, met, holds] of [[0.3, 250, 0.5], [0.3, 400, 0.9], [0.5, 300, 0.7], [0, 300, 0]] as const) {
  let off = 0;
  const RUNS = 40;
  for (let s = 1; s <= RUNS; s++) {
    const { answers, truth } = student(s, share, met, holds);
    off += (estimateKnown(words, answers, new Set())!.known - truth) / RUNS;
  }
  check(Math.abs(off) <= 20, `knows ${share}, met ${met}, holds ${holds}: off by ${off.toFixed(1)} of ${core.length} on average`);
}

const { answers } = student(1, 0.3, 250, 0.5);
const plain = estimateKnown(words, answers, new Set())!;
check(estimateKnown(words, answers.slice(0, 20), new Set()) === null, "too little to go on says nothing");
check([plain.known, plain.started, plain.ready].every((n) => n % 5 === 0 && n >= 0 && n <= plain.total), "to the nearest five, within the total");
check(estimateKnown(words, answers, new Set(core.map((w) => w.id)))!.known === plain.total, "words skipped as known count as known");
check(estimateKnown(words, [...answers, { item: "p:un", day: START, result: "wrong" }], new Set())!.known === plain.known, "word parts aren't words");

if (failures) {
  console.log(`${failures} failed`);
  process.exit(1);
}
console.log("words known: ok");
