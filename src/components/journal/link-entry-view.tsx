"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { MoreHorizontal, Pencil, Trash2 } from "lucide-react";
import { deleteEntry, updateLinkEntry } from "@/app/(journal)/journal/actions";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { LinkEmbed } from "@/components/journal/link-embed";
import { LinkForm } from "@/components/journal/link-form";
import { PostBody } from "@/components/journal/post-body";
import { ReadOnlyEntryMenu } from "@/components/journal/read-only-entry-menu";
import type { JournalLinkPreview } from "@/lib/types";

export function LinkEntryView({
  entryId,
  url,
  title,
  note,
  preview,
  readOnly = false,
  afterTitle = null,
  menuActions = null,
}: {
  entryId: string;
  url: string;
  title: string | null;
  note: string | null;
  preview: JournalLinkPreview | null;
  /** A family member viewing someone else's shared link: no edit/delete. */
  readOnly?: boolean;
  afterTitle?: React.ReactNode;
  menuActions?: React.ReactNode;
}) {
  const router = useRouter();
  const [editing, setEditing] = useState(false);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [isDeleting, startDelete] = useTransition();

  if (editing) {
    return (
      <div className="mt-6">
        <LinkForm
          initialUrl={url}
          initialNote={note ?? ""}
          submitLabel="save"
          onSubmit={async (nextUrl, nextNote) => {
            await updateLinkEntry(entryId, nextUrl, nextNote);
            setEditing(false);
            router.refresh();
          }}
          onCancel={() => setEditing(false)}
        />
      </div>
    );
  }

  return (
    <div className="mt-6">
      <div className="group/title flex items-start gap-2">
        <div className="min-w-0 flex-1">
          {note && (
            <PostBody
              content={note}
              className="mb-6 font-serif text-lg leading-relaxed text-foreground"
            />
          )}
          <LinkEmbed key={url} url={url} title={title} preview={preview} />
        </div>
        {readOnly ? (
          <ReadOnlyEntryMenu actions={menuActions} />
        ) : (
          <DropdownMenu>
            <DropdownMenuTrigger
              aria-label="Link options"
              className="mt-1.5 rounded-md p-1 text-muted-foreground opacity-0 transition-opacity hover:bg-accent hover:text-foreground focus-visible:opacity-100 group-hover/title:opacity-100 data-[popup-open]:opacity-100"
            >
              <MoreHorizontal className="size-4" />
            </DropdownMenuTrigger>
            <DropdownMenuContent align="end" className="w-auto min-w-44">
              {menuActions}
              <DropdownMenuItem onClick={() => setEditing(true)}>
                <Pencil />
                Edit link
              </DropdownMenuItem>
              <DropdownMenuItem
                variant="destructive"
                onClick={() => setConfirmOpen(true)}
              >
                <Trash2 />
                Delete post
              </DropdownMenuItem>
            </DropdownMenuContent>
          </DropdownMenu>
        )}
      </div>

      {afterTitle}

      <Dialog open={confirmOpen} onOpenChange={setConfirmOpen}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Delete this post?</DialogTitle>
            <DialogDescription>
              This permanently deletes the post. This can&apos;t be undone.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button
              variant="outline"
              onClick={() => setConfirmOpen(false)}
              disabled={isDeleting}
            >
              Cancel
            </Button>
            <Button
              variant="destructive"
              disabled={isDeleting}
              onClick={() =>
                startDelete(async () => {
                  await deleteEntry(entryId);
                })
              }
            >
              {isDeleting ? "Deleting…" : "Delete"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
