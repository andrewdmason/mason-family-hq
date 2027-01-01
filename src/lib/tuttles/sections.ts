// Practice test sections in the Tuttles app: one ISEE section a day for each
// kid up to the test (Andrew, 2026-12-23). This is which kind comes next, how
// each is put together, and what's done. Pure functions over plain data,
// checked by scripts/verify-tuttles-sections.mts; the reading and writing is
// in sections-db.ts. The app's side is ios/Tuttles/Shared/Sections.

import { daysBetween } from "@/lib/words/schedule";

export type SectionKind = "verbal" | "quantitative" | "reading" | "math";
export type SectionLevel = "lower" | "middle";

/** The real test's sections: how many questions, in how many minutes. */
export const SECTION_FORMAT: Record<SectionLevel, Record<SectionKind, { questions: number; minutes: number }>> = {
  lower: {
    verbal: { questions: 34, minutes: 20 },
    quantitative: { questions: 38, minutes: 35 },
    reading: { questions: 25, minutes: 25 },
    math: { questions: 30, minutes: 30 },
  },
  middle: {
    verbal: { questions: 40, minutes: 20 },
    quantitative: { questions: 37, minutes: 35 },
    reading: { questions: 36, minutes: 35 },
    math: { questions: 47, minutes: 40 },
  },
};

/** Passages in a reading section. */
const PASSAGES: Record<SectionLevel, number> = { lower: 5, middle: 6 };

/** The test's own order. */
const ROUND: SectionKind[] = ["verbal", "quantitative", "reading", "math"];

export type SectionChoice = {
  text: string;
  /** Why it's wrong, for a wrong one. */
  why?: string;
  /** The kind of wrong, in a word or two: "Opposite". */
  trap?: string;
};

export type SectionQuestion = {
  id: string;
  /** What it tests, as it's shown: "Synonyms", "Fractions", "Inference". */
  skill: string;
  stem: string;
  /** A quantitative comparison's two columns. */
  columnA?: string;
  columnB?: string;
  choices: SectionChoice[];
  answer: number;
  /** Why the answer's right. */
  why: string;
  /** How to work it out, a step at a time. */
  steps?: string[];
  /** One thing to keep for the next one like it. */
  tip?: string;
  /** A figure in Math's drawing language (MathDiagram in the app), or a picture as base64. */
  diagram?: unknown;
  image?: string;
  /** Reading: which of the section's passages, and the words in it that settle the question. */
  passage?: number;
  evidence?: string[];
};

export type SectionContent = { title: string; source: string; questions: SectionQuestion[] };

export type Section = SectionContent & {
  id: string;
  level: SectionLevel;
  kind: SectionKind;
  minutes: number;
  passages: { title: string; paragraphs: string[] }[];
};

/** A passage as it's kept (tuttles_reading_passages, ReadingPassage in the app). */
export type StoredPassage = {
  id: string;
  title: string;
  source: string;
  paragraphs: string[];
  questions: {
    id: string;
    kind: string;
    stem: string;
    choices: { text: string; trap?: string; why?: string }[];
    answer: number;
    evidence: string[];
    why: string;
  }[];
};

export type StoredSection = { id: string; level: SectionLevel; kind: Exclude<SectionKind, "reading">; section: SectionContent };

const SKILLS: Record<string, { name: string; tip: string }> = {
  main: { name: "Main idea", tip: "The main idea covers the whole passage. If a choice fits only one paragraph, it's too small." },
  detail: { name: "Supporting detail", tip: "This answer is written in the passage. Go back and find the sentence before you choose." },
  inference: { name: "Inference", tip: "An inference is one small step from what's written. If you can't point to the words it grows from, it's a guess." },
  vocab: { name: "Word in context", tip: "Put each choice back into the sentence. The right one leaves the sentence meaning the same." },
  organization: { name: "Organization", tip: "Ask what job the sentence or paragraph is doing: starting something, turning, giving an example, wrapping up." },
  tone: { name: "Tone and style", tip: "Look at the words the author chose. Would someone bored, amused or admiring have picked those words?" },
};

const TRAPS: Record<string, string> = {
  narrow: "Too narrow",
  broad: "Too broad",
  extreme: "Too strong",
  opposite: "The opposite",
  unsupported: "Not in the passage",
  borrowed: "Borrowed words",
  meaning: "Wrong meaning here",
  literal: "Too literal",
};

/** The section's minutes: the test's, less for one with fewer questions so the pace is the same. */
export function minutesFor(level: SectionLevel, kind: SectionKind, questions: number): number {
  const f = SECTION_FORMAT[level][kind];
  return Math.max(1, Math.min(f.minutes, Math.round((f.minutes * questions) / f.questions)));
}

export function storedSection(row: StoredSection): Section {
  const { title, source, questions } = row.section;
  return { id: row.id, level: row.level, kind: row.kind, title, source, questions, passages: [], minutes: minutesFor(row.level, row.kind, questions.length) };
}

const READING = "reading:";

export const readingId = (passages: string[]) => READING + passages.join("+");
/** The passages a section is made of; none for any other kind. */
export const passageIds = (section: string) => (section.startsWith(READING) ? section.slice(READING.length).split("+") : []);

/** A reading section from its id, which says its passages. Null if one of them has gone. */
export function readingSection(id: string, level: SectionLevel, passages: StoredPassage[]): Section | null {
  const byId = new Map(passages.map((p) => [p.id, p]));
  const own = passageIds(id).map((p) => byId.get(p));
  if (own.length === 0 || own.some((p) => !p)) return null;
  const all = own as StoredPassage[];
  const questions = all.flatMap((p, passage) =>
    p.questions.map((q): SectionQuestion => ({
      id: q.id,
      skill: SKILLS[q.kind]?.name ?? "Reading",
      stem: q.stem,
      choices: q.choices.map((c) => ({ text: c.text, ...(c.why ? { why: c.why } : {}), ...(c.trap ? { trap: TRAPS[c.trap] ?? c.trap } : {}) })),
      answer: q.answer,
      why: q.why,
      tip: SKILLS[q.kind]?.tip,
      passage,
      evidence: q.evidence,
    })),
  );
  return {
    id,
    level,
    kind: "reading",
    title: "Reading Comprehension",
    source: all[0].source,
    questions,
    minutes: minutesFor(level, "reading", questions.length),
    passages: all.map((p) => ({ title: p.title, paragraphs: p.paragraphs })),
  };
}

/** Which test in the book a passage is from: 'lb-063-1' is 'lb-063'. */
const testOf = (passage: string) => passage.replace(/-[^-]*$/, "");

/**
 * The reading sections still to be had from passages not read yet, as ids.
 * Whole tests from the book first, the last of them first, since Reading's own
 * daily passages are given out from the front; then what's left over, made up into sections.
 */
export function readingSections(level: SectionLevel, passages: string[], read: Set<string>): string[] {
  const size = PASSAGES[level];
  const tests = new Map<string, string[]>();
  for (const p of passages) {
    if (read.has(p)) continue;
    tests.set(testOf(p), [...(tests.get(testOf(p)) ?? []), p]);
  }
  const groups = [...tests.values()].reverse();
  const whole = groups.filter((g) => g.length === size);
  const rest = groups.filter((g) => g.length !== size).flat();
  for (let i = 0; i + size <= rest.length; i += size) whole.push(rest.slice(i, i + size));
  return whole.map(readingId);
}

/** A section taken, as the app sends it and hears it back. */
export type SectionResult = {
  section: string;
  level: SectionLevel;
  kind: SectionKind;
  picked: number[];
  retried: number[];
  questionMs: number[];
  late: number[];
  correct: number;
  inTime: number;
  total: number;
  ms: number;
  at: string;
  /** Gone over with a parent, by place. Never taken from the kid's device. */
  reviewed: number[];
};

/** Something done in a section, and when on its clock: what each is, is in supabase/migrations/00269_tuttles_section_steps.sql. */
export type SectionStep = { at: number; do: string; q?: number; pick?: number; away?: number };

/** A result as it's sent: only the website adds `reviewed`, and only the database is asked for `steps`. */
export type SentResult = Omit<SectionResult, "reviewed"> & { steps: SectionStep[] | null };

/**
 * The misses still to go over, whether the kid tries one again or a parent goes
 * over it with them: a section counts for its day once there are none (Andrew, 2026-12-24 and 2027-01-01).
 */
export const missesLeft = (r: Pick<SectionResult, "total" | "correct" | "retried" | "reviewed">) =>
  Math.max(0, r.total - r.correct - r.retried.filter((n, i) => n >= 0 || r.reviewed.includes(i)).length);

/** The questions in a kid's review queue: every miss, of every section, that a parent hasn't gone over with them. */
export const toReview = (results: Pick<SectionResult, "total" | "correct" | "reviewed">[]) =>
  results.reduce((n, r) => n + Math.max(0, r.total - r.correct - r.reviewed.length), 0);

/**
 * Racing through to be done (Andrew, 2026-12-24). A question given less than this
 * wasn't worked out, and a passage given less than a minute, questions and
 * all, wasn't read. SectionRush in the app is the same: change one, change both.
 */
export const RUSHED_MS: Record<SectionKind, number> = { verbal: 3000, quantitative: 8000, reading: 4000, math: 8000 };
const PASSAGE_RUSHED_MS = 60_000;
/** Fewer than this many is only a few easy ones. */
const RUSHED_FEWEST = 3;
/** With less than this left on the clock, guessing the rest is the right thing to do. */
const LAST_MINUTE_MS = 60_000;
/** The most one question counts for in the time used, so sitting out the clock on one doesn't hide the rest. */
const QUESTION_MOST_MS = 5 * 60_000;

/** The questions rushed, by place. None when most of them were right (they're just quick), or when time had run out. */
export function rushed(r: Pick<SectionResult, "picked" | "questionMs">, section: Pick<Section, "kind" | "minutes" | "questions">): number[] {
  const used = r.questionMs.reduce((n, ms) => n + Math.min(ms, QUESTION_MOST_MS), 0);
  if (section.minutes * 60_000 - used <= LAST_MINUTE_MS) return [];
  const passageMs = new Map<number, number>();
  section.questions.forEach((q, i) => {
    if (q.passage != null) passageMs.set(q.passage, (passageMs.get(q.passage) ?? 0) + (r.questionMs[i] ?? 0));
  });
  const quick = section.questions.flatMap((q, i) =>
    (r.questionMs[i] ?? 0) < RUSHED_MS[section.kind] || (q.passage != null && passageMs.get(q.passage)! < PASSAGE_RUSHED_MS) ? [i] : [],
  );
  const right = quick.filter((i) => r.picked[i] === section.questions[i].answer).length;
  return quick.length < RUSHED_FEWEST || right * 2 > quick.length ? [] : quick;
}

export type PlanSlot = {
  kind: SectionKind;
  /** The section to be taken, or null while there are no questions for it yet. */
  section: string | null;
};

/** Days Andrew has asked for a kind himself, which go before anything else. */
export const ASKED_FOR: Record<SectionLevel, Record<string, SectionKind>> = {
  lower: { "2026-12-28": "math" },
  middle: {},
};

/** The most days in a row for one kind. */
const IN_A_ROW = 2;
/** In any week, the most of one kind; and none goes a whole week without a turn. */
const WEEK = 7;
const MOST_A_WEEK = 3;

/**
 * What's still to come, one for each of `days` (those left to study, in order),
 * the next one first. Each is the kind the kid needs the most help with
 * (Andrew, 2026-12-27): the lowest `level`, their likely stanine as it stands
 * (sectionLevels in stanine-steps.ts). So it isn't only ever that one, there are
 * the limits above. It's worked out again as they go, so those after the next
 * are only what it looks like from here.
 *
 * `asked` is ASKED_FOR's. A kind that's run out leaves its turns to the rest. With nothing left of any,
 * the days have no section.
 */
export function sectionPlan(
  done: { section: string; kind: SectionKind; day: string }[],
  available: Record<SectionKind, string[]>,
  level: Record<SectionKind, number>,
  days: string[],
  asked: Record<string, SectionKind> = {},
): PlanSlot[] {
  const used = new Set(done.map((d) => d.section));
  const pools = Object.fromEntries(ROUND.map((k) => [k, available[k].filter((s) => !used.has(s))])) as Record<SectionKind, string[]>;
  const taken = done.map(({ kind, day }) => ({ kind, day })).sort((a, b) => a.day.localeCompare(b.day));
  return days.map((day, i): PlanSlot => {
    const left = ROUND.filter((k) => pools[k].length > 0);
    if (left.length === 0) return { kind: ROUND[i % ROUND.length], section: null };
    const lately = (k: SectionKind) => taken.filter((t) => t.kind === k && daysBetween(t.day, day) < WEEK).length;
    const row = taken.slice(-IN_A_ROW);
    const allowed = left.filter((k) => lately(k) < MOST_A_WEEK && !(row.length === IN_A_ROW && row.every((t) => t.kind === k)));
    const due = allowed.filter((k) => lately(k) === 0);
    const from = due.length > 0 ? due : allowed.length > 0 ? allowed : left;
    // (The test's own order, between two the same.)
    const kind = left.includes(asked[day]) ? asked[day] : from.reduce((a, b) => (level[b] < level[a] ? b : a));
    taken.push({ kind, day });
    return { kind, section: pools[kind].shift()! };
  });
}

export const MAX_SECTION_RESULTS = 200;
const MAX_QUESTIONS = 60;

const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const whole = (v: unknown): v is number => typeof v === "number" && Number.isInteger(v) && v >= 0;
const list = (v: unknown, length: number, min: number, max: number): v is number[] =>
  Array.isArray(v) && v.length === length && v.every((n) => Number.isInteger(n) && n >= min && n <= max);

/** Places in a section, each once and in order. Null if it isn't that. */
export function places(v: unknown, total: number): number[] | null {
  if (!Array.isArray(v) || !v.every((n) => whole(n) && n < total)) return null;
  return [...new Set(v as number[])].sort((a, b) => a - b);
}

const DID = new Set(["open", "pick", "clear", "cross", "uncross", "flag", "unflag", "passage", "question", "away", "back", "sentback", "finish"]);
const MAX_STEPS = 5000;

/** The steps, or null from an older app. Anything wrong with them loses only them: the result still counts. */
function steps(v: unknown, total: number): SectionStep[] | null {
  if (!Array.isArray(v) || v.length === 0 || v.length > MAX_STEPS) return null;
  const out: SectionStep[] = [];
  for (const s of v) {
    if (!record(s) || !whole(s.at) || typeof s.do !== "string" || !DID.has(s.do)) return null;
    const { at, q, pick, away } = s;
    if (q !== undefined && !(whole(q) && q < total)) return null;
    if (pick !== undefined && !(whole(pick) && pick <= 4)) return null;
    if (away !== undefined && !whole(away)) return null;
    out.push({ at, do: s.do, ...(q !== undefined ? { q } : {}), ...(pick !== undefined ? { pick } : {}), ...(away !== undefined ? { away } : {}) });
  }
  return out;
}

function result(v: unknown): SentResult | null {
  if (!record(v)) return null;
  const { section, level, kind, picked, retried, questionMs, correct, inTime, total, ms, at } = v;
  if (typeof section !== "string" || !section || section.length > 400) return null;
  if (level !== "lower" && level !== "middle") return null;
  if (!ROUND.includes(kind as SectionKind)) return null;
  if (!whole(total) || total === 0 || total > MAX_QUESTIONS) return null;
  if (!whole(correct) || correct > total || !whole(inTime) || inTime > correct || !whole(ms)) return null;
  if (!list(picked, total, -1, 4) || !list(retried, total, -1, 4) || !list(questionMs, total, 0, 86_400_000)) return null;
  const late = places(v.late, total);
  if (!late || typeof at !== "string" || Number.isNaN(Date.parse(at))) return null;
  return { section, level, kind: kind as SectionKind, picked, retried, questionMs, late, correct, inTime, total, ms, at, steps: steps(v.steps, total) };
}

/** What the device sent: `{ results: [...] }`. A malformed one is dropped rather than holding up the rest. */
export function parseSectionResults(
  body: unknown,
): { results: SentResult[]; dropped: number } | { error: string; status: 400 | 413 } {
  if (!record(body) || !Array.isArray(body.results)) return { error: "results must be a list", status: 400 };
  if (body.results.length > MAX_SECTION_RESULTS) return { error: `too many results at once: ${MAX_SECTION_RESULTS} at most`, status: 413 };
  const bySection = new Map<string, SentResult>();
  let dropped = 0;
  for (const v of body.results) {
    const r = result(v);
    if (r) bySection.set(r.section, r);
    else dropped += 1;
  }
  return { results: [...bySection.values()], dropped };
}

/** A second try, once made on either device, isn't lost to a device that hasn't heard of it. */
export function mergeRetried(sent: number[], kept: number[] | undefined): number[] {
  return sent.map((r, i) => (r >= 0 ? r : (kept?.[i] ?? -1)));
}

/** What's wrong with a section's questions, a line each: checked before any are loaded. */
export function sectionProblems(kind: SectionKind, content: SectionContent): string[] {
  const out: string[] = [];
  const blank = (s: unknown) => typeof s !== "string" || s.trim() === "" || s.includes("[?]");
  if (blank(content.title) || blank(content.source)) out.push("title or source missing");
  if (!Array.isArray(content.questions) || content.questions.length === 0) return [...out, "no questions"];
  if (content.questions.length > MAX_QUESTIONS) out.push(`more than ${MAX_QUESTIONS} questions`);
  const ids = new Set<string>();
  for (const q of content.questions) {
    const say = (what: string) => out.push(`${q.id ?? "?"}: ${what}`);
    if (blank(q.id)) say("id missing");
    if (ids.has(q.id)) say("id repeats");
    ids.add(q.id);
    // (Some comparisons are only their two columns.)
    if (blank(q.skill) || (blank(q.stem) && !q.columnA) || blank(q.why)) say("skill, stem or why missing, or has something unread");
    if (!Array.isArray(q.choices) || q.choices.length !== 4) {
      say("not four choices");
      continue;
    }
    if (!Number.isInteger(q.answer) || q.answer < 0 || q.answer > 3) say(`answer ${q.answer}`);
    q.choices.forEach((c, i) => {
      if (blank(c.text)) say(`choice ${i} is empty or unread`);
      if (i !== q.answer && blank(c.why)) say(`choice ${i} doesn't say why it's wrong`);
      if (i === q.answer && c.why) say("the right choice has a why of its own");
    });
    if ((q.columnA == null) !== (q.columnB == null)) say("one column without the other");
    // In the two maths sections a dollar sign opens or closes maths; \$ is money.
    if (kind === "quantitative" || kind === "math") {
      const text = [q.stem, q.columnA, q.columnB, q.why, q.tip, ...(q.steps ?? []), ...q.choices.flatMap((c) => [c.text, c.why])];
      for (const t of text) if (((t ?? "").replace(/\\\$/g, "").match(/\$/g) ?? []).length % 2) say(`a $ opened and not closed: "${t}"`);
    }
  }
  return out;
}
