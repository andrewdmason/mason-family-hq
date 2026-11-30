import { NextResponse } from "next/server";
import { tuttlesCaller } from "@/lib/tuttles/context";
import { NO_STORE } from "@/lib/tuttles/vocab";

export const runtime = "nodejs";

/**
 * The Reading Comprehension passages for the Tuttles app, both levels, in the
 * order they're given out (supabase/migrations/00243_tuttles_reading_passages.sql).
 * They live here and not in the app because the real ones are from bought
 * books and the app's source is public.
 *
 *   GET   Authorization: Bearer …
 *   → { lower: [ReadingPassage], middle: [ReadingPassage] }
 *
 * Anyone in the family: a kid, a parent, a parent as one of the kids.
 */
export async function GET(request: Request) {
  const caller = await tuttlesCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  const { data, error } = await caller.db
    .from("tuttles_reading_passages")
    .select("level, passage")
    .order("level")
    .order("position");
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  const levels: Record<"lower" | "middle", unknown[]> = { lower: [], middle: [] };
  for (const row of (data ?? []) as { level: string; passage: unknown }[]) {
    if (row.level === "lower" || row.level === "middle") levels[row.level].push(row.passage);
  }
  return NextResponse.json(levels, NO_STORE);
}
