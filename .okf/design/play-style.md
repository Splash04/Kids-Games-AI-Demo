---
type: Convention
title: Play style
description: The modern child-facing visual style and its reusable kit — worlds and hues, rounded type, size-driven KGLayout for iPhone and iPad, chunky buttons and game cards, Liquid Glass chrome on iOS 26 with material and opaque fallbacks, star rewards, backdrop — and the recipe an agent follows to build or restyle a screen.
tags: [design-system, liquid-glass, components, layout]
generated:
  by: ai:claude-code
  at: 2026-11-15T00:00:00Z
---

# The rule

Build every new child-facing screen from the play-style kit: a `KGBackdrop` in the screen's
`KGWorld`, solid **chunky** surfaces for what the child acts on, **glass** only for the chrome that
floats above, `kgText` for every word, and metrics from `KGLayout`. Do not hand-pick a colour, a
size or a blur, and do not call `glassEffect` yourself.

# Why

The first screens were calm but flat: one white tile style, small grey-blue icons, nothing that
answered a touch with depth. Children stay with things that look touchable and that change as they
succeed. The kit adds colour, depth, and visible progress, and it keeps every limit in
[photosensitive safety](/design/photosensitive-safety.md) by construction, so a new screen cannot
become unsafe by being made prettier. Liquid Glass is in the kit on purpose and in a narrow form;
[the decision](/logs/2026-11-15-liquid-glass-chrome.md) has the reasons and the conditions.

# The three layers

Every screen is three layers, back to front. Decide the layer before choosing a component.

| Layer | What it is | Surface | Kit |
|---|---|---|---|
| World | The steady, light background | Gradient and soft shapes; static | `KGBackdrop` |
| Play | Everything the child acts on: cards, primary buttons, game pieces | **Solid** colour with a lip; never glass | `.kgChunky`, `KGGameCard`, `KGChunkySurface`, [game art](/design/game-art.md) |
| Chrome | What floats above and is not the game: back, settings, HUD chips, labels on art, message and reward panels | **Glass** | `KGIconButton`, `KGStatPill`, `KGGlassPanel`, `KGCelebrationCard`, `.kgGlass` |

Glass never stacks on glass, and a game piece is never glass: a translucent target changes contrast
with whatever passes behind it, and she must find it at a glance.

# The kit

Tokens live in `03 iOS/KidsGamesApp/Modules/Common/Style/`, components in
`03 iOS/KidsGamesApp/Modules/Common/Components/`.

| Need | Use | Notes |
|---|---|---|
| A colour | `KGHue` (`.sky .mint .aqua .sun .apricot .pink .berry`, `.fog` for disabled) | Three tones: `light`, `base`, `deep`. `deep` is for lips and icon fills, never behind text |
| A screen's identity | `KGWorld` (`.sky .meadow .ocean .sunset .berry .candy`), set with `.environment(\.kgWorld, …)` | A game's world is `GameID.world`; a new game adds its case there |
| Type | `Font.kgDisplay`, `.kgTitle`, `.kgHeadline`, `.kgBody` | Rounded and heavy on semantic styles, so Dynamic Type works |
| Sizes | `KGLayoutReader { layout in … }`, then `@Environment(\.kgLayout)` below it | `margin`, `spacing`, `cornerRadius`, `buttonHeight`, `iconButtonSize`, `lipDepth`, `panelMaxWidth` |
| Background | `KGBackdrop()` | Reads the world; ignores safe areas |
| Primary action | `Button(…).buttonStyle(.kgChunky)` or `.kgChunky(.mint)` | At least 64 pt tall on every size |
| Game tile | `KGGameCard(title:world:isLocked:action:art:)` | Locked keeps its name, dims the art and shows a lock |
| Any other touchable surface | `.modifier(KGChunkySurface(…))` | Driven by `isPressed`, so a snapshot shows the pressed state |
| Back, settings, sound | `KGIconButton(systemName:label:action:)` | `label` is the VoiceOver label and is required |
| A number in the HUD | `KGStatPill(systemName:value:label:)` | VoiceOver reads the label, then the value |
| Message or small form | `KGGlassPanel { … }` | Stops at `panelMaxWidth` on iPad |
| Round or level end | `KGCelebrationCard(title:stars:) { actions }` with `.kgFloatIn(isShown)` | One slow float in; no burst |
| Progress | `KGStarMeter(earned:total:label:)` | Filled star against outline: shape, not only colour |
| Several glass controls in a row | `KGGlassGroup { … }` | One sampling region on iOS 26 |
| A custom glass shape | `.kgGlass(tint:in:)` | The only door to Liquid Glass |
| See it all | `KGStyleGallery` (DEBUG) | Launch argument `-style-gallery`; also the snapshot reference |

Promote a new shared piece into `Common/Components` when a second screen needs it, with its states in
`KGStyleSnapshotTests`.

# Recipe for a screen

```swift
KGLayoutReader { layout in
    ZStack {
        KGBackdrop()
        VStack(spacing: layout.spacing) {
            KGGlassGroup {
                HStack {
                    KGIconButton(systemName: "chevron.backward", label: "common.back") { dismiss() }
                    Spacer()
                    KGStatPill(systemName: "star.fill", value: "\(stars)", label: "game.stars")
                }
            }
            playfield            // solid pieces, sized from the space it is given
            Button("common.ok") { next() }.buttonStyle(.kgChunky)
        }
        .padding(layout.margin)
    }
}
.environment(\.kgWorld, GameID.puzzle.world)
```

1. Root the screen in `KGLayoutReader` and set its world.
2. Lay out from `layout` and the given size. Never read `UIDevice`, the idiom, a size class or an
   orientation flag; [screen orientation](/design/screen-orientation.md) still owns fit, chrome
   placement in short layouts, and rotation.
3. Put words in the String Catalog ([localization](/engineering/localization.md)); the kit takes
   `LocalizedStringKey`.
4. Add the screen's snapshots on iPhone and iPad, portrait and landscape, with
   `.environment(\.kgGlassRendering, .solid)`.

# iPhone and iPad

`KGLayout.make(for:)` picks a scale from the **shorter side** of the space, so a rotation never
changes it and an iPad in a narrow Split View gets the iPhone scale.

| Scale | Shorter side | Devices | Button | Icon button | Margin | Radius |
|---|---|---|---|---|---|---|
| compact | under 600 | iPhone; iPad in a narrow split | 64 | 56 (48 when short) | 16 | 24 |
| regular | 600 to 899 | iPad 11″ | 72 | 64 | 24 | 28 |
| large | 900 and up | iPad 13″ | 80 | 72 | 32 | 32 |

`isShort` (height under 500, iPhone landscape) shrinks chrome so the playfield keeps its room;
`isWide` is for choosing a row against a column. Grids still choose counts from both dimensions
(`GameGridLayout`).

# Glass rules

- Glass comes only from `kgGlass` and the components built on it. `scripts/agent/conventions.rules`
  flags a direct `glassEffect`, `GlassEffectContainer`, or `.buttonStyle(.glass)`.
- One call covers three renderings: system Liquid Glass on iOS 26 and later, a thin material with
  the same tint and rim on iOS 18 to 25, and an opaque tinted fill under Reduce Transparency,
  Increase Contrast, or `\.kgGlassRendering == .solid`.
- Static only: no `.interactive()` glass, no `glassEffectID` morphs, no glass that animates its
  shape. The shimmer and the morph are light changes this app does not make.
- Glass sits over `KGBackdrop` or light, calm art. Never over a moving high-contrast scene.
- Text and symbols on glass are `kgText`. A tint is a hue's `base`; the kit keeps it faint.
- Snapshot tests pin `.solid`, because blur composites differently from machine to machine. Real
  glass is checked by eye in the gallery on an iOS 26 simulator or device.
- A snapshot of a screen with a backdrop compares byte by byte: pass `precision: 0.98,
  perceptualPrecision: 1` to `.window`. The library's perceptual comparison reports unchanged
  gradient-heavy images as different (measured 2026-11-15; see `KGStyleSnapshotTests`).

# Colour and type rules

- Text is `kgText` on every surface. White text on a hue fails contrast; the tests hold `kgText` at
  4.5:1 on every `base` and `light`.
- No hue is saturated above 0.6 or red-dominant (`KGStyleTests`). A new hue goes into `KGHue` with
  its name added to that test; it does not go into a view.
- State is never colour alone: locked is a lock and dimmed art, disabled is `fog` and a dimmed
  label, earned is a filled shape.
- The first palette (`kgPrimary`, `kgSecondary`, `kgAccent`) stays for screens not yet restyled and
  for parent screens. Do not mix the two palettes on one screen.

# Motion rules

Everything in [photosensitive safety](/design/photosensitive-safety.md) applies unchanged. The kit
adds exactly two motions, both answering a touch or a success: the press (a chunky face travels onto
its lip, a glass button squishes to 0.92, spring 0.3 s) and `kgFloatIn` (0.45 s, once). Under Reduce
Motion the press becomes an opacity change and the float a cross-fade. Anything that repeats still
goes through `KGSafeMotion`.

# Where it is used

The game menu (`GameMenuView`, `GameTileView`) and the in-game chrome (`GameHostView`: world
backdrop, glass back button at the chrome's fixed 44 pt, title, time-warning banner) are restyled
and are the reference for the next screens. The sprites of Jumping the Skies, Runner and Bubble
Garden and the Crystal Pop pearl are drawn in the play palette ([game art](/design/game-art.md));
the games' HUDs, hint bars, tiles and the Crystal Pop crystals still use the first style.
Restyle one screen per change, re-record its snapshots after reading the diff, and keep its tests.
Parent screens (`ParentControls`) stay on system `Form` styling: they are for adults.

# Verification

`KGStyleTests` (hue calm and contrast, layout over the size matrix, motion limits) and
`KGStyleSnapshotTests` (gallery on four sizes, component states) guard the kit. A screen built on it
adds its own snapshots; glass, Reduce Transparency, and Reduce Motion are checked by hand because a
test cannot set them.

# Related

[Accessible sensory-safe design](/design/accessible-design.md) owns the interaction rules this style
serves, and [design tokens](/design/design-tokens.md) lists the values. [Game art](/design/game-art.md)
owns the pieces in the play layer, and [touch response](/design/touch-response.md) owns what a touch
does in a speech activity.
