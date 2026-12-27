import "server-only";

import { NextResponse } from "next/server";
import { tuttlesCaller } from "@/lib/tuttles/context";
import { SESSION_QUESTIONS_BEFORE } from "@/lib/words/schedule";
import { getProfile, setProfile, type Profile } from "@/lib/words/session";

/**
 * The level a parent plays at as themselves: the parents' own bank, a hundred
 * words of the "parsimonious" kind (src/lib/words/content/adult.json).
 */
export const PARENT_LEVEL = "adult" as const;
/**
 * What a parent played before there was one, and still does in an app from
 * then: Sebastian's (Middle). That app can't read a level it's never heard of.
 */
const PARENT_LEVEL_BEFORE = "middle" as const;
/**
 * What an app knows of Vocab, said with every request (ChatStore.authorize):
 * the parents' bank ("adult"), sessions of twelve questions ("short"), and
 * refreshers ("refreshers").
 */
const KNOWS_HEADER = "x-tuttles-vocab";
/**
 * An app that says this pays its chests for a session of twelve. One that
 * doesn't pays for 25, so 25 is what it goes on being handed until it's
 * updated: twelve would pay it double.
 */
const KNOWS_SHORT = "short";
/** An app that says this has refreshers (REFRESHER_QUESTIONS), so its Today can ask for one. */
const KNOWS_REFRESHERS = "refreshers";
export const knowsRefreshers = (request: Request) => knowsOf(request).includes(KNOWS_REFRESHERS);
const knowsOf = (request: Request) => (request.headers.get(KNOWS_HEADER) ?? "").split(",").map((l) => l.trim());

// Vocab in the Tuttles app: the ISEE vocabulary practice of /words
// (src/lib/words), played natively. The routes under /tuttles/api/vocab are
// the website's own actions (src/app/(words)/words/actions.ts) for a phone,
// which sends its access token instead of cookies.

export type VocabCaller =
  /** A parent in the parents' own view: both kids, read-only. */
  | { parentView: true; userId: string }
  /**
   * A kid, or a parent's phone being used as one (the app's account picker).
   * Like a chat, the practice is then the kid's own: it's their level, their
   * session and their progress, whoever is holding the phone. `parentSelf`:
   * a parent as themselves, whose house in the town is Mom & Dad's
   * (src/lib/tuttles/town.ts).
   */
  | { parentView: false; userId: string; name: string; profile: Profile | null; parentSelf: boolean };

export async function vocabCaller(request: Request): Promise<VocabCaller | { error: string; status: number }> {
  const caller = await tuttlesCaller(request);
  if ("error" in caller) return caller;
  const { student } = caller;
  if (student.preview) return { parentView: true, userId: student.ownerId };
  let profile = await getProfile(student.ownerId);
  const knows = knowsOf(request);
  if (student.parentSelf) {
    // A parent as themselves has a profile of their own, so their answers,
    // sessions, runs and house are kept apart from the kids', and plays the
    // parents' words. What's been done at a level is kept under that level, so
    // moving between them (an older app on another device, or a kid's page on
    // /words) loses nothing.
    const level = knows.includes(PARENT_LEVEL) ? PARENT_LEVEL : !profile || profile.level === PARENT_LEVEL ? PARENT_LEVEL_BEFORE : profile.level;
    if (profile?.level !== level) profile = await setProfile(student.ownerId, level);
  }
  if (profile && !knows.includes(KNOWS_SHORT)) profile = { ...profile, questions: SESSION_QUESTIONS_BEFORE };
  return { parentView: false, userId: student.ownerId, name: student.name, profile, parentSelf: student.parentSelf === true };
}

/** The kid whose session this is, or the response that says why there isn't one. */
export async function vocabPlayer(request: Request): Promise<{ userId: string; profile: Profile } | NextResponse> {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (caller.parentView || !caller.profile) return NextResponse.json({ error: "Vocab isn't set up for you yet." }, { status: 403 });
  return { userId: caller.userId, profile: caller.profile };
}

export async function jsonBody(request: Request): Promise<Record<string, unknown> | null> {
  try {
    const body = await request.json();
    return body && typeof body === "object" ? (body as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

export const NO_STORE = { headers: { "Cache-Control": "no-store" } };
