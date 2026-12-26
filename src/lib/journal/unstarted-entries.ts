import type { createClient } from "@/lib/supabase/server";
import { requireUserId } from "@/lib/members/auth";
import { todayLocal } from "@/lib/journal/today";

type SupabaseClient = Awaited<ReturnType<typeof createClient>>;

// An unstarted entry is an open row nobody has written in: no opening question
// picked, no freeform writing, no photos. Choosing a template needs a row to
// work on, so they are made ahead of the writing and hidden from the feeds.

/**
 * Delete the unstarted entries left behind on past days. Today's is kept so the
 * next template can use it.
 */
export async function pruneAbandonedEntries(
  supabase: SupabaseClient,
  today: string
): Promise<void> {
  const { data: stale } = await supabase
    .from("journal_entries")
    .select("id")
    .eq("status", "open")
    .is("opening_question", null)
    .is("freeform_started_at", null)
    .neq("entry_date", today);
  if (!stale || stale.length === 0) return;

  const ids = stale.map((r) => r.id as string);
  const withPhotos = await entriesWithPhotos(supabase, ids);
  const toDelete = ids.filter((id) => !withPhotos.has(id));
  if (toDelete.length > 0) {
    await supabase.from("journal_entries").delete().in("id", toDelete);
  }
}

/**
 * An unstarted entry of the caller's for a template to work on: today's if
 * there is one (with any questions already written for it), else a new one.
 * Unlike getOrCreateTodayEntry, never a post that's under way, since the app
 * opens those from the feed.
 */
export async function blankEntryId(supabase: SupabaseClient): Promise<string> {
  const userId = await requireUserId(supabase);
  const today = await todayLocal();
  await pruneAbandonedEntries(supabase, today);

  // Entries started from a book or a timeline event are theirs, not ours.
  const { data: rows } = await supabase
    .from("journal_entries")
    .select("id")
    .eq("user_id", userId)
    .eq("entry_date", today)
    .eq("status", "open")
    .is("opening_question", null)
    .is("freeform_started_at", null)
    .is("reading_book_id", null)
    .is("timeline_entry_id", null)
    .order("created_at", { ascending: false });
  const ids = (rows ?? []).map((r) => r.id as string);
  if (ids.length > 0) {
    const withPhotos = await entriesWithPhotos(supabase, ids);
    const blank = ids.find((id) => !withPhotos.has(id));
    if (blank) return blank;
  }

  const { data: created, error } = await supabase
    .from("journal_entries")
    .insert({ entry_date: today, status: "open", user_id: userId })
    .select("id")
    .single();
  if (error || !created) {
    throw new Error(error?.message ?? "failed to create entry");
  }
  return created.id as string;
}

async function entriesWithPhotos(
  supabase: SupabaseClient,
  ids: string[]
): Promise<Set<string>> {
  const { data } = await supabase
    .from("journal_entry_photos")
    .select("entry_id")
    .in("entry_id", ids);
  return new Set((data ?? []).map((r) => r.entry_id as string));
}
