import { ChatSurface } from "@/components/journal/chat-surface";
import { NewPost } from "@/components/journal/new-post";
import { JournalPhotoGallery } from "@/components/journal/journal-photo-gallery";
import { createClient } from "@/lib/supabase/server";
import {
  getEntryById,
  getEntryPhotos,
  getOrCreateTodayEntry,
} from "@/app/(journal)/journal/actions";
import type { JournalMessage } from "@/lib/types";

export const dynamic = "force-dynamic";

export const metadata = {
  title: "New Entry",
};

export default async function NewEntryPage({
  searchParams,
}: {
  searchParams: Promise<{
    entry?: string;
    audience?: string;
  }>;
}) {
  // `start` and `type` (which template to open) are read by NewPost.
  const { entry: entryParam, audience } = await searchParams;
  // Which app launched this compose: the Family app's "New" pre-sets the post to
  // family (and its questions to share-friendly ones); the Journal app's sets it
  // to private. The user can still change it.
  const initialAudience =
    audience === "family" ? "family" : audience === "private" ? "private" : "any";
  const entry = entryParam
    ? await getEntryById(entryParam)
    : await getOrCreateTodayEntry();

  const supabase = await createClient();
  const { data: msgs } = await supabase
    .from("journal_messages")
    .select("id, entry_id, role, content, created_at")
    .eq("entry_id", entry.id)
    .order("created_at", { ascending: true });

  // All question types (incl. disabled) power the "ask about something else"
  // menu; recurring ones are also offered as templates of their own.
  const { data: typeRows } = await supabase
    .from("journal_question_types")
    .select("name, recurrence_days")
    .order("sort_order", { ascending: true });
  const questionTypeNames = (typeRows ?? []).map((t) => t.name as string);
  const recurringTypeNames = (typeRows ?? [])
    .filter((t) => t.recurrence_days != null)
    .map((t) => t.name as string);

  const messageRows = (msgs ?? []) as JournalMessage[];
  const messages = messageRows.map((m) => ({
    role: m.role,
    content: m.content,
  }));

  // The zen timer is anchored to a wall-clock timestamp so its completion
  // persists across refreshes and reopens. A freeform entry has no opening
  // message, so it anchors to when "write freely" was clicked; a picked
  // question anchors to the opening question's timestamp.
  const timerStartedAt =
    entry.freeform_started_at ?? messageRows[0]?.created_at ?? null;

  const photos = await getEntryPhotos(entry.id);

  // A fresh entry starts at the post templates. Once one is under way — an
  // opening question picked, or a blank page started — it's the chat surface;
  // a blank start has question mode off until the writer turns it on.
  const unstarted = messages.length === 0 && !entry.freeform_started_at;

  // The gallery sits above the templates (photos only, no attach action). The
  // chat flow renders its own inside ChatSurface so the attach action and chat
  // toggle share one hover-revealed row above the title.
  if (unstarted) {
    return (
      <>
        <JournalPhotoGallery
          entryId={entry.id}
          initialPhotos={photos}
          editable
          showAttachAction={false}
        />
        <NewPost
          entryId={entry.id}
          initialCandidates={entry.opening_candidates}
          initialRerollCount={entry.candidates_reroll_count}
          questionTypeNames={questionTypeNames}
          recurringTypeNames={recurringTypeNames}
          initialAudience={initialAudience}
        />
      </>
    );
  }

  return (
    <ChatSurface
      entryId={entry.id}
      initialStatus={entry.status}
      initialVisibility={entry.visibility}
      initialMessages={messages}
      timerStartedAt={timerStartedAt}
      initialQuestionMode={entry.question_mode}
      initialTimerFlippedOff={entry.timer_flipped_off}
      initialTitle={entry.title ?? ""}
      initialDraft={entry.draft_reply ?? ""}
      initialPhotos={photos}
    />
  );
}
