import {
  Camera,
  FileText,
  Link2,
  MessageCircleQuestion,
  MessageSquareQuote,
  PencilLine,
  type LucideIcon,
} from "lucide-react";

export type PostTemplateId =
  | "freeform"
  | "photo"
  | "question"
  | "quote"
  | "link"
  | "recap";

export type PostTemplate = {
  id: PostTemplateId;
  label: string;
  hint: string;
  icon: LucideIcon;
  /** The icon chip's color. */
  tint: string;
};

/**
 * The kinds of post you can start, in the order they're offered. No template is
 * the default: answering a question is one of them, alongside the rest.
 */
export const POST_TEMPLATES: PostTemplate[] = [
  {
    id: "freeform",
    label: "Text",
    hint: "Your own words",
    icon: PencilLine,
    tint: "bg-slate-500/10 text-slate-700 dark:text-slate-300",
  },
  {
    id: "photo",
    label: "Photo",
    hint: "Or a video",
    icon: Camera,
    tint: "bg-rose-500/10 text-rose-700 dark:text-rose-300",
  },
  {
    id: "question",
    label: "Question",
    hint: "Pick one to answer",
    icon: MessageCircleQuestion,
    tint: "bg-violet-500/10 text-violet-700 dark:text-violet-300",
  },
  {
    id: "quote",
    label: "Quote",
    hint: "Something said or read",
    icon: MessageSquareQuote,
    tint: "bg-amber-500/10 text-amber-700 dark:text-amber-300",
  },
  {
    id: "link",
    label: "Link",
    hint: "With a note",
    icon: Link2,
    tint: "bg-emerald-500/10 text-emerald-700 dark:text-emerald-300",
  },
  {
    id: "recap",
    label: "Chatbot recap",
    hint: "Paste your month",
    icon: FileText,
    tint: "bg-sky-500/10 text-sky-700 dark:text-sky-300",
  },
];

/** The templates a URL can open (`/journal/new?start=…`). A photo can't be one:
 * its file dialog needs a click on the page that opens it. */
export type PostStart = Exclude<PostTemplateId, "photo">;

export function parsePostStart(value: string | null): PostStart | null {
  const template = POST_TEMPLATES.find((t) => t.id === value);
  return template && template.id !== "photo" ? template.id : null;
}
