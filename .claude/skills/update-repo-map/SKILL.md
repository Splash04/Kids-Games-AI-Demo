---
name: update-repo-map
description: Maintains the repository map that tags every source file (R) reusable, (U) legacy, or (D) deprecated, so an agent never copies a dead pattern. Use after adding or removing source files, when the map is stale, when asked to "tag the old code", "mark deprecated files", "update the repo map", or when onboarding into a codebase with more than one generation of code.
---

# Update the repository map

An agent's most reliable move is *find a similar file and imitate it*. In a codebase with more than
one generation that is also its most reliable way to spread a dead pattern. The map is the only thing
standing between those two facts.

## Hard rules

1. **Tags are judgement and are never generated.** The script lists files and prints hints; deciding
   `(R)` / `(U)` / `(D)` is the work, and it is the only part that has value.
2. **Never `--init --force` on a map that has tags.** It discards every judgement already made. Add
   rows for new files instead.
3. **A hint is not a verdict.** `untouched-18mo` often means *finished*, not *rotten*. Read the file
   before demoting it.
4. **`(?)` is a real state, not a failure.** Leave it rather than guessing — a wrong `(R)` is worse
   than an honest `(?)`, because it actively recommends the file.
5. **Never delete a row for a file that still exists.** If it should not be copied, that is `(D)`,
   which is information. Absence is not.

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | state | `python3 scripts/agent/repo_map.py --check` — unmapped files, dangling rows, untagged count |
| 2 | create | first time only: `python3 scripts/agent/repo_map.py --init` |
| 3 | evidence | `python3 scripts/agent/repo_map.py --evidence --untagged` — the files carrying a legacy signal |
| 4 | judge | read each candidate and assign a tag (below). Work in batches by directory; a directory usually shares a generation |
| 5 | record | edit the row in place: `` - `path` (D) `` |
| 6 | verify | `python3 scripts/agent/repo_map.py --check` then `--stats` |

## Assigning a tag

| Tag | Assign when |
|---|---|
| `(R)` | you would be pleased to see a new file written like this one **today** |
| `(U)` | it works and is maintained, but it uses a pattern the project has moved away from — imitating it adds to a pile that is being reduced |
| `(D)` | it is on its way out: a deprecation marker, a replacement already exists, or it is retained only for compatibility |

The distinction that matters is `(U)` vs `(D)`. `(U)` is *do not imitate*; `(D)` is *do not use*.
A file can be load-bearing in production and still be `(D)` — the tag is about what a new change
should reach for, never about whether the code runs.

**Evidence, not vibes.** Before demoting a file, name the reason: a deprecation marker, a newer
sibling doing the same job, an import the project has replaced. If you cannot name one, it stays as
it is.

## When the map is large and mostly untagged

Do not attempt a full pass. Tag in this order, and stop when the value runs out:

1. Everything the evidence step flagged — these are the highest-risk files to copy.
2. The directories new work actually lands in.
3. The rest, opportunistically, as files are touched.

A map that is 30% tagged and honest about it beats one that is 100% tagged by guesswork, because
every guessed `(R)` is a recommendation nobody checked.

## Report

```
MAP:      <path>
BEFORE:   <n> mapped, <n> tagged
ADDED:    <n> new row(s)
TAGGED:   <n> this run — <k> (R), <k> (U), <k> (D)
REMAINING:<n> still (?)
VERDICT:  <the --check verdict line>
```
