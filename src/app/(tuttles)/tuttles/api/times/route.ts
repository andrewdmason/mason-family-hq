import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { timeElsewhere } from "@/lib/tuttles/formulas";
import { firstName } from "@/lib/tuttles/math";
import { TIMES_START, mergeFacts, parseFacts, parseTimes, rightElsewhere, timesDay, timesGoal } from "@/lib/tuttles/times";
import { keepGames, loadTopGames } from "@/lib/tuttles/times-db";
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
 *     { device, days: [{ day, ms, answered, correct }], facts: { "7x8": { stage, … } }, best, top, games: [{ id, at, points, level }] }
 *   → { elsewhere: { "2026-12-23": ms, … }, right: { "2026-12-23": 12, … }, facts, best, top, name, board: { today: [{ id, name, me, points, at }], all: [...] } }
 *
 * Days are that device's running totals and facts are merged by which was
 * answered last, so sending again is harmless. What comes back is everything
 * their devices know between them: `elsewhere` is the time on the others, and
 * `right` the right answers. The first word of a day settles what that day
 * asks for (timesGoal), by the facts as they were before it. `games` are the
 * falling games since it last got through, and `board` the top 10s.
 */
export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Times tables aren't kept for the parents' view." }, { status: 403 });
  const input = parseTimes(await jsonBody(request));
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });

  const admin = createAdminClient();
  const updated_at = new Date().toISOString();
  const [had, before] = await Promise.all([
    admin.from("tuttles_times_facts").select("facts, best, top").eq("user_id", caller.userId).maybeSingle(),
    admin.from("tuttles_times_days").select("day, correct, goal").eq("user_id", caller.userId).in("day", input.days.map((d) => d.day)),
  ]);
  const failed = had.error ?? before.error;
  if (failed) return NextResponse.json({ error: failed.message }, { status: 500 });
  if (input.days.length > 0) {
    // (A parent playing as themselves isn't asked for any.)
    const level = caller.parentSelf ? null : caller.profile?.level;
    const asks = (level === "lower" || level === "middle") ? timesGoal(level, parseFacts(had.data?.facts)) : null;
    const { error } = await admin.from("tuttles_times_days").upsert(
      input.days.map((d) => ({
        user_id: caller.userId, device: input.device, ...d, updated_at,
        goal: d.day < TIMES_START ? null : (timesDay(before.data ?? [], d.day).goal ?? asks),
      })),
      { onConflict: "user_id,day,device" },
    );
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }

  const facts = mergeFacts(parseFacts(had.data?.facts), input.facts);
  const best = Math.max(had.data?.best ?? 0, input.best);
  const top = Math.max(had.data?.top ?? 0, input.top);
  if (Object.keys(facts).length > 0) {
    const { error } = await admin.from("tuttles_times_facts").upsert({ user_id: caller.userId, facts, best, top, updated_at });
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  }
  const { data, error } = await admin
    .from("tuttles_times_days")
    .select("day, device, ms, correct")
    .eq("user_id", caller.userId)
    .gte("day", addDays(wordsToday(), -7));
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  await keepGames(admin, caller.userId, input.games);
  const board = await loadTopGames(admin, caller.userId, caller.name);
  return NextResponse.json({ elsewhere: timeElsewhere(data ?? [], input.device), right: rightElsewhere(data ?? [], input.device), facts, best, top, name: firstName(caller.name), board }, NO_STORE);
}
