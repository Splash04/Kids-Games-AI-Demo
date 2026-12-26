import { ApiError, errorBody } from "./errors.ts";

export interface Logger {
  info(message: string): void;
  error(message: string): void;
}

export const defaultLogger: Logger = {
  info: (message: string) => console.log(message),
  error: (message: string) => console.error(message),
};

export function json(
  body: unknown,
  status = 200,
  extraHeaders?: HeadersInit,
): Response {
  const headers = new Headers(extraHeaders);
  headers.set("content-type", "application/json; charset=utf-8");
  if (!headers.has("cache-control")) {
    headers.set("cache-control", "no-store");
  }
  return new Response(JSON.stringify(body), { status, headers });
}

export function errorResponse(err: unknown): Response {
  if (err instanceof ApiError) {
    return json(errorBody(err.code, err.message), err.status);
  }
  return json(errorBody("internal", "Internal server error."), 500);
}

export function requireMethod(
  req: Request,
  allowed: readonly string[],
): void {
  if (!allowed.includes(req.method.toUpperCase())) {
    throw new ApiError(
      "method_not_allowed",
      `Method ${req.method} is not allowed.`,
    );
  }
}

/**
 * Extract the subpath relative to a Supabase Edge Function mount point.
 * Supports `/functions/v1/<name>/...` and `/<name>/...` as well as `/...`.
 * Always returns `""` for the root path or a normalized path starting with `/`.
 */
export function subpathOf(url: URL, functionName: string): string {
  let path = url.pathname.replace(/\/{2,}/g, "/");
  const prefixes = [`/functions/v1/${functionName}`, `/${functionName}`];
  for (const prefix of prefixes) {
    if (path === prefix) {
      return "";
    }
    if (path.startsWith(`${prefix}/`)) {
      path = path.slice(prefix.length);
      break;
    }
  }
  if (path === "/" || path === "") {
    return "";
  }
  const normalized = path.replace(/\/+$/, "");
  return normalized.startsWith("/") ? normalized : `/${normalized}`;
}

/**
 * Privacy-safe access log: emits route template, HTTP status, and duration only.
 * Never logs headers, query strings, bodies, IP addresses, or user agents.
 */
export function logAccess(
  logger: Logger,
  route: string,
  status: number,
  durationMs: number,
): void {
  const line = JSON.stringify({
    route,
    status,
    durationMs: Math.max(0, Math.round(durationMs)),
  });
  if (status >= 500) {
    logger.error(line);
  } else {
    logger.info(line);
  }
}

export interface AccessLogOptions {
  logger?: Logger;
  nowMs?: () => number;
}

export function withAccessLog(
  routeFor: (req: Request) => string,
  handler: (req: Request) => Promise<Response>,
  options: AccessLogOptions = {},
): (req: Request) => Promise<Response> {
  const logger = options.logger ?? defaultLogger;
  const nowMs = options.nowMs ?? (() => performance.now());

  return async (req: Request): Promise<Response> => {
    const start = nowMs();
    const route = routeFor(req);
    let response: Response;
    try {
      response = await handler(req);
    } catch (err) {
      response = errorResponse(err);
    }
    logAccess(logger, route, response.status, nowMs() - start);
    return response;
  };
}
