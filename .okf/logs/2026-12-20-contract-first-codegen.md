---
type: Decision
title: Contract-first OpenAPI code generation
status: accepted
date: 2026-12-20
---

# Context

Keeping Swift client models and TypeScript Edge Function types aligned by hand creates drift and
silent runtime mismatches.

# Decision

Maintain a single source of truth in `04 API/contract/openapi.yaml` and generate both the Swift
package (`KidsGamesAPIClient`) and TypeScript types (`_shared/*.gen.ts`) via
`scripts/api/codegen.sh`. CI runs `contract-sync` to reject unregenerated edits.

# Consequences

- API changes start in OpenAPI, never in generated files.
- `review.rules` explicitly flags hand edits to generated sources.
