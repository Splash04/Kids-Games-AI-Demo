---
type: Ticket
title: Add empty-key rejection check to demo smoke tests
ticket: KG-007
state: open
priority: low
tags: [harness, tests, smoke]
---

# Goal

Add one focused assertion in `scripts/agent/tests/demo_smoke_test.py` confirming that `scripts/agent/load_task.py` rejects an empty or whitespace-only task key cleanly instead of accepting it.

# Acceptance criteria

- [ ] `scripts/agent/tests/demo_smoke_test.py` includes one deterministic test for empty/whitespace-only key rejection.
- [ ] `python3 scripts/agent/tests/demo_smoke_test.py` and `scripts/agent/secret_scan.sh` pass.
- [ ] PR includes the generated checks section and independent review verdict.
