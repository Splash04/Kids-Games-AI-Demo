---
type: Convention
title: Swift 6 concurrency and isolation boundaries
description: Per-module default actor isolation, Sendable rules, Combine and callback bridging, and the concurrency check script that catches runtime isolation crashes.
tags: [swift, concurrency, isolation, mainactor]
status: stable
generated:
  by: ai:opencode
  at: 2026-12-16T00:00:00Z
---

# The rule

Choose default isolation per module: UI targets default to `MainActor`; networking, generated code
and background services stay `nonisolated` and use `actor` or `Sendable` types explicitly. A closure
handed to a framework that may call it off the main thread must be `@Sendable` (or explicitly
`nonisolated`), and that is enforced at the API boundary, not by memory.

# Why

Under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` an unannotated closure is main-actor isolated, and
Swift inserts a runtime executor check. Pre-concurrency APIs (Combine `receive(on:)` + `sink`,
callback SDKs, `@preconcurrency` imports) can call it on a background queue: the app crashes in
`_dispatch_assert_queue_fail` with no compile-time warning. The project already mixes both settings
(app target `MainActor`, others `nonisolated`); the API client package is the second deliberate
boundary ([iOS integration](/api/ios-integration.md)).

# Patterns

- Bridge Combine through `Publisher.sinkConcurrent(receiveValue: @escaping @Sendable (Output) -> Void)`
  in `Modules/Common/Concurrency/` so the compiler checks every call site.
- Prefer `AsyncStream`/`AsyncSequence` over escaping callbacks for new code.
- `@unchecked Sendable` and `nonisolated(unsafe)` require a `// SAFETY:` comment on the line above
  saying which lock or invariant makes it safe, plus `// conv:allow <id> <invariant>` on the line
  itself (because `convention_check.sh` matches single lines and only `conv:allow` suppresses it).
- No `DispatchQueue.main.async` inside `@MainActor` code; no `Task.detached` without a comment why
  structured concurrency does not fit.

# The check

`scripts/agent/concurrency_check.sh` (wired as `run_check.sh concurrency`):
1. builds with `SWIFT_STRICT_CONCURRENCY=complete` and fails on any concurrency diagnostic;
2. runs pattern checks for `@unchecked Sendable` (error), `nonisolated(unsafe)` (error), and
   `DispatchQueue.main.async` (warning) via `scripts/agent/convention_check.sh`
   (`scripts/agent/conventions.rules`, `concurrency_*` ids);
3. `--tsan` runs the unit tests under Thread Sanitizer (slow; local and nightly only);
4. prints one verdict and writes the full log to disk.

The demo export carries a simplified version (steps 1-2 only).
