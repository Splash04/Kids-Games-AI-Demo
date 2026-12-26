import { assertEquals } from "@std/assert";
import { getApiTestConfig } from "./integration_env.ts";

Deno.test("integration: submit consented feedback idempotently and delete it", async () => {
  const { baseUrl, headers } = await getApiTestConfig();
  const feedbackId = crypto.randomUUID();
  const payload = {
    feedbackId,
    feedbackType: "general",
    title: "Integration smoke check",
    message: "Synthetic feedback payload cleaned up immediately.",
    consent: true,
    appVersion: "1.0.0",
    osVersion: "iOS 18.2",
  };

  try {
    const first = await fetch(`${baseUrl}/functions/v1/feedback`, {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    assertEquals(first.status, 202);
    assertEquals(await first.json(), { accepted: true });

    const retry = await fetch(`${baseUrl}/functions/v1/feedback`, {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    assertEquals(retry.status, 202);
    assertEquals(await retry.json(), { accepted: true });
  } finally {
    const del = await fetch(
      `${baseUrl}/functions/v1/feedback/${encodeURIComponent(feedbackId)}`,
      {
        method: "DELETE",
        headers,
      },
    );
    assertEquals(del.status, 200);
    assertEquals(await del.json(), { deleted: true });
  }
});
