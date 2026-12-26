---
type: Runbook
title: API local development
description: Run the Supabase stack on a Mac, seed it, point the simulator app at it, and run the API checks.
tags: [api, local, supabase, runbook]
status: draft
generated:
  by: ai:opencode
  at: 2026-12-16T00:00:00Z
---

# Prerequisites

`mise install` (pinned CLI tools: supabase, deno, node, gh, oasdiff, redocly; KG-145) and Docker
Desktop or OrbStack running. `scripts/api/local.sh doctor` checks all of them and
prints one verdict.

# Commands

| Goal | Command |
|---|---|
| Start stack + migrate + seed + upload assets | `scripts/api/local.sh start` |
| Write `API.local.xcconfig` for the simulator | `scripts/api/local.sh env` |
| Reset database to migrations + seed | `scripts/api/local.sh reset` |
| Serve functions with hot reload | `scripts/api/local.sh serve` |
| Stop | `scripts/api/local.sh stop` |
| All API checks | `./scripts/agent/run_check.sh api` |
| Regenerate clients | `scripts/api/codegen.sh all` |

The simulator reaches the host at `http://127.0.0.1:54321`. Without `local.sh env` the app runs with
the API disabled, which is a supported state.

# Skill

`run-local-api` drives these steps and reports status; `add-endpoint` is the procedure for changing
the contract ([automation](/api/automation.md)).
