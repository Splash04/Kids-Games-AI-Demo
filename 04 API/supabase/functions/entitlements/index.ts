import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import {
  createEntitlementVerifier,
  type EntitlementVerifier,
  signToken,
} from "../_shared/entitlements.ts";
import { loadDbEnv, loadEntitlementEnv } from "../_shared/env.ts";
import { ApiError } from "../_shared/errors.ts";
import {
  json,
  type Logger,
  requireMethod,
  subpathOf,
  withAccessLog,
} from "../_shared/http.ts";
import {
  parseJsonObject,
  parseQuery,
  requireString,
} from "../_shared/validate.ts";

export type VerifyResponse = components["schemas"]["VerifyResponse"];

export interface EntitlementsDeps {
  getVerifier: () => Promise<EntitlementVerifier>;
  signingKey: string;
  clock?: () => Date;
  logger?: Logger;
  nowMs?: () => number;
}

export function handleEntitlements(
  req: Request,
  deps: EntitlementsDeps,
): Promise<Response> {
  const clock = deps.clock ?? (() => new Date());

  const wrapped = withAccessLog(
    (r) => {
      const method = r.method.toUpperCase();
      const subpath = subpathOf(new URL(r.url), "entitlements");
      return subpath === "/verify"
        ? `${method} /entitlements/verify`
        : `${method} /entitlements/*`;
    },
    async (r) => {
      const url = new URL(r.url);
      const subpath = subpathOf(url, "entitlements");
      if (subpath !== "/verify") {
        throw new ApiError("not_found", "Not found.");
      }

      requireMethod(r, ["POST"]);
      parseQuery(url, []);
      const body = await parseJsonObject(r, ["transaction"]);
      const transaction = requireString(body, "transaction", { minLength: 1 });

      const verifier = await deps.getVerifier();
      const result = await verifier.verify(undefined, transaction);
      if (!result.ok) {
        throw new ApiError(
          "invalid_transaction",
          "Transaction could not be verified.",
        );
      }

      const signed = await signToken(
        result.productIds,
        deps.signingKey,
        clock(),
      );
      const responseBody: VerifyResponse = {
        entitlementToken: signed.token,
        productIds: result.productIds,
        expiresAt: signed.expiresAt,
      };
      return json(responseBody, 200);
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

export const ALLOWED_PRODUCT_IDS_TTL_MS = 60_000;

export function createCachedProductIdsLoader(
  load: () => Promise<string[]>,
  options: { ttlMs?: number; nowMs?: () => number } = {},
): () => Promise<string[]> {
  const ttlMs = options.ttlMs ?? ALLOWED_PRODUCT_IDS_TTL_MS;
  const nowMs = options.nowMs ?? (() => Date.now());
  let cached: { ids: string[]; expiresAt: number } | null = null;
  let inFlight: Promise<string[]> | null = null;

  return () => {
    const now = nowMs();
    if (cached && now < cached.expiresAt) {
      return Promise.resolve(cached.ids);
    }
    if (inFlight) {
      return inFlight;
    }
    inFlight = load()
      .then((ids) => {
        cached = { ids, expiresAt: nowMs() + ttlMs };
        return ids;
      })
      .finally(() => {
        inFlight = null;
      });
    return inFlight;
  };
}

async function loadAllowedProductIds(client: DbClient): Promise<string[]> {
  const { data, error } = await client
    .from("content_packs")
    .select("product_ids")
    .eq("published", true)
    .eq("tier", "premium");
  if (error) throw error;

  const ids = new Set<string>();
  for (const row of data ?? []) {
    for (const id of row.product_ids ?? []) {
      ids.add(id);
    }
  }
  return [...ids];
}

if (import.meta.main) {
  const env = loadEntitlementEnv();
  const client = createServiceClient(loadDbEnv());
  const getAllowedProductIds = createCachedProductIdsLoader(
    () => loadAllowedProductIds(client),
  );
  Deno.serve((req) =>
    handleEntitlements(req, {
      getVerifier: async () => {
        const allowedProductIds = await getAllowedProductIds();
        return createEntitlementVerifier(env.verifier, { allowedProductIds });
      },
      signingKey: env.signingKey,
    })
  );
}
