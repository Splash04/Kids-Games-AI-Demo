---
type: Ticket
title: Add offline content-pack fallback assertion to ContentPackTests
ticket: KG-006
state: open
priority: low
tags: [content-packs, offline, tests]
---

# Goal

Add one focused unit test in `03 iOS/KidsGamesAppTests/ContentPackTests.swift` verifying that a bundled/cached content pack remains loadable with no network access.

# Acceptance criteria

- [ ] One small, deterministic test verifies offline pack loading behavior in `ContentPackTests.swift`.
- [ ] `scripts/agent/run_check.sh build`, `test`, and `conventions` pass (or `scripts/agent/tests/demo_smoke_test.py` if running without Xcode).
- [ ] PR includes the generated checks section and independent review verdict.
