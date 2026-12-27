---
type: Reference
title: API contract v1
description: Endpoints, request and response payloads, error codes and validation rules for health, remote config, content packs, entitlements and parent insights.
tags: [api, openapi, contract, endpoints]
status: draft
generated:
  by: ai:opencode
  at: 2026-12-16T00:00:00Z
---

# The rule

`04 API/contract/openapi.yaml` implements exactly this page. If they disagree, the YAML wins for
code, and this page is fixed in the same change. All paths are under
`<SUPABASE_URL>/functions/v1/`. Every request schema sets `additionalProperties: false`.

# Endpoints

| Op id | Method + path | Feature | Purpose |
|---|---|---|---|
| `getHealth` | `GET /health` | ops | `{status:"ok", db:"ok"|"down", version}`; touches the DB (keep-alive) |
| `getConfig` | `GET /config?platform=ios&appVersion=1.2.0` | C | remote config |
| `listPacks` | `GET /packs?game=puzzle` | A | catalog |
| `downloadPack` | `POST /packs/{packId}/download` | A | asset URLs for one pack version |
| `verifyEntitlement` | `POST /entitlements/verify` | A | purchase → entitlement token |
| `submitInsights` | `POST /insights` | B | weekly binned aggregates |
| `getInsightBand` | `GET /insights/band?metric=&week=&bin=` | B | where a bin sits in its cohort |
| `submitFeedback` | `POST /feedback` | D | parent-consented feedback with idempotent UUID (KG-134) |
| `deleteFeedback` | `DELETE /feedback/{feedbackId}` | D | delete submitted feedback by its random UUID (KG-134) |

# Schemas (summary; the YAML is complete)

**RemoteConfig**: `minimumSupportedVersion` (semver), `ttlSeconds` (int 300...86400),
`features` `{contentPacks: bool, parentInsights: bool}`, `games` map of game id → `{enabled: bool}`.
A disabled game is hidden from the menu only after the cached config is applied; it never closes a
running game.

**PackSummary**: `id` (slug), `game` (`puzzle`), `version` (int), `title` (map locale → string),
`tier` (`free`|`premium`), `unlock` (`{type:"none"}` | `{type:"levelsCompleted", value:int}`),
`productId` (premium only: primary subscription product id), `productIds` (premium only: all subscription product ids that include it, e.g. `kidsgames.premium.monthly`, `kidsgames.premium.yearly`), `freeWindow` (optional `{start, end}` UTC ISO-8601 window `[start, end)` during which a premium pack may be downloaded without an entitlement token), `assetCount`, `sizeBytes`, `thumbnailPath`.

**DownloadRequest**: `{version:int, entitlementToken?:string}`; premium outside an active `freeWindow` without a valid token →
`403 entitlement_required`.

**PackManifest** (download response): `packId`, `version`, `expiresAt`, `assets[]` of
`{id, url (signed, 10 min), sha256 (hex), sizeBytes, accessibilityLabel (map locale → string)}`. Every
asset must carry an `accessibilityLabel` for every launch language (VoiceOver rule in
[Find a Pair](/features/find-a-pair.md)); the seed validator enforces it.

**VerifyRequest**: `{transaction}` where `transaction` is the StoreKit 2 JWS of the current subscription
transaction; the mock verifier reads its payload (product id, expiry) without checking Apple's signature. Response `{entitlementToken, productIds[], expiresAt}`.

**InsightsSubmission**: `{week:"2026-W51", items:[{metric, bin}], nonce:uuid}`; metrics
`activeDays` (bins `0`,`1-2`,`3-4`,`5-7`) and `puzzleLevels` (bins `0`,`1-2`,`3-5`,`6-10`,`11+`).
Week must be current or previous ISO week (server clock). `nonce` makes retries idempotent and is
deleted with the row after 8 weeks. Response `202 {accepted:true}`.

**InsightBand**: `{metric, week, band, cohortSize}`; `band` in `top1`, `top10`, `top25`, `typical`,
`notEnoughData`. `cohortSize` is rounded down to the nearest 10. Thresholds in
[architecture](/api/architecture.md#privacy-rules-enforced-by-tests).

**FeedbackSubmission**: `{feedbackId:uuid, feedbackType, title, message, consent:true, appVersion?, osVersion?}`;
`feedbackType` in `bug_report`, `feature_request`, `general`; `title` 1–200 chars, `message` 1–4000 chars.
`consent` must be `true`; device info is limited to optional `appVersion` and `osVersion` (≤ 32 chars).
Idempotent on `feedbackId`; retained up to 365 days; response `202 {accepted:true}`.
`DELETE /feedback/{feedbackId}` removes the row by UUID and returns `200 {deleted:true}` (idempotent).

# Error codes

`invalid_request` 400 · `unknown_pack` 404 · `unknown_version` 404 · `entitlement_required` 403 ·
`invalid_transaction` 422 · `week_out_of_range` 422 · `not_found` 404 · `method_not_allowed` 405 ·
`internal` 500. The client maps every non-2xx to an offline-equivalent outcome
([iOS integration](/api/ios-integration.md)).
