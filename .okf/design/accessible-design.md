---
type: Convention
title: Accessible sensory-safe design
description: UI colors, Dynamic Type, touch targets, VoiceOver, motion, sound, haptics, and child-safe interaction rules.
tags: [accessibility, design-system, voiceover, sensory-safety]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# The rule

Design for a non-reader with sensory or motor challenges first. Every interaction must remain
understandable without color, sound, fine motor precision, fast response, or animation.

# UI contract

- Build new child-facing screens from the [play style](/design/play-style.md) kit. Screens not yet
  restyled use the soft palette and shared tokens in `Modules/Common/DesignSystem.swift`. Either
  way, verify actual foreground/background combinations rather than assuming a token is compliant.
- Use semantic SwiftUI text styles and support the full Dynamic Type range. Do not hardcode type
  solely to reproduce a reference point size.
- Current code enforces a 44 by 44 point general floor and a 64 by 64 point game target. The Design
  source proposes 64 points everywhere; treat that strengthening as unresolved until layouts and
  code are updated together.
- Pair status color with an icon, shape, label, and VoiceOver value as appropriate.
- Give controls meaningful `accessibilityLabel`, dynamic `accessibilityValue`, and a hint only when
  the result of activation is not obvious.
- Keep focus order logical and group visual composites into useful accessibility elements.
- Respect Reduce Motion. Use restrained transitions, no flashing, and no motion required to
  understand state. [Photosensitive safety](/design/photosensitive-safety.md) limits apply always,
  with or without Reduce Motion.
- Never play sound at launch or in menus. Inside a speech activity the child opened, spoken words
  and soft music are content (`PD-10`). Keep every channel parent-controlled and preserve visual
  feedback; touch behaviour follows [touch response](/design/touch-response.md).

# Game-specific rules

Puzzle tiles must announce their identity and face-down, flipped, or matched state. Runner must be
operable through one forgiving action. Color-match blocks need a non-color identity or pattern.
Completion and collision feedback must encourage continuation and must not punish or rank the child.

# Liquid Glass

Liquid Glass is allowed for floating chrome only, static, and only through `kgGlass`, which falls
back to a material before iOS 26 and to an opaque fill under Reduce Transparency or Increase
Contrast. What the child acts on stays solid. [Play style](/design/play-style.md) has the rules and
[the decision](/logs/2026-11-15-liquid-glass-chrome.md) the reasons; it replaces the earlier rule
not to adopt glass at all. A test plan that asks for Liquid Glass "fluidity" still does not apply:
morphing and interactive glass stay out.

# Related

Read [design tokens](/design/design-tokens.md) for exact palette, spacing, and semantic icons. Use
[testing strategy](/engineering/testing.md) to verify these rules rather
than treating visual review as sufficient.
