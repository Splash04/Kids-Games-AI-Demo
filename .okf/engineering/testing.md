---
type: Convention
title: Testing strategy
description: Swift Testing, integration and UI coverage, accessibility QA, performance checks, and the agent verification chain.
tags: [testing, swift-testing, accessibility, verification]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# The rule

Test deterministic game and service behavior with Swift Testing, isolate network dependencies, and
supplement automation with real-device accessibility and performance checks. After code changes,
run only the checks selected by the repository verification chain.

# Test layers

- Unit: game rules, seeded randomness, level progression, time-limit calculations, entitlement,
  localization fallback, persistence transformations, and concurrency-sensitive services.
- Integration: SwiftData persistence and migration, CloudKit synchronization and conflict behavior,
  offline queues, and StoreKit entitlement using controlled test environments.
- UI: menu and game navigation, parent authentication, Dynamic Type, interaction targets, and
  automated accessibility audits. The smoke run below covers every game in both orientations.
- Snapshot: static screens and states rendered to images and compared with references kept in the
  git-ignored `05 Snapshots/` cache at the repository root (`assertAppSnapshot`). Worktrees share the
  main checkout's cache automatically, and `run_check.sh test` skips snapshot suites when no run file
  is set; run `scripts/agent/run_check.sh snapshots` to verify (KG-137) —
  [snapshot runbook](/engineering/snapshot-testing.md).
- Manual: VoiceOver gameplay, color-vision simulation, Reduce Motion, sound-off operation, device
  rotation, offline play, cross-device sync, memory, energy, and frame pacing.

Use seeded generators for random game logic. Mock network behavior with `URLProtocol` or the service
boundary so tests do not depend on live services. XCTest remains appropriate for XCUITest and
performance APIs where Swift Testing does not provide the required harness.

**Cancellation tests (KG-045).** A continuation that is never resumed compiles under Swift 6, passes
ordinary tests and leaks everything it captured. Every service that bridges a callback API or keeps a
long-lived `Task` ([service contracts](/architecture/service-contracts.md)) has a test that starts its
async call and cancels it:

```swift
await expectFinishesAfterCancellation {
    _ = try await voice.speak(word)
}
```

The helper (`KidsGamesAppTests/Support/CancellationExpectation.swift`) cancels the call after 50 ms
and fails unless it finishes within 1 s, without awaiting the call itself, so a hung continuation
fails the test instead of hanging the run. The same leak is guarded twice more: the
`concurrency_continuation` and `concurrency_detached` rules in `scripts/agent/conventions.rules`, and
the concurrency checklist the independent review reads from `scripts/agent/review.rules`. The review also
appends the Open Code Review checklists from `.opencodereview/` ([decision](/logs/2026-12-17-open-code-review-rules.md)).

**Waiting on the main actor (KG-012).** Swift Testing runs suites in parallel and the snapshot suites
hold the main actor for seconds at a time. If a test polls for main-actor work (an update stream,
a ducking change, a listener), use a generous deadline — 15 s — and end as soon as the condition
holds. Five seconds was not enough: `MusicServiceTests.voiceSpeakingDucksAndRestores` failed
at 5 s in KG-094, KG-096 and KG-012 before its deadline was raised. For the same reason, never assert a
latency in the parallel unit run: the first-word test in KG-065 read 7.3 s there against 105 ms for the
app's own cold launch. Measure timing on a device instead (KG-100).

`expectFinishesAfterCancellation` (Support/CancellationExpectation.swift) defaults to that same 15 s
deadline (KG-104). At 1 s, `VoiceServiceTests.theSystemVoiceStopsWhenItsCallIsCancelled` failed behind
the snapshot suites. Pass a shorter `within:` only when the test needs a leak to fail fast, as
`CancellationExpectationTests` does.

When a cancellation test needs a particular operation to be in flight, await explicit readiness
events before starting the cancellation deadline. Bound the whole test with a Swift Testing
`timeLimit` so missing readiness still fails. In KG-107, a 15 s startup poll passed in isolation and
failed before the microphone consumer saw the utterance end in the parallel suite. Waiting for the
utterance-end and playback-start events preserved the existing 15 s shutdown checks.

**StoreKit in tests (KG-012).** `StoreKitTest` does not build here (its headers use an API deprecated
in iOS 18 and the project treats warnings as errors), and the command-line test run ignores a
scheme's StoreKit file, so purchase logic is tested through `StoreClient` with `FakeStoreClient`, the
local `.storekit` file is checked as data, and `AppStoreClient` is excluded from diff coverage and
checked by hand ([subscription](/features/subscription.md)).

# Verification chain

1. `./scripts/agent/change_scope.sh --mode worktree`
2. Run the checks named on its `CHECKS:` line.
3. Build with `./scripts/agent/run_check.sh build` when selected.
4. Test with `./scripts/agent/run_check.sh test` when selected.
5. Check conventions with `./scripts/agent/convention_check.sh` when selected.
6. Lint with `./scripts/agent/run_check.sh lint` when selected.
7. Format with `./scripts/agent/run_check.sh format` when selected; report `NOT CONFIGURED` as such.

Use the `verify-change` skill for this procedure. Never read raw build logs; request adapter details
from the saved log only when a verdict contains findings. A findings exit is not a reason to rerun.

# The UI smoke run

`./scripts/agent/run_check.sh smoke` runs the XCUITest suite `KidsGamesAppUITests` (scheme
`KidsGamesAppSmoke`) on this checkout's own simulator. It is separate from `run_check.sh test`, whose
scheme still tests only `KidsGamesAppTests`, so the unit run's time does not change.

The app opens on the [yard](/features/yard-hub.md) (KG-051), so every launch and relaunch calls `openToyBox()`:
it taps `yard.toybox` when that exists within a short wait and otherwise assumes the grid, so the suite also
runs after the one-line rollback. `testYardBothOrientations` checks the yard itself: every object
(`yard.dog`, `yard.toy.*`, `yard.singer.*`, `yard.toybox`, `yard.settings`) is hittable, inside the window and at
least 88 pt, the audit passes in portrait and after a rotation, the toy box opens the games and `toybox.close`
returns. `testDogGreetsOnOpen` (KG-083) waits for the dog button's accessibility value to read `greet` or
`greetBig`: the controller reports the behaviour it last played until the next decision or touch.

**What it checks**, per orientation (portrait, then landscape) and per game, in the toy box:

- every menu tile is hittable, at least 44 x 44 pt and inside the window;
- the game opens, and `game.back` is hittable, at least 44 x 44 pt and inside the window;
- a screenshot is attached, named `<device>-<orientation>-<game>`;
- Apple's accessibility audit (`performAccessibilityAudit`) passes, apart from the reviewed exclusions;
- the game survives a rotation to the other orientation, with `game.back` still on screen;
- back returns to the menu.

It also opens a locked game, checks the subscription prompt and closes it with "Not now", and opens
the parent PIN sheet and swipes it away without entering a PIN. Every failure message names the
device, the orientation and the game.

**"Busy / Application failed preflight checks".** A test or smoke run that fails before any test
starts with this launch error is the simulator, not the code: boot this checkout's device
(`xcrun simctl boot "$(scripts/agent/sim.sh udid)"`) and rerun. Seen three times in KG-051 and KG-050;
a plain rerun sometimes is not enough.

**Launch flags** exist only in DEBUG builds (`UITestingLaunch`); a release build ignores them and
contains no `ui-testing` string:

- `-ui-testing`: an in-memory store (no child data, no network), UIKit animations off and the free
  tier (no first-launch trial), so Runner, Color Match, Bubble Garden and Crystal Pop are locked.
- `-ui-testing-unlock-all`: with `-ui-testing`, the subscription reports active, so every game opens.
- `-ui-testing-companion-name`: with `-ui-testing`, the dog is already named «Бим», so the app opens on
  the yard; without it the first-launch name picker shows (`testFirstLaunchNamesTheDog`). The smoke
  `launch` passes it by default.
- `-companion-debug`: the yard shows the companion's last decision (`CompanionDebugOverlay`, KG-083). It
  works without `-ui-testing`, because it touches no store; the smoke run never passes it, so the audit and
  the snapshots see no overlay.

The test pins English with `-AppleLanguages (en) -AppleLocale en_US`.

**Matrix.** `run_check.sh smoke --matrix` adds iPhone SE (3rd generation) and iPad Pro 13-inch (M5)
as extra destinations of the same run. Each is this checkout's own simulator of that type
(`scripts/agent/sim.sh udid --device-type`), never a device of the maintainer's. Run it when a change
touches layout or the game chrome. A game that fails on one of them is a finding against the
[screen-orientation audit](/design/screen-orientation.md), not a reason to exclude it.

**Reading the result.** The verdict is `SMOKE OK` or `SMOKE FAILED (n error(s))`, with one line per
failure; `run_check.sh smoke --details` re-reads the log. The result bundle, with every screenshot, is
`.tmp/smoke.xcresult` (never committed): open it in Xcode and pick the test's attachments, or export
them with `xcrun xcresulttool export attachments --path .tmp/smoke.xcresult --output-path <dir>`.

**The exclusions table.** The audit's known, reviewed findings live in one table,
`03 iOS/KidsGamesAppUITests/AuditExclusions.swift`. A row names one audit type and one element
(an identifier, an identifier prefix or a label fragment) with a concrete reason, so it can never hide
a whole category. Anything the audit reports that no row covers, in both of the two audit runs per
screen, fails the run. An issue only one of the two runs reports (the audit samples the live screen and
is sometimes transient) does not fail it, and is never dropped in silence either: it is printed as a
`warning:` line and attached to the result bundle as "transient audit issue". One that keeps coming
back becomes a reviewed row or a fix. Adding a row is a
reviewed change: say so in the pull request, and give the reason a layout or design ticket would need.
The audit does not cover photosensitive safety; that stays with
[photosensitive safety](/design/photosensitive-safety.md).

# Conflicts and gaps

- Apply the 64-point project target from [accessible design](/design/accessible-design.md), not the
  test plan's generic 44-point platform floor.
- Liquid Glass testing is out of scope unless the optional variant is explicitly approved.
- Performance thresholds differ across source documents. Treat the release checklist as a gate to
  resolve and measure, not permission to choose the most convenient number. Coverage thresholds are
  settled in [quality gates](/engineering/quality-gates.md).

# Manual release matrix

| Dimension | Cases |
|---|---|
| Device | Oldest available supported iPhone/iPad and current models |
| Layout | Portrait, landscape, split view where supported |
| Accessibility | VoiceOver, Reduce Motion, Differentiate Without Color, largest Dynamic Type |
| Appearance | Light/dark system appearance and system-chrome contrast |
| Connectivity | Offline launch/play/save; reconnect/sync only if CloudKit ships |
| Commerce | Free, trial, active, pending, cancel, expired, revoked, restore, offline entitlement |
| Performance | Launch, 60 FPS, memory, energy on oldest supported hardware |

Current patterns live in `03 iOS/KidsGamesAppTests`. Coverage is a gate since 2026-10-13: at
least 80% of changed executable lines in the logic layers, and a whole-app floor of 28%. The command,
scope, artifact, thresholds and exception marker are in [quality gates](/engineering/quality-gates.md).
