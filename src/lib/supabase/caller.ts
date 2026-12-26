import "server-only";
import { AsyncLocalStorage } from "node:async_hooks";
import type { SupabaseClient } from "@supabase/supabase-js";
import { phoneMember } from "@/lib/workouts/phone";

/**
 * The website's journal code asks "who is this?" through the session cookies.
 * The native Journal app has no cookies: it sends its Supabase access token as a
 * bearer. A route wrapped in `withCaller` answers both, by making createClient()
 * and requireUserId() act as the token's member for the length of the request, so
 * the app runs the very same functions the website does.
 *
 * Only wrapped routes look at the token. Everywhere else a bearer means whatever
 * that route says it means (a cron secret, the agent key).
 */
type Caller = { userId: string; client: SupabaseClient };

const store = new AsyncLocalStorage<Caller>();

/** The member a bearer token belongs to, inside a `withCaller` route. */
export function bearerCaller(): Caller | undefined {
  return store.getStore();
}

export function withCaller<Args extends unknown[]>(
  handler: (request: Request, ...args: Args) => Promise<Response>
): (request: Request, ...args: Args) => Promise<Response> {
  return async (request, ...args) => {
    if (!/^Bearer\s/i.test(request.headers.get("authorization") ?? "")) {
      return handler(request, ...args);
    }
    const phone = await phoneMember(request);
    if (!phone) return Response.json({ error: "unauthorized" }, { status: 401 });
    return store.run({ userId: phone.userId, client: phone.member }, () =>
      handler(request, ...args)
    );
  };
}
