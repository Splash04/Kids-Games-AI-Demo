---
name: add-endpoint
description: Contract-first procedure to add or change a Kids-Games API endpoint — edit OpenAPI, lint, check breaking changes, regenerate Swift and TypeScript clients, implement handler and tests, update contract docs, and verify. Use when asked to "add an endpoint", "add-endpoint", "change the API contract", "update openapi.yaml", or "add a Supabase edge function".
---

# Add or change an API endpoint

Owns the contract-first workflow from `04 API/contract/openapi.yaml` through generated clients, Edge
Function implementation, tests, and `.okf/api/contract.md`. Refuses to edit generated files by hand
or ship a breaking change under an existing function version.

## Hard rules

1. **Contract first.** Edit `04 API/contract/openapi.yaml` before touching handlers or clients;
   never edit `contract.gen.ts`, `database.gen.ts`, or `KidsGamesAPIClient/Generated/*` by hand.
2. **No silent breaking changes.** Run `oasdiff breaking` against `origin/main`; if breaking, bump
   the major `info.version` and add a new versioned function name (e.g., `packs-v2`), keeping the old
   endpoint until `minimumSupportedVersion` moves past it (`.okf/api/architecture.md`).
3. **Privacy by schema.** Every request schema sets `additionalProperties: false`. Never log or
   store IP addresses, user agents, request bodies, or headers.
4. **Findings are not failures.** Exit 1 from lint, breaking-change check, or `run_check.sh api`
   means findings to fix; never retry a failing check unchanged.
5. **Keep docs in sync.** Update `.okf/api/contract.md` in the same change as `openapi.yaml`.

## Arguments

| Arg | Effect |
|---|---|
| *(none)* | Execute the full contract-first workflow for the requested endpoint change |

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | contract | Edit `04 API/contract/openapi.yaml` (operationId, schemas with `additionalProperties: false`, shared `Error` responses, response `examples`) |
| 2 | lint | `redocly lint --config "04 API/contract/redocly.yaml" "04 API/contract/openapi.yaml"` |
| 3 | breaking | `git fetch -q origin main 2>/dev/null || true; if git cat-file -e origin/main:"04 API/contract/openapi.yaml" 2>/dev/null; then oasdiff breaking <(git show origin/main:"04 API/contract/openapi.yaml") "04 API/contract/openapi.yaml"; else echo "SKIPPED: no baseline contract on origin/main"; fi` — breaking diff → bump major `info.version` and add a new versioned function name |
| 4 | codegen | `if [ -x scripts/api/codegen.sh ]; then scripts/api/codegen.sh all; else echo "NOT CONFIGURED: scripts/api/codegen.sh (planned in KG-113/KG-114)"; fi` |
| 5 | implement | Implement thin router `04 API/supabase/functions/<name>/index.ts` delegating to a pure handler accepting injected fakes (`db`, `storage`, `verifier`, `clock`) |
| 6 | unit-test | Add unit tests with fakes under `04 API/supabase/functions/tests/` covering happy path, validation (400), error codes, and privacy rules |
| 7 | integration | Add an integration test (`*integration*.test.ts`) against the local stack (reuse response `examples` from `openapi.yaml`) |
| 8 | docs | Update `.okf/api/contract.md` so endpoints, schemas, and error codes match `openapi.yaml` |
| 9 | verify | `./scripts/agent/run_check.sh api` |

## Unattended behaviour

Stop and report when `oasdiff breaking` finds an unintended breaking change, when the task requires
regenerated clients and `scripts/api/codegen.sh` is missing, or when Docker is required for
integration tests and unavailable. Before KG-113/KG-114 land, a missing `codegen.sh` is expected
and logged as `NOT CONFIGURED`.

## Exit codes

| Code | Means | Do |
|---|---|---|
| 0 | ok | continue |
| 1 | findings or breaking change | fix the cause and re-run once — **do not retry unchanged** |
| 2 | setup error | stop; report the missing tool or environment |

## Report

```
STATUS:    done | blocked | findings
CONTRACT:  <redocly lint verdict>
BREAKING:  <oasdiff verdict | skipped (new contract)>
CODEGEN:   <scripts/api/codegen.sh verdict | NOT CONFIGURED>
TESTS:     <./scripts/agent/run_check.sh api verdict line>
DOCS:      .okf/api/contract.md updated | unchanged
NEXT:      <the one thing the caller should do now>
```
