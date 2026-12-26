# Kids-Games API (`04 API/`)

Local Supabase backend for optional remote config, content packs, entitlements, and anonymous parent
insights. The app always works offline without this backend.

See the authoritative API documentation in [`.okf/api/index.md`](../.okf/api/index.md).

## Layout

- `contract/` — OpenAPI 3.1 contract (`openapi.yaml`) and Redocly rules (`redocly.yaml`)
- `supabase/config.jsonc` — local Supabase CLI configuration (`project_id: "kids-games"`)
- `supabase/migrations/` — forward-only SQL migrations
- `supabase/tests/database/` — pgTAP database tests
- `supabase/functions/_shared/` — shared Edge Function helpers and generated types
- `seed-assets/` — placeholder art assets for local and demo content packs

## Quick start

```sh
mise install
scripts/api/local.sh doctor
scripts/api/local.sh start
scripts/api/local.sh env
scripts/api/local.sh stop
```

Without `scripts/api/local.sh env`, the iOS app runs with the API disabled, which is supported.
