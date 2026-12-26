---
name: capture-decision
description: Writes a dated decision record into the knowledge bundle when a tool is adopted or removed, a convention reversed, or an investigation contradicts a previous recommendation. Use when asked to "write this down", "record this decision", "document why we chose X", or after any argument that reached a conclusion worth keeping.
---

# Capture a decision

A decision that lives only in a session is a decision the next person re-litigates. This writes it
down in the one place that survives.

## When an entry is warranted

Write one when **any** of these is true:

- a tool, dependency or document is removed;
- a convention is reversed;
- an investigation concludes something that contradicts a previous recommendation;
- the change would look arbitrary to someone reading only the diff.

Otherwise do not. A log full of routine notes is a log nobody reads, and the signal that makes this
directory valuable is that every entry earned its place.

## The admission test — all five must hold

1. **Reusable on a different task.** Not a fact about this one change.
2. **Not recoverable from history.** "This class was deleted" fails: `git log` answers it.
3. **Not already documented.** *Actually search the bundle* and put the command in the entry.
4. **Costly to learn.** It took a failed attempt, a wrong assumption, or a reviewer.
5. **Still true next month.** Not a version-specific accident already being fixed.

Failing any one of them, say so and write nothing. **Declining to write an entry is a normal
outcome** — a step that manufactures records to look productive is worse than one that writes none.

## Steps

| # | Step | Do this |
|---|---|---|
| 1 | check | search the bundle for the topic; if it is documented, this is an **edit**, not a new entry |
| 2 | slug | `YYYY-MM-DD-short-slug.md`, today's date, four words at most |
| 3 | draft | copy `.okf/logs/_decision-template.md` and fill it |
| 4 | index | add the row to `.okf/logs/index.md` — a linter cannot see a missing row, so this is the step that gets forgotten |
| 5 | changelog | add one line to `.okf/log.md` under today's ISO heading |
| 6 | validate | run the bundle validator if the project has one |

## What makes an entry worth having

**The `# Rejected` section is the point.** Anyone can record what was chosen; the choice is usually
re-derivable from the code. What is not re-derivable is what was considered and dismissed, and why.
Without it the same idea returns in six months from a blog post or a price table and gets
re-evaluated from scratch, usually less carefully.

**Put the measurement in, and date it.** This file is dated, so a number here ages visibly. That is
exactly why measurements belong here and not in an always-on instructions file, where nothing keeps
them current and a stale number reads as authoritative.

**Give every deferral a falsifiable revisit condition.** "Not now" is a shrug. "Revisit when it
resolves references correctly from a fresh clone on a machine that is not the author's" is a
decision someone can act on.

## Report

```
ENTRY:   <path, or "none — failed test <n>: <which>">
INDEXED: <yes/no>
LOGGED:  <yes/no>
```
