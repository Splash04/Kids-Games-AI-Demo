---
type: Playbook
title: Build & Verification Chain
description: The ordered script chain that verifies a change, what each step decides, and the rule that only an observed verdict counts.
tags: [process, testing, verification]
generated:
  by: human:Kids-Games-maintainer
  at: 2026-10-06T00:00:00Z
---

# The rule

`scripts/agent` wraps the raw build commands and prints **compact verdicts instead of logs**. That
is the whole point: nobody, human or agent, should be parsing build output. The raw commands stay
documented as the reference for what the scripts do, and as the fallback when one misbehaves.

# The chain

Run in this order after any change:

1. `scripts/agent/change_scope.sh` — classifies the diff and prints `recommended_checks`. Start
   here; it decides which of the rest are needed, so you do not run a test suite for a docs edit.
2. `scripts/agent/run_check.sh build` — `xcodebuild … -scheme KidsGamesApp build` on this checkout's
   own iPhone 17 Pro simulator (`BUILD_CMD` in `scripts/agent/project.conf`, UDID from
   `scripts/agent/sim.sh`). Verdict plus deduped errors.
3. `scripts/agent/run_check.sh test` — the same scheme's `test` action, which also compiles
   `KidsGamesAppTests` (`TEST_CMD`). Prints only failures.
4. `scripts/agent/convention_check.sh` — project rules the standard linter does not cover.
5. `scripts/agent/run_check.sh lint`, then `run_check.sh format` — code style, **after** tests
   pass, never before.
6. `scripts/agent/run_check.sh smoke` — when the change touches a view, a `*Scene.swift` or
   `GameContainer/`: the UI smoke run (`SMOKE_CMD`), every game in both orientations plus an
   accessibility audit, on this checkout's own simulator (about 3 minutes). `--matrix` adds iPhone SE
   and iPad (about 4 minutes) for a change to layout or the game chrome. It is an owed check:
   `change_scope.sh` names `smoke` when the diff matches `SMOKE_GLOBS` in `project.conf`.
   What it covers, how to read its screenshots (`.tmp/smoke.xcresult`) and the exclusions-table rule
   are in [testing](/engineering/testing.md).

# The pre-PR gate

There is no CI runner ([decision](/logs/2026-10-21-no-ci-local-pre-pr-gate.md)). The chain above and
the independent review run on this machine, at the end of the task, **before** the pull request is
opened. `scripts/agent/pr_gate.sh` is the one place that decides whether they did.

| Owed check | Owed when the diff touches |
|---|---|
| build, tests, conventions, lint | source, tests or the project (`BUCKET_RULES`) |
| `concurrency` | any changed `*.swift` file (`run_check.sh concurrency` → `concurrency_check.sh`: strict concurrency build, SwiftLint concurrency rules, convention concurrency rules; `--tsan` adds Thread Sanitizer; KG-123) |
| `coverage`, `quality` | `QUALITY_GLOBS`: the app and its unit tests. `quality` is `quality_gates.py static`; `coverage` is changed-line coverage, owed with the tests and refused by `run_check.sh coverage` until this change set has its own passing test run (KG-067) |
| `smoke` | `SMOKE_GLOBS`: an app view (`*View.swift`, `Views/`), a `*Scene.swift`, `GameContainer/`, app `Resources/`, the Xcode project, `KidsGamesAppUITests/` |
| `harness-lint` | `HARNESS_GLOBS`: settings, hooks, skill scripts, manifests and `SKILL.md`, OpenCode files, git hooks, `scripts/agent/`, `AGENTS.md` |
| `api` | `API_GLOBS`: `04 API/`, `scripts/api/`, `03 iOS/Packages/KidsGamesAPIClient/` (`run_check.sh api` → `scripts/api/test.sh`: contract lint, codegen drift, deno fmt/lint/test, pgTAP, integration tests; KG-110) |
| `evals-owed` | `EVALS_GLOBS`: skills, eval cases and fixtures, `scripts/agent/`, the ticket template. Advisory at verify; the gate runs the eval-status checker live and blocks unless the evals are current or deferred to an open ticket (`evals_deferred_to:`) |
| `ci-syntax` | named by `change_scope.sh` for scripts outside `scripts/agent/` (its CI bucket), but **nothing runs it**: `run_check.sh` has no such kind (SETUP ERROR) and the receipt does not ask for it. Report it as `NOT CONFIGURED`, never as passed, and run the script's own test through `run_check.sh agent-tests` (KG-085, KG-063) |

A docs-only change owes no check and needs only the review.

**`VERDICT: PR READY`** needs:
- a task branch;
- a clean tree;
- at least one commit ahead of `origin/main`;
- a verify receipt: every owed check left fresh evidence for this change set;
- a review receipt: `independent_review.sh` recorded a review of it;
- `scripts/agent/push_checks.sh` passing, run live: the secret history audit, `convention_check.sh
  --all` and `quality_gates.py static`. It is the list the pre-push hook runs, so a PR is never READY
  for a push the hook would refuse (KG-053). A failure lists each finding as file:line, with the
  failed check's command as its `NEXT:` line.

Anything else is `PR BLOCKED (<what>)`, with the exact `NEXT:` commands. `--full` also requires
fresh evidence for every configured kind, owed or not, for a final pass before a release.

**The review is required.** One exception: a review that came back `UNAVAILABLE`, meaning no engine
answered. It passes, because a missing engine must not stop all work, and it is recorded in the
review receipt (`review: unavailable — …`) and in the PR body. A review that never ran leaves no
record, so it is never this exception.

**Who calls it:**
- **`publish.sh`** refuses unless the gate is ready, and copies `--print-summary` into the PR body
  under "Checks run before this PR";
- **`guard.sh publish`** blocks on the gate's BLOCK;
- **`.claude/hooks/pr_gate_hook.py`**, a Claude Code PreToolUse hook on Bash. It denies these unless
  the gate is ready:
  - `gh pr create` or `gh pr new`;
  - a `gh api` write to a `…/pulls` collection;
  - a GraphQL `createPullRequest`;
  - `curl` to `api.github.com` doing either;
  - `hub pull-request`.

  It answers `ask` when it cannot tell, and `deny` when the gate is missing or cannot run;
- **the OpenCode plugin** runs the same hook script.

**Its limits:**
- A PR opened from inside a script file is invisible to the hook, which is why `publish.sh` gates
  itself.
- `cd elsewhere && gh pr create` is gated against the payload's working directory.
- Knowledge files (`.okf/`, skill markdown) are outside the receipt's manifest by design, so a
  docs-only edit after the review does not make the receipt stale.
- The maintainer's own terminal is deliberately not gated. A PR opened from it has no "Checks run
  before this PR" section.

# What counts as verified

**Only an observed verdict.** A step you decided was unnecessary was not run, and a step whose
output you did not read did not pass. Say which of the steps ran, and quote each verdict line. "Ran
the chain" is not a report; one verdict line per step is.

Exit 1 from a check usually means **findings**, not a crash. Record them and continue — re-running a
command that reported findings does not make them go away, and a retry loop against a stable finding
is the most common way an unattended run burns its budget.

# Verify the thing the change actually breaks

`KidsGamesAppTests`, the unit-test target. The shared scheme's build action compiles only the app,
so `run_check.sh build` can pass while the tests no longer compile. A renamed type, a changed
initializer, or a main-actor isolation mismatch (the project defaults every type to `MainActor`)
breaks only the test target. Only `run_check.sh test` clears a change that touched a type a test
uses.

# When a verdict looks impossible

The chain is incremental by default, which is what makes it fast enough to run every time. The trade
is that a verdict can come from a stale cache. Before concluding the build system is wrong, re-run
the failing step clean. If it then passes, the cache was the answer and the finding was noise —
write that down rather than remembering it.

# Related

- [Shell gates that fail silently](/ai-workflow/shell-gates-that-fail-silently.md) — the two shapes
  that make a step in this chain report clean without running.
