---
type: Decision
title: Public API showcase and CI checks
status: accepted
date: 2026-12-16
---

# Context

We wanted a self-contained public repository showing contract-first API development, privacy-safe
Postgres Row Level Security, Swift 6 concurrency, and a multi-host AI agent harness without leaking
private production logic.

# Decision

Publish a trimmed, single-game (**Puzzle**) showcase generated exclusively from an allowlist
manifest, paired with a full local Supabase API stack and four CI workflows (`api-ci`, `ios-ci`,
`contract-sync`, and `leaks-audit`).

# Consequences

- Reviewers can clone the repo and run checks locally without secrets.
- Gameplay stays 100% offline-first when the local API is not running.
