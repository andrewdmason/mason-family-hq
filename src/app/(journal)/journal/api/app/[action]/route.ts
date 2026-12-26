import { createClient } from "@/lib/supabase/server";
import { withCaller } from "@/lib/supabase/caller";
import { requireUserId } from "@/lib/members/auth";
import { blankEntryId } from "@/lib/journal/unstarted-entries";
import { appEntry, appFeed, appTemplates } from "@/lib/journal/app-posts";
import {
  addInlineComment,
  appendUserMessage,
  attachEntryPhoto,
  closeEntry,
  createFreeformEntry,
  createPhotoUploadUrls,
  deleteEntryPhoto,
  deleteInlineComment,
  deleteLatestQuestion,
  editInlineComment,
  flipQuestionModeOffOnce,
  generateAndAttachEntryPhoto,
  markEntryViewed,
  pickOpeningQuestion,
  saveEntryTitle,
  saveLinkEntry,
  saveQuoteEntry,
  saveRecapEntry,
  saveReplyDraft,
  setEntryDate,
  setEntryQuestionMode,
  setEntryVisibility,
  updateEntryContent,
  updateLinkEntry,
  updateQuoteEntry,
  updateRecapEntry,
} from "@/app/(journal)/journal/actions";
import type { JournalVisibility } from "@/lib/types";

export const runtime = "nodejs";
// Drawing a photo takes a minute or two.
export const maxDuration = 300;

/**
 * The native Journal app's reads and changes. Every one is the function the
 * website itself calls, so the rules live in one place.
 *
 *   POST /journal/api/app/<action>   Authorization: Bearer <supabase access token>
 *                                    X-Timezone: <IANA name>
 *
 *   feed           { feed: "journal" | "family" }          → { posts }
 *   entry          { id }                                  → the post in full
 *   templates      {}                                      → { kinds }
 *
 *   start-text     { visibility, date? }                   → { id }
 *   start-question {}                                      → { id }
 *   pick           { id, question }                        → { ok }
 *   post-quote     { quote, attribution, visibility }      → { id }
 *   post-link      { url, note, visibility }               → { id }
 *   post-recap     { title, body, visibility }             → { id }
 *
 *   append         { id, text }                            → { ok }
 *   draft          { id, text }                            → { ok }
 *   title          { id, title }                           → { ok }
 *   date           { id, date }                            → { ok }
 *   question-mode  { id, on }                              → { ok }
 *   timer-done     { id }                                  → { ok }
 *   drop-question  { id }                                  → { ok }
 *   finish         { id }                                  → { ok }
 *
 *   edit-text      { id, title, messages: [{ id, content }] } → { ok }
 *   edit-quote     { id, quote, attribution }              → { ok }
 *   edit-link      { id, url, note }                       → { ok }
 *   edit-recap     { id, title, body }                     → { ok }
 *   visibility     { id, visibility }                      → { ok }
 *   delete         { id }                                  → { ok }
 *
 *   photo-upload   { id, photoId, ext }                    → signed upload paths
 *   photo-attach   { id, originalPath, displayPath, isVideo } → { id }
 *   photo-delete   { photoId }                             → { ok }
 *   photo-draw     { id }                                  → { ok }
 *
 *   comment        { id, block, text }                     → { ok }
 *   comment-edit   { commentId, text }                     → { ok }
 *   comment-delete { commentId }                           → { ok }
 *   viewed         { id }                                  → { ok }
 *
 * `start-question` hands back a blank entry for /journal/api/opening-candidates
 * and /journal/api/regenerate-opening to write questions on; `pick` starts it.
 * After `finish`, /journal/api/close writes the summary. A change the rules
 * refuse answers 400 with { error }.
 */
export const POST = withCaller(
  async (request, { params }: { params: Promise<{ action: string }> }) => {
    const { action } = await params;
    let raw: unknown;
    try {
      raw = await request.json();
    } catch {
      return Response.json({ error: "bad request" }, { status: 400 });
    }
    try {
      const result = await run(action, new Body(raw));
      if (result === undefined) {
        return Response.json({ error: "unknown action" }, { status: 404 });
      }
      return Response.json(result ?? { ok: true });
    } catch (err) {
      const error = err instanceof Error ? err.message : String(err);
      return Response.json({ error }, { status: 400 });
    }
  }
);

/** An action's answer; null for a plain ok, undefined when there's no such action. */
async function run(action: string, body: Body): Promise<object | null | undefined> {
  switch (action) {
    case "feed":
      return { posts: await appFeed(body.text("feed") === "family" ? "family" : "journal") };
    case "entry": {
      const entry = await appEntry(body.id());
      if (!entry) throw new Error("That post isn't here any more.");
      return entry;
    }
    case "templates":
      return appTemplates();

    case "start-text": {
      const id = await createFreeformEntry(body.visibility());
      if (body.has("date")) await setEntryDate(id, body.text("date"));
      return { id };
    }
    case "start-question":
      return { id: await blankEntryId(await createClient()) };
    case "pick":
      return done(pickOpeningQuestion(body.id(), body.text("question")));
    case "post-quote":
      return onBlankEntry((id) =>
        saveQuoteEntry(id, body.text("quote"), body.text("attribution"), body.visibility())
      );
    case "post-link":
      return onBlankEntry((id) =>
        saveLinkEntry(id, body.text("url"), body.text("note"), body.visibility())
      );
    case "post-recap":
      return onBlankEntry((id) =>
        saveRecapEntry(id, body.text("title"), body.text("body"), body.visibility())
      );

    case "append":
      return done(appendUserMessage(body.id(), body.text("text")));
    case "draft":
      return done(saveReplyDraft(body.id(), body.text("text")));
    case "title":
      return done(saveEntryTitle(body.id(), body.text("title")));
    case "date":
      return done(setEntryDate(body.id(), body.text("date")));
    case "question-mode":
      return done(setEntryQuestionMode(body.id(), body.flag("on")));
    case "timer-done":
      return done(flipQuestionModeOffOnce(body.id()));
    case "drop-question":
      return done(deleteLatestQuestion(body.id()));
    case "finish":
      return done(closeEntry(body.id()));

    case "edit-text":
      return done(editText(body.id(), body.text("title"), body.messages()));
    case "edit-quote":
      return done(updateQuoteEntry(body.id(), body.text("quote"), body.text("attribution")));
    case "edit-link":
      return done(updateLinkEntry(body.id(), body.text("url"), body.text("note")));
    case "edit-recap":
      return done(updateRecapEntry(body.id(), body.text("title"), body.text("body")));
    case "visibility":
      return done(setEntryVisibility(body.id(), body.visibility()));
    case "delete":
      return done(deleteOwnEntry(body.id()));

    case "photo-upload":
      return createPhotoUploadUrls(body.id(), body.id("photoId"), body.text("ext"));
    case "photo-attach":
      return {
        id: await attachEntryPhoto(
          body.id(),
          body.text("originalPath"),
          body.text("displayPath"),
          body.flag("isVideo") ? "video" : "photo"
        ),
      };
    case "photo-delete":
      return done(deleteEntryPhoto(body.id("photoId")));
    case "photo-draw": {
      const result = await generateAndAttachEntryPhoto(body.id());
      if (!result.ok) throw new Error(result.error);
      return null;
    }

    case "comment":
      return done(addInlineComment(body.id(), body.number("block"), body.text("text")));
    case "comment-edit":
      return done(editInlineComment(body.id("commentId"), body.text("text")));
    case "comment-delete":
      return done(deleteInlineComment(body.id("commentId")));
    case "viewed":
      return done(markEntryViewed(body.id()));
  }
  return undefined;
}

async function done(change: Promise<unknown>): Promise<null> {
  await change;
  return null;
}

async function onBlankEntry(save: (id: string) => Promise<void>) {
  const id = await blankEntryId(await createClient());
  await save(id);
  return { id };
}

/** updateEntryContent saves the category along with the words, and the app
 * doesn't edit it, so hand back the one the post has. */
async function editText(
  id: string,
  title: string,
  messages: { id: string; content: string }[]
) {
  const supabase = await createClient();
  const { data } = await supabase
    .from("journal_entries")
    .select("question_type")
    .eq("id", id)
    .maybeSingle();
  await updateEntryContent(id, title, messages, (data?.question_type as string) ?? null);
}

/** deleteEntry, without the redirect a page needs. */
async function deleteOwnEntry(id: string) {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("journal_entries")
    .delete()
    .eq("id", id)
    .eq("user_id", await requireUserId(supabase))
    .select("id");
  if (error) throw new Error(error.message);
  if (data.length === 0) throw new Error("You can only delete your own posts.");
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The request's JSON, read one checked field at a time. */
class Body {
  private fields: Record<string, unknown>;
  constructor(raw: unknown) {
    this.fields = raw && typeof raw === "object" ? (raw as Record<string, unknown>) : {};
  }
  has(key: string) {
    return this.fields[key] != null;
  }
  text(key: string): string {
    const value = this.fields[key];
    return typeof value === "string" ? value : "";
  }
  flag(key: string): boolean {
    return this.fields[key] === true;
  }
  number(key: string): number {
    const value = this.fields[key];
    return typeof value === "number" ? value : NaN;
  }
  id(key = "id"): string {
    const value = this.text(key).toLowerCase();
    if (!UUID.test(value)) throw new Error(`${key} is missing`);
    return value;
  }
  /** Sharing is always asked for: anything but "family" is private. */
  visibility(): JournalVisibility {
    return this.text("visibility") === "family" ? "family" : "private";
  }
  messages(): { id: string; content: string }[] {
    const value = this.fields.messages;
    if (!Array.isArray(value)) return [];
    return value.map((m) => {
      const message = new Body(m);
      return { id: message.id(), content: message.text("content") };
    });
  }
}
