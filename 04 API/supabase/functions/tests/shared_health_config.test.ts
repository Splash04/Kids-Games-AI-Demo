import { assertEquals, assertThrows } from "@std/assert";
import {
  loadApiVersion,
  loadDbEnv,
  loadEntitlementEnv,
  loadInsightsEnv,
  loadSigningKey,
} from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import { type Logger, subpathOf } from "../_shared/http.ts";
import { parseJsonObject, parseQuery } from "../_shared/validate.ts";
import { handleHealth } from "../health/index.ts";
import { assembleRemoteConfig, handleConfig } from "../config/index.ts";

function memoryLogger(): { logger: Logger; lines: string[] } {
  const lines: string[] = [];
  return {
    lines,
    logger: {
      info: (msg) => lines.push(msg),
      error: (msg) => lines.push(msg),
    },
  };
}

function mapEnv(values: Record<string, string | undefined>) {
  return { get: (key: string) => values[key] };
}

Deno.test("health: returns ok when db responds", async () => {
  const { logger, lines } = memoryLogger();
  const req = new Request("http://localhost/health", {
    headers: {
      authorization: "Bearer super-secret-token",
      "x-device-id": "should-never-be-logged",
    },
  });
  const res = await handleHealth(req, {
    pingDb: () => Promise.resolve(true),
    version: "1.0.0",
    logger,
    nowMs: () => 10,
  });

  assertEquals(res.status, 200);
  assertEquals(await res.json(), { status: "ok", db: "ok", version: "1.0.0" });
  assertEquals(lines.length, 1);

  const parsed = JSON.parse(lines[0]);
  assertEquals(Object.keys(parsed).sort(), ["durationMs", "route", "status"]);
  assertEquals(parsed.route, "GET /health");
  assertEquals(parsed.status, 200);
  assertEquals(lines[0].includes("super-secret-token"), false);
  assertEquals(lines[0].includes("should-never-be-logged"), false);
});

Deno.test("health: returns 200 with db down when ping fails or throws", async () => {
  const { logger } = memoryLogger();
  const resFalse = await handleHealth(new Request("http://localhost/health"), {
    pingDb: () => Promise.resolve(false),
    version: "1.0.0",
    logger,
  });
  assertEquals(resFalse.status, 200);
  assertEquals(await resFalse.json(), {
    status: "ok",
    db: "down",
    version: "1.0.0",
  });

  const resThrow = await handleHealth(new Request("http://localhost/health"), {
    pingDb: () => Promise.reject(new Error("boom")),
    version: "1.0.0",
    logger,
  });
  assertEquals(resThrow.status, 200);
  assertEquals(await resThrow.json(), {
    status: "ok",
    db: "down",
    version: "1.0.0",
  });
});

Deno.test("health: rejects unknown query param and wrong method", async () => {
  const { logger, lines } = memoryLogger();
  const badQuery = await handleHealth(
    new Request("http://localhost/health?secret=xyz"),
    { pingDb: () => Promise.resolve(true), version: "1.0.0", logger },
  );
  assertEquals(badQuery.status, 400);
  assertEquals((await badQuery.json()).error.code, "invalid_request");
  assertEquals(lines[0].includes("secret"), false);
  assertEquals(lines[0].includes("xyz"), false);

  const badMethod = await handleHealth(
    new Request("http://localhost/health", {
      method: "POST",
      body: JSON.stringify({ childName: "SECRET_BODY_VALUE" }),
      headers: { "content-type": "application/json" },
    }),
    { pingDb: () => Promise.resolve(true), version: "1.0.0", logger },
  );
  assertEquals(badMethod.status, 405);
  assertEquals((await badMethod.json()).error.code, "method_not_allowed");
  assertEquals(lines[1].includes("SECRET_BODY_VALUE"), false);
  assertEquals(lines[1].includes("childName"), false);
});

Deno.test("config: returns assembled config with defaults and db overrides", async () => {
  const { logger, lines } = memoryLogger();
  const req = new Request(
    "http://localhost/config?platform=ios&appVersion=1.2.0",
    { headers: { authorization: "Bearer anon-secret-value" } },
  );
  const res = await handleConfig(req, {
    fetchRows: () =>
      Promise.resolve([
        { key: "minimum_supported_version", value: "1.1.0" },
        { key: "ttl_seconds", value: 1800 },
        { key: "features", value: { contentPacks: false } },
        { key: "games", value: { find_a_pair: { enabled: true } } },
      ]),
    logger,
  });

  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    minimumSupportedVersion: "1.1.0",
    ttlSeconds: 1800,
    features: { contentPacks: false, parentInsights: true },
    games: { find_a_pair: { enabled: true } },
  });

  const logEntry = JSON.parse(lines[0]);
  assertEquals(Object.keys(logEntry).sort(), ["durationMs", "route", "status"]);
  assertEquals(logEntry.route, "GET /config");
  assertEquals(lines[0].includes("anon-secret-value"), false);
  assertEquals(lines[0].includes("1.2.0"), false);
});

Deno.test("config: ignores invalid rows and falls back to defaults", () => {
  const cfg = assembleRemoteConfig([
    { key: "minimum_supported_version", value: "not-semver" },
    { key: "ttl_seconds", value: 10 },
    { key: "features", value: { contentPacks: "yes" } },
    { key: "games", value: { find_a_pair: { enabled: "maybe" } } },
  ]);
  assertEquals(cfg, {
    minimumSupportedVersion: "1.0.0",
    ttlSeconds: 3600,
    features: { contentPacks: true, parentInsights: true },
    games: { find_a_pair: { enabled: true }, bubbleGarden: { enabled: true } },
  });
});

Deno.test("config: rejects unknown query param, invalid platform/semver, wrong method", async () => {
  const { logger } = memoryLogger();
  const deps = { fetchRows: () => Promise.resolve([]), logger };

  for (
    const url of [
      "http://localhost/config?platform=ios&appVersion=1.2.0&extra=1",
      "http://localhost/config?platform=android&appVersion=1.2.0",
      "http://localhost/config?platform=ios&appVersion=1.2",
      "http://localhost/config?platform=ios",
      "http://localhost/config?platform=ios&platform=ios&appVersion=1.2.0",
    ]
  ) {
    const res = await handleConfig(new Request(url), deps);
    assertEquals(res.status, 400, url);
    assertEquals((await res.json()).error.code, "invalid_request");
  }

  const badMethod = await handleConfig(
    new Request("http://localhost/config?platform=ios&appVersion=1.2.0", {
      method: "POST",
    }),
    deps,
  );
  assertEquals(badMethod.status, 405);
  assertEquals((await badMethod.json()).error.code, "method_not_allowed");
});

Deno.test("shared env: validates required vars and fails closed", () => {
  assertThrows(() => loadDbEnv(mapEnv({})));
  assertEquals(
    loadDbEnv(
      mapEnv({
        SUPABASE_URL: "http://127.0.0.1:54321",
        SUPABASE_SERVICE_ROLE_KEY: "test-key",
      }),
    ),
    {
      supabaseUrl: "http://127.0.0.1:54321",
      supabaseServiceRoleKey: "test-key",
    },
  );
  assertEquals(loadApiVersion(mapEnv({})), "1.0.0");
  assertThrows(() => loadApiVersion(mapEnv({ API_VERSION: "bad" })));
  assertThrows(() =>
    loadEntitlementEnv(
      mapEnv({
        APP_ENV: "local",
        ENTITLEMENT_VERIFIER: "appstore",
        ENTITLEMENT_SIGNING_KEY: "k",
      }),
    )
  );
  assertThrows(() =>
    loadEntitlementEnv(
      mapEnv({ APP_ENV: "local", ENTITLEMENT_SIGNING_KEY: "k" }),
    )
  );
  // Mock verifier fails closed unless APP_ENV is local or dev.
  assertThrows(() =>
    loadEntitlementEnv(
      mapEnv({
        ENTITLEMENT_VERIFIER: "mock",
        ENTITLEMENT_SIGNING_KEY: "a".repeat(32),
      }),
    )
  );
  assertThrows(() =>
    loadEntitlementEnv(
      mapEnv({
        APP_ENV: "production",
        ENTITLEMENT_VERIFIER: "mock",
        ENTITLEMENT_SIGNING_KEY: "a".repeat(32),
      }),
    )
  );
  assertEquals(
    loadEntitlementEnv(
      mapEnv({
        APP_ENV: "local",
        ENTITLEMENT_VERIFIER: "mock",
        ENTITLEMENT_SIGNING_KEY: "signing-secret",
      }),
    ),
    { verifier: "mock", signingKey: "signing-secret" },
  );
  assertEquals(
    loadEntitlementEnv(
      mapEnv({
        APP_ENV: "DEV",
        ENTITLEMENT_VERIFIER: "mock",
        ENTITLEMENT_SIGNING_KEY: "signing-secret",
      }),
    ),
    { verifier: "mock", signingKey: "signing-secret" },
  );
  // Hosted environments require at least 32 UTF-8 bytes for ENTITLEMENT_SIGNING_KEY.
  assertThrows(() =>
    loadSigningKey(mapEnv({ ENTITLEMENT_SIGNING_KEY: "too-short" }))
  );
  assertThrows(() =>
    loadSigningKey(
      mapEnv({
        APP_ENV: "production",
        ENTITLEMENT_SIGNING_KEY: "x".repeat(31),
      }),
    )
  );
  assertEquals(
    loadSigningKey(
      mapEnv({
        APP_ENV: "production",
        ENTITLEMENT_SIGNING_KEY: "x".repeat(32),
      }),
    ),
    "x".repeat(32),
  );
  assertEquals(
    loadSigningKey(mapEnv({ ENTITLEMENT_SIGNING_KEY: "é".repeat(16) })),
    "é".repeat(16),
  );
  assertEquals(loadInsightsEnv(mapEnv({})), {
    minCohort: 20,
    top1MinCohort: 100,
  });
  assertThrows(() =>
    loadInsightsEnv(
      mapEnv({ INSIGHTS_MIN_COHORT: "50", INSIGHTS_TOP1_MIN_COHORT: "40" }),
    )
  );
});

Deno.test("shared validate and subpath helpers", async () => {
  assertEquals(
    subpathOf(new URL("http://x/functions/v1/health"), "health"),
    "",
  );
  assertEquals(
    subpathOf(new URL("http://x/packs/starter/download"), "packs"),
    "/starter/download",
  );
  assertEquals(
    subpathOf(new URL("http://x/functions/v1/insights/band/"), "insights"),
    "/band",
  );
  assertEquals(
    subpathOf(new URL("http://x/insights//band"), "insights"),
    "/band",
  );

  assertThrows(
    () => parseQuery(new URL("http://x?a=1&b=2"), ["a"]),
    ApiError,
  );

  const ok = await parseJsonObject(
    new Request("http://x", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    }),
    ["version"],
  );
  assertEquals(ok, { version: 1 });

  const okWithCharset = await parseJsonObject(
    new Request("http://x", {
      method: "POST",
      headers: { "content-type": "Application/JSON; charset=utf-8" },
      body: JSON.stringify({ version: 1 }),
    }),
    ["version"],
  );
  assertEquals(okWithCharset, { version: 1 });

  for (
    const badContentType of [
      "",
      "text/plain; application/json",
      "application/json-patch+json",
      "application/vnd.api+json",
    ]
  ) {
    let ctErr: unknown;
    try {
      await parseJsonObject(
        new Request("http://x", {
          method: "POST",
          headers: { "content-type": badContentType },
          body: JSON.stringify({ version: 1 }),
        }),
        ["version"],
      );
    } catch (err) {
      ctErr = err;
    }
    assertEquals(
      ctErr instanceof ApiError && ctErr.code,
      "invalid_request",
      badContentType || "<empty>",
    );
  }

  let caught: unknown;
  try {
    await parseJsonObject(
      new Request("http://x", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ version: 1, extra: true }),
      }),
      ["version"],
    );
  } catch (err) {
    caught = err;
  }
  assertEquals(caught instanceof ApiError && caught.code, "invalid_request");
});
