import { assertEquals } from "@std/assert";
import { isoWeekOf } from "../insights/index.ts";
import { cleanupInsightNonce, getApiTestConfig } from "./integration_env.ts";

Deno.test("integration: submit insights idempotently and query cohort band", async () => {
  const { baseUrl, headers } = await getApiTestConfig();
  const week = isoWeekOf(new Date());
  const nonce = crypto.randomUUID();
  const payload = {
    week,
    items: [
      { metric: "activeDays", bin: "3-4" },
      { metric: "findAPairLevels", bin: "3-5" },
    ],
    nonce,
  };

  try {
    const first = await fetch(`${baseUrl}/functions/v1/insights`, {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    assertEquals(first.status, 202);
    assertEquals(await first.json(), { accepted: true });

    const retry = await fetch(`${baseUrl}/functions/v1/insights`, {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    assertEquals(retry.status, 202);
    assertEquals(await retry.json(), { accepted: true });

    const bandRes = await fetch(
      `${baseUrl}/functions/v1/insights/band?metric=activeDays&week=${
        encodeURIComponent(week)
      }&bin=3-4`,
      { headers },
    );
    assertEquals(bandRes.status, 200);
    const band = await bandRes.json();
    assertEquals(band.metric, "activeDays");
    assertEquals(band.week, week);
    assertEquals(band.cohortSize % 10, 0);
    assertEquals(band.cohortSize >= 150, true);
  } finally {
    await cleanupInsightNonce(baseUrl, nonce);
  }
});
