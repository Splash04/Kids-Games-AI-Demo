import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import { tokenCoversPack, verifyToken } from "../_shared/entitlements.ts";
import { loadDbEnv, loadSigningKey } from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import {
  json,
  type Logger,
  requireMethod,
  subpathOf,
  withAccessLog,
} from "../_shared/http.ts";
import {
  isPackId,
  optionalNonEmptyString,
  parseJsonObject,
  parseQuery,
  requirePositiveInt,
} from "../_shared/validate.ts";

export const SIGNED_URL_TTL_SECONDS = 600;
export const CONTENT_PACKS_BUCKET = "content-packs";

export type GameId = components["schemas"]["GameId"];
export type PackSummary = components["schemas"]["PackSummary"];
export type PackListResponse = components["schemas"]["PackListResponse"];
export type PackManifest = components["schemas"]["PackManifest"];
export type LocalizedText = components["schemas"]["LocalizedText"];
export type PackUnlock = components["schemas"]["PackUnlock"];
export type FreeWindow = components["schemas"]["FreeWindow"];

export interface PackRecord {
  id: string;
  game: GameId;
  tier: "free" | "premium";
  unlock: PackUnlock;
  productIds: string[];
  title: LocalizedText;
  sort: number;
  published: boolean;
  freeWindow?: FreeWindow;
}

export interface PackAssetRecord {
  assetId: string;
  storagePath: string;
  sha256: string;
  sizeBytes: number;
  accessibilityLabel: LocalizedText;
}

export interface PackCatalogEntry extends PackRecord {
  currentVersion: number;
  assetCount: number;
  sizeBytes: number;
}

export interface PacksDeps {
  listPublishedPacks: (game: GameId) => Promise<PackCatalogEntry[]>;
  getPublishedPack: (packId: string) => Promise<PackRecord | null>;
  getPackVersionAssets: (
    packId: string,
    version: number,
  ) => Promise<PackAssetRecord[] | null>;
  createSignedUrls: (
    paths: readonly string[],
    ttlSeconds: number,
  ) => Promise<Map<string, string>>;
  signingKey: string;
  clock?: () => Date;
  logger?: Logger;
  nowMs?: () => number;
}

const DOWNLOAD_PATH_RE = /^\/([^/]+)\/download$/;

function resolveRouteTemplate(req: Request): string {
  const method = req.method.toUpperCase();
  const subpath = subpathOf(new URL(req.url), "packs");
  if (subpath === "") {
    return `${method} /packs`;
  }
  if (DOWNLOAD_PATH_RE.test(subpath)) {
    return `${method} /packs/:packId/download`;
  }
  return `${method} /packs/*`;
}

export function isFreeWindowActive(
  freeWindow: FreeWindow | undefined,
  now: Date,
): boolean {
  if (!freeWindow) {
    return false;
  }
  const startMs = Date.parse(freeWindow.start);
  const endMs = Date.parse(freeWindow.end);
  if (
    !Number.isFinite(startMs) || !Number.isFinite(endMs) || endMs <= startMs
  ) {
    return false;
  }
  const nowMs = now.getTime();
  return nowMs >= startMs && nowMs < endMs;
}

function toPackSummary(entry: PackCatalogEntry): PackSummary {
  const summary: PackSummary = {
    id: entry.id,
    game: entry.game,
    version: entry.currentVersion,
    title: entry.title,
    tier: entry.tier,
    unlock: entry.unlock,
    assetCount: entry.assetCount,
    sizeBytes: entry.sizeBytes,
    thumbnailPath: `${entry.id}/thumb.png`,
  };
  if (entry.tier === "premium" && entry.productIds.length > 0) {
    summary.productId = entry.productIds[0];
    summary.productIds = [...entry.productIds];
  }
  if (entry.freeWindow) {
    summary.freeWindow = entry.freeWindow;
  }
  return summary;
}

export function handlePacks(
  req: Request,
  deps: PacksDeps,
): Promise<Response> {
  const clock = deps.clock ?? (() => new Date());

  const wrapped = withAccessLog(
    resolveRouteTemplate,
    async (r) => {
      const url = new URL(r.url);
      const subpath = subpathOf(url, "packs");

      if (subpath === "") {
        requireMethod(r, ["GET"]);
        const query = parseQuery(url, ["game"]);
        if (query.game !== "find_a_pair") {
          throw new ApiError(
            "invalid_request",
            "Query parameter game must be find_a_pair.",
          );
        }

        const entries = await deps.listPublishedPacks("find_a_pair");
        const body: PackListResponse = {
          packs: entries.map(toPackSummary),
        };
        return json(body, 200);
      }

      const match = subpath.match(DOWNLOAD_PATH_RE);
      if (!match) {
        throw new ApiError("not_found", "Not found.");
      }

      requireMethod(r, ["POST"]);
      const packId = match[1];
      if (!isPackId(packId)) {
        throw new ApiError("invalid_request", "Invalid packId.");
      }

      parseQuery(url, []);
      const body = await parseJsonObject(r, ["version", "entitlementToken"]);
      const version = requirePositiveInt(body, "version");
      const entitlementToken = optionalNonEmptyString(body, "entitlementToken");

      const pack = await deps.getPublishedPack(packId);
      if (!pack || !pack.published) {
        throw new ApiError("unknown_pack", "Unknown pack identifier.");
      }

      const now = clock();
      const seasonallyFree = isFreeWindowActive(pack.freeWindow, now);
      if (pack.tier === "premium" && !seasonallyFree) {
        if (!entitlementToken) {
          throw new ApiError(
            "entitlement_required",
            "A valid entitlement token is required for this pack.",
          );
        }
        const verified = await verifyToken(
          entitlementToken,
          deps.signingKey,
          now,
        );
        if (!verified || !tokenCoversPack(verified, pack.productIds)) {
          throw new ApiError(
            "entitlement_required",
            "A valid entitlement token is required for this pack.",
          );
        }
      }

      const assets = await deps.getPackVersionAssets(packId, version);
      if (!assets) {
        throw new ApiError("unknown_version", "Unknown pack version.");
      }

      const storagePaths = assets.map((asset) => asset.storagePath);
      const signedMap = storagePaths.length > 0
        ? await deps.createSignedUrls(storagePaths, SIGNED_URL_TTL_SECONDS)
        : new Map<string, string>();

      const manifest: PackManifest = {
        packId: pack.id,
        version,
        expiresAt: new Date(
          now.getTime() + SIGNED_URL_TTL_SECONDS * 1000,
        ).toISOString(),
        assets: assets.map((asset) => {
          const url = signedMap.get(asset.storagePath);
          if (!url) {
            throw new Error("Missing signed URL for pack asset");
          }
          return {
            id: asset.assetId,
            url,
            sha256: asset.sha256,
            sizeBytes: asset.sizeBytes,
            accessibilityLabel: asset.accessibilityLabel,
          };
        }),
      };

      return json(manifest, 200);
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

function asLocalizedText(value: unknown): LocalizedText {
  return value as LocalizedText;
}

function asPackUnlock(value: unknown): PackUnlock {
  return value as PackUnlock;
}

function toPackRecord(row: {
  id: string;
  game: string;
  tier: string;
  unlock: unknown;
  product_ids: string[] | null;
  title: unknown;
  sort: number;
  published: boolean;
  free_window_start: string | null;
  free_window_end: string | null;
}): PackRecord {
  const record: PackRecord = {
    id: row.id,
    game: row.game as GameId,
    tier: row.tier as "free" | "premium",
    unlock: asPackUnlock(row.unlock),
    productIds: row.product_ids ?? [],
    title: asLocalizedText(row.title),
    sort: row.sort,
    published: row.published,
  };
  if (row.free_window_start && row.free_window_end) {
    record.freeWindow = {
      start: row.free_window_start,
      end: row.free_window_end,
    };
  }
  return record;
}

function createDbAdapters(client: DbClient) {
  return {
    async listPublishedPacks(game: GameId): Promise<PackCatalogEntry[]> {
      const { data, error } = await client.rpc("list_published_packs", {
        p_game: game,
      });
      if (error) throw error;
      return (data ?? []).map((row) => ({
        ...toPackRecord(row),
        currentVersion: row.current_version,
        assetCount: Number(row.asset_count),
        sizeBytes: Number(row.size_bytes),
      }));
    },

    async getPublishedPack(packId: string): Promise<PackRecord | null> {
      const { data, error } = await client
        .from("content_packs")
        .select(
          "id, game, tier, unlock, product_ids, title, sort, published, free_window_start, free_window_end",
        )
        .eq("id", packId)
        .eq("published", true)
        .maybeSingle();
      if (error) throw error;
      return data ? toPackRecord(data) : null;
    },

    async getPackVersionAssets(
      packId: string,
      version: number,
    ): Promise<PackAssetRecord[] | null> {
      const { data: versionRow, error: versionError } = await client
        .from("pack_versions")
        .select("version")
        .eq("pack_id", packId)
        .eq("version", version)
        .maybeSingle();
      if (versionError) throw versionError;
      if (!versionRow) return null;

      const { data: assets, error: assetsError } = await client
        .from("pack_assets")
        .select(
          "asset_id, storage_path, sha256, size_bytes, accessibility_label",
        )
        .eq("pack_id", packId)
        .eq("version", version)
        .order("asset_id", { ascending: true });
      if (assetsError) throw assetsError;

      return (assets ?? []).map((a) => ({
        assetId: a.asset_id,
        storagePath: a.storage_path,
        sha256: a.sha256,
        sizeBytes: a.size_bytes,
        accessibilityLabel: asLocalizedText(a.accessibility_label),
      }));
    },

    async createSignedUrls(
      paths: readonly string[],
      ttlSeconds: number,
    ): Promise<Map<string, string>> {
      const { data, error } = await client.storage
        .from(CONTENT_PACKS_BUCKET)
        .createSignedUrls([...paths], ttlSeconds);
      if (error) throw error;

      const map = new Map<string, string>();
      for (const entry of data ?? []) {
        if (entry.path && entry.signedUrl && !entry.error) {
          map.set(entry.path, entry.signedUrl);
        }
      }
      return map;
    },
  };
}

if (import.meta.main) {
  const client = createServiceClient(loadDbEnv());
  const signingKey = loadSigningKey();
  const adapters = createDbAdapters(client);
  Deno.serve((req) =>
    handlePacks(req, {
      ...adapters,
      signingKey,
    })
  );
}
