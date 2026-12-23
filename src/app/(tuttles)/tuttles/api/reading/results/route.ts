import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { parseReadingResults } from "@/lib/tuttles/reading";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";

export const runtime = "nodejs";

/**
 * The Reading Comprehension passages a kid has done, sent up from the device
 * they were done on so the Parent Dashboard can count them
 * (supabase/migrations/00244_tuttles_reading_results.sql).
 *
 *   POST   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *     { results: [{ passage, level, correct, total, ms, at }] }
 *   → { kept, dropped }
 *
 *   GET    the same headers
 *   → { results: [{ passage, level, correct, total, ms, at }] }
 *     so a passage done on one device isn't given out again on another.
 *
 * The device sends every result it has each time, so sending again is
 * harmless: a passage already here is brought up to the copy just sent.
 * The caller is whoever Vocab would be playing as; a parent in the parents'
 * own view has none to send.
 */
export async function GET(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Reading isn't kept for the parents' view." }, { status: 403 });
  const { data, error } = await createAdminClient()
    .from("tuttles_reading_results")
    .select("passage, level, correct, total, ms, done_at")
    .eq("user_id", caller.userId)
    .order("done_at");
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  const results = (data ?? []).map(({ done_at, ...r }) => ({
    ...r,
    // Whole seconds: the app's date reader doesn't take fractions.
    at: new Date(done_at).toISOString().replace(/\.\d+Z$/, "Z"),
  }));
  return NextResponse.json({ results }, NO_STORE);
}

export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Reading isn't kept for the parents' view." }, { status: 403 });
  const input = parseReadingResults(await jsonBody(request));
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });

  if (input.results.length > 0) {
    const now = Date.now();
    const rows = input.results.map((r) => ({
      user_id: caller.userId,
      passage: r.passage,
      level: r.level,
      correct: r.correct,
      total: r.total,
      ms: r.ms,
      // The device's clock, held to ours: nothing was done later than now.
      done_at: new Date(Math.min(Date.parse(r.at), now)).toISOString(),
      updated_at: new Date(now).toISOString(),
    }));
    const admin = createAdminClient();
    for (let i = 0; i < rows.length; i += 500) {
      const { error } = await admin.from("tuttles_reading_results").upsert(rows.slice(i, i + 500), { onConflict: "user_id,passage" });
      if (error) return NextResponse.json({ error: error.message }, { status: 500 });
    }
  }
  return NextResponse.json({ kept: input.results.length, dropped: input.dropped }, NO_STORE);
}
