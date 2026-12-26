---
type: Architecture
title: iOS API integration
description: How the app configures, calls, caches and degrades the API - generated client package, isolation boundaries, offline fallback, content-pack storage and the parent-only surfaces.
tags: [api, ios, offline, concurrency]
status: draft
generated:
  by: ai:opencode
  at: 2026-12-16T00:00:00Z
---

# The rule

The app never waits on the network to start or play. Each API feature has a bundled or cached
fallback, and "API not configured" is a normal state, not an error. Child-facing UI never shows
network state, purchases, or insights.

# Modules and isolation

| Unit | Location | Default isolation | Why |
|---|---|---|---|
| Generated client | `03 iOS/Packages/KidsGamesAPIClient` (SwiftPM, committed generated code) | `nonisolated` (package default) | generated code runs off the main actor; types are `Sendable` |
| `APIEnvironment` | `Services/API/` | app target (`MainActor`) value type, `nonisolated` + `Sendable` | read once from Info.plist |
| `APIService` | `Services/API/` | `actor` | owns the client, maps errors, enforces "not configured" |
| `RemoteConfigService` | `Services/` | `actor` + `@MainActor` published snapshot | cached config |
| `ContentPackStore` | `Services/ContentPacks/` | `actor` | downloads, sha256 check, atomic install |
| View models | modules | `@MainActor` | UI |

This module split is the concrete example for [Swift concurrency](/engineering/swift-concurrency.md):
the app target defaults to `MainActor`, the networking package stays `nonisolated`.

# Configuration

- `03 iOS/Config/API.xcconfig` (committed): `KG_API_BASE_URL` and
  `KG_API_PUBLISHABLE_KEY` default to empty → API disabled.
- `03 iOS/Config/API.local.xcconfig` (gitignored, `#include?` from the committed file):
  written by `scripts/api/local.sh env` with the local stack URL and anon key.
- CI writes the same file from `vars.SUPABASE_URL` and `vars.SUPABASE_PUBLISHABLE_KEY`.
- Info.plist keys `KGAPIBaseURL`, `KGAPIPublishableKey`. Never a service-role key in the app.

# Offline behaviour per feature

| Feature | No config / offline / error | Cache |
|---|---|---|
| C config | bundled `DefaultRemoteConfig` | last good JSON in Application Support, honoured up to 30 days |
| A packs | bundled `starter` pack only; installed packs keep working | `Application Support/ContentPacks/<id>/<version>/`, `isExcludedFromBackup` |
| B insights | parent screen says "not available right now"; submission queued (max 2 weeks) | local queue in SwiftData |

Below `minimumSupportedVersion` the parent area shows an update notice; the child is never locked out.

# Content packs flow

1. Catalog = bundled starter + cached catalog + (if online and `features.contentPacks`) `listPacks`.
2. Unlock is evaluated **on device** from local progress (`levelsCompleted` from
   `GameProgressService`); progress never goes to the server.
3. A premium pack is **included in the existing subscription** (`PD-03`, KG-012; purchases are
   subscription-only, never per pack). No new purchase UI: when `DefaultSubscriptionService` reports
   paid access, the app sends the current verified StoreKit 2 transaction's JWS to
   `verifyEntitlement`, then calls `downloadPack`. Without a subscription the pack shows, in the parent
   area only, as "included with the subscription" linking to the existing gated paywall. Local runs use
   the existing `KidsGames.storekit` configuration.
4. Download every asset, verify sha256 (CryptoKit), write into a temp folder, move atomically, then
   record the installed pack in SwiftData. A partial download leaves nothing installed.
5. Parent settings list packs with an on/off toggle per installed pack; Puzzle uses enabled packs only,
   starter can never be disabled when it is the only pack.

# Parent insights flow

Opt-in toggle (default off) in parent controls with a plain-language explanation of what is sent.
When on, once per ISO week the app sends the previous week's bins, then asks for bands and shows them
behind the parent gate as gentle copy ("More consistent than most families this week"). Turning it off
clears the queue. Never shown to the child; no history beyond the current result is stored.

# Tests

- `APIService` with a stub transport: not configured, offline, 4xx/5xx → fallback, decoding.
- `ContentPackStore`: hash mismatch rejected, interrupted install leaves no pack, unlock rule.
- Insights: opt-out sends nothing (no-unapproved-network test extended), bins computed correctly.
- An integration test target (opt-in, `KG_API_INTEGRATION=1`) runs against the local stack.
