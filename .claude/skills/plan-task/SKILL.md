---
name: plan-task
description: Turns a loaded Kids-Games task (task.md or a KG ticket) into a researched implementation plan, or with --fix into the minimal working-tree change that plan describes — finding the owning files through the knowledge bundle, the repository map and git history. Never touches git. Use when asked to "plan KG-013", "how would we implement this ticket", "implement the plan", or as steps 3-4 of kids-games-task.
---

# Plan a task

Atomic child: **research → plan (default) or implement (`--fix`)**. The parent owns git and runs the
check chain afterwards. Every step is a command, so it runs on small and local models.

## Hard rules

1. **Never mutate git.** No `add`, `commit`, `checkout`, `stash`, `reset`, `clean`. Read-only git
   (`log`, `show`, `diff`, `blame`) is encouraged in step 4.
2. **Never invent the target.** Cannot name the files and the behaviour → step 5 decides; a
   speculative change is worse than none.
3. **Plan mode edits only the plan file.** Only `--fix` edits code.
4. **Change only what the acceptance criteria ask.** Note adjacent defects in the report instead.
5. **Product values are not yours to choose.** A value `.okf/features/product-decisions.md` lists as
   undecided is a question (step 5), never a default.
6. **A task already satisfied is a result, not a change.** Report `NO CHANGE NEEDED` with the
   evidence; never edit to have something to show.
7. **A game task belongs to a dedicated game-planning flow.** `task_type: game` → hand it there; do not plan it here.

## Arguments

| Arg | Meaning |
|---|---|
| `--task-file <path>` | the parent's `task.md` (or `--ticket KG-NNN` → `.okf/tickets/<state>/KG-NNN-*.md`) |
| `--out <path>` | where the plan goes (default: the path `plan_check.py --where <KEY>` prints; never in the tracked tree) |
| `--fix [--plan <path>]` | implement: the approved plan when given, else plan inline first |

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | read | the task file (its acceptance criteria are the scope), then `.okf/features/implementation-status.md` |
| 2 | classify | `task_type` from the task file; confirm in one line with its evidence. `game` → rule 7 |
| 3 | surface | name the screen/feature, the user (child or parent) and the files that render or decide it: `rg -n "<term>" "03 iOS"` with terms from the criteria |
| 4 | research | the owning concept from `.okf/index.md` fast routes; the closest `(R)` file in `.okf/reference/repo-map.md` to imitate — never a `(U)`/`(D)` one; `git log --oneline -S "<symbol>" -- "03 iOS"` for prior fixes. Details: [research.md](references/research.md) |
| 4b | lessons | check prior lessons for the owning files — each lesson goes on the plan's `LESSONS:` line with how the plan accounts for it; no ledger or `LESSONS 0` → `LESSONS: none`. Details: [research.md](references/research.md) |
| 5 | confidence gate | continue only if you can name: type, files, behaviour, and a check per criterion. Otherwise: attended → one compact question with evidence-backed options; `--fix`/unattended → one research escalation (a read-only search subagent where the host has one, else a second scoped search), then stop with the missing facts — skip step 6, do not write a plan or run `plan_check.py`, never print `PLAN VALID` (not even negated), and end with `VERDICT: PLAN NOT READY (missing: <facts>)`; the parent writes `questions.md` |
| 6 | plan | only when step 5 passed: path is `--out`, else `python3 .claude/skills/plan-task/scripts/plan_check.py --where <KEY>`. Write the plan there ([plan-template.md](references/plan-template.md)); it ends with the five-line block. Then `python3 .claude/skills/plan-task/scripts/plan_check.py <plan>` — fix until it exits 0 |
| 7 | fix | `--fix` only: implement exactly the plan's `FILES:`, imitating the step 4 `(R)` pattern, with Swift Testing tests for any rule. Stop — the parent runs `verify-change`; never claim a check you did not run |

## Report

```
PLAN:     <KG-NNN>      TYPE: <type>     PLAN FILE: <path>
FILES:    <what changes>                  VERIFY: <commands>
MODE:     plan | fix — <n> file(s) edited, nothing committed | NO CHANGE NEEDED — <evidence>
LESSONS:  <fingerprints, or none>
RISK:     <one line: what could break, and where>
ADJACENT: <defects noticed and left alone, or "none">
VERDICT:  <plan_check.py's verdict line; if stopped at step 5: PLAN NOT READY (missing: <facts>)>
```
