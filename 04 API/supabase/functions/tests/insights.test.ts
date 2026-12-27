import { assertEquals, assertThrows } from "@std/assert";
import {
  allowedWeeks,
  computeBand,
  handleInsights,
  type InsightSubmissionRow,
  isoWeekOf,
  parseBandStatsRow,
  retentionCutoffDate,
} from "../insights/index.ts";

const NOW = new Date("2026-12-21T12:00:00Z"); // 2026-W52
const THRESHOLDS = { minCohort: 20, top1MinCohort: 100 };
const NONCE = "550e8400-e29b-41d4-a716-446655440000";

function makeStore() {
  const byKey = new Map<string, InsightSubmissionRow>();
  const logs: string[] = [];
  let lastCutoff: string | undefined;
  return {
    byKey,
    logs,
    get lastCutoff() {
      return lastCutoff;
    },
    deps: {
      insertRows: (rows: readonly InsightSubmissionRow[]) => {
        for (const row of rows) {
          const key = `${row.nonce}:${row.metric}`;
          if (!byKey.has(key)) {
            byKey.set(key, { ...row });
          }
        }
        return Promise.resolve();
      },
      pruneExpired: (cutoff: string) => {
        lastCutoff = cutoff;
        return Promise.resolve();
      },
      getBandStats: () => Promise.resolve({ cohortSize: 47, upperShare: 0.2 }),
      thresholds: THRESHOLDS,
      clock: () => NOW,
      logger: {
        info: (m: string) => logs.push(m),
        error: (m: string) => logs.push(m),
      },
    },
  };
}

Deno.test("insights: ISO week helpers handle year boundaries and 53-week years", () => {
  assertEquals(isoWeekOf(new Date("2026-12-21T00:00:00Z")), "2026-W52");
  assertEquals(allowedWeeks(new Date("2026-12-21T00:00:00Z")), [
    "2026-W52",
    "2026-W51",
  ]);
  assertEquals(allowedWeeks(new Date("2026-01-01T00:00:00Z")), [
    "2026-W01",
    "2025-W52",
  ]);
  assertEquals(allowedWeeks(new Date("2027-01-04T00:00:00Z")), [
    "2027-W01",
    "2026-W53",
  ]);
  assertEquals(retentionCutoffDate(NOW), "2026-10-26");
});

Deno.test("insights: submit writes contract columns only and is idempotent on nonce", async () => {
  const store = makeStore();
  const payload = {
    week: "2026-W51",
    items: [
      { metric: "activeDays", bin: "3-4" },
      { metric: "findAPairLevels", bin: "3-5" },
    ],
    nonce: NONCE,
  };

  const first = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    }),
    store.deps,
  );
  assertEquals(first.status, 202);
  assertEquals(await first.json(), { accepted: true });
  assertEquals(store.byKey.size, 2);
  assertEquals(store.lastCutoff, "2026-10-26");

  for (const row of store.byKey.values()) {
    assertEquals(Object.keys(row).sort(), ["bin", "metric", "nonce", "week"]);
  }

  // Duplicate nonce retry inserts nothing new and still returns 202
  const retry = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    }),
    store.deps,
  );
  assertEquals(retry.status, 202);
  assertEquals(store.byKey.size, 2);

  // Privacy-safe logging: never logs nonce, week, or bins
  assertEquals(store.logs.some((l) => l.includes(NONCE)), false);
  assertEquals(store.logs.some((l) => l.includes("3-4")), false);
  assertEquals(store.logs.some((l) => l.includes("2026-W51")), false);
});

Deno.test("insights: rejects out-of-window week, unknown metric/bin, extra fields", async () => {
  const store = makeStore();

  const oldWeek = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W49",
        items: [{ metric: "activeDays", bin: "1-2" }],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(oldWeek.status, 422);
  assertEquals((await oldWeek.json()).error.code, "week_out_of_range");

  const futureWeek = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W53",
        items: [{ metric: "activeDays", bin: "1-2" }],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(futureWeek.status, 422);
  assertEquals((await futureWeek.json()).error.code, "week_out_of_range");

  const badMetric = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W52",
        items: [{ metric: "score", bin: "1-2" }],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(badMetric.status, 400);
  assertEquals((await badMetric.json()).error.code, "invalid_request");

  const mismatchedBin = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W52",
        items: [{ metric: "activeDays", bin: "11+" }],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(mismatchedBin.status, 400);

  const extraField = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W52",
        items: [{ metric: "activeDays", bin: "1-2", count: 5 }],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(extraField.status, 400);

  const dupMetric = await handleInsights(
    new Request("http://localhost/functions/v1/insights", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        week: "2026-W52",
        items: [
          { metric: "activeDays", bin: "1-2" },
          { metric: "activeDays", bin: "3-4" },
        ],
        nonce: NONCE,
      }),
    }),
    store.deps,
  );
  assertEquals(dupMetric.status, 400);
});

Deno.test("insights: computeBand enforces cohort minimums, rounding, and boundaries", () => {
  assertEquals(computeBand(0, 0.0, THRESHOLDS), {
    band: "notEnoughData",
    cohortSize: 0,
  });
  assertEquals(computeBand(19, 0.005, THRESHOLDS), {
    band: "notEnoughData",
    cohortSize: 10,
  });
  assertEquals(computeBand(99, 0.01, THRESHOLDS), {
    band: "top10",
    cohortSize: 90,
  });
  assertEquals(computeBand(100, 0.01, THRESHOLDS), {
    band: "top1",
    cohortSize: 100,
  });
  assertEquals(computeBand(20, 0.1, THRESHOLDS), {
    band: "top10",
    cohortSize: 20,
  });
  assertEquals(computeBand(29, 0.1001, THRESHOLDS), {
    band: "top25",
    cohortSize: 20,
  });
  assertEquals(computeBand(35, 0.25, THRESHOLDS), {
    band: "top25",
    cohortSize: 30,
  });
  assertEquals(computeBand(129, 0.2501, THRESHOLDS), {
    band: "typical",
    cohortSize: 120,
  });
});

Deno.test("insights: GET /band returns rounded band and rejects invalid/out-of-window queries", async () => {
  const store = makeStore();
  const res = await handleInsights(
    new Request(
      "http://localhost/functions/v1/insights/band?metric=activeDays&week=2026-W52&bin=3-4",
    ),
    store.deps,
  );
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    metric: "activeDays",
    week: "2026-W52",
    band: "top25",
    cohortSize: 40,
  });

  const smallRes = await handleInsights(
    new Request(
      "http://localhost/functions/v1/insights/band?metric=activeDays&week=2026-W51&bin=5-7",
    ),
    {
      ...store.deps,
      getBandStats: () => Promise.resolve({ cohortSize: 15, upperShare: 0 }),
    },
  );
  assertEquals(smallRes.status, 200);
  assertEquals(await smallRes.json(), {
    metric: "activeDays",
    week: "2026-W51",
    band: "notEnoughData",
    cohortSize: 10,
  });

  const outOfWindow = await handleInsights(
    new Request(
      "http://localhost/functions/v1/insights/band?metric=activeDays&week=2026-W01&bin=0",
    ),
    store.deps,
  );
  assertEquals(outOfWindow.status, 422);

  const badBin = await handleInsights(
    new Request(
      "http://localhost/functions/v1/insights/band?metric=findAPairLevels&week=2026-W52&bin=5-7",
    ),
    store.deps,
  );
  assertEquals(badBin.status, 400);
});

Deno.test("insights: parseBandStatsRow fails closed on missing or invalid RPC output", () => {
  assertEquals(parseBandStatsRow([{ cohort_size: 40, upper_share: 0.25 }]), {
    cohortSize: 40,
    upperShare: 0.25,
  });
  assertThrows(() => parseBandStatsRow([]));
  assertThrows(() => parseBandStatsRow(null));
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: 40, upper_share: null }])
  );
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: "40", upper_share: 0.25 }])
  );
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: -1, upper_share: 0.25 }])
  );
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: 40.5, upper_share: 0.25 }])
  );
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: 100, upper_share: -0.01 }])
  );
  assertThrows(() =>
    parseBandStatsRow([{ cohort_size: 100, upper_share: 1.01 }])
  );
});
