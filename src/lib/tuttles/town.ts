// The town in the Tuttles app: the houses stand on one street, and what one
// player does for another (a gift left, a note, a garden watered, a surprise)
// or for the town itself (a treat for one of the pets, coins chipped in to
// something the town is building) is seen from everyone's phone. The players
// are the kids and, each as themselves, the parents, who share one house:
// Mom & Dad's.
//
// Each thing done is a small event, kept for good in the order it came and
// never changed. The phone sends the ones it has made along with the house
// (/tuttles/api/house/sync) and takes back the town: the last three weeks of
// events, what each project has come to, where each pet was last given a
// treat, and the parents and their house.
//
// This file is what the phone may send and what's made of it: no database in
// it, so it can be run in a script (scripts/verify-tuttles-town.mts). The
// reading and writing is src/lib/tuttles/town-db.ts.

import type { HouseState } from "@/lib/tuttles/house";
import { firstName, type MathState } from "@/lib/tuttles/math";

export const TOWN_KINDS = ["gift", "note", "water", "surprise", "treat", "chip"] as const;
export type TownKind = (typeof TOWN_KINDS)[number];

/** The pets a treat can be given to. */
export const TOWN_PETS = ["charlie", "pippy"] as const;

/**
 * The key of Mom & Dad's house, which both parents share. A kid's house key
 * is their user id.
 */
export const PARENTS_HOUSE = "parents";

/** The most events one call may carry. The phone sends what's left the next time. */
export const MAX_TOWN_POST = 100;
/** How far back the events the phone is sent go, in days… */
export const TOWN_DAYS = 21;
/** …and the most of them: the newest. */
export const MAX_TOWN_EVENTS = 500;

/** An event as the phone sent it, once it's been found fit to keep. */
export type TownEventIn = {
  id: string;
  kind: TownKind;
  /** The house it's for; null for a treat or a chip, which are the town's. */
  to: string | null;
  /** Only the fields its kind has. */
  data: Record<string, unknown>;
  /** The day it was done, where it was done. */
  day: string;
};

export type TownPost = {
  events: TownEventIn[];
  /** How many of what was sent couldn't be kept. */
  refused: number;
};

/** An event as it's kept, and as the phone is sent it. */
export type TownEvent = {
  id: string;
  /** Whoever did it: a user id, a parent's own when it was a parent as themselves. */
  from: string;
  to: string | null;
  kind: TownKind;
  data: Record<string, unknown>;
  day: string;
  /** When it was kept. */
  at: string;
};

/** Whoever the town is being shown to: who they are, and which house is theirs. */
export type TownViewer = { userId: string; house: string };

/** Where a pet was last given a treat. */
export type TownPet = {
  /** The house of whoever gave it. */
  home: string;
  from: string;
  at: string;
};

/** A parent, and the house they share. */
export type TownParent = {
  kid: string;
  name: string;
  role: "owner" | "parent";
  /** How they look, from what Math keeps for them; null if there's none. */
  look: Record<string, unknown> | null;
  /** Their own house as their app last sent it; null if it never has. */
  state: Record<string, unknown> | null;
};

/** What sync says of the town. */
export type Town = {
  /** The last {@link TOWN_DAYS} days, oldest first. */
  events: TownEvent[];
  /** The coins chipped in to each project, ever. */
  projects: Record<string, number>;
  /** Each pet's latest treat, ever. */
  pets: Record<string, TownPet>;
  parents: TownParent[];
  /** How many of the events just sent couldn't be kept. */
  refused: number;
};

// MARK: What the phone sends

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DAY = /^\d{4}-\d{2}-\d{2}$/;

const record = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
/**
 * Postgres won't keep a NUL or half a surrogate pair in jsonb. One would fail
 * the whole insert, and again every time the phone sent it.
 */
const keepable = (v: string) => !v.includes("\u0000") && v.isWellFormed();
const text = (v: unknown, max: number): v is string => typeof v === "string" && v.length > 0 && v.length <= max && keepable(v);
const whole = (v: unknown, min: number, max: number): v is number => typeof v === "number" && Number.isInteger(v) && v >= min && v <= max;

/** A day there has been, as YYYY-MM-DD. (The year 0000 is one here and isn't in Postgres.) */
function day(v: unknown): v is string {
  if (typeof v !== "string" || !DAY.test(v) || v.startsWith("0000")) return false;
  const t = Date.parse(`${v}T00:00:00Z`);
  return Number.isFinite(t) && new Date(t).toISOString().slice(0, 10) === v;
}

/** The kinds that are done for a house, and so say whose. */
const FOR_A_HOUSE: readonly TownKind[] = ["gift", "note", "water", "surprise"];

/** What's kept of an event's data: only the fields its kind has. Or what's wrong with it. */
function dataOf(kind: TownKind, d: Record<string, unknown>): Record<string, unknown> | string {
  switch (kind) {
    case "gift": {
      if (!text(d.item, 80)) return "data.item must be 1 to 80 characters";
      if (d.note == null) return { item: d.item };
      if (typeof d.note !== "string") return "data.note must be text, or left out";
      const note = d.note.trim();
      if (note.length > 120 || !keepable(note)) return "data.note must be 120 characters at most";
      // (A note that's only spaces is no note.)
      return note ? { item: d.item, note } : { item: d.item };
    }
    case "note": {
      const said = typeof d.text === "string" ? d.text.trim() : null;
      if (!text(said, 120)) return "data.text must be 1 to 120 characters";
      return { text: said };
    }
    case "water":
      return text(d.plot, 40) ? { plot: d.plot } : "data.plot must be 1 to 40 characters";
    case "surprise":
      return text(d.what, 40) ? { what: d.what } : "data.what must be 1 to 40 characters";
    case "treat":
      return (TOWN_PETS as readonly unknown[]).includes(d.pet) ? { pet: d.pet } : "data.pet must be one of the pets";
    case "chip":
      if (!text(d.project, 40)) return "data.project must be 1 to 40 characters";
      if (!whole(d.coins, 1, 100_000)) return "data.coins must be a whole number, 1 to 100000";
      return { project: d.project, coins: d.coins };
  }
}

/** An event, or what's wrong with it (said for whoever is working out why one was refused). */
function event(v: unknown, me: string, houses: ReadonlySet<string>): TownEventIn | string {
  if (!record(v)) return "not an object";
  if (typeof v.id !== "string" || !UUID.test(v.id)) return "id must be a uuid";
  const kind = TOWN_KINDS.find((k) => k === v.kind);
  if (!kind) return "kind isn't one there is";
  if (!day(v.day)) return "day must be a day, as YYYY-MM-DD";

  // A treat and a chip are the town's own: a `to` sent with one is left out.
  let to: string | null = null;
  if (FOR_A_HOUSE.includes(kind)) {
    if (typeof v.to !== "string") return "to must be a house";
    // (An id from the phone may come in capitals, as the kid header does.)
    to = v.to.toLowerCase();
    if (!houses.has(to)) return "to must be a kid's house, or the parents'";
    if (to === me) return "to can't be your own house";
  }

  const data = dataOf(kind, record(v.data) ? v.data : {});
  if (typeof data === "string") return data;
  return { id: v.id.toLowerCase(), kind, to, data, day: v.day };
}

/** The house key of someone playing: Mom & Dad's for a parent as themselves, else their own. */
export function houseKey(userId: string, parentSelf: boolean): string {
  return parentSelf ? PARENTS_HOUSE : userId;
}

/** Every house there is to do something for: the kids', and Mom & Dad's. */
export function townHouses(kids: string[]): Set<string> {
  return new Set([...kids.map((k) => k.toLowerCase()), PARENTS_HOUSE]);
}

/**
 * The events a call to sync carries (`town.post`), each one kept or refused
 * on its own. Nothing here turns the call away: an app from before the town
 * sends none, and one bad event mustn't hold up the house or the rest, since
 * the phone sends what it has until it's told it arrived. How many were
 * refused is counted, and goes back to the phone.
 *
 * `me` is the caller's own house key, which nothing can be sent to; null for
 * someone who is only looking (the parents' own view), and then everything
 * sent is refused. `houses` is every house key there is.
 *
 * Only the first {@link MAX_TOWN_POST} are looked at. The same id twice in
 * one call is one event, the first.
 */
export function parseTownPost(body: unknown, { me, houses }: { me: string | null; houses: ReadonlySet<string> }): TownPost {
  const town = record(body) ? body.town : null;
  const sent = record(town) && Array.isArray(town.post) ? (town.post as unknown[]) : [];
  if (me === null) return { events: [], refused: sent.length };

  let refused = Math.max(0, sent.length - MAX_TOWN_POST);
  const events = new Map<string, TownEventIn>();
  for (const v of sent.slice(0, MAX_TOWN_POST)) {
    const e = event(v, me, houses);
    if (typeof e === "string") refused += 1;
    else if (!events.has(e.id)) events.set(e.id, e);
  }
  return { events: [...events.values()], refused };
}

// MARK: What the phone is sent

/** What's written in an event that's only for its two ends: whoever sent it, and whoever's house it's for. */
const PRIVATE: Partial<Record<TownKind, string>> = { note: "text", gift: "note" };

const order = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
/** Oldest first. (`at` is always as toISOString gives it, so it sorts as text.) */
const byTime = (a: Pick<TownEvent, "at" | "id">, b: Pick<TownEvent, "at" | "id">) => order(a.at, b.at) || order(a.id, b.id);

/**
 * The events to show: the newest {@link MAX_TOWN_EVENTS} of those given,
 * oldest first. What a note says, and the note on a gift, is left in only for
 * its two ends; `me` is null for the parents' own view, which is neither.
 */
export function townEvents(me: TownViewer | null, kept: TownEvent[]): TownEvent[] {
  return [...kept]
    .sort(byTime)
    .slice(-MAX_TOWN_EVENTS)
    .map((e) => {
      const field = PRIVATE[e.kind];
      if (!field || !(field in e.data)) return e;
      if (me && (e.from === me.userId || e.to === me.house)) return e;
      const data = { ...e.data };
      delete data[field];
      return { ...e, data };
    });
}

/** What each project has come to: the coins of every chip there's been. */
export function townProjects(chips: Record<string, unknown>[]): Record<string, number> {
  const sums = new Map<string, number>();
  for (const { project, coins } of chips) {
    if (typeof project !== "string" || typeof coins !== "number") continue;
    sums.set(project, (sums.get(project) ?? 0) + coins);
  }
  return Object.fromEntries(sums);
}

/**
 * Where each pet is: at the house of whoever last gave it a treat. A parent
 * (`parents`: their user ids) gives one from Mom & Dad's.
 */
export function townPets(treats: Pick<TownEvent, "id" | "from" | "data" | "at">[], parents: ReadonlySet<string>): Record<string, TownPet> {
  const pets = new Map<string, TownPet>();
  for (const t of [...treats].sort(byTime)) {
    if (typeof t.data.pet !== "string") continue;
    pets.set(t.data.pet, { home: parents.has(t.from) ? PARENTS_HOUSE : t.from, from: t.from, at: t.at });
  }
  return Object.fromEntries(pets);
}

/**
 * The parents, the owner first and otherwise in the order given, each with
 * their own house as their app last sent it and how they look (from Math), as
 * the street has for the kids.
 */
export function townParents(
  members: { kid: string; name: string; role: "owner" | "parent" }[],
  houses: Map<string, HouseState>,
  maths: Map<string, MathState>,
): TownParent[] {
  const rank = (m: { role: string }) => (m.role === "owner" ? 0 : 1);
  return [...members]
    .sort((a, b) => rank(a) - rank(b))
    .map(({ kid, name, role }) => {
      const look = maths.get(kid)?.json.look;
      return { kid, name: firstName(name), role, look: record(look) ? look : null, state: houses.get(kid)?.json ?? null };
    });
}

/**
 * The town as one caller is shown it. `kept` is what's read back: the events
 * of the last {@link TOWN_DAYS} days, the data of every chip, and the treats
 * (the latest for each pet is all that's needed).
 */
export function town(
  me: TownViewer | null,
  kept: { events: TownEvent[]; chips: Record<string, unknown>[]; treats: Pick<TownEvent, "id" | "from" | "data" | "at">[] },
  parents: TownParent[],
  refused: number,
): Town {
  return {
    events: townEvents(me, kept.events),
    projects: townProjects(kept.chips),
    pets: townPets(kept.treats, new Set(parents.map((p) => p.kid))),
    parents,
    refused,
  };
}
