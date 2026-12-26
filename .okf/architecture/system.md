---
type: Architecture
title: System architecture
description: Module boundaries, shared services, offline flow, state ownership, Swift concurrency, and platform stack.
tags: [architecture, modules, services, offline]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# The rule

Keep games as isolated feature directories and route shared concerns through app-level services.
Persist locally first, synchronize opportunistically, and keep network failure outside the gameplay
critical path.

# Stack

- Swift 6 with strict concurrency checking
- SwiftUI for app UI and SpriteKit for real-time 2D gameplay
- SwiftData for local persistence and CloudKit for private cross-device sync
- StoreKit 2 for subscription entitlement
- String Catalogs for localization
- Swift Package Manager when a dependency is unavoidable; prefer Apple frameworks

# Boundaries

`03 iOS/KidsGamesApp/App` creates and injects shared services. `Modules/GameContainer`
owns navigation and game launch policy. Each game under `Modules` owns its views, models, and pure
game logic. `Modules/Common` holds only components genuinely reused across features. `Services`
owns persistence, sync, entitlement, analytics, localization, identity, and time-limit behavior.

Views present state and send user intent. Keep deterministic rules outside view bodies so Swift
Testing can exercise them without UI or framework timing. Keep SpriteKit frame state in the scene;
persist summarized progress at lifecycle boundaries or measured intervals, not each frame.

# Data flow

1. The app creates a shared SwiftData container and services.
2. The menu obtains game metadata and checks entitlement and time limits.
3. A game loads local progress and starts without waiting for network access.
4. The game records local progress and daily usage.
5. CloudKit sync runs when available and resolves documented conflicts without blocking play.

# Concurrency

Use structured concurrency and values that satisfy Swift 6 isolation rules. Prefer `AsyncSequence`
for streams of changes rather than non-Sendable escaping callbacks. UI mutation belongs on the main
actor; persistence and sync APIs must make their actor ownership explicit.

# Current-code precedence

Local SwiftData and offline gameplay are implemented. CloudKit synchronization and authoritative
StoreKit purchasing are not implemented; never infer production capability from their service names.

The architecture specification is a design source, not an exact map of the implemented tree. When
examples mention `ObservableObject`, `@EnvironmentObject`, `@StateObject`, per-language `.lproj`
files, or fictional module targets, inspect the current reusable implementation and the repository
map before copying them. Do not perform a repository-wide modernization without an explicit task.

# Related

Responsibilities are in [service contracts](/architecture/service-contracts.md). Data ownership is
detailed in [persistence model](/architecture/persistence.md),
and copyable implementations are tagged in [the repository map](/reference/repo-map.md).
