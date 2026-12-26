---
type: Reference
title: Data schema
description: SwiftData entity fields, keys, relationships, indexes, retention, and migration requirements.
tags: [schema, swiftdata, models, migration]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# Rule

Current model code is executable truth. Preserve stable UUIDs, user/game keys, timestamps, and
migration compatibility. The PIN is never part of this schema.

# Entities

| Entity | Required fields | Optional or state fields | Natural lookup |
|---|---|---|---|
| `User` | `userID`, `parentName`, `accountCreatedDate`, `subscriptionStatus`, `languageCode`, voice/music/effects/haptics toggles, sensory setup flag, companion name and chosen flag, `yardHomeEnabled`, `microphoneEnabled`, `parentInsightsEnabled`, `dataVersion` | email, sync ID/date, subscription/trial dates | `userID` |
| `GameProgress` | `progressID`, `userID`, `gameID`, level, score, play time, sessions, played/updated dates, sync flag | completion, versioned game payload | `(userID, gameID)` |
| `TimeLimitSettings` | `settingID`, `userID`, `gameID`, enabled, updated date | daily minutes, warning threshold | `(userID, gameID)` |
| `DailyUsage` | `usageID`, `userID`, `gameID`, calendar day, seconds/minutes, session count | aggregate score | `(userID, gameID, day)` |
| `AnalyticsEvent` | `eventID`, `userID`, `gameID`, event type, timestamp, sent flag | versioned metadata | `(sent, timestamp)` |
| `ParentFeedback` | `feedbackID`, `userID`, type, title, message, timestamp, `consentGranted`, sent flag | attachment, device info (app version + OS version only) | `(sent, timestamp)` |
| `SubscriptionInfo` | ID, user, product ID, purchase/verification dates, transaction state | expiry, trial, renewal | `(userID, productID)` |
| `CompanionState` | `userID` (unique), four needs (`energy`, `fullness`, `fun`, `closeness`), `needsUpdatedAt`, favourites JSON, bandit JSON, decision log JSON Lines (`.externalStorage`), `dataVersion` | last session date | `userID` |
| `WordProgress` | `userID`, `wordID` (String), `languageCode`, receptive and expressive stage, `promptLevel`, `evidenceData` (JSON counters and per-track due dates), `lastSeen`, `nextDue`, `dataVersion` | last seen, next due | `(userID, wordID, languageCode)` unique |
| `InstalledContentPack` | `packID` (unique), `gameID`, `version`, `tier`, `sizeBytes`, `titleJSON`, `manifestJSON`, `isEnabled`, `installedAt` | — | `packID` |
| `InsightQueueItem` | `week` (unique, UTC ISO `YYYY-Www`), `activeDaysBin`, `puzzleLevelsBin`, `nonce` (UUID), `queuedAt` | `sentAt` | `week` |

# Relationships and values

One user has many progress, limits, daily usage, analytics, feedback, and subscription records.
Game IDs are stable (`puzzle`, `runner`, `colorMatch`). Subscription state is cached presentation;
verified StoreKit transactions are authoritative. Game-specific payloads must be typed or explicitly
versioned and validated before decode.

Analytics event names currently include game start/end, level complete, match, collision, error,
subscription prompt, and purchase. Adding an event requires a privacy-purpose review.

# Indexes and cleanup

Index user ID; user/game progress and limits; user/game/day usage; and pending-event timestamp.
Never delete an unsent record merely because it is old. Proposed retention is 90 days for detailed
usage/analytics and one year for feedback, but external retention requires product/privacy approval.

# Migration

Use `VersionedSchema` and `SchemaMigrationPlan` for incompatible changes. Increment the schema/data
version, supply defaults/transforms, and test opening a store from every shipped version. Do not
delete a user store as migration recovery without explicit consent.

## Versioning

- Current schema: `SchemaV10` 10.0.0 (KG-134: `ParentFeedback` gains `consentGranted` defaulting to `false`; V9 to V10 stage is lightweight). The current models are nested in it in their own files and exposed through top-level typealiases. `SchemaV9` 9.0.0 (KG-122: `User.parentInsightsEnabled` + `InsightQueueItem`), `SchemaV8` 8.0.0 (KG-121: `InstalledContentPack`), `SchemaV7` 7.0.0 (KG-070: `User` gains `microphoneEnabled`), `SchemaV6` 6.0.0 (KG-095: `User` gains `yardHomeEnabled`), `SchemaV5` 5.0.0 (KG-050: the `WordProgress` model), `SchemaV4` 4.0.0 (KG-089: `User` gains `companionName` and `companionNameChosen`), `SchemaV3` 3.0.0 (KG-081: the
  `CompanionState` model holds the yard dog's needs, favourites, bandit and decision log), `SchemaV2`
  2.0.0 (KG-025: `User` gains `voiceEnabled`, `musicEnabled` and `sensorySetupCompleted`) and `SchemaV1`
  1.0.0 are frozen in `Models/Schema/SchemaV9.swift`, `SchemaV8.swift`, `SchemaV7.swift`, `SchemaV6.swift`, `SchemaV5.swift`, `SchemaV4.swift`, `SchemaV3.swift`, `SchemaV2.swift` and `SchemaV1.swift`. `KidsGamesStore.makeContainer` is the only way
  to build a container.
- To change or add a model (next: `SchemaV11`): copy every current model declaration (changed or
  not) into a frozen `Models/Schema/SchemaV10.swift`, unchanged; rename the declarations in the model
  files to `extension SchemaV11` and make the change there; move the typealiases to `SchemaV11`; append
  `SchemaV11` to `KidsGamesMigrationPlan.schemas` and a `.lightweight` or `.custom` stage to
  `stages`; point `KidsGamesStore.schema` at `SchemaV11`; extend `SchemaMigrationTests` so stores
  written by every shipped version reopen under the new one without loss. Test writers use the
  frozen oldest types (`SchemaV1.User`, …).
- Never ship a model change without that test, because the first user's progress and her parent's
  recordings live in this store.

# Related

[Persistence](/architecture/persistence.md) defines ownership and sync.
[Privacy](/architecture/privacy.md) defines collection and deletion. Current files are under
`03 iOS/KidsGamesApp/Models`.
