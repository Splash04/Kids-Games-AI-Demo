# The blocked path — stopping so something else can act on it

Three situations end a run without a PR, and all need a record of **what a human must decide**,
written where a script finds it:

| Trigger | Written by |
|---|---|
| the source is ambiguous (no concrete acceptance criterion) | `load-task` → `$HARNESS_WORK/intake/questions.md` |
| the plan's confidence gate fails after one research escalation | this skill → `$HARNESS_WORK/<KEY>/questions.md` |
| the review→fix loop hits 3 rounds with a High still failing verification | this skill → `$HARNESS_WORK/<KEY>/questions.md` |

`state.sh preflight` reports it as `QUESTIONS: present (<path>)`; `guard.sh publish` blocks on it.

**Never write it into the repository.** A file there dirties the tree that guard blocks on, and
risks being swept into the commit. The work dir is disposable and git-ignored.

## Format

```markdown
# KG-NNN — blocked

## Why
<one line: ambiguous requirement | confidence gate | 3 fix rounds exhausted>

## Questions
1. <answerable from the ticket and the codebase alone>

## What was tried
<the verbatim failing verdict, or the evidence the gate could not resolve>

## State
Branch: <name> (pushed: yes|no)   Commit: <sha|none>
```

"Which of these two behaviours did you mean?" is answerable; "what should I do?" is not.

## What else happens

1. **Delete a stale `questions.md` at step 0.** A leftover from a previous attempt reads as a fresh
   block and fails a run that succeeded.
2. **Cap exhaustion only:** commit the work in progress and, unattended, push the branch — no PR.
   A throwaway worktree (`scripts/ci/task_pipeline.sh`) loses unpushed work.
3. **Ambiguity or gate:** commit nothing; there is nothing to preserve.
4. Report `PUBLISHED: not published — blocked (<why>)` and name the questions file.

## Answers

On the **next** run — nothing resumes mid-flight: `--extra "<answers>"` (CI: `EXTRA_DETAILS`), or an
`## AI answers` section a human adds to the ticket. Where they conflict, `--extra` wins: it was
typed for this run. The agent never writes answers or questions into the ticket itself.
