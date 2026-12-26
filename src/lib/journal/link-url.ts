// Reading a link entry's URL. Client-safe: the fetching lives in link-preview.ts.

/** Normalize what someone pasted into an http(s) URL, or null if it isn't one. */
export function parseLinkUrl(raw: string): string | null {
  const trimmed = raw.trim();
  if (!trimmed || /\s/.test(trimmed)) return null;
  const candidate = /^[a-z][a-z\d+.-]*:/i.test(trimmed)
    ? trimmed
    : `https://${trimmed}`;
  let url: URL;
  try {
    url = new URL(candidate);
  } catch {
    return null;
  }
  if (url.protocol !== "https:" && url.protocol !== "http:") return null;
  if (url.username || url.password || !url.hostname.includes(".")) return null;
  return url.href;
}

/** The link's site, for a label: "nytimes.com". */
export function linkHost(url: string): string {
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return url;
  }
}

/** The link without its scheme or query, to stand in for a title. */
export function linkLabel(url: string): string {
  const path = URL.canParse(url) ? new URL(url).pathname.replace(/\/$/, "") : "";
  try {
    return linkHost(url) + decodeURI(path);
  } catch {
    return linkHost(url) + path;
  }
}

export type LinkEmbedTarget =
  | { kind: "x"; id: string }
  | { kind: "youtube"; id: string }
  | { kind: "card" };

/** Which embed a URL gets. Anything without a player of its own is a card. */
export function linkEmbedTarget(href: string): LinkEmbedTarget {
  let url: URL;
  try {
    url = new URL(href);
  } catch {
    return { kind: "card" };
  }
  const host = url.hostname.replace(/^(www|m|mobile)\./, "");

  if (host === "x.com" || host === "twitter.com") {
    const id = url.pathname.match(/^\/(?:[^/]+|i\/web)\/status(?:es)?\/(\d+)/)?.[1];
    if (id) return { kind: "x", id };
  }

  let video: string | null | undefined;
  if (host === "youtu.be") video = url.pathname.split("/")[1];
  if (host === "youtube.com" || host === "music.youtube.com") {
    video =
      url.pathname === "/watch"
        ? url.searchParams.get("v")
        : url.pathname.match(/^\/(?:shorts|live|embed)\/([^/]+)/)?.[1];
  }
  if (video && /^[\w-]{11}$/.test(video)) return { kind: "youtube", id: video };

  return { kind: "card" };
}
