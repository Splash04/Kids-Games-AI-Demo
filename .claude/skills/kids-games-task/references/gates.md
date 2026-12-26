# Gates

Attended runs only. Under `--unattended` this file is never reached: there are no questions.

## The question

After each step, print two lines from `state.sh summary`, then ask once with four options:

| Option | Means |
|---|---|
| **Continue** | proceed to the next step |
| **Revise** | redo this step with the feedback given |
| **Skip this step** | move on without completing it — record it in the report |
| **Stop** | end the run, report where it got to |

## Reading a typed reply

**Approval requires a positive signal; its absence is a re-ask, never a proceed.** An allowlist alone
fails in the expensive direction, because a weaker model resolves ambiguity toward "probably
approval" — and the expensive direction here ends in a published change.

Treat a reply as approval only when **all four** hold:

1. it matches a fixed affirmative list (`yes`, `y`, `ok`, `go`, `continue`, `proceed`, `lgtm`, and
   whatever the operator actually types in their own language);
2. it contains no question mark;
3. it contains none of `but`, `however`, `also`, `although`, `except`, `instead`, `wait`, `hold on`;
4. it asks for nothing further.

Anything else routes to Revise. A single ambiguous character re-asks.

## Two cases that trip a naive parser

**"Continue, and also delete the dead files."** This is *Continue with amended scope*, not Revise.
The `also` triggers rule 3, but the intent is to proceed with an addition. Add the item to the
current step's scope and continue; do not re-run the step from the beginning.

**A bare "Revise" with no feedback.** Ask one follow-up question — "revise what?" — and do **not**
count it against the revision cap. A revision round spent discovering what to revise is a round the
operator did not get.

## Revision routing

The point is not to re-pay for a delta. Per step:

| Step | On Revise |
|---|---|
| branch | rename in place; do not recreate |
| plan | hand the feedback to `plan-task`; it re-plans — and the edited plan needs `state.sh approve-plan` again |
| implement | **do not re-run the child.** Apply the delta yourself, re-run only the check chain, rewrite the receipt |
| commit | amend is forbidden — make the correction a new commit, or reset softly and re-stage |
| review | re-review only the files that changed since the last round, and **never change model between rounds**: a different model is a different prompt cache and pays full price on the whole diff |
| findings | edit the admitted set; do not re-collect |

**Cap: two revision rounds per step.** A third means the step is wrong, not the output — stop and
report.

## Gates are a knowledge-capture instrument

The confirm-every-step default exists to be run by hand while the flow is still being hardened, not
as permanent politeness. **Every correction an operator makes at a gate is a fact the flow did not
know.** It belongs in this skill's own [failure-modes.md](failure-modes.md), or in the knowledge bundle if
it outlives the skill.

Once a gate stops producing corrections it can become notify-only. One never does: the pre-publish
gate. A commit is one soft reset from undone; a pushed branch and a transitioned tracker item are
not.
