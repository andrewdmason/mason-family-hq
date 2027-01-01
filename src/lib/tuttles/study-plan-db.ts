import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { parseKnown } from "@/lib/tuttles/formulas";
import { dayIn } from "@/lib/tuttles/math";
import { SECTION_FORMAT, missesLeft, rushed } from "@/lib/tuttles/sections";
import { loadBank, loadPlan, sectionOf } from "@/lib/tuttles/sections-db";
import { parseFacts } from "@/lib/tuttles/times";
import { DAYS_BACK, checkKey, studyDays, type SectionsDone, type StudyDay, type StudyLevel } from "@/lib/tuttles/study-plan";
import { WORDS_TZ } from "@/lib/words/day";
import { goalWords, masteredOf } from "@/lib/words/goal";
import { loadGoal } from "@/lib/words/goal-db";
import { DAY_QUESTIONS, addDays, dayDone, refresherOn, totalsByDay } from "@/lib/words/schedule";
import { loadProgress } from "@/lib/words/session";

/**
 * A kid's days around today: what's asked (study-plan.ts), and what's done of
 * it on every device. `refreshers` is false for an app from before Vocab had
 * them, which has no way to do one.
 */
export async function loadStudyDays(admin: ReturnType<typeof createAdminClient>, userId: string, level: StudyLevel, today: string, refreshers: boolean): Promise<StudyDay[]> {
  const from = addDays(today, -DAYS_BACK);
  const [vocab, formulas, mastery, times, facts, sections, checks, progress] = await Promise.all([
    admin.from("words_sessions").select("day, answered, counted, elapsed_ms, finished_at, refresher").eq("user_id", userId).eq("level", level).gte("day", from),
    admin.from("tuttles_formula_days").select("day, ms, answered, done").eq("user_id", userId).gte("day", from),
    admin.from("tuttles_formula_known").select("known").eq("user_id", userId).maybeSingle(),
    admin.from("tuttles_times_days").select("day, correct, goal").eq("user_id", userId).gte("day", from),
    admin.from("tuttles_times_facts").select("facts").eq("user_id", userId).maybeSingle(),
    loadSections(admin, userId, level, today),
    admin.from("tuttles_study_checks").select("day, item").eq("user_id", userId).gte("day", from),
    loadProgress(userId, level, admin),
  ]);
  const failed = vocab.error ?? formulas.error ?? mastery.error ?? times.error ?? facts.error ?? checks.error;
  if (failed) throw new Error(failed.message);
  const goal = await loadGoal(admin, userId, level, today, progress);
  const totals = totalsByDay(vocab.data ?? []);
  return studyDays(level, today, {
    vocab: new Map(
      [...new Set([...totals.keys(), ...(goal?.asks.keys() ?? [])])].map((day) => {
        const d = totals.get(day) ?? { ms: 0, counted: 0, finished: 0 };
        return [day, { answered: d.counted, goal: goal?.asks.get(day) ?? DAY_QUESTIONS[level], done: dayDone(level, day, d, goal?.asks) }];
      }),
    ),
    refreshers: refreshers ? refreshersBy(vocab.data ?? [], today, masteredOf(goalWords(level) ?? [], progress)) : undefined,
    formulas: { today, known: parseKnown(mastery.data?.known), days: formulas.data ?? [] },
    times: { facts: parseFacts(facts.data?.facts), days: times.data ?? [] },
    sections,
    checks: new Set((checks.data ?? []).map((c) => checkKey(c.day, c.item))),
  });
}

/** The refreshers taken, by day, and today's if there's one to do. */
function refreshersBy(sessions: { day: string; answered: number; finished_at: string | null; refresher?: boolean }[], today: string, mastered: number) {
  const out = new Map<string, { answered: number; done: boolean }>();
  for (const s of sessions) {
    if (!s.refresher) continue;
    const had = out.get(s.day);
    // (One given up on isn't shown once its day is over.)
    if (s.finished_at || (s.day === today && !had)) out.set(s.day, { answered: s.answered, done: !!s.finished_at });
  }
  const done = [...out].filter(([, r]) => r.done).map(([day]) => day);
  if (!out.has(today) && refresherOn(today, done, mastered) === "due") out.set(today, { answered: 0, done: false });
  return out;
}

/** The sections finished, by the family's day, and the ones to come as Practice Tests has them. */
async function loadSections(admin: ReturnType<typeof createAdminClient>, userId: string, level: StudyLevel, today: string): Promise<SectionsDone> {
  const bank = await loadBank(admin, level);
  const { results, plan } = await loadPlan(admin, userId, bank);
  const dayOf = dayIn(WORDS_TZ);
  const next = plan.map(({ kind, section: id }) => {
    const section = id ? sectionOf(bank, id) : null;
    return section ? { kind, questions: section.questions.length, minutes: section.minutes } : { kind, ...SECTION_FORMAT[level][kind] };
  });
  // The oldest first, so a day with two has the later one, unless only the earlier has been gone over.
  const taken: SectionsDone["taken"] = new Map();
  for (const r of results) {
    const day = dayOf(r.at), left = missesLeft(r);
    if (left > 0 && taken.get(day)?.left === 0) continue;
    const section = sectionOf(bank, r.section);
    taken.set(day, { kind: r.kind, correct: r.correct, inTime: r.inTime, total: r.total, left, rushed: section ? rushed(r, section).length : 0 });
  }
  return {
    today,
    taken,
    // Nothing to take, though there's more in the order.
    next: plan.length > 0 && !plan.some((s) => s.section) ? null : next,
  };
}
