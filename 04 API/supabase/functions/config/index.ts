import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import { loadDbEnv } from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import {
  json,
  type Logger,
  requireMethod,
  withAccessLog,
} from "../_shared/http.ts";
import { isPlainObject, isSemVer, parseQuery } from "../_shared/validate.ts";

export type RemoteConfig = components["schemas"]["RemoteConfig"];

export interface RemoteConfigRow {
  key: string;
  value: unknown;
}

export interface ConfigDeps {
  fetchRows: (platform: string) => Promise<RemoteConfigRow[]>;
  logger?: Logger;
  nowMs?: () => number;
}

export const DEFAULT_REMOTE_CONFIG: RemoteConfig = {
  minimumSupportedVersion: "1.0.0",
  ttlSeconds: 3600,
  features: {
    contentPacks: true,
    parentInsights: true,
  },
  games: {
    find_a_pair: { enabled: true },
    bubbleGarden: { enabled: true },
  },
};

export function assembleRemoteConfig(rows: RemoteConfigRow[]): RemoteConfig {
  const config: RemoteConfig = {
    minimumSupportedVersion: DEFAULT_REMOTE_CONFIG.minimumSupportedVersion,
    ttlSeconds: DEFAULT_REMOTE_CONFIG.ttlSeconds,
    features: { ...DEFAULT_REMOTE_CONFIG.features },
    games: Object.fromEntries(
      Object.entries(DEFAULT_REMOTE_CONFIG.games).map(([id, value]) => [
        id,
        { enabled: value.enabled },
      ]),
    ),
  };

  for (const row of rows) {
    switch (row.key) {
      case "minimum_supported_version": {
        if (typeof row.value === "string" && isSemVer(row.value)) {
          config.minimumSupportedVersion = row.value;
        }
        break;
      }
      case "ttl_seconds": {
        if (
          typeof row.value === "number" &&
          Number.isInteger(row.value) &&
          row.value >= 300 &&
          row.value <= 86400
        ) {
          config.ttlSeconds = row.value;
        }
        break;
      }
      case "features": {
        if (isPlainObject(row.value)) {
          if (typeof row.value.contentPacks === "boolean") {
            config.features.contentPacks = row.value.contentPacks;
          }
          if (typeof row.value.parentInsights === "boolean") {
            config.features.parentInsights = row.value.parentInsights;
          }
        }
        break;
      }
      case "games": {
        if (isPlainObject(row.value)) {
          const games: RemoteConfig["games"] = {};
          for (const [gameId, entry] of Object.entries(row.value)) {
            if (isPlainObject(entry) && typeof entry.enabled === "boolean") {
              games[gameId] = { enabled: entry.enabled };
            }
          }
          if (Object.keys(games).length > 0) {
            config.games = games;
          }
        }
        break;
      }
      default:
        break;
    }
  }

  return config;
}

export function handleConfig(
  req: Request,
  deps: ConfigDeps,
): Promise<Response> {
  const wrapped = withAccessLog(
    (r) => `${r.method.toUpperCase()} /config`,
    async (r) => {
      requireMethod(r, ["GET"]);
      const query = parseQuery(new URL(r.url), ["platform", "appVersion"]);

      if (query.platform !== "ios") {
        throw new ApiError(
          "invalid_request",
          "Query parameter platform must be ios.",
        );
      }
      if (!query.appVersion || !isSemVer(query.appVersion)) {
        throw new ApiError(
          "invalid_request",
          "Query parameter appVersion must be valid semver.",
        );
      }

      const rows = await deps.fetchRows(query.platform);
      return json(assembleRemoteConfig(rows), 200);
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

async function fetchConfigRows(
  client: DbClient,
  platform: string,
): Promise<RemoteConfigRow[]> {
  const { data, error } = await client
    .from("remote_config")
    .select("key, value")
    .eq("platform", platform);

  if (error) {
    throw error;
  }
  return data ?? [];
}

if (import.meta.main) {
  const client = createServiceClient(loadDbEnv());
  Deno.serve((req) =>
    handleConfig(req, {
      fetchRows: (platform) => fetchConfigRows(client, platform),
    })
  );
}
