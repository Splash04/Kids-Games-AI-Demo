---
name: commit-change
description: Commits the current work with this project's message format, staging by attribution rather than staging everything. Refuses to commit on a protected branch. Use when asked to commit, "commit this", "save my work" — not for creating branches or opening pull requests.
---

# Commit a change

Owns exactly one thing: turning verified work into one well-attributed commit.

## Hard rules

1. **Never commit on a protected branch** (`main`, `master`, `develop`, `trunk`, or whatever
   `BASE_BRANCH` names). Stop and say a branch is needed.
2. **Never `git add -A` or `git add .`** without reading what it would stage. Stage the files that
   belong to *this* change. Unrelated edits riding along is how a review becomes archaeology.
3. **Re-read `git status` immediately before committing.** Never act on your memory of the tree — a
   formatter, a build, or a previous step may have touched it since you looked.
4. **Never `--amend`, `--no-verify`, `--force`, or `reset --hard`.** Corrections are new commits.
5. **Never put tracker text in the message.** A key or a short description of your own words only.
   Bug reports routinely carry live test credentials, and a commit message is permanent and public.
6. **Unattended: never ask.** With no user to answer, attribute by rule; if attribution is genuinely
   ambiguous, stop and report rather than staging everything.

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | branch | `git rev-parse --abbrev-ref HEAD` — stop here if it is protected |
| 2 | look | `git status --porcelain --untracked-files=all` and `git diff --stat` |
| 3 | attribute | decide which paths belong to this change. Anything you cannot attribute is left unstaged and named in the report |
| 4 | stage | `git add -- <paths>`, explicitly. Never a bare `-A` |
| 5 | secrets | `bash scripts/agent/secret_scan.sh` — it scans the **added** lines. Exit 1 lists `FINDING <file>:<line>` and stops the commit; exit 2 is a setup error and also stops it. Report locations only — never open the line to quote it, and never `--no-verify` past it |
| 6 | recheck | `git status --porcelain` again; confirm the staged set is what you intended |
| 7 | commit | `bash scripts/agent/commit_precheck.sh --commit "<subject>"` (add `--trailer "<line>"` per trailer). It re-runs the gates, then commits the staged set. A plain `git commit` is refused by the `require_wrappers.py` hook |

## Message format

The task key is a `.okf/tickets` key, `KG-NNN` (`TICKET_RE` in `scripts/agent/project.conf`).

- With a key: `[KG-013] Short imperative description`
- Without one (a change no ticket covers): `Short imperative description`

Three to fifteen words, imperative mood, describing **what changed and why it matters** — not which
files moved, which the diff already says. Take the key from the caller, else from the branch name
(`enh/KG-013-…`); never invent a key, and never guess one from context.

## Called by a parent

`kids-games-task` passes the key, `unattended=yes|no` and the explicit file list. Stage exactly that
list; anything else in `git status` stays unstaged and goes in `LEFT:`. A ticket file the flow moved
(`.okf/tickets/<state>/KG-NNN-*.md`, its index row) belongs to the change and is in the list. A
`set-state` move stages the old path as removed and the new one as added: both paths belong to the
change, and a `old -> new` rename line is never one path.

## When nothing is staged and nothing is obvious

Ask which files belong to the change — unless unattended, in which case stop and report. Guessing
here produces the one failure this skill exists to prevent: a commit that mixes two changes and can
no longer be reverted independently.

## Report

```
BRANCH:  <name>
COMMIT:  <sha>
MESSAGE: <subject>
FILES:   <n> staged
LEFT:    <paths deliberately not staged, or "nothing">
```
