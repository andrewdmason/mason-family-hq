import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { firstName } from "@/lib/tuttles/math";
import { loadShownReadiness } from "@/lib/tuttles/readiness-db";
import { NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { wordsToday } from "@/lib/words/day";
import { loadStudents } from "@/lib/words/session";

export const runtime = "nodejs";

/**
 * How ready for the ISEE a kid is, section by section (src/lib/tuttles/readiness.ts).
 *
 *   GET   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *   → { today, kids: [{ id, name, level, sections: [{ kind, now: { low, high } | null, days: [{ day, low, high }], real }] }] }
 *
 * `low` and `high` are shares of a section right, 0 to 1. `now` and `days` are
 * what's shown, which only goes up and a stanine at a time
 * (src/lib/tuttles/stanine-steps.ts); `real` is the estimate as it
 * is today. In the parents' own view it's both kids; a kid gets only themselves.
 */
export async function GET(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (!caller.parentView && caller.parentSelf) return NextResponse.json({ error: "Only the kids are taking the test." }, { status: 403 });

  const who = caller.parentView
    ? (await loadStudents()).map((s) => ({ id: s.userId, name: s.name, level: s.profile.level }))
    : [{ id: caller.userId, name: caller.name, level: caller.profile?.level }];
  const admin = createAdminClient();
  const today = wordsToday();
  const kids = await Promise.all(
    who.flatMap(({ id, name, level }) =>
      level === "lower" || level === "middle"
        ? [loadShownReadiness(admin, id, level, today, !caller.parentView).then((sections) => ({ id, name: firstName(name), level, sections }))]
        : [],
    ),
  );
  return NextResponse.json({ today, kids }, NO_STORE);
}
