"use client";

import { Lock, Sparkles, Users } from "lucide-react";
import type { JournalVisibility } from "@/lib/types";

// Who a new post is for. Mirrors QuestionAudience in opening-candidates.ts
// (declared here to keep client modules off that server-only file). "any" mixes
// personal and family questions; other kinds of post treat it as private.
export type PostAudience = "any" | JournalVisibility;

const OPTIONS: Record<PostAudience, { label: string; icon: React.ReactNode }> = {
  any: { label: "Surprise me", icon: <Sparkles className="size-3.5" /> },
  private: { label: "Personal", icon: <Lock className="size-3.5" /> },
  family: { label: "Family", icon: <Users className="size-3.5" /> },
};

/** Styled like the segments in visibility-toggle.tsx, so Personal / Family reads
 * the same across the journal. */
export function AudienceToggle<T extends PostAudience>({
  options,
  value,
  onChange,
  disabled,
}: {
  options: readonly T[];
  value: T;
  onChange: (next: T) => void;
  disabled?: boolean;
}) {
  return (
    <div className="inline-flex items-center gap-1 self-start rounded-full border border-muted p-0.5">
      {options.map((option) => (
        <button
          key={option}
          type="button"
          onClick={() => onChange(option)}
          disabled={disabled}
          aria-pressed={value === option}
          className={
            "inline-flex items-center gap-1.5 rounded-full px-3 py-1 font-serif text-xs transition-colors disabled:opacity-50 " +
            (value === option
              ? "bg-foreground text-background"
              : "text-muted-foreground hover:text-foreground")
          }
        >
          {OPTIONS[option].icon}
          {OPTIONS[option].label}
        </button>
      ))}
    </div>
  );
}
