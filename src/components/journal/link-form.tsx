"use client";

import { useState } from "react";
import { parseLinkUrl } from "@/lib/journal/link-url";

/** The link and note fields, shared by posting a link and editing one. */
export function LinkForm({
  initialUrl = "",
  initialNote = "",
  submitLabel,
  onSubmit,
  onCancel,
}: {
  initialUrl?: string;
  initialNote?: string;
  submitLabel: string;
  /** Rejects to show an error and leave the form open. */
  onSubmit: (url: string, note: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [url, setUrl] = useState(initialUrl);
  const [note, setNote] = useState(initialNote);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSubmit(event: React.FormEvent) {
    event.preventDefault();
    if (saving) return;
    if (!parseLinkUrl(url)) {
      setError("That doesn't look like a link.");
      return;
    }
    setSaving(true);
    setError(null);
    try {
      await onSubmit(url, note);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
      setSaving(false);
    }
  }

  return (
    <form onSubmit={handleSubmit}>
      <input
        type="text"
        inputMode="url"
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
        autoFocus
        aria-label="Link"
        value={url}
        onChange={(e) => setUrl(e.target.value)}
        placeholder="paste a link…"
        disabled={saving}
        className="w-full rounded-lg border border-muted bg-transparent px-5 py-4 font-serif text-lg leading-relaxed text-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
      />
      <textarea
        aria-label="Note"
        value={note}
        onChange={(e) => setNote(e.target.value)}
        placeholder="say something about it (optional)"
        rows={4}
        disabled={saving}
        className="mt-4 w-full resize-none rounded-lg border border-muted bg-transparent px-5 py-3 font-serif text-base leading-relaxed text-foreground placeholder:text-muted-foreground/60 focus:border-foreground/40 focus:outline-none disabled:opacity-50"
      />
      {error && <p className="mt-3 text-sm text-destructive">{error}</p>}
      <div className="mt-6 flex items-center gap-x-5">
        <button
          type="submit"
          disabled={!url.trim() || saving}
          className="font-serif text-sm text-foreground underline-offset-4 hover:underline disabled:opacity-40 disabled:hover:no-underline"
        >
          {saving ? "saving…" : submitLabel}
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
    </form>
  );
}
