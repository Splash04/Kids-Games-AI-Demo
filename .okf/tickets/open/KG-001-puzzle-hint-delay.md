---
type: Ticket
title: Delay visual puzzle hint until after idle pause
ticket: KG-001
state: open
priority: normal
tags: [puzzle, accessibility]
---

# Goal

Wait for a calm idle pause before highlighting a matching puzzle slot so children are never rushed.

# Acceptance criteria

- [ ] No hint glow appears during the first 6 seconds of a round.
- [ ] Unit test covers the hint delay timer.
