import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import { loadDbEnv } from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import {
  json,
  type Logger,
  requireMethod,
  subpathOf,
  withAccessLog,
} from "../_shared/http.ts";
import {
  isUuid,
  parseJsonObject,
  parseQuery,
  requireString,
} from "../_shared/validate.ts";

export type FeedbackType = components["schemas"]["FeedbackType"];
export type FeedbackAcceptedResponse =
  components["schemas"]["FeedbackAcceptedResponse"];
export type FeedbackDeletedResponse =
  components["schemas"]["FeedbackDeletedResponse"];

export const FEEDBACK_TYPES: readonly FeedbackType[] = [
  "bug_report",
  "feature_request",
  "general",
];

export const RETENTION_DAYS = 365;
export const PRUNE_BATCH_LIMIT = 500;
const DAY_MS = 86_400_000;

export interface FeedbackRow {
  feedback_id: string;
  feedback_type: FeedbackType;
  title: string;
  message: string;
  app_version: string | null;
  os_version: string | null;
  consented: true;
}

export interface FeedbackDeps {
  upsertRow: (row: FeedbackRow) => Promise<void>;
  deleteRow: (feedbackId: string) => Promise<void>;
  pruneExpired?: (cutoffDateIso: string) => Promise<void>;
  clock?: () => Date;
  logger?: Logger;
  nowMs?: () => number;
}

export function retentionCutoffDate(now: Date): string {
  const cutoff = new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()) -
      RETENTION_DAYS * DAY_MS,
  );
  return cutoff.toISOString().slice(0, 10);
}

function optionalBoundedString(
  body: Record<string, unknown>,
  key: string,
  maxLength: number,
): string | null {
  if (!Object.hasOwn(body, key) || body[key] === undefined) {
    return null;
  }
  const value = body[key];
  if (typeof value !== "string") {
    throw new ApiError("invalid_request", `Field ${key} must be a string.`);
  }
  const trimmed = value.trim();
  if (trimmed.length < 1 || trimmed.length > maxLength) {
    throw new ApiError(
      "invalid_request",
      `Field ${key} must be between 1 and ${maxLength} characters.`,
    );
  }
  return trimmed;
}

function requireBoundedString(
  body: Record<string, unknown>,
  key: string,
  maxLength: number,
): string {
  const raw = requireString(body, key, { minLength: 1 });
  const trimmed = raw.trim();
  if (trimmed.length < 1 || trimmed.length > maxLength) {
    throw new ApiError(
      "invalid_request",
      `Field ${key} must be between 1 and ${maxLength} characters.`,
    );
  }
  return trimmed;
}

function requireFeedbackType(body: Record<string, unknown>): FeedbackType {
  const raw = requireString(body, "feedbackType");
  if (!FEEDBACK_TYPES.includes(raw as FeedbackType)) {
    throw new ApiError("invalid_request", "Unknown feedbackType.");
  }
  return raw as FeedbackType;
}

export function handleFeedback(
  req: Request,
  deps: FeedbackDeps,
): Promise<Response> {
  const clock = deps.clock ?? (() => new Date());

  const wrapped = withAccessLog(
    (r) => {
      const method = r.method.toUpperCase();
      const subpath = subpathOf(new URL(r.url), "feedback");
      if (subpath === "") return `${method} /feedback`;
      return `${method} /feedback/:id`;
    },
    async (r) => {
      const url = new URL(r.url);
      const subpath = subpathOf(url, "feedback");

      if (subpath === "") {
        requireMethod(r, ["POST"]);
        parseQuery(url, []);
        const body = await parseJsonObject(r, [
          "feedbackId",
          "feedbackType",
          "title",
          "message",
          "consent",
          "appVersion",
          "osVersion",
        ]);

        const feedbackId = requireString(body, "feedbackId");
        if (!isUuid(feedbackId)) {
          throw new ApiError(
            "invalid_request",
            "Field feedbackId must be a UUID.",
          );
        }

        if (body.consent !== true) {
          throw new ApiError(
            "invalid_request",
            "Explicit parent consent (consent: true) is required.",
          );
        }

        const row: FeedbackRow = {
          feedback_id: feedbackId.toLowerCase(),
          feedback_type: requireFeedbackType(body),
          title: requireBoundedString(body, "title", 200),
          message: requireBoundedString(body, "message", 4000),
          app_version: optionalBoundedString(body, "appVersion", 32),
          os_version: optionalBoundedString(body, "osVersion", 32),
          consented: true,
        };

        await deps.upsertRow(row);
        if (deps.pruneExpired) {
          try {
            await deps.pruneExpired(retentionCutoffDate(clock()));
          } catch {
            // Retention purge fallback is best-effort when pg_cron is unavailable.
          }
        }

        const response: FeedbackAcceptedResponse = { accepted: true };
        return json(response, 202);
      }

      const idCandidate = subpath.slice(1);
      if (idCandidate.includes("/") || !isUuid(idCandidate)) {
        throw new ApiError(
          "invalid_request",
          "Path parameter feedbackId must be a UUID.",
        );
      }

      requireMethod(r, ["DELETE"]);
      parseQuery(url, []);
      await deps.deleteRow(idCandidate.toLowerCase());

      const response: FeedbackDeletedResponse = { deleted: true };
      return json(response, 200);
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

function createDbAdapters(client: DbClient) {
  return {
    async upsertRow(row: FeedbackRow): Promise<void> {
      const { error } = await client
        .from("parent_feedback")
        .upsert(row, {
          onConflict: "feedback_id",
          ignoreDuplicates: true,
        });
      if (error) throw error;
    },

    async deleteRow(feedbackId: string): Promise<void> {
      const { error } = await client
        .from("parent_feedback")
        .delete()
        .eq("feedback_id", feedbackId);
      if (error) throw error;
    },

    async pruneExpired(cutoffDateIso: string): Promise<void> {
      const { error } = await client.rpc("prune_parent_feedback", {
        p_cutoff: cutoffDateIso,
        p_limit: PRUNE_BATCH_LIMIT,
      });
      if (error) throw error;
    },
  };
}

if (import.meta.main) {
  const client = createServiceClient(loadDbEnv());
  const adapters = createDbAdapters(client);
  Deno.serve((req) => handleFeedback(req, adapters));
}
