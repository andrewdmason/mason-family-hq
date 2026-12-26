import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { supabaseUrl, supabaseAnonKey } from "./config";
import { bearerCaller } from "./caller";

export async function createClient() {
  // The native Journal app, which has a token and no cookies.
  const caller = bearerCaller();
  if (caller) return caller.client;

  const cookieStore = await cookies();

  return createServerClient(supabaseUrl, supabaseAnonKey,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options)
            );
          } catch {
            // The `setAll` method is called from a Server Component where
            // cookies can't be set. This can be ignored if middleware
            // refreshes user sessions.
          }
        },
      },
    }
  );
}
