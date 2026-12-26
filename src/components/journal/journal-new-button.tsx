"use client";

import { useRef, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { ChevronDown, Loader2, Plus } from "lucide-react";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import {
  getOrCreateTodayEntry,
  startFreeformEntry,
} from "@/app/(journal)/journal/actions";
import {
  MAX_UPLOAD_BYTES,
  detectMediaType,
  uploadJournalMedia,
} from "@/lib/journal/photo-upload";
import { POST_TEMPLATES } from "@/lib/journal/post-templates";

/**
 * Split "New" button for an app header. The main segment opens the post
 * templates; the dropdown lists the same templates and jumps straight into one.
 * All but the photo deep-link via `?start=`; the photo is handled here because
 * opening a file dialog needs the click's user gesture, which a fresh page load
 * lacks.
 *
 * `audience` pre-sets where the new entry goes: "family" (from the Family app)
 * or "personal" (from the Journal app). It's threaded into the editor via
 * `?audience=` and force-set as the new entry's visibility for the non-question
 * starts; the audience control there can still change it before you commit.
 */
export function JournalNewButton({
  audience,
}: {
  audience: "personal" | "family";
}) {
  const router = useRouter();
  const pathname = usePathname();
  const fileInputRef = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);

  // The editor reads "private"/"family" (the visibility values); "personal" is
  // just the user-facing name for the private journal.
  const visibility = audience === "family" ? "family" : "private";
  const q = `audience=${visibility}`;

  // Redundant while you're already starting an entry — hide it on the editor.
  if (pathname === "/journal/new") return null;

  async function handlePhotoFiles(files: FileList | null) {
    const file = files?.[0];
    if (!file || busy) return;
    if (!detectMediaType(file) || file.size > MAX_UPLOAD_BYTES) return;

    setBusy(true);
    try {
      const entry = await getOrCreateTodayEntry();
      await uploadJournalMedia(entry.id, file);
      await startFreeformEntry(entry.id, visibility);
      router.push(`/journal/new?${q}`);
    } catch {
      setBusy(false);
    }
  }

  return (
    <div className="inline-flex items-center rounded-md border bg-background">
      <Link
        href={`/journal/new?${q}`}
        className="inline-flex h-8 items-center gap-1 rounded-l-md pl-2 pr-2.5 font-serif text-sm text-muted-foreground transition-colors hover:bg-accent hover:text-foreground"
      >
        <Plus className="size-4" />
        New
      </Link>
      <DropdownMenu>
        <DropdownMenuTrigger
          render={
            <button
              type="button"
              aria-label="Choose a kind of post"
              className="inline-flex h-8 items-center rounded-r-md border-l px-1.5 text-muted-foreground transition-colors hover:bg-accent hover:text-foreground"
            />
          }
        >
          <ChevronDown className="size-4" />
        </DropdownMenuTrigger>
        <DropdownMenuContent align="start" className="w-44 font-serif">
          {POST_TEMPLATES.map(({ id, label, icon: Icon }) => (
            <DropdownMenuItem
              key={id}
              onClick={() =>
                id === "photo"
                  ? fileInputRef.current?.click()
                  : router.push(`/journal/new?${q}&start=${id}`)
              }
            >
              {id === "photo" && busy ? (
                <Loader2 className="animate-spin" />
              ) : (
                <Icon />
              )}
              {label}
            </DropdownMenuItem>
          ))}
        </DropdownMenuContent>
      </DropdownMenu>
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
    </div>
  );
}
