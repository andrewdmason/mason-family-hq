/**
 * The kids' goal in Vocab (src/lib/words/goal.ts): what mastering a word
 * takes, what's asked next, how many questions a day, and whether two hundred
 * words are mastered by the day before the test. Plays made-up kids through
 * every day of it.
 *
 *   npm run verify:words-goal
 */
import { wordsFor } from "@/lib/words/content";
import { ASK_LEAST, ASK_MOST, GOAL_BY, GOAL_FROM, askFor, expectedBy, goalStanding, goalWords, masteredOf, stepsOf } from "@/lib/words/goal";
import { MASTERY, REFRESHER_QUESTIONS, SESSION_QUESTIONS, addDays, applyAnswer, daysBetween, pickForm, pickGoal, pickRefresher, refresherOn, slack } from "@/lib/words/schedule";
import type { Item, Progress, Result } from "@/lib/words/types";

let failures = 0;
function check(ok: boolean, what: string) {
  if (!ok) {
    failures++;
    console.log(`  FAIL ${what}`);
  }
}

// The lists.
for (const level of ["lower", "middle"] as const) {
  const ids = goalWords(level)!;
  const words = new Map(wordsFor(level).map((w) => [w.id, w]));
  check(ids.length === 200 && new Set(ids).size === 200, `${level}: ${ids.length} words, not 200 different ones`);
  check(ids.every((id) => words.has(id)), `${level}: a word on the list isn't in its content`);
  check(ids.every((id) => Object.keys(words.get(id)?.forms ?? {}).some((f) => f.startsWith("syn"))), `${level}: a word on the list has no synonym question, so it can't be mastered`);
}
check(goalWords("adult") === null, "the parents have a goal");

// What mastering a word takes.
{
  const answer = (p: Progress | null, form: string, result: Result, day: string) => applyAnswer(p, "w:x", form, result, day, `${day}T20:00:00Z`, MASTERY);
  const play = (steps: [string, string, Result][]) => steps.reduce<Progress | null>((p, [day, form, result]) => answer(p, form, result, day), null)!;
  const first = play([["2026-12-28", "syn1", "correct"]]);
  check(first.stage === 1 && !first.mastered_at && first.due_on === "2026-12-30", "right at first sight is one day of three, not mastered");
  const three = play([["2026-12-28", "syn1", "correct"], ["2026-12-30", "sc1", "correct"], ["2027-01-04", "syn2", "correct"]]);
  check(three.stage === 3 && three.mastered_at === "2027-01-04T20:00:00Z", "right on three days over a week is mastered");
  check(play([["2026-12-28", "syn1", "correct"], ["2026-12-29", "sc1", "correct"], ["2026-12-30", "syn2", "correct"]]).stage === 2, "three days running isn't");
  check(play([["2026-12-28", "sc1", "correct"], ["2026-12-30", "sc2", "correct"], ["2027-01-04", "sc1", "correct"]]).stage === 2, "nor three sentences with no synonym");
  check(play([["2026-12-28", "syn1", "correct"], ["2026-12-28", "sc1", "correct"], ["2027-01-04", "syn2", "correct"]]).stage === 2, "twice in a day is one day");
  const missed = answer(three, "sc2", "wrong", "2027-01-07");
  check(missed.stage === 0 && missed.correct_days === 0 && !missed.mastered_at && !missed.right_since && missed.due_on === "2027-01-08", "a miss takes a mastered word off and starts it again");
  const again = answer(missed, "syn1", "correct", "2027-01-07");
  check(again.stage === 0 && again.correct_days === 0 && again.due_on === "2027-01-08", "right later the same day is practice");
  check(answer(again, "sc1", "correct", "2027-01-08").forms_right.join() === "sc1", "and doesn't count as the synonym");
  check(answer(three, "sc2", "correct", "2027-01-07").mastered_at === three.mastered_at, "a mastered word right again stays as it was");
}

check(refresherOn("2026-12-28", [], 30) === "due" && refresherOn("2026-12-28", [], 9) === null, "a refresher needs ten mastered words");
check(refresherOn("2026-12-28", ["2026-12-28"], 30) === "done" && refresherOn("2026-12-30", ["2026-12-28"], 30) === null && refresherOn("2026-12-31", ["2026-12-28"], 30) === "due", "and comes every third day");
check(expectedBy(GOAL_FROM, 200, { day: GOAL_FROM, steps: 60 }) === 60 && expectedBy(addDays(GOAL_BY, 1), 200, { day: GOAL_FROM, steps: 60 }) === 600, "the pace runs from where they began to all of them");

function rng(seed: number) {
  // (Scrambled, or neighbouring seeds begin alike.)
  let s = (seed * 2654435761) % 4294967296;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}

/** `met` words are part-way: right on so many days, the first of them so long ago. `recall` is the chance of the 1st, 2nd, 3rd… right answer after a miss. */
export type Kid = { name: string; level: "lower" | "middle"; known: number; first: number; recall: number[]; begin: (id: string, i: number) => Progress | null };

export function run(kid: Kid, seed: number, most = Infinity) {
  const rand = rng(seed);
  const ids = goalWords(kid.level)!;
  const items = new Map<string, Item>(wordsFor(kid.level).map((w) => [w.id, w]));
  const words = ids.map((id) => items.get(id)!);
  const progress = new Map<string, Progress>();
  ids.forEach((id, i) => {
    const p = kid.begin(id, i);
    if (p) progress.set(id, p);
  });
  const missedEver = new Set([...progress.values()].filter((p) => p.wrong_count + p.dontknow_count > 0).map((p) => p.item));
  const began = masteredOf(ids, progress);
  const start = { day: GOAL_FROM, steps: stepsOf(ids, progress) };
  const refreshed: string[] = [];
  const days: { ask: number; mastered: number; pace: string; off: number; news: number; right: number }[] = [];
  let held = 0, checked = 0;

  const ask = (id: string, today: string) => {
    const item = items.get(id)!;
    const before = progress.get(id) ?? null;
    const form = pickForm(item, before);
    check(!before || before.last_form !== form || Object.keys(item.forms).length === 1, `${id} asked as ${form} twice running`);
    const chance = !before ? kid.first : before.last_seen_on === today ? 0.8 : missedEver.has(id) ? kid.recall[Math.min(before.correct_days, kid.recall.length - 1)] : kid.known;
    const result: Result = rand() < chance ? "correct" : "wrong";
    if (result !== "correct") missedEver.add(id);
    progress.set(id, applyAnswer(before, id, form, result, today, `${today}T20:00:00Z`, MASTERY));
    return result === "correct";
  };

  for (let today = GOAL_FROM; today <= GOAL_BY; today = addDays(today, 1)) {
    const goal = Math.min(most, askFor(ids, progress, today));
    check(goal >= Math.min(most, ASK_LEAST) && goal <= ASK_MOST, `${today}: ${goal} questions`);
    const day = { ask: goal, mastered: 0, pace: "", off: 0, news: 0, right: 0 };
    if (goalStanding(ids, progress, today, start, refreshed).refresher === "due") {
      const asked: string[] = [];
      for (let i = 0; i < REFRESHER_QUESTIONS; i++) {
        const pick = pickRefresher({ words, progress, today, asked });
        check(!!pick && progress.get(pick.item)!.stage === 3, `${today}: a refresher ran out, or asked a word that isn't mastered`);
        if (!pick) break;
        checked++;
        held += ask(pick.item, today) ? 1 : 0;
        asked.push(pick.item);
      }
      refreshed.push(today);
    }
    for (let n = 0; n < goal; ) {
      const asked: string[] = [];
      for (let position = 1; position <= SESSION_QUESTIONS; position++, n++) {
        const pick = pickGoal({ words, progress, today, by: GOAL_BY, position, total: SESSION_QUESTIONS, asked });
        check(!!pick && !asked.includes(pick.item), `${today} q${position}: nothing to ask, or asked twice in a session`);
        if (!pick) return null;
        day.news += progress.has(pick.item) ? 0 : 1;
        day.right += ask(pick.item, today) ? 1 : 0;
        asked.push(pick.item);
      }
    }
    const standing = goalStanding(ids, progress, today, start, refreshed);
    days.push({ ...day, mastered: standing.mastered, pace: standing.pace, off: standing.pace === "behind" ? -standing.off : standing.off });
  }
  return { start: began, days, end: masteredOf(ids, progress), held, checked };
}

const part = (id: string, days: number, since: string, last: string, missed: boolean): Progress => ({
  item: id, stage: days >= 3 && daysBetween(since, last) >= 7 ? 3 : Math.min(days, 2), due_on: GOAL_FROM, fast: !missed, first_seen_on: since, last_seen_on: last,
  last_correct_on: days ? last : null, correct_days: days, right_since: days ? since : null, forms_right: days ? ["syn1", "sc1", "syn2"].slice(0, days) : [], last_form: "sc1",
  seen: days + (missed ? 1 : 0), right_count: days, wrong_count: missed ? 1 : 0, dontknow_count: 0, mastered_at: null,
});

if (!process.env.SIM_ONLY) {
  // Remembers nearly everything, with half the list met: all two hundred, in time.
  const strong: Kid = {
    name: "strong", level: "middle", known: 0.98, first: 0.7, recall: [0.95],
    begin: (id, i) => (i < 60 ? part(id, 3, "2026-11-25", "2026-12-20", true) : i < 120 ? part(id, 1, "2026-11-25", "2026-11-25", false) : null),
  };
  const a = run(strong, 7)!;
  console.log(`A kid who remembers: ${a.start} to ${a.end}. Questions a day: ${a.days.map((d) => d.ask).join(" ")}. ${a.days.map((d) => d.pace).join(" ")}`);
  check(a.end >= 170, `a kid who remembers gets only ${a.end}`);
  // Nothing known and little remembered: more is asked of them, and it says they're behind.
  const weak: Kid = { ...strong, name: "weak", known: 0.7, first: 0.3, recall: [0.55, 0.65, 0.7], begin: () => null };
  const b = run(weak, 7)!;
  console.log(`One who doesn't: ${b.start} to ${b.end}. Questions a day: ${b.days.map((d) => d.ask).join(" ")}. ${b.days.map((d) => d.pace).join(" ")}`);
  check(b.days[0].ask === ASK_MOST && b.days.at(-1)!.pace === "behind", "a kid far behind isn't asked for more, or isn't told");
  check(slack(undefined, "2027-01-03", GOAL_BY) === 0 && slack(undefined, "2027-01-04", GOAL_BY) < 0, "a week before the last day is the last to start a word");

  if (failures > 0) {
    console.log(`\n${failures} checks failed`);
    process.exit(1);
  }
  console.log("\nwords goal: all checks passed");
}
