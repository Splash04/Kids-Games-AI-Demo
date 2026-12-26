import { isSemVer } from "./validate.ts";

export interface EnvReader {
  get(key: string): string | undefined;
}

export interface DbEnv {
  supabaseUrl: string;
  supabaseServiceRoleKey: string;
}

export interface EntitlementEnv {
  verifier: "mock";
  signingKey: string;
}

export interface InsightsEnv {
  minCohort: number;
  top1MinCohort: number;
}

export function readRequiredEnv(env: EnvReader, key: string): string {
  const value = env.get(key)?.trim();
  if (!value) {
    throw new Error(`Missing required environment variable: ${key}`);
  }
  return value;
}

export function readOptionalIntEnv(
  env: EnvReader,
  key: string,
  fallback: number,
  bounds: { min: number; max?: number },
): number {
  const raw = env.get(key)?.trim();
  if (!raw) {
    return fallback;
  }
  if (!/^[0-9]+$/.test(raw)) {
    throw new Error(`Environment variable ${key} must be an integer`);
  }
  const parsed = Number.parseInt(raw, 10);
  if (
    !Number.isSafeInteger(parsed) ||
    parsed < bounds.min ||
    (bounds.max !== undefined && parsed > bounds.max)
  ) {
    throw new Error(`Environment variable ${key} is out of allowed bounds`);
  }
  return parsed;
}

export function loadDbEnv(env: EnvReader = Deno.env): DbEnv {
  return {
    supabaseUrl: readRequiredEnv(env, "SUPABASE_URL"),
    supabaseServiceRoleKey: readRequiredEnv(env, "SUPABASE_SERVICE_ROLE_KEY"),
  };
}

export function loadApiVersion(env: EnvReader = Deno.env): string {
  const version = env.get("API_VERSION")?.trim() || "1.0.0";
  if (!isSemVer(version)) {
    throw new Error("Environment variable API_VERSION must be valid semver");
  }
  return version;
}

export const MIN_HOSTED_SIGNING_KEY_BYTES = 32;
const LOCAL_APP_ENVS = new Set(["local", "dev"]);
const utf8Encoder = new TextEncoder();

export function isLocalAppEnv(env: EnvReader = Deno.env): boolean {
  const appEnv = env.get("APP_ENV")?.trim().toLowerCase() ?? "";
  return LOCAL_APP_ENVS.has(appEnv);
}

/**
 * Fails closed unless ENTITLEMENT_VERIFIER is explicitly set to "mock" in APP_ENV=local|dev.
 * Update only when a verified App Store Server API verifier is implemented.
 */
export function loadEntitlementEnv(
  env: EnvReader = Deno.env,
): EntitlementEnv {
  const verifier = readRequiredEnv(env, "ENTITLEMENT_VERIFIER");
  if (verifier !== "mock") {
    throw new Error(
      `Unsupported ENTITLEMENT_VERIFIER "${verifier}"; failing closed`,
    );
  }
  if (!isLocalAppEnv(env)) {
    throw new Error(
      'ENTITLEMENT_VERIFIER="mock" requires APP_ENV=local or APP_ENV=dev; failing closed',
    );
  }
  return {
    verifier: "mock",
    signingKey: loadSigningKey(env),
  };
}

export function loadSigningKey(env: EnvReader = Deno.env): string {
  const signingKey = readRequiredEnv(env, "ENTITLEMENT_SIGNING_KEY");
  if (
    !isLocalAppEnv(env) &&
    utf8Encoder.encode(signingKey).byteLength < MIN_HOSTED_SIGNING_KEY_BYTES
  ) {
    throw new Error(
      `ENTITLEMENT_SIGNING_KEY must be at least ${MIN_HOSTED_SIGNING_KEY_BYTES} bytes in hosted environments`,
    );
  }
  return signingKey;
}

export function loadInsightsEnv(env: EnvReader = Deno.env): InsightsEnv {
  const minCohort = readOptionalIntEnv(env, "INSIGHTS_MIN_COHORT", 20, {
    min: 1,
  });
  const top1MinCohort = readOptionalIntEnv(
    env,
    "INSIGHTS_TOP1_MIN_COHORT",
    100,
    { min: minCohort },
  );
  return { minCohort, top1MinCohort };
}
