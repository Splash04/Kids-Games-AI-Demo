import { assertEquals, assertThrows } from "@std/assert";
import {
  createEntitlementVerifier,
  MockEntitlementVerifier,
  signToken,
  verifyToken,
} from "../_shared/entitlements.ts";
import {
  ALLOWED_PRODUCT_IDS_TTL_MS,
  createCachedProductIdsLoader,
  handleEntitlements,
} from "../entitlements/index.ts";
import {
  handlePacks,
  isFreeWindowActive,
  type PackAssetRecord,
  type PackCatalogEntry,
  type PackRecord,
  SIGNED_URL_TTL_SECONDS,
} from "../packs/index.ts";

const SIGNING_KEY = "unit-test-hmac-signing-key-value";
const NOW = new Date("2026-12-21T12:00:00Z");
const ALLOWED_PRODUCTS = [
  "kidsgames.premium.monthly",
  "kidsgames.premium.yearly",
];

function b64url(obj: unknown): string {
  const bytes = new TextEncoder().encode(JSON.stringify(obj));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/g,
    "",
  );
}

/** Builds a mock StoreKit 2 JWS matching product IDs in `03 iOS/StoreKit/KidsGames.storekit`. */
function storekitFixtureJws(overrides: Record<string, unknown> = {}): string {
  const header = { alg: "ES256", typ: "JWT" };
  const payload = {
    transactionId: "2000000000000001",
    originalTransactionId: "2000000000000001",
    productId: "kidsgames.premium.monthly",
    subscriptionGroupIdentifier: "7A3D9E10",
    expiresDate: NOW.getTime() + 30 * 86_400_000,
    ...overrides,
  };
  return `${b64url(header)}.${b64url(payload)}.mock-signature`;
}

const FREE_PACK: PackCatalogEntry = {
  id: "starter",
  game: "find_a_pair",
  tier: "free",
  unlock: { type: "none" },
  productIds: [],
  title: { en: "Animals (Starter)", ru: "Животные (базовый)" },
  sort: 1,
  published: true,
  currentVersion: 1,
  assetCount: 1,
  sizeBytes: 531,
};

const PREMIUM_PACK: PackCatalogEntry = {
  id: "ocean-premium",
  game: "find_a_pair",
  tier: "premium",
  unlock: { type: "none" },
  productIds: ALLOWED_PRODUCTS,
  title: { en: "Ocean", ru: "Океан" },
  sort: 3,
  published: true,
  currentVersion: 1,
  assetCount: 1,
  sizeBytes: 530,
};

const PACK_ASSETS: Record<string, PackAssetRecord[]> = {
  "starter:1": [
    {
      assetId: "bear",
      storagePath: "starter/1/bear.png",
      sha256:
        "843c6d1db7dcd0b540d98002cecea6afcd38930a5f77d7942000ad5459f1a55d",
      sizeBytes: 531,
      accessibilityLabel: {
        en: "Friendly brown bear",
        ru: "Добрый бурый медведь",
      },
    },
  ],
  "ocean-premium:1": [
    {
      assetId: "whale",
      storagePath: "ocean-premium/1/whale.png",
      sha256:
        "605b91ba586fd499e571cbe91f6b81dd951a39bca3dcd6fd7470e8993097129d",
      sizeBytes: 530,
      accessibilityLabel: { en: "Blue whale", ru: "Синий кит" },
    },
  ],
};

function makePacksDeps() {
  const map = new Map<string, PackRecord>([
    [FREE_PACK.id, FREE_PACK],
    [PREMIUM_PACK.id, PREMIUM_PACK],
  ]);
  const logs: string[] = [];
  const logger = {
    info: (m: string) => logs.push(m),
    error: (m: string) => logs.push(m),
  };
  return {
    logs,
    deps: {
      listPublishedPacks: () => Promise.resolve([FREE_PACK, PREMIUM_PACK]),
      getPublishedPack: (id: string) => Promise.resolve(map.get(id) ?? null),
      getPackVersionAssets: (id: string, version: number) =>
        Promise.resolve(PACK_ASSETS[`${id}:${version}`] ?? null),
      createSignedUrls: (paths: readonly string[], ttl: number) => {
        assertEquals(ttl, SIGNED_URL_TTL_SECONDS);
        const signed = new Map<string, string>();
        for (const p of paths) {
          signed.set(
            p,
            `https://example.supabase.co/storage/v1/object/sign/content-packs/${p}?token=sig`,
          );
        }
        return Promise.resolve(signed);
      },
      signingKey: SIGNING_KEY,
      clock: () => NOW,
      logger,
    },
  };
}

Deno.test("entitlements: factory fails closed for unknown verifier mode", () => {
  assertThrows(() =>
    createEntitlementVerifier("appstore", {
      allowedProductIds: ALLOWED_PRODUCTS,
    })
  );
  assertThrows(() =>
    createEntitlementVerifier("", { allowedProductIds: ALLOWED_PRODUCTS })
  );
});

Deno.test("entitlements: mock verifier validates StoreKit fixture JWS", async () => {
  const verifier = new MockEntitlementVerifier({
    allowedProductIds: ALLOWED_PRODUCTS,
    clock: () => NOW,
  });

  const okMonthly = await verifier.verify(undefined, storekitFixtureJws());
  assertEquals(okMonthly.ok, true);
  if (okMonthly.ok) {
    assertEquals(okMonthly.productIds, ["kidsgames.premium.monthly"]);
  }

  const okYearly = await verifier.verify(
    "kidsgames.premium.yearly",
    storekitFixtureJws({ productId: "kidsgames.premium.yearly" }),
  );
  assertEquals(okYearly.ok, true);

  const wrongProduct = await verifier.verify(
    undefined,
    storekitFixtureJws({ productId: "com.other.product" }),
  );
  assertEquals(wrongProduct.ok, false);

  const expired = await verifier.verify(
    undefined,
    storekitFixtureJws({ expiresDate: NOW.getTime() - 1000 }),
  );
  assertEquals(expired.ok, false);

  const revoked = await verifier.verify(
    undefined,
    storekitFixtureJws({ revocationDate: NOW.getTime() - 5000 }),
  );
  assertEquals(revoked.ok, false);

  const malformed = await verifier.verify(undefined, "not-a-jws");
  assertEquals(malformed.ok, false);

  // Empty allow-list must fail closed rather than accepting arbitrary products.
  const emptyAllowList = new MockEntitlementVerifier({
    allowedProductIds: [],
    clock: () => NOW,
  });
  const deniedEmpty = await emptyAllowList.verify(
    undefined,
    storekitFixtureJws(),
  );
  assertEquals(deniedEmpty.ok, false);
  if (!deniedEmpty.ok) {
    assertEquals(deniedEmpty.reason, "unknown_product");
  }
});

Deno.test("entitlements: HMAC token signs, verifies, rejects expired and tampered", async () => {
  const signed = await signToken(
    ["kidsgames.premium.monthly"],
    SIGNING_KEY,
    NOW,
  );
  const verified = await verifyToken(signed.token, SIGNING_KEY, NOW);
  assertEquals(verified?.productIds, ["kidsgames.premium.monthly"]);

  // Token payload contains only productIds and exp (no device/install/user id)
  const [payloadSeg, sigSeg] = signed.token.split(".");
  const rawPayload = JSON.parse(
    atob(payloadSeg.replace(/-/g, "+").replace(/_/g, "/")),
  );
  assertEquals(Object.keys(rawPayload).sort(), ["exp", "productIds"]);

  // Expired after 15 minutes
  const later = new Date(NOW.getTime() + 15 * 60 * 1000);
  assertEquals(await verifyToken(signed.token, SIGNING_KEY, later), null);

  // Tampered signature
  const badSig = `${payloadSeg}.${sigSeg.slice(0, -1)}${
    sigSeg.endsWith("A") ? "B" : "A"
  }`;
  assertEquals(await verifyToken(badSig, SIGNING_KEY, NOW), null);

  // Wrong key
  assertEquals(await verifyToken(signed.token, "different-key", NOW), null);

  // Tampered payload
  const tamperedPayload = b64url({
    productIds: ["kidsgames.premium.yearly"],
    exp: rawPayload.exp,
  });
  assertEquals(
    await verifyToken(`${tamperedPayload}.${sigSeg}`, SIGNING_KEY, NOW),
    null,
  );
});

Deno.test("entitlements endpoint: mints token and never logs transaction", async () => {
  const logs: string[] = [];
  const jws = storekitFixtureJws();
  const res = await handleEntitlements(
    new Request("http://localhost/functions/v1/entitlements/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ transaction: jws }),
    }),
    {
      getVerifier: () =>
        Promise.resolve(
          createEntitlementVerifier("mock", {
            allowedProductIds: ALLOWED_PRODUCTS,
            clock: () => NOW,
          }),
        ),
      signingKey: SIGNING_KEY,
      clock: () => NOW,
      logger: {
        info: (m) => logs.push(m),
        error: (m) => logs.push(m),
      },
    },
  );

  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.productIds, ["kidsgames.premium.monthly"]);
  assertEquals(typeof body.entitlementToken, "string");
  assertEquals(body.expiresAt, "2026-12-21T12:15:00.000Z");
  assertEquals(logs[0].includes(jws), false);
  assertEquals(logs[0].includes(body.entitlementToken), false);

  const badRes = await handleEntitlements(
    new Request("http://localhost/functions/v1/entitlements/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        transaction: storekitFixtureJws({ productId: "unknown.sku" }),
      }),
    }),
    {
      getVerifier: () =>
        Promise.resolve(
          createEntitlementVerifier("mock", {
            allowedProductIds: ALLOWED_PRODUCTS,
            clock: () => NOW,
          }),
        ),
      signingKey: SIGNING_KEY,
      clock: () => NOW,
    },
  );
  assertEquals(badRes.status, 422);
  assertEquals((await badRes.json()).error.code, "invalid_transaction");
});

Deno.test("packs endpoint: lists published packs with productId only on premium", async () => {
  const { deps } = makePacksDeps();
  const res = await handlePacks(
    new Request("http://localhost/functions/v1/packs?game=find_a_pair"),
    deps,
  );
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.packs.length, 2);
  assertEquals(body.packs[0].productId, undefined);
  assertEquals(body.packs[0].productIds, undefined);
  assertEquals(body.packs[0].thumbnailPath, "starter/thumb.png");
  assertEquals(body.packs[1].productId, "kidsgames.premium.monthly");
  assertEquals(body.packs[1].productIds, ALLOWED_PRODUCTS);
});

Deno.test("packs endpoint: seasonal freeWindow allows download inside [start, end) only", async () => {
  const seasonalPack: PackCatalogEntry = {
    ...PREMIUM_PACK,
    id: "new-year-seasonal",
    freeWindow: {
      start: "2026-12-20T00:00:00Z",
      end: "2027-01-10T00:00:00Z",
    },
  };
  const makeSeasonalDeps = (atIso: string) => ({
    listPublishedPacks: () => Promise.resolve([seasonalPack]),
    getPublishedPack: (id: string) =>
      Promise.resolve(id === seasonalPack.id ? seasonalPack : null),
    getPackVersionAssets: (id: string, version: number) =>
      Promise.resolve(
        id === seasonalPack.id && version === 1
          ? PACK_ASSETS["ocean-premium:1"]
          : null,
      ),
    createSignedUrls: (paths: readonly string[]) => {
      const signed = new Map<string, string>();
      for (const p of paths) {
        signed.set(p, `https://example.supabase.co/${p}?token=sig`);
      }
      return Promise.resolve(signed);
    },
    signingKey: SIGNING_KEY,
    clock: () => new Date(atIso),
  });

  // Helper interval semantics: [start, end)
  assertEquals(
    isFreeWindowActive(
      seasonalPack.freeWindow,
      new Date("2026-12-19T23:59:59Z"),
    ),
    false,
  );
  assertEquals(
    isFreeWindowActive(
      seasonalPack.freeWindow,
      new Date("2026-12-20T00:00:00Z"),
    ),
    true,
  );
  assertEquals(
    isFreeWindowActive(
      seasonalPack.freeWindow,
      new Date("2027-01-10T00:00:00Z"),
    ),
    false,
  );

  // List exposes freeWindow
  const listRes = await handlePacks(
    new Request("http://localhost/functions/v1/packs?game=find_a_pair"),
    makeSeasonalDeps("2026-12-25T12:00:00Z"),
  );
  assertEquals(listRes.status, 200);
  const listBody = await listRes.json();
  assertEquals(listBody.packs[0].freeWindow, seasonalPack.freeWindow);

  // Inside window: succeeds without entitlement token
  const activeRes = await handlePacks(
    new Request(
      "http://localhost/functions/v1/packs/new-year-seasonal/download",
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ version: 1 }),
      },
    ),
    makeSeasonalDeps("2026-12-25T12:00:00Z"),
  );
  assertEquals(activeRes.status, 200);

  // Before start: 403 entitlement_required
  const beforeRes = await handlePacks(
    new Request(
      "http://localhost/functions/v1/packs/new-year-seasonal/download",
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ version: 1 }),
      },
    ),
    makeSeasonalDeps("2026-12-19T23:59:59Z"),
  );
  assertEquals(beforeRes.status, 403);

  // At exact end: 403 entitlement_required
  const endRes = await handlePacks(
    new Request(
      "http://localhost/functions/v1/packs/new-year-seasonal/download",
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ version: 1 }),
      },
    ),
    makeSeasonalDeps("2027-01-10T00:00:00Z"),
  );
  assertEquals(endRes.status, 403);

  // After window with valid subscription token: allowed
  const validSigned = await signToken(
    ["kidsgames.premium.monthly"],
    SIGNING_KEY,
    new Date("2027-01-12T00:00:00Z"),
  );
  const subRes = await handlePacks(
    new Request(
      "http://localhost/functions/v1/packs/new-year-seasonal/download",
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          version: 1,
          entitlementToken: validSigned.token,
        }),
      },
    ),
    makeSeasonalDeps("2027-01-12T00:00:00Z"),
  );
  assertEquals(subRes.status, 200);
});

Deno.test("packs endpoint: free download without token, premium gating, unknown pack/version", async () => {
  const { deps, logs } = makePacksDeps();

  // Free pack without token succeeds
  const freeRes = await handlePacks(
    new Request("http://localhost/functions/v1/packs/starter/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    }),
    deps,
  );
  assertEquals(freeRes.status, 200);
  const manifest = await freeRes.json();
  assertEquals(manifest.packId, "starter");
  assertEquals(manifest.expiresAt, "2026-12-21T12:10:00.000Z");
  assertEquals(manifest.assets[0].id, "bear");
  assertEquals(JSON.parse(logs[0]).route, "POST /packs/:packId/download");

  // Premium without token -> 403
  const missingTok = await handlePacks(
    new Request("http://localhost/functions/v1/packs/ocean-premium/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    }),
    deps,
  );
  assertEquals(missingTok.status, 403);
  assertEquals((await missingTok.json()).error.code, "entitlement_required");

  // Premium with expired token -> 403
  const expiredSigned = await signToken(
    ["kidsgames.premium.monthly"],
    SIGNING_KEY,
    new Date(NOW.getTime() - 20 * 60 * 1000),
  );
  const expiredTok = await handlePacks(
    new Request("http://localhost/functions/v1/packs/ocean-premium/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        version: 1,
        entitlementToken: expiredSigned.token,
      }),
    }),
    deps,
  );
  assertEquals(expiredTok.status, 403);
  assertEquals((await expiredTok.json()).error.code, "entitlement_required");

  // Premium with wrong product token -> 403
  const wrongSigned = await signToken(["other.product"], SIGNING_KEY, NOW);
  const wrongTok = await handlePacks(
    new Request("http://localhost/functions/v1/packs/ocean-premium/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1, entitlementToken: wrongSigned.token }),
    }),
    deps,
  );
  assertEquals(wrongTok.status, 403);

  // Premium with valid token succeeds
  const validSigned = await signToken(
    ["kidsgames.premium.yearly"],
    SIGNING_KEY,
    NOW,
  );
  const okPremium = await handlePacks(
    new Request("http://localhost/functions/v1/packs/ocean-premium/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1, entitlementToken: validSigned.token }),
    }),
    deps,
  );
  assertEquals(okPremium.status, 200);
  assertEquals((await okPremium.json()).packId, "ocean-premium");
  assertEquals(logs.some((line) => line.includes(validSigned.token)), false);

  // Unknown pack -> 404 unknown_pack
  const unknownPack = await handlePacks(
    new Request("http://localhost/functions/v1/packs/missing-pack/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    }),
    deps,
  );
  assertEquals(unknownPack.status, 404);
  assertEquals((await unknownPack.json()).error.code, "unknown_pack");

  // Unknown version -> 404 unknown_version
  const unknownVer = await handlePacks(
    new Request("http://localhost/functions/v1/packs/starter/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 99 }),
    }),
    deps,
  );
  assertEquals(unknownVer.status, 404);
  assertEquals((await unknownVer.json()).error.code, "unknown_version");

  // Unknown field -> 400 invalid_request
  const extraField = await handlePacks(
    new Request("http://localhost/functions/v1/packs/starter/download", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ version: 1, deviceId: "nope" }),
    }),
    deps,
  );
  assertEquals(extraField.status, 400);
  assertEquals((await extraField.json()).error.code, "invalid_request");
});

Deno.test("entitlements: caches allowed product IDs within TTL, deduplicates, and skips failed loads", async () => {
  let now = 1_000;
  let calls = 0;
  let failNext = false;
  let resolveSlow: ((ids: string[]) => void) | undefined;

  const loader = createCachedProductIdsLoader(
    () => {
      calls += 1;
      if (failNext) {
        return Promise.reject(new Error("transient db error"));
      }
      if (calls === 2) {
        return new Promise<string[]>((resolve) => {
          resolveSlow = resolve;
        });
      }
      return Promise.resolve([`prod.${calls}`]);
    },
    { ttlMs: ALLOWED_PRODUCT_IDS_TTL_MS, nowMs: () => now },
  );

  // First load populates cache; subsequent call within TTL reuses it.
  assertEquals(await loader(), ["prod.1"]);
  now += ALLOWED_PRODUCT_IDS_TTL_MS - 1;
  assertEquals(await loader(), ["prod.1"]);
  assertEquals(calls, 1);

  // After TTL expires, concurrent callers share one in-flight load.
  now += 1;
  const p1 = loader();
  const p2 = loader();
  assertEquals(calls, 2);
  resolveSlow?.(["prod.2"]);
  assertEquals(await p1, ["prod.2"]);
  assertEquals(await p2, ["prod.2"]);

  // Failed refresh does not overwrite cache or stick as a failure.
  now += ALLOWED_PRODUCT_IDS_TTL_MS;
  failNext = true;
  let rejected = false;
  try {
    await loader();
  } catch {
    rejected = true;
  }
  assertEquals(rejected, true);
  failNext = false;
  assertEquals(await loader(), ["prod.4"]);
  assertEquals(calls, 4);
});
