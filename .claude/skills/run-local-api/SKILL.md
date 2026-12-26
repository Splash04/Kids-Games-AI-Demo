---
name: run-local-api
description: Starts, inspects, resets, or stops the local Supabase API stack under 04 API and configures the iOS simulator endpoint. Use when asked to "start the local API", "run local API", "run-local-api", "reset local database", "serve edge functions", "stop local API", or point the simulator at the local backend.
---

# Run local API

Owns starting, checking, configuring, resetting, serving, and stopping the local Supabase stack in
`04 API/` through `scripts/api/local.sh`. Refuses to edit hosted projects, deploy functions, or print
secret values.

## Hard rules

1. **Always check prerequisites first.** Running `start` without Docker or mise tools produces noisy
   stack errors; `scripts/api/local.sh doctor` gives one exact install hint.
2. **Never print or commit `API.local.xcconfig` or `04 API/.env`.** Local keys stay gitignored and
   are written only by `scripts/api/local.sh env`.
3. **Leave the API optional.** If Docker is unavailable, report `SETUP ERROR` and stop — the iOS app
   continues to work offline without a running stack.
4. **Every factual line in the report carries its source** — a verdict line from
   `scripts/api/local.sh` or the documented local URL.

## Arguments

| Arg | Effect |
|---|---|
| *(none)* | Run `doctor`, `start`, and `env`, then report local URLs and enabled app features |
| `reset` | Run `scripts/api/local.sh reset` after ensuring the stack is running |
| `serve` | Start `scripts/api/local.sh serve` for hot-reloading Edge Functions |
| `stop` | Run `scripts/api/local.sh stop` |

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | doctor | `scripts/api/local.sh doctor` — exit 2 stops here with the install command |
| 2 | start | `scripts/api/local.sh start` (starts Supabase, resets migrations + seed, runs `seed_assets.sh` if present) |
| 3 | env | `scripts/api/local.sh env` (writes gitignored `03 iOS/Config/API.local.xcconfig`) |
| 4 | report | Report `http://127.0.0.1:54321`, function base `http://127.0.0.1:54321/functions/v1`, Studio `http://127.0.0.1:54323`, and which app features are configured (`contentPacks`, `parentInsights`, remote config — see `.okf/api/local-development.md`) |
| 5 | optional | On request: `scripts/api/local.sh reset`, `scripts/api/local.sh serve`, or `scripts/api/local.sh stop` |

## Unattended behaviour

Stop immediately on exit 2 (`SETUP ERROR`, e.g., Docker missing or stopped) or exit 1. Never install
Docker or start a hosted Supabase project automatically.

## Exit codes

| Code | Means | Do |
|---|---|---|
| 0 | ok | continue and report local URLs |
| 1 | stack command failed | inspect the printed `LOG:` path and report the failure |
| 2 | prerequisite missing | stop and report the install command |

## Report

```
STATUS:   done | blocked | failed
DOCTOR:   <VERDICT line from scripts/api/local.sh doctor>
START:    <VERDICT line or "skipped">
ENV:      <VERDICT line or "skipped">
STOP:     <VERDICT line or "skipped">
URLS:     API http://127.0.0.1:54321 · Functions http://127.0.0.1:54321/functions/v1 · Studio http://127.0.0.1:54323
FEATURES: remote config, content packs (mock entitlement verifier), parent insights
NEXT:     <the one thing the caller should do now>
```
