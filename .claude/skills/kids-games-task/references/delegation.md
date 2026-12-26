# Delegating a child skill

Delegate only steps whose result is a fixed block or a file on disk; commentary outside the block is
discarded, never summarised. Steps 0, 4, 7b–7c and 8 are always inline.

## Per host

| Host | Delegate with | Note |
|---|---|---|
| Claude Code | `Agent`, `subagent_type: "general-purpose"`, `run_in_background: false`, `model:` per step | it calls the child through `Skill`. A subagent type without the `Skill` tool fails **silently** |
| Antigravity | `invoke_subagent` (`TypeName: "self"` with `Model: "flash"` or `"inherit"`, `TypeName: "research"` for read-only search) or `--inline` | skills load via `.agents/skills.json`, guardrails via `.agents/hooks.json`, attended gates use `ask_question` |
| OpenCode | the `task` tool with the `general` agent | the child skill loads through OpenCode's `skill` tool |
| pi | `python3 scripts/agent/agent_hosts.py --host pi --model <id> --prompt-file <f>` (a fresh headless pi with the project's skills and guardrail) | or run inline — default with `--inline` |
| Copilot CLI | inline | no project hooks run under it, so no delegated process is given permission bypass |

`--inline` (default on OpenCode, pi and Copilot CLI) runs every child in this context, one after
another. Slower per token, but no delegation boundary to lose a verdict across — the right trade for
small and local models.

## Models (configured in `scripts/agent/project.conf`)

Update default subagent models in one place under `# ---- host models ----` in `scripts/agent/project.conf`:

- `ANTIGRAVITY_SUBAGENT_MODEL` — currently `gemini-helium-medium` (CLI ID from `agy models`)
- `COPILOT_SUBAGENT_MODEL` — currently `gpt-6-luna`
- `CLAUDE_SUBAGENT_MODEL` — currently `claude-haiku-5-5`

### Claude Code step defaults

| Step | Child | Model |
|---|---|---|
| 1 intake | `load-task` | haiku |
| 2 branch | `start-branch` | haiku |
| 3 plan | `plan-task` | sonnet |
| 5 maps | `update-repo-map` | haiku |
| 6 commit | `commit-change` | haiku |
| 7a review | `review-change` (engine run only) | haiku |
| 9 publish | `publish-change` | haiku |

## Prompts — pre-derive every input

A child that would ask the user has no user inside a subagent; its likeliest move is the wrong
default (`git add -A`). Pass everything:

> Invoke `start-branch` via the Skill tool with `--key KG-013 --type feature --slug storekit-paywall`
> — these are final. Return exactly the script's block: `KEY/BRANCH/BASE/CREATED/VERDICT`.

> Invoke `commit-change` via the Skill tool. Key `KG-013`, unattended=yes. Stage only:
> `<explicit paths>`. Return exactly `BRANCH/COMMIT/MESSAGE/FILES/LEFT`.

### 7a — the subagent runs the engine; you build the report

> Invoke `review-change` via the Skill tool, but only steps 1–4: run exactly `<REVIEW_CMD line>`
> (keep `--from/--to`: the tree is clean after the commit, so a workspace review finds 0 files).
> Review only — no fixes, no git. Do **not** compose a report. Return exactly:
> `ENGINE: <the REVIEWER: line, verbatim>` / `ENGINE_OUT: written|missing — why` /
> `BLOCKED: none|<the refused command, verbatim>`

Three lines, none a verdict: the subagent is asked what it **ran**, never what it **found** — a
finding it reports is one it could have invented; one it omits nobody can recover. Then **you** run
`review_report.sh` (7b); a missing `REVIEW_OUT` file means the engine never ran — a gap, never clean.
