import { assertEquals } from "@std/assert";
import { getApiTestConfig } from "./integration_env.ts";

Deno.test("integration: GET /health matches contract example", async () => {
  const { baseUrl, headers } = await getApiTestConfig();
  const res = await fetch(`${baseUrl}/functions/v1/health`, { headers });
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    status: "ok",
    db: "ok",
    version: "1.0.0",
  });
});

Deno.test("integration: GET /config matches contract example", async () => {
  const { baseUrl, headers } = await getApiTestConfig();
  const res = await fetch(
    `${baseUrl}/functions/v1/config?platform=ios&appVersion=1.2.0`,
    { headers },
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    minimumSupportedVersion: "1.0.0",
    ttlSeconds: 3600,
    features: { contentPacks: true, parentInsights: true },
    games: { find_a_pair: { enabled: true }, bubbleGarden: { enabled: true } },
  });
});

Deno.test("integration: GET /config rejects unknown query param", async () => {
  const { baseUrl, headers } = await getApiTestConfig();
  const res = await fetch(
    `${baseUrl}/functions/v1/config?platform=ios&appVersion=1.2.0&unknown=1`,
    { headers },
  );
  assertEquals(res.status, 400);
  assertEquals((await res.json()).error.code, "invalid_request");
});
