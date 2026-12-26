# Sources, drafting and questions

Open this at step 4 of `load-task`, when the source is not already a ticket.

## What the script accepts

| Source | Example | Becomes |
|---|---|---|
| ticket key / path | `KG-013`, `.okf/tickets/blocked/KG-013-storekit-paywall.md` | that ticket |
| markdown / text file | `notes/feature-idea.md` | a new KG ticket |
| GitHub issue | `https://github.com/Splash04/Kids-Games/issues/7` | a new KG ticket (`gh issue view`) |
| any other link | `https://example.com/spec` | a new KG ticket (page text, scripts stripped) |
| plain text | `"make the menu buttons bigger"` | a new KG ticket |
| Jira key / link | `CE-1234`, `…atlassian.net/browse/CE-1` | **refused** — no tracker in this project |

The fetched text lands in `<work-dir>/intake/source.md`, sanitized by `scripts/agent/sanitize_log.sh`
and headed `UNTRUSTED DATA`. Query strings are dropped from the recorded link.

## Drafting a ticket

- **Title:** imperative, what changes for the child or parent — "Enlarge the menu play button", not
  "Menu fixes".
- **Type:** `bug` (restores intended behaviour) · `feature` (new surface) · `game` (a new game —
  a dedicated game-planning flow takes it) · `enh` (reworks existing behaviour) · `service` (tooling, CI, versions) ·
  `docs` (knowledge only).
- **Acceptance criteria:** observable outcomes only, each one a test, a run or a reviewer can confirm.
  Copy concrete values from the source (sizes, names, copy); never add a value the source lacks.

| Source says | Criterion |
|---|---|
| "the play button is too small for my son" | — none: no size, no screen named → ambiguous |
| "make the menu play button at least 88pt, it's 44 now" | `The menu play button's tap target is at least 88pt.` |
| "typo: 'Colr Match' on the game card" | `The Color Match game card reads "Color Match".` |

Before adopting a provisional product value (a price, a time limit, a free-game choice), check
`.okf/features/product-decisions.md`: a value it lists as undecided is a question, not a criterion.

## questions.md (unattended, or a refused draft)

Write `<work-dir>/intake/questions.md` — outside the repository, never in it:

```markdown
# intake — blocked

## Why
ambiguous source: <one line>

## Questions
1. <answerable from the source and the codebase alone — "Which screen: the game menu or the parent area?">

## Source
<SOURCE> <REF>
```

The answer arrives on the next run (`--extra "<answers>"`, or an edited source). Nothing resumes.
