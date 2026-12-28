import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { VOCAB_NUDGES, parseCheck, type StudyLevel } from "@/lib/tuttles/study-plan";
import { loadStudyDays } from "@/lib/tuttles/study-plan-db";
import { jsonBody, knowsRefreshers, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { wordsToday } from "@/lib/words/day";
import { TEST_DATE, daysBetween } from "@/lib/words/schedule";

export const runtime = "nodejs";

/**
 * What a kid has to do today for the ISEE, and how much of it is done: the
 * screen Tuttles opens on (src/lib/tuttles/study-plan.ts).
 *
 *   GET    Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *   POST   the same, { day, item, done }: check something off, or take it back
 *   → { today, daysLeft, days: [{ day, off, items }], nudges }     the last week and the next, oldest first
 *
 * A kid's own only. The parents see both kids' on the Parent Dashboard.
 */
export async function GET(request: Request) {
  const kid = await studyKid(request);
  return kid instanceof NextResponse ? kid : reply(kid, knowsRefreshers(request));
}

export async function POST(request: Request) {
  const kid = await studyKid(request);
  if (kid instanceof NextResponse) return kid;
  const input = parseCheck(await jsonBody(request), kid.level, wordsToday());
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: 400 });
  const checks = createAdminClient().from("tuttles_study_checks");
  const row = { user_id: kid.userId, day: input.day, item: input.item };
  const { error } = input.done ? await checks.upsert(row, { onConflict: "user_id,day,item", ignoreDuplicates: true }) : await checks.delete().match(row);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  return reply(kid, knowsRefreshers(request));
}

type StudyKid = { userId: string; level: StudyLevel };

async function studyKid(request: Request): Promise<StudyKid | NextResponse> {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView || caller.parentSelf) return NextResponse.json({ error: "Only the kids have a study plan." }, { status: 403 });
  const level = caller.profile?.level;
  if (level !== "lower" && level !== "middle") return NextResponse.json({ error: "Studying isn't set up for you yet." }, { status: 403 });
  return { userId: caller.userId, level };
}

async function reply({ userId, level }: StudyKid, refreshers: boolean) {
  const today = wordsToday();
  const days = await loadStudyDays(createAdminClient(), userId, level, today, refreshers);
  return NextResponse.json({ today, daysLeft: daysBetween(today, TEST_DATE), days, nudges: VOCAB_NUDGES[level] }, NO_STORE);
}
