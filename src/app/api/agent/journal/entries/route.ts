// Agent API: post to a family member's journal. Bearer-authenticated (see
// @/lib/agent/auth). Write-only on purpose: the journal is private, so nothing
// here reads an entry back. Posts always land private; sharing one with the
// family is the writer's own call, made in the app.

import { NextResponse, type NextRequest } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { agentAuthorized, agentUnauthorized } from "@/lib/agent/auth";
import { FAMILY_TZ } from "@/lib/calendar/drive-time";
import { localDate } from "@/lib/date-utils";
import { fetchLinkPreview } from "@/lib/journal/link-preview";
import { parseLinkUrl } from "@/lib/journal/link-url";

export const dynamic = "force-dynamic";

function badRequest(error: string): Response {
  return NextResponse.json({ error }, { status: 400 });
}

/** Body: { member_email, title, body, summary } for a written post, or
 * { member_email, url, note? } for a link. */
export async function POST(req: NextRequest) {
  if (!agentAuthorized(req)) return agentUnauthorized();

  let input: Record<string, unknown>;
  try {
    input = await req.json();
  } catch {
    return badRequest("Invalid JSON");
  }
  const text = (key: string) => {
    const value = input?.[key];
    return typeof value === "string" ? value.trim() : "";
  };

  const email = text("member_email").toLowerCase();
  if (!email) return badRequest("member_email is required.");
  const isLink = input.url !== undefined;
  const url = parseLinkUrl(text("url"));
  if (isLink && !url) return badRequest("url must be an http or https link.");
  if (!isLink && !(text("title") && text("body") && text("summary"))) {
    return badRequest("title, body and summary are required.");
  }

  const admin = createAdminClient();
  const { data: member, error: memberError } = await admin
    .from("family_members")
    .select("user_id")
    .eq("email", email)
    .maybeSingle();
  if (memberError) {
    return NextResponse.json({ error: memberError.message }, { status: 500 });
  }
  if (!member) return badRequest(`No family member with email ${email}.`);
  if (!member.user_id) {
    return badRequest(`${email} hasn't signed in to Family HQ yet, so they have no journal.`);
  }

  const now = new Date();
  const base = {
    user_id: member.user_id as string,
    entry_date: localDate(now, FAMILY_TZ),
    visibility: "private",
    status: "closed",
    closed_at: now.toISOString(),
  };

  let row: Record<string, unknown>;
  if (url) {
    const { title, preview } = await fetchLinkPreview(url);
    row = {
      ...base,
      entry_type: "link",
      title,
      link_url: url,
      link_note: text("note") || null,
      link_preview: preview,
    };
  } else {
    row = {
      ...base,
      entry_type: "standard",
      title: text("title"),
      summary: text("summary"),
      freeform_started_at: now.toISOString(),
    };
  }

  const { data: entry, error } = await admin
    .from("journal_entries")
    .insert(row)
    .select("id, title, entry_date")
    .single();
  if (error || !entry) {
    return NextResponse.json(
      { error: error?.message ?? "Couldn't post to the journal." },
      { status: 500 },
    );
  }

  if (!url) {
    const { error: messageError } = await admin.from("journal_messages").insert({
      entry_id: entry.id,
      user_id: base.user_id,
      role: "user",
      content: text("body"),
    });
    if (messageError) {
      // Don't leave an empty post behind.
      await admin.from("journal_entries").delete().eq("id", entry.id);
      return NextResponse.json({ error: messageError.message }, { status: 500 });
    }
  }

  return NextResponse.json(
    {
      ok: true,
      id: entry.id,
      title: entry.title,
      entry_date: entry.entry_date,
      url: new URL(`/journal/${entry.id}`, req.url).href,
    },
    { status: 201 },
  );
}
