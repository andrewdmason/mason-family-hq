"use client";

import { useState } from "react";

// Default recap title seeds the current month, e.g. "May Chatbot Recap". The
// user edits it if they're pasting a recap for a different month.
function defaultRecapTitle(): string {
  const month = new Date().toLocaleString("en-US", { month: "long" });
  return `${month} Chatbot Recap`;
}

/** Paste a monthly chatbot recap (markdown) under an editable title. */
export function RecapForm({
  onSubmit,
  onCancel,
}: {
  /** Rejects to show an error and leave the form open. */
  onSubmit: (title: string, body: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [recapTitle, setRecapTitle] = useState(defaultRecapTitle);
  const [recapBody, setRecapBody] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSave() {
    if (!recapBody.trim() || saving) return;
    setSaving(true);
    setError(null);
    try {
      await onSubmit(recapTitle, recapBody);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      setSaving(false);
    }
  }

  return (
    <div className="mx-auto flex w-full max-w-2xl flex-1 flex-col px-6 pb-24 pt-12">
      <p className="font-serif text-sm uppercase tracking-[0.2em] text-muted-foreground">
        paste a chatbot recap
      </p>

      <div className="mt-8 flex-1">
        <input
          type="text"
          value={recapTitle}
          onChange={(e) => setRecapTitle(e.target.value)}
          placeholder="title"
          disabled={saving}
          className="w-full rounded-lg border border-muted bg-transparent px-5 py-3 font-serif text-lg leading-relaxed text-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
        />
        <textarea
          autoFocus
          value={recapBody}
          onChange={(e) => setRecapBody(e.target.value)}
          placeholder="paste your monthly recap…"
          rows={14}
          disabled={saving}
          className="mt-4 w-full resize-none rounded-lg border border-muted bg-transparent px-5 py-4 font-serif text-base leading-relaxed text-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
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
          disabled={!recapBody.trim() || saving}
          className="font-serif text-sm text-foreground underline-offset-4 hover:underline disabled:opacity-40 disabled:hover:no-underline"
        >
          {saving ? "saving…" : "save recap"}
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
