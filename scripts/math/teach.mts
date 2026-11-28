/**
 * Writes the lesson Tuttles Math shows after a miss: for every question in
 * the two banks, why each wrong choice is wrong (the slip that leads there),
 * a few steps on how to think it through, and one idea to keep. The app types
 * it out, and the kid can't go on to their stars until it's all there.
 *
 * Runs through the Message Batches API. The model works each question out
 * first; a lesson whose answer doesn't match the bank's is left out (and
 * listed), so the app falls back to the bank's own explanation for it.
 *
 *   tsx --env-file=.env.local scripts/math/teach.mts run              # submit what's missing, wait, keep the results
 *   tsx --env-file=.env.local scripts/math/teach.mts wait <batch id>  # pick up a batch already submitted
 *   tsx --env-file=.env.local scripts/math/teach.mts sample middle 3  # one request for the first 3, printed
 *   tsx scripts/math/teach.mts build                                  # check the results, write the app's teach-<level>.json
 *
 * Raw results stay in scripts/math/source/teach-raw-<level>.json, keyed by
 * question id, so a rerun only asks for what's missing.
 */
import Anthropic from "@anthropic-ai/sdk";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { BANK_DIR, LATEX_COMMANDS, LEVELS, bankFile, here, textProblems, type Bank, type Level, type Question } from "./bank.mjs";

const MODEL = "claude-opus-5-5";
/** Questions to a request. TEACH_PER_REQUEST=1 finds which question a refused request stumbled on. */
const PER_REQUEST = Number(process.env.TEACH_PER_REQUEST) || 8;
const LETTERS = ["A", "B", "C", "D", "E"];

type Raw = {
  id: string;
  solve: string;
  answer: string;
  wrong: { choice: string; why: string }[];
  steps: string[];
  idea: string;
};
/**
 * What the app reads (MathTeach in MathBank.swift). Keyed by the choices'
 * words, not their places, and with the answer's words: a later fix to a
 * question's choices (corrections-<level>.json keeps its id) then leaves the
 * lesson unused rather than wrong.
 */
type Lesson = { answer: string; wrong: Record<string, string>; steps: string[]; idea: string };
type TeachFile = { bank: string; level: Level; lessons: Record<string, Lesson> };

const rawPath = (level: Level) => path.join(here, "source", `teach-raw-${level}.json`);
const teachPath = (level: Level) => path.join(BANK_DIR, `teach-${level}.json`);
const loadBank = (level: Level) => JSON.parse(readFileSync(bankFile(BANK_DIR, level), "utf8")) as Bank;
const loadRaw = (level: Level): Record<string, Raw> =>
  existsSync(rawPath(level)) ? (JSON.parse(readFileSync(rawPath(level), "utf8")) as Record<string, Raw>) : {};

const schema = {
  type: "object",
  additionalProperties: false,
  required: ["lessons"],
  properties: {
    lessons: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["id", "solve", "answer", "wrong", "steps", "idea"],
        properties: {
          id: { type: "string" },
          solve: { type: "string" },
          answer: { type: "string", enum: LETTERS.slice(0, 4) },
          wrong: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              required: ["choice", "why"],
              properties: { choice: { type: "string", enum: LETTERS.slice(0, 4) }, why: { type: "string" } },
            },
          },
          steps: { type: "array", items: { type: "string" } },
          idea: { type: "string" },
        },
      },
    },
  },
};

const system = (level: Level) => `You write the short lesson a kid reads in the Tuttles Math game right after missing an ISEE practice question. ${
  level === "lower" ? "These kids are 9 to 11, preparing for the ISEE Lower Level (entering grades 5 and 6)." : "These kids are 11 to 13, preparing for the ISEE Middle Level (entering grades 7 and 8)."
} A miss ends their run. Then the game shows the question, the choice they picked, the right answer, and your lesson, typed out letter by letter so they read along. It has to be short, kind, plain, and exactly right.

For each question:
- solve: work it out yourself first, briefly. Nobody sees this.
- answer: the letter you got. If it isn't the bank's answer, say so honestly; don't bend your working to match.
- wrong: one entry for every wrong choice (every letter except the bank's answer). One or two sentences, spoken to a kid who picked it. Name the slip that most likely lands on that number, specifically, with the numbers from the question ("You found one part, 8, but the question asks for the boys, who are 2 parts."), then why that isn't what was asked. Never just "this is incorrect". If no sensible slip leads there, say what would have to be true for it to be right, and why it isn't.
- steps: how to think about it, 2 to 4 steps, each one short sentence, in order, the way a good tutor talks a kid through it. First what the question is really asking or the key idea, then the working, ending on the answer. The bank's own explanation is given; your steps must agree with it.
- idea: one sentence to remember next time: the general rule or habit, not this question's numbers.

Writing rules, because the app renders a small subset:
- Maths goes between single dollar signs, like $3 \\times 8 = 24$ or $\\frac{2}{7}$. Only these LaTeX commands exist: ${LATEX_COMMANDS.map((c) => "\\" + c).join(", ")}. No \\text, \\left, \\right, \\%, \\dfrac or anything else. Plain numbers and words don't need dollar signs.
- A money dollar is written \\$ and never goes inside maths: "\\$4.50".
- No line breaks, no markdown, no bullet characters, no emoji.
- Short words. ${level === "lower" ? "A 4th grader should be able to read it." : "A 6th grader should be able to read it."} Talk to them as "you". Warm but not gushing: no "Great try!", at most one exclamation mark in the whole lesson.
- For "comparison" questions (Column A against Column B), the four choices are always the same four statements; explain in terms of the two quantities.
- When a question has a figure, it's given as drawing instructions; its labels are what the kid sees.`;

function describe(q: Question) {
  const lines = [`id: ${q.id}`, `type: ${q.type}, topic: ${q.topic}`, `question: ${q.prompt}`];
  if (q.columnA !== null) lines.push(`Column A: ${q.columnA}`, `Column B: ${q.columnB ?? ""}`);
  if (q.diagram) lines.push(`figure: ${JSON.stringify(q.diagram)}`);
  q.choices.forEach((c, i) => lines.push(`${LETTERS[i]}. ${c}`));
  lines.push(`bank's answer: ${LETTERS[q.answer]}`, `bank's explanation: ${q.explanation.replaceAll("\n", " / ")}`);
  return lines.join("\n");
}

function requests(level: Level, questions: Question[]) {
  const out = [];
  for (let i = 0; i < questions.length; i += PER_REQUEST) {
    const group = questions.slice(i, i + PER_REQUEST);
    out.push({
      custom_id: `${level}-${String(i / PER_REQUEST).padStart(3, "0")}-${PER_REQUEST === 1 ? group[0].id : Date.now().toString(36)}`,
      params: {
        model: MODEL,
        max_tokens: 24000,
        system: [{ type: "text" as const, text: system(level), cache_control: { type: "ephemeral" as const } }],
        messages: [
          { role: "user" as const, content: `Write the lessons for these ${group.length} questions, in this order.\n\n${group.map(describe).join("\n\n")}` },
        ],
        output_config: { format: { type: "json_schema", schema } },
      },
    });
  }
  return out;
}

function missing(level: Level) {
  const have = loadRaw(level);
  return loadBank(level).questions.filter((q) => !have[q.id]);
}

async function submit(client: Anthropic) {
  const all = LEVELS.flatMap((level) => requests(level, missing(level)));
  if (all.length === 0) {
    console.log("nothing missing");
    return null;
  }
  // The SDK's types predate output_config on batch params.
  const batch = await client.messages.batches.create({ requests: all } as unknown as Anthropic.Messages.BatchCreateParams);
  console.log(`batch ${batch.id}: ${all.length} requests (${LEVELS.map((l) => `${missing(l).length} ${l}`).join(", ")})`);
  return batch.id;
}

function keep(level: Level, text: string, store: Record<string, Raw>) {
  const parsed = JSON.parse(text) as { lessons: Raw[] };
  for (const lesson of parsed.lessons) store[lesson.id] = lesson;
  return parsed.lessons.length;
}

async function wait(client: Anthropic, id: string) {
  for (;;) {
    const batch = await client.messages.batches.retrieve(id);
    if (batch.processing_status === "ended") {
      console.log("ended", JSON.stringify(batch.request_counts));
      break;
    }
    console.log(new Date().toISOString(), batch.processing_status, JSON.stringify(batch.request_counts));
    await new Promise((r) => setTimeout(r, 30_000));
  }
  const stores = { lower: loadRaw("lower"), middle: loadRaw("middle") };
  let ok = 0;
  let bad = 0;
  for await (const item of await client.messages.batches.results(id)) {
    const level = item.custom_id.split("-")[0] as Level;
    if (item.result.type !== "succeeded" || item.result.message.stop_reason !== "end_turn") {
      bad++;
      console.log(item.custom_id, item.result.type === "succeeded" ? `stopped: ${item.result.message.stop_reason}` : item.result.type);
      continue;
    }
    const text = item.result.message.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
    try {
      keep(level, text, stores[level]);
      ok++;
    } catch {
      bad++;
      console.log(item.custom_id, "unparseable");
    }
  }
  for (const level of LEVELS) writeFileSync(rawPath(level), JSON.stringify(stores[level], null, 1) + "\n");
  console.log(`requests ok ${ok}, failed ${bad}. Still missing: ${LEVELS.map((l) => `${missing(l).length} ${l}`).join(", ")}`);
}

/** Checks every raw lesson against its question and writes the app's files. */
function build() {
  let problems = 0;
  for (const level of LEVELS) {
    const bank = loadBank(level);
    const raw = loadRaw(level);
    const lessons: Record<string, Lesson> = {};
    const disagree: string[] = [];
    for (const q of bank.questions) {
      const r = raw[q.id];
      if (!r) continue;
      const found: string[] = [];
      if (r.answer !== LETTERS[q.answer]) {
        disagree.push(`${q.id}: worked out ${r.answer}, bank says ${LETTERS[q.answer]} (${q.prompt.slice(0, 70)})`);
        continue;
      }
      const wrong: Record<string, string> = {};
      for (const w of r.wrong) {
        const i = LETTERS.indexOf(w.choice);
        if (i === q.answer || i < 0 || i >= q.choices.length) found.push(`a "why" for ${w.choice}, which isn't a wrong choice`);
        else wrong[q.choices[i]] = w.why.trim();
      }
      q.choices.forEach((c, i) => {
        if (i !== q.answer && !wrong[c]) found.push(`no "why" for ${LETTERS[i]}`);
      });
      if (r.steps.length < 2 || r.steps.length > 5) found.push(`${r.steps.length} steps`);
      for (const s of [...r.steps, r.idea, ...Object.values(wrong)]) {
        for (const p of textProblems(s)) found.push(`${p} in "${s.slice(0, 60)}"`);
        if (s.length > 320) found.push(`a line ${s.length} long: "${s.slice(0, 60)}…"`);
      }
      if (found.length) {
        problems += found.length;
        console.log(`${q.id}: ${found.join("; ")}`);
        continue;
      }
      lessons[q.id] = { answer: q.choices[q.answer], wrong, steps: r.steps.map((s) => s.trim()), idea: r.idea.trim() };
    }
    const file: TeachFile = { bank: bank.version, level, lessons };
    writeFileSync(teachPath(level), JSON.stringify(file, null, 1) + "\n");
    console.log(`${level}: ${Object.keys(lessons).length} of ${bank.questions.length} lessons written`);
    if (disagree.length) console.log(`  ${disagree.length} where the working disagrees with the bank (left to the bank's explanation):\n  ${disagree.join("\n  ")}`);
  }
  if (problems) process.exitCode = 1;
}

async function main() {
  const [command, a, b] = process.argv.slice(2);
  if (command === "build") return build();
  const client = new Anthropic({ maxRetries: 5 });
  if (command === "run") {
    const id = await submit(client);
    if (id) await wait(client, id);
  } else if (command === "wait" && a) {
    await wait(client, a);
  } else if (command === "sample") {
    const level: Level = a === "lower" ? "lower" : "middle";
    const [request] = requests(level, loadBank(level).questions.slice(0, Number(b) || 3));
    const message = await client.messages.stream(request.params as unknown as Anthropic.MessageStreamParams).finalMessage();
    console.log(message.content.flatMap((x) => (x.type === "text" ? [x.text] : [])).join(""));
    console.error(JSON.stringify(message.usage));
  } else {
    console.log("usage: teach.mts run | wait <batch id> | sample <level> <n> | build");
  }
}

main().catch((error) => {
  if (error instanceof Anthropic.APIError) console.error(`API error ${error.status}: ${error.message}`);
  else console.error(error);
  process.exit(1);
});
