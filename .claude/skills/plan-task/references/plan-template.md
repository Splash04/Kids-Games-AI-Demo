# Plan template

Open this at step 6. A plan is an implementation handoff: exact paths, symbols, behaviour and
checks — no history, no prose an implementer does not need. Aim for under 60 lines.

```markdown
# KG-NNN — <ticket title>

## Behaviour
<what is true after the change, per acceptance criterion; for a bug: current vs expected>

## Changes
| File | Change |
|---|---|
| `03 iOS/KidsGamesApp/…/Thing.swift` | <symbol>: <what changes> |
| `03 iOS/KidsGamesAppTests/…/ThingTests.swift` (new) | <test cases> |

## Pattern
<the (R) file imitated, and the one idiom taken from it>

## Tests
- <test name> — <criterion it proves>

## Risk
<one or two lines: what else uses this code; what could regress>

## Not doing
<adjacent defects or ideas left out on purpose>

PLAN: KG-NNN
TYPE: bug|feature|enh|service|docs
FILES: <path>, <path> (new)
VERIFY: ./scripts/agent/run_check.sh build, ./scripts/agent/run_check.sh test
LESSONS: <fingerprint — how the plan accounts for it>[; …] | none
```

The last five lines are parsed (`plan_check.py`). `FILES:` lists what changes; mark new paths
`(new)`. `LESSONS:` names each ledger lesson step 4b printed — a lesson is a recorded cost of an
earlier task in these files — and says what the plan does about it; `none` only when the query
printed `LESSONS 0`. Knowledge-bundle updates the change owes (a concept, the repo map, the ticket) go in the
table too — they ship in the same commit.
