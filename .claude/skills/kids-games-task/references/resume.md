# Resume — state without a state file

`state.sh preflight "<source>"` recomputes everything from git, the work dir
(`$HARNESS_WORK/<KEY>/`, default `.tmp/harness/<KEY>/`) and three content-keyed receipts. Obey
`RESUME_AT`; do not re-run earlier steps "to be safe" — re-running the branch, commit or publish
step is not free and publishing has side effects.

| `RESUME_AT` | State it means | Do |
|---|---|---|
| `intake` | no `task.md` for this key yet | step 1 |
| `branch` | task loaded, still on `main` | step 2 (an existing `*/KEY-*` branch is resumed by `start-branch`) |
| `plan` | on the branch, nothing done, no plan (attended) | step 3 |
| `plan-gate` | a plan exists but no approval matches it — or it was edited after approval | re-present the plan's block and ask. **Never implement from a plan whose approval you cannot prove** |
| `implement` | dirty tree without a valid verify receipt (or unattended, nothing done yet) | step 4 |
| `maps` | `REPO_MAP: stale` | step 5 |
| `commit` | verified, dirty | step 6 |
| `review` | commits, clean tree, no valid review receipt | step 7 |
| `harness` | reviewed, findings not captured | step 8 |
| `publish` | all receipts valid | step 9 |
| `done` | `<work>/published` exists and nothing is unpushed | report the recorded link; never publish again |

Ambiguity resolves toward the **earlier, safer** step. A dirty tree with no valid receipt is never
assumed verified.

## Receipts are conclusions, not claims

| Receipt | Issued only when | Invalidated by |
|---|---|---|
| verify | every check `change_scope.sh` says the diff owes left fresh evidence (`run_check.sh` writes it on a pass) | any code edit |
| review | `independent_review.sh` recorded a review of this change set (not a setup error) | any code edit |
| harness | the review receipt is valid | any code edit |

A refused receipt prints `MISSING:` and the `NEXT:` command per gap and writes nothing — run those
lines; never work around the refusal.

**Committing invalidates nothing** (the manifest pairs paths with content, not patch text), and
**neither does a knowledge commit** (`.okf/`, `.claude/harness/`, skill `*.md` are excluded) — which
is what lets step 8 commit the ticket's state without sending the ladder back to review.
`set-state` also moves the ticket into its state folder (`.okf/tickets/<state>/`, a staged `git mv`), so
that commit carries both its old and new path — `state.sh changed` lists both sides.

The work dir holds only what steps produced: `task.md`, `plan.md`, `plan.approved` (the plan's
hash), `questions.md`, `review/`, `report.txt`, `published`. Delete it and the flow recomputes —
the cost is re-running checks, never a wrong answer.
