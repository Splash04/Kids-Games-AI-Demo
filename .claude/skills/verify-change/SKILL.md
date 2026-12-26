---
name: verify-change
description: Runs this project's check chain after a code change — scope, build, tests, conventions, lint — and reports one compact verdict line per step instead of raw tool output. Use after finishing any edit, before committing, when asked "does this build", "run the checks", "is my change green".
---

# Verify a change

Runs the chain and reports what it said. **This skill does not fix anything** — it has the diff but
not the reasoning that produced it, and a plausible fix from outside that context papers over real
defects.

## Hard rules

1. **Findings are a normal result.** Exit 1 means the tool found things. Record it and continue;
   **never re-run a command that reported findings** hoping for a different answer.
2. **A step that did not run is not a step that passed.** `NOT CONFIGURED` and `skipped` are
   reported as themselves, never folded into "green".
3. **Never read the raw log.** Each script prints its log path; use `--details` to pull specifics
   out of the file it already wrote.
4. **Every line of the report is copied from a verdict line**, not summarised from output.
5. **Stop at a setup error (exit 2).** The tool could not run, which is not a pass — report it and
   say what is missing.
6. **A pass records its own evidence.** `run_check.sh` writes it (`scripts/agent/lib/evidence.sh`),
   keyed to the change set, and the task flow's verify receipt is issued only over it. Never write,
   copy or edit evidence, and never re-run a check only to refresh it after an unrelated edit — the
   edit is the reason it is stale.

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | scope | `./scripts/agent/change_scope.sh` — read the `CHECKS:` line; it says which of the rest are needed |
| 2 | build | `./scripts/agent/run_check.sh build` |
| 3 | test | `./scripts/agent/run_check.sh test` — when scope recommends it, or a test file changed |
| 3b | coverage | `./scripts/agent/run_check.sh coverage` — right after step 3, never without it: it reads the result bundle step 3 wrote. The verify receipt asks for its evidence |
| 4 | conventions | `./scripts/agent/convention_check.sh` |
| 5 | lint | `./scripts/agent/run_check.sh lint` |
| 5b | leaks | `./scripts/agent/run_check.sh leaks` — when `CHECKS:` names `leaks` (any `.swift` change): retain cycles and lifetime hazards on added Swift lines |
| 6 | format | `./scripts/agent/run_check.sh format` |
| 7 | quality | `./scripts/agent/run_check.sh quality` (`quality_gates.py static`) — module boundaries, tests that assert nothing, duplication, privacy manifest, translations, imports, snapshots for new views; whenever step 4 runs |
| 7b | smoke | `./scripts/agent/run_check.sh smoke` — when `CHECKS:` names `smoke` (a view, a `*Scene.swift`, `GameContainer/`, `Resources/`, the Xcode project or the UI tests): every game in both orientations on a simulator, with an accessibility audit (~3 min). Add `--matrix` (iPhone SE and iPad too, ~4 min) when the change touches layout or the game chrome |
| 7c | snapshots | `./scripts/agent/run_check.sh snapshots` — when `CHECKS:` names `snapshots`: verify snapshot suites against `05 Snapshots/` and `Snapshots.lock`. Report `CHANGED` suites as "read the pair before accepting"; `UNEXPECTED` and `RUN FAILED` (`NOT RUN` or non-zero exit with all suites passing) exit 1 |
| 7d | evals | `./scripts/agent/run_check.sh evals-owed` — when `CHECKS:` names `evals-owed`: the skill evals this change still owes, no model call. **Advisory** here: report the owed commands and go on; the pre-PR gate blocks on it |
| 8 | harness | `./scripts/agent/run_check.sh harness-lint` — when `CHECKS:` names `harness-lint`: hooks, git hooks and plugins that fail open if malformed |

Skip a step only when step 1 says it is not needed, and record it as `skipped (not in scope)`.

If a command is missing from `project.conf`, say so in the report and name the variable. Do not
substitute a command you guessed — a check that ran something other than what CI runs is worse than
no check, because it reports green on a tree CI will reject.

## Long runs on Antigravity

Launch slow checks (`scripts/agent/run_check.sh test`, `scripts/agent/run_check.sh smoke`, `scripts/agent/snapshots.sh verify`) asynchronously (`WaitMsBeforeAsync: 500`, `NotificationTimeoutSeconds: 180`). While running, inspect `scripts/agent/git_ro.sh diff` strictly **read-only** (criteria, Swift 6 concurrency, accessibility/sensory rules, edge cases) — zero mid-run edits — and label notes `PRE-REVIEW (in-session, same model — cache-warm check, NOT independent)`. On a 180s notice if still running, run one `manage_task(status)` check (never poll). Never weakens `scripts/agent/independent_review.sh` or `scripts/agent/pr_gate.sh` ([antigravity-cache.md](.okf/ai-workflow/antigravity-cache.md)).

## Reading a finding

`file:line: level: message` — the shape every script here emits. Group them by file when reporting
more than a handful; quote at most the first few and give the count.

An error blocks. A warning is information unless the project has decided otherwise. Say which is
which; a report that merges them makes the caller re-read the output you were meant to summarise.

## Report

```
SCOPE:       <verdict line>
BUILD:       <verdict line>
TESTS:       <verdict line>
COVERAGE:    <verdict line>
CONVENTIONS: <verdict line>
LINT:        <verdict line>
LEAKS:       <verdict line>
FORMAT:      <verdict line>
QUALITY:     <one verdict line per gate: BOUNDARIES, ASSERTIONS, DUPLICATION, PRIVACY, STRINGS, IMPORTS, SNAPSHOTS>
SMOKE:       <verdict line>
HARNESS:     <verdict line>
BLOCKERS:    <one line per thing the caller must decide, or "none">
```

`BLOCKERS` is the only line you write yourself. Everything above it is copied. A step that was not
configured reports `NOT CONFIGURED (<VAR> unset)`; a step outside scope reports `skipped (not in
scope)`.
