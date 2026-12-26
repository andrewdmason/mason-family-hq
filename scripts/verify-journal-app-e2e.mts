/**
 * The native Journal app's API, end to end: a running dev server and the LOCAL
 * Supabase (never production), asked the way the app asks, with a bearer and no
 * cookies. Posts throwaway entries and deletes them at the end. `--questions`
 * also has the interviewer write some, which calls the model. `--fixtures` keeps
 * the answers for the app's own tests to read (ios/Journal/Tests/Fixtures).
 *
 *   npm run dev:agent            # prints its address
 *   npm run verify:journal-app -- http://localhost:<port> [--questions] [--fixtures]
 */

import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { createClient } from "@supabase/supabase-js";
import { config } from "dotenv";

config({ path: ".env.local", quiet: true });
process.env.NEXT_PUBLIC_SUPABASE_ENV = "local";

const { supabaseUrl, supabaseAnonKey } = await import("@/lib/supabase/config");
const site = process.argv[2] ?? "";
for (const url of [supabaseUrl, site]) {
  assert.ok(
    URL.canParse(url) && ["127.0.0.1", "localhost"].includes(new URL(url).hostname),
    "This check writes to the database, so it only runs against a local site and Supabase.",
  );
}
const { createAdminClient } = await import("@/lib/supabase/admin");
const admin = createAdminClient();

const { data: members } = await admin
  .from("family_members")
  .select("email, role")
  .not("user_id", "is", null);
async function signIn(role: string) {
  const email = members?.find((m) => m.role === role)?.email as string;
  assert.ok(email, `Needs a signed-in ${role} in the local database.`);
  const { data: link } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  const { data } = await createClient(supabaseUrl, supabaseAnonKey, {
    auth: { persistSession: false },
  }).auth.verifyOtp({ type: "magiclink", token_hash: link.properties!.hashed_token });
  assert.ok(data.session, `Couldn't sign in as the ${role}.`);
  return data.session.access_token;
}
const [me, other] = [await signIn("owner"), await signIn("parent")];

async function post(path: string, body: object, token: string | null = me) {
  return fetch(`${site}/journal/api/${path}`, {
    method: "POST",
    redirect: "manual",
    headers: {
      "content-type": "application/json",
      "x-timezone": "America/Los_Angeles",
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify(body),
  });
}
type Json = Record<string, any>; // eslint-disable-line @typescript-eslint/no-explicit-any
async function app(action: string, body: object = {}, token = me): Promise<Json> {
  const res = await post(`app/${action}`, body, token);
  const json = (await res.json()) as Json;
  assert.equal(res.status, 200, `${action}: ${JSON.stringify(json)}`);
  return json;
}
async function refused(action: string, body: object, token = me) {
  const res = await post(`app/${action}`, body, token);
  assert.equal(res.status, 400, `${action} should have been refused`);
  return ((await res.json()) as Json).error as string;
}

const keep = (name: string, answer: Json) => {
  if (!process.argv.includes("--fixtures")) return;
  // Whose it was and where its photos are stay out of the repository.
  const json = JSON.stringify(answer, null, 2)
    .replace(/"author": "[^"]*"/g, '"author": "Rosa"')
    .replace(/("commenters": \[\s*)"[^"]*"/g, '$1"Theo"')
    .replace(/"(url|videoUrl)": "http:\/\/(127\.0\.0\.1|localhost)[^"]*"/g, '"$1": "https://example.com/photo.jpg"');
  writeFileSync(`ios/Journal/Tests/Fixtures/${name}.json`, json + "\n");
};

const made: string[] = [];
const start = async (action: string, body: object = {}) => {
  const { id } = await app(action, body);
  made.push(id);
  return id as string;
};

try {
  // A bad token is turned away; none at all goes to the sign-in page.
  assert.equal((await post("app/feed", {}, "nonsense")).status, 401);
  assert.equal((await post("app/feed", {}, null)).status, 307);
  assert.equal((await post("app/nothing", {})).status, 404);

  // Text: start, write, finish, edit, share, comment, delete.
  const text = await start("start-text", { visibility: "private", date: "2020-02-03" });
  await app("title", { id: text, title: "[verify] Text" });
  await app("draft", { id: text, text: "half a sent" });
  let entry = await app("entry", { id: text });
  assert.equal(entry.draft, "half a sent");
  keep("draft", entry);
  assert.equal(entry.post.date, "2020-02-03");
  assert.equal(entry.post.isOpen, true);
  await app("append", { id: text, text: "One.\n\nTwo." });
  await app("draft", { id: text, text: "" });
  await app("finish", { id: text });
  entry = await app("entry", { id: text });
  assert.equal(entry.post.isOpen, false);
  assert.deepEqual(entry.blocks.map((b: Json) => b.content), ["One.", "Two."]);
  await app("edit-text", {
    id: text,
    title: "[verify] Edited",
    messages: [{ id: entry.messages[0].id, content: "Three." }],
  });
  assert.match(await refused("comment", { id: text, block: 0, text: "Hi" }), /shared/);
  await refused("entry", { id: text }, other);
  await refused("delete", { id: text }, other);
  await app("visibility", { id: text, visibility: "family" });
  const seen = (await app("feed", { feed: "family" }, other)).posts.find((p: Json) => p.id === text);
  assert.ok(seen.isUnread && !seen.isMine && seen.author, "The family sees it, unread");
  assert.ok(!(await app("feed", { feed: "journal" })).posts.some((p: Json) => p.id === text));
  await app("comment", { id: text, block: 0, text: "Lovely" }, other);
  await app("viewed", { id: text }, other);
  entry = await app("entry", { id: text }, other);
  assert.equal(entry.post.title, "[verify] Edited");
  assert.equal(entry.post.isUnread, false);
  assert.equal(entry.canManagePhotos, false);
  assert.ok(entry.comments[0].isMine && entry.comments[0].author);
  keep("shared", entry);
  assert.match(await refused("delete", { id: text }, other), /your own/);
  await app("comment-edit", { commentId: entry.comments[0].id, text: "Lovely!" }, other);
  await app("comment-delete", { commentId: entry.comments[0].id }, other);

  // The posts that are done as soon as they're saved.
  const quote = await start("post-quote", { quote: "[verify] Quote", attribution: "Me" });
  assert.equal((await app("entry", { id: quote })).post.attribution, "Me");
  assert.match(await refused("post-link", { url: "not a link" }), /link/);
  const link = await start("post-link", {
    url: "https://unreachable.invalid/verify",
    note: "A note",
    visibility: "private",
  });
  entry = await app("entry", { id: link });
  assert.equal(entry.post.link.host, "unreachable.invalid");
  assert.equal(entry.post.kind, "link");
  keep("link", entry);

  // A photo, uploaded the way the app does it.
  const photoId = crypto.randomUUID();
  const upload = await app("photo-upload", { id: quote, photoId, ext: "jpg" });
  const storage = createClient(supabaseUrl, supabaseAnonKey).storage.from("journal-photos");
  for (const side of ["original", "display"]) {
    const { error } = await storage.uploadToSignedUrl(
      upload[`${side}Path`],
      upload[`${side}Token`],
      new Blob(["not really a photo"], { type: "image/jpeg" }),
      { contentType: "image/jpeg" },
    );
    assert.ok(!error, error?.message);
  }
  const photo = await app("photo-attach", { id: quote, ...upload, isVideo: false });
  entry = await app("entry", { id: quote });
  assert.equal(entry.post.photos[0].id, photo.id);
  keep("photo", entry);
  assert.equal((await fetch(entry.post.photos[0].url)).status, 200);
  await app("photo-delete", { photoId: photo.id });

  // Questions work on a blank entry, which stays out of the feed.
  const templates = await app("templates");
  assert.ok(templates.kinds.length > 0);
  keep("templates", { kinds: templates.kinds.slice(0, 2) });
  const blank = await start("start-question");
  assert.equal((await app("start-question")).id, blank, "The blank entry is used again");
  assert.ok(!(await app("feed")).posts.some((p: Json) => p.id === blank));
  if (process.argv.includes("--questions")) {
    const res = await post("opening-candidates", { entryId: blank });
    const { candidates } = (await res.json()) as Json;
    assert.ok(candidates.length > 0);
    await app("pick", { id: blank, question: candidates[0].text });
    const reply = await post("chat", { entryId: blank, userMessage: "It was a quiet day." });
    assert.ok((await reply.text()).length > 0);
    entry = await app("entry", { id: blank });
    assert.deepEqual(entry.messages.map((m: Json) => m.role), ["assistant", "user", "assistant"]);
    assert.equal(entry.questionMode, true);
    await app("drop-question", { id: blank });
    await app("question-mode", { id: blank, on: false });
  }

  await app("delete", { id: text });
  await refused("entry", { id: text });
  console.log("✓ The Journal app's API works end to end.");
} finally {
  if (made.length > 0) await admin.from("journal_entries").delete().in("id", made);
}
