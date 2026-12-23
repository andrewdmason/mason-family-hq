/**
 * The connector's add_todo tool, end to end: a real MCP client against the
 * connector's route handler and the LOCAL Supabase (never production).
 *
 * When this breaks, voice-note to-dos land twice every hour, come back after
 * being completed or deleted, or turn up in the wrong place in the Inbox.
 * Adds throwaway to-dos and deletes them at the end.
 *
 *   npx tsx --tsconfig scripts/tsconfig.json scripts/verify-todos-connector-e2e.mts
 */

import assert from "node:assert/strict";
import { createHash, randomUUID } from "node:crypto";
import { config } from "dotenv";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { NextRequest } from "next/server";

config({ path: ".env.local", quiet: true });
process.env.NEXT_PUBLIC_SUPABASE_ENV = "local";
process.env.AGENT_API_SECRET ||= "verify-todos-connector";

const { supabaseUrl } = await import("@/lib/supabase/config");
assert.ok(
  ["127.0.0.1", "localhost"].includes(new URL(supabaseUrl).hostname),
  "This check writes to the database, so it only runs against a local Supabase.",
);
const { createAdminClient } = await import("@/lib/supabase/admin");
const { taskIdFromKey } = await import("@/lib/agent/todos");
const { GET, POST } = await import("@/app/api/agent/mcp/route");

const admin = createAdminClient();
const { data: members, error: membersError } = await admin
  .from("family_members")
  .select("email")
  .in("role", ["owner", "parent"])
  .order("email");
assert.ok(!membersError, membersError?.message);
assert.ok(members && members.length >= 2, "Needs two parents in the local database.");
const [me, other] = members.map((m) => m.email as string);

const run = randomUUID();
const tag = `[verify ${run}]`;
const key = (n: number) => `plaud:${run}:${n}`;

const client = new Client({ name: "verify-todos-connector", version: "1.0.0" });
await client.connect(
  new StreamableHTTPClientTransport(new URL("http://localhost/api/agent/mcp"), {
    requestInit: {
      headers: { authorization: `Bearer ${process.env.AGENT_API_SECRET}` },
    },
    fetch: async (url, init) =>
      init?.method === "POST"
        ? POST(new NextRequest(url, init as ConstructorParameters<typeof NextRequest>[1]))
        : GET(),
  }),
);

type Added = { id: string; title: string; already_existed: boolean };

async function send(args: Record<string, unknown>) {
  const result = await client.callTool({ name: "add_todo", arguments: args });
  const [content] = result.content as { text: string }[];
  return { isError: result.isError === true, text: content.text };
}
async function add(args: Record<string, unknown>): Promise<Added> {
  const { isError, text } = await send(args);
  assert.equal(isError, false, text);
  return JSON.parse(text);
}
async function row(id: string) {
  const { data, error } = await admin.from("todo_tasks").select("*").eq("id", id).single();
  assert.ok(!error, error?.message);
  return data;
}
async function countTagged(suffix: string) {
  const { count } = await admin
    .from("todo_tasks")
    .select("id", { count: "exact", head: true })
    .eq("title", `${tag} ${suffix}`);
  return count;
}

try {
  // Adding is the only to-do tool.
  const { tools } = await client.listTools();
  assert.deepEqual(
    tools.map((t) => t.name).filter((name) => /todo|task/.test(name)),
    ["add_todo"],
  );

  // Lands at the top of the member's own Inbox, notes as the app stores them.
  const first = await add({
    title: `  ${tag} first  `,
    member_email: me.toUpperCase(),
    notes: "Size 6 & up\n\nBefore <Saturday>",
  });
  assert.deepEqual(Object.keys(first).sort(), ["already_existed", "id", "title"]);
  assert.equal(first.title, `${tag} first`);
  assert.equal(first.already_existed, false);
  const firstRow = await row(first.id);
  assert.equal(firstRow.bucket, "inbox");
  assert.equal(firstRow.assignee_email, me);
  assert.equal(firstRow.creator_email, me);
  assert.ok(firstRow.assignee_seen_at, "your own to-do isn't unseen");
  assert.equal(
    firstRow.notes_html,
    "<p>Size 6 &amp; up</p><p>Before &lt;Saturday&gt;</p>",
  );

  const second = await add({ title: `${tag} second`, member_email: me });
  const { data: top } = await admin
    .from("todo_tasks")
    .select("id")
    .eq("assignee_email", me)
    .eq("bucket", "inbox")
    .is("completed_at", null)
    .is("deleted_at", null)
    .order("sort_order")
    .limit(2);
  assert.deepEqual(top?.map((t) => t.id), [second.id, first.id]);

  // No key: the same title twice is two to-dos.
  const twin = await add({ title: `${tag} second`, member_email: me });
  assert.notEqual(twin.id, second.id);

  // A key is md5(key)::uuid, matching the to-dos inserted by hand before this.
  assert.equal(taskIdFromKey("hello"), "5d41402a-bc4b-2a76-b971-9d911017c592");
  const byHand = createHash("md5").update(key(0)).digest("hex");
  await admin
    .from("todo_tasks")
    .insert({ id: byHand, title: `${tag} by hand`, assignee_email: me, creator_email: me })
    .throwOnError();
  const resent = await add({ title: `${tag} by hand`, member_email: me, key: key(0) });
  assert.equal(resent.already_existed, true);
  assert.equal(resent.id.replaceAll("-", ""), byHand);

  // Sent twice: added once, and the first version stands.
  const keyed = { title: `${tag} keyed`, member_email: me, key: key(1) };
  const added = await add(keyed);
  assert.equal(added.already_existed, false);
  const again = await add({ ...keyed, title: `${tag} reworded`, notes: "New" });
  assert.deepEqual(again, { ...added, already_existed: true });
  assert.equal((await row(added.id)).notes_html, null);
  assert.equal(await countTagged("reworded"), 0);

  // Completed or deleted ones stay that way.
  for (const column of ["completed_at", "deleted_at"]) {
    await admin
      .from("todo_tasks")
      .update({ [column]: new Date().toISOString() })
      .eq("id", added.id)
      .throwOnError();
    assert.equal((await add(keyed)).already_existed, true);
    assert.ok((await row(added.id))[column]);
  }

  // Handed to someone else since: still the same to-do.
  await admin.from("todo_tasks").update({ assignee_email: other }).eq("id", added.id).throwOnError();
  assert.equal((await add(keyed)).already_existed, true);

  // All at once: one is added, the rest are told it exists.
  const race = await Promise.all(
    Array.from({ length: 5 }, () =>
      add({ title: `${tag} race`, member_email: me, key: key(2) }),
    ),
  );
  assert.equal(new Set(race.map((r) => r.id)).size, 1);
  assert.equal(race.filter((r) => !r.already_existed).length, 1);
  assert.equal(await countTagged("race"), 1);

  // Someone else's key is an error, not a to-do lost in silence.
  const clash = await send({ title: `${tag} race`, member_email: other, key: key(2) });
  assert.equal(clash.isError, true);
  assert.match(clash.text, /different key/);

  // Bad input adds nothing.
  for (const bad of [
    { title: "   ", member_email: me },
    { title: `${tag} bad`, member_email: "nobody@example.com" },
    { title: `${tag} bad`, member_email: me, key: " " },
    { title: `${tag} bad` },
  ]) {
    assert.equal((await send(bad)).isError, true, JSON.stringify(bad));
  }
  assert.equal(await countTagged("bad"), 0);

  // The connector's secret is still required.
  const anonymous = await POST(
    new NextRequest("http://localhost/api/agent/mcp", { method: "POST", body: "{}" }),
  );
  assert.equal(anonymous.status, 401);
} finally {
  await admin.from("todo_tasks").delete().like("title", `${tag}%`);
  await client.close();
}

console.log("verify-todos-connector: ok");
