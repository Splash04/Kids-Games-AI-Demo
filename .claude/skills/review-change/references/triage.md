# Triaging findings

Open this when the review reported findings and the caller must decide what to do with each.

## Every finding gets a disposition

```bash
python3 scripts/agent/review_triage.py template --report <saved report> --out <work>/review/triage.tsv
# replace every TODO, then:
python3 scripts/agent/review_triage.py check --report <saved report> --triage <work>/review/triage.tsv
```

| Disposition | When | Example |
|---|---|---|
| `fixed <sha>` | the commit that fixed it exists | `fixed 3f9c2ab` |
| `declined <evidence>` | one command or `file:line` settles it as wrong | `declined grep -n weak PopScene.swift:8 already captures [weak self]` |
| `deferred <KG-NNN>` | real, but out of this task's scope | `deferred KG-021` (write the ticket first) |
| `deferred ledger:<fingerprint>` | a harness/tooling gap, not product code | `deferred ledger:review-misses-actor-hop` |

`TRIAGE INCOMPLETE` names each finding still without a valid disposition.

## Verify before declining

Expect a large share of findings to be wrong — and settle each with one command, because guessing
which is which is how a real one gets dismissed.

| Claim | What settles it |
|---|---|
| "this will not compile" / API availability | `./scripts/agent/run_check.sh build` |
| "this test cannot fail" / "flaky" | run the test; read its assertion |
| a cited line in unrelated code | read the line — a misaddressed citation says nothing about the defect |
| "unsafe under concurrency" | `.okf/architecture/system.md` (concurrency) and the actor/isolation of the type |
| "the child can trigger X" | `.okf/features/product-requirements.md` and the parent-gate call site |

The engine sees one diff, not the project: a value configured once elsewhere (an environment, a
startup default) is invisible to it and reads as missing.

## A finding that comes back was not fully answered

When the next round repeats a finding you fixed or declined, re-read it from scratch. A partial fix
reads like a complete one from the inside, and the repeat is the only signal you get.

## Edge cases of an approximation

A regex, a line-based scan or a heuristic always has another edge case. When a round's only findings
are new edge cases like that:

1. **Check each one occurs here.** `rg` the shape the finding describes (`rg -n '/\* *TODO' Sources`),
   or read the file it names. Paste the command and its result.
2. **One occurs:** it is a real finding. Fix it like any other.
3. **None occurs:**
   - fix nothing, and run no further round;
   - list them, and leave the developer one choice: fix them, or record them as known limits;
   - a known limit is a rejected ledger row with its reopen condition, and its disposition is
     `deferred ledger:<fingerprint>`:

```bash
# (production repo records confirmed review findings in its private log)
  --fingerprint <short-slug> --kind repo-truth --status rejected \
  --summary "<the edge case>" --evidence "<the rg command and its empty result>" \
  --reason "known limit — reopen when <the shape first appears in the repository>"
```

The choice belongs to the developer, so an unattended caller records nothing. It reports the list
and the choice as its next step.

## Rejected claim memory

`independent_review.sh` runs `scripts/agent/review_known.py` against `.okf/reviews/rejected/*.md`
whenever the review reports findings. A repeat on an unchanged file prints as `KNOWN` and is no
longer counted as an open issue; a repeat on a file changed since the record's `review_range`
prints as `RECHECK` and keeps its severity so a later regression is never hidden.

When a finding is worth remembering across future reviews, add one `YYYY-MM-DD-<slug>.md` record
under `.okf/reviews/rejected/` (format in `.okf/reviews/index.md`), then rebuild and verify the
generated table:

```bash
python3 scripts/agent/review_known.py --write-records
python3 scripts/agent/review_known.py --check-records
```

## A wrong claim can still point somewhere worth looking

Judge the claim on its evidence; then ask separately whether the location deserves attention (an
untested branch, a missing test). Say both, so "declined" is not read as "nothing to see".
