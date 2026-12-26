---
type: Ticket
title: Document forgiving snap radius in Puzzle feature guide
ticket: KG-005
state: open
priority: low
tags: [puzzle, accessibility, docs]
---

# Goal

Document the forgiving snap-to-slot radius and calm idle feedback in `.okf/features/puzzle.md` so contributors preserve the sensory-safe behavior when adjusting puzzle placement.

# Acceptance criteria

- [ ] `.okf/features/puzzle.md` clearly states the snap-to-slot tolerance and why wrong drops never penalize the child.
- [ ] `scripts/agent/run_check.sh conventions` and `scripts/agent/secret_scan.sh` pass.
- [ ] PR includes the generated checks section and independent review verdict.
