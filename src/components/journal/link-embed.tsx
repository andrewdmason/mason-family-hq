"use client";

import { useEffect, useRef, useState } from "react";
import { linkEmbedTarget, linkHost } from "@/lib/journal/link-url";
import type { JournalLinkPreview } from "@/lib/types";

type LinkEmbedProps = {
  url: string;
  title: string | null;
  preview: JournalLinkPreview | null;
};

/** A link entry's link: the real post or player where the site has one,
 * otherwise a card that opens the page. */
export function LinkEmbed(props: LinkEmbedProps) {
  const target = linkEmbedTarget(props.url);
  if (target.kind === "x") return <XEmbed id={target.id} {...props} />;
  if (target.kind === "youtube") {
    return (
      <iframe
        src={`https://www.youtube-nocookie.com/embed/${target.id}`}
        title={props.title ?? "YouTube video"}
        loading="lazy"
        allow="encrypted-media; fullscreen; picture-in-picture"
        referrerPolicy="strict-origin-when-cross-origin"
        className="aspect-video w-full rounded-lg border-0 bg-muted"
      />
    );
  }
  return <LinkCard {...props} />;
}

const X_ORIGIN = "https://platform.twitter.com";

/** X's own embed frame, which reports its height once the post has rendered.
 * Until then (or for good, if X is blocked) the saved text stands in. */
function XEmbed({ id, ...link }: LinkEmbedProps & { id: string }) {
  const frameRef = useRef<HTMLIFrameElement>(null);
  const [height, setHeight] = useState(0);

  // The frame is pointed at the post here, not in the markup: the server's HTML
  // could load it before anyone is listening for the height it reports.
  useEffect(() => {
    function onMessage(event: MessageEvent) {
      if (
        event.origin !== X_ORIGIN ||
        event.source !== frameRef.current?.contentWindow
      ) {
        return;
      }
      const message = event.data?.["twttr.embed"];
      if (message?.method !== "twttr.private.resize") return;
      const next = message.params?.[0]?.height;
      if (typeof next === "number" && next > 0) setHeight(next);
    }
    window.addEventListener("message", onMessage);
    if (frameRef.current) {
      frameRef.current.src = `${X_ORIGIN}/embed/Tweet.html?id=${id}&dnt=true`;
    }
    return () => window.removeEventListener("message", onMessage);
  }, [id]);

  return (
    <div>
      {height === 0 && <LinkCard {...link} />}
      <iframe
        ref={frameRef}
        title={link.title ? `Post by ${link.title}` : "Post on X"}
        loading="lazy"
        allow="fullscreen"
        // The frame is always as tall as the post, so its scrollbar is dead space.
        scrolling="no"
        // Laid out at full width from the start, since X sizes the post to it.
        style={{ height }}
        className="block w-full max-w-[550px] border-0"
      />
    </div>
  );
}

function LinkCard({ url, title, preview }: LinkEmbedProps) {
  const [imageFailed, setImageFailed] = useState(false);
  return (
    <a
      href={url}
      target="_blank"
      rel="noopener noreferrer"
      className="block overflow-hidden rounded-lg border border-border transition-colors hover:border-foreground/40"
    >
      {preview?.image_url && !imageFailed && (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={preview.image_url}
          alt=""
          loading="lazy"
          referrerPolicy="no-referrer"
          onError={() => setImageFailed(true)}
          className="aspect-[1.91/1] w-full bg-muted object-cover"
        />
      )}
      <span className="block px-5 py-4 font-serif">
        <span className="block text-xs text-muted-foreground">
          {preview?.site_name ?? linkHost(url)}
        </span>
        <span className="mt-1 block text-lg leading-snug text-foreground [overflow-wrap:anywhere]">
          {title ?? url}
        </span>
        {preview?.description && (
          <span className="mt-1.5 line-clamp-4 whitespace-pre-line text-sm leading-relaxed text-muted-foreground">
            {preview.description}
          </span>
        )}
      </span>
    </a>
  );
}
