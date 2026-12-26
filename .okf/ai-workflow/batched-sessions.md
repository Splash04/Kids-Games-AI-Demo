---
type: Convention
title: Batched multi-ticket sessions
description: How to execute a tightly related group of tickets in one cache-warm session and branch with one commit per ticket and a single final verification and review gate.
tags: [ai-agents, workflow, context-budget, commits, review]
generated:
  by: process:kids-games-task
  at: 2026-12-24T09:30:00Z
---

# The rule

When the user explicitly asks to batch a related group of tickets into one session and one branch to
save tokens, keep all tickets in a single cache-warm session, land **one attributed commit per
ticket**, move each ticket's state immediately before its own commit, order `*.xcodeproj/*` and
`QUALITY_GLOBS`/`SMOKE_GLOBS` edits last, and run **one** verification gate and **one**
`independent_review.sh --from origin/main --to HEAD` pass across the full branch.

# Why

Re-spawning a fresh session or subagent for each ticket in a small tightly-coupled group pays to
re-read the same `.okf/` concepts, scripts, and configs repeatedly. Batching saves tokens while
preserving per-ticket git history and **never** weakening checks or independent review.

Two ordering mistakes waste commits or pollute diffs:

1. Calling `load_task.py set-state` for every ticket upfront auto-stages all ticket moves into the
   first ticket's commit rather than each ticket's own commit.
2. Touching `*.xcodeproj/*`, `*.xcscheme`, or `QUALITY_GLOBS`/`SMOKE_GLOBS` files early triggers
   `commit_precheck.sh` gate 13 on every subsequent commit before the single final `state.sh receipt
   verify` has run.

# How

1. **Stay in one session when files/knowledge overlap.** Only delegate to a subagent when a lookup
   or slice is genuinely independent and large enough to save more context than it spends warming up.
2. **Order tickets to defer heavy gates.** Implement tickets that only touch standalone files
   (workflows, docs, configs, isolated helpers) before any ticket that modifies `*.xcodeproj/*`,
   `*.xcscheme`, or files matching `QUALITY_GLOBS`/`SMOKE_GLOBS`.
3. **Move state per ticket right before committing.** Update each ticket's status (`in-progress` /
   `done`) immediately before committing *that* ticket so the move lands in that ticket's own
   commit with explicit file attribution.
4. **Keep one commit per ticket.** Stage only the files belonging to that ticket; when two tickets
   share a newly created file (for example, a CI workflow job added by a later ticket), split the
   edits or attribute clearly in the commit message.
5. **Run one full gate pass at the end.** Run `./scripts/agent/change_scope.sh --mode branch`,
   run every owed check once over the final tree, mint
   `./.claude/skills/kids-games-task/scripts/state.sh receipt verify`, and (following the session's
   commit-confirmation policy) commit the final deferred ticket.
6. **Run one independent review over the branch range.** Invoke
   `scripts/agent/independent_review.sh --from origin/main --to HEAD`, triage every finding, and
   re-verify only the checks owed by any review fixes.

# Boundaries

- Do not batch unrelated tickets whose blast radius makes review or rollback unclear.
- Never skip, weaken, or combine away owed verification checks, `receipt verify`, or independent
  review.
- Never amend or force-push commits after a PR is open; land review fixes as new commits.

# Related

- [The task flow](/ai-workflow/task-flow.md) — defines the per-task guarantees, content-hashed
  receipts, and independent review loop that batched sessions preserve.
- [Antigravity cache-warming protocol](/ai-workflow/antigravity-cache.md) — explains how keeping
  shared context warm and launching slow checks asynchronously reduces token and cache cost.
- [Verification chain](/engineering/verification-chain.md) — lists the owed checks and pre-PR gate
  enforced across the branch.
