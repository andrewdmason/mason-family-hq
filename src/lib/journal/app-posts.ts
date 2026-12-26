import { createClient } from "@/lib/supabase/server";
import { getIsOwner, requireUserId } from "@/lib/members/auth";
import { typeLabel } from "@/lib/journal/candidates";
import { getEntryBlocks } from "@/lib/journal/entry-blocks";
import { FEED_COLUMNS, loadFeedEntries, type FeedEntry } from "@/lib/journal/feed";
import { linkEmbedTarget, linkHost, linkLabel } from "@/lib/journal/link-url";
import { getRecurringDueNotifications } from "@/lib/journal/notifications";
import type { JournalEntry, JournalMessage } from "@/lib/types";

// What the native Journal app reads: the same feeds and entry pages the website
// draws, as JSON. The shapes are decoded in ios/Journal/Shared/Post.swift.

export type AppFeed = "journal" | "family";

/** Postgres's timestamps carry microseconds, which Swift's parser won't take. */
function iso(at: string | null | undefined): string | null {
  return at ? new Date(at).toISOString() : null;
}

function appPost(entry: FeedEntry, userId: string) {
  return {
    id: entry.id,
    date: entry.entry_date,
    kind: entry.entry_type,
    isOpen: entry.status === "open",
    visibility: entry.visibility,
    title: entry.title?.trim() || null,
    summary: entry.summary?.trim() || null,
    category: typeLabel(entry.question_type ?? null),
    quote: entry.pull_quote,
    attribution: entry.quote_attribution,
    link: entry.link_url
      ? {
          url: entry.link_url,
          host: linkHost(entry.link_url),
          label: linkLabel(entry.link_url),
          embed: linkEmbedTarget(entry.link_url).kind,
          note: entry.link_note,
          description: entry.link_preview?.description ?? null,
          imageUrl: entry.link_preview?.image_url ?? null,
          siteName: entry.link_preview?.site_name ?? null,
        }
      : null,
    photos: entry.photos.map((p) => ({
      id: p.id,
      url: p.displayUrl,
      videoUrl: p.videoUrl,
    })),
    isMakingPhoto: entry.photoGenerationStatus !== null,
    author: entry.authorName,
    commenters: entry.commenterNames,
    isMine: entry.user_id === userId,
    isUnread: entry.unread,
    closedAt: iso(entry.closed_at),
  };
}

/** One of the two feeds, newest first. The same rows as /journal and /family. */
export async function appFeed(feed: AppFeed) {
  const supabase = await createClient();
  const userId = await requireUserId(supabase);
  const family = feed === "family";
  const query = supabase
    .from("journal_entries")
    .select(FEED_COLUMNS)
    .eq("visibility", family ? "family" : "private");
  const { data, error } = await (family
    ? query.or(`user_id.eq.${userId},status.eq.closed`)
    : query.eq("user_id", userId));
  if (error) throw new Error(error.message);
  const entries = await loadFeedEntries((data ?? []) as JournalEntry[], userId, family);
  return entries.map((e) => appPost(e, userId));
}

/** One post in full: the card, its words, its comments, and the writing state. */
export async function appEntry(id: string) {
  const supabase = await createClient();
  const userId = await requireUserId(supabase);
  const { data } = await supabase
    .from("journal_entries")
    .select(
      `${FEED_COLUMNS}, recap_body, question_mode, timer_flipped_off, draft_reply`
    )
    .eq("id", id)
    .maybeSingle();
  if (!data) return null;
  const row = data as unknown as JournalEntry;
  const comments = row.visibility === "family" && row.status === "closed";

  // A post that isn't started yet is still worth opening here, where the feed
  // leaves it out.
  const started = {
    ...row,
    freeform_started_at: row.freeform_started_at ?? row.created_at,
  };
  const [[entry], { data: messageRows }, { data: commentRows }, isOwner] =
    await Promise.all([
      loadFeedEntries([started], userId, row.visibility === "family"),
      supabase
        .from("journal_messages")
        .select("id, entry_id, role, content, created_at")
        .eq("entry_id", id)
        .order("created_at", { ascending: true }),
      comments
        ? supabase
            .from("journal_inline_comments")
            .select("id, user_id, block_index, content, created_at")
            .eq("entry_id", id)
            .order("created_at", { ascending: true })
        : Promise.resolve({ data: [] }),
      getIsOwner(supabase),
    ]);

  const commenterIds = [...new Set((commentRows ?? []).map((c) => c.user_id as string))];
  const names = new Map<string, string>();
  if (commenterIds.length > 0) {
    const { data: members } = await supabase
      .from("family_members")
      .select("user_id, name, email")
      .in("user_id", commenterIds);
    for (const m of members ?? []) {
      names.set(
        m.user_id as string,
        (m.name as string | null)?.trim() || (m.email as string) || "Family member"
      );
    }
  }

  const messages = (messageRows ?? []) as JournalMessage[];
  return {
    post: appPost(entry, userId),
    recap: row.recap_body,
    messages: messages.map((m) => ({ id: m.id, role: m.role, content: m.content })),
    blocks: getEntryBlocks({
      entryType: row.entry_type,
      messages,
      pullQuote: row.pull_quote,
      recapBody: row.recap_body,
    }).map((b) => ({
      index: b.index,
      isQuestion: b.kind === "assistant",
      content: b.content,
    })),
    comments: (commentRows ?? []).map((c) => ({
      id: c.id as string,
      block: c.block_index as number,
      content: c.content as string,
      author: names.get(c.user_id as string) ?? "Family member",
      isMine: c.user_id === userId,
      createdAt: iso(c.created_at as string),
    })),
    canComment: comments,
    // The owner looks after everyone's photos and comments.
    canManagePhotos: row.user_id === userId || isOwner,
    canModerate: isOwner,
    questionMode: row.question_mode,
    timerFlippedOff: row.timer_flipped_off,
    timerStartedAt: iso(row.freeform_started_at ?? messages[0]?.created_at),
    draft: row.draft_reply ?? "",
  };
}

/** The member's own question kinds: what "another kind" lists, and the recurring
 * posts that are templates of their own, with the ones that are due marked. */
export async function appTemplates() {
  const supabase = await createClient();
  const userId = await requireUserId(supabase);
  const [{ data: types, error }, due] = await Promise.all([
    supabase
      .from("journal_question_types")
      .select("name, recurrence_days")
      .eq("user_id", userId)
      .order("sort_order", { ascending: true }),
    getRecurringDueNotifications(supabase, userId),
  ]);
  if (error) throw new Error(error.message);
  const dueIds = new Set(due.map((d) => d.id));
  return {
    kinds: (types ?? []).map((t) => ({
      name: t.name as string,
      label: typeLabel(t.name as string) ?? "",
      isRecurring: t.recurrence_days != null,
      isDue: dueIds.has(`recurring:${t.name}`),
    })),
  };
}
