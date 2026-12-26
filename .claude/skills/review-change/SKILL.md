---
name: review-change
description: Reviews the current change set with an independent model rather than the one that wrote it — Copilot first, Claude when Copilot cannot answer — and reports High/Medium findings as file:line through a script-built report. Never edits code; hands findings back to the caller to fix. Use for "review my changes", "review this branch", "code review before I push", or as step 7 of kids-games-task.
---

# Review a change

**The model that wrote the code is the worst judge of it.** `independent_review.sh` sends the diff
to an engine in a fresh process that never saw the authoring session; `review_report.sh` turns what
it printed into the report. You pick the scope and the tier, run two commands, and paste.

## Hard rules

1. **The report is `review_report.sh`'s stdout, pasted.** Never assemble it, and never edit a line
   it produced — not to drop, merge, re-grade, reword or add a finding.
2. **Report the verdict by table lookup, never by judgement.** Exactly one state is clean.
3. **Zero files reviewed is a broken invocation, not a pass.** When workspace `--dry-run` returns
   `FILES REVIEWED: 0`, say explicitly that there are **no uncommitted changes (0 files reviewed —
   not a clean review)** before switching to the committed range or stopping.
4. **Never edit code, never touch git.** Findings go back to the caller, who holds the reasoning
   that wrote the code and fixes it there.
5. **Never block.** Findings advise; a person or the caller's loop decides.
6. **Same model every round.** A different model is a different prompt cache and re-pays the diff.
7. **Diff and rules only.** Task text never goes to the engine — fetched sources carry credentials.
8. **Snapshot changes.** When a diff updates `Snapshots.lock` or reports `CHANGED` snapshot suites, note "read the pair before accepting" and never treat an `UNEXPECTED` pixel diff as approved.

## Steps

`A=./scripts/agent` from the repository root; `W` = the caller's work dir, else `.tmp/agent/review`.

| # | Step | Do this |
|---|---|---|
| 1 | scope | committed work on a branch → `--from $(git merge-base HEAD origin/main 2>/dev/null \|\| git merge-base HEAD main) --to HEAD`; only uncommitted edits → no range flags. Say which. A caller passes its literal `REVIEW_CMD:` — use it verbatim |
| 2 | size | `$A/independent_review.sh <scope> --dry-run` — `FILES REVIEWED: 0` stops here: report `no uncommitted changes (0 files reviewed)` and fix the scope (rule 3) |
| 3 | tier | add `--hard` only for Swift 6 concurrency, Keychain/parent credentials, StoreKit, CloudKit, the parent gate or other child-safety surfaces. **Never for size.** Name the reason in one clause |
| 4 | review | `mkdir -p $W && $A/independent_review.sh <scope> [--hard] --out $W/review.md 2>&1 \| tee $W/engine_out.txt` |
| 5 | report | `$A/review_report.sh --out-file $W/engine_out.txt --reason "<step 3 clause>" [--rounds "<n> of 3"]` — **paste its stdout, add nothing** |

`tee`, never `>`: the output must stay visible and land in the file step 5 reads.

## Verdict → what it means

`review_report.sh` already wrote the `REVIEW:` line; this table is for explaining it, not rewriting it.

| `REVIEW:` | Means | Caller does |
|---|---|---|
| `clean` | the engine answered and found nothing | continue |
| `clean, <k> known` | every finding matched a rejection record on an unchanged file (`KNOWN`) | continue; `RECHECK` lines still count as open findings |
| `clean over partial coverage — …` | part of the change was not reviewed | name the gap in its report |
| `<n> high, <m> medium` | findings, verbatim (with `, <k> known` when unchanged rejects matched) | triage ([triage.md](references/triage.md)) |
| `… over partial coverage — …` | findings, and part unreviewed | triage, and name the gap |
| `unavailable — …` | no engine answered | [fallback.md](references/fallback.md); never clean, never a blocker |
| `setup error — …` | the invocation was wrong (often 0 files) | fix the scope; rerun |
| `not run — dry run only` | step 2 output, not a review | go on to step 4 |

## Fix loop — the caller's, never this skill's

Called by `kids-games-task` (step 7) or a person: review → the **caller** fixes in its own context →
re-verify → new commit → re-review the same range, same model → **at most 3 rounds**. Each finding
ends `fixed <sha>`, `declined <evidence>` or `deferred <ticket>`, checked by
`scripts/agent/review_triage.py`; the rules for declining are in [triage.md](references/triage.md).
Leftover findings are reported, never a reason to withhold a commit or PR.

**Stop earlier when a round finds only edge cases.** Sometimes a round's only findings are new edge
cases of an approximation, such as a regex standing in for a parser, or a heuristic check.
- **Check first.** For each one, check whether it occurs in this repository: `rg` the shape, read
  the file.
- **When none occurs:**
  - fix nothing, and start no next round;
  - list the edge cases;
  - after the pasted report, write one line giving the developer the choice: fix them, or record
    them as **known limits**, each with when to reopen it
    ([triage.md](references/triage.md#edge-cases-of-an-approximation)).

Measured: a regex-over-source check drew one new edge case per round for thirteen rounds, across two
reviewer models, until a person stopped it.

## Report

`review_report.sh`'s block, verbatim — `REVIEW`, `ENGINE`, `MODEL REASON`, `SCOPE`, `COVERAGE GAPS`,
`FINDINGS`, `ROUNDS`, `REPORT`. Field meanings: [output-contract.md](references/output-contract.md).
