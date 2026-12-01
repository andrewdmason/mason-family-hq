// Reading Comprehension in the Tuttles app, as the website keeps it: only the
// score of each passage done, sent up from the device it was done on
// (/tuttles/api/reading/results) so the Parent Dashboard can count them. The
// passages themselves are tuttles_reading_passages (00243); the results table
// is supabase/migrations/00244_tuttles_reading_results.sql.

/** One passage done, as the device sends it (ReadingResult in ios/Tuttles/Shared/Reading/Reading.swift). */
export type ReadingDone = {
  passage: string;
  level: "lower" | "middle";
  correct: number;
  total: number;
  ms: number;
  /** When it was finished, ISO 8601. */
  at: string;
};

/** More than any kid will do: the device sends every one it has each time. */
export const MAX_READING_RESULTS = 2000;

const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const whole = (v: unknown): v is number => typeof v === "number" && Number.isInteger(v) && v >= 0;

/** One result, or why it can't be kept. */
function result(v: unknown): ReadingDone | string {
  if (!record(v)) return "not an object";
  const { passage, level, correct, total, ms, at } = v;
  if (typeof passage !== "string" || passage.length === 0 || passage.length > 100) return "passage";
  if (level !== "lower" && level !== "middle") return "level";
  if (!whole(correct) || !whole(total) || total === 0 || correct > total || total > 50) return "score";
  if (ms != null && !whole(ms)) return "ms";
  if (typeof at !== "string" || Number.isNaN(Date.parse(at))) return "at";
  return { passage, level, correct, total, ms: (ms as number | undefined) ?? 0, at };
}

/**
 * What the device sent: `{ results: [...] }`. A malformed result is dropped
 * rather than holding up the rest, as Math's are; only a body that isn't an
 * object or a list (400) or is more than a call may carry (413) is refused.
 */
export function parseReadingResults(body: unknown): { results: ReadingDone[]; dropped: number } | { error: string; status: 400 | 413 } {
  if (!record(body)) return { error: "the body must be a JSON object", status: 400 };
  if (!Array.isArray(body.results)) return { error: "results must be a list", status: 400 };
  if (body.results.length > MAX_READING_RESULTS) return { error: `too many results at once: ${MAX_READING_RESULTS} at most`, status: 413 };
  const byPassage = new Map<string, ReadingDone>();
  let dropped = 0;
  for (const v of body.results) {
    const r = result(v);
    if (typeof r === "string") dropped += 1;
    else byPassage.set(r.passage, r);
  }
  return { results: [...byPassage.values()], dropped };
}
