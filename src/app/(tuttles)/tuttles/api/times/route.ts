import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { timeElsewhere } from "@/lib/tuttles/formulas";
import { mergeFacts, parseFacts, parseTimes } from "@/lib/tuttles/times";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { wordsToday } from "@/lib/words/day";
import { addDays } from "@/lib/words/schedule";

export const runtime = "nodejs";

/**
 * A kid's times tables from one of their devices: the time spent each day,
 * how well each fact is known, and their best game
 * (supabase/migrations/00251_tuttles_times_tables.sql).
 *
 *   POST   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *     { device, days: [{ day, ms, answered, correct }], facts: { "7x8": { stage, … } }, best, top }
 *   → { elsewhere: { "2026-12-23": ms, … }, facts, best, top }
 *
 * Days are that device's running totals and facts are merged by which was
 * answered last, so sending again is harmless. What comes back is everything
 * their devices know between them.
 */
export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Times tables aren't kept for the parents' view." }, { status: 403 });
  const input = parseTimes(await jsonBody(request));
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });

  const admin = createAdminClient();
  const updated_at = new Date().toISOString();
  const [had, days] = await Promise.all([
    admin.from("tuttles_times_facts").select("facts, best, top").eq("user_id", caller.userId).maybeSingle(),
    input.days.length > 0
      ? admin.from("tuttles_times_days").upsert(
          input.days.map((d) => ({ user_id: caller.userId, device: input.device, ...d, updated_at })),
          { onConflict: "user_id,day,device" },
        )
      : null,
  ]);
  const failed = had.error ?? days?.error;
  if (failed) return NextResponse.json({ error: failed.message }, { status: 500 });

  const facts = mergeFacts(parseFacts(had.data?.facts), input.facts);
  const best = Math.max(had.data?.best ?? 0, input.best);
  const top = Math.max(had.data?.top ?? 0, input.top);
  if (Object.keys(facts).length > 0) {
    const { error } = await admin.from("tuttles_times_facts").upsert({ user_id: caller.userId, facts, best, top, updated_at });
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }
  const { data, error } = await admin
    .from("tuttles_times_days")
    .select("day, device, ms")
    .eq("user_id", caller.userId)
    .gte("day", addDays(wordsToday(), -7));
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  return NextResponse.json({ elsewhere: timeElsewhere(data ?? [], input.device), facts, best, top }, NO_STORE);
}
