# Why the flow is shaped this way

Rationale for the step order and the receipt mechanism. Read once; the run procedure is in
`SKILL.md`.

## Branch first, always

Step 1 is **the only moment the tree is guaranteed clean**, and therefore the only moment a freshly
fetched trunk can be checked out safely. Two consequences follow:

- The implement step edits the working tree. If no branch exists yet, those edits happen on the
  trunk.
- The publish step merges the base in at the very end. Basing the branch on a **stale local** trunk
  means the green build was never a build of what reviewers see.

Always compare against the fetched remote ref, never the local one — the local ref is stale on any
long-lived checkout and will attribute a teammate's commits to this task.

## A verified tree is proved by a hash, not remembered

"This change set passed the checks" expires the instant anything is edited — and a formatter that
rewrites source files makes it expire **routinely, in the middle of the very chain that produced
it**.

So verification is a **receipt keyed to a content manifest**: every path differing from the base,
paired with the hash of its current content. Valid only while that hash still matches. Any later
edit invalidates it by construction.

One comparison closes every route to a green-looking publish over an unverified tree: a formatter
rewriting files after the build, a revision round editing code after the checks passed, and a
resumed run mistaking a dirty tree for a verified one.

**There is deliberately no state file.** A state file says `verified: true` long after that stopped
being true, and nothing surfaces the lie.

Three ways to build the manifest wrong, each of which shipped once — the comments in
`scripts/state.sh` carry the detail:

1. Hashing **patch text** — moves when a change is committed, so the receipt reports stale though
   the tree is identical. The damage is not the blocked run; it is the reflex it trains.
2. Hashing the **path list** — a change set of only new files keeps a stable hash however those
   files are edited.
3. Sorting under the **caller's locale** — two digests for one tree, intermittently, on one machine.

**Documentation paths are excluded from the manifest.** Then step 7 can commit documentation with no
exemption logic anywhere, and a step 7 that edits code instead is blocked at publish. The rule
enforces itself rather than relying on the step to behave.

## One gate across skills that each guard themselves

Every child self-guards. **None can see the others' preconditions**, and none knows whether the tree
in front of it is the tree that was verified. `guard.sh` is the one place that checks them together,
mechanically, so an unattended run cannot walk past a condition a human would have caught.

Its `BLOCK` is final: fix the cause, never the state. A gate that gets worked around is worse than no
gate, because the reflex outlives the run.

## Anything a script can decide, no subagent is asked

Delegating mechanical steps to a small model is how this flow stays affordable. The failure mode is
not that a small model refuses — it is that it **volunteers**.

A cheap subagent asked to commit a change once reported a confident classification of a test file
that nothing had asked it to classify. The answer was a path-prefix comparison the skills already
defined exactly. The claim was plausible, wrong, and relayed onward before it was caught.

Three rules follow, all checkable at authoring time unlike "verify claims that matter":

1. Facts a script owns are read from the script's output, never from a subagent's prose.
2. Delegate only steps whose result is a fixed-format block or a file on disk.
3. Every factual line in a report carries its source. No source, no line.
