/**
 * Load practice test sections into tuttles_sections, where the Tuttles app
 * gets them from (/tuttles/api/sections).
 *
 * The questions are from bought ISEE prep books and this repository is public,
 * so they are never committed: they're kept in JSON files outside the repo,
 * one section to a file: { id, kind, title, source, questions }
 * (SectionQuestion in src/lib/tuttles/sections.ts). Every section is checked
 * first, and the lot refused if any is wrong. Reading sections don't come
 * through here: they're made from the passages
 * (scripts/reading/upload-passages.mts).
 *
 * A section already there keeps its place and is replaced; a new one goes
 * after the rest of its kind. Nothing is ever deleted. A dry run unless `--write`:
 *   npx tsx --env-file=.env.local --tsconfig scripts/tsconfig.json \
 *     scripts/sections/upload-sections.mts --level lower <file.json>… [--write]
 */

import { readFile } from "node:fs/promises";
import { createClient } from "@supabase/supabase-js";
import { SECTION_FORMAT, sectionProblems, type SectionContent, type SectionKind } from "../../src/lib/tuttles/sections";

type File = SectionContent & { id: string; kind: SectionKind };

const WRITE = process.argv.includes("--write");
const at = process.argv.indexOf("--level");
const LEVEL = at >= 0 ? process.argv[at + 1] : null;
const FILES = process.argv.slice(2).filter((a, i, all) => !a.startsWith("--") && all[i - 1] !== "--level");

async function main() {
  if (LEVEL !== "lower" && LEVEL !== "middle") throw new Error("--level lower|middle is required.");
  if (FILES.length === 0) throw new Error("Name at least one section's JSON file.");
  const sections: File[] = [];
  const wrong: string[] = [];
  for (const file of FILES) {
    const s = JSON.parse(await readFile(file, "utf8")) as File;
    if (!s.id || !["verbal", "quantitative", "math"].includes(s.kind)) wrong.push(`${file}: id missing, or kind "${s.kind}"`);
    if (sections.some((o) => o.id === s.id)) wrong.push(`${s.id}: given twice`);
    wrong.push(...sectionProblems(s.kind, s).map((p) => `${s.id}: ${p}`));
    sections.push(s);
  }
  if (wrong.length) {
    console.error(`${wrong.length} problem(s); nothing written:\n  ${wrong.join("\n  ")}`);
    process.exit(1);
  }

  const url = process.env.NEXT_PUBLIC_SUPABASE_PROD_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) throw new Error("NEXT_PUBLIC_SUPABASE_PROD_URL and SUPABASE_SERVICE_ROLE_KEY are required.");
  if (url.includes("127.0.0.1") || url.includes("localhost")) throw new Error(`Refusing to run: ${url} is a local instance, not production.`);
  const db = createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: existing, error } = await db.from("tuttles_sections").select("id, level, kind, position");
  if (error) throw new Error(error.message);
  const placed = new Map((existing ?? []).map((r) => [r.id as string, r]));
  const next = new Map<string, number>();
  for (const r of existing ?? []) if (r.level === LEVEL) next.set(r.kind, Math.max(next.get(r.kind) ?? 0, r.position + 1));

  const rows = sections.map((s) => {
    const there = placed.get(s.id);
    if (there && (there.level !== LEVEL || there.kind !== s.kind)) throw new Error(`${s.id} is already there as ${there.level} ${there.kind}.`);
    const position = there?.position ?? next.get(s.kind) ?? 0;
    if (!there) next.set(s.kind, position + 1);
    const full = SECTION_FORMAT[LEVEL][s.kind].questions;
    console.log(`${there ? "replace" : "add    "} ${s.id}  ${s.kind} #${position + 1}  ${s.questions.length} questions${s.questions.length === full ? "" : ` (the test has ${full})`}`);
    return { id: s.id, level: LEVEL, kind: s.kind, position, section: { title: s.title, source: s.source, questions: s.questions }, updated_at: new Date().toISOString() };
  });
  if (!WRITE) return console.log(`\nDry run: ${rows.length} section(s) checked. Run again with --write to load them.`);
  const { error: failed } = await db.from("tuttles_sections").upsert(rows, { onConflict: "id" });
  if (failed) throw new Error(failed.message);
  console.log(`\nLoaded ${rows.length} section(s) at ${LEVEL} level.`);
}

main().catch((e) => {
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
});
