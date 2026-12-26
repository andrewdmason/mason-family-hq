/**
 * The connector's journal tools, end to end: a real MCP client against the
 * connector's route handler and the LOCAL Supabase (never production). Posts
 * throwaway entries and deletes them at the end. Reads one post from X.
 *
 *   npx tsx --tsconfig scripts/tsconfig.json scripts/verify-journal-connector-e2e.mts
 */

import assert from "node:assert/strict";
import { config } from "dotenv";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { NextRequest } from "next/server";

config({ path: ".env.local", quiet: true });
process.env.NEXT_PUBLIC_SUPABASE_ENV = "local";
process.env.AGENT_API_SECRET ||= "verify-journal-connector";

const { supabaseUrl } = await import("@/lib/supabase/config");
assert.ok(
  ["127.0.0.1", "localhost"].includes(new URL(supabaseUrl).hostname),
  "This check writes to the database, so it only runs against a local Supabase.",
);
const { createAdminClient } = await import("@/lib/supabase/admin");
const { GET, POST } = await import("@/app/api/agent/mcp/route");
const { POST: postEntry } = await import("@/app/api/agent/journal/entries/route");

const admin = createAdminClient();
const { data: member } = await admin
  .from("family_members")
  .select("email, user_id")
  .not("user_id", "is", null)
  .limit(1)
  .single();
assert.ok(member, "Needs a signed-in member in the local database.");

const client = new Client({ name: "verify-journal-connector", version: "1.0.0" });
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

const posted: string[] = [];
async function send(name: string, args: Record<string, unknown>) {
  const result = await client.callTool({ name, arguments: args });
  const [content] = result.content as { text: string }[];
  if (result.isError) return { error: content.text };
  const data = JSON.parse(content.text) as { id: string; url: string };
  posted.push(data.id);
  return data;
}
async function row(id: string) {
  const { data, error } = await admin.from("journal_entries").select("*").eq("id", id).single();
  assert.ok(!error, error?.message);
  return data;
}

try {
  // Posting is all it can do.
  const { tools } = await client.listTools();
  assert.deepEqual(
    tools.map((t) => t.name).filter((name) => /journal/.test(name)),
    ["post_to_journal", "post_link_to_journal"],
  );

  const text = await send("post_to_journal", {
    member_email: (member.email as string).toUpperCase(),
    title: "[verify] A post",
    body: "First paragraph.\n\n- one\n- two",
    summary: "Checks; Bullets",
  });
  assert.ok("id" in text, JSON.stringify(text));
  assert.ok(text.url.endsWith(`/journal/${text.id}`));
  const textRow = await row(text.id);
  assert.equal(textRow.user_id, member.user_id);
  assert.equal(textRow.visibility, "private");
  assert.equal(textRow.status, "closed");
  assert.equal(textRow.entry_type, "standard");
  assert.equal(textRow.summary, "Checks; Bullets");
  const { data: messages } = await admin
    .from("journal_messages")
    .select("role, content")
    .eq("entry_id", text.id);
  assert.deepEqual(messages, [{ role: "user", content: "First paragraph.\n\n- one\n- two" }]);

  const link = await send("post_link_to_journal", {
    member_email: member.email,
    url: "https://x.com/nicbstme/status/2135928039590805633",
    note: "[verify] worth rereading",
  });
  assert.ok("id" in link, JSON.stringify(link));
  const linkRow = await row(link.id);
  assert.equal(linkRow.visibility, "private");
  assert.equal(linkRow.entry_type, "link");
  assert.equal(linkRow.title, "Nicolas Bustamante");
  assert.equal(linkRow.link_note, "[verify] worth rereading");
  assert.match(linkRow.link_preview.description, /AGI nihilism/);

  // Refusals leave nothing behind.
  const before = posted.length;
  for (const [name, args] of [
    ["post_to_journal", { member_email: "nobody@example.com", title: "t", body: "b", summary: "s" }],
    ["post_to_journal", { member_email: member.email, title: "t", body: "  ", summary: "s" }],
    ["post_link_to_journal", { member_email: member.email, url: "javascript:alert(1)" }],
  ] as const) {
    assert.ok("error" in (await send(name, args)), `${name} should refuse`);
  }
  assert.equal(posted.length, before);

  const anonymous = await postEntry(
    new NextRequest("http://localhost/api/agent/journal/entries", { method: "POST", body: "{}" }),
  );
  assert.equal(anonymous.status, 401);

  console.log("journal connector: ok");
} finally {
  if (posted.length > 0) await admin.from("journal_entries").delete().in("id", posted);
  await client.close();
}
