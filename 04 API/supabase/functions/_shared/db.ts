import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import type { Database } from "./database.gen.ts";
import type { DbEnv } from "./env.ts";

export type DbClient = SupabaseClient<Database>;

export function createServiceClient(env: DbEnv): DbClient {
  return createClient<Database>(env.supabaseUrl, env.supabaseServiceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}
