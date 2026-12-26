# Capturing what a run learned

Step 7. Runs **inline in the main context, never delegated** — only the main context holds the
session. A subagent asked to review a run it did not participate in produces plausible-sounding
findings rather than recalled ones.

## What a completed run knows

Which idiom the reviewer preferred. Which document its own change just falsified. Which guard
blocked and why. Which gate correction the operator made. None of it survives the session.

## The admission test — all five must hold

1. **Reusable on a different task.** Not a fact about this one change.
2. **Not recoverable from history.** "This class was deleted" fails: the log answers it.
3. **Not already documented.** *Actually run the search* and record the command in the evidence
   field. An unchecked "I don't think we have this" is how a knowledge base grows duplicates.
4. **Costly to learn.** It took a failed run, a wrong assumption, or a reviewer to surface.
5. **Still true next month.** Not a version-specific accident already being fixed.

**Zero admitted findings is a normal outcome.** A step that manufactures findings to look productive
is worse than one that collects none.

## Promotion

| Situation | Action |
|---|---|
| second sighting of the same fingerprint | promote to permanent documentation |
| a **correction** to existing documentation | promote immediately — a wrong document is worse than a missing one |
| first sighting | ledger only |
| unattended run | ledger only, always |

The second sighting is the evidence that a quirk is systemic. **Count sightings with a script**, not
by having a model read the ledger — a miscount either floods the knowledge base or drops a recurring
finding:

```bash
# (production repo records sightings in its private findings log)
# (production repo appends the lesson to its private findings log)
    --kind repo-truth|skill-edge-case|tooling-gap --status ledgered|promoted|rejected \
    --summary "<one line>" --evidence "<command output, file:line, or a quote>" \
    --paths <the files or directories the finding concerns>
```

`--paths` is what lets the next plan find it: `plan-task` step 4b runs a lessons lookup
over the files it is about to change. A lesson recorded without paths is found only if its text names
the file. Add paths to an older lesson with updating the lesson metadata.

The ledger is `.claude/harness/findings-ledger.jsonl` — a knowledge path, so appending to it never
invalidates the verify receipt. Promotion of a `repo-truth` that is a decision goes through
`capture-decision`; a skill trap goes into [failure-modes.md](failure-modes.md).

Record rejections too, with a reason, so the same non-fact is not re-proposed every run.

## Routing

| Kind | Home |
|---|---|
| a code idiom or convention | a knowledge-bundle concept |
| a decision, removal or reversal | a dated decision log |
| a trap in running *this flow* | this skill's own [failure-modes.md](failure-modes.md) |
| a missing tool | stays ledgered — it needs its own task, not a paragraph |

Conflating the first and third is how a knowledge base fills with procedure nobody reads.

## Fingerprints

`fingerprint` is what makes the sighting count work: a stable slug for the *class* of finding, not
its wording. Two runs phrasing the same lesson differently must produce the same fingerprint, or the
second sighting never happens.
