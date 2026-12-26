import { lookup } from "node:dns/promises";
import { BlockList, isIP } from "node:net";
import { linkEmbedTarget, linkLabel, parseLinkUrl } from "@/lib/journal/link-url";
import type { JournalLinkPreview } from "@/lib/types";

const TIMEOUT_MS = 6000;
const MAX_REDIRECTS = 5;
const MAX_HTML_BYTES = 1024 * 1024;
const MAX_TITLE = 300;
const MAX_DESCRIPTION = 1000;

export type FetchedLink = { title: string; preview: JournalLinkPreview };

/**
 * Read a link's title, description and image from the page itself. Never
 * throws: a page that is down, slow or blocks us still gets posted, titled with
 * its address.
 */
export async function fetchLinkPreview(url: string): Promise<FetchedLink> {
  const fallback: FetchedLink = {
    title: linkLabel(url),
    preview: { description: null, image_url: null, site_name: null },
  };
  try {
    const target = linkEmbedTarget(url);
    const signal = AbortSignal.timeout(TIMEOUT_MS);
    if (target.kind === "x") return (await fetchXPost(url, signal)) ?? fallback;
    if (target.kind === "youtube") {
      return (await fetchYouTube(target.id, signal)) ?? fallback;
    }
    const page = await fetchHtml(url, signal);
    return page ? readPreview(page.html, page.url) : fallback;
  } catch (err) {
    console.error(
      "[journal/link] preview failed:",
      err instanceof Error ? err.message : String(err)
    );
    return fallback;
  }
}

async function fetchXPost(
  url: string,
  signal: AbortSignal
): Promise<FetchedLink | null> {
  const res = await fetch(
    `https://publish.x.com/oembed?omit_script=1&url=${encodeURIComponent(url)}`,
    { signal }
  );
  if (!res.ok) return null;
  const data = (await res.json()) as { author_name?: string; html?: string };
  const text = data.html?.match(/<p[^>]*>([\s\S]*?)<\/p>/)?.[1] ?? "";
  return {
    title: clip(data.author_name, MAX_TITLE) ?? "Post on X",
    preview: {
      description: clip(
        decodeEntities(
          text.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "")
        ),
        MAX_DESCRIPTION
      ),
      image_url: null,
      site_name: "X",
    },
  };
}

async function fetchYouTube(
  id: string,
  signal: AbortSignal
): Promise<FetchedLink | null> {
  const watch = encodeURIComponent(`https://www.youtube.com/watch?v=${id}`);
  const res = await fetch(
    `https://www.youtube.com/oembed?format=json&url=${watch}`,
    { signal }
  );
  if (!res.ok) return null;
  const data = (await res.json()) as { title?: string; author_name?: string };
  return {
    title: clip(data.title, MAX_TITLE) ?? "YouTube",
    preview: {
      description: clip(data.author_name, MAX_DESCRIPTION),
      image_url: null,
      site_name: "YouTube",
    },
  };
}

// The server fetches whatever URL it is given, so it must not be talked into
// reading something on its own network.
const PRIVATE = new BlockList();
for (const [net, bits] of [
  ["0.0.0.0", 8],
  ["10.0.0.0", 8],
  ["100.64.0.0", 10],
  ["127.0.0.0", 8],
  ["169.254.0.0", 16],
  ["172.16.0.0", 12],
  ["192.0.0.0", 24],
  ["192.168.0.0", 16],
  ["198.18.0.0", 15],
  ["224.0.0.0", 3],
] as const) {
  PRIVATE.addSubnet(net, bits, "ipv4");
}

/** Public addresses only. For IPv6 that is 2000::/3, minus the ranges that
 * wrap an IPv4 address (6to4, Teredo). */
const PUBLIC_V6 = new BlockList();
PUBLIC_V6.addSubnet("2000::", 3, "ipv6");
const WRAPPED_V6 = new BlockList();
WRAPPED_V6.addSubnet("2002::", 16, "ipv6");
WRAPPED_V6.addSubnet("2001::", 32, "ipv6");

export function isPublicAddress(address: string): boolean {
  const family = isIP(address);
  if (family === 4) return !PRIVATE.check(address, "ipv4");
  if (family === 6) {
    return PUBLIC_V6.check(address, "ipv6") && !WRAPPED_V6.check(address, "ipv6");
  }
  return false;
}

async function assertPublicHost(url: URL): Promise<void> {
  const host = url.hostname.replace(/^\[|\]$/g, "");
  const addresses = isIP(host)
    ? [host]
    : (await lookup(host, { all: true })).map((a) => a.address);
  if (addresses.length === 0 || !addresses.every(isPublicAddress)) {
    throw new Error(`${host} is not a public address`);
  }
}

async function fetchHtml(
  href: string,
  signal: AbortSignal
): Promise<{ html: string; url: string } | null> {
  let current = href;
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    const url = new URL(current);
    await assertPublicHost(url);
    const res = await fetch(url, {
      signal,
      redirect: "manual",
      headers: {
        accept: "text/html,application/xhtml+xml",
        "user-agent": "Mozilla/5.0 (compatible; LinkPreview/1.0)",
      },
    });
    const location = res.headers.get("location");
    if (res.status >= 300 && res.status < 400 && location) {
      await res.body?.cancel();
      const next = parseLinkUrl(new URL(location, url).href);
      if (!next) return null;
      current = next;
      continue;
    }
    const type = res.headers.get("content-type") ?? "";
    if (!res.ok || !/html/i.test(type) || !res.body) {
      await res.body?.cancel();
      return null;
    }
    return { html: await readHtml(res.body, type), url: current };
  }
  return null;
}

async function readHtml(
  body: ReadableStream<Uint8Array>,
  contentType: string
): Promise<string> {
  const chunks: Uint8Array[] = [];
  let size = 0;
  const reader = body.getReader();
  while (size < MAX_HTML_BYTES) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    size += value.length;
  }
  await reader.cancel();
  const bytes = Buffer.concat(chunks);
  const charset =
    contentType.match(/charset=["']?([\w-]+)/i)?.[1] ??
    bytes.subarray(0, 2048).toString("latin1").match(/<meta[^>]+charset=["']?([\w-]+)/i)?.[1] ??
    "utf-8";
  try {
    return new TextDecoder(charset).decode(bytes);
  } catch {
    return new TextDecoder().decode(bytes);
  }
}

/** Pull the preview out of a page's <meta> tags. Exported for the checks. */
export function readPreview(html: string, pageUrl: string): FetchedLink {
  const meta = new Map<string, string>();
  for (const [tag] of html.matchAll(/<meta\b(?:[^>"']|"[^"]*"|'[^']*')*>/gi)) {
    const attrs = new Map<string, string>();
    for (const m of tag.matchAll(/([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/g)) {
      attrs.set(m[1].toLowerCase(), m[2] ?? m[3] ?? m[4] ?? "");
    }
    const name = (attrs.get("property") ?? attrs.get("name"))?.toLowerCase();
    const content = attrs.get("content");
    if (name && content && !meta.has(name)) meta.set(name, decodeEntities(content));
  }
  const pageTitle = html.match(/<title\b[^>]*>([\s\S]*?)<\/title>/i)?.[1];

  let image: string | null = null;
  const rawImage = meta.get("og:image") ?? meta.get("twitter:image");
  if (rawImage && URL.canParse(rawImage, pageUrl)) {
    const resolved = new URL(rawImage, pageUrl);
    // An http image is blocked on our https pages, so there's no point keeping it.
    if (resolved.protocol === "https:") image = resolved.href;
  }

  return {
    title:
      clip(meta.get("og:title"), MAX_TITLE) ??
      clip(meta.get("twitter:title"), MAX_TITLE) ??
      clip(pageTitle && decodeEntities(pageTitle), MAX_TITLE) ??
      linkLabel(pageUrl),
    preview: {
      description:
        clip(meta.get("og:description"), MAX_DESCRIPTION) ??
        clip(meta.get("twitter:description"), MAX_DESCRIPTION) ??
        clip(meta.get("description"), MAX_DESCRIPTION),
      image_url: image,
      site_name: clip(meta.get("og:site_name"), MAX_TITLE),
    },
  };
}

function clip(text: string | null | undefined, max: number): string | null {
  const tidy = text?.replace(/[^\S\n]+/g, " ").trim();
  if (!tidy) return null;
  return tidy.length > max ? `${tidy.slice(0, max - 1).trimEnd()}…` : tidy;
}

const NAMED_ENTITIES: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  mdash: "—",
  ndash: "–",
  hellip: "…",
  lsquo: "‘",
  rsquo: "’",
  ldquo: "“",
  rdquo: "”",
};

function decodeEntities(text: string): string {
  return text.replace(/&(?:#x([\da-f]+)|#(\d+)|(\w+));/gi, (whole, hex, dec, name) => {
    if (name) return NAMED_ENTITIES[name.toLowerCase()] ?? whole;
    const code = hex ? parseInt(hex, 16) : parseInt(dec, 10);
    return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
  });
}
