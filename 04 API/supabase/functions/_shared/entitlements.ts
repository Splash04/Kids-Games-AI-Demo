export const ENTITLEMENT_TOKEN_TTL_SECONDS = 15 * 60;

export type EntitlementResult =
  | { ok: true; productIds: string[]; expiresAt: Date }
  | { ok: false; reason: string };

export interface EntitlementVerifier {
  verify(
    productId: string | undefined,
    transaction: string,
  ): Promise<EntitlementResult>;
}

export interface VerifiedEntitlementToken {
  productIds: string[];
  exp: number;
}

export interface SignedEntitlementToken {
  token: string;
  expiresAt: string;
}

const encoder = new TextEncoder();
const decoder = new TextDecoder();

function bytesToBase64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/g,
    "",
  );
}

function base64UrlToBytes(input: string): Uint8Array<ArrayBuffer> | null {
  if (!input || !/^[A-Za-z0-9_-]+$/.test(input)) {
    return null;
  }
  const padLen = (4 - (input.length % 4)) % 4;
  const base64 = input.replace(/-/g, "+").replace(/_/g, "/") +
    "=".repeat(padLen);
  try {
    const binary = atob(base64);
    const bytes = new Uint8Array(new ArrayBuffer(binary.length));
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  } catch {
    return null;
  }
}

async function importHmacKey(signingKey: string): Promise<CryptoKey> {
  if (!signingKey) {
    throw new Error("Entitlement signing key must not be empty");
  }
  return await crypto.subtle.importKey(
    "raw",
    encoder.encode(signingKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );
}

export interface MockVerifierOptions {
  allowedProductIds: readonly string[];
  clock?: () => Date;
}

/**
 * Local/demo verifier that decodes a StoreKit 2 JWS payload WITHOUT verifying
 * Apple's signature (Xcode StoreKit testing transactions are not Apple-signed).
 * Never logs the transaction string or decoded payload.
 */
export class MockEntitlementVerifier implements EntitlementVerifier {
  readonly #allowedProductIds: Set<string>;
  readonly #clock: () => Date;

  constructor(options: MockVerifierOptions) {
    this.#allowedProductIds = new Set(options.allowedProductIds);
    this.#clock = options.clock ?? (() => new Date());
  }

  verify(
    productId: string | undefined,
    transaction: string,
  ): Promise<EntitlementResult> {
    const parts = transaction.split(".");
    if (parts.length !== 3 || parts.some((p) => p.length === 0)) {
      return Promise.resolve({ ok: false, reason: "malformed_jws" });
    }

    const headerBytes = base64UrlToBytes(parts[0]);
    const payloadBytes = base64UrlToBytes(parts[1]);
    const signatureBytes = base64UrlToBytes(parts[2]);
    if (!headerBytes || !payloadBytes || !signatureBytes) {
      return Promise.resolve({ ok: false, reason: "invalid_encoding" });
    }

    let payload: unknown;
    try {
      payload = JSON.parse(decoder.decode(payloadBytes));
    } catch {
      return Promise.resolve({ ok: false, reason: "invalid_payload_json" });
    }

    if (
      typeof payload !== "object" || payload === null || Array.isArray(payload)
    ) {
      return Promise.resolve({ ok: false, reason: "invalid_payload_shape" });
    }

    const record = payload as Record<string, unknown>;
    if (typeof record.productId !== "string" || record.productId.length === 0) {
      return Promise.resolve({ ok: false, reason: "missing_product_id" });
    }

    if (productId !== undefined && record.productId !== productId) {
      return Promise.resolve({ ok: false, reason: "product_mismatch" });
    }

    if (!this.#allowedProductIds.has(record.productId)) {
      return Promise.resolve({ ok: false, reason: "unknown_product" });
    }

    if (
      record.revocationDate !== undefined &&
      record.revocationDate !== null
    ) {
      return Promise.resolve({ ok: false, reason: "transaction_revoked" });
    }

    if (
      typeof record.expiresDate !== "number" ||
      !Number.isFinite(record.expiresDate)
    ) {
      return Promise.resolve({ ok: false, reason: "missing_expiry" });
    }

    const nowMs = this.#clock().getTime();
    if (record.expiresDate <= nowMs) {
      return Promise.resolve({ ok: false, reason: "transaction_expired" });
    }

    return Promise.resolve({
      ok: true,
      productIds: [record.productId],
      expiresAt: new Date(record.expiresDate),
    });
  }
}

/**
 * Factory for entitlement verifiers. Fails closed for any mode other than "mock".
 */
export function createEntitlementVerifier(
  mode: string,
  options: MockVerifierOptions,
): EntitlementVerifier {
  if (mode === "mock") {
    return new MockEntitlementVerifier(options);
  }
  throw new Error(`Unsupported ENTITLEMENT_VERIFIER "${mode}"; failing closed`);
}

/**
 * Signs a short-lived HMAC-SHA256 entitlement token containing only `{ productIds, exp }`.
 * No install, user, or device identifier is included.
 */
export async function signToken(
  productIds: readonly string[],
  signingKey: string,
  now: Date = new Date(),
  ttlSeconds: number = ENTITLEMENT_TOKEN_TTL_SECONDS,
): Promise<SignedEntitlementToken> {
  const uniqueProductIds = [
    ...new Set(productIds.filter((id) => id.length > 0)),
  ]
    .sort();
  if (uniqueProductIds.length === 0) {
    throw new Error("Cannot sign entitlement token with empty productIds");
  }
  if (!Number.isInteger(ttlSeconds) || ttlSeconds < 1) {
    throw new Error("ttlSeconds must be a positive integer");
  }

  const exp = Math.floor(now.getTime() / 1000) + ttlSeconds;
  const payloadBytes = encoder.encode(
    JSON.stringify({ productIds: uniqueProductIds, exp }),
  );
  const payloadSegment = bytesToBase64Url(payloadBytes);

  const key = await importHmacKey(signingKey);
  const sigBuffer = await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode(payloadSegment),
  );
  const sigSegment = bytesToBase64Url(new Uint8Array(sigBuffer));

  return {
    token: `${payloadSegment}.${sigSegment}`,
    expiresAt: new Date(exp * 1000).toISOString(),
  };
}

/**
 * Verifies an HMAC-SHA256 entitlement token and checks its expiration.
 * Returns `null` if malformed, tampered, expired, or carrying unexpected claims.
 */
export async function verifyToken(
  token: string,
  signingKey: string,
  now: Date = new Date(),
): Promise<VerifiedEntitlementToken | null> {
  const parts = token.split(".");
  if (parts.length !== 2 || !parts[0] || !parts[1]) {
    return null;
  }

  const [payloadSegment, sigSegment] = parts;
  const sigBytes = base64UrlToBytes(sigSegment);
  const payloadBytes = base64UrlToBytes(payloadSegment);
  if (!sigBytes || !payloadBytes) {
    return null;
  }

  let valid: boolean;
  try {
    const key = await importHmacKey(signingKey);
    valid = await crypto.subtle.verify(
      "HMAC",
      key,
      sigBytes,
      encoder.encode(payloadSegment),
    );
  } catch {
    return null;
  }
  if (!valid) {
    return null;
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(decoder.decode(payloadBytes));
  } catch {
    return null;
  }

  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    return null;
  }

  const record = parsed as Record<string, unknown>;
  const keys = Object.keys(record);
  if (
    keys.length !== 2 ||
    !Object.hasOwn(record, "productIds") ||
    !Object.hasOwn(record, "exp")
  ) {
    return null;
  }

  if (
    !Array.isArray(record.productIds) ||
    record.productIds.length === 0 ||
    record.productIds.some((id) => typeof id !== "string" || id.length === 0)
  ) {
    return null;
  }

  if (
    typeof record.exp !== "number" ||
    !Number.isInteger(record.exp) ||
    record.exp <= Math.floor(now.getTime() / 1000)
  ) {
    return null;
  }

  return {
    productIds: record.productIds as string[],
    exp: record.exp,
  };
}

export function tokenCoversPack(
  verified: VerifiedEntitlementToken,
  packProductIds: readonly string[],
): boolean {
  const allowed = new Set(packProductIds);
  return verified.productIds.some((id) => allowed.has(id));
}
