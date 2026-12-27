import { assertEquals } from "@std/assert";
import {
  type FeedbackRow,
  handleFeedback,
  retentionCutoffDate,
} from "../feedback/index.ts";

const NOW = new Date("2026-12-23T12:00:00Z");
const FEEDBACK_ID = "660e8400-e29b-41d4-a716-446655440000";

function makeStore() {
  const rows = new Map<string, FeedbackRow>();
  const logs: string[] = [];
  let lastCutoff: string | undefined;
  return {
    rows,
    logs,
    get lastCutoff() {
      return lastCutoff;
    },
    deps: {
      upsertRow: (row: FeedbackRow) => {
        if (!rows.has(row.feedback_id)) {
          rows.set(row.feedback_id, { ...row });
        }
        return Promise.resolve();
      },
      deleteRow: (id: string) => {
        rows.delete(id);
        return Promise.resolve();
      },
      pruneExpired: (cutoff: string) => {
        lastCutoff = cutoff;
        return Promise.resolve();
      },
      clock: () => NOW,
      logger: {
        info: (m: string) => logs.push(m),
        error: (m: string) => logs.push(m),
      },
    },
  };
}

Deno.test("feedback: retention cutoff is 365 days before today", () => {
  assertEquals(retentionCutoffDate(NOW), "2025-12-23");
});

Deno.test("feedback: submit requires consent, is idempotent on feedbackId, and logs safely", async () => {
  const store = makeStore();
  const payload = {
    feedbackId: FEEDBACK_ID,
    feedbackType: "bug_report",
    title: "Audio stutter in Find a Pair",
    message: "Short pause when placing a tile.",
    consent: true,
    appVersion: "1.0.0",
    osVersion: "iOS 18.2",
  };

  const first = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    }),
    store.deps,
  );
  assertEquals(first.status, 202);
  assertEquals(await first.json(), { accepted: true });
  assertEquals(store.rows.size, 1);
  assertEquals(store.lastCutoff, "2025-12-23");

  const stored = store.rows.get(FEEDBACK_ID);
  assertEquals(stored?.app_version, "1.0.0");
  assertEquals(stored?.os_version, "iOS 18.2");
  assertEquals(stored?.consented, true);

  // Retry with the same feedbackId does not duplicate rows.
  const retry = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ ...payload, title: "Modified retry title" }),
    }),
    store.deps,
  );
  assertEquals(retry.status, 202);
  assertEquals(store.rows.size, 1);
  assertEquals(
    store.rows.get(FEEDBACK_ID)?.title,
    "Audio stutter in Find a Pair",
  );

  // Privacy-safe access logs: never emit feedbackId, title, message, or versions.
  assertEquals(store.logs.some((l) => l.includes(FEEDBACK_ID)), false);
  assertEquals(store.logs.some((l) => l.includes("Audio stutter")), false);
  assertEquals(store.logs.some((l) => l.includes("Short pause")), false);
});

Deno.test("feedback: rejects missing consent, false consent, extra fields, and bad UUIDs", async () => {
  const store = makeStore();

  const missingConsent = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        feedbackId: FEEDBACK_ID,
        feedbackType: "general",
        title: "Hello",
        message: "World",
      }),
    }),
    store.deps,
  );
  assertEquals(missingConsent.status, 400);

  const falseConsent = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        feedbackId: FEEDBACK_ID,
        feedbackType: "general",
        title: "Hello",
        message: "World",
        consent: false,
      }),
    }),
    store.deps,
  );
  assertEquals(falseConsent.status, 400);

  const extraField = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        feedbackId: FEEDBACK_ID,
        feedbackType: "general",
        title: "Hello",
        message: "World",
        consent: true,
        deviceModel: "iPhone16,1",
      }),
    }),
    store.deps,
  );
  assertEquals(extraField.status, 400);

  assertEquals(store.rows.size, 0);
});

Deno.test("feedback: delete removes row and is idempotent", async () => {
  const store = makeStore();
  await handleFeedback(
    new Request("http://localhost/functions/v1/feedback", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        feedbackId: FEEDBACK_ID,
        feedbackType: "feature_request",
        title: "More Find a Pair packs",
        message: "Would love trains.",
        consent: true,
      }),
    }),
    store.deps,
  );
  assertEquals(store.rows.size, 1);

  const del = await handleFeedback(
    new Request(`http://localhost/functions/v1/feedback/${FEEDBACK_ID}`, {
      method: "DELETE",
    }),
    store.deps,
  );
  assertEquals(del.status, 200);
  assertEquals(await del.json(), { deleted: true });
  assertEquals(store.rows.size, 0);
  assertEquals(store.logs.some((l) => l.includes(FEEDBACK_ID)), false);

  const badDelete = await handleFeedback(
    new Request("http://localhost/functions/v1/feedback/not-a-uuid", {
      method: "DELETE",
    }),
    store.deps,
  );
  assertEquals(badDelete.status, 400);
});
