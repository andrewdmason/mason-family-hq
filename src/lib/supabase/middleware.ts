import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { supabaseUrl, supabaseAnonKey } from "./config";
import {
  READER_PLACE_COOKIE,
  readerPlaceForPath,
  serializeReaderPlace,
} from "@/lib/reading/last-place";

export async function updateSession(request: NextRequest) {
  let supabaseResponse = NextResponse.next({
    request,
  });

  const supabase = createServerClient(supabaseUrl, supabaseAnonKey,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) =>
            request.cookies.set(name, value)
          );
          supabaseResponse = NextResponse.next({
            request,
          });
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options)
          );
        },
      },
    }
  );

  // getClaims() verifies the JWT locally via the Web Crypto API + a cached JWKS
  // when the project uses asymmetric signing keys (the default for new Supabase
  // projects), so the auth gate no longer pays a network round-trip to the auth
  // server on every request — that round-trip ran before any byte could stream,
  // so it was pure latency on every page load. It still refreshes the session and
  // writes refreshed cookies via the setAll callback above, exactly like
  // getUser() did. With symmetric (legacy) keys it transparently falls back to a
  // getUser() call, so this is never slower than before. `sub` is the user id.
  const { data: claimsData } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub ?? null;

  if (
    !userId &&
    !request.nextUrl.pathname.startsWith("/login") &&
    !request.nextUrl.pathname.startsWith("/auth") &&
    // The family-status feed is intentionally public (no login) so the family
    // assistant can read it on a schedule — see src/app/family-status/route.ts.
    !request.nextUrl.pathname.startsWith("/family-status") &&
    // The cron sync endpoint authenticates itself with a bearer secret (it's
    // called by pg_cron, which has no session) — see
    // src/app/api/cron/calendar-sync/route.ts.
    !request.nextUrl.pathname.startsWith("/api/cron") &&
    // The todo ingest endpoint authenticates with a personal API token (it's
    // called by the Apple Reminders Shortcut and Raycast, which have no
    // session) — see src/app/api/todo/ingest/route.ts.
    !request.nextUrl.pathname.startsWith("/api/todo/ingest") &&
    // The reading ingest endpoint authenticates with a personal API token (it's
    // called by the Chrome article-capture extension, which has no session) —
    // see src/app/api/reading/ingest/route.ts.
    !request.nextUrl.pathname.startsWith("/api/reading/ingest") &&
    // The agent API authenticates with a bearer secret (it's called by the
    // family assistant, which has no session) — see src/lib/agent/auth.ts.
    !request.nextUrl.pathname.startsWith("/api/agent") &&
    // The practice-session result callback authenticates with WORKER_SECRET
    // (it's POSTed by the Modal alignment worker, which has no session) — see
    // src/app/practice/session/api/callback/route.ts.
    !request.nextUrl.pathname.startsWith("/practice/session/api/callback") &&
    // Same for the baseball clips worker's callback — see
    // src/app/(clips)/clips/api/callback/route.ts.
    !request.nextUrl.pathname.startsWith("/clips/api/callback") &&
    // The Clips Camera app's watch-only mode (no one signed in) authenticates
    // with the viewer key it's built with — see
    // src/app/(clips)/clips/api/viewer/route.ts.
    !request.nextUrl.pathname.startsWith("/clips/api/viewer") &&
    // The Clips Camera app asks for ball-trail traces with its Supabase access
    // token (a bearer header, no cookies), which the route validates itself —
    // see src/app/(clips)/clips/api/trace/route.ts.
    !request.nextUrl.pathname.startsWith("/clips/api/trace") &&
    // The Clips Camera iPhone app's install page is shareable without an
    // account; the app it installs only runs on registered iPhones.
    !request.nextUrl.pathname.startsWith("/clips/install") &&
    // Same for the other family iPhone apps' install pages — see
    // src/app/install/[app]/page.tsx.
    !request.nextUrl.pathname.startsWith("/install/") &&
    // Book conversion asked for by the Reader iOS app's Share extension, with
    // its access token as a bearer header (no cookies), which the route
    // validates itself — see src/lib/reading/bearer-scope.ts.
    !(
      request.nextUrl.pathname === "/reader/api/convert" &&
      request.headers.get("authorization")?.startsWith("Bearer ")
    ) &&
    // The Tuttles iPhone app's chat turns carry its access token as a bearer
    // header (no cookies), which the route validates itself — see
    // src/app/(tuttles)/tuttles/api/chat/route.ts.
    !(
      request.nextUrl.pathname.startsWith("/tuttles/api/") &&
      request.headers.get("authorization")?.startsWith("Bearer ")
    ) &&
    // Likewise the Workouts iPhone app, opening a calendar workout — see
    // src/lib/workouts/phone.ts.
    !(
      request.nextUrl.pathname.startsWith("/workouts/api/") &&
      request.headers.get("authorization")?.startsWith("Bearer ")
    ) &&
    // And the Calendar iPhone app's changes — see
    // src/app/(calendar)/calendar/api/[action]/route.ts.
    !(
      request.nextUrl.pathname.startsWith("/calendar/api/") &&
      request.headers.get("authorization")?.startsWith("Bearer ")
    ) &&
    // And the Journal app, whose routes check the token in withCaller — see
    // src/lib/supabase/caller.ts.
    !(
      request.nextUrl.pathname.startsWith("/journal/api/") &&
      request.headers.get("authorization")?.startsWith("Bearer ")
    )
  ) {
    const url = request.nextUrl.clone();
    url.pathname = "/login";
    return NextResponse.redirect(url);
  }

  if (userId && request.nextUrl.pathname.startsWith("/login")) {
    // getClaims() above only proves the JWT is locally valid — the server-side
    // session can be dead (local Supabase reset, revoked session), and a user
    // in that state MUST be able to reach /login to re-authenticate, or they
    // are trapped: every page's own getUser() fails while this bounce keeps
    // turning them away. Verify with the auth server before bouncing; the
    // network call runs only on /login requests, so the every-request fast
    // path stays offline.
    const {
      data: { user },
    } = await supabase.auth.getUser();
    if (user) {
      const url = request.nextUrl.clone();
      url.pathname = "/home";
      return NextResponse.redirect(url);
    }
  }

  // Three role-gated apps: the practice book is owner-only, Reader is the
  // parents' e-reader (the kids' reading lives in Bookshelf, which is open to
  // everyone), and the website's Tuttles is where parents read the kids' tutor
  // chats (the kids use the iPhone app, whose chat route is bearer-only). Resolve the role from the membership table (authoritative, and
  // both are low-traffic so the extra lookup is negligible). RLS scopes the
  // read to the caller's own row.
  const gated = userId
    ? (["/practice", "/reader", "/tuttles"] as const).find((prefix) =>
        request.nextUrl.pathname.startsWith(prefix)
      )
    : undefined;
  if (gated) {
    const { data: membership } = await supabase
      .from("family_members")
      .select("role")
      .eq("user_id", userId)
      .maybeSingle();
    const allowed =
      gated === "/practice"
        ? membership?.role === "owner"
        : membership?.role === "owner" || membership?.role === "parent";
    if (!allowed) {
      const url = request.nextUrl.clone();
      // Send kids to their own reading rather than a bare dashboard.
      url.pathname = gated === "/reader" ? "/books" : "/home";
      return NextResponse.redirect(url);
    }
  }

  // Remember which Reader screen you're on, so opening /reader returns you to
  // it. This is the only hook that can write a cookie on a plain navigation.
  //
  // Prefetches are excluded: Next fetches <Link> targets ahead of the click, so
  // counting them would move your place to a book you merely hovered over.
  // Real client-side navigations send `RSC` but not `Next-Router-Prefetch`.
  if (
    userId &&
    request.method === "GET" &&
    !request.headers.has("Next-Router-Prefetch") &&
    // The Reader iOS app storing a book's page for offline (public/sw.js
    // keepPages), not you opening it.
    !request.headers.has("X-Reader-Keep")
  ) {
    const place = readerPlaceForPath(request.nextUrl.pathname);
    if (place) {
      supabaseResponse.cookies.set(
        READER_PLACE_COOKIE,
        serializeReaderPlace(place),
        {
          httpOnly: true,
          sameSite: "lax",
          secure: process.env.NODE_ENV === "production",
          path: "/reader",
          maxAge: 60 * 60 * 24 * 365,
        }
      );
    }
  }

  return supabaseResponse;
}
