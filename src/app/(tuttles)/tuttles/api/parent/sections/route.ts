import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { firstName } from "@/lib/tuttles/math";
import { loadBank, loadPlan, sectionOf, type SectionBank } from "@/lib/tuttles/sections-db";
import { places, type SectionLevel } from "@/lib/tuttles/sections";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { loadStudents } from "@/lib/words/session";

export const runtime = "nodejs";

/**
 * The kids' practice test sections, for a parent to go over the misses with
 * them (ios/Tuttles/Shared/Sections/SectionParentViews.swift).
 *
 *   GET    → { kids: [{ id, name, level, plan, results: [SectionResult], sections: [Section] }] }
 *   POST   { kid, section, question: 7, done: true }   a question gone over, by place, or not after all
 *          { kid, section, reviewed: [2, 7] }          all of them at once, from an older app
 *          → { reviewed }
 *
 * Parents only, in the parents' own view, as with the dashboard.
 */
export async function GET(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (!caller.parentView) return NextResponse.json({ error: "parents only" }, { status: 403 });

  const admin = createAdminClient();
  const students = (await loadStudents()).flatMap((s) => (s.profile.level === "adult" ? [] : [{ ...s, level: s.profile.level as SectionLevel }]));
  const banks = new Map<SectionLevel, SectionBank>(
    await Promise.all([...new Set(students.map((s) => s.level))].map(async (l) => [l, await loadBank(admin, l)] as const)),
  );
  const kids = await Promise.all(
    students.map(async (s) => {
      const bank = banks.get(s.level)!;
      const { results, plan } = await loadPlan(admin, s.userId, bank);
      return { id: s.userId, name: firstName(s.name), level: s.level, plan, results, sections: results.flatMap((r) => sectionOf(bank, r.section) ?? []) };
    }),
  );
  return NextResponse.json({ kids }, NO_STORE);
}

export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (!caller.parentView) return NextResponse.json({ error: "parents only" }, { status: 403 });
  const body = await jsonBody(request);
  const { kid, section } = body ?? {};
  if (typeof kid !== "string" || typeof section !== "string") return NextResponse.json({ error: "kid and section" }, { status: 400 });
  if (!(await loadStudents()).some((s) => s.userId === kid)) return NextResponse.json({ error: "not one of the kids" }, { status: 404 });

  const admin = createAdminClient();
  const { data, error } = await admin.from("tuttles_section_results").select("total, reviewed").eq("user_id", kid).eq("section", section).maybeSingle();
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  if (!data) return NextResponse.json({ error: "that section hasn't been taken" }, { status: 404 });
  const { question, done } = body ?? {};
  // One at a time, added to what's kept: the other parent's phone may have ticked some this one hasn't heard of.
  const kept = data.reviewed as number[];
  const reviewed = places(typeof done !== "boolean" ? body?.reviewed : done ? [...kept, question] : kept.filter((n) => n !== question), data.total);
  if (!reviewed) return NextResponse.json({ error: "question or reviewed must be places in the section" }, { status: 400 });
  const { error: failed } = await admin
    .from("tuttles_section_results")
    .update({ reviewed, updated_at: new Date().toISOString() })
    .eq("user_id", kid)
    .eq("section", section);
  if (failed) return NextResponse.json({ error: failed.message }, { status: 500 });
  return NextResponse.json({ reviewed }, NO_STORE);
}
