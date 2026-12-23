// Formulas in the Tuttles app, as the website keeps it: each day's time and
// answers from each device (/tuttles/api/formulas/days), so the Parent
// Dashboard can show them against the five minutes a day. The formulas and
// the quiz are all in the app (ios/Tuttles/Shared/Formulas); the table is
// supabase/migrations/00250_tuttles_formula_days.sql.

/** One day on one device: its running totals, not what's new since last time. */
export type FormulaDay = { day: string; ms: number; answered: number; correct: number };

export type FormulaDays = { device: string; level: "lower" | "middle"; days: FormulaDay[]; dropped: number };

/** More than a device will ever have waiting. */
export const MAX_FORMULA_DAYS = 400;

const DAY_MS = 86_400_000;
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const whole = (v: unknown, max: number): v is number => typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= max;
const isDay = (v: unknown): v is string => {
  if (typeof v !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const at = new Date(`${v}T00:00:00Z`);
  return !Number.isNaN(at.getTime()) && at.toISOString().startsWith(v);
};

function formulaDay(v: unknown): FormulaDay | null {
  if (!record(v)) return null;
  const { day, ms, answered, correct } = v;
  if (!isDay(day) || !whole(ms, DAY_MS) || !whole(answered, 100_000) || !whole(correct, answered)) return null;
  return { day, ms, answered, correct };
}

/**
 * What the device sent: `{ device, level, days: [...] }`. A malformed day is
 * dropped rather than holding up the rest, as Reading's results are.
 */
export function parseFormulaDays(body: unknown): FormulaDays | { error: string; status: 400 | 413 } {
  if (!record(body)) return { error: "the body must be a JSON object", status: 400 };
  const { device, level, days } = body;
  if (typeof device !== "string" || !UUID.test(device)) return { error: "device must be a UUID", status: 400 };
  if (level !== "lower" && level !== "middle") return { error: "level must be lower or middle", status: 400 };
  const parsed = parseDays(days);
  return "error" in parsed ? parsed : { device: device.toLowerCase(), level, ...parsed };
}

/** The days themselves, the last of each; Times tables sends the same. */
export function parseDays(days: unknown): { days: FormulaDay[]; dropped: number } | { error: string; status: 400 | 413 } {
  if (!Array.isArray(days)) return { error: "days must be a list", status: 400 };
  if (days.length > MAX_FORMULA_DAYS) return { error: `too many days at once: ${MAX_FORMULA_DAYS} at most`, status: 413 };
  const good = days.map(formulaDay).filter((d) => d !== null);
  return { days: [...new Map(good.map((d) => [d.day, d])).values()], dropped: days.length - good.length };
}

/** Each day's time on the devices other than this one. */
export function timeElsewhere(rows: { day: string; device: string; ms: number }[], device: string): Record<string, number> {
  const out: Record<string, number> = {};
  for (const r of rows) if (r.device !== device) out[r.day] = (out[r.day] ?? 0) + r.ms;
  return out;
}
