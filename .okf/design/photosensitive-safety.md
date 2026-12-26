---
type: Policy
title: Photosensitive safety
description: Always-on seizure-safety rules for every screen — no flashing or strobing, flash and red-flash limits, no high-contrast moving patterns, slow brightness change, gentle idle and celebration motion, calm colour, audio loudness limits — and how they are enforced in code, tests and release checks.
tags: [accessibility, seizure, photosensitive, motion]
generated:
  by: ai:claude-code
  at: 2026-10-18T00:00:00Z
---

# The rule

Nothing on screen may flash, strobe, flicker, or change brightness quickly, under any setting. These
limits apply to every game and every screen, always. They are **not** a Reduce Motion option —
Reduce Motion removes even more motion on top of them.

# Why

The first user is prone to seizures. Photosensitive seizures are triggered by flashes (especially
saturated red), by rapid large changes in brightness, and by high-contrast regular patterns such as
stripes, checkerboards and spirals — particularly when they move. A celebration effect that looks
"fun" in a children's game is exactly the risk. Building the limit into shared tokens means no
future mode can opt out by accident.

# Limits

| Hazard | Limit |
|---|---|
| Flashes | Target zero. Never more than 3 flashes in any 1 s anywhere on screen (WCAG 2.3.1); a flash is an opposing pair of relative-luminance changes of ≥ 10 % where the darker state is below 0.80 |
| Red | No saturated red anywhere; no red-dominant colour transitions; warnings use muted tones plus shape |
| Brightness | No change of more than 10 % mean luminance over more than a quarter of the screen faster than 0.5 s; scene transitions are cross-fades ≥ 0.4 s between scenes of similar brightness |
| Patterns | No high-contrast repeating stripes, grids, checkerboards, concentric rings or spirals; textures stay low-contrast; never animate a regular pattern |
| Blink and pulse | Opacity or scale pulses have a period ≥ 1.5 s, opacity change ≤ 0.3, and repeat at most 3 times; no endless blinking |
| Idle motion | Slow (period ≥ 1.5 s), small amplitude, low contrast against the background |
| Celebrations | Slow float, scale, and gentle particles — at most 12 particles, opacity ≤ 0.8, colours near the scene's luminance, drifting, never bursting outward fast; no full-screen effects |
| Camera and shake | No screen shake, no rapid zoom, no camera cuts; panning stays slow and continuous |
| Colour cycling | No rainbow cycling or fast palette changes; a palette change is a single cross-fade ≥ 0.6 s |
| Video | None in the app |
| Loudness | No sudden loud sounds: every sound fades in; roars and engines are soft-limited; master volume capped; voice ducks music |

Use the soft palette in [design tokens](/design/design-tokens.md); choose muted, mid-luminance art
colours per [game art](/design/game-art.md); and a light, steady background so a scene never jumps
between dark and bright.

# Enforcement

1. **Tokens.** Add a `KGSafeMotion` set to `Modules/Common/DesignSystem.swift` — minimum pulse period,
   maximum pulse opacity delta, maximum repeats, minimum cross-fade, particle caps — and build every
   pulse, idle and celebration helper on it. Raw `.repeatForever` animations outside the shared
   helpers are not allowed.
2. **Tests.** Unit tests assert the shared helpers' parameters stay inside the limits; snapshot tests
   cover the art in each state.
3. **Convention check.** `scripts/agent/conventions.rules` flags `repeatForever` and short-duration
   opacity animations outside the shared helper file.
4. **Release check.** Screen-record each mode's busiest moment (celebration, transition, attention
   cue) on a device and run it through a photosensitivity analyser (for example the free Trace
   Center PEAT tool) before an App Store submission or before giving a build with new effects to the
   child. Record the result in the release evidence.
5. **Audit.** The six existing games were built before this rule; the audit is done
   ([KG-021](/tickets/done/KG-021-photosensitive-safety-audit.md), 2026-10-18) and its findings now use the
   `KGSafeMotion` tokens and helpers.

# Related

This tightens [accessible sensory-safe design](/design/accessible-design.md), which still owns
VoiceOver, Dynamic Type and Reduce Motion behaviour; [touch response](/design/touch-response.md)
defines the touch feedback that must stay inside these limits.
