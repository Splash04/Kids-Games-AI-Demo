---
type: Convention
title: The task flow
description: How a task travels from any source to a pull request — kids-games-task and its child skills, evidence-backed receipts, the gated review loop, and running it unattended on any agent host.
tags: [ai-agents, workflow, orchestration, review]
generated:
  by: ai:claude-code
  at: 2026-10-11T00:00:00Z
---

# The rule

Every task goes through `kids-games-task`, which owns git and the step order and delegates one job to
each child skill. A verified tree is proved by a content-keyed receipt issued over evidence the
checks wrote themselves, never by a model's claim, and every code change — including a review fix —
passes the same verify gate before it can be published.

# Why

An agent's most expensive failure is a green-looking result over work nobody checked: a formatter
rewriting files after the build, a review fix edited after the checks passed, a model typing the
command that mints a receipt over checks that never ran, a review "clean" because it saw zero files.
Each is closed mechanically here rather than by instruction, because instructions are exactly what a
small or hurried model drops.

The second failure is losing what review found. A model that composes the review report invents,
re-grades and drops findings (observed across several hosts); a fix loop reports what it fixed
and not what it skipped. So the report is a script's output and every finding needs a disposition.

# How

| Step | Owner | Guarantee |
|---|---|---|
| intake | `load-task` | any source → one `task.md`; non-tickets become KG tickets; Jira, blocked and done refused |
| branch | `start-branch` | `<type>/<KG-NNN>-<slug>` off a fetched `main`; never a stash |
| plan | `plan-task` | a checked handoff block; the gate's approval is recorded against the plan's hash |
| implement | `plan-task --fix` + `verify-change` | `state.sh receipt verify` only over fresh evidence from every owed check |
| commit | `commit-change` | `[KG-NNN] …`, explicit file list |
| review | `review-change` + `review_report.sh` + `review_triage.py` | an independent engine on the branch range; script-built report; each finding fixed, declined with evidence or deferred; fixes re-verified and re-reviewed on the same model, ≤ 3 rounds |
| findings | inline | admission test, sightings counted by the private findings log; the ticket closes in a docs commit |
| publish | `publish-change` | the [pre-PR gate](/engineering/verification-chain.md#the-pre-pr-gate) first; push without force; PR via `gh` → REST → labelled compare link, the gate's verdicts in the body |

**Lessons reach the next plan.** The findings step records each lesson with the paths it concerns;
`plan-task` step 4b queries the ledger for the files a plan will change
(via a private lessons lookup) and every plan names them on its `LESSONS:` line.

**Receipts** key off a manifest of every changed code path and its content hash; knowledge paths
(`.okf/`, `.claude/harness/`, skill markdown) are excluded, so the flow's own ticket and findings
edits never invalidate verification, while any code edit does.

**Hosts.** The flow runs on Claude Code, Antigravity, OpenCode, pi and Copilot CLI from the same skill files
(Antigravity through `.agents/skills.json` and `.agents/hooks.json` adapting the canonical hooks via
`scripts/agent/antigravity_guard.py`; OpenCode and pi through generated adapters, `scripts/agent/host_adapters.py`).
Hosts without a reliable subagent tool run every child inline. `state.sh next` prints one exact action at a time, so
a small local model can run the flow as a loop.

Use `/process-task <source> [options]` in Claude Code, OpenCode or pi. The command forwards its
arguments to `kids-games-task`, the internal skill used by scripts, child skills and evals.

The OpenCode plugin reuses the Claude Code wrapper and pre-PR hooks. Direct builds and commits use
the same wrappers on either host. OpenCode requests its own approval for a direct push in attended
sessions; the unattended publish path still goes through `publish-change` and its gate. The plugin
also enforces the `tools:` allowlists declared in `.claude/agents/` when OpenCode runs those agents.

**Unattended.** `scripts/ci/task_pipeline.sh` runs `--unattended` in a fresh worktree on any host,
on the developer's machine; there is no CI runner
([decision](/logs/2026-10-21-no-ci-local-pre-pr-gate.md)).
Every point where an attended run would ask either proceeds on a rule or stops with
`questions.md` outside the tree; answers come back on the next run.

# Related

- The procedure itself lives in `.claude/skills/kids-games-task/SKILL.md`; this concept is the why,
  and [skill evaluation](/ai-workflow/skill-evaluation.md) is how a change to any of it is measured.
- [Tickets](/tickets/index.md) are the only tracker, which is why intake turns every other source
  into one ([decision](/logs/2026-10-11-tickets-are-the-task-source.md)).
- [Data governance](/ai-workflow/data-governance.md) is why task text never leaves the machine.
- [GitHub PR review handling](/ai-workflow/gh-pr-review.md) covers follow-up fixes, feature-branch updates, and `[Agent]`-prefixed replies after a PR is open.
