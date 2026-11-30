import "server-only";

import { createAdminClient } from "@/lib/supabase/admin";
import { loadHouses, loadMaths } from "@/lib/tuttles/house-db";
import {
  MAX_TOWN_EVENTS,
  TOWN_DAYS,
  TOWN_PETS,
  town,
  townParents,
  type Town,
  type TownEvent,
  type TownEventIn,
  type TownKind,
  type TownParent,
  type TownViewer,
} from "@/lib/tuttles/town";
import type { Admin } from "@/lib/words/session";

// The town in the Tuttles app, kept: taking in the events the phone sends and
// reading back what the town has come to. What's allowed in is
// src/lib/tuttles/town.ts; the table is
// supabase/migrations/00238_tuttles_town.sql.

const EVENTS = "tuttles_town_events";
const COLUMNS = "id, from_id, to_house, kind, data, day, created_at";

type Row = {
  id: string;
  from_id: string;
  to_house: string | null;
  kind: TownKind;
  data: Record<string, unknown>;
  day: string;
  created_at: string;
};

const eventOf = (r: Row): TownEvent => ({
  id: r.id,
  from: r.from_id,
  to: r.to_house,
  kind: r.kind,
  data: r.data,
  day: r.day,
  at: new Date(r.created_at).toISOString(),
});

/**
 * Keep the events someone has made. One that's here already is left as it
 * is, whoever's it is: the phone sends them until it's told they arrived.
 */
export async function keepTownEvents(from: string, events: TownEventIn[]): Promise<void> {
  if (events.length === 0) return;
  const admin = createAdminClient();
  // A millisecond apart, so they stay in the order they were sent: left to the
  // table, everything in one insert would have the same time.
  const now = Date.now();
  const rows = events.map((e, i) => ({
    id: e.id,
    from_id: from,
    to_house: e.to,
    kind: e.kind,
    data: e.data,
    day: e.day,
    created_at: new Date(now + i).toISOString(),
  }));
  const { error } = await admin.from(EVENTS).upsert(rows, { onConflict: "id", ignoreDuplicates: true });
  if (error) throw new Error(error.message);
}

/** The newest events of the last {@link TOWN_DAYS} days. */
async function loadEvents(admin: Admin): Promise<TownEvent[]> {
  const since = new Date(Date.now() - TOWN_DAYS * 24 * 60 * 60 * 1000).toISOString();
  const { data, error } = await admin
    .from(EVENTS)
    .select(COLUMNS)
    .gte("created_at", since)
    .order("created_at", { ascending: false })
    .order("id", { ascending: false })
    .limit(MAX_TOWN_EVENTS);
  if (error) throw new Error(error.message);
  return ((data ?? []) as Row[]).map(eventOf);
}

/**
 * The data of every chip there's been, for what each project has come to.
 * Read a page at a time, since one read gives back only so many rows (1000,
 * as the project is set up), and until a page comes back empty, so that it's
 * right whatever that number is.
 */
async function loadChips(admin: Admin): Promise<Record<string, unknown>[]> {
  const out: Record<string, unknown>[] = [];
  for (;;) {
    const { data, error } = await admin
      .from(EVENTS)
      .select("data")
      .eq("kind", "chip")
      .order("created_at")
      .order("id")
      .range(out.length, out.length + 999);
    if (error) throw new Error(error.message);
    const rows = (data ?? []) as { data: Record<string, unknown> }[];
    if (rows.length === 0) return out;
    out.push(...rows.map((r) => r.data));
  }
}

/** The latest treat each pet has been given, however long ago. */
async function loadTreats(admin: Admin): Promise<TownEvent[]> {
  const latest = await Promise.all(
    TOWN_PETS.map(async (pet) => {
      const { data, error } = await admin
        .from(EVENTS)
        .select(COLUMNS)
        .eq("kind", "treat")
        .eq("data->>pet", pet)
        .order("created_at", { ascending: false })
        .order("id", { ascending: false })
        .limit(1);
      if (error) throw new Error(error.message);
      return ((data ?? []) as Row[]).map(eventOf);
    }),
  );
  return latest.flat();
}

/** The parents, each with their own house and how they look. */
async function loadParents(admin: Admin): Promise<TownParent[]> {
  const { data, error } = await admin
    .from("family_members")
    .select("user_id, name, role")
    .in("role", ["owner", "parent"])
    .not("user_id", "is", null)
    .order("created_at");
  if (error) throw new Error(error.message);
  const members = ((data ?? []) as { user_id: string; name: string | null; role: "owner" | "parent" }[]).map((m) => ({
    kid: m.user_id,
    name: m.name ?? "Parent",
    role: m.role,
  }));
  const ids = members.map((m) => m.kid);
  const [houses, maths] = await Promise.all([loadHouses(admin, ids), loadMaths(admin, ids)]);
  return townParents(members, houses, maths);
}

/**
 * What the phone is told of the town after a sync. `me` is whoever it's
 * shown to, and which house is theirs; null for the parents' own view, which
 * is only looking. `refused` is how many of the events just sent weren't
 * kept.
 */
export async function loadTown(me: TownViewer | null, refused: number): Promise<Town> {
  const admin = createAdminClient();
  const [events, chips, treats, parents] = await Promise.all([loadEvents(admin), loadChips(admin), loadTreats(admin), loadParents(admin)]);
  return town(me, { events, chips, treats }, parents, refused);
}
