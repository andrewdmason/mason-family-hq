import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { loadBank, loadPlan, sectionOf } from "@/lib/tuttles/sections-db";
import type { SectionLevel } from "@/lib/tuttles/sections";
import { NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";

export const runtime = "nodejs";

/** How many of the ones to come are sent with their questions, so the next few can be taken with no connection. */
const AHEAD = 3;

/**
 * A kid's practice test sections (src/lib/tuttles/sections.ts): what's been
 * taken, what's to come with the next one first, and the questions of each.
 *
 *   GET   Authorization: Bearer …   (X-Tuttles-Kid: a parent's device used as a kid)
 *   → { level, plan: [{ kind, section }], sections: [Section], results: [SectionResult] }
 *
 * A parent as themselves has no level of their own: `?level=lower|middle`.
 */
export async function GET(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView) return NextResponse.json({ error: "Sections aren't taken from the parents' view." }, { status: 403 });
  const asked = new URL(request.url).searchParams.get("level");
  const own = caller.profile?.level;
  const level: SectionLevel = caller.parentSelf ? (asked === "middle" ? "middle" : "lower") : own === "lower" ? "lower" : "middle";

  const admin = createAdminClient();
  const bank = await loadBank(admin, level);
  const { results, plan } = await loadPlan(admin, caller.userId, bank);
  const wanted = [...results.map((r) => r.section), ...plan.flatMap((s) => s.section ?? []).slice(0, AHEAD)];
  const sections = wanted.flatMap((id) => sectionOf(bank, id) ?? []);
  return NextResponse.json({ level, plan, sections, results }, NO_STORE);
}
