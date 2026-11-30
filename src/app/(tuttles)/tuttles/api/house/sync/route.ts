import { NextResponse } from "next/server";
import { parseHouseSync } from "@/lib/tuttles/house";
import { keepHouse, loadHouseSync } from "@/lib/tuttles/house-db";
import { houseKey, parseTownPost, townHouses } from "@/lib/tuttles/town";
import { keepTownEvents, loadTown } from "@/lib/tuttles/town-db";
import { jsonBody, NO_STORE, vocabCaller } from "@/lib/tuttles/vocab";
import { loadStudents } from "@/lib/words/session";

export const runtime = "nodejs";

/**
 * The house in the Tuttles app: the phone hands over the purse and the house
 * as they stand, and what it has done in the town since, and takes back the
 * street and the town (src/lib/tuttles/house.ts, src/lib/tuttles/town.ts).
 *
 *   POST   Authorization: Bearer …   (X-Tuttles-Kid: a parent's phone used as a kid)
 *     { state, town: { post } }
 *     state     { rev, json } or null: the phone's own, kept here only if it's the newest
 *     town      left out by an app from before the town
 *       post    [{ id, kind, to, data, day }]: what the caller has done that the others see, 100 at most
 *                 gift      to a house   data { item, note? }
 *                 note      to a house   data { text }
 *                 water     to a house   data { plot }
 *                 surprise  to a house   data { what }
 *                 treat     the town's   data { pet }: "charlie" or "pippy"
 *                 chip      the town's   data { project, coins }
 *               `to` is a kid's user id, or "parents" for Mom & Dad's; never the caller's own house
 *   → { state, street: [{ kid, name, me, state, look }], dropped, town }
 *     state     what's kept here, only when it's newer than what was sent
 *     street    every kid's house as last sent, and how they look (from Math)
 *     dropped   a house was sent and couldn't be kept
 *     town      { events, projects, pets, parents, refused }
 *       events    [{ id, from, to, kind, data, day, at }]: the last 21 days, oldest first, the newest 500 at most
 *       projects  { project: coins }: what's been chipped in to each, ever
 *       pets      { pet: { home, from, at } }: each pet's latest treat, ever, and the house of whoever gave it
 *       parents   [{ kid, name, role, look, state }]: Mom & Dad, the owner first, and their own houses
 *       refused   how many of the events sent weren't kept
 *
 * The caller is whoever Vocab would be playing as: a kid, the kid a parent's
 * phone is being used as, or a parent as themselves, whose house in the town
 * is Mom & Dad's. A parent in the parents' own view sends nothing and is
 * shown the street and the town: anything they send is ignored (and, of the
 * town, counted as refused).
 *
 * Sending the same events again is harmless, so the phone keeps them until
 * this comes back. One that's malformed is refused on its own rather than
 * holding up the house or the rest. What a note says, and the note on a gift,
 * goes only to its two ends: whoever sent it and whoever's house it's for.
 */
export async function POST(request: Request) {
  const caller = await vocabCaller(request);
  if ("error" in caller) return NextResponse.json({ error: caller.error }, { status: caller.status });
  if (!caller.parentView && !caller.profile) return NextResponse.json({ error: "The house isn't set up for you yet." }, { status: 403 });
  const [body, kids] = await Promise.all([jsonBody(request), loadStudents()]);
  const houses = townHouses(kids.map((k) => k.userId));

  if (caller.parentView) {
    const { refused } = parseTownPost(body, { me: null, houses });
    const [house, town] = await Promise.all([loadHouseSync(null, { phoneRev: null, dropped: false }, kids), loadTown(null, refused).catch(noTown)]);
    return NextResponse.json(town ? { ...house, town } : house, NO_STORE);
  }

  const input = parseHouseSync(body);
  if ("error" in input) return NextResponse.json({ error: input.error }, { status: input.status });
  const me = { userId: caller.userId, house: houseKey(caller.userId, caller.parentSelf) };
  const post = parseTownPost(body, { me: me.house, houses });

  if (input.state) await keepHouse(caller.userId, input.state);
  // The town never holds up the house: if its events can't be kept or it can't
  // be read, the reply has no town in it, and the phone (which takes a reply
  // with a town to mean its events arrived) keeps them and sends them again.
  const town = keepTownEvents(caller.userId, post.events)
    .then(() => loadTown(me, post.refused))
    .catch(noTown);
  const [house, told] = await Promise.all([loadHouseSync(caller.userId, input, kids), town]);
  return NextResponse.json(told ? { ...house, town: told } : house, NO_STORE);
}

/** The town couldn't be kept or read: said in the log, and left out of the reply. */
function noTown(error: unknown): null {
  console.error("tuttles town:", error);
  return null;
}
