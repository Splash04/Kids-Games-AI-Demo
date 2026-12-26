import type { components } from "../_shared/contract.gen.ts";
import { createServiceClient, type DbClient } from "../_shared/db.ts";
import { loadApiVersion, loadDbEnv } from "../_shared/env.ts";
import {
  json,
  type Logger,
  requireMethod,
  withAccessLog,
} from "../_shared/http.ts";
import { parseQuery } from "../_shared/validate.ts";

export type HealthResponse = components["schemas"]["HealthResponse"];

export interface HealthDeps {
  pingDb: () => Promise<boolean>;
  version: string;
  logger?: Logger;
  nowMs?: () => number;
}

export function handleHealth(
  req: Request,
  deps: HealthDeps,
): Promise<Response> {
  const wrapped = withAccessLog(
    (r) => `${r.method.toUpperCase()} /health`,
    async (r) => {
      requireMethod(r, ["GET"]);
      parseQuery(new URL(r.url), []);

      let dbOk = false;
      try {
        dbOk = await deps.pingDb();
      } catch {
        dbOk = false;
      }

      const body: HealthResponse = {
        status: "ok",
        db: dbOk ? "ok" : "down",
        version: deps.version,
      };
      return json(body, 200);
    },
    { logger: deps.logger, nowMs: deps.nowMs },
  );

  return wrapped(req);
}

/**
 * Executes a minimal read query through the service-role client to verify
 * Postgres reachability and keep the free-tier database active.
 */
async function pingDatabase(client: DbClient): Promise<boolean> {
  const { error } = await client.from("remote_config").select("key").limit(1);
  return error === null;
}

if (import.meta.main) {
  const client = createServiceClient(loadDbEnv());
  const version = loadApiVersion();
  Deno.serve((req) =>
    handleHealth(req, {
      pingDb: () => pingDatabase(client),
      version,
    })
  );
}
