"use client";

import { useCallback, useRef, useState } from "react";
import { normalizeCandidates } from "@/lib/journal/candidates";
import type { PostAudience } from "@/components/journal/audience-toggle";
import type { JournalOpeningCandidate } from "@/lib/types";

type Ask = { type: string | null; audience: PostAudience };

/**
 * The Question template's candidates. Nothing is generated until a question post
 * is actually started, and the set is kept while you look at other templates.
 */
export function useOpeningQuestions({
  entryId,
  initialCandidates,
  initialRerollCount,
  initialAudience,
  recurringTypeNames,
}: {
  entryId: string;
  initialCandidates: JournalOpeningCandidate[] | null;
  initialRerollCount: number;
  initialAudience: PostAudience;
  recurringTypeNames: string[];
}) {
  const [candidates, setCandidates] = useState<JournalOpeningCandidate[]>(() =>
    normalizeCandidates(initialCandidates)
  );
  const [rerollCount, setRerollCount] = useState(initialRerollCount);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // Whether the entry has ever held a set: replacing one goes through the
  // reroll endpoint, which records it as skipped.
  const hasSetRef = useRef(candidates.length > 0);
  const audienceRef = useRef(initialAudience);
  const pendingRef = useRef<Ask | null>(null);
  const queueRef = useRef<Promise<void>>(Promise.resolve());

  /** Generate a new set: the usual mix, or all of one question type. */
  const ask = useCallback(
    (next: Ask) => {
      pendingRef.current = next;
      setLoading(true);
      setError(null);

      async function run() {
        // Each request overwrites the entry's stored set, so they run one at a
        // time, and only the latest is worth making.
        if (pendingRef.current !== next) return;
        try {
          const first =
            !hasSetRef.current && !next.type && next.audience === "any";
          const res = await fetch(
            first
              ? "/journal/api/opening-candidates"
              : "/journal/api/regenerate-opening",
            {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({
                entryId,
                // Send the browser's timezone so date reasoning doesn't depend
                // on the tz cookie, which the provider only writes after mount —
                // on a fresh session it'd otherwise fall back to UTC and
                // mislabel this evening's events as "yesterday".
                tz: Intl.DateTimeFormat().resolvedOptions().timeZone,
                categoryName: next.type ?? undefined,
                audience: next.audience,
              }),
            }
          );
          if (!res.ok) {
            throw new Error((await res.text().catch(() => "")) || "request failed");
          }
          const data = (await res.json()) as {
            candidates: JournalOpeningCandidate[];
            rerollCount: number;
          };
          hasSetRef.current = true;
          audienceRef.current = next.audience;
          if (pendingRef.current !== next) return;
          setCandidates(data.candidates);
          setRerollCount(data.rerollCount);
        } catch (err) {
          if (pendingRef.current !== next) return;
          setError(err instanceof Error ? err.message : String(err));
        }
        pendingRef.current = null;
        setLoading(false);
      }
      queueRef.current = queueRef.current.then(run);
    },
    [entryId]
  );

  /** Make sure the set on hand is the one asked for, generating it if not. */
  function ensure(want: Ask) {
    const pending = pendingRef.current;
    if (pending) {
      if (pending.type === want.type && pending.audience === want.audience) return;
    } else if (candidates.length > 0 && audienceRef.current === want.audience) {
      const setType = candidates.every((c) => c.type === candidates[0].type)
        ? candidates[0].type
        : null;
      // Recurring types never appear in the usual mix, so a set made of one was
      // asked for by name and doesn't answer a plain "question".
      const fits = want.type
        ? setType === want.type
        : !setType || !recurringTypeNames.includes(setType);
      if (fits) return;
    }
    setCandidates([]);
    ask(want);
  }

  return { candidates, rerollCount, loading, error, ask, ensure };
}
