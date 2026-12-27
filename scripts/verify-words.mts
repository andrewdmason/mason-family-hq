/**
 * Runs the Words schedule (src/lib/words/schedule.ts) through every day from
 * now to the test for a few made-up students, and checks the promises it
 * makes: a word is asked once in a session, a miss comes back in the next
 * session that day and the next day, a word is never asked the same way twice
 * running, reviews don't pile up past what a
 * day can clear, word parts are all met in the first weeks, and no new words
 * arrive in the last week.
 *
 *   npm run verify:words
 */
import { existsSync, readFileSync } from "node:fs";
import { allParts, partsFor, wordsFor } from "@/lib/words/content";
import { addDays, answerCounts, applyAnswer, daysBetween, isTestDaySession, newWordsAllowed, owedFirstFor, owedToday, pickForm, pickNext, pickWrong, SESSION_QUESTIONS, testDateFor, TEST_DATE, WRONG_CHOICES } from "@/lib/words/schedule";
import { statusOf, type Level, type Progress, type Result } from "@/lib/words/types";
import { parity, PARITY_FILE } from "./words/parity";

let failures = 0;
function check(ok: boolean, what: string) {
  if (!ok) {
    failures++;
    console.log(`  FAIL ${what}`);
  }
}

check(
  !answerCounts({ result: "wrong", ms: 2_900 }) && !answerCounts({ result: "dontknow", ms: 2_900 }) && answerCounts({ result: "correct", ms: 2_900 }) && answerCounts({ result: "wrong", ms: 3_000 }) && !answerCounts({ result: "correct", ms: 900 }),
  "a quick miss doesn't count toward the day, and a quick right answer does",
);

// A small seeded generator so a run can be repeated.
function rng(seed: number) {
  let s = seed;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}

type Student = { name: string; level: Level; total: number; knows: number; learns: number; skips: number[]; perDay?: number };

function simulate(st: Student, start: string) {
  const rand = rng(st.name.length * 7919);
  const words = wordsFor(st.level);
  const parts = allParts();
  const progress = new Map<string, Progress>();
  // What they walk in knowing, and how many times they've been shown each of the rest.
  const known = new Set([...words, ...parts].filter(() => rand() < st.knows).map((it) => it.id));
  const shown = new Map<string, number>();
  const days = daysBetween(start, TEST_DATE);
  let maxDue = 0;
  let newInLastWeek = 0;
  let sessions = 0;
  // Sentence completions asked, and those asked with three vocab words they'd met as the wrong answers.
  let sentences = 0;
  let allMet = 0;

  for (let d = 0; d < days; d++) {
    const today = addDays(start, d);
    if (st.skips.includes(d)) continue;
    for (let round = 0; round < (st.perDay ?? 1); round++) {
    sessions++;
    const asked: string[] = [];
    const due = [...progress.values()].filter((p) => p.due_on <= today).length;
    maxDue = Math.max(maxDue, due);
    // Missed in an earlier session today and not got right since: this session owes them another go.
    const owed = [...progress.values()].filter((p) => owedToday(p, today)).map((p) => p.item);

    for (let position = 1; position <= st.total; position++) {
      const pick = pickNext({ words, parts, progress, today, position, total: st.total, asked });
      check(!!pick, `${st.name} day ${d} q${position}: nothing to ask`);
      if (!pick) break;
      check(!asked.includes(pick.item), `${st.name} day ${d} q${position}: ${pick.item} asked twice in a session`);
      const item = [...words, ...parts].find((it) => it.id === pick.item)!;
      const before = progress.get(item.id) ?? null;
      const form = pickForm(item, before);
      if (item.forms[form].kind === "sc") {
        const f = item.forms[form];
        const wrong = pickWrong(f, progress, (list) => list.slice().sort(() => rand() - 0.5));
        const texts = new Set([f.answer, ...wrong.map((w) => w.text)].map((t) => t.toLowerCase()));
        check(wrong.length === WRONG_CHOICES && texts.size === WRONG_CHOICES + 1, `${st.name}: ${item.id} ${form} asked with ${[...texts].join(", ")}`);
        const metDecoy = (text: string) => (f.decoys ?? []).some((d) => d.text === text && progress.has(d.item));
        sentences++;
        if (wrong.every((w) => metDecoy(w.text))) allMet++;
      }
      check(!before || before.last_form !== form || Object.keys(item.forms).length === 1, `${st.name}: ${item.id} asked as ${form} twice running`);
      if (!before && item.type === "word") {
        check(newWordsAllowed(today), `${st.name}: new word ${item.id} on ${today}, inside the last week`);
        if (!newWordsAllowed(today)) newInLastWeek++;
      }
      const times = shown.get(item.id) ?? 0;
      const chance = known.has(item.id) ? 0.95 : Math.min(0.95, times * st.learns);
      const roll = rand();
      const result: Result = roll < chance ? "correct" : roll < chance + (1 - chance) * 0.6 ? "dontknow" : "wrong";
      shown.set(item.id, times + 1);
      progress.set(item.id, applyAnswer(before, item.id, form, result, today, `${today}T20:00:00Z`, null));
      if (result !== "correct") check(progress.get(item.id)!.due_on === addDays(today, 1), `${st.name}: missed ${item.id} isn't due tomorrow`);
      asked.push(item.id);
    }
    // They're what it opens with: all of them, or as many as it holds.
    const back = owed.filter((id) => asked.includes(id)).length;
    check(back >= Math.min(owed.length, owedFirstFor(st.total)), `${st.name} day ${d}: only ${back} of ${owed.length} words missed earlier that day came back in the next session`);
    }
  }

  const count = { new: 0, learning: 0, almost: 0, mastered: 0, removed: 0 };
  for (const w of words) count[statusOf(progress.get(w.id))]++;
  const partsMet = parts.filter((p) => progress.has(p.id)).length;
  const partsMastered = parts.filter((p) => statusOf(progress.get(p.id)) === "mastered").length;
  console.log(
    `${st.name} (${st.level}, knew ${Math.round(st.knows * 100)}% going in, ${sessions} sessions): met ${words.length - count.new} of ${words.length} words; mastered ${count.mastered}, almost ${count.almost}, learning ${count.learning}. Parts met ${partsMet}/${parts.length}, mastered ${partsMastered}. Most due on one morning: ${maxDue}. Sentence completions with three met vocab words as the wrong answers: ${Math.round((100 * allMet) / Math.max(1, sentences))}% of ${sentences}.`
  );
  // A sentence's answer used to be the one vocab word among everyday ones, found without reading it.
  check(allMet >= sentences * 0.8, `${st.name}: only ${allMet} of ${sentences} sentence completions asked with three vocab words they'd met`);
  check(newInLastWeek === 0, `${st.name}: ${newInLastWeek} new words in the last week`);
  check(partsMet === parts.length, `${st.name}: only ${partsMet} parts met`);
  // Three sessions' worth at one a day; at several a day, what a day and a half clears.
  const room = st.total * Math.max(3, (st.perDay ?? 1) * 1.5);
  check(maxDue <= room, `${st.name}: ${maxDue} due at once, more than ${room} questions can clear`);
  check(count.mastered >= 80, `${st.name}: only ${count.mastered} mastered`);
  return count;
}

// Unit checks on what one answer does.
{
  const day = "2026-12-01";
  const first = applyAnswer(null, "w:x", "syn1", "correct", day, "t", null);
  check(first.fast && first.stage === 3 && !!first.mastered_at && first.due_on === "2027-12-01", "right first time: known already, never asked again");
  const miss = applyAnswer(first, "w:x", "syn2", "wrong", "2026-12-20", "t", null);
  check(miss.stage === 0 && !miss.mastered_at && !miss.fast && miss.due_on === "2026-12-21", "a miss drops a mastered word back to learning, due tomorrow");
  const sameDay = applyAnswer(miss, "w:x", "sc2", "correct", "2026-12-20", "t", null);
  check(sameDay.stage === 0 && sameDay.due_on === "2026-12-21", "the catch-up in a later session that day doesn't move it on");
  check(owedToday(miss, "2026-12-20") && !owedToday(sameDay, "2026-12-20") && !owedToday(miss, "2026-12-21"), "a miss is owed another go that day, until it's answered right");
  check(!owedToday(first, "2026-12-01"), "a word known at first sight isn't owed anything");
  let p = sameDay;
  const steps: [string, number, string][] = [["2026-12-21", 1, "2026-12-24"], ["2026-12-24", 2, "2026-12-31"], ["2026-12-31", 3, "2027-01-21"]];
  for (const [on, stage, due] of steps) {
    p = applyAnswer(p, "w:x", pickFormName(p), "correct", on, "t", null);
    check(p.stage === stage && p.due_on === due, `after a miss: stage ${stage} due ${due} (got ${p.stage}, ${p.due_on})`);
  }
  check(p.correct_days === 3 && p.forms_right.length >= 2, "mastered after a miss takes three days and two ways of asking");
  function pickFormName(pr: Progress) {
    return ["syn1", "sc1", "syn2", "sc2"].find((f) => f !== pr.last_form && !pr.forms_right.includes(f)) ?? "syn1";
  }
}

const start = process.argv[2] ?? "2026-11-22";
// Sessions are twelve questions; a day is at least fifty (DAY_QUESTIONS), and eight sessions is a long one.
const total = SESSION_QUESTIONS;
simulate({ name: "Oscar-like", level: "lower", total, knows: 0.5, learns: 0.35, skips: [], perDay: 8 }, start);
simulate({ name: "Sebastian-like", level: "middle", total, knows: 0.35, learns: 0.35, skips: [], perDay: 8 }, start);
simulate({ name: "Knows-little", level: "middle", total, knows: 0.1, learns: 0.25, skips: [], perDay: 6 }, start);
simulate({ name: "Knows-most", level: "lower", total, knows: 0.8, learns: 0.35, skips: [], perDay: 8 }, start);
simulate({ name: "One-a-day", level: "middle", total, knows: 0.35, learns: 0.35, skips: [] }, start);
simulate({ name: "Misses-days", level: "lower", total, knows: 0.5, learns: 0.35, skips: [5, 6, 13, 20, 21, 22, 30, 37, 38], perDay: 8 }, start);

// The parents' words (scripts/words/build-adult.mts): a hundred, with no word
// parts and no test. A parent who starts in the kids' last week before the
// ISEE still gets new words and a "Don't know", is never asked a word the
// same way twice running, and never runs out of questions, even once every
// word's been met (which at six sessions a day is the first few days).
{
  const words = wordsFor("adult");
  const testDate = testDateFor("adult");
  check(words.length === 100, `the parents' bank has ${words.length} words`);
  check(partsFor("adult").length === 0, "the parents' words come with word parts");
  for (const w of words) {
    const forms = Object.values(w.forms);
    check(forms.length === 3 && forms.every((f) => f.traps.length === WRONG_CHOICES), `${w.id} isn't asked three ways with three wrong answers each`);
  }
  const rand = rng(4099);
  const known = new Set(words.filter(() => rand() < 0.4).map((w) => w.id));
  const shown = new Map<string, number>();
  const progress = new Map<string, Progress>();
  const from = addDays(TEST_DATE, -6);
  let newOnDayOne = 0;
  for (let d = 0; d < 60; d++) {
    const today = addDays(from, d);
    check(!isTestDaySession(today, testDate), `parents: ${today} is a test-day session`);
    for (let round = 0; round < 6; round++) {
      const asked: string[] = [];
      for (let position = 1; position <= SESSION_QUESTIONS; position++) {
        const pick = pickNext({ words, parts: [], progress, today, testDate, position, total: SESSION_QUESTIONS, asked });
        check(!!pick, `parents day ${d} q${position}: nothing to ask`);
        if (!pick) break;
        check(!asked.includes(pick.item), `parents day ${d} q${position}: ${pick.item} asked twice in a session`);
        const item = words.find((w) => w.id === pick.item)!;
        const before = progress.get(item.id) ?? null;
        const form = pickForm(item, before);
        check(!before || before.last_form !== form, `parents: ${item.id} asked as ${form} twice running`);
        if (!before && d === 0) newOnDayOne++;
        const times = shown.get(item.id) ?? 0;
        const chance = known.has(item.id) ? 0.95 : Math.min(0.95, times * 0.35);
        const result: Result = rand() < chance ? "correct" : rand() < 0.6 ? "dontknow" : "wrong";
        shown.set(item.id, times + 1);
        progress.set(item.id, applyAnswer(before, item.id, form, result, today, `${today}T20:00:00Z`, null));
        asked.push(item.id);
      }
    }
  }
  const mastered = words.filter((w) => statusOf(progress.get(w.id)) === "mastered").length;
  console.log(`A parent (adult, knew 40% going in, 360 sessions): met ${progress.size} of ${words.length} words, ${newOnDayOne} of them on the first day; mastered ${mastered}.`);
  check(newOnDayOne > 0, "parents: no new words in the kids' last week before the ISEE");
  check(progress.size === words.length, `parents: only ${progress.size} words met`);
  check(mastered >= 90, `parents: only ${mastered} mastered`);
}

// The Tuttles app plays by its own copy of these rules, held to them by a file
// of sessions played here. A change to the schedule has to be written into it.
check(
  existsSync(PARITY_FILE) && readFileSync(PARITY_FILE, "utf8") === parity(),
  "ios/Tuttles/Tests/vocab-parity.json is out of date: run `npm run words:parity`, then make VocabEngine.swift agree (the Tuttles tests say where it doesn't)",
);

if (failures > 0) {
  console.log(`\n${failures} checks failed`);
  process.exit(1);
}
console.log("\nwords schedule: all checks passed");
