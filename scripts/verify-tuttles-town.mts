/**
 * The town in the Tuttles app: which of the events a phone sends are kept,
 * and what the town it's shown is made of (src/lib/tuttles/town.ts).
 *
 * None of these throw when they break. An event refused for no reason is a
 * gift that never arrives; one kept that shouldn't be is a note on your own
 * door; and a note's words left in for a third party is a brother reading
 * what was written to Mom.
 *
 *   npm run verify:tuttles-town
 */

import assert from "node:assert/strict";
import {
  houseKey,
  MAX_TOWN_EVENTS,
  MAX_TOWN_POST,
  parseTownPost,
  PARENTS_HOUSE,
  town,
  townEvents,
  townHouses,
  townParents,
  townPets,
  townProjects,
  type TownEvent,
} from "../src/lib/tuttles/town";

const OSCAR = "11111111-1111-4111-8111-111111111111";
const SEB = "22222222-2222-4222-8222-222222222222";
const DAD = "33333333-3333-4333-8333-333333333333";
const MOM = "44444444-4444-4444-8444-444444444444";
const houses = townHouses([OSCAR, SEB]);

const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const day = "2026-11-29";
/** What's made of one event sent by Oscar. */
const one = (e: unknown, me: string | null = OSCAR) => parseTownPost({ state: null, town: { post: [e] } }, { me, houses });
const kept = (e: unknown, me: string | null = OSCAR) => {
  const out = one(e, me);
  assert.equal(out.refused, 0, `refused: ${JSON.stringify(e)}`);
  assert.equal(out.events.length, 1);
  return out.events[0];
};
const refused = (e: unknown, me: string | null = OSCAR) => assert.deepEqual(one(e, me), { events: [], refused: 1 }, `kept: ${JSON.stringify(e)}`);

// Whose house is whose.
assert.equal(houseKey(OSCAR, false), OSCAR);
assert.equal(houseKey(DAD, true), PARENTS_HOUSE);
assert.deepEqual([...houses], [OSCAR, SEB, "parents"]);

// An app from before the town sends none, and nothing about the body turns the call away.
for (const body of [null, [], "x", {}, { state: null }, { town: null }, { town: "x" }, { town: {} }, { town: { post: null } }, { town: { post: "x" } }, { town: { post: [] } }]) {
  assert.deepEqual(parseTownPost(body, { me: OSCAR, houses }), { events: [], refused: 0 });
}

// Each kind, with what it needs.
assert.deepEqual(kept({ id: id(1), kind: "gift", to: SEB, data: { item: "lamp-01", note: "for your room" }, day }), {
  id: id(1),
  kind: "gift",
  to: SEB,
  data: { item: "lamp-01", note: "for your room" },
  day,
});
assert.deepEqual(kept({ id: id(2), kind: "gift", to: SEB, data: { item: "lamp-01" }, day }).data, { item: "lamp-01" });
assert.deepEqual(kept({ id: id(3), kind: "note", to: PARENTS_HOUSE, data: { text: "  love you  " }, day }), {
  id: id(3),
  kind: "note",
  to: "parents",
  data: { text: "love you" },
  day,
});
assert.deepEqual(kept({ id: id(4), kind: "water", to: SEB, data: { plot: "front-left" }, day }).data, { plot: "front-left" });
assert.deepEqual(kept({ id: id(5), kind: "surprise", to: SEB, data: { what: "balloons" }, day }).data, { what: "balloons" });
assert.deepEqual(kept({ id: id(6), kind: "treat", data: { pet: "charlie" }, day }), { id: id(6), kind: "treat", to: null, data: { pet: "charlie" }, day });
assert.deepEqual(kept({ id: id(7), kind: "treat", data: { pet: "pippy" }, day }).data, { pet: "pippy" });
assert.deepEqual(kept({ id: id(8), kind: "chip", data: { project: "fountain", coins: 250 }, day }), {
  id: id(8),
  kind: "chip",
  to: null,
  data: { project: "fountain", coins: 250 },
  day,
});
// The ends of what's allowed.
kept({ id: id(9), kind: "gift", to: SEB, data: { item: "x".repeat(80), note: "n".repeat(120) }, day });
kept({ id: id(9), kind: "note", to: SEB, data: { text: ` ${"t".repeat(120)} ` }, day });
kept({ id: id(9), kind: "water", to: SEB, data: { plot: "p".repeat(40) }, day });
kept({ id: id(9), kind: "surprise", to: SEB, data: { what: "w".repeat(40) }, day });
kept({ id: id(9), kind: "chip", data: { project: "p".repeat(40), coins: 1 }, day });
kept({ id: id(9), kind: "chip", data: { project: "fountain", coins: 100_000 }, day });
kept({ id: id(9), kind: "treat", data: { pet: "pippy" }, day: "2028-02-29" });

// An id and a house in capitals, as a phone may send them, are the same ones.
const loud = kept({ id: id(10).replace("4000", "4ABC"), kind: "water", to: SEB.toUpperCase(), data: { plot: "a" }, day });
assert.equal(loud.id, id(10).replace("4000", "4abc"));
assert.equal(loud.to, SEB);

// Only the fields a kind has are kept, and nothing outside `data`.
assert.deepEqual(kept({ id: id(11), kind: "gift", to: SEB, from: SEB, at: "x", extra: 1, data: { item: "rug", note: "hi", coins: 5, text: "x" }, day }), {
  id: id(11),
  kind: "gift",
  to: SEB,
  data: { item: "rug", note: "hi" },
  day,
});
assert.deepEqual(kept({ id: id(12), kind: "note", to: SEB, data: { text: "hi", item: "rug" }, day }).data, { text: "hi" });
assert.deepEqual(kept({ id: id(13), kind: "water", to: SEB, data: { plot: "a", text: "secret" }, day }).data, { plot: "a" });
assert.deepEqual(kept({ id: id(14), kind: "surprise", to: SEB, data: { what: "a", plot: "b" }, day }).data, { what: "a" });
assert.deepEqual(kept({ id: id(15), kind: "treat", data: { pet: "pippy", home: SEB }, day }).data, { pet: "pippy" });
assert.deepEqual(kept({ id: id(16), kind: "chip", data: { project: "a", coins: 2, bonus: 1_000_000 }, day }).data, { project: "a", coins: 2 });
// A note on a gift that's left out, null or only spaces is no note.
assert.deepEqual(kept({ id: id(17), kind: "gift", to: SEB, data: { item: "rug", note: null }, day }).data, { item: "rug" });
assert.deepEqual(kept({ id: id(17), kind: "gift", to: SEB, data: { item: "rug", note: "   " }, day }).data, { item: "rug" });
// A treat and a chip are the town's own: a `to` sent with one is left out.
assert.equal(kept({ id: id(18), kind: "treat", to: SEB, data: { pet: "pippy" }, day }).to, null);
assert.equal(kept({ id: id(18), kind: "chip", to: null, data: { project: "a", coins: 2 }, day }).to, null);

// What's refused: the event itself…
const gift = { id: id(20), kind: "gift", to: SEB, data: { item: "rug" }, day };
kept(gift);
refused(null);
refused("gift");
refused([gift]);
refused({ ...gift, id: undefined });
refused({ ...gift, id: "20" });
refused({ ...gift, id: 20 });
refused({ ...gift, kind: undefined });
refused({ ...gift, kind: "hug" });
refused({ ...gift, kind: "toString" });
refused({ ...gift, day: undefined });
refused({ ...gift, day: "29/11/2026" });
refused({ ...gift, day: "2026-11-29T10:00:00Z" });
refused({ ...gift, day: "2026-02-30" });
refused({ ...gift, day: "2026-13-01" });
refused({ ...gift, day: "0000-01-01" });
refused({ ...gift, day: 20261129 });
refused({ ...gift, data: undefined });
refused({ ...gift, data: "rug" });
refused({ ...gift, data: ["rug"] });
// …whose house it's for…
for (const kind of ["gift", "note", "water", "surprise"]) {
  const e = { id: id(21), kind, data: { item: "rug", text: "hi", plot: "a", what: "b" }, day };
  kept({ ...e, to: SEB });
  kept({ ...e, to: PARENTS_HOUSE });
  refused(e);
  refused({ ...e, to: null });
  refused({ ...e, to: "" });
  refused({ ...e, to: 7 });
  refused({ ...e, to: DAD });
  refused({ ...e, to: "town" });
  refused({ ...e, to: id(99) });
  // Never your own: a kid's, or Mom & Dad's for a parent as themselves.
  refused({ ...e, to: OSCAR });
  refused({ ...e, to: OSCAR.toUpperCase() });
  refused({ ...e, to: PARENTS_HOUSE }, houseKey(DAD, true));
  kept({ ...e, to: OSCAR }, houseKey(DAD, true));
  // (A parent's phone used as a kid is the kid.)
  refused({ ...e, to: SEB }, houseKey(SEB, false));
}
// …and what each kind needs.
refused({ ...gift, data: {} });
refused({ ...gift, data: { item: "" } });
refused({ ...gift, data: { item: 5 } });
refused({ ...gift, data: { item: "x".repeat(81) } });
refused({ ...gift, data: { item: "rug", note: "n".repeat(121) } });
refused({ ...gift, data: { item: "rug", note: 5 } });
refused({ ...gift, data: { item: "rug", note: { text: "hi" } } });
refused({ ...gift, data: { note: "hi" } });
const note = { id: id(22), kind: "note", to: SEB, day };
refused({ ...note, data: {} });
refused({ ...note, data: { text: "" } });
refused({ ...note, data: { text: "   " } });
refused({ ...note, data: { text: 5 } });
refused({ ...note, data: { text: "t".repeat(121) } });
refused({ ...note, data: { note: "hi" } });
const water = { id: id(23), kind: "water", to: SEB, day };
refused({ ...water, data: {} });
refused({ ...water, data: { plot: "" } });
refused({ ...water, data: { plot: 3 } });
refused({ ...water, data: { plot: "p".repeat(41) } });
const surprise = { id: id(24), kind: "surprise", to: SEB, day };
refused({ ...surprise, data: {} });
refused({ ...surprise, data: { what: "" } });
refused({ ...surprise, data: { what: true } });
refused({ ...surprise, data: { what: "w".repeat(41) } });
const treat = { id: id(25), kind: "treat", day };
refused({ ...treat, data: {} });
refused({ ...treat, data: { pet: "rex" } });
refused({ ...treat, data: { pet: "Charlie" } });
refused({ ...treat, data: { pet: ["charlie"] } });
const chip = { id: id(26), kind: "chip", day };
refused({ ...chip, data: {} });
refused({ ...chip, data: { project: "fountain" } });
refused({ ...chip, data: { coins: 5 } });
refused({ ...chip, data: { project: "", coins: 5 } });
refused({ ...chip, data: { project: "p".repeat(41), coins: 5 } });
refused({ ...chip, data: { project: "fountain", coins: 0 } });
refused({ ...chip, data: { project: "fountain", coins: -5 } });
refused({ ...chip, data: { project: "fountain", coins: 2.5 } });
refused({ ...chip, data: { project: "fountain", coins: "5" } });
refused({ ...chip, data: { project: "fountain", coins: 100_001 } });
// What Postgres won't keep would fail the whole insert, for good.
refused({ ...note, data: { text: "a\u0000b" } });
refused({ ...note, data: { text: "a\ud83db" } });
refused({ ...gift, data: { item: "rug", note: "a\u0000b" } });
refused({ ...water, data: { plot: "a\u0000" } });
kept({ ...note, data: { text: "well done 🎉" } });

// One bad event doesn't hold up the rest; the same id twice is one, the first; `from` is nobody's to send.
const mixed = parseTownPost(
  {
    town: {
      post: [
        { id: id(30), kind: "water", to: SEB, data: { plot: "a" }, day },
        { id: id(31), kind: "hug", to: SEB, data: {}, day },
        { id: id(30), kind: "water", to: SEB, data: { plot: "b" }, day },
        { id: id(32), kind: "chip", from: SEB, data: { project: "fountain", coins: 5 }, day },
        { id: id(33), kind: "note", to: OSCAR, data: { text: "to me" }, day },
      ],
    },
  },
  { me: OSCAR, houses },
);
assert.deepEqual(mixed, {
  events: [
    { id: id(30), kind: "water", to: SEB, data: { plot: "a" }, day },
    { id: id(32), kind: "chip", to: null, data: { project: "fountain", coins: 5 }, day },
  ],
  refused: 2,
});

// 100 a call: the rest are refused, to be sent the next time.
const many = Array.from({ length: MAX_TOWN_POST + 20 }, (_, i) => ({ id: id(1000 + i), kind: "treat", data: { pet: "pippy" }, day }));
const capped = parseTownPost({ town: { post: many } }, { me: OSCAR, houses });
assert.equal(capped.events.length, 100);
assert.equal(capped.refused, 20);
assert.deepEqual(
  capped.events.map((e) => e.id),
  many.slice(0, 100).map((e) => e.id),
);
// (One of the first hundred that's bad doesn't make room for the 101st.)
const manyBad = [{ id: "x" }, ...many];
assert.deepEqual(
  ((p) => [p.events.length, p.refused])(parseTownPost({ town: { post: manyBad } }, { me: OSCAR, houses })),
  [99, 22],
);
assert.equal(parseTownPost({ town: { post: many.slice(0, 100) } }, { me: OSCAR, houses }).refused, 0);

// Someone only looking (the parents' own view) keeps nothing, and is told so.
assert.deepEqual(parseTownPost({ town: { post: [gift, treat, null] } }, { me: null, houses }), { events: [], refused: 3 });
assert.deepEqual(parseTownPost({}, { me: null, houses }), { events: [], refused: 0 });

// MARK: What goes back

const at = (minute: number) => new Date(Date.UTC(2026, 10, 29, 8, 0) + minute * 60_000).toISOString();
const ev = (n: number, from: string, to: string | null, kind: TownEvent["kind"], data: Record<string, unknown>, minute: number): TownEvent => ({
  id: id(n),
  from,
  to,
  kind,
  data,
  day,
  at: at(minute),
});
const oscar = { userId: OSCAR, house: OSCAR };
const seb = { userId: SEB, house: SEB };
const dad = { userId: DAD, house: PARENTS_HOUSE };
const mom = { userId: MOM, house: PARENTS_HOUSE };

// What a note says, and the note on a gift, is for its two ends and nobody else.
const log = [
  ev(1, OSCAR, SEB, "note", { text: "sorry about the lego" }, 1),
  ev(2, OSCAR, PARENTS_HOUSE, "gift", { item: "vase", note: "happy birthday" }, 2),
  ev(3, DAD, OSCAR, "note", { text: "proud of you" }, 3),
  ev(4, SEB, OSCAR, "gift", { item: "rug" }, 4),
  ev(5, SEB, OSCAR, "water", { plot: "front" }, 5),
  ev(6, SEB, null, "chip", { project: "fountain", coins: 40 }, 6),
];
const dataFor = (me: typeof oscar | null) => townEvents(me, log).map((e) => e.data);
const rest = [{ item: "rug" }, { plot: "front" }, { project: "fountain", coins: 40 }];
// Oscar sent the first two and the third is to his house.
assert.deepEqual(dataFor(oscar), [{ text: "sorry about the lego" }, { item: "vase", note: "happy birthday" }, { text: "proud of you" }, ...rest]);
// Sebastian is the far end of the first only.
assert.deepEqual(dataFor(seb), [{ text: "sorry about the lego" }, { item: "vase" }, {}, ...rest]);
// Dad: the gift is to the house he shares, and the note to Oscar is his own.
assert.deepEqual(dataFor(dad), [{}, { item: "vase", note: "happy birthday" }, { text: "proud of you" }, ...rest]);
// Mom shares the house, but what Dad wrote to Oscar isn't hers.
assert.deepEqual(dataFor(mom), [{}, { item: "vase", note: "happy birthday" }, {}, ...rest]);
// The parents' own view is neither end of anything.
assert.deepEqual(dataFor(null), [{}, { item: "vase" }, {}, ...rest]);
// Everything else about an event is everyone's, and what's kept isn't touched.
assert.deepEqual(townEvents(null, log)[0], { id: id(1), from: OSCAR, to: SEB, kind: "note", data: {}, day, at: at(1) });
assert.deepEqual(log[0].data, { text: "sorry about the lego" });

// Oldest first, however they were read; at the same moment, by id.
const shuffled = [log[3], log[0], log[5], log[2], log[1], log[4]];
assert.deepEqual(
  townEvents(oscar, shuffled).map((e) => e.id),
  [1, 2, 3, 4, 5, 6].map(id),
);
assert.deepEqual(
  townEvents(oscar, [ev(9, SEB, null, "treat", { pet: "pippy" }, 1), ev(8, SEB, null, "treat", { pet: "pippy" }, 1)]).map((e) => e.id),
  [id(8), id(9)],
);

// 500 at most, and it's the oldest that go.
const lots = Array.from({ length: MAX_TOWN_EVENTS + 30 }, (_, i) => ev(5000 + i, SEB, null, "chip", { project: "fountain", coins: 1 }, i)).reverse();
const shown = townEvents(oscar, lots);
assert.equal(shown.length, 500);
assert.equal(shown[0].id, id(5030));
assert.equal(shown[499].id, id(5529));
assert.equal(townEvents(oscar, lots.slice(0, 500)).length, 500);

// What each project has come to.
assert.deepEqual(
  townProjects([
    { project: "fountain", coins: 40 },
    { project: "treehouse", coins: 5 },
    { project: "fountain", coins: 60 },
    { project: "fountain" },
    { coins: 9 },
  ]),
  { fountain: 100, treehouse: 5 },
);
assert.deepEqual(townProjects([]), {});
// (A project named for something every object has is still a project.)
assert.deepEqual(Object.entries(townProjects([{ project: "__proto__", coins: 3 }, { project: "constructor", coins: 4 }])), [
  ["__proto__", 3],
  ["constructor", 4],
]);

// Each pet is at the house of whoever last gave it a treat; a parent gives one from Mom & Dad's.
const parentIds = new Set([DAD, MOM]);
const treats = [
  ev(42, MOM, null, "treat", { pet: "charlie" }, 30),
  ev(40, OSCAR, null, "treat", { pet: "charlie" }, 10),
  ev(41, SEB, null, "treat", { pet: "pippy" }, 20),
  ev(43, OSCAR, null, "treat", { pet: "pippy" }, 15),
];
assert.deepEqual(townPets(treats, parentIds), {
  charlie: { home: "parents", from: MOM, at: at(30) },
  pippy: { home: SEB, from: SEB, at: at(20) },
});
assert.deepEqual(townPets(treats.slice(1), parentIds), {
  charlie: { home: OSCAR, from: OSCAR, at: at(10) },
  pippy: { home: SEB, from: SEB, at: at(20) },
});
// A pet nobody has given a treat isn't anywhere yet.
assert.deepEqual(townPets([treats[2]], parentIds), { pippy: { home: SEB, from: SEB, at: at(20) } });
assert.deepEqual(townPets([], parentIds), {});

// The parents: the owner first, each with their own house and their look from Math.
const members = [
  { kid: MOM, name: "Jenny Mason", role: "parent" as const },
  { kid: DAD, name: "Andrew Mason", role: "owner" as const },
];
const parentHouses = new Map([[DAD, { rev: 7, json: { coins: 55, rooms: ["study"] } }]]);
const maths = new Map([
  [DAD, { rev: 3, json: { look: { head: "male-b" }, stars: 2 } }],
  [MOM, { rev: 1, json: { look: "not a look" } }],
]);
const parents = townParents(members, parentHouses, maths);
assert.deepEqual(parents, [
  { kid: DAD, name: "Andrew", role: "owner", look: { head: "male-b" }, state: { coins: 55, rooms: ["study"] } },
  { kid: MOM, name: "Jenny", role: "parent", look: null, state: null },
]);
assert.deepEqual(townParents(members, new Map([[MOM, { rev: 1, json: {} }]]), new Map())[1], { kid: MOM, name: "Jenny", role: "parent", look: null, state: {} });
assert.deepEqual(townParents([], parentHouses, maths), []);

// The whole of it, as Sebastian is shown it.
assert.deepEqual(town(seb, { events: log, chips: [log[5].data, { project: "fountain", coins: 60 }], treats }, parents, 2), {
  events: [
    { id: id(1), from: OSCAR, to: SEB, kind: "note", data: { text: "sorry about the lego" }, day, at: at(1) },
    { id: id(2), from: OSCAR, to: "parents", kind: "gift", data: { item: "vase" }, day, at: at(2) },
    { id: id(3), from: DAD, to: OSCAR, kind: "note", data: {}, day, at: at(3) },
    { id: id(4), from: SEB, to: OSCAR, kind: "gift", data: { item: "rug" }, day, at: at(4) },
    { id: id(5), from: SEB, to: OSCAR, kind: "water", data: { plot: "front" }, day, at: at(5) },
    { id: id(6), from: SEB, to: null, kind: "chip", data: { project: "fountain", coins: 40 }, day, at: at(6) },
  ],
  projects: { fountain: 100 },
  pets: { charlie: { home: "parents", from: MOM, at: at(30) }, pippy: { home: SEB, from: SEB, at: at(20) } },
  parents,
  refused: 2,
});
assert.deepEqual(town(null, { events: [], chips: [], treats: [] }, [], 0), { events: [], projects: {}, pets: {}, parents: [], refused: 0 });

console.log("tuttles town: ok");
