"use client";

import { useState } from "react";

/** Save a quote and, optionally, who said it. */
export function QuoteForm({
  onSubmit,
  onCancel,
}: {
  /** Rejects to show an error and leave the form open. */
  onSubmit: (quote: string, attribution: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [quoteText, setQuoteText] = useState("");
  const [attribution, setAttribution] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSave() {
    if (!quoteText.trim() || saving) return;
    setSaving(true);
    setError(null);
    try {
      await onSubmit(quoteText, attribution);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      setSaving(false);
    }
  }

  return (
    <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
      <p className="font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
        save a quote
      </p>

      <div className="mt-8 flex-1">
        <textarea
          autoFocus
          value={quoteText}
          onChange={(e) => setQuoteText(e.target.value)}
          placeholder="the quote…"
          rows={4}
          disabled={saving}
          className="w-full resize-none rounded-lg border border-muted bg-transparent px-5 py-4 font-serif text-lg leading-relaxed text-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
        />
        <input
          type="text"
          value={attribution}
          onChange={(e) => setAttribution(e.target.value)}
          placeholder="— who / context (optional)"
          disabled={saving}
          className="mt-4 w-full rounded-lg border border-muted bg-transparent px-5 py-3 font-serif text-base leading-relaxed text-muted-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
        />
      </div>

      {error && (
        <div className="mt-6 rounded-md border border-destructive/30 bg-destructive/5 px-3 py-2 font-mono text-xs text-destructive">
          {error}
        </div>
      )}

      <div className="mt-10 flex items-center gap-x-5">
        <button
          type="button"
          onClick={handleSave}
          disabled={!quoteText.trim() || saving}
          className="font-serif text-sm text-foreground underline-offset-4 hover:underline disabled:opacity-40 disabled:hover:no-underline"
        >
          {saving ? "saving…" : "save quote"}
        </button>
        <button
          type="button"
          onClick={onCancel}
          disabled={saving}
          className="font-serif text-sm text-muted-foreground underline-offset-4 hover:text-foreground hover:underline disabled:opacity-40"
        >
          cancel
        </button>
      </div>
    </div>
  );
}
