# DEMO: simplified. The production version also documents shadow runs, eval lanes, review routing, and full quality gates.
# Agent instructions - Kids-Games-AI-Demo

This is the canonical always-on agent file for the public demo repository. Durable product,
architecture, design, engineering, and workflow knowledge lives in `.okf/`.

## What this project is

A curated, single-game (**Find a Pair**) showcase of an accessible, sensory-safe, offline-first Apple
app paired with a contract-first Supabase API (`04 API/`) and a multi-host AI agent harness
(Claude Code, OpenCode, and Antigravity).

**Stack.** Swift 6, SwiftUI, SpriteKit, SwiftData, StoreKit 2, String Catalogs, OpenAPI 3.1,
TypeScript/Deno Edge Functions, Postgres + Row Level Security, and pgTAP.

## Structure

```text
03 iOS/                Xcode project, Find a Pair module, container, parent controls, and tests
04 API/                OpenAPI contract, migrations, Edge Functions, pgTAP & Deno tests
.okf/                  Curated searchable project knowledge
.claude/skills/        Reusable agent task procedures
.agents/               Antigravity host adapters (skills.json, hooks.json)
scripts/agent/         Simplified deterministic verification adapters
```

## Verification

| Check | Command |
|---|---|
| Scope | `./scripts/agent/change_scope.sh --mode worktree` |
| Build | `./scripts/agent/run_check.sh build` |
| Tests | `./scripts/agent/run_check.sh test` |
| Conventions | `./scripts/agent/convention_check.sh` |
| Lint | `./scripts/agent/run_check.sh lint` |
| Concurrency | `./scripts/agent/concurrency_check.sh` |
| API | `./scripts/agent/run_check.sh api` |
| Snapshots | `./scripts/agent/snapshots.sh status` |
| Context cost | `python3 scripts/agent/context_cost.py` |

Run scope first, then the checks it names. Exit `0` = ok, `1` = findings, `2` = setup error.

## Project rules

- Keep gameplay offline-first: remote config, content packs, and insights degrade gracefully.
- Preserve Kids privacy: no tracking, no `service_role` in iOS, parental gate in front of external links and purchases.
- Every new Supabase table enables RLS with explicit policies; `SECURITY DEFINER` functions pin `SET search_path = ''`.
- Generated API clients (`KidsGamesAPIClient` and `_shared/*.gen.ts`) change only via `04 API/contract/openapi.yaml` and `scripts/api/codegen.sh`.
- Never commit secrets, `.env`, or `*.local.xcconfig`.
- Read before editing and re-read changed files from disk before reviewing.
