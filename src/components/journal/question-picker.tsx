"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import {
  AudienceToggle,
  type PostAudience,
} from "@/components/journal/audience-toggle";
import { TypingIndicator } from "@/components/journal/typing-indicator";
import type { useOpeningQuestions } from "@/components/journal/use-opening-questions";
import { pickOpeningQuestion } from "@/app/(journal)/journal/actions";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { typeLabel } from "@/lib/journal/candidates";

/** The Question template: pick one of a few generated questions to answer. */
export function QuestionPicker({
  entryId,
  questions,
  questionType,
  questionTypeNames,
  audience,
  onAudienceChange,
  onBack,
}: {
  entryId: string;
  questions: ReturnType<typeof useOpeningQuestions>;
  /** Set when every question should be of one type, as for a recurring post. */
  questionType: string | null;
  questionTypeNames: string[];
  audience: PostAudience;
  onAudienceChange: (next: PostAudience) => void;
  onBack: () => void;
}) {
  const router = useRouter();
  const { candidates, rerollCount, loading, ask } = questions;
  const [picked, setPicked] = useState<string | null>(null);
  const [pickError, setPickError] = useState<string | null>(null);
  const [, startTransition] = useTransition();
  const error = pickError ?? questions.error;

  function handleAsk(type: string | null) {
    if (loading) return;
    setPickError(null);
    ask({ type, audience });
  }

  function handlePick(question: string) {
    if (loading || picked) return;
    setPicked(question);
    setPickError(null);
    startTransition(async () => {
      try {
        await pickOpeningQuestion(entryId, question);
        router.refresh();
      } catch (err) {
        setPickError(err instanceof Error ? err.message : String(err));
        setPicked(null);
      }
    });
  }

  if (picked) {
    return (
      <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
        <p className="font-serif text-lg leading-relaxed text-foreground">
          {picked}
        </p>
      </div>
    );
  }

  return (
    <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
      <button
        type="button"
        onClick={onBack}
        className="self-start font-serif text-xs text-muted-foreground hover:text-foreground"
      >
        ← new post
      </button>
      <h1 className="mt-6 font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
        {typeLabel(questionType) ?? "pick a question"}
      </h1>

      <div className="mt-4 flex">
        <AudienceToggle
          options={["any", "private", "family"]}
          value={audience}
          onChange={onAudienceChange}
          disabled={loading}
        />
      </div>

      <div className="mt-8 flex-1">
        {candidates.length === 0 && !error ? (
          <TypingIndicator />
        ) : (
          <ul className="space-y-4">
            {candidates.map((c, i) => {
              const label = typeLabel(c.type);
              return (
                <li
                  key={`${rerollCount}-${i}`}
                  style={{ animationDelay: `${i * 90}ms` }}
                  className="animate-in fade-in slide-in-from-bottom-1 fill-mode-both duration-500"
                >
                  <button
                    type="button"
                    onClick={() => handlePick(c.text)}
                    disabled={loading}
                    className="w-full rounded-lg border border-muted px-5 py-4 text-left transition-colors hover:border-foreground/40 hover:bg-muted/40 disabled:opacity-50"
                  >
                    {label && (
                      <span className="mb-1.5 block font-serif text-[0.7rem] uppercase tracking-[0.15em] text-muted-foreground">
                        {label}
                      </span>
                    )}
                    <span className="font-serif text-lg leading-relaxed text-foreground">
                      {c.text}
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}

        <div className="mt-5 flex flex-wrap items-center gap-x-5 gap-y-2">
          {candidates.length === 0 ? (
            error && (
              <button
                type="button"
                onClick={() => handleAsk(questionType)}
                className="font-serif text-sm text-muted-foreground underline-offset-4 hover:text-foreground hover:underline"
              >
                try again
              </button>
            )
          ) : (
            <>
              <button
                type="button"
                onClick={() => handleAsk(questionType)}
                disabled={loading}
                className="font-serif text-sm text-muted-foreground underline-offset-4 hover:text-foreground hover:underline disabled:opacity-40 disabled:hover:no-underline"
              >
                {loading
                  ? "thinking…"
                  : candidates.length === 1
                    ? "show me a different question"
                    : "show me a different set"}
              </button>
              {!questionType && questionTypeNames.length > 0 && (
                <DropdownMenu>
                  <DropdownMenuTrigger
                    render={
                      <button
                        type="button"
                        disabled={loading}
                        className="font-serif text-sm text-muted-foreground underline-offset-4 hover:text-foreground hover:underline disabled:opacity-40 disabled:hover:no-underline"
                      />
                    }
                  >
                    ask me about something else
                  </DropdownMenuTrigger>
                  <DropdownMenuContent
                    side="bottom"
                    align="start"
                    className="max-h-72 w-56 overflow-y-auto"
                  >
                    {questionTypeNames.map((name) => (
                      <DropdownMenuItem
                        key={name}
                        onClick={() => handleAsk(name)}
                        className="font-serif"
                      >
                        {typeLabel(name)}
                      </DropdownMenuItem>
                    ))}
                  </DropdownMenuContent>
                </DropdownMenu>
              )}
            </>
          )}
        </div>
      </div>

      {error && (
        <div className="mt-6 rounded-md border border-destructive/30 bg-destructive/5 px-3 py-2 font-mono text-xs text-destructive">
          {error}
        </div>
      )}
    </div>
  );
}
