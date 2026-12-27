# Demo Eval Results

This directory mirrors how production skill evaluation results are stored: **append-only JSONL**,
one trial record per line, versioned by SHA-256 hashes over the skill and its declared input files.

## Run it locally (zero cost, no API key)

```bash
python3 scripts/agent/demo_eval.py
```

Each run validates every `.claude/evals/cases/demo-*.yaml` stub, checks that all `version_inputs`
exist, computes real SHA-256 hashes (`skill_sha`, `skill_md_sha`, `deps_sha`), and appends a new
line per case to `demo-results.jsonl`.

## Schema

Each line in `demo-results.jsonl` contains:

| Field | Meaning |
|---|---|
| `ts` | Unix timestamp of the run |
| `skill` | Skill name under `.claude/skills/` |
| `case` | Eval case `id` |
| `attempt` | Incrementing run counter for that case |
| `engine` / `model` | `local-schema-check` / `deterministic` in this demo (production runs record the LLM engine and model) |
| `pass` / `failures` | Boolean verdict and list of any failed checks |
| `tags` | Assertion categories (`hard_rule`, `outcome`) |
| `skill_sha`, `skill_md_sha`, `deps_sha` | Short SHA-256 hashes tying the result to exact file contents |

> **Note:** Production repositories also execute behavioral LLM trials across repeated attempts
> and gate skill edits before merge; those runners, transcripts, and model lanes stay private.
