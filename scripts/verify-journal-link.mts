/**
 * Reading links for the journal: which embed a URL gets, what a page's meta tags
 * become, and which addresses the server refuses to fetch. No network, no
 * database.
 *
 *   npx tsx --tsconfig scripts/tsconfig.json scripts/verify-journal-link.mts
 */

import assert from "node:assert/strict";
import { linkEmbedTarget, parseLinkUrl } from "@/lib/journal/link-url";
import { isPublicAddress, readPreview } from "@/lib/journal/link-preview";

assert.equal(parseLinkUrl("  x.com/a/status/1 "), "https://x.com/a/status/1");
assert.equal(parseLinkUrl("http://example.com"), "http://example.com/");
for (const bad of [
  "", "hello", "two words.com", "javascript:alert(1)", "data:text/html,hi",
  "file:///etc/passwd", "https://user:pw@example.com", "localhost:3000",
]) {
  assert.equal(parseLinkUrl(bad), null, bad);
}

const target = (url: string) => {
  const t = linkEmbedTarget(url);
  return t.kind === "card" ? "card" : `${t.kind}:${t.id}`;
};
assert.equal(target("https://x.com/nicbstme/status/2135928039590805633"), "x:2135928039590805633");
assert.equal(target("https://mobile.twitter.com/a/status/12?s=20"), "x:12");
assert.equal(target("https://x.com/i/web/status/12"), "x:12");
assert.equal(target("https://x.com/nicbstme"), "card");
assert.equal(target("https://notx.com/a/status/12"), "card");
assert.equal(target("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3"), "youtube:dQw4w9WgXcQ");
assert.equal(target("https://youtu.be/dQw4w9WgXcQ?si=x"), "youtube:dQw4w9WgXcQ");
assert.equal(target("https://youtube.com/shorts/dQw4w9WgXcQ"), "youtube:dQw4w9WgXcQ");
assert.equal(target("https://youtube.com/@someone"), "card");

for (const ip of ["8.8.8.8", "2606:4700::1111"]) assert.ok(isPublicAddress(ip), ip);
for (const ip of [
  "127.0.0.1", "10.1.2.3", "172.20.0.1", "192.168.1.1", "169.254.169.254",
  "100.64.0.1", "0.0.0.0", "255.255.255.255", "::1", "fd00::1", "fe80::1",
  "::ffff:127.0.0.1", "2002:7f00:1::", "nonsense",
]) {
  assert.ok(!isPublicAddress(ip), ip);
}

assert.deepEqual(
  readPreview(
    `<title>Plain</title>
     <meta property="og:title" content="It&#39;s &amp; &#x201C;ours&#x201D; > theirs">
     <meta content='A "quoted" line' name='description'>
     <meta property=og:site_name content=Example>
     <meta property="og:image" content="/a.jpg?x=1&amp;y=2">`,
    "https://example.com/post/1",
  ),
  {
    title: "It's & “ours” > theirs",
    preview: {
      description: 'A "quoted" line',
      image_url: "https://example.com/a.jpg?x=1&y=2",
      site_name: "Example",
    },
  },
);
assert.deepEqual(readPreview(`<meta property="og:image" content="http://a.com/b.jpg">`, "https://www.example.com/a/b?c=1"), {
  title: "example.com/a/b",
  preview: { description: null, image_url: null, site_name: null },
});

console.log("journal links: ok");
