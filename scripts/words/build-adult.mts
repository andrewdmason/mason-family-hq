/**
 * The parents' words: turns the hand-written bank (adult/stage-*.json, 25
 * words a file, in the order they're met) into the file the app reads,
 * src/lib/words/content/adult.json, in the same shape as the kids'
 * (build.mts). Checks every question on the way and writes nothing if one is
 * wrong.
 *
 *   tsx scripts/words/build-adult.mts
 *
 * A word is asked three ways: its nearest synonym (syn1), a sentence to
 * complete (sc1, whose wrong answers are other hard words, so the answer
 * isn't the only one that looks the part), and its meaning in a phrase (syn2).
 * There are no word parts and no decoys: the bank is small and every choice
 * was written for its question.
 */
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.join(here, "../../src/lib/words/content");

const TRAPS = ["opposite", "lookalike", "soundalike", "root", "related", "tone", "strength", "broad", "other-meaning"];
const BLANK = "_____";

/** A wrong answer: what it says, which kind of trap it is, and why it's wrong. */
type Wrong = [text: string, trap: string, why: string];
/** `a`: the answer to a synonym question. `s`: a sentence with its blank, whose answer is the word. */
type Asked = { a?: string; s?: string; x: Wrong[]; tip: string };
type Written = {
  w: string;
  pos: string;
  tone: "positive" | "negative" | "neutral";
  m: string;
  ex: string;
  hook: string;
  syn1: Asked;
  sc1: Asked;
  syn2: Asked;
};

const norm = (s: string) => s.trim().toLowerCase();
const problems: string[] = [];

function form(word: string, key: "syn1" | "sc1" | "syn2", asked: Asked) {
  const where = `${word} ${key}`;
  const sentence = key === "sc1";
  const answer = sentence ? word : (asked.a ?? "");
  const stem = sentence ? (asked.s ?? "") : word.toUpperCase();
  const texts = asked.x.map((t) => norm(t[0]));
  if (!answer) problems.push(`${where} has no answer`);
  if (sentence && stem.split(BLANK).length !== 2) problems.push(`${where} needs exactly one blank`);
  if (!sentence && norm(answer).includes(norm(word))) problems.push(`${where} gives the word away in its answer`);
  if (asked.x.length !== 3) problems.push(`${where} has ${asked.x.length} wrong answers`);
  if (new Set(texts).size !== texts.length) problems.push(`${where} repeats a wrong answer`);
  if (texts.includes(norm(answer)) || texts.includes(norm(word))) problems.push(`${where} has the answer among its wrong answers`);
  for (const [text, trap, why] of asked.x) {
    if (!text || !why) problems.push(`${where} has a wrong answer with nothing written for it`);
    if (!TRAPS.includes(trap)) problems.push(`${where} calls a trap "${trap}"`);
  }
  if (!asked.tip) problems.push(`${where} has no tip`);
  return { kind: sentence ? "sc" : "syn", stem, answer, traps: asked.x.map(([text, trap, why]) => ({ text, trap, why })), tip: asked.tip };
}

const files = readdirSync(path.join(here, "adult"))
  .filter((f) => /^stage-\d+\.json$/.test(f))
  .sort((a, b) => parseInt(a.slice(6)) - parseInt(b.slice(6)));
const written = files.flatMap((f) => JSON.parse(readFileSync(path.join(here, "adult", f), "utf8")) as Written[]);

// A word the kids are learning isn't one for this bank.
const kids = new Set(
  ["lower", "middle"].flatMap((level) => (JSON.parse(readFileSync(path.join(out, `${level}.json`), "utf8")) as { word: string }[]).map((w) => norm(w.word))),
);
const seen = new Set<string>();
const words = written.map((w, i) => {
  if (seen.has(norm(w.w))) problems.push(`${w.w} is here twice`);
  if (kids.has(norm(w.w))) problems.push(`${w.w} is one of the kids' words`);
  seen.add(norm(w.w));
  if (!w.pos || !w.m || !w.ex || !w.hook) problems.push(`${w.w} is missing its part of speech, meaning, example or hook`);
  if (!["positive", "negative", "neutral"].includes(w.tone)) problems.push(`${w.w} has the tone "${w.tone}"`);
  return {
    id: `w:${norm(w.w)}`,
    type: "word",
    word: w.w,
    pos: w.pos,
    meaning: w.m,
    example: w.ex,
    hook: w.hook,
    tone: w.tone,
    parts: [],
    tier: "core",
    rank: i + 1,
    // In the order they're asked (pickForm in src/lib/words/schedule.ts).
    forms: { syn1: form(w.w, "syn1", w.syn1), sc1: form(w.w, "sc1", w.sc1), syn2: form(w.w, "syn2", w.syn2) },
  };
});

if (problems.length > 0) {
  console.error(problems.map((p) => `  ${p}`).join("\n"));
  console.error(`${problems.length} problems: nothing written`);
  process.exit(1);
}
writeFileSync(path.join(out, "adult.json"), JSON.stringify(words));
console.log(`wrote ${words.length} words from ${files.length} files`);
