import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import {
  type InsightsEnv,
  loadDbEnv,
  loadInsightsEnv,
} from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import {
  json,
  type Logger,
  requireMethod,
  subpathOf,
  withAccessLog,
} from "../_shared/http.ts";
import {
  isIsoWeek,
  isPlainObject,
  isUuid,
  parseJsonObject,
  parseQuery,
  requireString,
} from "../_shared/validate.ts";

export type InsightMetric = components["schemas"]["InsightMetric"];
export type InsightBandValue = components["schemas"]["InsightBandValue"];
export type InsightBand = components["schemas"]["InsightBand"];
export type InsightsAcceptedResponse =
  components["schemas"]["InsightsAcceptedResponse"];

export const METRIC_BINS: Record<InsightMetric, readonly string[]> = {
  activeDays: ["0", "1-2", "3-4", "5-7"],
  findAPairLevels: ["0", "1-2", "3-5", "6-10", "11+"],
};

export const RETENTION_DAYS = 56;
export const PRUNE_BATCH_LIMIT = 500;
const DAY_MS = 86_400_000;

export interface InsightSubmissionRow {
  week: string;
  metric: InsightMetric;
  bin: string;
  nonce: string;
}

export interface BandStats {
  cohortSize: number;
  upperShare: number;
}

export interface InsightsDeps {
  insertRows: (rows: readonly InsightSubmissionRow[]) => Promise<void>;
  pruneExpired?: (cutoffDateIso: string) => Promise<void>;
  getBandStats: (
    metric: InsightMetric,
    week: string,
    bin: string,
  ) => Promise<BandStats>;
  thresholds: InsightsEnv;
  clock?: () => Date;
  logger?: Logger;
  nowMs?: () => number;
}

/**
 * Computes the UTC ISO 8601 week identifier (`YYYY-Www`), matching Postgres
 * `to_char(date, 'IYYY-"W"IW')`.
 */
export function isoWeekOf(date: Date): string {
  const utc = new Date(
    Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()),
  );
  const dayNum = utc.getUTCDay() || 7;
  utc.setUTCDate(utc.getUTCDate() + 4 - dayNum);
  const yearStart = new Date(Date.UTC(utc.getUTCFullYear(), 0, 1));
  const weekNum = Math.ceil(
    ((utc.getTime() - yearStart.getTime()) / DAY_MS + 1) / 7,
  );
  return `${utc.getUTCFullYear()}-W${String(weekNum).padStart(2, "0")}`;
}

export function allowedWeeks(now: Date): [string, string] {
  const current = isoWeekOf(now);
  const previous = isoWeekOf(new Date(now.getTime() - 7 * DAY_MS));
  return [current, previous];
}

export function retentionCutoffDate(now: Date): string {
  const cutoff = new Date(
    Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()) -
      RETENTION_DAYS * DAY_MS,
  );
  return cutoff.toISOString().slice(0, 10);
}

function assertValidWeek(week: string, now: Date): void {
  if (!isIsoWeek(week)) {
    throw new ApiError(
      "invalid_request",
      "Week must be a valid ISO week (YYYY-Www).",
    );
  }
  const [current, previous] = allowedWeeks(now);
  if (week !== current && week !== previous) {
    throw new ApiError(
      "week_out_of_range",
      "Week must be the current or previous ISO week.",
    );
  }
}

function assertMetricAndBin(
  metric: unknown,
  bin: unknown,
): { metric: InsightMetric; bin: string } {
  if (typeof metric !== "string" || !Object.hasOwn(METRIC_BINS, metric)) {
    throw new ApiError("invalid_request", "Unknown insight metric.");
  }
  const typedMetric = metric as InsightMetric;
  if (typeof bin !== "string" || !METRIC_BINS[typedMetric].includes(bin)) {
    throw new ApiError(
      "invalid_request",
      `Invalid bin for metric ${typedMetric}.`,
    );
  }
  return { metric: typedMetric, bin };
}

/**
 * Pure percentile band mapping. Always rounds `cohortSize` down to the nearest 10.
 * `top1` requires `upperShare <= 0.01` AND `cohortSize >= thresholds.top1MinCohort`.
 */
export function computeBand(
  cohortSize: number,
  upperShare: number,
  thresholds: InsightsEnv,
): { band: InsightBandValue; cohortSize: number } {
  const safeCohort = Number.isFinite(cohortSize) && cohortSize > 0
    ? Math.floor(cohortSize)
    : 0;
  const roundedCohort = Math.floor(safeCohort / 10) * 10;

  if (safeCohort < thresholds.minCohort) {
    return { band: "notEnoughData", cohortSize: roundedCohort };
  }
  if (upperShare <= 0.01 && safeCohort >= thresholds.top1MinCohort) {
    return { band: "top1", cohortSize: roundedCohort };
  }
  if (upperShare <= 0.1) {
    return { band: "top10", cohortSize: roundedCohort };
  }
  if (upperShare <= 0.25) {
    return { band: "top25", cohortSize: roundedCohort };
  }
  return { band: "typical", cohortSize: roundedCohort };
}

export function handleInsights(
  req: Request,
  deps: InsightsDeps,
): Promise<Response> {
  const clock = deps.clock ?? (() => new Date());

  const wrapped = withAccessLog(
    (r) => {
      const method = r.method.toUpperCase();
      const subpath = subpathOf(new URL(r.url), "insights");
      if (subpath === "") return `${method} /insights`;
      if (subpath === "/band") return `${method} /insights/band`;
      return `${method} /insights/*`;
    },
    async (r) => {
      const url = new URL(r.url);
      const subpath = subpathOf(url, "insights");
      const now = clock();

      if (subpath === "") {
        requireMethod(r, ["POST"]);
        parseQuery(url, []);
        const body = await parseJsonObject(r, ["week", "items", "nonce"]);

        const week = requireString(body, "week");
        assertValidWeek(week, now);

        const nonce = requireString(body, "nonce");
        if (!isUuid(nonce)) {
          throw new ApiError("invalid_request", "Field nonce must be a UUID.");
        }

        const rawItems = body.items;
        if (
          !Array.isArray(rawItems) ||
          rawItems.length < 1 ||
          rawItems.length > 10
        ) {
          throw new ApiError(
            "invalid_request",
            "Field items must contain between 1 and 10 entries.",
          );
        }

        const seenMetrics = new Set<InsightMetric>();
        const rows: InsightSubmissionRow[] = [];
        for (const item of rawItems) {
          if (!isPlainObject(item)) {
            throw new ApiError(
              "invalid_request",
              "Each insight item must be a JSON object.",
            );
          }
          for (const key of Object.keys(item)) {
            if (key !== "metric" && key !== "bin") {
              throw new ApiError(
                "invalid_request",
                `Unknown field in insight item: ${key}.`,
              );
            }
          }
          const validated = assertMetricAndBin(item.metric, item.bin);
          if (seenMetrics.has(validated.metric)) {
            throw new ApiError(
              "invalid_request",
              `Duplicate metric in submission: ${validated.metric}.`,
            );
          }
          seenMetrics.add(validated.metric);
          rows.push({
            week,
            metric: validated.metric,
            bin: validated.bin,
            nonce,
          });
        }

        await deps.insertRows(rows);
        if (deps.pruneExpired) {
          try {
            await deps.pruneExpired(retentionCutoffDate(now));
          } catch {
            // Retention purge fallback is best-effort when pg_cron is unavailable.
          }
        }

        const response: InsightsAcceptedResponse = { accepted: true };
        return json(response, 202);
      }

      if (subpath === "/band") {
        requireMethod(r, ["GET"]);
        const query = parseQuery(url, ["metric", "week", "bin"]);

        const { metric, bin } = assertMetricAndBin(query.metric, query.bin);
        if (!query.week) {
          throw new ApiError(
            "invalid_request",
            "Query parameter week is required.",
          );
        }
        assertValidWeek(query.week, now);

        const stats = await deps.getBandStats(metric, query.week, bin);
        const mapped = computeBand(
          stats.cohortSize,
          stats.upperShare,
          deps.thresholds,
        );
        const response: InsightBand = {
          metric,
          week: query.week,
          band: mapped.band,
          cohortSize: mapped.cohortSize,
        };
        return json(response, 200);
      }

      throw new ApiError("not_found", "Not found.");
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

export function parseBandStatsRow(data: unknown): BandStats {
  const row = Array.isArray(data) ? data[0] : data;
  if (!isPlainObject(row)) {
    throw new Error("insight_band RPC returned no row");
  }
  const cohortSize = row.cohort_size;
  const upperShare = row.upper_share;
  if (
    typeof cohortSize !== "number" ||
    !Number.isInteger(cohortSize) ||
    cohortSize < 0 ||
    typeof upperShare !== "number" ||
    !Number.isFinite(upperShare) ||
    upperShare < 0 ||
    upperShare > 1
  ) {
    throw new Error("insight_band RPC returned invalid stats");
  }
  return { cohortSize, upperShare };
}

function createDbAdapters(client: DbClient) {
  return {
    async insertRows(rows: readonly InsightSubmissionRow[]): Promise<void> {
      const payload = rows.map((row) => ({
        week: row.week,
        metric: row.metric,
        bin: row.bin,
        nonce: row.nonce,
      }));
      const { error } = await client
        .from("insight_submissions")
        .upsert(payload, {
          onConflict: "nonce,metric",
          ignoreDuplicates: true,
        });
      if (error) throw error;
    },

    async pruneExpired(cutoffDateIso: string): Promise<void> {
      const { error } = await client.rpc("prune_insight_submissions", {
        p_cutoff: cutoffDateIso,
        p_limit: PRUNE_BATCH_LIMIT,
      });
      if (error) throw error;
    },

    async getBandStats(
      metric: InsightMetric,
      week: string,
      bin: string,
    ): Promise<BandStats> {
      const { data, error } = await client.rpc("insight_band", {
        p_metric: metric,
        p_week: week,
        p_bin: bin,
      });
      if (error) throw error;
      return parseBandStatsRow(data);
    },
  };
}

if (import.meta.main) {
  const client = createServiceClient(loadDbEnv());
  const thresholds = loadInsightsEnv();
  const adapters = createDbAdapters(client);
  Deno.serve((req) =>
    handleInsights(req, {
      ...adapters,
      thresholds,
    })
  );
}
