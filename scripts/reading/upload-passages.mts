/**
 * Load Reading Comprehension passages into tuttles_reading_passages, where the
 * Tuttles app downloads them from (/tuttles/api/reading/passages).
 *
 * The real passages are from bought ISEE prep books and this repository is
 * public, so they are never committed: they're kept in JSON files outside the
 * repo, one array of passages per file, in the app's own shape (ReadingPassage
 * in ios/Tuttles/Shared/Reading/Reading.swift). This checks every passage the
 * way the app needs it (four choices, the answer one of them, every wrong one
 * with a trap and a why, every proof quote found in the passage word for
 * word) and refuses the lot if any is wrong.
 *
 * A passage already there keeps its place in the order and is replaced; a new
 * one goes after the rest, in the order given. Nothing is ever deleted.
 *
 * Defaults to a dry run. Reads the production service key from .env.local
 * (gitignored) rather than the command line, so it stays out of shell history:
 *   npx tsx --env-file=.env.local --tsconfig scripts/tsconfig.json \
 *     scripts/reading/upload-passages.mts --level lower <file.json>… [--write]
 */

import { readFile } from "node:fs/promises";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const KINDS = new Set(["main", "detail", "inference", "vocab", "organization", "tone"]);
const TRAPS = new Set(["narrow", "broad", "extreme", "opposite", "unsupported", "borrowed", "meaning", "literal"]);

type Choice = { text: string; trap?: string; why?: string };
type Question = {
  id: string;
  kind: string;
  stem: string;
  choices: Choice[];
  answer: number;
  evidence: string[];
  focus?: string;
  why: string;
};
type Passage = {
  id: string;
  title: string;
  subject: string;
  source: string;
  paragraphs: string[];
  questions: Question[];
};

function arg(name: string): string | null {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 && process.argv[i + 1] ? process.argv[i + 1] : null;
}

const WRITE = process.argv.includes("--write");
const LEVEL = arg("level");
const FILES = process.argv.slice(2).filter((a, i, all) => !a.startsWith("--") && all[i - 1] !== "--level");

const blank = (s: unknown) => typeof s !== "string" || s.trim() === "" || s.includes("[?]");

/** What's wrong with a passage, if anything: each problem on its own line. */
function problems(p: Passage): string[] {
  const out: string[] = [];
  const say = (where: string, what: string) => out.push(`${where}: ${what}`);
  if (blank(p.id) || blank(p.title) || blank(p.subject) || blank(p.source)) say(p.id, "id, title, subject or source missing");
  if (!Array.isArray(p.paragraphs) || p.paragraphs.length === 0 || p.paragraphs.some(blank)) say(p.id, "a paragraph is empty or unread");
  if (!Array.isArray(p.questions) || p.questions.length === 0) return [...out, `${p.id}: no questions`];
  const text = p.paragraphs.join("\n");
  const ids = new Set<string>();
  for (const q of p.questions) {
    const at = q.id ?? `${p.id}-?`;
    if (ids.has(at)) say(at, "id repeats");
    ids.add(at);
    if (!KINDS.has(q.kind)) say(at, `kind "${q.kind}"`);
    if (blank(q.stem) || blank(q.why)) say(at, "stem or why missing");
    if (!Array.isArray(q.choices) || q.choices.length !== 4) {
      say(at, "not four choices");
      continue;
    }
    if (!Number.isInteger(q.answer) || q.answer < 0 || q.answer > 3) say(at, `answer ${q.answer}`);
    q.choices.forEach((c, i) => {
      if (blank(c.text)) say(at, `choice ${i} is empty or unread`);
      if (i === q.answer) {
        if (c.trap || c.why) say(at, "the right choice has a trap or why");
      } else if (!c.trap || !TRAPS.has(c.trap) || blank(c.why)) {
        say(at, `choice ${i} needs a trap and a why`);
      }
    });
    if (!Array.isArray(q.evidence) || q.evidence.length === 0) say(at, "no evidence");
    for (const quote of q.evidence ?? []) if (!text.includes(quote)) say(at, `evidence not in the passage: "${quote}"`);
    if (q.kind === "vocab" || q.focus) {
      const word = q.focus ?? "";
      const escaped = word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      if (!word || !new RegExp(`\\b${escaped}\\b`).test(text)) say(at, `focus word "${word}" not in the passage`);
    }
  }
  return out;
}

/** Only the fields the app reads, so notes left in the files don't travel. */
function clean(p: Passage): Passage {
  return {
    id: p.id,
    title: p.title,
    subject: p.subject,
    source: p.source,
    paragraphs: p.paragraphs,
    questions: p.questions.map((q) => ({
      id: q.id,
      kind: q.kind,
      stem: q.stem,
      choices: q.choices.map((c) => (c.trap ? { text: c.text, trap: c.trap, why: c.why } : { text: c.text })),
      answer: q.answer,
      evidence: q.evidence,
      ...(q.focus ? { focus: q.focus } : {}),
      why: q.why,
    })),
  };
}

function client(): SupabaseClient {
  const url = process.env.NEXT_PUBLIC_SUPABASE_PROD_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url) throw new Error("NEXT_PUBLIC_SUPABASE_PROD_URL is not set.");
  if (!key) throw new Error("SUPABASE_SERVICE_ROLE_KEY is required.");
  if (url.includes("127.0.0.1") || url.includes("localhost")) {
    throw new Error(`Refusing to run: ${url} is a local instance, not production.`);
  }
  return createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
}

async function main() {
  if (LEVEL !== "lower" && LEVEL !== "middle") throw new Error("--level lower|middle is required.");
  if (FILES.length === 0) throw new Error("Name at least one JSON file of passages.");

  const passages: Passage[] = [];
  for (const file of FILES) {
    const parsed = JSON.parse(await readFile(file, "utf8"));
    if (!Array.isArray(parsed)) throw new Error(`${file} isn't an array of passages.`);
    passages.push(...parsed);
  }
  const seen = new Set<string>();
  const wrong: string[] = [];
  for (const p of passages) {
    if (seen.has(p.id)) wrong.push(`${p.id}: given twice`);
    seen.add(p.id);
    wrong.push(...problems(p));
  }
  if (wrong.length) {
    console.error(`${wrong.length} problem(s); nothing written:\n  ${wrong.join("\n  ")}`);
    process.exit(1);
  }

  const db = client();
  const { data: existing, error } = await db.from("tuttles_reading_passages").select("id, level, position");
  if (error) throw new Error(error.message);
  const placed = new Map((existing ?? []).map((r) => [r.id as string, r]));
  for (const p of passages) {
    const there = placed.get(p.id);
    if (there && there.level !== LEVEL) throw new Error(`${p.id} is already there at ${there.level} level.`);
  }
  let next = Math.max(-1, ...(existing ?? []).filter((r) => r.level === LEVEL).map((r) => r.position as number)) + 1;
  const now = new Date().toISOString();
  const rows = passages.map((p) => ({
    id: p.id,
    level: LEVEL,
    position: placed.get(p.id)?.position ?? next++,
    passage: clean(p),
    updated_at: now,
  }));

  for (const r of rows) {
    const words = r.passage.paragraphs.join(" ").split(/\s+/).filter(Boolean).length;
    console.log(`${placed.has(r.id) ? "replace" : "add    "} ${String(r.position).padStart(3)}  ${r.id}  ${r.passage.title} (${words} words)`);
  }
  if (!WRITE) {
    console.log(`\nDry run: ${rows.length} passage(s) checked. Run again with --write to load them.`);
    return;
  }
  const { error: writeError } = await db.from("tuttles_reading_passages").upsert(rows, { onConflict: "id" });
  if (writeError) throw new Error(writeError.message);
  console.log(`\nLoaded ${rows.length} passage(s) at ${LEVEL} level.`);
}

main().catch((e) => {
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
});
