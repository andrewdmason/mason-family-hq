import { NextResponse } from "next/server";
import { NO_STORE, vocabPlayer } from "@/lib/tuttles/vocab";
import { loadKnown } from "@/lib/words/session";

export const runtime = "nodejs";

/**
 * How far along a kid is with the most important words (src/lib/words/known.ts).
 *
 *   GET → { known: { known, started, ready, total } | null }
 *
 * Null for someone with no test to be ready for, or too little to go on.
 */
export async function GET(request: Request) {
  const player = await vocabPlayer(request);
  if (player instanceof NextResponse) return player;
  return NextResponse.json({ known: await loadKnown(player.profile) }, NO_STORE);
}
