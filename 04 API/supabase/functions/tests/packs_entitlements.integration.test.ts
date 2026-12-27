import { assertEquals } from "@std/assert";
import { getApiTestConfig } from "./integration_env.ts";

function b64url(obj: unknown): string {
  const bytes = new TextEncoder().encode(JSON.stringify(obj));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/g,
    "",
  );
}

Deno.test("integration: list packs, free download, premium gated by verifyEntitlement", async () => {
  const { baseUrl, headers } = await getApiTestConfig();

  const listRes = await fetch(
    `${baseUrl}/functions/v1/packs?game=find_a_pair`,
    {
      headers,
    },
  );
  assertEquals(listRes.status, 200);
  const catalog = await listRes.json();
  assertEquals(catalog.packs.length >= 3, true);

  // Free pack download without token
  const freeRes = await fetch(
    `${baseUrl}/functions/v1/packs/starter/download`,
    {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    },
  );
  assertEquals(freeRes.status, 200);
  const freeManifest = await freeRes.json();
  assertEquals(freeManifest.packId, "starter");
  assertEquals(freeManifest.assets.length > 0, true);

  // Premium pack without token -> 403
  const deniedRes = await fetch(
    `${baseUrl}/functions/v1/packs/ocean-premium/download`,
    {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify({ version: 1 }),
    },
  );
  assertEquals(deniedRes.status, 403);
  assertEquals((await deniedRes.json()).error.code, "entitlement_required");

  // Verify mock StoreKit transaction -> download premium pack
  const jws = `${b64url({ alg: "ES256", typ: "JWT" })}.${
    b64url({
      productId: "kidsgames.premium.monthly",
      expiresDate: Date.now() + 86_400_000,
    })
  }.mock-signature`;

  const verifyRes = await fetch(`${baseUrl}/functions/v1/entitlements/verify`, {
    method: "POST",
    headers: { ...headers, "content-type": "application/json" },
    body: JSON.stringify({ transaction: jws }),
  });
  assertEquals(verifyRes.status, 200);
  const verified = await verifyRes.json();

  const premiumRes = await fetch(
    `${baseUrl}/functions/v1/packs/ocean-premium/download`,
    {
      method: "POST",
      headers: { ...headers, "content-type": "application/json" },
      body: JSON.stringify({
        version: 1,
        entitlementToken: verified.entitlementToken,
      }),
    },
  );
  assertEquals(premiumRes.status, 200);
  const premiumManifest = await premiumRes.json();
  assertEquals(premiumManifest.packId, "ocean-premium");
  assertEquals(premiumManifest.assets.length > 0, true);
});
