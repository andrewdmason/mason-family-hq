import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { mergeRetried, parseSectionResults } from "@/lib/tuttles/sections";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";

export const runtime = "nodejs";

/**
 * The practice test sections a kid has taken, sent up from the device they
 * were taken on (supabase/migrations/00260_tuttles_sections.sql).
 *
 *   POST   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *     { results: [SectionResult] }
 *   → { kept, dropped }
 *
 * The device sends every one it has each time, so sending again is harmless.
 * A section is taken once: if it's here already, only second tries at the
 * misses are added. What a parent has gone over (`reviewed`) isn't touched.
 */
export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Sections aren't taken from the parents' view." }, { status: 403 });
  const input = parseSectionResults(await jsonBody(request));
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });
  if (input.results.length === 0) return NextResponse.json({ kept: 0, dropped: input.dropped }, NO_STORE);

  const admin = createAdminClient();
  const { data, error } = await admin.from("tuttles_section_results").select("section, retried").eq("user_id", caller.userId);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  const kept = new Map((data ?? []).map((r) => [r.section as string, r.retried as number[]]));
  const now = Date.now();
  const updated_at = new Date(now).toISOString();

  const fresh = input.results.filter((r) => !kept.has(r.section));
  if (fresh.length > 0) {
    const { error } = await admin.from("tuttles_section_results").upsert(
      fresh.map(({ questionMs, inTime, at, ...r }) => ({
        user_id: caller.userId,
        ...r,
        question_ms: questionMs,
        in_time: inTime,
        // The device's clock, held to ours: nothing was done later than now.
        done_at: new Date(Math.min(Date.parse(at), now)).toISOString(),
        updated_at,
      })),
      { onConflict: "user_id,section", ignoreDuplicates: true },
    );
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }
  for (const r of input.results) {
    const before = kept.get(r.section);
    if (!before) continue;
    const retried = mergeRetried(r.retried, before);
    if (retried.every((n, i) => n === before[i])) continue;
    const { error } = await admin.from("tuttles_section_results").update({ retried, updated_at }).eq("user_id", caller.userId).eq("section", r.section);
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }
  return NextResponse.json({ kept: input.results.length, dropped: input.dropped }, NO_STORE);
}
