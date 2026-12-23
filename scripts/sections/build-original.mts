/**
 * Practice test sections made of questions written for Tuttles, so there's one
 * of every kind to take whether or not any from a book have been loaded
 * (tuttles_sections). Nothing here is from a published test: Math's bank
 * (ios/Tuttles/Shared/Math/MathAssets/bank, with its lessons) and Vocab's
 * (src/lib/words/content) dealt out into sections of the test's length.
 *
 *   npx tsx --tsconfig scripts/tsconfig.json scripts/sections/build-original.mts
 *
 * Writes src/lib/tuttles/sections-content/{lower,middle}.json. The same input
 * always gives the same sections: results are kept by a question's place, so
 * once any have been taken, don't deal them out again under the same ids.
 */

import { readFileSync, writeFileSync } from "node:fs";
import { SECTION_FORMAT, sectionProblems, type SectionLevel, type SectionQuestion, type StoredSection } from "../../src/lib/tuttles/sections";

const root = new URL("../../", import.meta.url);
const read = (path: string) => JSON.parse(readFileSync(new URL(path, root), "utf8"));

/** Shuffled the same way every time (mulberry32). */
function shuffler(seed: number) {
  let a = seed;
  const random = () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  return <T,>(list: T[]): T[] => {
    const out = [...list];
    for (let i = out.length - 1; i > 0; i--) {
      const j = Math.floor(random() * (i + 1));
      [out[i], out[j]] = [out[j], out[i]];
    }
    return out;
  };
}

type Trap = { text: string; why: string };
type Form = { kind: "syn" | "sc"; stem: string; answer: string; traps: Trap[]; tip: string };
type Word = { id: string; word: string; meaning: string; forms: Record<string, Form> };
type MathQ = {
  id: string; section: "qr" | "ma"; topic: string; type: string; prompt: string; columnA: string | null; columnB: string | null;
  choices: string[]; answer: number; explanation: string; difficulty: number; diagram: unknown;
};
type Lesson = { wrong: Record<string, string>; steps: string[]; idea: string };

function verbal(level: SectionLevel, shuffle: ReturnType<typeof shuffler>): SectionQuestion[][] {
  const size = SECTION_FORMAT[level].verbal.questions;
  const words = shuffle(read(`src/lib/words/content/${level}.json`) as Word[]);
  const used = new Set<string>();
  const take = (kind: "syn" | "sc", n: number): SectionQuestion[] => {
    const out: SectionQuestion[] = [];
    for (const w of words) {
      if (out.length === n) break;
      if (used.has(w.id)) continue;
      const form = Object.values(w.forms).find((f) => f.kind === kind && f.traps.length === 3);
      if (!form) continue;
      used.add(w.id);
      const choices = shuffle([{ text: form.answer }, ...form.traps.map((t) => ({ text: t.text, why: t.why }))]);
      out.push({
        id: `${w.id}:${kind}`,
        skill: kind === "syn" ? "Synonyms" : "Sentence completion",
        stem: form.stem,
        choices,
        answer: choices.findIndex((c) => !("why" in c)),
        why: `${w.word[0].toUpperCase()}${w.word.slice(1)} means ${w.meaning}.`,
        tip: form.tip,
      });
    }
    return out;
  };
  // The test's own order: synonyms, then sentences to complete.
  return Array.from({ length: 5 }, () => [...take("syn", Math.ceil(size / 2)), ...take("sc", Math.floor(size / 2))]);
}

function maths(level: SectionLevel, kind: "quantitative" | "math", shuffle: ReturnType<typeof shuffler>): SectionQuestion[][] {
  const size = SECTION_FORMAT[level][kind].questions;
  const bank = (read(`ios/Tuttles/Shared/Math/MathAssets/bank/math-${level}.json`).questions as MathQ[]).filter((q) => q.section === (kind === "math" ? "ma" : "qr"));
  const lessons = read(`ios/Tuttles/Shared/Math/MathAssets/bank/teach-${level}.json`).lessons as Record<string, Lesson>;
  const sizes: number[] = [];
  // What's left over makes a shorter one, if it's most of a section.
  for (let left = bank.length; left >= size * 0.6 && sizes.length < 5; left -= size) sizes.push(Math.min(size, left));
  const sections: MathQ[][] = sizes.map(() => []);
  // Dealt a topic at a time to whichever is emptiest, so each has some of everything.
  const byTopic = shuffle(bank).sort((a, b) => Number(a.type === "comparison") - Number(b.type === "comparison") || a.topic.localeCompare(b.topic));
  const seen = sizes.map(() => new Set<string>());
  for (const q of byTopic) {
    const open = sizes.map((n, i) => i).filter((i) => sections[i].length < sizes[i] && !seen[i].has(q.prompt));
    if (open.length === 0) continue;
    const to = open.reduce((a, b) => (sections[b].length / sizes[b] < sections[a].length / sizes[a] ? b : a));
    sections[to].push(q);
    seen[to].add(q.prompt);
  }
  return sections.map((qs) =>
    // Comparisons come last on the test, and the rest get harder as they go.
    shuffle(qs)
      .sort((a, b) => Number(a.type === "comparison") - Number(b.type === "comparison") || a.difficulty - b.difficulty)
      .map((q) => {
        const lesson = lessons[q.id];
        return {
          id: q.id,
          skill: q.type === "comparison" ? "Comparisons" : q.topic[0].toUpperCase() + q.topic.slice(1),
          stem: q.prompt,
          ...(q.columnA != null && q.columnB != null ? { columnA: q.columnA, columnB: q.columnB } : {}),
          choices: q.choices.map((text, i) => (i === q.answer ? { text } : { text, why: lesson.wrong[text] })),
          answer: q.answer,
          why: q.explanation,
          steps: lesson.steps,
          tip: lesson.idea,
          ...(q.diagram ? { diagram: q.diagram } : {}),
        };
      }),
  );
}

for (const [n, level] of (["lower", "middle"] as const).entries()) {
  const shuffle = shuffler(20270111 + n);
  const all = { verbal: verbal(level, shuffle), quantitative: maths(level, "quantitative", shuffle), math: maths(level, "math", shuffle) };
  const out: StoredSection[] = Object.entries(all).flatMap(([kind, sections]) =>
    sections.map((questions, i) => ({
      id: `tuttles-${level}-${kind}-${i + 1}`,
      level,
      kind: kind as StoredSection["kind"],
      section: { title: `Set ${i + 1}`, source: "Written for Tuttles", questions },
    })),
  );
  const wrong = out.flatMap((s) => sectionProblems(s.kind, s.section).map((p) => `${s.id}: ${p}`));
  if (wrong.length) {
    console.error(wrong.join("\n"));
    process.exit(1);
  }
  writeFileSync(new URL(`src/lib/tuttles/sections-content/${level}.json`, root), JSON.stringify(out) + "\n");
  for (const s of out) console.log(s.id, s.section.questions.length, "comparisons:", s.section.questions.filter((q) => q.columnA).length);
}
