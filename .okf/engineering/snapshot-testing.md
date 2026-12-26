---
type: Runbook
title: Snapshot tests and the local cache
description: Where snapshot reference images live, how a new machine gets its own baseline, how to record and verify them, and the rules that keep a snapshot failure meaningful.
tags: [testing, snapshots, runbook]
generated:
  by: human:Kids-Games-maintainer
  at: 2026-10-06T00:00:00Z
---

# What is where

- **Library:** Point-Free `swift-snapshot-testing`, linked into the unit-test target.
- **Helper:** every snapshot goes through `assertAppSnapshot` in
  `03 iOS/KidsGamesAppTests/Support/SnapshotSupport.swift`. Never call `assertSnapshot` directly — it would write
  images next to the test file, inside the repository.
- **References:** `<main checkout>/05 Snapshots/<env>/<Suite>/<hash>/` at the repository root (git-ignored).
  Every worktree and shadow clone resolves the main checkout's cache via
  `git rev-parse --path-format=absolute --git-common-dir`. `<env>` is the first 12 hex characters of the
  sha256 over Xcode version, simulator runtime, device type, and `swift-snapshot-testing` version, so a
  toolchain update simply finds no images instead of producing false failures.
- **Lock file:** `03 iOS/KidsGamesAppTests/Snapshots.lock` (committed, sorted `<Suite> <hash>` lines).
  Only `scripts/agent/snapshots.sh accept` (or one-time `adopt`) writes it. `commit_precheck.sh` blocks
  staged changes to a suite's inputs when its lock line is stale (KG-138).
- **Run file & skipping:** `scripts/agent/snapshots.sh` writes a JSON run file (suite → folder) and passes
  `TEST_RUNNER_SNAPSHOT_RUN_FILE`. Without it, Swift Testing suites are skipped via `.enabled(if: SnapshotPolicy.hasRunFile)`,
  so plain `run_check.sh test` neither records nor fails on a Mac with an empty cache.
- **Script:** `scripts/agent/snapshots.sh` — `status`, `adopt`, `baseline`, `verify`, `accept`, `remove`, `prune`.
  The build-free hashing/lock/classification logic lives in `scripts/agent/snapshot_lock.py`.
  Determinism inputs set per run: `TEST_RUNNER_TZ=UTC`, fixed `en`/`US` language/region, light simulator appearance
  (restored afterwards), and animations off.

# A new machine

On a fresh clone, the cache starts empty and `run_check.sh test` skips snapshot suites cleanly:

```bash
scripts/agent/snapshots.sh status        # says which suites need baselines (no build)
scripts/agent/snapshots.sh baseline      # renders missing base-branch baselines in .tmp/snapshot-base
# Or migrate KG-137 `current/` folders once:
scripts/agent/snapshots.sh adopt
```

Switching branches never re-renders when the target hashes are already cached.

# A new worktree

A git worktree automatically resolves `<main checkout>/05 Snapshots/` through `git rev-parse --git-common-dir` —
no populate step is needed. Shadow clones set `SNAPSHOT_STORE_READONLY=1`, so they can never record or mutate
the shared cache.

# Adding, reviewing, and accepting snapshot suites

Every snapshot test file declares what it draws with one or more `// snapshot-covers:` lines in its
first 20 lines (files or folders relative to the repo root). Shared tokens and assets live in
`SNAPSHOT_SHARED_PATHS` in `scripts/agent/snapshot.conf` (kept separate from `project.conf` so snapshot
config edits do not invalidate unrelated skill evals).

`scripts/agent/snapshots.sh verify` renders the working tree with recording off and classifies each suite:

- **MATCH** — pixels match (if matched against an older hash, copies the images under the new hash so it will not re-render).
- **CHANGED** — inputs changed and pixels changed. Expected for an intended UI edit: **read each `REFERENCE`/`RENDERED` pair before accepting**.
- **UNEXPECTED** — inputs did *not* change yet pixels changed (an undeclared dependency or a regression). Exits `1`; **never accept blindly**.
- **NEW** — no lock line or cached baseline yet.
- **NOT RUN** — no per-suite result in `.xcresult` (crash or build failure); never treated as a match.

Accepting an intended change:

```bash
scripts/agent/snapshots.sh accept <Suite>…      # or --changed, or --verified (after pixel-identical MATCH)
```

`accept` records under the current hash, re-runs once with recording off to prove determinism (a differing
second run deletes the images and fails), and then updates `03 iOS/KidsGamesAppTests/Snapshots.lock`.
When removing a suite, run `scripts/agent/snapshots.sh remove <Suite>`. Run `scripts/agent/snapshots.sh prune`
to remove cached hash folders no lock on base, `HEAD`, or the working tree references.

# In CI (base vs head on one runner, KG-139)

CI needs no stored reference images. The `snapshots` job in `.github/workflows/ios-ci.yml` renders
the PR's base commit and head on the same macOS runner image (same simulator, OS, and fonts):

```bash
./scripts/agent/snapshots.sh --ci baseline   # stores in $RUNNER_TEMP/kg-snapshots; base from origin/$GITHUB_BASE_REF
./scripts/agent/snapshots.sh --ci verify     # classifies MATCH / CHANGED / UNEXPECTED / NEW / NOT RUN
```

- Fails only on `UNEXPECTED` or `NOT RUN`; `CHANGED` passes and uploads `.tmp/snapshots/failures`
  as the `snapshot-diffs` artifact (7-day retention) so the reviewer can inspect each pair.
- Writes one Markdown line per suite to `$GITHUB_STEP_SUMMARY`.
- `--ci` refuses `prune` (the ephemeral runner store is discarded when the job ends).
- Label-gated in the private repo (`run-ios-ci`); runs on every PR in the demo when
  `IOS_CI_ALWAYS=true`.

# Never the simulator's key window

The simulator is shared: another session rotates it, resizes it or taps in it. A snapshot that
draws through its real key window (`.image(drawHierarchyInKeyWindow: true)`) inherits that window's
frame, safe area and orientation, and passes or fails with them — measured in KG-030, where the menu
went red an hour after it was recorded, on unchanged code.

- Render through `.window(size:traits:)` (`Support/WindowSnapshotting.swift`) when a screen needs
  `drawHierarchy` — Liquid Glass controls do: plain `layer.render` drops switch knobs and whitens
  navigation titles. It pins the frame, a zero safe area, the traits and a portrait host.
- Everything else may keep the library's own `.image(layout:traits:)`, which never uses the key
  window.
- Never read the scene's geometry, the status bar or the key window in a snapshot test.

# What to snapshot

SwiftUI effects that the compositor applies — `.grayscale`, `.colorMultiply` and similar filters —
are dropped from the recorded image (measured in KG-027: a grayscale lineup recorded in full colour).
Apply the tone inside the drawing instead, as `CharacterView.Style` does, and look at the image.

Static states — a screen, a sheet, a dialog, a game's start position — at a fixed size with
explicit traits (light/dark, a large text size where it matters). Never a running animation or a
physics frame: that is timing, and it will flake.
