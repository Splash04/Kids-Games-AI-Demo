import { ApiError } from "./errors.ts";

const SEMVER_RE = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/;
const ISO_WEEK_RE = /^[0-9]{4}-W(0[1-9]|[1-4][0-9]|5[0-3])$/;
const PACK_ID_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isSemVer(value: string): boolean {
  return SEMVER_RE.test(value);
}

export function isIsoWeek(value: string): boolean {
  return ISO_WEEK_RE.test(value);
}

export function isPackId(value: string): boolean {
  return value.length >= 1 && value.length <= 64 && PACK_ID_RE.test(value);
}

export function isUuid(value: string): boolean {
  return UUID_RE.test(value);
}

export function isPlainObject(
  value: unknown,
): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * Parse query parameters while enforcing an allowlist (rejects unknown and duplicate keys).
 */
export function parseQuery(
  url: URL,
  allowedKeys: readonly string[],
): Record<string, string> {
  const allowed = new Set(allowedKeys);
  const result: Record<string, string> = {};

  for (const [key, value] of url.searchParams.entries()) {
    if (!allowed.has(key)) {
      throw new ApiError("invalid_request", `Unknown query parameter: ${key}.`);
    }
    if (Object.hasOwn(result, key)) {
      throw new ApiError(
        "invalid_request",
        `Duplicate query parameter: ${key}.`,
      );
    }
    result[key] = value;
  }

  return result;
}

/**
 * Parse a JSON object request body while enforcing `additionalProperties: false`.
 */
export async function parseJsonObject(
  req: Request,
  allowedKeys: readonly string[],
): Promise<Record<string, unknown>> {
  const contentType = req.headers.get("content-type");
  if (contentType !== null) {
    const mediaType = contentType.split(";", 1)[0].trim().toLowerCase();
    if (mediaType !== "application/json") {
      throw new ApiError("invalid_request", "Content-Type must be JSON.");
    }
  }

  let parsed: unknown;
  try {
    parsed = await req.json();
  } catch {
    throw new ApiError("invalid_request", "Request body must be valid JSON.");
  }

  if (!isPlainObject(parsed)) {
    throw new ApiError(
      "invalid_request",
      "Request body must be a JSON object.",
    );
  }

  const allowed = new Set(allowedKeys);
  for (const key of Object.keys(parsed)) {
    if (!allowed.has(key)) {
      throw new ApiError("invalid_request", `Unknown field: ${key}.`);
    }
  }

  return parsed;
}

export function requireString(
  obj: Record<string, unknown>,
  key: string,
  options: { minLength?: number } = {},
): string {
  const value = obj[key];
  if (typeof value !== "string") {
    throw new ApiError("invalid_request", `Field ${key} must be a string.`);
  }
  const minLength = options.minLength ?? 1;
  if (value.length < minLength) {
    throw new ApiError(
      "invalid_request",
      `Field ${key} must be at least ${minLength} character(s).`,
    );
  }
  return value;
}

export function optionalNonEmptyString(
  obj: Record<string, unknown>,
  key: string,
): string | undefined {
  if (!Object.hasOwn(obj, key) || obj[key] === undefined) {
    return undefined;
  }
  const value = obj[key];
  if (typeof value !== "string" || value.length < 1) {
    throw new ApiError(
      "invalid_request",
      `Field ${key} must be a non-empty string.`,
    );
  }
  return value;
}

export function requirePositiveInt(
  obj: Record<string, unknown>,
  key: string,
): number {
  const value = obj[key];
  if (typeof value !== "number" || !Number.isInteger(value) || value < 1) {
    throw new ApiError(
      "invalid_request",
      `Field ${key} must be a positive integer.`,
    );
  }
  return value;
}
