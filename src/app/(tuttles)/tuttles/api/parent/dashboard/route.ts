import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { DASHBOARD_DAYS, dashboardDays, dashboardHouse, dashboardMath, dashboardWeeks, practiceWords, vocabStreak } from "@/lib/tuttles/dashboard";
import { loadHouses } from "@/lib/tuttles/house-db";
import { loadAnswers, loadRuns } from "@/lib/tuttles/math-db";
import { firstName, summarize } from "@/lib/tuttles/math";
import { dashboardFormulas } from "@/lib/tuttles/formulas";
import { toReview } from "@/lib/tuttles/sections";
import { loadSectionResults } from "@/lib/tuttles/sections-db";
import { loadStudyDays } from "@/lib/tuttles/study-plan-db";
import { dashboardTimes } from "@/lib/tuttles/times";
import { knowsRefreshers, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { wordsFor } from "@/lib/words/content";
import { WORDS_TZ, wordsToday } from "@/lib/words/day";
import { goalStanding, goalWords } from "@/lib/words/goal";
import { loadGoal } from "@/lib/words/goal-db";
import { loadProgress, loadStudents } from "@/lib/words/session";
import { TEST_DATE, addDays, daysBetween } from "@/lib/words/schedule";

export const runtime = "nodejs";

/**
 * The Parent Dashboard in the Tuttles app (src/lib/tuttles/dashboard.ts): for
 * each kid, the last four weeks of Vocab, Reading, Formulas, Times tables and Math by day and by week, the
 * words worth practicing with them at home today, their streaks, where Math
 * is going wrong, and what's in their purse. It's all the parents see of the
 * kids' Vocab, Math and houses short of the houses themselves.
 *
 *   GET   Authorization: Bearer …
 *   → { today, daysLeft, kids: [{ id, name, level, study, toReview, totalWords, mastered, goal, days, weeks, practice, vocabStreak, math, times, formulas, house }] }
 *
 * Parents only, in the parents' own view (no X-Tuttles-Kid), as with Vocab's
 * and Math's summaries. A parent's own practice, played as themselves, isn't
 * in it: only the kids are.
 */
export async function GET(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (!caller.parentView) return NextResponse.json({ error: "parents only" }, { status: 403 });

  const admin = createAdminClient();
  const today = wordsToday();
  const students = await loadStudents();
  const houses = await loadHouses(
    admin,
    students.map((s) => s.userId),
  );
  const kids = await Promise.all(
    students.map(async (s) => {
      const level = s.profile.level;
      const [progress, sessions, answers, runs, readings, formulas, times, facts, mastery, study, sections] = await Promise.all([
        loadProgress(s.userId, level, admin),
        // The newest first, as far back as the streak needs: a thousand is months of them.
        admin
          .from("words_sessions")
          .select("day, answered, counted, correct, elapsed_ms, finished_at, refresher")
          .eq("user_id", s.userId)
          .eq("level", level)
          .order("day", { ascending: false })
          .limit(1000)
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data ?? [];
          }),
        loadAnswers(admin, s.userId),
        loadRuns(admin, s.userId),
        // Reading's passages done, as far back as the dashboard looks (and a day more).
        admin
          .from("tuttles_reading_results")
          .select("done_at, correct, total, ms")
          .eq("user_id", s.userId)
          .gte("done_at", new Date(Date.parse(`${today}T00:00:00Z`) - (DASHBOARD_DAYS + 2) * 86_400_000).toISOString())
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data ?? [];
          }),
        // Formulas' minutes, a row for each device a day.
        admin
          .from("tuttles_formula_days")
          .select("day, ms, answered, correct, done")
          .eq("user_id", s.userId)
          .gte("day", addDays(today, -(DASHBOARD_DAYS + 1)))
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data ?? [];
          }),
        // Times tables: the same, and how well each fact is known.
        admin
          .from("tuttles_times_days")
          .select("day, ms, answered, correct, goal")
          .eq("user_id", s.userId)
          .gte("day", addDays(today, -(DASHBOARD_DAYS + 1)))
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data ?? [];
          }),
        admin
          .from("tuttles_times_facts")
          .select("facts, best, top")
          .eq("user_id", s.userId)
          .maybeSingle()
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data;
          }),
        // How well each formula is known.
        admin
          .from("tuttles_formula_known")
          .select("known")
          .eq("user_id", s.userId)
          .maybeSingle()
          .then(({ data, error }) => {
            if (error) throw new Error(error.message);
            return data;
          }),
        // What each day asks of them for the ISEE, as they see it themselves (/tuttles/api/today).
        level === "adult" ? [] : loadStudyDays(admin, s.userId, level, today, knowsRefreshers(request)),
        level === "adult" ? [] : loadSectionResults(admin, s.userId, level),
      ]);
      // The words they're to master, which is all that's counted and all there is to practise with them.
      const list = goalWords(level);
      const goal = await loadGoal(admin, s.userId, level, today, progress);
      const words = wordsFor(level).filter((w) => !list || list.includes(w.id));
      const mine = words.flatMap((w) => {
        const p = progress.get(w.id);
        // (One of them skipped before there was a list is asked all the same.)
        return p ? [list ? { ...p, removed_at: null } : p] : [];
      });
      const refreshers = sessions.filter((x) => x.refresher && x.finished_at);
      // One day more than shown: the words mastered before the first week, so it says what that week gained.
      const all = dashboardDays({ level, today, tz: WORDS_TZ, sessions, answers, progress: mine, readings, formulas, times, asks: goal?.asks, n: DASHBOARD_DAYS + 1 });
      const days = all.slice(1);
      return {
        id: s.userId,
        name: firstName(s.name),
        level,
        study,
        // How many questions are in their review queue (/tuttles/api/parent/sections).
        toReview: toReview(sections),
        totalWords: words.length,
        mastered: days[days.length - 1]?.mastered ?? 0,
        // Where they are against where they should be, and how many of the mastered words asked again in refreshers they still had.
        goal: list && goal
          ? {
              ...goalStanding(list, progress, today, goal.start, refreshers.map((x) => x.day)),
              kept: refreshers.reduce((n, x) => n + x.correct, 0),
              checked: refreshers.reduce((n, x) => n + x.answered, 0),
            }
          : null,
        days,
        weeks: dashboardWeeks(days, all[0]?.mastered ?? 0),
        practice: practiceWords(words, progress, today),
        vocabStreak: vocabStreak(level, sessions, today, goal?.asks),
        math: dashboardMath(summarize({ kid: s.userId, name: s.name, level, today, tz: WORDS_TZ, answers, runs })),
        times: dashboardTimes(facts),
        formulas: level === "adult" ? null : dashboardFormulas(level, mastery, today),
        house: dashboardHouse(houses.get(s.userId)?.json),
      };
    }),
  );
  return NextResponse.json({ today, daysLeft: daysBetween(today, TEST_DATE), kids }, NO_STORE);
}
