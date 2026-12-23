import "server-only";
import { createAdminClient } from "@/lib/supabase/admin";
import { topGames, type TimesGame, type TopGame } from "@/lib/tuttles/times";
import { WORDS_TZ, wordsToday } from "@/lib/words/day";
import { loadStudents } from "@/lib/words/session";

// Times Tables' games, and the top 10s made of them
// (supabase/migrations/00265_tuttles_times_games.sql).

type Admin = ReturnType<typeof createAdminClient>;

/** Keep the games. One that's here already stays as it is. */
export async function keepGames(admin: Admin, userId: string, games: TimesGame[]): Promise<void> {
  if (games.length === 0) return;
  const { error } = await admin.from("tuttles_times_games").upsert(
    games.map((g) => ({ id: g.id, user_id: userId, ended_at: new Date(g.at).toISOString(), points: g.points, level: g.level })),
    { onConflict: "id", ignoreDuplicates: true },
  );
  if (error) throw new Error(error.message);
}

/** The top 10s: the kids' games, and a parent's own when they're the one playing, as Math's are. */
export async function loadTopGames(admin: Admin, me: string, name: string): Promise<{ today: TopGame[]; all: TopGame[] }> {
  const names = new Map((await loadStudents()).map((k) => [k.userId, k.name] as [string, string]));
  if (!names.has(me)) names.set(me, name);
  const base = () => admin.from("tuttles_times_games").select("id, user_id, points, level, ended_at").in("user_id", [...names.keys()]);
  // (Today, in any time zone, is in the last two days.)
  const since = new Date(Date.now() - 2 * 24 * 3600 * 1000).toISOString();
  const [best, recent] = await Promise.all([
    base().order("points", { ascending: false }).order("ended_at").limit(10),
    base().gte("ended_at", since).order("points", { ascending: false }).limit(500),
  ]);
  const failed = best.error ?? recent.error;
  if (failed) throw new Error(failed.message);
  const games = new Map<string, TimesGame & { userId: string }>();
  for (const g of [...(best.data ?? []), ...(recent.data ?? [])] as { id: string; user_id: string; points: number; level: number; ended_at: string }[]) {
    games.set(g.id, { id: g.id, userId: g.user_id, points: g.points, level: g.level, at: Date.parse(g.ended_at) });
  }
  return topGames([...games.values()], names, me, wordsToday(), WORDS_TZ);
}
