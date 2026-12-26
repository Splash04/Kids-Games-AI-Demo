---
name: start-branch
description: Creates the task branch <type>/<KG-NNN>-<slug> off a freshly fetched main, or returns to the existing branch for that ticket, without ever stashing or discarding work. Use when asked to "create a branch for KG-013", "start work on this ticket", or as step 2 of kids-games-task.
---

# Start a branch

Owns exactly one thing: the task branch exists and is checked out. The script decides the name,
the base and whether a dirty tree may come along; this skill supplies its three inputs.

## Hard rules

1. **The key is mandatory and never invented.** `KG-NNN` from the caller, the ticket, or the user.
   No key → stop and say so (a text task gets its ticket from `load-task` first).
2. **Nothing but a 2–4 word slug of your own goes into the name.** Branch names are public.
3. **Never stash, reset, force or delete a branch.** The script refuses the cases that would need it.
4. **One branch per ticket.** An existing branch for the key is resumed, never duplicated.

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | inputs | from the caller (`--key --type --slug`, taken from `task.md`) — use them as final. Called directly: key from the user or ticket; type `fix` restores intended behaviour, `feature` adds a surface or a game, `enh` reworks existing behaviour, `chore` tooling, `docs` knowledge only; slug = 2–4 lowercase words naming the change |
| 2 | branch | `.claude/skills/start-branch/scripts/start_branch.sh --key <KEY> --type <type> --slug <slug> [--unattended]` |
| 3 | report | paste the block. `REFUSED` → stop; its reason names the fix, which is a human's |

## Report

`KEY`, `BRANCH`, `BASE`, `CREATED`, `VERDICT` — the script's block, verbatim.
