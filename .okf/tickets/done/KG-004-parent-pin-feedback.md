---
type: Ticket
title: Add subtle haptic feedback on parent PIN error
ticket: KG-004
state: done
priority: low
tags: [parent-controls, haptics]
---

# Goal

Trigger a gentle error haptic when an incorrect parent PIN is entered, respecting sensory settings.

# Acceptance criteria

- [x] Haptic fires only when the haptics sensory channel is enabled.
- [x] Covered by unit test.

# Resolution

Implemented via `HapticService` inside the parent gate view with unit test coverage.
