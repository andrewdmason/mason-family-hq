import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { parseFormulaDays, timeElsewhere } from "@/lib/tuttles/formulas";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { wordsToday } from "@/lib/words/day";
import { addDays } from "@/lib/words/schedule";

export const runtime = "nodejs";

/**
 * How long a kid spent on Formulas each day, from the device they did it on
 * (supabase/migrations/00250_tuttles_formula_days.sql), for the Parent Dashboard.
 *
 *   POST   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *     { device, level, days: [{ day, ms, answered, correct }] }
 *   → { kept, dropped, elsewhere: { "2026-12-23": ms, … } }
 *
 * Each day is that device's running total, so sending again is harmless.
 * `elsewhere` is the last week's time on their other devices, so the phone
 * counts the Mac's minutes too; an empty `days` just asks for that.
 */
export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Formulas isn't kept for the parents' view." }, { status: 403 });
  const input = parseFormulaDays(await jsonBody(request));
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });

  const admin = createAdminClient();
  if (input.days.length > 0) {
    const updated_at = new Date().toISOString();
    const rows = input.days.map((d) => ({ user_id: caller.userId, device: input.device, level: input.level, ...d, updated_at }));
    const { error } = await admin.from("tuttles_formula_days").upsert(rows, { onConflict: "user_id,day,device" });
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }
  const { data, error } = await admin
    .from("tuttles_formula_days")
    .select("day, device, ms")
    .eq("user_id", caller.userId)
    .gte("day", addDays(wordsToday(), -7));
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  return NextResponse.json({ kept: input.days.length, dropped: input.dropped, elsewhere: timeElsewhere(data ?? [], input.device) }, NO_STORE);
}
