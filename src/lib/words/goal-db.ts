import "server-only";

import type { createAdminClient } from "@/lib/supabase/admin";
import { ASK_MOST, GOAL_BY, GOAL_FROM, askFor, goalWords, masteredOf, stepsOf, type GoalStart } from "@/lib/words/goal";
import type { Asks } from "@/lib/words/schedule";
import { loadProgress } from "@/lib/words/session";
import type { Level, Progress } from "@/lib/words/types";

/** `began` is how many were mastered when it did. */
export type Goal = { start: GoalStart; began: number; asks: Asks };

type Row = { day: string; goal: number; steps: number; mastered: number };

/**
 * Where a kid's goal began and how many questions each day of it has asked
 * for. Today's is settled the first time today is looked at, and kept, so it
 * doesn't move as they work through it. Null for the parents.
 */
export async function loadGoal(
  admin: ReturnType<typeof createAdminClient>,
  userId: string,
  level: Level,
  today: string,
  progress?: Map<string, Progress>,
): Promise<Goal | null> {
  const words = goalWords(level);
  if (!words) return null;
  const read = async () => {
    const { data, error } = await admin.from("words_goal_days").select("day, goal, steps, mastered").eq("user_id", userId).eq("level", level).order("day");
    if (error) throw new Error(error.message);
    return (data ?? []) as Row[];
  };
  let rows = await read();
  const going = today >= GOAL_FROM && today <= GOAL_BY;
  if ((going && !rows.some((r) => r.day === today)) || rows.length === 0) {
    const now = progress ?? (await loadProgress(userId, level, admin));
    const steps = stepsOf(words, now);
    // Not begun yet: from wherever they are.
    if (!going) return { start: { day: GOAL_FROM, steps }, began: masteredOf(words, now), asks: new Map() };
    const { error } = await admin
      .from("words_goal_days")
      .upsert({ user_id: userId, level, day: today, goal: askFor(words, now, today), steps, mastered: masteredOf(words, now) }, { onConflict: "user_id,level,day", ignoreDuplicates: true });
    if (error) throw new Error(error.message);
    // (Read again: another device may have settled it first.)
    rows = await read();
  }
  // (A day settled before the most a day asks for came down is held to it too.)
  return { start: { day: rows[0].day, steps: rows[0].steps }, began: rows[0].mastered, asks: new Map(rows.map((r) => [r.day, Math.min(r.goal, ASK_MOST)])) };
}
