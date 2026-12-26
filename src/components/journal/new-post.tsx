"use client";

import { useEffect, useRef, useState, useTransition } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { Loader2, Repeat } from "lucide-react";
import {
  AudienceToggle,
  type PostAudience,
} from "@/components/journal/audience-toggle";
import { LinkForm } from "@/components/journal/link-form";
import { QuestionPicker } from "@/components/journal/question-picker";
import { QuoteForm } from "@/components/journal/quote-form";
import { RecapForm } from "@/components/journal/recap-form";
import { useOpeningQuestions } from "@/components/journal/use-opening-questions";
import {
  saveLinkEntry,
  saveQuoteEntry,
  saveRecapEntry,
  startFreeformEntry,
} from "@/app/(journal)/journal/actions";
import { typeLabel } from "@/lib/journal/candidates";
import {
  MAX_UPLOAD_BYTES,
  detectMediaType,
  formatBytes,
  uploadJournalMedia,
} from "@/lib/journal/photo-upload";
import {
  POST_TEMPLATES,
  parsePostStart,
  type PostStart,
  type PostTemplateId,
} from "@/lib/journal/post-templates";
import type { JournalOpeningCandidate } from "@/lib/types";

/**
 * Starting a post: choose a template, then fill it in. The open template lives
 * in the URL (`?start=`, plus `?type=` for one kind of question), so the
 * browser's back button returns to the templates and anything can link straight
 * into one.
 */
export function NewPost({
  entryId,
  initialCandidates,
  initialRerollCount,
  questionTypeNames,
  recurringTypeNames,
  initialAudience,
}: {
  entryId: string;
  initialCandidates: JournalOpeningCandidate[] | null;
  initialRerollCount: number;
  questionTypeNames: string[];
  /** The user's recurring posts, each offered as a template of its own. */
  recurringTypeNames: string[];
  /** Which app launched this: "family" or "private" pre-sets where the post
   * goes. "any" means neither did. */
  initialAudience: PostAudience;
}) {
  const router = useRouter();
  const searchParams = useSearchParams();
  const start = parsePostStart(searchParams.get("start"));
  // An unknown type (a stale link) falls back to the usual mix of questions.
  const typeParam = searchParams.get("type");
  const questionType =
    typeParam && questionTypeNames.includes(typeParam) ? typeParam : null;

  const [audience, setAudience] = useState<PostAudience>(initialAudience);
  // A question carries its own suggested visibility; every other template takes
  // the audience's, private unless it's explicitly for the family.
  const visibility = audience === "family" ? "family" : "private";
  const [busy, setBusy] = useState<"freeform" | "photo" | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [, startTransition] = useTransition();
  const fileInputRef = useRef<HTMLInputElement>(null);
  const autoStartedRef = useRef(false);
  const questions = useOpeningQuestions({
    entryId,
    initialCandidates,
    initialRerollCount,
    initialAudience,
    recurringTypeNames,
  });

  useEffect(() => {
    if (start === "question") {
      questions.ensure({ type: questionType, audience });
    } else if (start === "freeform" && !autoStartedRef.current) {
      autoStartedRef.current = true;
      handleWriteFreely();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [start, questionType, audience]);

  function urlFor(next: PostStart | null, type?: string) {
    const params = new URLSearchParams(searchParams);
    params.delete("start");
    params.delete("type");
    if (next) params.set("start", next);
    if (type) params.set("type", type);
    return `?${params}`;
  }

  function open(next: PostStart, type?: string) {
    setError(null);
    window.history.pushState(null, "", urlFor(next, type));
  }

  function backToTemplates() {
    window.history.replaceState(null, "", urlFor(null));
  }

  function choose(id: PostTemplateId) {
    if (busy) return;
    if (id === "photo") fileInputRef.current?.click();
    else if (id === "freeform") handleWriteFreely();
    else open(id);
  }

  function handleWriteFreely() {
    setBusy("freeform");
    setError(null);
    startTransition(async () => {
      try {
        await startFreeformEntry(entryId, visibility);
        router.refresh();
      } catch (err) {
        setError(err instanceof Error ? err.message : String(err));
        setBusy(null);
        backToTemplates();
      }
    });
  }

  async function handlePhotoFiles(files: FileList | null) {
    const file = files?.[0];
    if (!file || busy) return;
    if (!detectMediaType(file)) {
      setError("Choose a photo or video file.");
      return;
    }
    if (file.size > MAX_UPLOAD_BYTES) {
      setError(
        `“${file.name}” is ${formatBytes(file.size)} — files must be under ${formatBytes(
          MAX_UPLOAD_BYTES
        )}.`
      );
      return;
    }

    setBusy("photo");
    setError(null);
    try {
      await uploadJournalMedia(entryId, file);
      await startFreeformEntry(entryId, visibility);
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      setBusy(null);
    }
  }

  const goToPost = () => router.push(`/journal/${entryId}`);

  if (start === "freeform") {
    return (
      <div className="mx-auto flex w-full max-w-2xl flex-1 items-center justify-center px-6 pb-24 pt-12 text-muted-foreground">
        <Loader2 className="size-5 animate-spin" aria-label="Starting…" />
      </div>
    );
  }

  if (start === "question") {
    return (
      <QuestionPicker
        entryId={entryId}
        questions={questions}
        questionType={questionType}
        questionTypeNames={questionTypeNames}
        audience={audience}
        onAudienceChange={setAudience}
        onBack={backToTemplates}
      />
    );
  }

  if (start === "link") {
    return (
      <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
        <p className="mb-8 font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
          post a link
        </p>
        <LinkForm
          submitLabel="post"
          onSubmit={async (url, note) => {
            await saveLinkEntry(entryId, url, note, visibility);
            goToPost();
          }}
          onCancel={backToTemplates}
        />
      </div>
    );
  }

  if (start === "quote") {
    return (
      <QuoteForm
        onSubmit={async (quote, attribution) => {
          await saveQuoteEntry(entryId, quote, attribution, visibility);
          goToPost();
        }}
        onCancel={backToTemplates}
      />
    );
  }

  if (start === "recap") {
    return (
      <RecapForm
        onSubmit={async (title, body) => {
          await saveRecapEntry(entryId, title, body, visibility);
          goToPost();
        }}
        onCancel={backToTemplates}
      />
    );
  }

  return (
    <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
          new post
        </h1>
        <AudienceToggle
          options={["private", "family"]}
          value={visibility}
          onChange={setAudience}
          disabled={!!busy}
        />
      </div>

      <div className="mt-8 grid grid-cols-2 gap-3 sm:grid-cols-3">
        {POST_TEMPLATES.map(({ id, label, hint, icon: Icon, tint }) => (
          <button
            key={id}
            type="button"
            onClick={() => choose(id)}
            disabled={!!busy}
            className="flex flex-col items-center rounded-xl border border-muted px-3 py-6 text-center font-serif transition-colors hover:border-foreground/40 hover:bg-muted/40 disabled:opacity-50"
          >
            <span
              className={`flex size-14 items-center justify-center rounded-full ${tint}`}
            >
              {busy === id ? (
                <Loader2 className="size-6 animate-spin" aria-label="Starting…" />
              ) : (
                <Icon className="size-6" aria-hidden />
              )}
            </span>
            <span className="mt-3 text-lg leading-snug text-foreground">
              {label}
            </span>
            <span className="mt-0.5 text-xs text-muted-foreground">{hint}</span>
          </button>
        ))}
      </div>
      <input
        ref={fileInputRef}
        type="file"
        accept="image/*,video/*"
        className="hidden"
        onChange={(e) => {
          void handlePhotoFiles(e.target.files);
          e.target.value = "";
        }}
      />

      {recurringTypeNames.length > 0 && (
        <>
          <h2 className="mt-10 font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
            your recurring posts
          </h2>
          <div className="mt-4 flex flex-wrap gap-2">
            {recurringTypeNames.map((name) => (
              <button
                key={name}
                type="button"
                onClick={() => open("question", name)}
                disabled={!!busy}
                className="flex items-center gap-2 rounded-lg border border-muted px-4 py-2.5 text-left font-serif text-foreground transition-colors hover:border-foreground/40 hover:bg-muted/40 disabled:opacity-50"
              >
                <Repeat
                  className="size-4 shrink-0 text-muted-foreground"
                  aria-hidden
                />
                <span className="leading-snug">{typeLabel(name)}</span>
              </button>
            ))}
          </div>
        </>
      )}

      {error && (
        <div className="mt-6 rounded-md border border-destructive/30 bg-destructive/5 px-3 py-2 font-mono text-xs text-destructive">
          {error}
        </div>
      )}
    </div>
  );
}
