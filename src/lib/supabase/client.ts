import { createBrowserClient } from "@supabase/ssr";
import { BROWSER_FETCH_MS, timeoutFetch } from "./timeout-fetch";

export function createClient() {
  return createBrowserClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, {
    global: { fetch: timeoutFetch(BROWSER_FETCH_MS) },
  });
}
