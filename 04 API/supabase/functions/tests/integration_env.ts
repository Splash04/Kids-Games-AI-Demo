export interface ApiTestConfig {
  baseUrl: string;
  headers: Record<string, string>;
}

/**
 * Loads the local Supabase URL and publishable/anon key from environment variables.
 * Never prints key values.
 */
export function getApiTestConfig(): Promise<ApiTestConfig> {
  const baseUrl = (Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321")
    .replace(/\/+$/, "");
  const anonKey = Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    Deno.env.get("SUPABASE_ANON_KEY") ?? "";

  if (!anonKey) {
    throw new Error(
      "Set SUPABASE_PUBLISHABLE_KEY (or SUPABASE_ANON_KEY) to run API integration tests.",
    );
  }

  return Promise.resolve({
    baseUrl,
    headers: {
      apikey: anonKey,
      authorization: `Bearer ${anonKey}`,
    },
  });
}

function isLoopbackUrl(rawUrl: string): boolean {
  try {
    const { hostname } = new URL(rawUrl);
    return hostname === "127.0.0.1" || hostname === "localhost" ||
      hostname === "[::1]";
  } catch {
    return false;
  }
}

/**
 * Deletes rows written by an integration test run using the local service-role key,
 * keeping repeated pgTAP seeded-count checks idempotent. Only runs against loopback URLs.
 */
export async function cleanupInsightNonce(
  baseUrl: string,
  nonce: string,
): Promise<void> {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!serviceKey || !isLoopbackUrl(baseUrl)) {
    return;
  }
  const res = await fetch(
    `${baseUrl}/rest/v1/insight_submissions?nonce=eq.${
      encodeURIComponent(nonce)
    }`,
    {
      method: "DELETE",
      headers: {
        apikey: serviceKey,
        authorization: `Bearer ${serviceKey}`,
      },
    },
  );
  await res.body?.cancel();
  if (!res.ok) {
    throw new Error(
      `Failed to clean up synthetic insight nonce (HTTP ${res.status}).`,
    );
  }
}
