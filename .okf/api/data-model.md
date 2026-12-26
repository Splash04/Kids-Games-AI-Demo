---
type: Reference
title: API data model
description: Postgres tables, row-level security, storage bucket, retention job and seed data for the Supabase backend.
tags: [api, postgres, rls, storage]
status: draft
generated:
  by: ai:opencode
  at: 2026-12-16T00:00:00Z
---

# The rule

Every table has RLS enabled with **no** policy for `anon` or `authenticated`; functions use the
service role. Migrations are forward-only, one concern each, named `<timestamp>_<slug>.sql`. pgTAP
tests in `supabase/tests/database/` prove RLS denial, constraints and functions.

# Tables

| Table | Columns (all `not null` unless noted) | Notes |
|---|---|---|
| `remote_config` | `platform text`, `key text`, `value jsonb`, `updated_at timestamptz` | PK `(platform,key)`; keys: `minimum_supported_version`, `ttl_seconds`, `features`, `games` |
| `content_packs` | `id text pk`, `game text`, `tier text check in (free,premium)`, `unlock jsonb`, `product_ids text[] null`, `title jsonb`, `sort int`, `published bool` | premium ⇒ `product_ids text[]` not empty (check) |
| `pack_versions` | `pack_id fk`, `version int`, `created_at` , `is_current bool` | PK `(pack_id,version)`; one current per pack (partial unique index) |
| `pack_assets` | `pack_id`, `version`, `asset_id text`, `storage_path text`, `sha256 text`, `size_bytes int`, `accessibility_label jsonb` | FK to `pack_versions` |
| `insight_submissions` | `week text`, `metric text`, `bin text`, `nonce uuid`, `received_on date` | unique `(nonce, metric)` so one submission stores one row per metric and a retry inserts nothing new; no timestamps finer than a day; no IP; check constraints on metric/bin values |

# Functions and jobs

- `insight_band(metric, week, bin)` SQL function: counts per bin for the week, returns cohort size and
  the share of submissions in strictly higher bins plus half of the same bin; band thresholds applied
  in TypeScript so they are unit-testable.
- Retention: `pg_cron` daily job deletes `insight_submissions` older than 8 weeks. If `pg_cron` is
  unavailable locally, the same SQL runs from the `insights` function on submit (bounded delete).

# Storage

Bucket `content-packs`, **private**. Path `<pack_id>/<version>/<asset_id>.png`. Only signed URLs
(10 minutes) leave the API. Thumbnails `<pack_id>/thumb.png` are also signed.

# Seed (local and demo only)

`seed.sql` plus `scripts/api/seed_assets.sh` (uploads `04 API/seed-assets/`):

| Pack | Tier | Unlock | Content |
|---|---|---|---|
| `starter` | free | none | mirrors the bundled set; also listed so the catalog is complete |
| `garden-friends` | free | `levelsCompleted: 5` | 8 generated flower/bug shapes |
| `ocean-premium` | premium (included in `kidsgames.premium.*`) | none | 8 generated sea shapes |

Seed also inserts about 300 synthetic `insight_submissions` for the current week so percentile bands
work locally. Seed data is never pushed to the hosted project (`supabase db push` does not run seed).
