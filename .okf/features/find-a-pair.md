---
type: Feature
title: Find a Pair game
description: Pair-matching card game levels, state machine, timing, persistence, accessibility, and tests.
tags: [find-a-pair, matching, levels, accessibility]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

Renamed from `Puzzle` to `Find a Pair` (`KG-171`) so `puzzle` stays free for a future piece-assembly puzzle game.

# Contract

The child matches pairs of visual tiles without time pressure, lives, score, ranking, or failure.
Easy starts at 4 tiles, medium at 6, and hard at 8 or more; cap layout at a usable maximum.

# State

Shuffle pairs with Fisher-Yates and injectable randomness. Accept first selection, accept a different
unmatched second tile, then lock input while comparing. A match remains cleared; a mismatch returns
both after about one second. Completing all pairs presents calm success and advances after about two
seconds. Invalid, repeated, matched, or comparison-phase taps are harmless.

# Persistence and feedback

Restore the saved level. Save advancement and session progress; regenerating an interrupted board is
acceptable until board persistence is specified. Visual feedback is always present; sound/haptics are
optional parent settings.

# Accessibility

Each tile announces localized symbol identity plus face-down, flipped, or matched state. Do not use
position alone. Respect Reduce Motion and preserve a clear static state transition. Starter symbols
and downloaded content packs both carry localized VoiceOver labels (`en`, `ru`, plus pack locales).

# Content packs (KG-121)

- Bundled `starter` pack wraps the 10 existing `TileSymbol.all` tiles offline with zero change to gameplay.
- Optional remote packs come from `ContentPackStore` (catalog merge, local unlock after `PD-20` = 5 completed levels, CryptoKit SHA-256 verification, temp dir + atomic move, `isExcludedFromBackup`).
- Installed packs are stored in `InstalledContentPack` (`SchemaV8`), toggled in parent controls only (`ContentPacksView`), and the last enabled pack cannot be turned off.
- Premium packs require the existing subscription (`PD-03`). No purchase UI is shown in child gameplay; tapping "Included with subscription" in the parent-only `ContentPacksView` dismisses parent controls and, in `onDismiss`, asks the host (`YardView` or `GameMenuView`) to present the existing gated `SubscriptionPromptView`.

# Tests

Cover pair integrity, deterministic shuffle, level sizing, valid/invalid taps, match/mismatch lock,
completion, advancement, restoration, maximum-grid layout, localization, and VoiceOver state.
